# OpenLeaf: feature list (coordinator's independent pass)

> Original independent list, kept unchanged. Corrections are in `3-openleaf-reconciled-findings.md`.

Source: code at commit `a822e67` (12 Dec 2026, v1.1.5 build 14). Read from source; the app was not built or run.
Paths are relative to `OpenLeaf/` unless stated.

## Library and organization
- Documents, Favorites and Trash sections with counts (`Models.swift:272`)
- Flat folders: create, rename, delete; a notebook sits in one folder; deleting a folder keeps its notebooks (`Models.swift:411-446`)
- Notebook actions: favorite, rename, duplicate, move, share as PDF, lock, trash (`LibraryView.swift:684-743`)
- Trash: restore or delete forever; no auto-empty (`LibraryView.swift:685-687`)
- Sort by last edited or title (`LibraryView.swift:589-595`)
- Quick note, whiteboard and notebook creation (`LibraryView.swift:596-606`)
- Reopens each notebook at its last page and last pen (`QuickActions.swift:4`, `DocumentView.swift:794-806`)
- "Shared" and "Gallery" sections exist in code but are hidden (`Models.swift:273-275`)

## Notebooks, paper and templates
- 14 covers: 8 classic, 6 festive (`Models.swift:4-11`)
- 3 sizes: A4, A5, Letter (`Models.swift:90-107`)
- 12 papers: lined, grid, dotted, blank, Cornell, graph, Seyès, music, weekly plan, timetable, topic tracker, mock-exam review (`Models.swift:57-76`)
- Own templates from a PDF's first page or an image; apply to one page or the whole notebook (`UserTemplates.swift`)
- Change a whole notebook's paper; imported PDF pages are untouched (`UserTemplates.swift:157-168`)
- Whiteboard: one fixed 2400 x 1800 pt page, not infinite (`Models.swift:216`)

## Pens, highlighter, eraser
- 6 pens: ballpoint, fountain, felt, pencil, crayon, brush; width 0.8-14 (`DocumentView.swift:37-68, 182`)
- Any RGB color by grid, spectrum or hex; 5 favorite slots, 8 recents (`PenColors.swift:95-96`)
- Highlighter: 6 colors, fixed width 22 (`Highlighter.swift:6`, `DocumentView.swift:670`)
- Eraser: partial (about 16-80 pt) or whole stroke (`DocumentView.swift:71-93`)
- Tape: 4 colors, 3 thicknesses or a dragged box; tap to reveal, reveal/hide all (`Tapes.swift`)

## Selection, shapes, ruler
- PencilKit lasso and ruler (`DocumentView.swift:674`, `Canvas.swift:1295`)
- No shape tool, shape recognition or fill

## Text, sticky notes, images, other inserts
- Sticky notes: typed text plus ink, 4 colors, move, resize (`StickyNotes.swift`)
- Images: camera, photo library, paste, drag and drop; move, resize, lock, delete; capped at 2048 px JPEG (`PageImages.swift:56-70`)
- Date stamp (`DateStamp.swift`)
- No text boxes or typed page text; sticky notes are the only typing

## PDF
- Import and write on PDFs; insert PDF pages into any notebook (`PDFSupport.swift:16, 68`)
- Table of contents, up to 6 levels and 3,000 entries (`PDFContents.swift:18-19`)
- Internal links jump to the page; web links ask first (`DocumentView.swift:434-441, 738-745`)
- Password-protected PDFs are rejected (`PDFSupport.swift:29`)

## Navigation and gestures
- Pinch zoom 1-4x with a percentage badge (`Canvas.swift:1311-1312`)
- Page curl or vertical paging, one page at a time (`Canvas.swift:966, 1065`)
- 1- or 2-finger swipe turns pages; 2-finger tap undoes, 3-finger tap redoes (`Canvas.swift:1384-1411`)
- Page overview: reorder, duplicate, insert, delete, bookmark filter; go to page number (`PageOverview.swift`, `DocumentView.swift:370`)
- Full screen, hideable toolbar, Pencil-only toggle

## Search and handwriting recognition
- Library search over titles, handwriting, and PDF text (first ~400,000 characters) (`Models.swift:380-387`, `PDFSupport.swift:130`)
- On-device handwriting OCR with Vision (`InkSearch.swift`)
- Copy a page's handwriting as text; copy a lasso selection on iPadOS 27 (`HandwritingText.swift:11`)
- Search returns notebooks only: no page jump, highlight or in-note search

## Audio, AI and study
- No audio recording, playback or transcription; no AI. Tape is the only study aid

## Import, export, sharing
- Import: PDF, ZIP, folder, many PDFs; first-level subfolders become folders (`BulkImport.swift`)
- Export: notebook or page as PDF, page as PNG at 2x, print (`PDFSupport.swift:355-420`)
- No import of `.goodnotes`, `.note`, Office or image files as documents; no links or collaboration

## Backup and sync
- Manual single-file backup and additive restore (`Backup.swift`)
- Automatic backup to iCloud or a chosen folder, 60 s after edits stop, 5 min at most (`AutoBackup.swift:131-134`)
- iPad-to-iPad sync through private CloudKit, with conflict copies and rescued pages (`SyncController.swift`, `SyncApply.swift`)
- No version history

## Security and privacy
- App lock and per-notebook lock with Face ID, Touch ID or passcode (`AppLock.swift`, `NotebookLock.swift`)
- Optional 6-digit PIN: salted PBKDF2, 200,000 rounds, delays from the 5th wrong try (`PinCode.swift`)
- Locks are interface locks: notebook files are not encrypted by the app
- No account, analytics or third-party SDK

## System integration
- Small and medium widget, Control Center button, Shortcuts/Siri (quick note, open notebook), home-screen quick actions
- Pencil double-tap, Pencil Pro squeeze palette, hover cursor for the eraser
- Keyboard: P/H/T/E/L tools, Cmd-N, Cmd-G, Cmd-Shift-F, Cmd-Z, Cmd-V for images

## Platforms, languages, accessibility
- iPad only (`TARGETED_DEVICE_FAMILY = 2`), iPadOS 18+
- 7 languages, 521 of 521 strings each; VoiceOver labels; Reduce Motion for page turns; light/dark/system theme

## Pricing
- Free, GPL-3.0, no purchases or ads
