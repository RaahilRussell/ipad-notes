# OpenLeaf Source Code Audit (Commit `a822e67`)

> Independent code-first audit of the OpenLeaf repository (`OpenLeaf/`, `OpenLeafWidgets/`, `Shared/`, `Tests/`, project config, and marketing/README docs). Read-only; nothing was compiled or executed.

---

## 1. Feature List

### Library and organization
- Two-column `NavigationSplitView` library browser with 272 pt sidebar (`LibraryView.swift:94`, `LibraryView.swift:378`).
- Three active sidebar sections (`Belgeler` / Documents, `Favoriler` / Favorites, `Çöp` / Trash) with item counts (`Models.swift:275`, `LibraryView.swift:339-349`).
- Flat user folders: create, rename, delete (moving contained notebooks back to unfiled Documents, not Trash), and move notebooks into/out of folders (`Models.swift:260-264`, `Models.swift:412-446`).
- Sorting by last modified (`modified` descending) or title (`title` localized ascending) (`Models.swift:257`, `Models.swift:364-367`).
- Notebook context menu actions: favorite/unfavorite, rename, duplicate (`" (kopya)"` with new page UUIDs), move to folder / create new folder & move, share as PDF, lock/unlock, move to Trash, restore from Trash, and permanent delete (`LibraryView.swift:684-750`, `Models.swift:475-499`).
- Adaptive thumbnail grid (`150–190` pt card width) rendering 3:4 covers for notebooks and inked thumbnails (`thumb.png` at `360` px width) for unlocked PDFs and whiteboards (`LibraryView.swift:561-570`, `LibraryView.swift:906-940`, `PDFSupport.swift:225`).
- One-tap Quick Note (`.defter`, stone cover, lined paper, date subtitle) and Whiteboard (`2400×1800`, blank paper) creation (`LibraryView.swift:597-600`, `LibraryView.swift:914-920`).
- 5-page interactive onboarding tour on first launch (when library is empty), re-openable from sidebar menu (`Onboarding.swift:5-47`, `LibraryView.swift:226-238`).
- One-time "What's New" sheet (`version = "1.1.5"`) shown on update when library is non-empty (`WhatsNew.swift:8`, `LibraryView.swift:236-242`).

### Notebooks, paper and templates
- Three document kinds: paged notebooks (`.defter`), single-canvas whiteboards (`.whiteboard`, canonical `2400×1800` pt), and PDF documents (`.pdf`, `768 × (768 * aspect)`) (`Models.swift:88`, `Models.swift:214-220`).
- 14 notebook covers (8 classic: green linen, linen, navy linen, leather, kraft, stone, paper, burgundy; 6 festive: tartan, snowflake, pine forest, kraft stars, gold polka dot, candy cane) with 3:4 aspect ratio, spine gradient, and dynamic title font scaling (`Models.swift:4-55`, `CoverView.swift:4-60`).
- 3 canonical paper sizes: A4 (`768×1086`), A5 (`629.76×890.52`, `0.82×` of A4), and Letter (`768×994`, default on `Notebook`) (`Models.swift:90-108`, `NewNotebookSheet.swift:14`).
- 12 built-in vector paper styles rendered via `CATiledLayer` (`levelsOfDetail = 4`, `levelsOfDetailBias = 3`, `512×512` tiles): lined, grid, dotted, blank, Seyès (8 mm major / 2 mm minor French grid), Cornell, millimeter graph, music staves, weekly plan, class timetable, topic tracker (3 checkboxes), and mock exam review (`Models.swift:57-86`, `Canvas.swift:7-74`, `Templates.swift:25-199`).
- Custom user templates (`TemplateShelf`): import 1st page of a PDF or an image (converted to `612` pt wide single-page PDF) from Files or Photos into `Sablonlar/<id>.pdf`; delete templates; insert page from template or apply paper/template across all non-PDF pages of a notebook (`UserTemplates.swift:14-169`, `UserTemplates.swift:262-331`).
- Page management: insert blank page, insert page using current page's template, insert page from custom template, duplicate page (with ink, sticky notes, tapes, images, and `pdfPage`), reorder by drag-and-drop, and delete page (minimum 1 page enforced) (`DocumentView.swift:500-520`, `Models.swift:552-603`, `PageOverview.swift:195-305`).

