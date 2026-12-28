# Notability: full product and UI spec

Version 16.16.2 (iPhone, iPad, Mac), researched 28 December 2026. Main focus is the iPad app; other platforms are in section 20.

**How to read this**
- Notability is closed source, and I did not install it. Facts come from the maker's help center unless marked otherwise.
- **[pic]** = read from an official screenshot or video. Sizes and colors marked this way are approximate, and some pictures show older versions.
- **[Cloud]** = needs a Notability Cloud library. Not available in an older iCloud library.
- **[iCloud]** = only in an older iCloud library.
- Numbers in brackets such as (16300155) are help article ids: `https://support.gingerlabs.com/en-us/articles/<id>`.
- "Not published" means I looked and found no figure.
- Reviews, user reports, version history and privacy details are in `online-notability.md`.

## Contents
1. Visual design · 2. Library · 3. New note · 4. Paper and templates · 5. Editor layout · 6. Tools · 7. Selection and conversion · 8. Text · 9. Media and page objects · 10. Navigation and gestures · 11. Pages and PDF · 12. Search · 13. Audio and transcripts · 14. AI and study · 15. Whiteboards · 16. Sharing and collaboration · 17. Import, export, backup · 18. Sync, history, locks · 19. Settings · 20. Platforms and system integration · 21. Keyboard and Apple Pencil · 22. Plans and limits · 23. Not in the app · 24. Where sources disagree · 25. Videos and pictures checked

---

## 1. Visual design

**Character:** white, clean and rounded, with floating toolbars over the page. Bold display titles sit against a plain sans-serif interface.

### Colors [pic]
The maker publishes no color values. These were sampled from compressed screenshots, so expect small errors.

| Role | About | Seen in |
|---|---|---|
| Page, cards, toolbars | `#FFFFFF` | Editor, library |
| Sidebar, side panels, header strip | `#F5F5F8` | Library, Content Manager, note title area |
| Selected chips, buttons | `#EDEDED` to `#E9E9F0` | Style picker, flashcard buttons |
| Interface blue | `#4478FC` | New button, sliders, selected rings, links |
| Pale blue | `#EEF2FF` | Flashcard import area |
| Icons | dark slate grey outline | Toolbox |
| Correct answer | green | Quiz |
| Recording | red | Stop button, timer |
| Marketing blue | `#5596FF` | App Store art |
| Marketing cream | `#F5EDDA`, `#FFF5E8` | App Store art |

### Type [pic]
- **Interface:** a rounded geometric sans-serif. The font name is not published.
- **Library titles:** heavy, chunky display serif, such as "Recipes" or "Gallery".
- **Flashcards:** the term is set in a large serif in the help article picture.
- **Marketing:** heavy sans-serif paired with an elegant serif, often italic.

### Shape and depth [pic]
- White cards with rounded corners and soft grey shadows.
- Popovers are white, more rounded, with a small pointer to the button that opened them.
- Selection is shown with a thin blue ring around the color, size or style.
- Color choices are circles. Style and tape choices are pill shapes.
- Exact radius, spacing and animation values are not published.

### Themes
- Light, Dark, Dark Blue, Jet Black "and more" (16300218). The full list is not published.
- **Match Theme to iOS Appearance** follows the device and remembers your preferred dark theme.
- **Content Matches Theme** also turns the note page dark. Photos and non-custom stickers are not inverted; images inside PDFs are (16300151).
- Dark and tinted app icons. Widgets also support tinting on iOS 26.
- "Liquid Glass" styling on iPhone (iOS 26+) and Mac (Tahoe+) since 16.13.

---

## 2. Library

### Layout [pic]
Two areas: a grey sidebar on the left and white content on the right.

**Sidebar, top to bottom**
1. Gear (Settings), top left
2. Search field
3. Notes, with a count
4. Gallery
5. Folders heading with a "+"
6. Folder tree, each with a color; the selected row has a grey-blue background

The screenshots show the older names "Subjects" and "Dividers". Both became **Folders** in version 16.0. A **Home** tab has also been added since.

**Content area**
- Top right: options (•••) and a blue **+ New** button
- Large title
- Grid of about 3 columns: square thumbnail, bold title, grey date
- Orange star badge on favorites
- Notification menu at the top right of the library

