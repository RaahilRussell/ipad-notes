# Goodnotes: full product and UI spec

Version 7.2.4 (28 December 2026), researched the same day. Most reading was done on 7.2.2. Main focus is the iPad app; other platforms are in section 20.

**How to read this**
- Goodnotes is closed source, and I did not install it. Facts come from the maker's help center unless marked otherwise.
- **[pic]** = read from an official screenshot or video. Sizes and colors marked this way are approximate, and some pictures show older versions.
- **[Apple]** = iPhone, iPad and Mac only, or a subset of those.
- **[Pro]** = needs the Pro plan or AI Pass, as noted.
- Numbers in brackets such as (8900755183631) are help article ids: `https://support.goodnotes.com/hc/en-us/articles/<id>`.
- "Not published" means I looked and found no figure.
- Reviews, user reports, version history and privacy details are in `online-goodnotes.md`.
- The store still calls some purchases "Goodnotes 6". The app itself is now version 7.

## Contents
1. Visual design · 2. Library · 3. New document · 4. Paper, covers and templates · 5. Editor layout · 6. Tools · 7. Selection and handwriting editing · 8. Typed text and Text Documents · 9. Page objects · 10. Navigation and gestures · 11. Pages and PDF · 12. Search · 13. Audio and transcripts · 14. AI and study · 15. Whiteboards · 16. Sharing and presenting · 17. Import, export, backup · 18. Sync, trash, locks · 19. Settings · 20. Platforms and system integration · 21. Keyboard and Apple Pencil · 22. Plans and limits · 23. Not in the app · 24. Where sources disagree · 25. Videos and pictures checked

---

## 1. Visual design

**Character:** a strong blue header over a pale page area, with white floating tool menus. The library is white with bright, realistic folders and notebook covers.

### Colors [pic]
The maker publishes no color values. These were estimated from compressed pictures.

| Role | About | Seen in |
|---|---|---|
| Tab strip | `#2A4E82` | Top row of the editor |
| Main bar | `#3662A6` | Second row of the editor |
| Bar in Read Only Mode | near white | Editor |
| Selected tool | white rounded tile, icon partly filled cyan | Main bar |
| Selected pen in the menu | pale cyan square | Active tool menu |
| Page surround | very light grey | Editor |
| Cream paper | warm off-white with grey ruling | Editor |
| Links, New button | bright blue | Library, panels |
| Switches | green | Settings |
| Remove / reset | red | Settings, Clear Page |
| Recording | orange-red | Stop button, timer |
| Marketing turquoise | `#46BEDE` | App Store art |
| Marketing pale blue / lime / lilac | `#CADEFA` / `#DEF28A` / `#E2D6F6` | App Store art |

### Type [pic]
- Geometric sans-serif throughout, bold for titles. The font name is not published.
- No serif in the interface.

### Shape and depth [pic]
- Rounded white tool menus with soft grey shadows.
- Popovers are light grey with white grouped rows and a small pointer.
- Selected objects get a thin blue frame with handles and a round rotate handle below.
- Exact radius, spacing and animation values are not published.
- Apple's "Liquid Glass" style since 7.1.0.

### Dark mode
- **Android, Windows, ChromeOS:** follows the browser behind the app, such as Edge or Chrome (13665114301583).
- **iPhone and iPad:** follow the system's Dark Mode. Pages keep their paper color.

---

## 2. Library

### Layout [pic]
**Sidebar, top to bottom:** "Goodnotes" wordmark, Documents, Favorites, Shared, Marketplace. The selected row is pale blue. A connected calendar also appears in the library.

**Content area**
1. Search, bell (notifications) and account circle at the top right
2. "Documents" in large bold type
3. Filter at the left: All, Documents or Folders
4. Blue **+ New** button, view button, ••• and a cloud status icon at the right
5. Grid or list of items

**Each item:** folder or cover picture, a star at its top right, the name with a small ⌄, then date and time in grey.

### View and sort menu [pic]
Select Items; Grid or List; Date Created, Last Modified, Name or Type.