### Pens, highlighter, eraser
- 6 PencilKit pen types: ballpoint (`.pen`), fountain (`.fountainPen`), felt-tip (`.monoline`), pencil (`.pencil`, `2.4×` width scale), crayon (`.crayon`, `2.4×` width scale), and brush (`.watercolor`, `2.0×` width scale) (`DocumentView.swift:37-69`).
- Continuous stroke thickness slider from `0.8` to `14.0` pt (default `3.0` pt) with live Bezier stroke preview (`DocumentView.swift:121`, `DocumentView.swift:182`, `DocumentView.swift:1299-1315`).
- 24-bit RGB pen color picker (16.7M colors) with 60-swatch grid + 12 grays (`72` total), HSV spectrum + hue bar, hex input (`#RRGGBB`), 5 customizable favorite slots (context-menu replace/reset), and up to 8 recent colors (`PenColors.swift:6-135`, `PenColors.swift:284-305`).
- Automatic dark-mode ink adaptation via curated palette (for the 5 default colors) and `PKInkingTool.convertColor` on non-PDF pages (`PenColors.swift:31-43`, `Canvas.swift:1299`).
- Per-notebook remembered pen settings (`penType`, `color`, `penWidth`) stored in `UserDefaults` under `"kalem.defter.<uuid>"` (`DocumentView.swift:796-807`).
- Highlighter (`PKInkingTool(.marker)`, fixed width `22` pt, `0.9` alpha) with 6 preset pastel colors (yellow, green, pink, blue, orange, purple) (`DocumentView.swift:670`, `Highlighter.swift:5-31`).
- Eraser with 2 modes: partial eraser (`PKEraserTool.EraserType.fixedWidthBitmap`, slider range clamped to `validWidthRange` or `16...80` pt, default `22` pt) with live touch/Apple Pencil hover circle cursor, and whole-stroke vector eraser (`PKEraserTool(.vector)`); dragging eraser over a Tape deletes the Tape without erasing underlying ink (`DocumentView.swift:71-94`, `Canvas.swift:378-402`, `Canvas.swift:692-763`).
- Hideable top floating glass toolbar capsule (width-adaptive via `ViewThatFits`; hides "Other colors" button on narrow Split View / iPad mini widths) with per-canvas `UndoManager` (`DocumentView.swift:1043-1240`, `Canvas.swift:372-373`).

### Selection, shapes, ruler
- PencilKit Lasso tool (`PKLassoTool`) for selecting, moving, and (on iPadOS 27+) reading selected stroke IDs via `canvas.selection` (`DocumentView.swift:675`, `Canvas.swift:1182-1192`).
- PencilKit Ruler toggle (`isRulerActive`) on the canvas toolbar (`DocumentView.swift:1095-1105`, `Canvas.swift:1294`).
- Shapes: none (no shape recognition, draw-and-hold straightener, or geometric shape insertion tool exists in the codebase).

### Text, sticky notes, images, other inserts
- Sticky notes: default canonical size `210×170` pt (resizable from top-left corner down to `140×110` pt), draggable via top `22` pt handle, 4 colors (yellow, green, pink, blue), supports both keyboard typing (`UITextView` at `16` pt) and Apple Pencil handwriting (`NoteInkView`, `drawingPolicy = .pencilOnly`) with shared canvas undo (`StickyNotes.swift:7-55`, `StickyNotes.swift:108-120`).
- Images: insert via Camera (`UIImagePickerController`), Photos library (`PhotosPicker`), clipboard paste (`UIPasteboard`), or drag-and-drop (`onDrop(of: [.image])`); downscaled to max `2048` px longest side and JPEG `0.85` quality (`DocumentView.swift:255`, `DocumentView.swift:818-895`, `PageImages.swift:56-70`).
- On-page image manipulation: placed under the ink layer so strokes draw on top; tap to select, drag to move, aspect-locked corner resize (min `60` pt canonical width), lock-in-place toggle, and delete (`Canvas.swift:780-915`, `PageImages.swift:108-226`).
- Date Stamp insert: stamps today's localized `.complete` date in the current pen color (`22` pt serif, `3×` PNG) with dark-mode adaptive tinting (`DocumentView.swift:810-816`, `DateStamp.swift:6-67`).

### PDF
- Import unlocked PDFs (`source.pdf`) preserving page aspect ratio (`pdfAspect`) and rotation (`displaySize`), creating one page per PDF page (`PDFSupport.swift:16-57`).
- Hybrid PDF rendering: pre-renders open page + 1 neighbor before/after to `CGImage` (`cacheLimit = 3`) for instant page-curl, plus `CATiledLayer` vector overlay when `zoom > 1.01` (`Canvas.swift:136-326`).
- PDF Table of Contents (outline) viewer inside Page Overview, capped at `maxDepth = 6` and `maxEntries = 3000`, highlighting the current section (`PDFContents.swift:18-38`, `PageOverview.swift:79-109`).
- Interactive PDF links: tap with finger (when `pencilOnly == true`, tolerance `10 / zoomScale` pt) to jump to internal PDF page destinations or open `http`/`https`/`mailto` URLs after a confirmation dialog (`PDFContents.swift:42-83`, `Canvas.swift:881-891`, `DocumentView.swift:435-441`).
- Insert pages from another PDF into any existing notebook after the current page, remapping internal GoTo links within the appended pages (`PDFSupport.swift:68-119`, `PDFContents.swift:90-108`).
- Always renders PDF pages in light UI style so dark mode does not invert ink (`Canvas.swift:1299`).

