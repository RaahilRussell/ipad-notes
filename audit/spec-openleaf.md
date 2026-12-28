# OpenLeaf: full product and UI spec

Version 1.1.5 (build 14), commit `a822e67`. Built for iPad, iPadOS 18+. The App Store also lets it run on M1 or newer Macs (macOS 15+) and Vision Pro, as the iPad app.

> **The App Store version is older: 1.1.4 (6 December 2026).** This spec describes the 1.1.5 code, which is not released. If you install the app today, you will **not** have:
> - Widgets, the Control Center button, Shortcuts and Siri actions, or `openleaf://` links
> - Your own templates, Change Paper, or adding a page from a template
> - Copy Handwriting as Text
> - PDF contents list and working PDF links
> - Two-finger undo, three-finger redo and the zoom badge
> - Felt-tip and Crayon pens, and per-notebook pen memory
> - Highlighter colors other than yellow
> - Today's date stamp
> - The Privacy and Your Data screen
>
> Checked against the developer's changelog and the App Store on 28 December 2026. More in `online-openleaf.md`.

**How to read this**
- Everything comes from the source code, with layout checked against the project's four screenshots. The app was not built or run.
- Button and menu names are the app's English text.
- "pt" is a screen point. "Page units" are points on a page 768 wide, so they scale with the page.
- Colors are written light / dark. Known bugs are in `3-openleaf-reconciled-findings.md`.

## Contents
1. Visual design · 2. Library screen · 3. New notebook · 4. Papers, covers, templates · 5. Editor layout · 6. Tools · 7. Page objects · 8. Page navigation and gestures · 9. Page overview · 10. PDF · 11. Search and handwriting · 12. Import, export, print · 13. Backup · 14. Sync · 15. Locks and PIN · 16. System integration · 17. Keyboard and Pencil · 18. First run and info screens · 19. Messages · 20. Accessibility and languages · 21. Data and limits · 22. Not in the app

---

## 1. Visual design

**Character:** warm paper and dark green, with serif titles and realistic notebook covers. Icons are Apple's SF Symbols throughout.

### Colors
| Role | Light | Dark | Used for |
|---|---|---|---|
| Background | `#EFEBE2` | `#141411` | Library, editor surround, lock screens |
| Surface | `#FBF9F4` | `#1D1C18` | Cards, text fields, onboarding |
| Surface 2 | `#F4F0E7` | `#25241F` | Sidebar, sheets |
| Surface 3 | `#E9E4D8` | `#2E2C26` | Icon circles, unselected chips |
| Main text | `#1F2421` | `#EDE8DB` | Titles |
| Secondary text | `#5A5F58` | `#B1AC9F` | Icons, descriptions |
| Faint text | `#8E9189` | `#7F7B70` | Captions, counts, section labels |
| Divider | main text at 12% | main text at 14% | Borders |
| Soft divider | main text at 6% | main text at 7% | Bar edges |
| Accent (green) | `#24483F` | `#8CC1AC` | Selection, primary buttons, links |
| Accent 2 | `#35655A` | `#A5D3C0` | Defined second accent |
| Text on accent | `#F5F2E8` | `#0F1D18` | Primary button labels |
| Soft accent | accent at 10% | accent at 14% | Selected tool circle |
| Yellow | `#F3D77A` | `#C9A93C` | Favorite star |
| Danger | `#9B3B3B` | `#D98080` | Delete, errors, conflict |
| Success | `#3F7A57` | `#7CC49A` | Defined success color |

### Page colors
| Part | Light | Dark |
|---|---|---|
| Paper | `#FFFEFA` | `#26241F` |
| Ruling | `#D9E0DC` | `#37403B` |
| Strong table line | `#B4C0BA` | `#4C5852` |
| Margin line | `#E3C9C2` | `#5A3A3A` |
| Template text | `#8E9189` | `#7F7B70` |
| Seyès main / fine / margin | `#A6AFD6` / `#CCD2EC` / `#E39A9A` | `#4A5170` / `#363B50` / `#7A4848` |

