# Code spec: version 1

28 December 2026. This says how the app is built. What it does is in `../audit/7-ideal-app-spec.md`, why is in `index.html`, and OpenLeaf's code is explained in `openleaf-code-study.md`.

**Agreed:** Goodnotes layout with a Compact switch. Private app. Version 1 needs iPadOS 18 or newer; reading handwriting will need 27. Logic is unit tested on Windows. Screen code is checked by reading, then built on the MacBook.

Apple names below were checked against Apple's documentation. **Test on iPad** marks what only a device can prove.

## 1. Shape of the project

```
Package.swift
Sources/NotesCore/        plain Swift; built and tested on Windows
  Domain/  Store/  Math/  Editor/  Library/
  App/                    open documents, tabs, autosave, indexing, backup runs
Tests/NotesCoreTests/
App/Notes.xcodeproj       opens on the Mac
App/Notes/                Apple only: Editor/  Library/
ThirdParty/               what came from OpenLeaf (GPL-3.0)
```

| Rule | Why |
|---|---|
| `NotesCore` never imports UIKit, SwiftUI, PencilKit, PDFKit or CryptoKit | Keeps it testable here |
| The disk and the ink type are passed in | Tests can make them fail on purpose |
| Folders inside one core target, not separate targets | Less setup; the folders are the boundaries |
| Screens hold no rules, not even autosave. They call the core | The uncompiled part stays small |

## 2. Data

```swift
struct PageID: Hashable, Codable { let raw: UUID }          // same for DocumentID, ItemID, FileID, FolderID

struct Point: Hashable, Codable { var x, y: Double }        // page units, origin top left
struct Rect:  Hashable, Codable { var x, y, width, height: Double }

struct PageSize: Hashable, Codable { var width, height: Double }   // 96 to the inch; Letter is 816 x 1056

struct Manifest: Codable {
    var format = 1
    var id: DocumentID
    var revision: Int                  // goes up by one on each save
    var title: String
    var cover: Cover
    var defaultPaper: Paper
    var created, modified: Date
    var pages: [PageRef]               // page order lives here
    var trashedPages: [TrashedPage]
    var files: [FileRef]               // PDFs and pictures, never changed after import
}
struct PageRef: Codable, Identifiable {
    var id: PageID
    var revision: Int                  // which page file to use
    var ink: Int?                      // which ink file, or none
    var bookmark: String?
}
struct Page: Codable {
    var id: PageID
    var size: PageSize
    var paper: Paper
    var background: PDFBackground?     // file ID + page number + crop box
    var items: [Item]                  // back to front
}
enum Item: Codable, Identifiable {
    case text(TextBox), math(MathLine), graph(Graph), image(Picture)
    case shape(Shape), sticky(StickyNote), tape(Tape)
    case unknown(id: ItemID, raw: Data)   // from a newer version: kept, never dropped
}
```

- **Ink** is Apple's own data (`PKDrawing.dataRepresentation()`), stored beside the page as one sealed file. The core never looks inside.
- **Layer order:** paper, PDF, pictures, ink, text and math, tape. In version 1, ink is one layer.
- **Folders, favorites and trash** live in `library.json`, separate from documents. If it is lost, documents still open and appear under Unfiled.

### On disk
```
Library/
  library.json   library.previous.json
  Documents/<document id>/
    manifest.json   manifest.previous.json
    pages/<page id>/<revision>.json   <revision>.ink      ink has its checksum in front
    files/<file id>.pdf
    history/<revision>.json           older manifests
```

## 3. Saving

```swift
protocol Disk {                         // real disk, or a test disk that fails or stops at step N
    func read(_ path: String) throws -> Data            // throws .missing or .unreadable, never "empty"
    func write(_ data: Data, to path: String) throws    // a new file, flushed to storage
    func replace(_ path: String, with temp: String) throws
    func list(_ folder: String) throws -> [String]
    func remove(_ path: String) throws
}
```

**Steps for one save**
1. Write changed pages to new revision files.
2. Read each one back and compare.
3. Copy the current manifest to `manifest.previous.json`.
4. Write the new manifest to a temporary file, then swap it in.

Stopping after any step leaves either the old version or the new one, never a mix.

**Opening**

| Found | Result |
|---|---|
| Good manifest, all pages present | Open |
| Manifest missing or damaged | Open the previous one and say so |
| Previous one also damaged | Open the newest good version from history. If there is none, rebuild from the readable page files, open as "Recovered" |
| Manifest or page file present but **unreadable now** | Open nothing for that part, write nothing, offer Retry |
| One damaged page | Use its older revision, or show a locked "could not read" page |
| Newer format | Open read only |