### Navigation and gestures
- Zooming from `1×` to `4×` (`minimumZoomScale = 1`, `maximumZoomScale = 4`) with transient percentage badge (`Canvas.swift:1311-1312`, `Canvas.swift:1740-1744`).
- Book-style `UIPageViewController` page-curl transition (crossfade when `Reduce Motion` is enabled), or optional vertical pull-to-page slide (`pullThreshold = 80` pt overscroll) (`Canvas.swift:970-1083`, `DocumentView.swift:1501`).
- Horizontal page swipe: 1-finger swipe when `pencilOnly == true`, 2-finger swipe always (disabled when zoomed `>= 1.02` or ruler active) (`Canvas.swift:1390-1402`, `Canvas.swift:1753-1756`).
- 2-finger tap to Undo and 3-finger tap to Redo (toggleable, default on; with `0.4` s palm rejection guard after Pencil lift) (`DocumentView.swift:140`, `Canvas.swift:1716-1735`).
- Page Overview grid (`260` pt rendered thumbnails at `2×` scale), page bookmarking (`bookmarked: Bool?`), bookmark-only filter, Go-To-Page dialog, and persistent last-opened page per notebook (`PageOverview.swift:17-345`, `DocumentView.swift:300-306`, `QuickActions.swift:4-17`).
- Full-screen focus mode hiding status bar, system overlays (`persistentSystemOverlays(.hidden)`), top bar, and toolbar, with a 4-second auto-fading exit pill and persistent left-edge capsule handle (`DocumentView.swift:442-443`, `DocumentView.swift:608-654`).

### Search and handwriting recognition
- Library search bar matching notebook `title`, `subtitle`, extracted PDF text (`text.txt`, capped at `400,000` characters per PDF), and indexed handwritten ink (`ink.json`) (`Models.swift:380-401`, `PDFSupport.swift:129-136`).
- On-device background handwriting OCR via `VNRecognizeTextRequest` (`.accurate`, language correction enabled, renders ink on white background up to `3000` px / `2×` scale), triggered 5 s after launch and 4 s after ink edits, keyed by `(size, modificationDate)` in per-notebook `ink.json` (excluded from iCloud backup & sync) (`InkSearch.swift:6-105`, `InkIndex.swift:4-58`, `OpenLeafApp.swift:39-42`).
- Locked notebooks' contents (PDF text and ink) are skipped during library search (`Models.swift:385`).
- "Copy as Text" (`HandwritingText`): converts entire page ink (or lasso selection on iPadOS 27+ via `PKStrokeRecognizer` with `Vision` fallback) to plain text on the pasteboard (`HandwritingText.swift:9-29`, `DocumentView.swift:269-275`, `DocumentView.swift:937-970`).

### Audio
- None (no audio recording, playback, or audio-synced ink exists in the codebase; `MigrationGuide.swift:30` explicitly warns users that audio from other apps is not imported).

### AI and study
- Study Tape (occlusion/self-quiz tool): drag horizontal/vertical strips (`20` thin / `30` medium / `44` thick canonical pt) or diagonal rectangular boxes (`minLength = 14` pt) in 4 colors (yellow, green, pink, blue); tap to toggle reveal/cover (state resets to covered on reopen); "Cover all" / "Reveal all" controls; exported at `0.38` alpha in PDFs (`Tapes.swift:6-135`, `Canvas.swift:620-763`).
- Study paper templates: Cornell, weekly planner, class timetable, topic tracker, and mock exam review (`Templates.swift:38-199`).
- No generative AI / LLM / flashcard SRS features exist in the codebase.

### Import, export, sharing
- Single or multi-file import via Files picker (`[.pdf, .zip, .folder]`) or Share Sheet / "Open In → OpenLeaf" (`com.adobe.pdf`, `public.zip-archive`, `LSSupportsOpeningDocumentsInPlace = true`), batching incoming URLs within a `1` s window (`OpenLeaf-Info.plist:4-45`, `LibraryView.swift:140`, `LibraryView.swift:780-810`).
- Streaming ZIP extractor (`ZipReader`: stored method `0`, deflate method `8` via zlib, ZIP64, CRC32 check, Zip-slip path sanitization, Zip-bomb uncompressed-size guard, ignores `__MACOSX/`, `._*`, `.DS_Store`, rejects encrypted entries) (`ZipReader.swift:10-241`).
- Bulk import (`ImportPlan` / `importBatch`): maps first-level subfolders to OpenLeaf folders (case-insensitive merge), unwraps single root wrapper directories, supports cancellation, and summarizes imported/skipped counts (`BulkImport.swift:14-156`).
- Built-in "Move from another app" migration guide for GoodNotes and Notability (`MigrationGuide.swift:6-56`).
- Export & print: full notebook PDF or single-page PDF (vector paper/PDF + `2×` ink + sticky notes + `0.38`-alpha tapes + images), single-page PNG (`2×` canonical size), and system `UIPrintInteractionController` printing (`PDFSupport.swift:355-420`, `DocumentView.swift:825-872`).