### Type
- **Titles:** Apple's system serif (New York), usually semibold: app name, titles on covers and in the editor, lock and tour titles. Titles under the library cards and the New notebook sheet title are sans.
- **Everything else:** the system sans font (San Francisco), using text styles that follow the iPad's text size.
- **Section labels:** small capitals style text, semibold caption, letter spacing 0.8, faint color.
- **Numbers:** fixed-width digits for counts, page numbers and sizes.
- **Hex field:** monospaced. **PIN keys:** rounded, 32 pt.

### Shape, depth and motion
- Corner radii: 10, 14, 20 and 28 pt. Main buttons and the toolbar are capsules.
- Floating toolbar: Liquid Glass on iPadOS 26+. On iPadOS 18, system blur with a 1 pt border and a soft shadow (12% black, radius 20, 10 down).
- Main spring: 0.38 s, bounce 0.25. Soft spring: 0.56 s, bounce 0.15. Quick fade: 0.22 s.
- **Theme menu:** System, Light, Dark. It appears in the library and the editor and applies to every open window at once.

### Logo
- Rounded square, green gradient `#3A6B5C` to `#1B3A32`, with a cream page `#F6F1E4`, folded corner, one handwritten wave and one line in `#24483F`.

---

## 2. Library screen

**Layout:** a sidebar on the left (272 pt) and a grid of notebooks on the right. The sidebar can be hidden.

### Sidebar, top to bottom
1. Logo (30 pt) and "OpenLeaf" in serif.
2. **Documents**, **Favorites**, **Trash**, each with an icon and a count at the right. Zero counts are hidden.
3. **Folders** heading, then each folder with its count.
4. **New folder** in green.
5. Footer, fixed at the bottom: iPad icon in a 34 pt circle, a status line, the document count, and the backup menu button (40 pt).

- The status line reads "Saved on this iPad", "iPad and iCloud", or "iPad and folder".
- The backup button turns red with a warning badge when automatic backup fails or its location can't be reached.
- Touch and hold a folder: **Rename**, **Delete Folder**. Deleting asks first and keeps the notebooks.
- Folders are one level deep. A notebook is in one folder or none.

### Backup menu (the app's settings menu)
| Group | Items |
|---|---|
| Backup | **Automatic backup…** with a status line; **Privacy and Your Data** |
| Manual | **Save Backup to Files**; **Restore from Backup** |
| Sync | **Sync Across iPads** switch with a status line; **Delete Sync Data from iCloud…** |
| Locks | **Lock with Face ID / Touch ID / Passcode / PIN** switch; **Use OpenLeaf PIN** switch; **Change PIN…** when a PIN is on |
| Help | **Show the tour**; **Send Feedback** (Reddit Community, Report a Bug on GitHub, Rate on the App Store); **About OpenLeaf** |

There is no separate settings screen.

### Top bar
- Title: the section or folder name.
- **Appearance** menu: System, Light, Dark.
- **Sort** menu: Recently edited (default), By name. The choice is remembered.
- **New** button (filled green capsule with a plus):
  - Notebook
  - Quick note
  - Whiteboard
  - Folder
  - Import
  - Move from another app
- Search field, always visible, with the hint "Search notes".

### Grid
- Cards 150-190 pt wide, 28 pt apart sideways and 30 pt apart down. Side margin 32 pt.
- "RECENTLY EDITED" or "BY NAME" label above the grid in Documents.
- **Card:** cover or thumbnail in 3:4, then the title (one line), then details such as "4 pages · Today" or "PDF · 1 page · Yesterday".
- PDFs show their first page, inked, with a green "PDF" badge at the bottom right.
- Whiteboards show their own thumbnail. A locked PDF or whiteboard shows a cover instead.
- Lock badge at the top left; yellow star badge at the top right.