### Folders (15303674514191, 7353728016527)
- Folders inside folders. No depth limit is stated.
- Color plus an icon or emoji. On Android, Windows and web: any color, but one article says no icons there.
- Drag and drop to move. Multi-select to move, export or trash.

### Favorites and Shared
- Star documents, folders and bookmarked pages. They collect in Favorites.
- Shared has filters, and blue badges for changes you have not seen.

### Trash Bin
- Holds documents, folders and pages. **It never empties itself.**
- Opened from the Goodnotes menu, not the sidebar.
- Deleted audio clips skip it and are gone at once (7352758709391).

### Marketplace [pic]
- Search field; tabs for Home, Creators, Brand, Planners, Stickers & Tape, Templates and Education; a Saved button.
- Items show creator, tag, likes and price, such as $1.99 or $14.49.

---

## 3. New document

**+ New menu** [pic]: large tiles for **Notebook, Text Doc, Whiteboard, Import** and **Quick Record**, then rows for **QuickNote, Study Set, Image, Take Photo** and **Folder**. iPhone also shows **Scan Documents**.

| Item | What you get |
|---|---|
| Notebook | Pick a cover, paper, size, color, orientation and name |
| Whiteboard | Endless canvas |
| Text Document | Typed document with no pages |
| Study Set | Flashcards [Apple] |
| QuickNote | Blank notebook opened at once. On leaving: Save, Combine or Delete |
| Quick Record | A recording started from the library |

---

## 4. Paper, covers and templates (7353743758991)

- **Built-in groups** [pic]: Essentials, Writing Papers, Planners and more. They include blank, dotted, squared, ruled, Cornell, accounting, monthly planner and to-do layouts.
- Paper colors shown: white, cream and dark.
- **Covers** [pic]: plain colors and illustrated designs. The first page serves as the cover.
- **Your own templates:** PDF or image, first page only. Saved in groups.
- **Change Template** works on any page: template, color, size and orientation.
- **Sizes:** Goodnotes Standard, A7, A6, A5, A4, A3, Letter and Tabloid, portrait or landscape. Confirmed by the maker for Android, Windows and web in 2024; one independent source reports the same list on Apple.
- **Dynamic Templates:** custom sizes and themes. Made on Apple devices only; usable everywhere.
- Paid planners and papers in the Marketplace.

---

## 5. Editor layout [pic] (13682253498767)

### Row 1: tabs
Home icon, then a tab for each open document with its name, ⌄ menu and ×.

### Row 2: main bar
| Position | Items, left to right |
|---|---|
| Left | Sidebar, Search, Goodnotes AI, Read Only |
| Center | Lasso, Writing tools, Eraser, Text, Elements, Image, Shapes, Sticky Note, Laser Pointer |
| Center right | Microphone and accessories menu |
| Right | Add page, Share, ••• |

Tools that do not fit move under a ⌄ button.

### Active tool menu
- A white floating bar under the main bar. It changes with the tool.
- For pens: Pen, Pencil, Highlighter, Tape, Draw Shape, then three thickness marks, then color dots and a "+".
- It can sit at the top, bottom, left or right.
- **Undo and redo** sit in their own small white box, left or right.

### Accessories menu
Record & Summarize, Show Recordings, Zoom Window, Ruler, Time Keeper, then Toolbar Customization.

### Toolbar customization (8900755183631)
- Two tabs, **Tools** and **Accessories**. Red minus hides, green plus shows, handles reorder.
- Writing tools have their own list.
- Lasso and audio recording cannot be moved or hidden.
- Reset buttons, but no saved layouts. Not available in Text Documents.

### Sidebar (9497798035983)
- Icon tabs: **Pages, Outline, Audio**. Whiteboards show **Boards** and **Audio**.
- Can also open as a separate window.

### Read Only Mode
The bar turns light and shows "Read Only". Taps open links and scroll instead of drawing.

### iPhone [pic]
Same two blue rows. Fewer tools are visible and panels slide up from the bottom.

---

## 6. Tools

### Pen (7353756785679)
| Style | Behavior |
|---|---|
| Fountain | Line changes with pressure |
| Ball | Even line |
| Brush | Strongest pressure effect |