### Backup and sync
- Manual full-library backup to a single `.openleafyedek` binary plist file (`LibraryBackup` v1) via `fileExporter`/`fileImporter`; restore adds only missing notebooks/folders without overwriting existing ones (`Backup.swift:7-105`).
- Automatic incremental backup (off by default) to private iCloud ubiquity container (`Yedekler/<device-id>/`) or a security-scoped Files folder (`OpenLeaf Yedekleri/<device-id>/`); debounced `60` s after last edit or `300` s max wait (`quietDelay`/`longestWait`), plus on background transition; skips `thumb.png` and `ink.json`; preserves backup if local library is empty/corrupt unless IDs are in `DeletedNotebooks` (`AutoBackup.swift:35-420`, `BackupEngine.swift:49-185`).
- Auto-backup discovery & non-destructive restore UI (`AutoBackupSheet`) with progress bar, other-device backup deletion, and automatic empty-library restore offer (`AutoBackupView.swift:5-199`, `LibraryView.swift:514-530`).
- Multi-iPad CloudKit sync (off by default) using `CKSyncEngine` on private database zone `"OpenLeaf"` (`iCloud.io.github.biggypanda.openleaf`), batching up to `200` changes or `20,000,000` bytes (halving down to `1,000,000` on `.limitExceeded`) (`SyncController.swift:33-53`, `SyncController.swift:315`, `SyncRecords.swift:8`).
- Three-way sync conflict resolution (`SyncMerge`): field-level merge for notebooks/pages, SHA-256 `inkHash` comparison preserving both sides via ` (çakışma kopyası)` / conflict-marked bookmarked page, rescuing locally modified pages from remotely deleted notebooks/pages (`SyncMark.rescued`), delete-gating (`deleteReady` waits for fetch), mass-delete guard (`holdResumeDeletes`), and delete-cloud-data option (`SyncMerge.swift:70-405`, `SyncController.swift:111-130`, `SyncApply.swift:519-585`).
- Automatic v1 single-file migration (`yaprak-kutuphane.json` + `PDF/` to `OpenLeaf/index.json` + `Defterler/`, preserving `yaprak-kutuphane.eski.json`) (`Storage.swift:230-285`).

### Security and privacy
- App Lock (`AppLock`): locks entire app with Face ID / Touch ID / Optic ID / device passcode (`LAContext`) or OpenLeaf PIN; hides UI in App Switcher via `LockCover` when `scenePhase != .active` (`AppLock.swift:8-126`).
- Per-notebook lock (`NotebookLock`): requires auth to open, duplicate, export/share, or unlock; replaces PDF/whiteboard thumbnail with generic cover; hides contents from search, Siri/Shortcuts, and widgets; re-locks when backgrounded (`NotebookLock.swift:7-65`, `LibraryView.swift:119-135`).
- Custom 6-digit ASCII OpenLeaf PIN (`PinCode`/`PinGate`): 16-byte random salt + PBKDF2-SHA256 (`200,000` rounds), constant-time compare, stored in local-only Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`), progressive lockout (0 s for 1–4 fails, then `30` s, `60` s, `300` s, `900` s), and "Forgot PIN" reset gated by device passcode (`SecAccessControl` `.devicePasscode`) (`PinCode.swift:6-84`, `PinLock.swift:25-66`, `PinLock.swift:178-198`).
- Zero analytics, ads, tracking, or developer servers; `PrivacyInfo.xcprivacy` declares `NSPrivacyTracking = false`, empty `NSPrivacyCollectedDataTypes`, and reasons `CA92.1` (UserDefaults) + `C617.1`/`3B52.1` (FileTimestamp) (`PrivacyInfo.xcprivacy:1-32`, `PrivacyView.swift:5-77`).

### System integration (widgets, shortcuts, Pencil, keyboard)
- Home Screen Widgets (`RecentNotebooksWidget`, `.systemSmall` and `.systemMedium`) reading up to `4` recent non-trashed notebooks from App Group `group.io.github.biggypanda.openleaf` (`widget.json`), displaying 1 or 3 notebooks + Quick Note button via `openleaf://` URL scheme (`OpenLeafWidgets.swift:40-127`, `WidgetShared.swift:6-58`).
- Control Center `ControlWidget` (`QuickNoteControl`) launching `QuickNoteIntent` (`OpenLeafWidgets.swift:157-166`).
- Siri & Apple Shortcuts (`AppShortcutsProvider`): "Quick Note" (`QuickNoteIntent`) and "Open Notebook" (`OpenNotebookIntent` querying top `20` unlocked, non-trashed notebooks) (`AppIntents.swift:8-70`).
- Home Screen app icon quick actions (`QuickAction`): "Quick Note" + last opened notebook (`QuickActions.swift:26-66`).
- Apple Pencil double-tap toggles between eraser and last ink tool (`DocumentView.swift:687-693`, `Canvas.swift:1800-1802`).
- Apple Pencil Pro squeeze respects `UIPencilInteraction.preferredSqueezeAction`, opening radial `QuickPalette` (`innerR = 66` pt: pen, highlighter, eraser, lasso, sticky note, redo, undo; `outerR = 108` pt: 5 favorite colors) at hover pose (`Canvas.swift:1805-1818`, `QuickPalette.swift:24-75`).
- Pencil-only drawing toggle (default `true`, `.pencilOnly` vs `.anyInput`) (`DocumentView.swift:139`, `Canvas.swift:1288`).
- Hardware keyboard shortcuts: `p` (pen), `h` (highlighter), `t` (tape), `e` (eraser), `l` (lasso), `⌘N` (new page), `⌘G` (go to page), `⇧⌘F` (full screen), `⌘Z` (undo), `⇧⌘Z` (redo), `⌘V` (paste image when pasteboard has image), `Esc` (close document / overview / PIN pad), plus digit/delete keys on PIN pad (`DocumentView.swift:24-34`, `DocumentView.swift:1018-1037`, `PinLock.swift:320-326`).