### Views (16300162)
| View | Shows |
|---|---|
| All Notes | Everything |
| Recents | Last 10 opened |
| Favorites | Starred notes |
| Unfiled | Notes outside any folder |
| Shared | Notes shared by link |

- List or grid.
- Sort by Name, Modified Date or Created Date.

### Folders (16300020)
- Up to **6 levels** in total: a top folder plus 5 more.
- No limit on notes in a folder. Two folders can have the same name.
- The count shows notes directly inside, not in subfolders, and appears when the folder is selected.
- Tap to select. Tap again, or tap the arrow, to expand or collapse.
- Drag a folder into another folder to nest it.
- **Touch and hold menu:** rename, edit, insert folder, sort folders.
- **Edit options:** color, emoji [Cloud], lock [iCloud], delete, then Save.
- **Colorful Folders** setting: a colored border around each folder, or bullet points when off.

### Notes in the library (16300118)
- **Touch and hold:** rename, duplicate, favorite, delete, export, export options, add note cover [Cloud].
- Swipe left to right on a name to delete.
- **Select Notes** in the options menu: select all, move, duplicate, favorite, export, delete.
- Drag one or many notes onto a folder.
- **Note covers** [Cloud]: preset designs only. A page of the note cannot be used as its cover (16299996).
- **Recently Deleted** is inside Settings and keeps notes for 30 days.

### Home tab
- Recent notes, recording and importing in one place.
- Flashcards, quizzes, exam prep and recent study materials.
- Calendar events, and one-tap chat suggestions.

### Gallery (16300109)
- Public notes and templates from other users. Browse **Discover** or **Popular**, or search words and #tags.
- **Publishing:** title, description, up to 10 tags, optional convert to template.
- Published notes are public. A note cannot be in the Gallery and link-shared at once.
- Likes, comments, follows, Trending and other people's profiles are web only.
- Not available in China Mainland, Hong Kong or Macau. Ages 16+.
- [pic] 3-column cards with a "Template" pill, title, author, avatar initial, heart count and blue open button. Newer versions have dropped likes in the app.

---

## 3. New note

**Tap + New** to open a blank note straight away. There is no setup form.

**Shortcuts at the bottom of the empty page** [pic]: Rule · Grid · Dot | Import · Templates · YouTube. The help text also lists Scan and Whiteboard.

**Touch and hold + New:** import, bulk import, document scan, template settings, planners and worksheets.

**Other ways to start:** record button in the library (creates a note and starts recording), widget, Siri, ⌘N, or ⌥⌘N for a template.

**Defaults you can set:** title (with optional date and time), template, view, text box paper, narrow margins.

An empty whiteboard or note is removed automatically if you leave it blank (18531368).

---

## 4. Paper and templates

### Basic papers (16300179)
Plain, Rule, Grid and Dot. Lines run to the edge of the page.

**Ten spacings.** The maker lists some in inches and some in centimeters:

| Step | Size | Step | Size |
|---|---|---|---|
| 1 | ½ cm | 6 | ¾ in |
| 2 | ¼ in | 7 | 2 cm |
| 3 | 1 cm | 8 | 1 in |
| 4 | ½ in | 9 | 3 cm |
| 5 | 1½ cm | 10 | 1½ in |

Adjusted with a slider behind three blue vertical dots at the template's bottom-right corner.

### Page setup
- **Sizes:** Letter, Legal, Tabloid, A3, A4, A5, A6, A7, plus Letter (Optimized), which is recommended for use across iOS and Mac.
- Portrait or landscape, and a paper color.
- One template per note.