### Notebook menu (touch and hold)
- Add to Favorites / Remove from Favorites
- Rename
- Duplicate (adds "(copy)")
- Move to Folder: each folder, Remove from Folder, New Folder…
- Share as PDF
- Lock Notebook / Remove Lock
- Move to Trash (red)
- In Trash: **Restore**, **Delete permanently** (red, no confirmation)

There is no multi-select, list view or Empty Trash. Trash never empties itself.

### Empty states
- **No notebooks:** "Create your first notebook", with **Create notebook** and **Import** buttons, and a card, "Coming from another app?", with **Move Your Notebooks**.
- Separate messages for no favorites, empty trash, empty folder and no search results.

### Opening a notebook
- It opens over the library, growing from 92% with a fade. It closes by shrinking to 96%.
- It opens at the last page used, with the last pen used in that notebook.

---

## 3. New notebook

A sheet at least 700 pt tall. A live cover preview (180 pt wide) is on the left and the options are on the right.

| Option | Details | Default |
|---|---|---|
| Name | Serif text field, 46 pt tall | Empty, saved as "Untitled notebook" |
| COVER | 8 swatches, 4 per row | Green linen |
| HOLIDAY | 6 swatches in a sideways row | - |
| TEMPLATE | 12 papers, your own templates, then **Add Template** | Lined |
| PAPER SIZE | A4, A5, Letter | A4 |

- The preview caption shows cover, paper and size.
- Selected items get a 2.5 pt green outline.
- Buttons: **Cancel**, **Create**.
- **Quick note** skips this sheet: Stone cover, lined paper, titled "Quick note" with today's date as the subtitle.
- **Whiteboard** skips it too: blank, titled "Untitled Whiteboard".

---

## 4. Papers, covers and templates

### Page sizes
| Size | Page units |
|---|---|
| A4 | 768 x 1086 |
| A5 | 630 x 891 (82% of A4) |
| Letter | 768 x 994 |
| Whiteboard | 2400 x 1800, fixed |
| PDF | 768 wide; height follows the PDF's first page |

### The 12 papers (sizes in page units)
| Paper | Pattern |
|---|---|
| Lined | Lines every 34, starting 110 down; red margin line at 84 |
| Grid | 28 squares |
| Dotted | 2.4 dots every 28 |
| Blank | Nothing |
| Cornell | Title area 96 tall; cues column 28% wide; summary area 196 tall; lines every 34; labels CUES, NOTES, SUMMARY |
| Graph | 7 squares, every fifth line stronger |
| Seyès | French school ruling: 8 mm squares with fine lines every 2 mm; margin after 3 squares |
| Music | Five-line staves, 10 between lines, 62 between staves |
| Weekly plan | "Week" line; 2 x 4 boxes for Monday to Sunday plus Notes; lines every 30 |
| Timetable | Time column and 7 days; rows 60 tall |
| Topic tracker | Subject line; topic list with checkboxes for Studied, Practiced, Reviewed; rows 34 tall |
| Mock exam review | Exam and date lines; 8 subject rows plus Total; columns Questions, Correct, Wrong, Blank, Score; "Topics I got wrong" below |

Papers are drawn by code, so they stay sharp at any zoom and export as vectors. Day names follow the app language.

### The 14 covers
| Cover | Top / bottom color | Detail |
|---|---|---|
| Green linen | `#2F5A4E` / `#203F37` | Linen weave |
| Linen | `#D9CFBA` / `#C7BBA2` | Linen weave |
| Navy linen | `#34466B` / `#243250` | Linen weave |
| Leather | `#6B4630` / `#4A2F20` | Dashed stitching |
| Kraft | `#C49A6C` / `#AD8357` | Plain |
| Stone | `#8F918A` / `#75776F` | Plain |
| Paper | `#F7F3EA` / `#EAE4D6` | Plain |
| Burgundy | `#7A2E3A` / `#5A1F2A` | Plain |
| Tartan | `#A3262E` / `#8A1F27` | Green, gold and black check |
| Snowflake | `#26385F` / `#1C2A4A` | White snowflakes and dots |
| Pine forest | `#1F4535` / `#16342A` | Trees and red berries |
| Kraft stars | `#C49A6C` / `#AD8357` | Gold stars on twine |
| Gold polka dot | `#8E2430` / `#761C27` | Gold dots |
| Candy cane | `#F7F3EA` / `#EDE6D6` | Red and green stripes at 35 degrees |