### Platforms, languages, accessibility
- iPad-only target (`TARGETED_DEVICE_FAMILY = 2`), minimum deployment `iPadOS 18.0`, Swift `5.0`, version `1.1.5` (build `14`), with progressive gating for `#available(iOS 26.0, *)` (Liquid Glass) and `#available(iOS 27.0, *)` (`PKStrokeRecognizer` & `PKCanvasView.selection`) (`project.pbxproj:260-315`, `Theme.swift:141`, `HandwritingText.swift:11`).
- 7 UI localizations (`en`, `tr`, `de`, `es`, `fr`, `it`, `pt-BR`) across `Localizable.xcstrings` (`521` keys), `InfoPlist.xcstrings`, `AppShortcuts.xcstrings`, and `OpenLeafWidgets/Localizable.xcstrings` (`project.pbxproj:161-170`).
- Independent System / Light / Dark theme override across all open `UIWindow` scenes (`Theme.swift:48-84`).
- Accessibility support: VoiceOver labels/traits/adjustable actions on color sliders and swatches, `accessibilityActivate()` to toggle Tapes, `UIAccessibility.post(notification: .announcement)` on canvas badges, `isReduceMotionEnabled` checks disabling 3D page-curl/slide/quick-palette springs, Dynamic Type `Font.caption2` eyebrow, and `accessibilityIgnoresInvertColors = true` on photos (`PenColors.swift:262-280`, `Tapes.swift:175-186`, `Canvas.swift:429`, `Canvas.swift:977`).

### Pricing
- Completely free and open source under GPL-3.0 (`LICENSE`, `LibraryView.swift:479`); `StoreKit` is imported solely for `requestReview()` after 3 document closes (`LibraryView.swift:2`, `LibraryView.swift:767-777`), with no in-app purchases, subscriptions, paywalls, or ads.

---

## 2. Notable Absences

- **Shape recognition / geometric shape tools:** Searched for `PKShape|sekil|laser|lazer` across `OpenLeaf/*.swift` — zero matches; no draw-and-hold straightener or circle/rectangle/arrow insertion exists.
- **Typed text boxes / rich text / LaTeX / math:** Inspected `DocumentView.swift`, `Canvas.swift`, and `StickyNotes.swift` — `UITextView` exists only inside `StickyNoteView` (`StickyNotes.swift:92`); there is no standalone canvas text box, rich-text formatting, LaTeX/math rendering, or Scribble-to-text field.
- **Audio recording & voice-synced notes:** Searched for `AVAudio|AVFoundation|Speech|SFSpeech|NSMicrophone` — zero matches; no microphone permission or audio capability exists.
- **Collaboration & shared notebooks:** Searched for `CKShare|UICloudSharingController` (zero matches) and `paylasilanlar` — `SidebarSection.paylasilanlar` (`Models.swift:273-290`) is excluded from `SidebarSection.visible` and returns `[]`.
- **In-app template/sticker store ("Galeri"):** `SidebarSection.magaza` (`Models.swift:273-291`) is hidden from `SidebarSection.visible` and shows `"Galeri yakında"` (`LibraryView.swift:621`).
- **AI / LLM / Flashcards / Spaced Repetition:** Searched for `FoundationModels|OpenAI|Anthropic|CoreML|NLModel` — zero matches. No flashcard deck or SRS scheduler exists beyond on-page Study Tape.
- **Laser pointer / presentation mode:** Searched for `laser|lazer` — zero matches.
- **Infinite canvas:** Inspected `Models.swift:214-220` — `.whiteboard` uses a fixed `2400×1800` canonical canvas rather than infinite scrolling/expanding bounds.
- **Nested subfolders & tags:** Inspected `Folder` (`Models.swift:260-264`) and `ImportPlan` (`BulkImport.swift:22`) — folders are strictly single-level (flat), and notebooks have no tag field.
- **Empty Trash / auto-purge:** Searched for `Empty.*Trash|bosalt|tümünü sil` — zero matches; trashed notebooks must be permanently deleted one by one (`LibraryView.swift:687`).
- **Undo for sticky note move/resize & image add/move/resize/delete:** Inspected `OpenLeafCanvas` (`Canvas.swift:620-955`) — only ink strokes, sticky-note ink, and tapes register with `undoManager`.
- **iPhone / macOS / visionOS support & multi-tab in-app split view:** `TARGETED_DEVICE_FAMILY = 2` (`project.pbxproj:301`), and `LibraryView` opens a single `openDoc: OpenDoc?` overlay at a time (multi-window relies on iPadOS `WindowGroup`).