- **Lines:** solid, dashed, dotted.
- **Settings:** tip sharpness, pressure sensitivity (both 50% in the official picture), tip flatness and stroke stabilization, depending on the pen.
- Three quick thicknesses, each adjustable with a slider. The width range is not published.

### Pencil
Textured line with its own colors and widths.

### Highlighter
- Three widths, stabilization, and an option to always draw straight.
- Highlighting selected PDF text is always yellow.

### Colors (7353743265039)
- Each tool starts with 3 color slots and holds up to **12**. Slots are separate for each tool.
- **Color window** [pic]: tabs for Presets, Custom and History, an Edit button and a "+".
- Color wheel, HEX code and eyedropper.

### Eraser (7353718249231)
| Mode | Removes |
|---|---|
| Precision | Only what is inside the circle |
| Standard | A short piece of the stroke |
| Stroke | The whole stroke |

- Three sizes [pic].
- **Erase Filter:** switches for Pen, Pencil, Highlighter and Tape.
- **Clear Page**, and **Auto-Deselect** (off in the picture).
- Does not remove typed text, images or PDF text.

### Pen gestures
- **Scribble to Erase** and **Circle to Lasso**, without changing tools.
- **Draw and Hold:** turns a rough stroke into a clean shape.

### Tape
- Solid or patterned, including your own image patterns (100 x 100) and Marketplace tape.
- Tap with a finger to reveal or cover. Straight-line option. Remove all tape at once.
- **Shows in exported PDFs.**

### Shapes (13682939148943)
- **Menu** [pic]: Quick Diagramming, freehand Draw Shape, elbow connector, curved connector, square, circle, triangle, diamond, rounded square, thickness, color.
- Outline and fill colors, rounded corners, text inside, rotate, resize, lock.
- Connectors attach to shapes and follow them. Control points bend them.
- **Quick Diagramming:** tap a dot on a shape's edge to add a connected one.
- Snapping between nearby objects.

### Ruler (8254946748687)
- Pen, pencil and highlighter follow its edge.
- Two fingers turn it. **Set Angle** and **Set Position** take exact values.
- Inches or centimeters; numbers can be hidden.

### Laser pointer
Dot or trail. Leaves no mark.

### Layers [Pro] (16536297803535)
- iPad and Mac notebooks only. Marked experimental, and not included in the trial.
- Up to **5** per page. Each has an eye button.
- Cannot be locked, reordered, or have content moved between them.
- Exports include visible layers only.

### Zoom Window [Apple mobile]
Write large in a strip at the bottom. It moves along by itself, and the return height can be set.

### Time Keeper [iPhone and iPad]
Timer and stopwatch with laps and history.

---

## 7. Selection and handwriting editing

### Lasso
- Freehand or rectangle, with switches for what it can pick up.
- Move, resize, rotate, recolor, cut, copy, duplicate, delete, take screenshot, convert, bring to front or send to back.
- After adding an image, shape, sticky note or text box, the app returns to the lasso.

### Edit Handwriting (10779441732111)
- Drag a side handle and the words reflow to the new width, like typed text.
- Select single words, straighten several lines, align left, center or right, and recolor.

### Handwriting spellcheck
- Marks errors and corrects them **in your own handwriting**.
- Dutch, English, French, German, Italian, Portuguese, Spanish and Turkish. Has a personal dictionary.

### Restyle
Neatens handwriting using the maker's styles. Runs on the device and is free on Apple devices. Same 8 languages.

### Convert
- **To text:** replaces or copies.
- **To a graph** [Apple]: 2D graphs from typed or handwritten equations. They update as you edit, with zoom and pan.
- **To math:** a clean equation that can be edited as LaTeX, or shared as LaTeX or an image (7443597657231).

---

## 8. Typed text and Text Documents

### Text in notebooks (7353727615375)
- **Text boxes:** font, size, color, bold and similar, alignment, spacing, lists, box style. Styles can be saved as default.
- Your own fonts on Apple devices. The article says only Helvetica is supported across platforms.
- **Full-page typing:** does not flow onto the next page by itself.
- Links to websites and to pages in the same or another notebook or whiteboard. Images and handwriting cannot carry links.
- Apple Scribble works in text boxes.
- No checkboxes, superscript or subscript here.