**When to save** (`SaveClock`, plain logic with an injected clock)
- 0.4 seconds after the last change, **or 1 second after the first unsaved change**, whichever comes first.
- At once when the app leaves the screen or the document closes. Turning a page hands its ink to the document first, and the clock saves it.
- One save at a time. New changes during a save go into the next one.
- States: `saved`, `dirty(since)`, `saving`, `failed(reason)`. A failure stays on screen and is retried.

**Clean-up** removes page files only when no manifest, history entry, trashed page or running backup points to them; it runs only when a document is opened and no backup is running.

**History:** a manifest copy each time a document is closed, up to 30. Page files are shared, so a version only costs the pages that changed.

## 4. Undo

```swift
enum Change {
    case items(page: PageID, before: [Item], after: [Item])
    case ink(page: PageID, before: InkID, after: InkID)      // snapshots kept by the editor
    case pages(before: [PageRef], after: [PageRef])
    case paper(page: PageID, before: Paper, after: Paper)
}
```
- One list per document, 100 steps. A new change clears redo.
- Typing into one box, or one slide of a number, is one step.
- PencilKit's own undo is switched off for the canvas, so there is one order for everything. **Test on iPad.**

## 5. Math

```
"y = ax² − 3" -> tokens -> tree -> value with units -> text on the page
```

```swift
struct Quantity { var value: Double; var unit: Dimension; var shown: UnitName? }
enum LineResult { case empty, text, set(name: String, Quantity), answer(Quantity, exact: String?), function(Expression), error(MathError) }
struct NotebookMath { static func solve(_ lines: [String], degrees: Bool) -> [LineResult] }
```

- Lines are read top to bottom, then left to right. A name can be used only after it is set.
- Order: brackets, functions, powers (right to left), unary minus, multiply and divide, add and subtract. So `-2^2` is −4, and `8/2(2+2)` is 16.
- `ax` means a times x only if both letters are known. Otherwise it is an error, never a guess.
- Units keep length, mass and time. Adding metres to seconds is an error.
- Whole numbers and simple fractions are also shown exactly. Exact roots come later.
- Division by zero, overflow and undefined results give an error, never a number.
- **The mini app's `math.js` and its tests are the reference.** The Swift version must pass the same cases.

**Handwritten, next version:** `protocol MathReader { func read(_ strokes: [StrokeSample]) async throws -> [Reading] }`. You select ink and tap Solve. The reading goes through the same calculator. MyScript is tried first.

## 6. Search

- The index holds `document, page, source, text`. Sources: title, text, math, sticky note, PDF, handwriting.
- Matching ignores case and accents. All words must appear on the page.
- Titles rank first, then newest. Each result opens its page.
- The index is a cache. Delete it and it is rebuilt.
- **Handwriting** uses `PKStrokeRecognizer`: `indexableContent` fills the index, and `search(_:)` returns `strokes` and `bounds`, which draws the box around the match. **Test on iPad.**

## 7. Backup

```
objects/<checksum>          file contents, stored once and shared by all backups
snapshots/<seconds>.json    the list of files, written last
```
1. Read each document's list, then every file it and its versions need.
2. Store contents that are not there yet, and read each one back.
3. Write the snapshot. **Without it, there is no backup.**
4. Only then thin old ones: keep the newest of the last 7 days and 4 weeks. If this backup had missing files, nothing old is removed.
5. Once a week, check every stored file again and repair bad ones.

- **Any read or listing error stops the backup.** It never means "deleted".
- Restore checks everything in a waiting area first, then adds missing documents. It never overwrites.
- "Last good backup" and "last try" are shown separately.
- The folder is chosen with the system picker and remembered with a bookmark.

## 8. Tools (`EditorCore`)

```swift
enum Tool { case lasso, write(WritingKind), eraser, text, math, image, shape, sticky, laser, readOnly }
enum WritingKind { case pen, pencil, highlighter, tape }
struct WritingStyle { var colors: [RGBA]; var color: Int; var widths: [Double]; var width: Int }   // one per kind, up to 12 colors
```

| You see | How it is made |
|---|---|
| Ball, fountain, pencil, crayon, brush | `PKInkingTool` with `.pen`, `.fountainPen`, `.pencil`, `.crayon`, `.watercolor` |
| Calligraphy | `.reed` with an `azimuth` |
| Highlighter | `.marker` |
| Erasers | `PKEraserTool` with `.bitmap` and a width, or `.vector` |
| Erase only some tools | On eraser lift: strokes with a protected ink type are put back. **Test on iPad** |
| Draw and hold | Our timer and shape finder; the stroke becomes a `Shape` |
| Scribble to erase | Checked when a stroke ends; same test as the mini app |
| Lasso on ink | `PKLassoTool`, plus the canvas `selection` for our own menu |
| Lasso on objects | Our own hit test in the core |