- Shape: 3:4, 4 pt corners on the spine side and 12 pt on the other, dark spine band 14 pt wide, two soft shadows.
- Cream label `#F4EEDF` with a serif title (15 pt, two lines, shrinks for long words) and an italic subtitle (11 pt).
- A cover can't be changed after the notebook is created.

### Your own templates
- **Add Template** offers **From Files (PDF or Image)** and **From Photos**. Only the first page of a PDF is used.
- Touch and hold a template: **Delete Template**.
- **Change Paper** (editor, More options) shows BUILT-IN PAPERS and MY TEMPLATES. **Apply to All Pages** changes the whole notebook but leaves your writing and imported PDF pages alone.

---

## 5. Editor layout

Top to bottom: top bar, toolbar strip, page. The page area is the background color with one page centered.

### Page position
- Page width is the window width minus 48 pt, up to 880 pt, starting 20 pt from the top. Corners are 6 pt with a soft shadow.
- One page shows at a time. Ink can't start outside the page, and anything past the edge is hidden.

### Top bar, left to right
Icons are 17 pt in 40 pt touch areas.

| Position | Item | Action |
|---|---|---|
| Left | **‹ Library** | Closes the notebook |
| Center | Title in serif, then "subtitle · Page 1 of 4 ⌄" | Opens **Go to page** when there is more than one page |
| Right 1 | Grid icon, **All pages** | Page overview |
| Right 2-3 | Up and down arrows | Previous and next page |
| Right 4 | Page with plus, **Add page** | Blank page; Page with Same Template; Page from Template; Add Pages from PDF… |
| Right 5 | Bookmark | Adds or removes a bookmark; fills green |
| Right 6 | Share icon | Share and Print menu |
| Right 7 | Appearance | System, Light, Dark |
| Right 8 | Toolbar icon | Shows or hides the toolbar; remembered |
| Right 9 | Arrows, **Full screen** | Full screen |
| Right 10 | Circled dots, **More options** | Panel below |

New pages go after the current page. On a whiteboard the page items are hidden.

### More options (300 pt panel)
| Item | Default |
|---|---|
| **Draw with Pencil only** | On |
| **Two-finger tap to undo** ("Three-finger tap to redo") | On |
| **Vertical Page Turning** | Off |
| Add to Favorites | - |
| **Change Paper…** (notebooks only) | - |
| **Delete this page** (red; asks first; needs more than one page) | - |

### Toolbar
A floating glass capsule, centered under the top bar. Buttons are 46 pt with 19 pt icons. The selected tool is green in a soft green circle.

Order: **Pen, Highlighter, Tape, Eraser, Sticky note, Add image, Lasso, Ruler** | 5 favorite colors, More colors | **Undo, Redo**

- Tap a tool to select it. Tap Pen, Highlighter, Tape or Eraser again for its options, a 350 pt popover.
- Color dots are 24 pt with a ring around the selected one. Tapping a color switches to the pen.
- Touch and hold a color: **Change this color…**, **Reset to default colors**.
- **More colors** is a rainbow circle, with your color in the middle if it isn't a favorite. It is dropped from the bar when space is tight.
- Undo and Redo fade when unavailable.
- Hiding the toolbar shrinks it into its top-bar button.

### Full screen
- Hides the status bar, top bar and toolbar.
- An "Exit full screen" pill shows for 4 seconds. A slim vertical handle always stays on the left edge.

---

## 6. Tools