### Text Documents (13692184123279)
- One long page with no page breaks, built from blocks. Drag a block by its handle, or type **/** for the menu.
- Paragraph, Heading 1–3, quote, bullet, numbered and nested lists, checklist, code, table, image, video.
- **Tables:** merge or split cells, resize columns, reorder.
- Superscript and subscript.
- **Bar** [pic]: Aa (format), table, image, microphone.
- The first line becomes the document name.
- No drawing or handwriting. Export as PDF or print.
- Live editing with others needs Pro.

---

## 9. Page objects

- **Images:** from photos, camera or files. Crop as a rectangle or freehand; transparent PNGs work. No flip or mirror.
- **Elements:** reusable stickers in collections. Make your own from a lasso selection.
- **GIFs:** through GIPHY, on every plan. Needs the internet.
- **Sticky notes** (16348150581647): color, formatted text, rotate, collapse, and handwriting that moves with the note.
- **Lock** (14140907007375): images, sticky notes, shapes and text boxes, one at a time. You can still write over them.
- **Cannot be locked:** handwriting, Elements, arrows and connectors.
- **Comments** (7353743253135): pinned threads on a page, notebook or object.

---

## 10. Navigation and gestures

| Action | Result |
|---|---|
| Swipe | Next page, sideways or vertically by setting |
| Pull past the last page | Adds a page, if **Pull to Add Page** is on |
| Pinch or double-tap | Zoom |
| Two-finger double-tap | Undo |
| Three-finger double-tap | Redo |
| Touch and hold | Menu, such as Add Comment |

- The undo gestures cannot be turned off.
- Tabs for open documents, and several windows on iPad.
- Two documents side by side through iPad Split View. **No two-page view of one document.**
- Zoom percentage button on whiteboards [pic]. Zoom limits are not published.

---

## 11. Pages and PDF

### Pages panel [pic]
- "All Pages" filter, thumbnails with page numbers, a red bookmark on marked pages, and a dashed "+" tile to add a page.
- **Select pages:** Copy, Rotate, Export, Mark as Seen, Move, Move to Trash, Select All.
- Drag to reorder, or copy or drag pages into another document.

### Outlines and bookmarks
- Add outline entries by hand, up to 3 levels, or have AI build them.
- A PDF's own contents list is imported.
- Outline entries are searchable.

### PDF
- Write on imported PDFs and follow their links.
- Touch and hold PDF text to Highlight, Strikeout, Define, Speak or Copy.
- Merge PDFs or notebooks by importing or moving pages.
- **No added margins, and highlights cannot be collected into a list.**
- PDF text is searchable only if the file already has readable text.
- **Forms:** fill them with handwriting or text boxes. Interactive form fields are not recognized.
- **Signatures:** save a drawn one as an Element and stamp it.
- Password-protected PDFs: not documented, and the few user reports conflict.

---

## 12. Search

- Finds handwriting, typed text, PDF text, scans, titles, outlines and transcripts.
- Works across the library or inside one document.
- **Handwriting languages:** Chinese (Traditional and Simplified), Dutch, English, French, German, Italian, Japanese, Korean, Portuguese, Russian, Spanish, Thai, Turkish.
- No right-to-left languages.

---

## 13. Audio and transcripts

### Recording (7352688559631)
- Start from the microphone menu. A small box shows a sound icon, an orange-red stop button and the time [pic].
- Free plan: **20 minutes per notebook**. Paid: unlimited.
- Option to reduce background noise.
- Rename or delete clips. Single clips can be exported on iOS.

### Note Replay [Apple], notebooks only
| Style | What you see |
|---|---|
| Spotlight (default) | Future strokes are faded |
| Real-time reveal | Strokes appear as you wrote them |
| Static | Everything stays visible |

- **Player** [pic]: speed button (1.0x), 10 seconds back, play, 10 seconds forward, •••, then a progress bar with marks where you wrote.
- The list of speeds is not published.

### Transcripts
| Type | Languages | Plans |
|---|---|---|
| On-device [Apple] | 9 listed; needs an A15 or M1 chip or newer and a download | All |
| Cloud | 99 | Pro, AI Pass |

- **Only made while recording.** Old or imported audio cannot be transcribed.
- Stops after 3 hours.
- Summary and Transcript tabs, with blue time links.

---

## 14. AI and study

### Goodnotes AI (10779112528399)
- Opens as a floating box, sidebar or window. The assistant is a cyan smiley ball [pic].
- **Create Mode off:** asks and answers. **Create Mode on:** changes the page.

| Feature | Plan |
|---|---|
| Questions and quizzes | Free: 5 each per month. Essential: unlimited |
| Handwriting spellcheck, Math Assist | All |
| Solve and Teach Me for math (uses Wolfram Alpha) | Essential and up |
| Create Mode, diagrams, image generation | Pro, AI Pass |
| Live meeting summary, generated notes | Pro, AI Pass |
| Basic recording summary | Special Edition, Essential |

- **Math Assist:** finds mistakes and suggests results as you write. iOS only, English notebooks.
- **Credits per month:** Free 10; Special Edition, Essential and Pro 525 (about 3 hours of audio); AI Pass adds 6,300.
- **Task apps** [Pro]: send notes to Asana, Microsoft To Do or Todoist. iPad, Mac and Windows.
- **ChatGPT and Claude:** they *create* Goodnotes documents, whiteboards and diagrams for you to import. All plans (15790373823887).
- Blocked in Afghanistan, Belarus, Iran, Macau, North Korea, Russia, Syria, Ukraine and Venezuela.

### Study Sets [Apple]
- Flashcards with typed text, images or handwriting.
- **Smart Learn:** shows hard cards more often. Answers are "Still Learning" or "Knew It" [pic].
- **Practice Mode:** every card in order, with shuffle, read aloud and scratch paper [pic].
- Import CSV, TSV or TXT. Export as a Goodnotes file.

---

## 15. Whiteboards

- Endless canvas, with several boards in one file.
- Choose name, language, background and color. Dot grid by default.
- All drawing tools, connectors and sticky notes. Audio works, but Note Replay does not.
- **Minimap** on iPhone and iPad.
- A notebook can be turned into a whiteboard on iOS.
- Zoom was designed for 5% to 400% in the 2025 beta. Current limits are not published.
- There is a content limit, but the figure is not published.

---

## 16. Sharing and presenting

### Sharing (7353695997839)
| Type | Plan |
|---|---|
| Open a shared document and comment | Free |
| Public link | Essential and up |
| Private invites by email | Pro |
| Live editing with **Turbo Sync**, up to 50 people | Pro host |

- Anyone with a public link can open the document.
- Live cursors with names [pic].
- Folders cannot be shared.
- Comments: threads with links. Edit and resolve on Apple devices only. No @mentions.

### Presentation Mode (7353727934223) – iPad and iPhone only
| Choice | Audience sees |
|---|---|
| Mirror Entire Screen | Everything |
| Mirror Presenter Page | Your page and zoom, no tools |
| Mirror Full Page | The whole page, no tools or zoom |

On iPadOS 27, other apps in Split View may still appear on the external screen (18600935780623).

---

## 17. Import, export, backup

### Import
- PDF, JPG, PNG, Word, Goodnotes files. PowerPoint on iPhone and iPad only.
- Email to Goodnotes: PDFs up to 25 MB, paid plans.
- Google Drive, OneDrive, Box and Dropbox connections [Pro].
- Free: 5 MB per file. Android, Windows and web: 1 GB for PDF, 200 MB for Goodnotes files.
- No audio, video or Excel.

### Export
- **PDF** (flattened or editable), **Image**, or **Goodnotes** file. Folders export as a ZIP.
- **Options** [pic]: page background, annotations, sticky notes, PDF format, handwriting recognition.
- Free plan adds a watermark.
- No Word or text export.
- A CSV option was added in 7.1.16; the maker does not say what it covers.
- Android, Windows and web cannot export Goodnotes files, according to their feature page.
- Notes with audio must be exported as a Goodnotes file to keep it.

### Backup
- **Auto Backup** [iPhone and iPad]: one-way to Google Drive, Dropbox, OneDrive or WebDAV. About every 12 hours, or every 1–2 minutes.
- **Leaves out locked documents and comments.**
- **Manual backup** [Apple]: the whole library in one ZIP.
- Android, Windows and web have no full backup.

---

## 18. Sync, trash, locks

- **iCloud:** between iPhone, iPad and Mac.
- **Goodnotes Cloud:** between Apple and other devices. **Pro only**, and still being rolled out.
- On Android, Windows and web, notebooks always live in Goodnotes Cloud.
- Cloud libraries unused and unpaid for 2 years may be deleted.
- No version history article found.

### Locks [Apple]
- Lock single notebooks and whiteboards, not folders.
- One password for all of them, with a hint. Face ID or Touch ID also work.
- Locks again 2 minutes after you leave.
- **Files are not encrypted by the lock, and a forgotten password cannot be reset.**

---

## 19. Settings

### Document Editing window [pic]
| Setting | Picture shows |
|---|---|
| Automatic Screen Lock | On |
| Status Bar | On |
| Pull to Add Page | On |
| Show Page Number | On |
| Scrolling Direction | Horizontal |
| Show Hover Preview | On |
| Toolbar Customization | – |
| Tool Position | Top |
| Undo and Redo Position | Left |
| Zoom Window: Auto Advance | On |

These may not all be defaults. Other areas cover stylus and palm settings, Cloud & Backup, templates, password protection, language, account and Trash Bin.

---

## 20. Platforms and system integration

| Platform | Requirement and main limits |
|---|---|
| iPad | iPadOS 18.6 or 18.7+ (sources differ); the most complete version |
| iPhone | Same; no layers |
| Mac | macOS 15.6 or 15.7+; no Presentation Mode or Time Keeper |
| Vision Pro | visionOS 2.6+ on the App Store |
| Android | **Tablets only.** Android 14+, 4 GB memory, 8-inch screen. Browser-based |
| Windows | Windows 10+. Browser-based, with a newer app adding on-device AI on eligible HP computers (December 2026) |
| ChromeOS | 128+ |
| Web | Chrome or Edge 91+ |

- **Missing outside Apple devices:** Note Replay, Study Sets, locks, widgets, Math Assist, full backup, resolving comments.
- **Offline off Apple:** recently opened notebooks can be edited and new ones made. No export, favorites or bookmarks offline. Signing out removes local copies.
- **Widgets** [Apple]: QuickNote and up to 4 favorites.
- **Siri** on iOS 27: make notes from text, a PDF or an image, open folders, and summarize notes. Not in the EU.
- **Calendars:** one calendar in the library, Google or Outlook. Showing events on planner pages is experimental, Google only and needs Pro.
- **Languages:** 15 for the interface.
- **Accessibility:** the App Store page lists no declared features.

---

## 21. Keyboard and Apple Pencil

### Tools: single keys (17220521238159)
| Key | Tool | Key | Tool | Key | Tool |
|---|---|---|---|---|---|
| P | Pen | 2 | Pencil | H | Highlighter |
| E | Eraser | V | Lasso | T | Text |
| D | Draw shape | S | Shape | I | Image |
| M | Elements | A | Tape | N | Sticky note |
| L | Laser | R | Ruler | K | Time Keeper |
| W | Writing tools | | | | |

### Actions
| Action | Keys | Action | Keys |
|---|---|---|---|
| New window | ⌘N | New notebook | ⌥⌘N |
| QuickNote | ⇧⌘N | Text Document | ⇧⌘T |
| Whiteboard | ⇧⌘W | Close tab | ⌘W |
| Tabs 1–9 | ⌘1–9 | Find | ⌘F |
| 100% zoom | ⌘0 | Fit page | ⌘9 |
| Go to page | ⌥⌘G | Duplicate | ⌘D |
| Export | ⇧⌘E | Share | ⇧⌘S |
| Print | ⌘P | Add link | ⌘K |
| Goodnotes AI | ⌥⌘A | | |

⌘9 is listed for both "fit page" and the ninth tab.

### Apple Pencil
- **Double-tap:** follows your setting, such as switching to the eraser.
- **Squeeze (Pro):** opens a tool palette.
- **Barrel roll (Pro):** turns the Fountain Pen tip.
- **Hover:** previews the tool.

---

## 22. Plans and limits

US prices read 28 December 2026.

| Plan | Price | Main contents |
|---|---|---|
| Free | $0 | 3 files (total or of each type; sources differ), 3 folders, 100 MB, 20 minutes of audio per notebook, watermark |
| Essential | $11.99/yr | Unlimited documents and audio, 5 GB, no watermark, math AI, public links |
| Special Edition | $35.99 once | Apple only. Paid note features, no Goodnotes Cloud |
| Pro | $35.99/yr | Adds sync with non-Apple devices, live editing, Create Mode, cloud transcripts, layers |
| AI Pass | $9.99/mo extra | 6,300 more credits and the full AI set. Not on Free |
| Teams | $120/person/yr | Admin tools |
| Enterprise | Quote | Admin and deployment |
| K-12 schools | Free | Through a school |

- The App Store also lists an older "Goodnotes 6 One-Time Payment" at $28.99.
- Special Edition varies by region and is hidden while you have a subscription.
- Trials: 7 days, or 30 for Teams.
- **Family Sharing:** Special Edition and Essential. Not Pro or AI Pass.
- After downgrading, extra notebooks become view-only.
- App size is about 1.2 GB. App Store rating 4.7 from about 477,000 ratings.

**Privacy**
- App Store label: **Identifiers may be used to track you** across other companies' apps and websites. Device ID, usage and diagnostics are "not linked to you".
- The policy says it never sells or rents your data or notebook content.
- AI training on your data happens only if you give explicit consent, according to the policy.
- Google Play lists sharing of device IDs, usage and crash data for analytics.
- The terms give Goodnotes a broad, permanent license to your content for running and improving the service. You keep ownership.
- The maker says data is encrypted on Amazon's servers and claims SOC 2 Type II, SOC 3 and ISO 27001. No end-to-end encryption claim found.

---

## 23. Not in the app

From the maker's own list of requests unless marked *:
- Two-page view, added PDF margins, collecting highlights
- Inserting audio or video files in notebooks
- Flipping images, more eraser sizes, compass or protractor
- Folder sharing, right-to-left languages
- Converting several pages of handwriting at once
- Android phone app
- Version history for a document, library tags, podcasts * (none found)
- Transcribing an existing recording *

---

## 24. Where sources disagree

| Topic | Conflict |
|---|---|
| Sync with non-Apple devices | Plan article lists "cross-platform sync" under Essential; the sync article and FAQ say Pro only. The FAQ is newer and explicit |
| Apple versions | App Store: iOS 18.6, macOS 15.6, visionOS 2.6. Help: 18.7, 15.7, 1.2 |
| Free plan | Pricing page: 3 files in total. Help: 3 of each type |
| Create Mode off on Special Edition | Text says included; the table in the same article says no |
| Handwriting to text on Windows | One article says no; the September 2026 feature page says yes |
| Goodnotes files off Apple | Feature page says they cannot be exported; a general FAQ suggests exporting them |
| Audio in shared documents | One article says collaborators can play it; another says not through a link |
| Free users and shared documents | A 2025 article says they cannot edit; other wording is looser |
| Edit Handwriting languages | One article says English only; others show more |
| Folder icons off Apple | One article says not available; another allows any color |

---

## 25. Videos and pictures checked

**Videos** – I looked at still frames through each one, without sound:
- [Getting Started on Android, Windows and Web](https://www.youtube.com/watch?v=Tb8k8xGHfS8), 2:44, October 2023. Older design.
- [How to customize your toolbar](https://www.youtube.com/watch?v=7CQmfGRvMpI), 0:32, November 2025

Two more embedded videos cover drag and drop and stray Pencil marks. I opened only their titles and dates.

**Pictures**
- App Store: 10 iPad and 10 iPhone images
- Help center: 64 pictures, including toolbar, eraser, color, shape, layer, page, audio, flashcard, export and settings screens

**Text**
- Help center (288 articles downloaded; the relevant ones read), pricing page, App Store page, and 2026 release posts for April to September