The shape finder, scribble test, hit tests and tape logic are plain Swift and already proven in the mini app.

**Which bar shows what** is one table in the core, `BarLayout.items(for: width, compact: Bool)`. Tests check that every width fits and that Lasso, Writing and Eraser never drop out.

## 9. The editor on iPad

```
EditorScreen (SwiftUI)
  TabStrip · MainBar · ToolMenu · SidePanel
  PageHost (UIKit)
    PaperView      paper or PDF, sharp at any zoom      from OpenLeaf's PaperUIView
    ObjectsBelow   pictures
    InkCanvas      one PKCanvasView                     from OpenLeaf's canvas
    ObjectsAbove   text, math, graphs, stickies, shapes, tape
```

- **One page at a time in version 1**, swiping sideways, as Goodnotes' settings picture shows. OpenLeaf already does this with one canvas. The mini app scrolls continuously, which comes later.
- Zoom goes from the whole page up to 4x its fitted width.
- The canvas always works in page units, and zoom fits it to the screen. OpenLeaf instead rescales the ink when the iPad turns.
- Ink data is made on the main thread when a stroke ends, then checked and written in the background.
- Changing page: save the old page's ink first, then load the new one. The canvas always knows which page its ink belongs to.
- A read error shows a locked page. The canvas is never given an empty drawing in its place.

### Speed

| Part | Method | Limit |
|---|---|---|
| Ink | Nothing else runs while the Pencil is down | No dropped frames |
| Pages | Current page plus one each side ready | 3 pages in memory |
| PDF | Picture at screen size, sharp tiles only when zoomed | 3 pictures |
| Thumbnails | Made in the background, kept in memory | 50 MB |
| Library | Reads only small manifests; index kept in memory | 2,000 documents |
| Search and handwriting | Starts 4 seconds after writing stops; one page at a time | Low priority |
| Math | Only the lines on this page are solved again | Under 5 ms |

## 10. Screens

| Screen | Contents | Core it uses |
|---|---|---|
| Library | Sidebar, folder tree, grid, search, + New | `Library`, `SearchIndex` |
| New notebook | Live cover, paper, size | `Manifest` |
| Editor | Section 9 | `DocumentSession`, `EditorState`, `UndoList` |
| Pages panel | Thumbnails, bookmarks, move, delete | `DocumentSession` |
| Trash | Documents and pages; asks before deleting for good | `Library`, `DocumentStore` |
| Settings | Appearance, Pencil, backup, about | `Settings`, `BackupPlan` |

Colors, sizes and corner radii come from the spec's section 4, in one `Theme` file.

## 11. What is taken from OpenLeaf

From branch `gelistirme/faz-1`, commit `475306a`. Each file keeps a note of its origin.

| Ours | From | Changes |
|---|---|---|
| `PaperView` | `Canvas.swift`: `PaperUIView`, tile layers | Our papers, colors and page sizes |
| `InkCanvas` | `Canvas.swift`: `OpenLeafCanvas`, page turning | Remove notes, tape and pictures from the canvas; new save timing |
| Cover drawing | `CoverView.swift` | Our own designs |
| ZIP import | `ZipReader.swift` | Later version |
| Merge rules | `SyncMerge.swift` | Later version, with iCloud |

Storage, backup, search, undo, locks, bars and library screens are new.

## 12. Tests

| Area | Must prove |
|---|---|
| Saving | Stop at **every** step of a save, reopen, and get exactly the old or new version |
| Reading | Missing, damaged and unreadable each behave as in section 3 |
| Save clock | Steady writing for 60 seconds never leaves ink unsaved for more than 1 second before a save starts |
| Clean-up | Never removes a file that history, trash or a backup needs |
| Undo | Random changes, all undone, give the first version; all redone, give the last |
| Math | Every case in `mini/math.test.js`, plus random expressions compared with known answers |
| Search | Accents, several words, trash and deleted pages left out |
| Backup | An error at any step leaves the last good backup whole; back up, wipe, restore, compare |
| Bars | Fit at every iPad width |
| Shapes and scribble | Circles, boxes, lines, and normal writing that must not be erased |
| Format | An unknown item from a newer version survives open and save |

**These do not prove** that the real disk keeps data after power loss, or that the Apple screens compile. Those are on the Mac list.

## 13. On the Mac

The steps and the iPad checklist are in `../MAC.md`.

## 14. Order of work

1. Core: data, disk, saving, opening. 2. Math. 3. Undo, tools, bars, shapes. 4. Library, trash, search. 5. Backup. 6. iPad editor. 7. Library screens. 8. Review, then GitHub.