---

## 3. README / Marketing Claims vs. Code

### Claims not supported or contradicted by the code
- **`README.md:58` ("iPadOS / iOS 18 or later"):** `project.pbxproj:301` sets `TARGETED_DEVICE_FAMILY = 2` (iPad only); iPhone is not supported.
- **`README.md:20` & `website/src/i18n/en.json:103` ("8 covers"):** `Models.swift:4-11` implements **14** covers (`8` classic + `6` festive), matching `appstore/METINLER.md:49`.
- **`README.md:21`, `appstore/METINLER.md:54`, `website/src/i18n/en.json:87` ("ballpoint, fountain, pencil and brush pens"):** `DocumentView.swift:37-69` actually implements **6** pen types, including felt-tip (`kececi` / `.monoline`) and crayon (`pastel` / `.crayon`).
- **`README.md:21` ("11 templates") & `website/src/i18n/en.json:103`:** `Models.swift:57-59` implements **12** built-in paper styles (including Seyès French grid, omitted from README/website/App Store descriptions), plus custom user templates.
- **`website/src/i18n/en.json:144` ("iPad sync... is in the works / coming soon"):** Contradicts code and `README.md:45` — CloudKit iPad sync is fully implemented in `SyncController.swift`.
- **`appstore/REVIEW-NOTES.md:21,25,29`:** Outdated relative to `1.1.5` code — describes a "bottom toolbar", "no network requests", and "3 languages (English, Turkish, German)", whereas code has a top toolbar, optional iCloud/CloudKit sync, and 7 languages.
- **`PRIVACY.md` & `PrivacyView.swift:33-34` ("El yazın iPad'de okunur... eşitlenmez ve yedeğe girmez"):** Accurate that `ink.json` stays local and off iCloud, though `OpenLeafApp.swift:41` & `InkSearch.swift:83-105` still run OCR on **locked** notebooks and persist their plaintext in `ink.json`.

### Code features omitted from `README.md`
- **Security & Locks:** App Lock, per-notebook lock, and 6-digit PBKDF2 OpenLeaf PIN (`AppLock.swift`, `NotebookLock.swift`, `PinLock.swift`).
- **Handwriting Search & OCR Copy-as-Text:** Background Vision OCR indexing (`InkSearch.swift`) and Copy-as-Text including iPadOS 27 `PKStrokeRecognizer` lasso selection (`HandwritingText.swift`).
- **Custom User Templates & Paper Switching:** `UserTemplates.swift` (PDF/image templates, whole-notebook paper change).
- **System Integrations:** Home Screen widgets, Control Center widget, Siri/Shortcuts AppIntents, and Home Screen app icon quick actions (`OpenLeafWidgets.swift`, `AppIntents.swift`, `QuickActions.swift`).
- **PDF & Page Features:** PDF Table of Contents outline (`PDFContents.swift`), clickable internal/external PDF links, inserting PDFs into existing notebooks (`PDFSupport.swift:68`), page bookmarks + filter, Go-To-Page, and AirPrint + single-page PNG/PDF export.
- **Additional Paper/Pen/Canvas Features:** Whiteboard & Quick Note modes, 6 festive covers, Seyès paper, felt-tip & crayon pens, per-notebook pen memory, 2-/3-finger tap undo/redo, vertical pull-to-page option, full-screen focus mode, hideable toolbar, keyboard shortcuts, image locking, drag-and-drop/clipboard image paste, and Date Stamp.
- **Tests omitted from README:** `Tests/InkIndexCheck/main.swift`, `Tests/PDFContentsCheck/main.swift`, and `Tests/PinCheck/main.swift`.

---

## 4. Audit Findings

