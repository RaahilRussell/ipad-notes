# OpenLeaf code study: how it really works, and what we can reuse

**What this is.** A map of OpenLeaf's Swift code, made by reading every source file and every test.
**Not done.** Nothing was built or run. "Confirmed" below means "the code says so", not "seen on an iPad".

**How to read the references**
- `Canvas.swift:1541-1551` means that file in OpenLeaf's `main` branch, commit `a822e67` (folder `OpenLeaf/`, unless it is `WidgetShared.swift` in `Shared/`, `OpenLeafWidgets.swift` in `OpenLeafWidgets/`, or a test in `Tests/`).
- `faz-1:IndexFile.swift:11-21` means the unreleased fix branch `gelistirme/faz-1` (see next section).
- Audit numbers such as "audit 3" are the numbered findings in `audit/3-openleaf-reconciled-findings.md`.
- "Not confirmed" means I could not settle it by reading.

## Contents
- [The short answer](#the-short-answer)
- [1. Map of the code](#1-map-of-the-code)
- [2. Data model and files on disk](#2-data-model-and-files-on-disk)
- [3. Subsystems](#3-subsystems)
- [4. Performance: what it does and what it lacks](#4-performance-what-it-does-and-what-it-lacks)
- [5. Reuse table, every file](#5-reuse-table-every-file)
- [6. Bug table](#6-bug-table)
- [7. Spec features with no OpenLeaf code](#7-spec-features-with-no-openleaf-code)
- [8. Where the spec should change](#8-where-the-spec-should-change)
- [9. Open doubts](#9-open-doubts)

---

## The short answer

1. **Start from the branch `gelistirme/faz-1`, not from `main`.** It has 20 commits dated up to 18 December 2026 that are not merged or released. It fixes the worst data-loss and lock bugs. The rest of this study says which ones.
2. **Keep the canvas, the merge rules, the ZIP reader, the paper drawing and the backup idea.** They are the most careful parts.
3. **Replace the storage.** One file, `index.json`, holds every notebook, page, sticky note and tape. It is rewritten in full after each change (`Models.swift:637-641`). That does not suit 2,000 documents.
4. **Replace "one shared PDF per notebook".** Pages point to page numbers in a single `source.pdf`. This causes the wrong-page bug between iPads (audit 3), and makes the file grow forever (audit 14).
5. **The last seconds of ink are not safe.** Saving waits for a 0.4 second pause, and every new change restarts the wait (`Canvas.swift:1541-1551`). There is no maximum wait. The branch does not fix this.
6. **Very little compiles on Windows unchanged.** Only `InkIndex.swift` and the branch's `IndexFile.swift` look clean. `SyncMerge`, `SyncState`, `BackupEngine` and `ImportPlan` need small edits.

### The fix branch

| Fact | Detail |
|---|---|
| Name | `gelistirme/faz-1`, based on `a822e67` |
| Size | 42 files, 5,789 lines added, 261 removed (`git diff --stat`). Much of it is documents and translations |
| New code files | `IndexFile`, `OpenEditors`, `CoverWindow`, `Perf`, `Benchmark` |
| New documents | `ARCHITECTURE.md`, `TESTING.md`, `SECURITY.md`, `ROADMAP.md`, `DEVELOPMENT_STATUS.md` |
| What its developer has not tested | Several windows, and sync between two iPads, on real devices (its `DEVELOPMENT_STATUS.md` and `TESTING.md`) |

I read its differences from `main`. I did not run it.

---

## 1. Map of the code

```mermaid
flowchart TD
  Pencil["Pencil stroke"] --> Canvas["OpenLeafCanvas, a PKCanvasView"]
  Canvas -->|"0.4 s after the last change"| Coord["Canvas Coordinator"]
  Coord -->|"whole page as PKDrawing data"| Doc["DocumentView"]
  Doc --> Lib["Library, on the main thread"]
  Lib --> Cache["DrawingCache, 48 MB in memory"]
  Lib --> Store["NotebookStore, one serial queue"]
  Store --> Ink["page-id.drawing"]
  Store --> Index["index.json, the whole library"]
  Lib -->|"1.2 s"| Thumb["thumb.png"]
  Lib -->|"4 s"| Vision["Vision reads the page"]
  Vision --> InkJson["ink.json, text only"]
  InkJson --> Search["Library search"]
  PdfText["text.txt from PDF import"] --> Search
  Lib -->|"onChange"| Auto["AutoBackup, 60 s quiet or 300 s at most"]
  Auto --> Engine["BackupEngine"]
  Ink --> Engine
  Index --> Engine
  Engine --> Dest["iCloud folder or chosen folder"]
  Lib -->|"notifySync"| Snap["Snapshot and diff"]
  Snap --> Ctrl["SyncController, CKSyncEngine"]
  Ctrl <--> Cloud["Private iCloud database"]
  Ctrl --> Apply["SyncApply"]
  Apply --> Merge["SyncMerge, pure rules"]
  Merge --> Lib
```

**The path of one stroke, with references**

| Step | What happens | Where |
|---|---|---|
| 1 | PencilKit says the drawing changed | `Canvas.swift:1529` |
| 2 | Any waiting save is cancelled. A new one is set for 0.4 s later | `Canvas.swift:1541-1551` |
| 3 | The whole page is scaled back to page units and turned into data | `Canvas.swift:1169` |
| 4 | `Library.saveDrawing` checks the page still exists, updates the cache, queues the file | `Models.swift:521-530` |
| 5 | One background queue writes `<page>.drawing` | `Storage.swift:147-158` |
| 6 | The notebook's date changes, so all of `index.json` is written too | `Models.swift:469-473`, `Storage.swift:77-84` |
| 7 | Timers start for the thumbnail (1.2 s) and handwriting search (4 s) | `Models.swift:612-617`, `InkSearch.swift:75-80` |
| 8 | Backup and sync are told | `Models.swift:637-641` |

There is no database, no SwiftData and no outside package. The code is Swift 5 mode for iPad only, iPadOS 18 and later (`OpenLeaf.xcodeproj/project.pbxproj`).

---

## 2. Data model and files on disk

### Files

```
Documents/OpenLeaf/
  index.json                      every notebook, page, sticky note, image position and tape
  folders.json                    flat list of folders
  index-kurtarma-<time>.json      copy of an index that could not be fully read
  Defterler/<notebook id>/
    <page id>.drawing             PencilKit data for one page
    source.pdf                    every PDF page this notebook uses
    text.txt                      text taken from an imported PDF
    ink.json                      text read from handwriting, this iPad only
    img-<id>.jpg                  pictures (date stamps are PNG data with a .jpg name)
    thumb.png                     cover picture
  Sablonlar/<id>.pdf, index.json  your own templates
```

Paths are set in `Storage.swift:27-50`, `PageImages.swift:76` and `UserTemplates.swift:8-46`.

**Outside that folder**

| Place | Content | Where |
|---|---|---|
| Application Support `OpenLeaf-Esitleme/` | Sync state: `meta`, `notebooks`, `pages`, `folders`, `fields`, `engine`, `refetch`, `placeholders`, `redirects` (all `.json`) | `SyncState.swift:44-61` |
| Application Support `yedek-durum-<place>.json` | What was already copied to the backup | `AutoBackup.swift:222-225` |
| Keychain | A salted hash of the PIN, this device only | `PinLock.swift:25-33` |
| UserDefaults | Last pen for each notebook, last page, lock setting, wrong-PIN count | `DocumentView.swift:796`, `PinLock.swift:124-130` |
| App group `widget.json` | Recent notebooks for the widget | `WidgetShared.swift:8-13` |
| Backup place | `Yedekler/<device>/` in iCloud, or `OpenLeaf Yedekleri/<device>/` in a folder | `AutoBackup.swift:191-219` |

### Types

| Type | Fields | Where |
|---|---|---|
| `Notebook` | `id, title, subtitle, kind, cover, paper, size, pages, favorite, trashed, created, modified, pdfFile, pdfAspect, folder, locked, templatePages` | `Models.swift:185-211` |
| `Page` | `id, pdfPage, notes, images, tapes, bookmarked, syncMark` | `Models.swift:111-153` |
| `Folder` | `id, name, created`. No parent, so one level only | `Models.swift:260-264` |
| `StickyNote` | `id, x, y, w, h, text, color, ink` | `StickyNotes.swift:30-51` |
| `PageImage` | `id`, file name, position, `locked` | `PageImages.swift:7-27` |
| `Tape` | `id, x, y, w, h, color` | `Tapes.swift:52-80` |
| `InkIndex` | Per page: a key (file size and date) and the text | `InkIndex.swift:5-14` |
| `SyncNotebookMeta`, `SyncPageMeta`, `SyncItem`, `SyncFolderMeta` | Copies used for comparing and merging. Ink appears only as a hash | `SyncMerge.swift:10-54` |

- A page is always 768 units wide. A whiteboard is a fixed 2400 x 1800 sheet, so it is not infinite (`Models.swift:214-220`).
- Every page has its own permanent ID. That matches our spec.
- **Sticky note ink is stored inside `index.json`** (`StickyNotes.swift:38-39`), so handwriting on notes makes the index bigger.
- `templatePages` is a set of page numbers inside `source.pdf`. The code comment itself says it is not synced (`Models.swift:205-207`).
- `index.json` has **no format version**. Our spec asks for one.

### What happens when a read fails

| What cannot be read | What `main` does | Risk |
|---|---|---|
| `index.json` missing **or** unreadable | Both give `nil`; then an empty library is **saved over it** (`Storage.swift:58`, `Models.swift:342-351`) | **All notebooks vanish from the list.** Fixed on the branch |
| `index.json` opens but is damaged | Copy kept aside, library opens empty (`Storage.swift:59-62`) | Page files stay on disk, but nothing rebuilds the list |
| One damaged notebook in it | Copy kept aside, that notebook skipped (`Storage.swift:63`, `Models.swift:164-183`) | Good idea, worth copying |
| One unknown sticky note, image or tape | Dropped with no message (`Models.swift:142-152`) | Opening data from a newer version loses it at the next save |
| `folders.json` | Empty list, no copy kept (`Storage.swift:104-109`) | Folder names lost at the next save |
| `<page>.drawing` cannot be read | Treated as an empty page (`Storage.swift:142-145`) and cached (`Models.swift:508-514`) | **Next stroke replaces the old ink.** Fixed on the branch |
| `<page>.drawing` cannot be decoded | Blank canvas (`Canvas.swift:1137-1141`) | Same |
| `source.pdf` | An empty PDF (`DocumentView.swift:189`) | Blank pages until reopened |
| Sync state | Treated as empty (`SyncState.swift:63-76`) | Merges lose their common starting point |

The dangerous lines:

```swift
// Models.swift:342-351
if let list = store.loadIndex() {
    notebooks = list
} else if let migrated = LegacyMigration.migrate(into: store) {
    notebooks = migrated
    save()
    notebooks.forEach { scheduleThumbnail($0.id, delay: 0.5) }
} else {
    notebooks = []
    save()
}
```

**The branch's answer, worth copying:** four separate outcomes, `missing`, `loaded`, `corrupt` and `unreadable` (`faz-1:IndexFile.swift:11-21`), plus a last good copy of the index (`faz-1:IndexFile.swift:26-50`).

### Writing
- All library writes go through one serial queue and use `.atomic`: a new file is written, then swapped in (`Storage.swift:77-84`, `Storage.swift:147-158`).
- A failed write only adds to a counter and sends a message (`Storage.swift:91-96`). The file is not tried again until the next change.
- OpenLeaf never reads a file back to check it.
- OpenLeaf never calls `fsync` itself. Apple's open-source Foundation does call it inside `Data.write` ([Data+Writing.swift](https://github.com/swiftlang/swift-foundation/blob/main/Sources/FoundationEssentials/Data/Data%2BWriting.swift)). Whether that is enough for a dead battery is **Not confirmed**.

---

## 3. Subsystems

### 3.1 Canvas (`Canvas.swift`, 1,881 lines)

**How it works**
- There is one `PKCanvasView`. Turning a page swaps its content (`Canvas.swift:1226-1227`, `Canvas.swift:1461-1490`).
- Layers from bottom to top: paper or PDF, images, ink, tapes, sticky notes.
- Paper is drawn by code, so it stays sharp and costs no storage (`Canvas.swift:7-17`).
- PDF pages show as a full-page bitmap. When zoomed past 1.01, sharp tiles are drawn on top (`Canvas.swift:311-321`, `Canvas.swift:83-105`).
- Drawing is saved in page units, so rotation and Split View do not change the notes (`Canvas.swift:1101-1120`, `Canvas.swift:1169`).

```swift
// Canvas.swift:1541-1551, the save timer
work?.cancel()
let item = DispatchWorkItem { [weak self, weak c] in
    guard let self, let c else { return }
    self.work = nil
    guard !self.pageChangeDeferred else { return }   // comment line left out
    self.changedSinceSave = false
    self.parent.onChange(pid, c.canonicalData)
}
work = item
DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: item)
```

**Good**
- If ink arrives from another iPad while you are writing, your stroke goes to a conflict copy (`Canvas.swift:1634-1648`, `Canvas.swift:1671-1685`).
- If the open page is deleted elsewhere while the pen is down, the ink is saved as a rescued page (`Canvas.swift:1596-1631`, `DocumentView.swift:766-780`).
- The pen can be blocked so it does not erase ink hidden under tape (`Canvas.swift:611-615`).
- The Pencil squeeze, page curl, eraser ring and two-finger undo are already worked out.

**What breaks or falls short**

| Problem | Where |
|---|---|
| No maximum wait on saving. If changes keep arriving less than 0.4 s apart, nothing is written | `Canvas.swift:1541-1551` |
| The whole page is converted on the main thread at each save. Cost grows with ink on the page | `Canvas.swift:1548`, `Canvas.swift:1169` |
| A PDF page not yet in memory is drawn on the main thread at a page turn | `Canvas.swift:249-273` |
| It prepares neighbours in **PDF order**, not notebook order. Useless after reordering or inserting pages | `Canvas.swift:301-308` |
| After loading ink, the drawing is emptied and set again 0.6 s later to work around a PencilKit display fault | `Canvas.swift:1147-1167` |
| Undo history is cleared at each page turn | `Canvas.swift:1480` |
| Moving, locking or deleting an image cannot be undone. Only tape changes register undo | `Canvas.swift:834-863`, `Canvas.swift:650-657` |
| Zoom is 1x to 4x. Our spec wants 50% to 800% | `Canvas.swift:1311-1312` |

**At 500 pages:** page count hardly matters here, because only one page is live. Ink per page matters more. Continuous scrolling would need a different design; the branch's own roadmap says to prototype it first.

### 3.2 Document screen and tools (`DocumentView.swift`, 1,547 lines)

- Tools: pen, highlighter, tape, eraser and lasso (`DocumentView.swift:6-35`). Six pens map to PencilKit inks (`DocumentView.swift:37-68`). Two eraser modes (`DocumentView.swift:71-75`).
- The open page is tracked by its ID, so it stays put when pages are reordered or synced (`DocumentView.swift:199-206`, `DocumentView.swift:386-399`). **Copy this.**
- The PDF is opened once, on first show (`DocumentView.swift:186-190`). A PDF that arrives later by sync is not picked up (audit 4).
- Each notebook remembers one pen (`DocumentView.swift:796-806`). The setting is never deleted.
- The file mixes screens, tools, saving and PDF logic. Our layout differs (tabs, two bars, split view), so the screen should be rewritten and the small ideas carried over.

### 3.3 Library and storage (`Models.swift`, `Storage.swift`)

- `Library` is one object on the main thread, holding every notebook in memory.
- Each change goes through `update`, then `save` (`Models.swift:469-473`, `Models.swift:637-641`).

```swift
// Models.swift:637-641
func save() {
    store.writeIndex(notebooks)
    onChange?()
    notifySync()
}
```

**Good:** one queue for all writes; per-page ink files; skipping damaged entries; new page IDs when duplicating (`Models.swift:494-499`).

**At 2,000 documents**
- Each saved stroke rewrites the entry of every page in the library. My own arithmetic: 2,000 documents of 50 pages is 100,000 page records. Each needs at least a 36-character ID, so that is over 3.6 million characters before anything else.
- Typing in a sticky note saves on each keystroke (`StickyNotes.swift:261-264`). Dragging a page in the overview saves at each step (`PageOverview.swift:288-294`).
- Finding a notebook is a scan of the list each time (`Models.swift:377`).
- The branch skips index writes that are already out of date. It still writes the full library each time.

**Better for us:** one `info.json` per document, plus an SQLite index that can be rebuilt. That is already in spec section 21, and this code supports the choice.

### 3.4 PDF (`PDFSupport.swift`, `PDFContents.swift`)

- Import copies the file, makes one `Page` per PDF page, and extracts text in the background (`PDFSupport.swift:16-59`).
- Adding pages appends them to the notebook's own `source.pdf` (`PDFSupport.swift:81-123`).
- Links and the contents list work, including after a merge (`PDFContents.swift:21-38`, `PDFContents.swift:52`, `PDFSupport.swift:100`).
- Export draws each page again (`PDFSupport.swift:366-383`).

**Good:** writes to a side file, then swaps (`PDFSupport.swift:103-113`). Thumbnails use a separate copy of the PDF on their own queue (`PDFSupport.swift:260-265`).

**What breaks**

| Problem | Where |
|---|---|
| If `source.pdf` cannot be opened, it is silently replaced by one with only the new pages | `PDFSupport.swift:91` |
| Adding one page rewrites the whole PDF. With sync on, the changed file is a new upload | `PDFSupport.swift:91-110`, `LibrarySync.swift:44-45` |
| Two adds at once share a temp file name and can lose pages | `PDFSupport.swift:106` |
| Ink is exported as a 2x picture, not as lines. Zooming the PDF shows pixels | `PDFSupport.swift:217-219` |
| Export runs on the main thread, and write errors are ignored | `PDFSupport.swift:366-383` |
| All exported pages use the notebook's size. A differently shaped PDF page gets margins | `PDFSupport.swift:368`, `PDFSupport.swift:150-154` |
| Search text stops after about 400,000 characters, and recounts all the text for every page | `PDFSupport.swift:130-136` |

**Correct design:** keep each imported PDF as its own unchanged file. A page stores the file's ID plus a page number.

### 3.5 Images, sticky notes, tape and stamps

| Part | How | Good | Weak |
|---|---|---|---|
| Images | Shrunk to 2048 px, saved as JPEG (`PageImages.swift:56-70`) | Duplicated pages share the file | No crop or rotation. Unused files are deleted at once, on the main thread (`PageImages.swift:95-103`) |
| Sticky notes | Text plus their own small PencilKit canvas | Works at any zoom | Saved on every change, with no delay (`StickyNotes.swift:196-202`, `StickyNotes.swift:261-264`) |
| Tape | A straight drag gives a strip, a diagonal drag gives a box (`Tapes.swift:70-79`) | Covers the ink, can be undone | Always closed again when the page reopens (`Tapes.swift:51`) |
| Date stamp | Drawn as a transparent picture (`DateStamp.swift:52-67`) | Changes color in dark mode | It is a picture, not text |

### 3.6 Templates and covers (`Templates.swift`, `UserTemplates.swift`, `CoverView.swift`)
- Built-in papers and covers are drawn by code. They are small, sharp and easy to extend.
- Your own templates are one-page PDFs or pictures (`UserTemplates.swift:110-126`). Applying one appends it to `source.pdf`. Old ones are never removed (`UserTemplates.swift:144-155`).
- Templates are stored outside the notebooks folder, and neither backup copies them (`Backup.swift:43-60`, `BackupEngine.swift:96-108`).

### 3.7 Search (`InkSearch.swift`, `InkIndex.swift`)

- Four seconds after writing stops, Vision reads a picture of each changed page (`InkSearch.swift:24-60`, `InkSearch.swift:75-112`).
- Results go to `ink.json`, keyed by file size and date, so unchanged pages are skipped (`InkIndex.swift:18-50`).
- Search checks each notebook in turn, on the main thread (`Models.swift:380-387`).
- "Copy as text" uses Apple's newer `PKStrokeRecognizer` on iPadOS 27 (`HandwritingText.swift:9-23`). **Search does not use it yet.**

**Good:** the key idea avoids needless work, old text stays searchable until new text is ready, and the logic is tested.

**At 2,000 documents**
- Every launch visits every notebook and asks for the date of every page file, one by one, on the same queue that saves ink (`InkSearch.swift:83-94`, `Storage.swift:193-199`).
- Each key typed in search scans all text.
- A scanned PDF has no text, so extraction runs again on the main thread at the first search after each launch (`Models.swift:389-399`).
- Results are whole notebooks. No page number or word position is stored, so "jump to the word" cannot be built on this data.
- Text of locked notebooks is written to `ink.json` too (`InkSearch.swift:83-85`).

### 3.8 Backup (`BackupEngine.swift`, `AutoBackup.swift`, `Backup.swift`)

- Automatic backup runs after 60 quiet seconds, or after 300 seconds of steady writing (`AutoBackup.swift:131-134`, `AutoBackup.swift:385-395`).
- It copies only changed files, removes deleted ones, and writes the index last (`BackupEngine.swift:99-136`, `BackupEngine.swift:147-180`).
- Restore only adds notebooks that are missing (`AutoBackup.swift:499-524`). That matches our spec.

**Good:** interrupted backups continue later; notebooks missing locally are kept in the backup unless you deleted them (`BackupEngine.swift:83-87`); each iPad has its own folder.

**What breaks**
- It is **one mirror, with no older copies**. A mistake is copied to the backup within minutes.
- If the notebook folder exists but cannot be listed, the list comes back empty and the backup copies are deleted (`BackupEngine.swift:130-134`, `BackupEngine.swift:262-263`).
- Copies are not checked after writing.
- Manual backup holds the whole library in memory (`Backup.swift:43-60`).

### 3.9 iCloud sync (`LibrarySync`, `SyncApply`, `SyncController`, `SyncMerge`, `SyncRecords`, `SyncState`)

- `Library` is turned into a snapshot. The difference from the last snapshot is sent (`LibrarySync.swift:153-159`, `SyncMerge.swift:88-110`).
- Apple's `CKSyncEngine` does the network part (`SyncController.swift`).
- Merging compares three versions: the last synced, this iPad's and the server's.

```swift
// SyncMerge.swift:209-214
static func resolveInk(base: String?, local: String?, server: String?) -> InkResolution {
    if local == server { return .same }
    if local == base { return .takeServer }
    if server == base { return .takeLocal }
    return .keepBoth
}
```

**Good (the best-designed part)**
- The rules are plain functions with no network code, and have the largest test file.
- "Keep both" makes a marked copy of the page (`SyncApply.swift:398-401`, `LibrarySync.swift:361-387`).
- A page deleted on one iPad and changed on another is rescued (`SyncMerge.swift:240-242`, `LibrarySync.swift:390-413`).
- Deletes are held back until a fetch has finished (`SyncController.swift:57-60`).
- If an incoming change cannot be written to disk, sync does not mark it as done (`Storage.swift:98-100`).

**What breaks**
- It works on **whole pages of ink**. Our spec says "per page and stroke". No code here merges strokes.
- Files have no "keep both". The local PDF wins on conflict (`SyncApply.swift:288-291`), and a fetched PDF replaces the local one with no check for local changes (`SyncApply.swift:411-414`).
- If the same sticky note, tape or image is edited on two iPads, the server's version wins, by the branch's own notes.
- On `main`, each save builds a snapshot of the whole library on the main thread (`LibrarySync.swift:153-159`). The branch waits 0.4 s and sends one snapshot for the group.
- During a big first sync, each incoming page rewrites the whole index (`LibrarySync.swift:203-206`, `LibrarySync.swift:263`).

### 3.10 Locks (`PinLock.swift`, `PinCode.swift`, `AppLock.swift`, `NotebookLock.swift`)

- The PIN is stored as a slow salted hash with 200,000 rounds (`PinCode.swift:16-51`). Wrong tries wait 30 s, 1, 5, then 15 minutes (`PinCode.swift:61-69`). Good choices.
- **Locks only hide things. Nothing is encrypted.** The files stay readable by anything that can read the app's folder.
- On `main`, several paths skip the check: setting a first PIN, turning the app lock off, renaming, trashing, and manual backup (section 6).

**For us:** reuse the PIN screen and waiting times. Write the real lock new, with CryptoKit encryption and a recovery key.

### 3.11 Import (`ZipReader.swift`, `BulkImport.swift`)

- `ZipReader` reads large ZIPs in pieces, checks each file, limits unpacked size, and refuses paths that escape the folder (`ZipReader.swift:134-170`, `ZipReader.swift:181-191`).
- `ImportPlan` turns a folder or ZIP into a list of PDFs. First-level folders become folders (`BulkImport.swift:14-72`). Deeper folders are flattened. With nested folders in our app, keep the full path instead.

**Good:** useful on day one for bringing in a Goodnotes PDF export.

### 3.12 Widgets, shortcuts and the rest
- Small and medium widgets, a control, home-screen icon actions and Siri shortcuts exist.
- The shortcut list reads `index.json` strictly. One damaged entry empties the whole list (`AppIntents.swift:20-26`).

---

## 4. Performance: what it does and what it lacks

| Technique | How | Where | Keep? |
|---|---|---|---|
| Ink cache | Up to 48 MB, oldest page out first | `Models.swift:668-719` | Idea yes. It finds entries by scanning a list |
| PDF bitmap cache | 3 pages per canvas | `Canvas.swift:155-156`, `Canvas.swift:229-241` | Yes |
| Neighbour pages ready early | One before, one after, in the background | `Canvas.swift:301-308` | Yes, with the branch's notebook order |
| Tiles when zoomed | Only past 1.01x | `Canvas.swift:311-321` | Yes |
| Timers | Ink 0.4 s, thumbnail 1.2 s, search 4 s, backup 60 s | `Canvas.swift:1551`, `Models.swift:612`, `InkSearch.swift:75`, `AutoBackup.swift:132` | Yes, add a maximum wait to ink |
| Background queues | Storage, thumbnails, PDF text, Vision, backup | `Models.swift:633`, `PDFSupport.swift:61`, `InkSearch.swift:115` | Yes |
| Lazy grids | Library and page overview | `LibraryView.swift:563`, `PageOverview.swift:58` | Yes |
| Cheap change number per page | Avoids hashing ink to see if a thumbnail is old | `Models.swift:516-518` | Yes |
| One notice for a batch import | Avoids a snapshot per file | `LibrarySync.swift:161-170` | Yes |

**What it lacks**
1. A maximum wait on ink saving.
2. A database, or one small file per document.
3. Search off the main thread.
4. PDF opening and export off the main thread.
5. A limit on the overview's thumbnail cache (`PageOverview.swift:313`), and ink reads off the main thread there (`PageOverview.swift:333`).
6. A cheap thumbnail key. Each visible cell encodes all its notes to JSON on each redraw, including note ink (`PageOverview.swift:319-321`).
7. A quick exit. Going to the background draws all waiting thumbnails and blocks until done (`Models.swift:644-651`).

**The branch developer's own measurements** (from its `DEVELOPMENT_STATUS.md` and `TESTING.md`, iPad Pro 11 M4, 45 notebooks, 1,234 pages; not checked by us):

| Test | Before | After |
|---|---|---|
| 20 saves with sync on | 277 ms | 14.6 ms |
| Main-thread cost of one save | 13.6 ms | 0.03 ms |
| Drawing one full PDF page | about 22 ms | about 22 ms, but off the main thread at page turns |

That test library is far smaller than our 2,000-document target.

---

## 5. Reuse table, every file

**Reuse** = take as is. **Adapt** = keep the core and change parts. **Rewrite** = use only as an example.
**Windows** = could it compile with Swift on Windows using only Foundation?

### What Windows Swift really has

| API in OpenLeaf | On Windows | Source |
|---|---|---|
| `FileManager.replaceItemAt` | **Marked "Not yet implemented"; calling it stops the program** | [FileManager.swift](https://github.com/swiftlang/swift-corelibs-foundation/blob/main/Sources/Foundation/FileManager.swift) |
| `Data.write(options: .atomic)` | Has Windows code, which writes a side file and renames it | [Data+Writing.swift](https://github.com/swiftlang/swift-foundation/blob/main/Sources/FoundationEssentials/Data/Data%2BWriting.swift) |
| `NSFileCoordinator` | No such file in the open-source Foundation | [Sources/Foundation](https://github.com/swiftlang/swift-corelibs-foundation/tree/main/Sources/Foundation) |
| `startAccessingSecurityScopedResource` | Marked "Darwin-specific", so Apple only | [URL.swift](https://github.com/swiftlang/swift-foundation/blob/main/Sources/FoundationEssentials/URL/URL.swift) |
| `isExcludedFromBackup` | "Not supported outside of Apple OSes" | [NSURL.swift](https://github.com/swiftlang/swift-corelibs-foundation/blob/main/Sources/Foundation/NSURL.swift) |
| `localizedStandardContains`, `localizedStandardCompare` | Present | [NSStringAPI.swift](https://github.com/swiftlang/swift-corelibs-foundation/blob/main/Sources/Foundation/NSStringAPI.swift) |
| `CryptoKit` | Replacement: Swift Crypto. Its README names **ARM64** Windows; ordinary 64-bit Intel/AMD is Not confirmed | [swift-crypto](https://github.com/apple/swift-crypto) |
| `autoreleasepool` | Apple only; a Foundation comment says other platforms lack it | [FileManager.swift](https://github.com/swiftlang/swift-corelibs-foundation/blob/main/Sources/Foundation/FileManager.swift) |
| `String(localized:)` | Not confirmed for released toolchains. Keep display text out of the core | |
| `Compression`, `CommonCrypto`, `Security`, `os`, `CloudKit`, `PDFKit`, `PencilKit`, `UIKit`, `SwiftUI`, `Vision` | Apple frameworks, not part of Swift for Windows | |

No Windows compile was tried, because Swift is not installed here.

### Core files

| File | Lines | Verdict | Why | Imports | Windows |
|---|---|---|---|---|---|
| `InkIndex` | 63 | Adapt | Good "skip unchanged pages" logic. Add word positions | Foundation | **Yes** |
| `SyncMerge` | 408 | Adapt | Best rules in the app, well tested. Change to our types and file IDs | Foundation, CryptoKit | After swapping SHA-256 (`SyncMerge.swift:84`, `SyncMerge.swift:390`) |
| `SyncState` | 265 | Adapt | Clean. Split its big files for a large library | Foundation | Yes, once `SyncMerge` compiles |
| `BackupEngine` | 341 | Adapt | Good base. Add history, checks and safe listing | Foundation | After replacing `NSFileCoordinator` and `replaceItemAt` (`BackupEngine.swift:299`, `BackupEngine.swift:321-340`), and one link to `NotebookStore` (`BackupEngine.swift:49`) |
| `BulkImport` | 169 | Adapt | Planner is good. Keep nested folders | Foundation | Planner yes, with `ZipReader.isJunk` moved. The rest is already behind `#if canImport(UIKit)` (`BulkImport.swift:88`) |
| `ZipReader` | 261 | Reuse | Careful and tested | Foundation, Compression | No. Needs another unzip library and no `autoreleasepool` (`ZipReader.swift:142-151`) |
| `Storage` | 291 | Rewrite | Single index does not scale. Keep the queue, atomic writes and error counter | Foundation | After small cuts: `isExcludedFromBackup` (`Storage.swift:217`) and the model types |
| `Models` | 719 | Rewrite | Mixes data, display names, cache and app logic. Keep `LossyList` | SwiftUI, Observation | Only the data types, moved to their own file |
| `LibrarySync` | 518 | Rewrite | Tied to `Library`. Keep the conflict-copy and rescue steps | Foundation | No. Extends `Library`; also uses `syncLog`, a hidden `os.Logger` (`LibrarySync.swift:97`, `SyncController.swift:28`) |
| `SyncRecords` | 151 | Adapt | Simple record mapping | Foundation, CloudKit | No |
| `SyncApply` | 597 | Adapt | Handles many odd cases. Needs file conflicts | Foundation, CloudKit | No |
| `SyncController` | 562 | Adapt | Working `CKSyncEngine` example | Foundation, CloudKit, os | No |
| `PinCode` | 88 | Adapt | Good hash and waits. Fix the clock trick | Foundation, CommonCrypto, Security | Only `PinAttempts` |
| `PDFContents` | 116 | Reuse | Contents list and links, tested | Foundation, PDFKit | No |

### Drawing and page files

| File | Lines | Verdict | Why | Imports | Windows |
|---|---|---|---|---|---|
| `Canvas` | 1,881 | Adapt | The most valuable iPad code. Split it, fix saving, add zoom range | SwiftUI, PencilKit, PDFKit | No |
| `DocumentView` | 1,547 | Rewrite | Our layout is different. Keep the open-page tracking | SwiftUI, PencilKit, PDFKit, PhotosUI | No |
| `PDFSupport` | 421 | Adapt | Keep drawing and thumbnails. Replace append and export | SwiftUI, PDFKit, PencilKit, UniformTypeIdentifiers | No |
| `PageImages` | 257 | Adapt | Fix transparency, cleanup and undo. Add crop | SwiftUI, UIKit | Only the `PageImage` data |
| `StickyNotes` | 348 | Adapt | Good note view. Add a save delay | SwiftUI, UIKit, PencilKit | Only the `StickyNote` data |
| `Tapes` | 195 | Adapt | Good shape logic. Add patterns and saved state | SwiftUI, UIKit | Only the `Tape` data |
| `Templates` | 219 | Adapt | Good papers. Translate, fit our colors | SwiftUI, UIKit | No |
| `UserTemplates` | 336 | Adapt | Keep the picker. Store templates as separate files | SwiftUI, PhotosUI, PDFKit, UniformTypeIdentifiers | No |
| `PageOverview` | 345 | Adapt | Lacks multi-select. Fix the drag saving | SwiftUI, PDFKit, UniformTypeIdentifiers | No |
| `InkSearch` | 116 | Rewrite | Move to stroke recognition with positions. Keep Vision as fallback | UIKit, PencilKit, Vision | No |
| `HandwritingText` | 45 | Reuse | Short, uses the iPadOS 27 recognizer | UIKit, PencilKit | No |
| `DateStamp` | 68 | Adapt | Works. Better as real text later | UIKit, PencilKit | No |
| `Highlighter` | 61 | Adapt | Color list only | SwiftUI, UIKit | No |
| `PenColors` | 376 | Adapt | Good color picker and recent colors | SwiftUI, PencilKit | Only the color sums |
| `QuickPalette` | 185 | Adapt | Good Pencil squeeze menu | SwiftUI | No |

### Library, lock and app files

| File | Lines | Verdict | Why | Imports | Windows |
|---|---|---|---|---|---|
| `LibraryView` | 965 | Rewrite | Our library has nested folders and another layout | SwiftUI, StoreKit, UniformTypeIdentifiers | No |
| `CoverView` | 331 | Adapt | 14 covers drawn by code. Choose which suit us | SwiftUI | No |
| `NewNotebookSheet` | 179 | Rewrite | Our sheet has more choices and remembers the last | SwiftUI | No |
| `Theme` | 154 | Rewrite | We have our own colors and type | SwiftUI, UIKit | No |
| `AutoBackup` | 596 | Adapt | Good timing. Add copies by day and week | SwiftUI, UIKit | No |
| `AutoBackupView` | 206 | Adapt | Settings screen | SwiftUI, UniformTypeIdentifiers | No |
| `Backup` | 131 | Rewrite | Holds everything in memory | SwiftUI, UniformTypeIdentifiers | No |
| `SyncView` | 104 | Adapt | Shows sync state | SwiftUI | No |
| `PinLock` | 456 | Adapt | Take the branch version | SwiftUI, LocalAuthentication, Security | No |
| `AppLock` | 126 | Adapt | Take the branch version, with its separate cover window | SwiftUI, LocalAuthentication | No |
| `NotebookLock` | 65 | Rewrite | Must decrypt, not only ask | SwiftUI, LocalAuthentication | No |
| `OpenLeafApp` | 91 | Rewrite | Small start-up file | SwiftUI | No |
| `AppIntents` | 93 | Adapt | P5. Make reading tolerant | AppIntents, WidgetKit, UIKit | No |
| `QuickActions` | 115 | Adapt | Take the branch version | UIKit | No |
| `WidgetShared` | 80 | Adapt | P5 | Foundation, AppIntents | No |
| `OpenLeafWidgets` | 167 | Adapt | P5 | WidgetKit, SwiftUI, AppIntents | No |
| `Onboarding` | 334 | Rewrite | One user; hardly needed | SwiftUI | No |
| `WhatsNew` | 106 | Rewrite | Not needed at first | SwiftUI | No |
| `MigrationGuide` | 68 | Rewrite | Fixed help text | SwiftUI | No |
| `PrivacyView` | 81 | Rewrite | Fixed text about OpenLeaf | SwiftUI | No |

### Files only on the fix branch

| File | Verdict | Why | Windows |
|---|---|---|---|
| `IndexFile` | Reuse | Safe reading with a last good copy | Looks clean: Foundation only. Its error-code test needs checking on Windows |
| `OpenEditors` | Adapt | One notebook in one window | No |
| `CoverWindow` | Reuse | Lock screen above every sheet | No |
| `Perf`, `Benchmark` | Adapt | Ready-made speed measurements | No |

### Tests

These are small scripts with their own `check` function, not XCTest. There is no automatic run (no `.github` folder).

| Test | Lines | Covers | Verdict | Windows |
|---|---|---|---|---|
| `SyncCheck` | 497 | Merge rules, sync state | Reuse with our types | Yes, once `SyncMerge` compiles |
| `BackupEngineCheck` | 272 | Backup and restore | Reuse. **Does not build as documented on `main`**, because `BackupEngine.swift:49` needs `NotebookStore`; the branch fixes it | After the engine is adapted |
| `ZipReaderCheck` | 305 | ZIP reading, memory use | Reuse on the Mac | No: uses Mac tools and Mac memory calls |
| `ImportPlanCheck` | 105 | Folder planning | Reuse | After splitting off `ZipReader` |
| `InkIndexCheck` | 55 | Skip-unchanged logic | Reuse | **Yes** |
| `PinCheck` | 60 | PIN hash and waits | Adapt | Only the waiting part |
| `PDFContentsCheck` | 215 | Contents and links | Reuse on the Mac | No |
| `SyncRecordsCheck` | 62 | CloudKit records | Reuse on the Mac | No |
| `IndexFileCheck` (branch) | 143 | Safe index reading | Reuse | Likely; Not confirmed |

Nothing tests the canvas, the screens, live sync, or being killed during a save.

---

## 6. Bug table

**Branch** column: does `gelistirme/faz-1` fix it? "Fixed" means the code change is there. It was not run.

### The 17 audit findings, rechecked

| Audit | Bug | Where | How to trigger | Correct design | Branch |
|---|---|---|---|---|---|
| 1 | First PIN is set with no check, then opens all locked notebooks. **Confirmed** | `LibraryView.swift:166-168`, `PinLock.swift:154-158` | Turn on the PIN in an open app | Ask for Face ID or passcode first | Fixed |
| 2 | Same page in two windows: last save wins. **Confirmed in code** | `Canvas.swift:1433-1437`, `Canvas.swift:1548` | Write in both windows | One live copy per document | Fixed another way: one window per notebook |
| 3 | Pages point to the wrong PDF page after changes on two iPads. **Confirmed in code** | `SyncApply.swift:288-291`, `SyncApply.swift:411-414` | Add different PDFs offline on two iPads | Each PDF is its own file with an ID | **Not fixed** |
| 4 | Pages blank until reopened. **Confirmed** | `DocumentView.swift:186-190`, `LibrarySync.swift:296-302` | Open a notebook before its PDF has synced | Watch the file and reload | **Not fixed** |
| 5 | Unreadable PDF replaced by a new one. **Confirmed** | `PDFSupport.swift:91` | Add a page while `source.pdf` cannot be opened | Stop and report | Fixed |
| 6 | Transparent images get no white background. **Code confirmed; black result Not confirmed** | `PageImages.swift:62-68` | Insert a transparent PNG | Keep PNG | **Not fixed** |
| 7 | "Delete forever" has no question. **Confirmed** | `LibraryView.swift:687` | Tap it in Trash | Ask, and unlock first | Fixed |
| 8 | Template pages not known on a second iPad. **Confirmed** | `Models.swift:205-207`, `LibrarySync.swift:44-54` | Change paper on the second iPad | Store the template on the page itself | **Not fixed** |
| 9 | Manual backup built in memory. **Confirmed; crash Not confirmed** | `Backup.swift:43-60` | Large library | Write file by file | Partly: off the main thread, still in memory |
| 10 | Tests cover logic only. **Confirmed** | `Tests/` | | Kill-during-save and screen tests | One more test |
| 11 | Locked title in the icon menu. **Confirmed** | `OpenLeafApp.swift:58-60`, `QuickActions.swift:53-59` | Hold the app icon | Hide it | Fixed |
| 12 | Locks do not encrypt; handwriting text stored plainly. **Confirmed** | `InkSearch.swift:83-112`, `Storage.swift:206-220` | Read the app's files | Encrypt all of it | **Not fixed** |
| 13 | Moving the clock forward skips the wait. **Confirmed** | `PinCode.swift:71-87` | Change the date | Use time since start-up as well | **Not fixed** |
| 14 | `source.pdf` keeps growing. **Confirmed** | `UserTemplates.swift:144-155` | Change template often | Separate files, clean up unused | **Not fixed** |
| 15 | Failed template gives no message. **Confirmed** | `LibraryView.swift:283-285` | Damaged template | Show the error | **Not fixed** |
| 16 | Duplicated page not searchable at once. **Confirmed** | `Models.swift:572-591` | Duplicate, then search | Index after any page change | **Not fixed** |
| 17 | Undo lost at page turn; images have no undo. **Confirmed** | `Canvas.swift:1480`, `Canvas.swift:834-863` | Turn the page, then undo | One undo list per document | **Not fixed** |

### New bugs found in this study

| # | Bug | Where | How to trigger | Correct design | Branch |
|---|---|---|---|---|---|
| **A** | Unreadable index is replaced by an empty one | `Storage.swift:58`, `Models.swift:342-351` | Any read error at start | Separate "missing" from "unreadable" | Fixed |
| **B** | An unreadable page opens blank, and the next stroke overwrites it | `Storage.swift:142-145`, `Models.swift:508-514`, `Canvas.swift:1137-1141` | Read error or damaged file | Set aside, lock the page, report | Fixed |
| **C** | Ink save has no maximum wait | `Canvas.swift:1541-1551` | Changes less than 0.4 s apart, then a crash | Save at least every second | **Not fixed** |
| **D** | With sync on, an unreadable page can look empty and be sent as empty. By reading only | `LibrarySync.swift:71-78`, `SyncController.swift:375-396`, `SyncMerge.swift:209-214` | Read error while sync is on | Never send a page that failed to read | **Not fixed.** The page still reads as empty (`faz-1:Models.swift:571-587`) |
| E | Whole library rewritten per keystroke, stroke or drag step | `Models.swift:469-473`, `StickyNotes.swift:261-264`, `PageOverview.swift:288-294` | Normal use, large library | Small file per document | Eased, not removed |
| F | Two PDF adds at once can lose pages | `PDFSupport.swift:81-123`, `DocumentView.swift:978-989` | Add two templates quickly | Queue them | Fixed |
| G | A deleted page is gone at once, and its handwriting stays searchable until the next index run | `Models.swift:593-603` | Delete a page, then search | Page trash; update the index | **Not fixed** |
| H | Backup copies deleted if the source folder cannot be listed | `BackupEngine.swift:130-134`, `BackupEngine.swift:262-263` | Listing error during backup | Treat an error as "stop", not "empty" | **Not fixed** |
| I | Old backup index unreadable, so kept notebooks drop out of the list | `BackupEngine.swift:79-87` | iCloud read error | Stop, and keep the old index | **Not fixed** |
| J | Only one backup copy, no history | `BackupEngine.swift:130-134` | Notice a mistake too late | 7 daily and 4 weekly copies | **Not fixed** |
| K | Restore from a missing or empty backup folder counts as success | `BackupEngine.swift:218-239`, `AutoBackup.swift:504-521` | Half-synced backup | Compare with a file list | Partly fixed |
| L | If duplicating fails (for example, storage full), an empty notebook appears with no message | `Storage.swift:130-138`, `Models.swift:487-502` | Duplicate with little space | Stop and report | **Not fixed** |
| M | Pictures of a page from a newer version can be deleted | `Models.swift:142-152`, `PageImages.swift:95-103` | Open newer data in an older app | Open read-only; delay cleanup | **Not fixed** |
| N | Sync saves only one open window's ink before applying changes | `Models.swift:335-337`, `DocumentView.swift:365` | Two windows and sync | Keep a list of open editors | Fixed |
| O | App lock can be switched off with no check | `AppLock.swift:62-67`, `LibraryView.swift:413-414` | Open app, switch it off | Ask first | Fixed |
| P | Locked notebooks can be renamed, trashed or put in a manual backup without unlocking | `LibraryView.swift:692-697`, `LibraryView.swift:739-740`, `LibraryView.swift:531-538` | Use the menus | Ask first | Fixed |
| Q | If the Keychain cannot be read, the PIN is switched off and Face ID opens the locks. Trigger Not confirmed | `PinLock.swift:121`, `PinLock.swift:230` | Keychain error | Stay locked | Fixed |
| R | Changing the PIN deletes the old one before the new one is stored | `PinLock.swift:26-33` | Keychain error at that moment | Update in place | **Not fixed** |
| S | Shortcut list empty if one entry is damaged | `AppIntents.swift:20-26` | One bad entry | Skip only that entry | **Not fixed** |
| T | A failed save is reported only once per launch | `OpenLeafApp.swift:73-84` | Full storage | Keep the warning up | Fixed |
| U | When iOS ends background time, the app sets a flag but does not end the task itself | `AutoBackup.swift:426-431` | Long backup in the background | End the task in the handler | Fixed |
| V | Your templates and settings are in no backup | `Backup.swift:43-60`, `BackupEngine.swift:96-108` | Restore on a new iPad | Include them | **Not fixed** |
| W | PDF export failures are hidden | `PDFSupport.swift:375` | Full storage | Show the error | **Not fixed** |

**Must be solved before real use:** A, B, C, D, H, J, and audit 1, 3 and 5. The first draft of our P1 should have a test for each.

---

## 7. Spec features with no OpenLeaf code

I searched the source for these and found nothing to build on.

| Spec area | Missing |
|---|---|
| Library | Nested folders, folder colors and icons, tags, Home, a list view |
| Editor | Tabs, split view, second bar, Focus Mode, laser pointer, zoom window, timer, continuous scrolling, zoom below 100% or above 400% |
| Tools | Shapes and draw-and-hold, connectors, fill, line types, stabilization, scribble erase, circle lasso, layers, elements |
| Handwriting | Convert to text on the page, reflow, spellcheck, neatening |
| Math | Everything: typed, handwritten, variables, graphs, steps |
| Text | Text boxes, text documents |
| Objects | Image crop and rotate, scanning, comments |
| Pages | Page trash, rotate, multi-select, move between documents, named bookmarks |
| PDF | Select text, highlight or strike text, highlights list, extra margins, import a page range, password PDFs, text for scanned PDFs, form fields, signature |
| Whiteboard | Infinite canvas, minimap, frames |
| Search | Page results, word highlighting, search inside a document |
| Audio | Recording, replay with ink, transcripts |
| AI and study | All of it: summaries, flashcards, quizzes |
| Safety | Version history, dated backups, encryption, recovery key, folder locks |
| Sync | Merging strokes |
| Export | Ink as lines, Word, PowerPoint, Markdown |
| Devices | iPhone, Mac |

**Partly there:** ruler, link tapping, contents list, tape, sticky notes, handwriting search per notebook, conflict and rescue pages, folder backup, widgets, Pencil squeeze.

---

## 8. Where the spec should change

| Spec section | It says | The code shows | Suggested change |
|---|---|---|---|
| 20, Starting from OpenLeaf | Fix the bugs "listed in `3-openleaf-reconciled-findings.md`" | That list misses A to W above. Many are fixed on the branch | "Start from `gelistirme/faz-1`. Also fix the open items in this study, section 6" |
| 20, "Useful: ... page merging" | Reads as if it covers our sync | It merges whole pages of ink, not strokes | Say "page-level merging" |
| 18, Sync | "Works per page and stroke" | No stroke merging exists. PencilKit rewrites the page as one block of data | First version: per page, keep both. Add strokes only after a test proves it |
| 18, Saving | "Within 1 second after each stroke" | A pause-only timer cannot promise that | Add: "and at least once a second during steady writing" |
| 18, Saving | Two windows share one live copy | The branch blocks a second window instead | P1: allow one window per document. Later: shared live copy |
| 18, Saving | "Check it, then swap it in" | OpenLeaf never checks | Say how: read back the size and decode it. Decide if every stroke needs this or only bigger steps |
| 20, Windows first | Core written in Swift on Windows | `replaceItemAt` is not implemented there. Swift Crypto names only ARM64 Windows | Put file swapping, hashing and unzipping behind small interfaces from day one |
| 21, What a document contains | `files/` holds PDFs | Agrees, but does not say how pages refer to them | Add: "a page stores a PDF file ID and page number. Imported PDFs are never changed" |
| 14, Search | Jump to the word | OpenLeaf keeps text only | Store word positions from the first version. Whether Apple's stroke recognizer supplies them is Not confirmed |
| 12, Pages | Zoom 50% to 800%, continuous scrolling | 1x to 4x, one page at a time | Add both to the P0 tests |
| 17, Export | Ink as lines | OpenLeaf exports a 2x picture | Treat as new work, not reuse |

---

## 9. Open doubts

1. **Does PencilKit report changes during a long stroke, or only at the end?** It decides how bad bug C is. Needs an iPad.
2. **Do transparent images really turn black?** The code sets an opaque canvas with no fill. Needs one test.
3. **Can bug D really empty a page on another iPad?** The path is there in the code, on `main` and on the branch. Needs two iPads.
4. **Does Swift Crypto work on ordinary 64-bit Windows?** The README names ARM64 only, while its package file lists Windows in general.
5. **Is the branch stable?** Its developer says parts are untested on devices. It may change before release.
6. **Does Apple's atomic write survive a dead battery?** Test before relying on it.
7. **How large does `index.json` get in real use?** My figure in 3.3 is arithmetic, not a measurement.