### Pen
| Setting | Options | Default |
|---|---|---|
| Pen type | Ballpoint, Fountain, Felt-tip, Pencil, Crayon, Brush (3 x 2 buttons) | Ballpoint |
| THICKNESS | Slider 0.8-14.0, with a live curved preview | 3.0 |
| FAVORITES | 5 slots | Ink, Indigo, Green, Wine, Ochre |
| RECENT | Up to 8 | Empty |
| **More colors…** | Color panel | - |

- Pencil and Crayon draw at 2.4 times the slider value and Brush at 2 times, so all pens look similarly thick.
- Each notebook remembers its own pen type, color and thickness.

| Default color | Light | Shown in dark mode |
|---|---|---|
| Ink | `#1E2321` | `#EDE8DB` |
| Indigo | `#2E4A7A` | `#8FAEE0` |
| Green | `#2F6B4F` | `#8CC9A5` |
| Wine | `#7A2E42` | `#E0899F` |
| Ochre | `#B98A2E` | `#E3BB5A` |

**Color panel**
- **Grid:** 12 columns x 6 rows, 12 grays then 60 colors.
- **Spectrum** (opens first): saturation and brightness square 170 pt tall, with a hue bar below.
- Old and new color side by side, a Hex field, and an error for an invalid code.
- Buttons: **Add to favorites** ("Replace which color?") and **Use**.
- No eyedropper for picking a color from the page.

### Highlighter
- 6 colors: Yellow `#F3D77A` (default), Green `#A9DE9C`, Pink `#F5A9C6`, Blue `#A3CBF2`, Orange `#F8BF7F`, Purple `#C9B1EE`.
- One fixed width, 22, at 90% opacity. No thickness control and no snap to straight lines.

### Tape
- Widths: Thin 20, Medium 30 (default), Thick 44 page units.
- Colors: Yellow `#EBCB6A` (default), Green `#9CCBA8`, Pink `#E8A5B0`, Blue `#9DB8E0`.
- Drag straight for a strip. Drag diagonally for a box.
- Tap a tape to reveal what is under it, and tap again to cover. Revealed tape is 16% tinted with a dashed outline.
- **Cover all** and **Reveal all** buttons. Every tape is covered again when the page reopens.
- Tap or drag with the eraser to remove a tape. It can be undone. The ink underneath stays.
- Covered tape has pale diagonal stripes. In exports it is 38% opaque, so the text shows through.

### Eraser
| Mode | Behavior |
|---|---|
| **Partial** (default) | "Erases only where the circle touches." SIZE slider about 16-80 pt, default 22, with an actual-size preview |
| **Whole stroke** | "Erases the whole stroke you touch." |

- A circle follows the eraser, and also shows while the Pencil hovers.
- No pressure eraser, highlighter-only eraser or automatic return to the pen.

### Lasso
- Apple's standard lasso: freehand selection, then move, copy, cut, delete or duplicate from the system menu.
- It selects ink only, not images, notes or tapes.
- On iPadOS 27, a **Copy as Text** pill appears after selecting.

### Ruler
- Apple's on-screen ruler. Strokes snap to its edge; two fingers move and turn it.
- Page swipes and finger undo stop while it is on. It switches off when the notebook closes.

### Undo
- Covers ink, sticky-note ink and tape changes.
- Doesn't cover adding, moving or deleting images, or moving or deleting notes.
- History clears when you change page.

---

## 7. Page objects

### Sticky notes
- Added from the toolbar in the middle of the visible page, with a small bounce, and the keyboard opens.
- Starts at 210 x 170 page units; smallest 140 x 110.
- 22-unit handle strip: resize arrow at the left, grip in the middle, ••• at the right.
- Drag the strip to move it. Resize from the **top left** corner.
- Tap with a finger to type (16 pt, plain text only). Write on it with the Pencil using the current tool.
- Colors: Yellow `#F6E39A` (default), Green `#CFE6D2`, Pink `#F2C9CF`, Blue `#CFDDF0`.
- ••• or touch and hold: **Color**, **Delete Note**.
- Always shown in light colors with dark text `#2A2824`. 4 pt corners and a shadow.