### 1. Security Weakness (High, Confirmed): Enabling OpenLeaf PIN bypasses Face ID / device passcode on locked notebooks
- **Location:** `LibraryView.swift:166-168`, `LibraryView.swift:417-421`, `PinLock.swift:154-158`, `PinLock.swift:225-232`
- **Scenario:** Suppose a user has locked sensitive notebooks (or enabled App Lock) protected by Face ID / iPad passcode, and hands their unlocked iPad to someone while OpenLeaf is open in the library. In the bottom-left backup/settings menu, toggling **"OpenLeaf PIN kullan"** triggers `showPinInfo = true` → `PinGate.shared.enable()`. Unlike `AppLock.setEnabled` (`AppLock.swift:62-84`), `PinGate.enable()` never calls `LAContext` to verify the device owner's Face ID or iPad passcode before setting `usesPIN = true`. Because `NotebookLock.authenticate` delegates to `PinGate.shared.authenticate`, the attacker can immediately set a 6-digit PIN of their choice and unlock every locked notebook without knowing the iPad passcode or passing Face ID.

### 2. Bug / Sync Staleness (Medium, Confirmed): Syncing `source.pdf` leaves an open `DocumentView` blank and `PageThumbRenderer` stale
- **Location:** `DocumentView.swift:195-204`, `LibrarySync.swift:281-298`, `PDFSupport.swift:225-248`
- **Scenario:** If a plain notebook is open in `DocumentView` on iPad B (`nb.pdfFile == nil`, `pdfDoc == nil`) while iPad A inserts a PDF or applies a custom template (`nb.pdfFile` becomes `"source.pdf"`), when `SyncApply` processes the `.notebook` record before the `.file` record arrives (or across two fetch batches), `DocumentView` sees `nb.pdfFile != nil && pdfDoc == nil`, tears down the active `content(nb)` canvas, and runs `.task { pdfDoc = library.pdfURL(nb).flatMap { PDFDocument(url: $0) } ?? PDFDocument() }`. Because `source.pdf` is not on disk yet, `pdfDoc` becomes an empty `PDFDocument()`. When `applyRemote(file: ..., name: "source.pdf")` later writes `source.pdf` to disk, `DocumentView.pdfDoc` is never reloaded (and `PageThumbRenderer.shared.forget(url)` is never called), leaving the open notebook showing blank pages and stale thumbnails until closed and reopened.

### 3. Bug (Medium, Confirmed): Transparent PNGs pasted, dropped, or picked from Photos get a black background
- **Location:** `PageImages.swift:56-70`
- **Scenario:** `ImageStore.prepare(_:)` configures `UIGraphicsImageRendererFormat` with `format.opaque = true` and draws the `UIImage` without filling a white background before calling `.jpegData(compressionQuality: 0.85)`. In UIKit, an opaque bitmap context is initialized to black (`0,0,0,1`), so any PNG with transparency (e.g., exported diagrams, stickers, transparent signatures) pasted from the clipboard, dropped from Safari/Files, or chosen from Photos renders with solid black replacing all transparent pixels.

### 4. Privacy / Security Weakness (Medium, Confirmed): Locked notebooks' handwriting is OCR'd to plaintext on disk and title leaks to Home Screen Quick Actions
- **Location:** `OpenLeafApp.swift:41`, `InkSearch.swift:83-105`, `OpenLeafApp.swift:58-60`, `QuickActions.swift:52-63`
- **Scenario:** (a) While `Library.matches` skips locked notebooks (`Models.swift:385`), `indexAllInk()` only filters `!nb.trashed`, running `Vision` OCR on locked notebooks and storing plaintext transcriptions in `ink.json` (and all notebook data on disk is unencrypted by the app). (b) On backgrounding, `QuickAction.refresh(lastNotebook:)` filters `!$0.trashed` without `!$0.locked`, exposing a locked notebook's title in the Home Screen long-press shortcut menu (unlike `WidgetSnapshotWriter` and `NotebookQuery`, which redact/exclude locked notebooks).

### 5. Security / Clock-Manipulation Weakness (Low, Confirmed): 15-minute PIN lockout is stored in `UserDefaults` and bypassed by advancing the system clock
- **Location:** `PinCode.swift:53-84`, `PinLock.swift:101-115`
- **Scenario:** `PinAttempts.wait(now: Date)` compares wall-clock `Date()` against `until`. While it guards against clock rollback via `min(..., delay)`, advancing iPad Settings → Date & Time forward by 15 minutes immediately sets `wait()` to `0`, bypassing the brute-force throttle.