### Other templates
- "20,000+" templates in the Gallery (maker's claim).
- Categories include Basic, Education and Creative. Isometric and multi-column paper are included.
- Planners and worksheets, including a free 2027 Digital Planner.
- **Your own:** from a file, or from a page through Content Manager > Create Template. A multi-page PDF uses only its first page.
- Downloaded Gallery templates stay on that device and do not sync.

---

## 5. Editor layout

### Top bar [pic]
Three separate floating white cards over the page.

| Card | Contents, left to right |
|---|---|
| Left | Back to library (an arrow on iPad, a sidebar icon in the web-style view) |
| Center | Toolbox |
| Right | Undo, redo, options (•••), Learn (page with a sparkle), Content Manager (stacked pages) |

- Learn and Content Manager turn blue when their panel is open.
- A share or people button shows how many collaborators are in the note [Cloud].
- When space is short, buttons move into an overflow menu. Content Manager moves last, after Redo and Share.
- The note title sits at the top of the page on a light grey strip. Tap it to rename.

### Toolbox [pic]
- One row of outlined icons, with a divider before the last group and a "›" chevron for the next page.
- The active tool is drawn darker. Pen, pencil and highlighter icons show their ink color.
- **Second row (the style tray)** appears for the active tool, in three parts split by thin lines:
  1. Color circles, then a grey "+" circle
  2. Three size circles, each with a small, medium or large dot
  3. Style button and extras
- It can be moved to other positions on the screen.

**Customizing (16300068)**
1. Swipe left on the toolbox and tap the settings icon.
2. A "Toolbox" sheet opens with Cancel and Done.
3. Drag to reorder, tap to duplicate or hide. Hidden tools collect at the bottom under **Hidden Tools**.

You can duplicate the pen, pencil, highlighter and eraser, each with its own color and style. The selection tool can also be duplicated to keep both the box and freehand versions.

### Options menu (•••)
Share settings, quick share, export options, publish to Gallery, template settings, view settings, note info (including handwriting language), Start Study Session, version history [Cloud], comments [Cloud].

### Side panel [pic]
- Opens on the right at up to roughly 45% of the width, with a drag handle on the divider.
- Used for Learn, transcripts, Smart Notes, chat, comments and version history.

### Focus Mode (16300005)
- Four-finger tap, or ⌘⇧F.
- Everything hides except one floating button for the active tool, which can go in any corner.
- With the hand tool, nothing is shown at all. The audio tool stays if recording.

### Two notes at once (16300213)
- **iPad:** swipe from the left edge for the **Note Switcher**, hold a thumbnail, then choose Open On Right or Open On Bottom. You can also drag it in.
- Swap the notes, or switch between side by side and stacked.
- **Mac:** open the second note in a new window.

---

## 6. Tools

### Pen
- **Styles** [pic]: solid, pressure-sensitive, dashed, dotted.
- **Stabilization:** Low (default), Medium, High. Set per tool or for all tools (18321210).
- **Quick sizes:** three in the tray. The full width range is not published; 1.5 and 2.5 were added in 16.12.5.

### Pencil (16300131)
- Textured line. Tilting the Apple Pencil makes it thicker; pressing harder makes it darker.

### Highlighter (16300200)
- See-through ink drawn behind text. Same styles and color options as the pen.
- **Smart Highlighter:** touch and hold a word in a PDF, then drag. It snaps to the text.
- Hold at the end of a stroke for a straight line.

### Calligraphy pen [Cloud] (16764640)
- Nib angle slider with a live preview. 0° is flat; 30° and 45° suit right-handers; negative angles suit left-handers.
- Apple Pencil Pro barrel roll sets the angle, fixed when each stroke begins. **Lock angle** ignores the roll.
- Has a Stabilization switch, and keeps its own color and width.

### Colors (16300155)
- Up to **8** quick colors in the tray, and a palette of **64** slots.
- Add by color wheel, HEX code or eyedropper.
- Double-tap a color to edit it. Touch and hold to delete it.

### Eraser (16300189)
- **Partial** cuts strokes, and the pieces can be edited separately. **Whole** removes full strokes.
- Adjustable size. The number of sizes is not published.
- **Auto-Deselect** returns to the previous tool after erasing.

### Tape (16696325)
- Draw over content to hide it; tap to reveal. A colored border marks revealed areas, and tapping inside covers them again.
- **12 sizes**, 4 starting colors and up to 8 quick colors.
- **9 patterns** [pic]: diagonal stripes, grid, dots, solid, stars, flowers, hearts, waves, checkers.
- The eye button hides or shows all tape at once.
- Removed with the whole eraser.
- Left out of exports, except notes published to the Gallery.

### Held shapes (16300159)
- Draw, then hold until it snaps: circle, ellipse, triangle, square, rectangle, pentagon, hexagon, arrow, straight line.
- Three points on a line let you bend it. Red guides help align shapes.
- **Ink Fill** [Cloud]: touch and hold inside a closed shape to fill it.
- Shapes can be locked [Cloud].

### Shapes tool [Cloud on Apple devices] (18531529)
- Rectangle, ellipse, triangle, star, diamond, polygon (5 to 8 sides), line or arrow.
- Drag to draw, or tap for the default size.
- Fill color, outline color, thickness, solid/dashed/dotted, and text inside.
- **Two edit modes:** Resize (8 handles) or Edit points.

**Connectors**
- Link shapes, images, stickers, math blocks and groups, and follow them when moved.
- Drag one of 4 side dots to connect. Tap a dot to add a connected copy.
- Path: straight, elbow (default) or curved.
- Ends: none, arrow, triangle, circle or diamond.
- Can carry a text label. Lines snap to 0°, 45° and 90°.

### Ruler (16300229) – iPad only
- Drag with one finger. Slide on the center compass to rotate.
- Tap the compass to snap to the next 45°. Double-tap to turn 90°.
- Double-tap the ruler to stamp a line between two triangle markers.
- Hold the compass for **angle measurement**, shown with a light blue circle.
- Metric or imperial.

### Measurement [Cloud] (17440617) – creating is iPad only
- Set a scale by drawing over a known length, once per note.
- Then draw a line for length or a box for area.
- mm, cm, m, km, in, ft, yd, mi. Each measurement can use its own unit.

### Laser pointer (16300236)
- Any color, adjustable size, with or without a tail. Leaves no mark.

### Hand tool
- Moves around the note without drawing. Also used to tap words during audio playback.

### Undo and redo
- Buttons, ⌘Z and ⇧⌘Z.
- Two-finger tap to undo, three-finger tap to redo.
- Three-finger swipe left to undo, right to redo.

---

## 7. Selection and conversion

- Freehand or rectangular selection. It can include ink, images, stickers and more together.
- **Actions:** style, cut, copy, duplicate, group, convert, chat, delete, mirror horizontally or vertically.
- Drag to move. Use two fingers to resize or rotate.
- **Group** ink to move it as one, or save it as a sticker.

**Convert handwriting (16300114)**
- To typed text, in **23 languages**.
- To typeset math, which can then be edited as LaTeX. Colors are kept.
- To a graph, from a handwritten function.
- Not in Starter or Lite, although a later release note says handwriting recognition is on every plan. See section 24.

---

## 8. Text

- Tap anywhere to type on the page, or draw movable text boxes.
- Bold, italic, underline, font, size, color, line spacing and indents.
- Checklists, bullets, numbered lists.
- Strikethrough, subscript, superscript and links [Cloud].
- **3 favorite font styles** in the toolbar, saved with the heart button.
- Any font installed on the iPad.
- Text boxes can have their own paper and color.
- **Quote blocks** [Cloud]: type `>` and a space.
- **Code blocks** [Cloud]: type three backticks and a space. 25 choices: Bash, C#, C++, CSS, Go, Haskell, HTML, Java, JavaScript, JSON, Kotlin, Lua, Markdown, MATLAB, Objective-C, OCaml, PHP, Python, R/Racket, Ruby, Rust, SQL, Swift, TypeScript, Plain Text.
- **Scribble:** write in a text box with the Apple Pencil and it becomes typed text.
- **Text-to-Speech** with adjustable speed; picks a voice for the text's language.
- Spell check, and tappable links, phone numbers, dates and addresses.
- Right-to-left text for Arabic and Hebrew.

---

## 9. Media and page objects

**Media menu:** Photos, Camera, Stickers, Sticky Notes, GIFs, Image Playground (iOS 18.2+).

### Images (16300120)
- Crop, duplicate, cut, copy, lock, forward, backward, delete.
- Fit to page, flip either way, bring to front, send to back, convert to ink.
- Captions, round or sharp corners, text wrap.
- Up to 10 photos at once.

### Stickers
- Tabs: Home, Recents, Favorites, My Stickers.
- Your own come from grouped handwriting.

### Sticky notes
- Blank, rule, grid or dot, with custom background colors.
- Writing on one moves with it. Resize from the corners.

### Others
- **GIFs** can be searched in the app. They cannot be sent behind images or stickers.
- **Document scan** is saved as a PDF page, or converted to ink.
- **Image to ink** needs an A12 chip or newer.
- **Web clip:** a still picture of a web page, not browsable.
- **Graphs** [Cloud]: up to 2 functions, minimum and maximum points, intersections, axis ranges and labels, π units. All plans.
- **Comments** [Cloud]: pins with replies, resolve, and a list panel. Resolved ones are hidden by default.

---

## 10. Navigation and gestures

| Gesture | Result |
|---|---|
| Two-finger pinch | Zoom; can be turned off |
| One-finger drag, with Apple Pencil in use | Scroll |
| Two-finger drag | Scroll while a tool is active (iPhone) |
| Swipe from left edge | Note Switcher, or back to the library |
| Two- or three-finger tap | Undo or redo |
| Three-finger swipe left or right | Undo or redo |
| Four-finger tap | Focus Mode |
| Touch and hold with Pencil | Zoom View, if enabled |
| Double-tap | Zoom; temporarily off in 16.16.2 |

- **Seamless view:** continuous vertical scrolling.
- **Single Page view:** swipe sideways, one page at a time.
- **Fit to width** resets a drifted page.
- Zoom range for normal notes is not published.

### Zoom View (16300180)
- A writing window at the bottom, with a target box on the page.
- Scrolls right as you write, then moves to a new line at the paper's margin.
- The auto-scroll area is resized with a blue corner arrow.

### Presentation Mode (16300185)
- Full screen without toolbars through AirPlay or HDMI.
- Choosing pages or browsing the library stays hidden from the audience.
- With two notes open, choose whether to show the left or right one.

---

## 11. Pages and PDF

### Content Manager (16300226)
- **Panel** [pic]: light grey, with an "All Pages" menu, search field, thumbnails, and a bottom bar with Select and an expand button.
- The current page has a blue border. Each thumbnail has a bookmark ribbon, a ••• menu and a page number.
- **Filters:** All Pages, Bookmarks, Notes (pages you wrote on), Outlines.
- **Page actions:** add, cut, copy, duplicate, clear, delete, create template.
- PDF pages can also be rotated, or have just their background copied.
- Drag to reorder. Pages can be pasted into another note.

### PDF
- Import into a new note, add to an existing note, or drop onto an open note to append.
- Import a page range.
- **Add space:** none, left, right or both sides.
- **Outlines** from the PDF's table of contents, or from headings in the note, up to 3 levels.
- Tap or hold to select text. Pages can invert in dark mode.
- Password handling and size limits are not published in the pages I read.

---

## 12. Search

- Library search covers titles, typed text, handwriting and PDFs, with a folder filter.
- **In a note:** results show as page thumbnails with a count. Matches are boxed in blue on the page [pic].
- Handwriting is only processed while the app is open.
- ⌘F to search, ⌘G for the next result, ⇧⌘G for the previous.

---

## 13. Audio and transcripts

### Recording (16300122)
- Mic button in the toolbox. While recording it becomes a red stop button with a timer and input meter.
- Anything written is linked to that moment. Tap it with the hand tool to hear what was being said.
- **Speeds:** 0.7x, normal, 1.25x, 1.5x, 2x. Skip 10 seconds either way.
- **Tuning:** frequency controls and Voice Boost.
- **Editing:** trim, split, delete, rename [Cloud], merge [iCloud].
- Recordings may split into 1-hour pieces, so a new recording each hour is suggested.
- Import MP3, MP4 and M4A.

### Transcripts (16300075)
- Made after recording; time-stamped, with speaker labels since 16.14.
- About 109 listed language names. Needs the internet.
- Can be copied but not exported.
- **Live transcripts** are Pro only.

---

## 14. AI and study

Opened with the Learn button. The panel [pic] shows a title with a drop-down, a back arrow and a copy button.

| Feature | Details | Plan |
|---|---|---|
| Summary | Brief, Standard or Detailed | Plus (metered), Pro |
| Quizzes | Memorize, Practice, Test; also fill-in-the-blank and matching | Plus (metered), Pro |
| Flashcards | Flip, then rate Again, Hard, Good or Easy | Plus (metered), Pro |
| Folder Study | One quiz from several notes [Cloud] | Plus, Pro |
| Smart Notes | Live structured notes while recording | Pro |
| Chat | One note or the whole library; up to 4 images | Pro |
| Action items | Pulled from the note | Pro |
| Podcast | Two hosts, 6 to 15 minutes, 11 languages, one per note; marked Experimental | Pro |
| YouTube import | Video link with transcript | Use varies by plan |
| Finish My Notes | Fills gaps from the recording | Not stated |

Classic includes some AI "with limits". The pricing page no longer shows exact quotas. In September 2026 it gave Plus up to 400 quizzes and flashcards and 100 YouTube conversions a month.

- **Quiz screen** [pic]: "2/20" counter and blue progress bar, bold question, 4 outlined answers. The correct one turns green with a check. Thumbs up/down below, then Previous and Skip.
- **Flashcard screen** [pic]: large card, flip icon at the bottom left, then Again, Hard (pink cross), Good (orange check) and Easy (green double check).
- **Chat screen** [pic]: your message in a grey bubble on the right, plain reply on the left, blue-outlined input with a round send button.
- **Source size:** 250 to about 20,000 words.
- **Flashcard import** [Cloud]: TXT, CSV or Anki APKG, without audio or images.
- **Preferences:** language, education level, field of study, summary length, quiz difficulty, custom instructions.
- **Study timer:** set study time, breaks and number of sessions. iPad and Mac only.
- AI content cannot be exported and does not sync between devices.
- Blocked on school- or work-managed devices, and in China Mainland, Hong Kong and Macau.
- **Claude and ChatGPT connection:** read-only, whole library, no folder limits. Plus, Pro and Business (18567238).

---

## 15. Whiteboards (18531368)

- A canvas with no pages that grows in every direction. Zoom 10% to 500%.
- iPad, Mac, Android tablet, web, and iPhone since 16.16.1. Android phones can only view.
- Dot, lined or no background. Ink snaps to the dots on iPad and Mac.
- **Own toolbox, page 1:** pen, pencil, highlighter, eraser, select, shapes, stickies, text, media.
- **Page 2:** laser, zoom, calligraphy, tape, navigate, record, settings.
- Exports as one PDF page or a Notability file.
- No PDF import, templates, transcripts, Learn, direct printing, image export or Gallery.
- Cannot be changed into a normal note.

---

## 16. Sharing and collaboration

### Live collaboration [Cloud] (16300019)
- Invite by email or link, with any number of people.
- Can edit or can view. Viewers can request edit access.
- Named, colored cursors [pic], and a counter of active people.
- Each person needs their own Plus or Pro plan to use Learn.

### Link sharing (16300173)
- Opens in any browser. Starter and Classic: 10 notes at once. Plus: 100. Limit 100 MB per note.
- Changes need **Update shared link** to appear.

---

## 17. Import, export, backup

### Import (16300142)
- PDF, PowerPoint, spreadsheets, images, audio, Notability files, Markdown [Cloud].
- From Files, Dropbox, Google Drive, OneDrive, Box, WebDAV or another app's share menu.
- **Bulk import** takes a whole local folder, including subfolders.

### Export (16300163)
- PDF, Note, JPEG, PNG, or NTB [Cloud]. Page range supported.
- **PDF size:** Small, Medium, or Large (default).
- With audio: a .zip of PDF plus recordings, or a Notability file.
- Printing with ⌘P.

### Automatic backup (16300117) – iPhone and iPad only
- Box, Dropbox, Google Drive, OneDrive, WebDAV.
- One-way. Runs when you leave an edited note.
- Formats: Note, PDF, PDF + recording, RTF, RTF + recording.
- Goes to a folder named "Notability" unless changed.
- Locked folders are skipped unless you turn them on.
- Folders cannot be restored automatically.
- Lite, Classic, Plus and Pro.

---

## 18. Sync, history, locks

- **Notability Cloud:** iPhone, iPad, Mac, Android, web and the Windows app. Storage is described as free for all users. Learn content does not sync.
- **iCloud sync:** Apple devices only, for older libraries.
- **Version history** [Cloud]: opens on the right with times and editors. Restoring makes a new copy, never an overwrite. Needs the internet.
- **Older iCloud libraries** have their own version history. Moving a note to Recently Deleted erases it (16300198).
- **History length:** Starter, Lite and Classic 7 days; Plus and Business 30; Pro and Business Pro 90.
- **Locks** [iCloud]: folders only, with a password, Face ID, Touch ID or passcode. Subfolders are not locked with their parent (16300177).
- No lock for a single note or the whole app, and no folder locks on Cloud.
- **Accounts:** Google, Apple, Microsoft, email link, or email and password.

---

## 19. Settings

| Section | Contents |
|---|---|
| Account | Sign in or out, preferred name, locked folders, delete account |
| Manage Subscription | Plan, renewal date, monthly edits left, restore, refer a friend |
| Appearance | Themes, match device, Night Mode, Colorful Folders, keep iPad awake |
| Note Editor > Document Defaults | Title, date and time, template, text box paper, view, narrow margins |
| Note Editor > Typing | Default font, spelling, data detection, tap anywhere, speech speed |
| Note Editor > Handwriting & Drawing | Language, math, straight lines, shapes, palm detection, Ink Fill, stabilization, auto-deselect eraser, haptics, hover, ruler units |
| Note Editor > Gestures | Zoom View, pinch, undo and redo, Focus Mode, Note Switcher |
| Note Editor > other | Image corner style, transcription, status bar |
| AI Customization | Usage bar, AI on or off, study preferences, transcription |
| Connectors | Calendars, Claude and ChatGPT, backup, iCloud sync |
| Recently Deleted, Help, About | 30-day recovery, support, version number |

---

## 20. Platforms and system integration

| Platform | Requirement and main limits |
|---|---|
| iPad | iPadOS 18+; the most complete version |
| iPhone | iOS 18+; no ruler or study timer; has Text-Only mode |
| Mac | macOS 15+; no ruler |
| Vision Pro | visionOS 2+ |
| Android | 12L (12.1)+ in the FAQ, 12+ on the download page. Google Play only. No third-party backup, graphs, comments or Text-Only mode |
| Web | Desktop browser; no backup or graphs |
| Windows | Separate meeting-notes app: records computer audio and typed notes. Needs Google Calendar. No speaker labels. |

- **iPhone Text-Only mode:** typed text reflowed to the screen; drawings and images are hidden, not deleted.
- **Widgets:** new note, specific note, folder, recent notes, start recording. Home Screen and Mac desktop.
- **Siri and Shortcuts:** find, open, create, rename, move, add text. Making a note from a PDF also works.
- **Calendars:** Google, Apple, Outlook or a school calendar link; one source at a time.
- **Languages:** 23 for the interface.
- **Accessibility:** Text-to-Speech, dark themes and some VoiceOver labels. The App Store page lists no declared accessibility features.

---

## 21. Keyboard and Apple Pencil

### Main shortcuts on iPad (16300139)
| Action | Keys | Action | Keys |
|---|---|---|---|
| New note | ⌘N | Note from template | ⌥⌘N |
| Library | ⌥⌘L | Settings | ⌘, |
| Search | ⌘F | Share | ⌥⌘E |
| Undo / redo | ⌘Z / ⇧⌘Z | Print | ⌘P |
| Select tools 1–9 | ⌘1–9 | Colors 1–8 | ⌥⌘1–8 |
| Previous / next color | ⌥⌘9 / ⌥⌘0 | Sizes 1–3 | ⌃⌥1–3 |
| Text box | ⇧⌘T | Photo | ⇧⌘I |
| Math | ⇧⌘M | Graph | ⌥⇧⌘M |
| Record | ⌘R | Skip audio | ⌃⇧ ← / → |
| Focus Mode | ⇧⌘F | Note Switcher | ⇧⌘S |
| Content Manager | ⌥⌘P | New window | ⇧⌘N |
| Next / previous page | ⌥↓ / ⌥↑ | Top / bottom | ⌘↑ / ⌘↓ |
| Duplicate | ⌘D | Zoom to 100% | ⌃0 |

- **Quiz:** 1–4 or A–D to answer, arrows to move, E for an explanation.
- **Flashcards:** Space to flip, 1–4 to rate.

### Apple Pencil
- **Double-tap:** switch to eraser, last tool, color palette, ink attributes, or off.
- **Squeeze (Pro):** hold to erase, switch to the last tool, show colors, or open the **arc menu** with pen, pencil, highlighter, eraser, select, undo, color and size.
- **Barrel roll (Pro):** calligraphy angle.
- **Hover:** previews the tool and stroke.
- **Haptics:** Apple Pencil Pro with Cloud, on iOS 18+.
- The USB-C Pencil has no pressure sensitivity.

---

## 22. Plans and limits

Prices in US dollars, read 28 December 2026 during a "20% off" sale with no stated end date.

| Plan | Regular | Sale | Notes | History | Main additions |
|---|---|---|---|---|---|
| Starter | Free | – | 5 | 7 days | All editing tools, monthly edit limit |
| Lite | $14.99/yr | $11.99 | Unlimited | 7 days | Backup to other services |
| Classic | $39.99 once on web, $49.99 App Store | – | Unlimited | 7 days | Handwriting and math conversion, limited AI |
| Plus | $19.99/yr | $15.99 | Unlimited | 30 days | Metered AI, transcripts, Claude/ChatGPT link |
| Pro | $99.99/yr | $79.99 | Unlimited | 90 days | Unlimited AI, live transcripts, chat, podcasts |
| Business | $60/user/yr | – | Unlimited | 30 days | Shared libraries, admin |
| Business Pro | $180/user/yr | – | Unlimited | 90 days | Audit log, Intune |

- Up to 10 devices per person. No Family Sharing.
- Sources differ on whether Starter still has an edit limit: pricing shows only 5 notes, help pages describe both.
- Starter's monthly edit allowance is shown as a percentage. The number is not published. Adding notes, pages or audio does not count.
- App size is 523.8 MB.

**Privacy**
- The policy says some profile, device, analytics and location data was "sold or shared" with advertising partners. It says private notes are not used for targeted ads.
- The maker says notes are not used to train AI without consent.
- Google Play's safety page says no data is shared with third parties, which conflicts with the policy.
- **1 September 2026:** the maker said an automated program tried passwords leaked from other services, and it logged many people out. It said it had no evidence its own systems were breached.

---

## 23. Not in the app

- Password for one note or the whole app
- Folder locks on Notability Cloud
- Layers, or tags for organizing your library (none found)
- Ruler on Mac or iPhone
- Exporting quizzes, transcripts or Smart Notes
- Pie charts, bar charts or more than two functions in a graph
- Using one of your pages as the cover
- Apple Watch app
- Any claim of end-to-end encryption (none found)

---

## 24. Where sources disagree

| Topic | Conflict |
|---|---|
| Plus transcripts | Help article says unlimited; pricing page says limited |
| Handwriting recognition | 16.13.5 notes say every plan; store and pricing list Classic, Plus and Pro |
| Custom colors | Help says 64 slots; 16.16.1 notes say up to 48 |
| Whiteboards on iPhone | Help says no; 16.16.1 notes say yes (newer) |
| Create Template | One article says not on Cloud; another gives no limit |
| Study from several notes | Learn FAQ says no; the same article describes Folder Study |
| Calligraphy plan | 16.9 notes say Plus/Pro; later notes say all Cloud users |
| Apple versions | App Store says iOS 18 and macOS 15; an FAQ says iOS 17 and macOS 14 |
| Speaker labels | iPhone and iPad have them; the Windows/Mac meeting app does not |
| Buying Lite | One FAQ says iOS only; others say web and Android too |

---

## 25. Videos and pictures checked

I looked at still frames, not the videos in motion, and did not listen to the audio.

**Pictures**
- 8 iPad and 5 iPhone App Store screenshots
- Help center pictures: tape menu, pen style menu, new-note bar, flashcard import and rating

**Videos**
| Video | Date | What it showed |
|---|---|---|
| App Store preview, iPad | current listing | Siri finding a note |
| App Store preview, iPhone | current listing | Live collaboration cursors (partial frames only) |
| [Toolbox Customization](https://www.youtube.com/watch?v=7tlZPibERW4) | Oct 2023 | Toolbox sheet, duplicated tools, style tray, camera |
| [How to Use Notability's New Tape Feature](https://www.youtube.com/watch?v=hbpEilKZYx4) | Apr 2023 | Older layout: tape was inside the highlighter menu |
| [Pen styles short](https://www.youtube.com/watch?v=Tg2i7a9rn-s) | Sep 2023 | Solid, pressure, dashed and dotted lines |
| [Pencil and eyedropper short](https://www.youtube.com/watch?v=tJDkT2KSX1w) | Jan 2024 | Tilt shading, picking a color |

Five more official videos were found in the help articles, but I only read their titles and descriptions: [customizable toolbar](https://www.youtube.com/watch?v=kIOL1atdITA), [color presets](https://www.youtube.com/watch?v=xdXoJpp20jE), [importing fonts](https://www.youtube.com/watch?v=8jvLC-Zrw90), [finding templates](https://www.youtube.com/watch?v=QV4zkx4-uas) and [planning with templates](https://www.youtube.com/watch?v=zKjlcqdk3Yc).

I found no 2026 video walkthrough of the current version, so the tutorial videos show older layouts.

**Other sources:** App Store page, notability.com pricing, privacy and trust pages. Full list in `subagent-notability-report.md`.