### Images
- **Add image** menu: Take photo, Choose from Photos, Paste Copied Image, Add Today's Date.
- Images can also be dragged in from other apps. The page shows a dashed green outline while you drag.
- New images take up to 60% of the page width or 70% of its height, centered in view.
- They always sit under the ink.
- Tap an image with a finger to select it: dashed green frame, round handle at the bottom right, ••• at the top right.
- Drag to move. The corner handle keeps proportions.
- Menu: **Lock in Place** / **Unlock**, **Delete Image**. A locked image has a solid frame and a lock icon.
- Saved as JPEG at 85% quality, longest side 2048 pixels.
- No crop, rotate, flip, caption, border or layer order.

### Today's date
- Adds the full date in the current pen color, 22 units, serif, in the iPad's region format. It moves and resizes like an image and lightens on dark paper.

---

## 8. Page navigation and gestures

| Gesture | Result |
|---|---|
| Pinch | Zoom 100-400%, with a percentage badge |
| One-finger drag | Scrolls (Pencil only mode) |
| One-finger swipe left or right | Next or previous page (Pencil only mode, not zoomed) |
| Two-finger swipe left or right | Next or previous page |
| Two-finger tap | Undo, with an "Undone" badge |
| Three-finger tap | Redo, with a "Redone" badge |
| Pull past the end of the page | Next page, if Vertical Page Turning is on (80 pt pull) |
| Finger tap on tape, image or PDF link | Reveals, selects or opens it |

- **Page turn:** a book-style curl. In vertical mode the page slides up or down in 0.4 s. With Reduce Motion it is a 0.25 s fade.
- Finger undo ignores taps within 0.4 s of the Pencil lifting, to avoid palm touches.
- **Go to page:** type a number. Numbers out of range go to the first or last page.
- The dark badge at the top of the page shows for about 0.9 s.

---

## 9. Page overview

Slides up over the editor.

- **Header:** **Add page** at the left; "Pages" and "4 pages · touch and hold, then drag to reorder" in the middle; **Contents** (if the PDF has one), **Bookmarks** (if any) and **Done** at the right.
- **Grid:** thumbnails 150-200 pt wide with page numbers. The current page has a 3 pt green border.
- Bookmarked pages show a green ribbon. The Bookmarks button filters to them.
- Synced pages can carry a "Conflict" (red) or "Recovered" (green) label.
- ••• on each page: **Add Page After**, **Duplicate**, **Add Bookmark** / **Remove Bookmark**, **Delete Page** (asks first).
- Drag to reorder. No multi-page selection, rotation or moving pages between notebooks.
- **Contents:** indented headings with page numbers. The current section is highlighted.

---

## 10. PDF

- Opens a PDF as its own document, one page per PDF page, with ink on top.
- **Add Pages from PDF…** inserts another PDF after the current page, in any notebook.
- PDF pages always use light colors, even in dark mode.
- Contents list: up to 6 levels and 3,000 entries.
- Links: page links jump straight there. Web and email links ask "Open this link?" and show the address. They work by finger in Pencil only mode.
- Zoomed pages are redrawn sharply.
- Password-protected PDFs are refused.
- No PDF text selection, form filling, page rotation, page-range import or extra margins.

---

## 11. Search and handwriting

- Library search covers titles, subtitles, handwriting, and text in documents imported as PDFs (about the first 400,000 characters).
- Not searched: sticky-note text, and PDF pages inserted into a notebook.
- Results are whole notebooks. No page number, highlight or search inside a notebook.
- Locked notebooks match by title and subtitle only.
- Handwriting is read on the iPad, about 5 s after launch and 4 s after you stop writing. The text is not backed up or synced.
- **Copy Handwriting as Text** (Share menu) copies the page's text, with a "Text Copied" or "No handwriting found" notice. It doesn't convert ink on the page.

---

## 12. Import, export and print