### 6. Data-Loss / Disk-Bloat Risk (Low-Medium, Confirmed): `applyTemplate` and `appendPDF` bloat `source.pdf` with orphaned pages and silently ignore creation errors
- **Location:** `UserTemplates.swift:144-166`, `LibraryView.swift:279-289`, `PDFSupport.swift:81-91`
- **Scenario:** (a) Every time a user switches custom templates or switches back to built-in paper (`applyTemplate`/`applyPaper`), the previously appended template pages in `source.pdf` are never removed, causing `source.pdf` (and its synced `File` record) to grow unboundedly. (b) Creating a new notebook with a custom template uses `try? await library.applyTemplate(...)`, silently dropping any failure and opening a plain lined notebook instead. (c) In `appendPDF`, if `hasPDF` is true and `PDFDocument(url: dest)` fails to parse an existing `source.pdf`, `?? PDFDocument()` silently creates an empty document and overwrites `source.pdf`, discarding existing PDF pages instead of throwing.

### 7. Performance / Memory Risk (Medium, Confirmed): Unbounded property-list backup in memory and main-thread `queue.sync` disk waits
- **Location:** `Backup.swift:43-61`, `Storage.swift:139-227`, `Models.swift:318-320`, `Models.swift:509-515`
- **Scenario:** (a) `Library.makeBackup()` loads every drawing, image, and `source.pdf` across all notebooks into a `[String: Data]` dictionary and encodes it in RAM as a binary plist, risking an iOS jetsam OOM crash on libraries with hundreds of MB of PDFs. (b) `Library.drawing(_:_:)` and `duplicate(_:)` call `store.queue.sync` on `@MainActor`; if `store.queue` is flushing large files, UI/page turns stall. (c) `textCache` and `inkTextCache` on `Library` grow without eviction for the lifetime of the app.

### 8. Bug / Maintainability Risk (Low, Confirmed): `ImageStore` bypasses `NotebookStore.root` and `DateStamp` saves PNG bytes as `.jpg`
- **Location:** `PageImages.swift:31-36`, `DocumentView.swift:810-816`
- **Scenario:** `ImageStore.url` hardcodes `Documents/OpenLeaf/Defterler` instead of using `library.store`, breaking any non-default `NotebookStore(root:)` instance (e.g., tests), and `stampDate()` writes PNG data into `img-<UUID>.jpg` (UIKit sniffs the PNG header, but external tools inspecting backup folders see misnamed files). Additionally, `Library.duplicatePage` (`Models.swift:572-591`) does not call `scheduleInkIndex(id)`, leaving duplicated pages unindexed for handwriting search until the next stroke or app launch.

### 9. Build / Entitlements Risk (Low, Confirmed): `aps-environment` set to `development` and `SWIFT_EMIT_LOC_STRINGS` / `UISupportedInterfaceOrientations_iPhone` leftovers
- **Location:** `OpenLeaf.entitlements:3-4`, `project.pbxproj:283-315`
- **Scenario:** Release builds that are not re-signed by Xcode/App Store Connect with a distribution profile retain `aps-environment = development`, preventing production CloudKit silent push wakeups.

### 10. Test Coverage Gaps (Medium, Confirmed)
- **Location:** `project.pbxproj:176-225`, `Tests/*`
- **Scenario:** There is no `XCTest` / Swift Testing target in `OpenLeaf.xcodeproj` and no CI workflow. The 8 manual macOS CLI scripts in `Tests/` only cover `BackupEngine`, `ImportPlan`, `InkIndex`, `PDFContents`, `PinCode`, `SyncMerge`/`SyncState`, `SyncRecords`, and `ZipReader`. Untested areas include all SwiftUI/UIKit views (`LibraryView`, `DocumentView`, `OpenLeafCanvas`, `PaperUIView`, `StickyNoteView`, `TapeView`, `ImageSelectionView`), `Library` CRUD / `DrawingCache` / `NotebookStore` / `LegacyMigration`, `AutoBackup`, live `SyncController` / `SyncApply` / `LibrarySync`, `AppLock` / `PinGate` / `NotebookLock`, `PDFExporter` / `PageRenderer`, `UserTemplates`, `InkRecognizer`, and `OpenLeafWidgets`.

---

## 5. What Was Not Read or Verified

- **Runtime behavior & test execution:** Because the audit was strictly read-only on Windows, neither `xcodebuild` nor the 8 macOS Swift CLI checks in `Tests/` were compiled or executed; runtime behavior, UI layout, and PencilKit/CloudKit/iPadOS 26/27 SDK specifics were inferred from source inspection.
- **Full localization catalog & non-English marketing assets:** `OpenLeaf/Localizable.xcstrings` (`24,548` lines) was analyzed programmatically for language keys and translation states (`en`, `tr`, `de`, `es`, `fr`, `it`, `pt-BR`), not read line-by-line; `website/src/i18n/de.json`, `website/src/i18n/tr.json`, `website/src/templates/*`, `website/src/js/site.js`, `website/src/css/site.css`, and `docs/superpowers/*` design specs were not read.
- **Binary image assets:** App Store screenshots (`appstore/{de,en,tr}/*.png`), README screenshots (`docs/screenshots/*.jpg`), and website/asset catalog icons were not inspected.