### Import
- PDF, ZIP, a folder, or many files at once, from the Import button, "Open in", or the share sheet.
- One PDF opens immediately. Several show a progress card with **Cancel**, then a summary with any skipped files.
- Folders inside a ZIP or folder become OpenLeaf folders. Same-named folders are merged.
- **Move from another app** gives steps for GoodNotes and Notability, warns that old handwriting is not editable and audio is not included, then opens the file picker.

### Share and Print menu
| Section | Items |
|---|---|
| This Page | Share as Image; Share as PDF; Print This Page; Copy Handwriting as Text |
| Whole Notebook | Share Notebook as PDF; Print Notebook |

- PNG is twice the page size. PDFs keep paper and PDF content as vectors, but ink becomes a 2x image.
- Files are named after the notebook, with " - Page 3" for single pages.
- No export of a page range, Word, text, or an editable single notebook file.

---

## 13. Backup

### Automatic backup (off by default)
- Sheet sections: switch and status with **Back up now**; **Backup location** (iCloud or Folder); **Backups found**.
- A folder can be in any Files location, such as Google Drive, Dropbox, OneDrive, Nextcloud or a USB drive.
- Runs 60 s after edits stop, at most every 5 minutes while editing, and when you leave the app. Only changed files are copied.
- Statuses include Backup is off, Backing up…, Uploading to iCloud…, Last backup with date and time, and failure reasons.
- Each iPad has its own backup, with **Restore** beside it. Backups from other iPads can be deleted after a confirmation.
- Restoring only adds missing notebooks. It never overwrites or deletes.
- The app asks once whether to turn it on. If the library is empty and a backup exists, it offers to restore.

### Manual backup
- **Save Backup to Files** writes the whole library to one `.openleafyedek` file. Restoring also only adds missing notebooks.
- Your own templates are not included in either backup.

---

## 14. Sync

- iPad to iPad only, through the private part of your iCloud. Off by default.
- Statuses: Syncing…, Up to Date, Offline, iCloud Storage Full, Not Signed In to iCloud.
- Syncs notebooks, pages, ink, notes, tapes, images, PDFs and folders.
- If two iPads change the same ink, both versions are kept: the second becomes a bookmarked "Conflict" page.
- A page deleted on one iPad but edited on another comes back as "Recovered".
- **Delete Sync Data from iCloud…** removes the cloud copy and turns sync off everywhere. Notes on the iPads stay.
- Not synced: pen settings, your own templates, handwriting search text, the PIN.

---

## 15. Locks and PIN

### App lock
- Uses Face ID, Touch ID, Optic ID, the iPad passcode or the OpenLeaf PIN. Asks at launch and after leaving the app.
- Lock screen: 44 pt green lock, "OpenLeaf is locked", **Unlock**. It also hides notes in the app switcher.

### Notebook lock
- Needed to open, duplicate, share or unlock a notebook. Not needed to rename, move, trash or delete it.
- Locks again when you close it or leave the app. Lock screen: lock, title, "This notebook is locked", **Library** and **Unlock**.

### OpenLeaf PIN
- 6 digits, entered twice. Replaces Face ID and the passcode for both locks.
- Screen: lock icon, title, six 16 pt dots, a number pad with 76 pt round keys, **Forgot PIN**, **Cancel**. Wrong PINs shake the dots.
- Four wrong tries are free. Then the waits are 30 s, 1 min, 5 min, and 15 min each time after that.
- **Forgot PIN** resets it with the iPad passcode.
- Stored as a one-way hash in this iPad's keychain.

Locks cover the interface only. Files are not encrypted by the app. Setting a first PIN doesn't ask who you are, which is the bypass listed as finding 1. It is fixed on a development branch (18 December 2026) but not in any released version.

---

## 16. System integration

| Feature | Details |
|---|---|
| Small widget | Latest notebook with cover, title and page count, plus **Quick note** |
| Medium widget | Up to 3 recent notebooks, plus **Quick note** |
| Control Center | **Quick note** button |
| Shortcuts and Siri | **Quick note**; **Open Notebook** (locked notebooks are left out) |
| App icon menu | Last opened notebook; **Quick note** |
| Opens files | PDF and ZIP |
| Link format | `openleaf://` |

Widgets always use light cream `#F5F0E6` (approximate) with a green button. Locked notebooks show as "Locked notebook".

---

## 17. Keyboard and Apple Pencil

| Key | Action |
|---|---|
| P / H / T / E / L | Pen / Highlighter / Tape / Eraser / Lasso |
| Cmd N | New page |
| Cmd G | Go to page |
| Cmd Shift F | Full screen |
| Cmd Z / Cmd Shift Z | Undo / Redo |
| Cmd V | Paste an image |
| Esc | Close notebook, page overview or PIN screen |
| 0-9, Delete | PIN entry |

Pressing the key of the tool already in use opens its options. Shortcuts can't be customized.

| Pencil action | Result |
|---|---|
| Double-tap | Switches between eraser and last tool, showing the tool's name briefly |
| Squeeze (Pencil Pro) | Opens the quick menu, or follows the iPad's squeeze setting |
| Hover | Shows the eraser circle |

**Quick menu:** a 264 pt circle at the Pencil tip. The inner ring has Pen, Highlighter, Eraser, Lasso, Sticky note, Redo and Undo. The outer ring has your 5 favorite colors. The center shows the current tool and closes the menu. Undo and Redo keep it open.

---

## 18. First run and info screens

### Tour (5 pages)
1. "Welcome to OpenLeaf"
2. "Just like writing on paper"
3. "Cover it, then quiz yourself"
4. "Skip the blank page"
5. "Keep your notes safe"

- Each has an illustration, title, text, page dots and a 52 pt green button. **Skip** goes to the last page.
- The last page can turn on backup and links to the moving guide.
- Shown only on a new install with no notebooks.

### Other screens
- **What's new in OpenLeaf:** 9 items, shown once after updating.
- **Privacy and Your Data:** 7 plain statements and **View Source Code**.
- **About:** version, copyright and GPL-3.0 notice.
- **App Store rating:** requested once per version after three closed notebooks.

---

## 19. Main messages

| When | Message |
|---|---|
| Storage full or save fails | "Couldn't Save. Your latest changes couldn't be saved. Your iPad's storage may be full…" |
| Bad PDF | "This file couldn't be opened. It may be a damaged or password-protected PDF." |
| Delete page | "The notes on this page will be permanently deleted." |
| Delete folder | "The notebooks inside won't be deleted; they stay in Documents." |
| No iPad passcode | "App Lock needs a passcode on your iPad…" |
| iCloud account changed | "Sync stopped because the iCloud account changed. Notes on this iPad are safe." |

---

## 20. Accessibility and languages

- English, Turkish, German, Spanish, French, Italian, Brazilian Portuguese: all 521 texts in each.
- VoiceOver labels on tools, colors, pages and tapes. Color sliders can be adjusted with VoiceOver.
- Reduce Motion replaces curls, slides and springs. Text styles follow the iPad's text size.
- Photos are not inverted by Smart Invert.

## 21. Data and limits

| Item | Value |
|---|---|
| Notebooks, pages, folders | No limit set in code |
| Storage | One folder per notebook; ink saved per page |
| Autosave | 0.4 s after a stroke, and when leaving the app |
| Zoom | 1-4x |
| Favorite / recent colors | 5 / 8 |
| Image size | 2048 pixels longest side |
| PDF contents | 6 levels, 3,000 entries |
| Price | Free, no purchases or ads |

## 22. Not in the app

Audio and transcription, AI, flashcards, text boxes, shapes and shape snapping, fill, graphs, math conversion, document scanning, stickers, GIFs, comments, sharing links, live collaboration, presentation mode, laser pointer, infinite canvas, split view of two notes inside the app, nested folders, tags, version history, and iPhone, native Mac, Android, Windows and web apps.

"Shared" and "Gallery" sections exist in the code but are hidden. The gallery's text promises free templates, covers and stickers later.
