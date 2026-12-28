# Build spec: your ideal notes app

28 December 2026. Goodnotes is the base, with handwritten math built in and the best parts of Notability and OpenLeaf added.

**Decided:** this app is **only for you and never published**. You have a Mac, but as much as possible gets made on this Windows PC first.

**How to read this**
- **GN**, **NB** and **OL** show where an idea came from: Goodnotes, Notability or OpenLeaf. **New** means it is ours.
- **P0 to P6** is the build phase (section 20).
- All sizes and colors here are **my choices**, not measurements of Goodnotes. Goodnotes does not publish its sizes. "pt" is a screen point.
- **Test first** marks something I believe is possible but have not confirmed.
- Nothing here has been built or run.

## Contents
1. The big answers · 2. Ground rules · 3. What it needs · 4. Look and feel · 5. Library · 6. New document · 7. Editor, box by box · 8. Tools · 9. Selection and handwriting · 10. Math · 11. Text and page objects · 12. Pages, PDF and navigation · 13. Whiteboards · 14. Search · 15. Audio · 16. AI and study · 17. Import, export, sharing · 18. Saving, sync, backup, locks · 19. Settings, iPhone, shortcuts, accessibility · 20. Build order · 21. How it is built · 22. Risks and costs · 23. Decisions · 24. Sources

---

## 1. The big answers

### Can the UI be copied box for box?
**Technically, yes.** We can put every bar, button and menu in the same place and order. Exact spacing would have to be measured from screenshots, since Goodnotes does not publish it.

**Whether you should depends on who uses it:**

| | Only for you | Shared or on the App Store |
|---|---|---|
| Same layout, order and gestures | Low practical risk | Usually workable, but change enough that it is clearly its own app |
| Same colors, icons, covers, stickers, name or wording | Avoid it; those are their work | **No** |

Why:
- [Apple's rule 4.1](https://developer.apple.com/app-store/review/guidelines/) says not to copy a popular app, or make minor changes to its name or UI and pass it off as your own.
- Goodnotes' terms ban copying its content and reproducing its navigation or presentation by automated means. They also restrict using the service for benchmarking as a competitor.
- Notability's terms ban using its service to build a similar or competing product.
- OpenLeaf's code is GPL-3.0. We can reuse its **ideas** freely. If we ship an app containing its **code**, our source must be released under the same license. **A private copy that is never given to anyone does not have to be released** ([GPL FAQ](https://www.gnu.org/licenses/gpl-faq.html)).

This is not legal advice. Talk to a lawyer before selling the app.

**What this spec does:** since the app is only for you, it matches the Goodnotes *layout* as closely as we can: same boxes, order, menus and gestures. Sizes can be tuned by eye against your own iPad. Artwork, covers, stickers and icons are still ours, and colors are yours to pick. The terms above still exist for private use; the practical risk is just much lower.

### Can we have Apple's math?

| Math | Possible? | How |
|---|---|---|
| **Typed**, such as `12 × 4 =` | Yes | Apple's own feature, switched on for a text box (iPadOS 18+) |
| **Handwritten** | Yes, but not with Apple's Math Notes | I found no way for other apps to use it. We build our own version |

Apple opened handwriting recognition to other apps in iPadOS 27, but only describes it for **text**. Its developer session and guide do not mention math. Section 10 covers the replacement.

---

## 2. Ground rules

1. **Never lose a note.** This beats every other feature.
2. **Writing comes first.** Nothing may slow down the ink.
3. **Everything works offline**, except sharing, sync and optional cloud AI.
4. **No account needed** for core use. (OL)
5. **Goodnotes positions, with a Compact mode.** Goodnotes' busy header was its weakest point, so one tap clears it.
6. **One tap to a blank note.** (NB)
7. **AI is optional.** It never changes a page without showing a preview first.
8. **Your notes can always leave**, as PDF, text or a documented file format.

---

## 3. What it needs

| Item | Requirement |
|---|---|
| First device | iPad with Apple Pencil. Fingers and other styluses also work |
| System | **iPadOS 27 or newer**, for Apple's handwriting recognition |
| Later devices | iPhone, then Mac |
| Much later | Windows, Android and web. These need a different drawing engine, so treat them as a separate project |
| To build it | Your Mac with Xcode, for the iPad app itself. Much can be made on Windows first (section 20) |
| To test it | A real iPad and Pencil. A simulator cannot judge writing feel |
| Apple developer account | **Free account:** works on your own iPad, but the app [expires after 7 days](https://developer.apple.com/support/compare-memberships/) and must be reinstalled from the Mac. **Paid program:** normally $99 a year; avoids the weekly reinstall and is needed for iCloud sync |
| Language | Swift, SwiftUI and UIKit |

---

## 4. Look and feel

**Character:** Goodnotes' clear structure with a warm paper feel. The name, icon and artwork are all ours.

### Colors
| Role | Light | Dark |
|---|---|---|
| Tab strip | `#3B2A45` | `#17131A` |
| Main bar | `#553C63` | `#2A2130` |
| Bar icons | `#FFFFFF` | `#F2EDE4` |
| Selected tool tile / icon | `#F6D9CE` / `#553C63` | same |
| Background | `#F1ECE4` | `#1B1A18` |
| Panels and menus | `#FBF8F2` | `#24221F` |
| Paper | `#FFFEFA` | `#24221F` |
| Main text | `#26231F` | `#F2EDE4` |
| Small text | `#5F5A52` | `#B5AEA3` |
| Accent: buttons, links, selection | `#B4472A` | `#F0906F` |
| Math results | `#1F5FA8` | `#8FBCEB` |
| Delete, errors | `#B3261E` | `#F2A59F` |

- All text must reach **4.5:1** contrast. This fixes OpenLeaf's faint captions.
- All colors live in one file, so changing the theme is easy.
- Themes: Light, Dark, Match iPad. Warm and Black come later.
- **Dark pages recolor paper and ink together** (OL), and this can be turned off per notebook. Photos and PDFs keep their colors unless you choose Invert.

### Type, shape and motion
| Item | Value |
|---|---|
| Interface font | Apple's system sans |
| Notebook and cover titles | Apple's system serif |
| Smallest text | 12 pt; grows with the iPad's text size |
| Icons | Apple's SF Symbols, plus our own drawings where needed |
| Touch area | At least 44 × 44 pt |
| Corners | 8 pt buttons, 14 pt menus, 20 pt sheets |
| Menus | Panel color, soft shadow, small pointer to their button |
| Motion | 0.2 to 0.35 s; fades only when Reduce Motion is on |

---

## 5. Library

```
+----------------+--------------------------------------------------+
| App name       |                   [Search............] [Backup]  |
|                |                                                  |
| Home           |  Documents                                       |
| Documents      |  [All][Documents][Folders]   [+ New] [View] [...]|
| Favorites      |                                                  |
| Unfiled        |  +------+  +------+  +------+  +------+          |
| Shared         |  |folder|  |cover*|  |cover*|  |cover |          |
| Trash          |  +------+  +------+  +------+  +------+          |
|                |  Name v    Name v    Name v    Name v            |
| FOLDERS     +  |  8 notes   Today     Today     Yesterday         |
|  > School      |                                                  |
|  > Work        |                                                  |
|----------------|                                                  |
| Saved / Synced |                                                  |
| Settings       |                                                  |
+----------------+--------------------------------------------------+
```

| Box | Size and behavior | From | Phase |
|---|---|---|---|
| Sidebar | 272 pt, can hide. Selected row is tinted | GN | P1 |
| Folder tree in the sidebar | Expand and collapse; drag notes and folders in | NB | P1 |
| Status line | "Saved on this iPad", "Synced" or a clear error | OL | P1 |
| Search | Always visible, 280 pt | GN | P1 |
| Filter | All, Documents, Folders | GN | P1 |
| **+ New** | **Tap:** blank note at once. **Hold, or tap its ⌄:** full menu | NB + GN | P1 |
| View | Grid or list; sort by edited, created, name or type | GN | P1 |
| ••• | Select Items, Import, Empty Trash | GN | P1 |
| Card | 3:4 cover, star, lock badge, name, ⌄ menu, pages and date | GN + OL | P1 |
| Home | Recents, continue studying, calendar events, import, record | NB | P4 |

**Organizing**
- Folders inside folders with no set limit, each with a color and an icon or emoji. (GN)
- Folder color shows in the sidebar too. (NB)
- Favorites hold documents, folders **and bookmarked pages**. (GN)
- Tags across folders. (New, P3)
- Select several items to move, export, duplicate, tag or trash.
- **Card menu:** Open in New Tab, Rename, Change Cover, Duplicate, Move, Tag, Favorite, Lock, Export, Version History, Trash.

**Trash**
- Holds documents, folders, pages **and recordings**. Goodnotes deletes recordings at once.
- Never empties by itself. An optional 30, 60 or 90-day rule can be turned on.
- Deleting forever always asks first.
- Restoring puts an item back where it was, or in Unfiled if that folder is gone.

---

## 6. New document

**Menu tiles** (GN order): **Notebook · Text Doc · Whiteboard · Import · Quick Record**
**Rows below:** Study Set · Math Page · Scan · Photo · Folder · Move from Another App

### New notebook sheet
A live cover preview sits on the left and choices on the right. (OL)

| Choice | Options | Default |
|---|---|---|
| Name | Text | Today's date |
| Cover | 14 of our own designs at first; plain color; photo; first page; none | Last used |
| Paper | See below | Lined |
| Size | A3 to A7, Letter, Legal, Tabloid, custom | Letter or A4, by region |
| Direction | Portrait or landscape | Portrait |
| Paper color | White, cream, grey, dark, custom | Cream |
| Line spacing | Slider, 5 to 30 mm | 8 mm |

- **A one-tap note skips this sheet** and uses the saved defaults. An untouched blank note is removed when you leave.
- **Papers:** blank, lined, grid, dotted, graph, isometric, Cornell, Seyès, music, accounting, to-do, weekly, monthly, timetable, topic tracker, exam review.
- Papers are drawn by code, so they stay sharp at any zoom.
- **Your own templates** come from a PDF, image or any page. All pages of a PDF can be used, not only the first. (New)
- **Each page can have its own paper.** (GN) Covers can be changed later.
- There is no template store at first.

---

## 7. Editor, box by box

This follows Goodnotes' order. Positions below are for an 11-inch iPad in landscape, 1194 × 834 pt.

```
+--------------------------------------------------------------------------+
| [Home] | Biology v x | Calculus v x | +                                  |
+--------------------------------------------------------------------------+
| [Side][Find][AI][Read]  [Lasso][Pen][Erase][Text][Elem][Img][Shape]      |
|                         [Sticky][Laser] | [Mic][v]     [+Page][Share][..]|
+--------------------------------------------------------------------------+
| [Undo][Redo]   ( Pen Pencil High Tape Draw | - - - | o o o o + | Style ) |
|                                                                          |
|                    +------------------------------+                      |
|                    |                              |                      |
|                    |             page             |                      |
|                    |                              |                      |
|                    +------------------------------+                      |
|                                                        [ 3 of 24 ]       |
+--------------------------------------------------------------------------+
```

The main bar is **one row**. It is only wrapped here to fit the drawing.

### Row 1: tabs (40 pt tall)
| Box | Behavior | From |
|---|---|---|
| Home | 44 pt wide. Returns to the library | GN |
| Tab | 120 to 220 pt wide. Icon, name, ⌄, × | GN |
| ⌄ on a tab | Rename, Move, Open Beside, Lock, Info, Close Others | GN + NB |
| + | Open another document or make a new one | New |

With only one document open, this row can hide itself (setting; on by default).

### Row 2: main bar (48 pt tall)
| Group | Starts at | Boxes, left to right, 44 pt each |
|---|---|---|
| Left | 12 pt | Sidebar · Search · AI · Read Only |
| Center | 355 pt, centered | Lasso · Writing · Eraser · Text · Elements · Image · Shapes · Sticky · Laser · Mic/Accessories · ⌄ |
| Right | 1050 pt | Add Page · Share · ••• |

- The selected tool gets a rounded tile, 36 × 36 pt.
- Holding any button shows its name, to avoid Notability's look-alike icons.
- When space is short, tools drop into ⌄ from the right. Lasso, Writing and Eraser always stay.
- **All nine Goodnotes tools show from the start**, since you asked for the same layout. Compact mode is the quieter choice.

### Tool menu (floating, 48 pt tall)
| Part | Contents |
|---|---|
| 1. Writing types | Pen · Pencil · Highlighter · Tape · Draw Shape |
| 2. Sizes | Three marks. Tap one again for its slider |
| 3. Colors | Up to 12 dots for **each** tool, then + |
| 4. Style | Line type, pen type, stabilization (NB) |

- Drag it to the top, bottom, left or right edge. It remembers the place. (GN)
- **Compact mode** joins rows 1 and 2 into three light floating cards, giving the page more room. (NB)
- Undo and redo sit in their own box, on the left or right.
- **Pencil Pro squeeze** opens a round menu at the tip: last tools, colors and undo. (OL)

### Menus
| Menu | Items |
|---|---|
| Add Page | Before, After, Last; same paper; choose paper; image; scan; PDF pages |
| Mic/Accessories | Record · Recordings · Transcript · Zoom Window · Ruler · Measure · Timer · Customize Toolbar |
| Share | Page as Image · Page as PDF · Whole Document · Copy as Text · Copy as LaTeX · Print · Present · Collaborate |
| ••• | Find Page · Change Paper · Scrolling · Two-Page View · Layers · Dark Page · Bookmark · Version History · Lock · Document Info · Settings |

### Sidebar and side panel
- **Left sidebar**, 300 pt: Pages, Outline, Bookmarks, Audio. Whiteboards show Boards.
- **Right panel**, resizable up to 45%: AI, transcript, comments, version history. (NB)

### Modes
| Mode | Behavior | From |
|---|---|---|
| Read Only | Bar turns light. Touches scroll and open links | GN |
| Focus | Four-finger tap. Only one small tool button remains | NB |
| Two documents | Side by side or stacked, in one window | NB |
| Two-page view | Two pages of one document side by side | New; Goodnotes has none |

---

## 8. Tools

| Tool | What it does | From | Phase |
|---|---|---|---|
| Pens | Ball, fountain, brush, felt-tip, calligraphy, crayon | All | P1; calligraphy P3 |
| Pen settings | Pressure, stabilization, nib angle, tip sharpness | GN + NB | P3 |
| Pencil | Tilt for thicker, press for darker | NB | P1 |
| Line types | Solid, dashed, dotted | GN + NB | P3 |
| Highlighter | Behind ink, always-straight option | GN | P1 |
| Smart highlighter | Snaps to PDF text, any color | NB | P2 |
| Colors | Presets, wheel, hex, eyedropper, history, palettes | GN + OL | P1 |
| Eraser | Precision, Standard, Stroke; size slider; preview circle | GN + OL | P1 |
| Erase filter | Choose pen, pencil, highlighter or tape only | GN | P1 |
| Auto-return | Goes back to the last tool after erasing | GN + NB | P1 |
| Scribble to erase | Scratch out words without changing tools | GN | P2 |
| Circle to lasso | Circle, then hold | GN | P2 |
| Draw and hold | Rough shape becomes clean | All but OL | P1 |
| Tape | Freehand, straight or box; patterns; tap to reveal; Cover All, Reveal All | All | P2 |
| Shapes | Rectangle, ellipse, triangle, polygon, star, line, arrow; fill, outline, text, lock | GN + NB | P2 |
| Connectors | Follow their shapes; straight, elbow or curved; labels; tap a dot to add the next shape | GN + NB | P3 |
| Fill | Hold inside a closed shape | NB | P3 |
| Ruler | Two fingers turn it; type an exact angle; cm or inches | GN + OL | P1 basic, P3 exact |
| Measure | Set a scale, then measure length, area and angle | NB | P5 |
| Laser | Dot or trail, any color | GN + NB | P3 |
| Zoom Window | Write large at the bottom; moves along by itself | GN + NB | P3 |
| Layers | Up to 10. Show, hide, lock, rename, reorder, move ink between them | GN, improved | P5 |
| Timer | Timer, stopwatch, study sessions | GN + NB | P4 |
| Pen presets | Save any pen, color and size as a button | NB | P2 |

**Tape in exports:** you choose each time. Options are *Hide answers* (default, solid tape), *Show answers* or *Study PDF with an answer page*. OpenLeaf's see-through tape can give answers away.

**Undo:** covers **everything**, including images, notes, tape, page deletes and math. It keeps at least 100 steps and survives changing pages.

---

## 9. Selection and handwriting

- **Lasso:** freehand or box, with filters for what it picks up.
- **Actions:** move, resize, rotate, recolor, change thickness, copy, duplicate, group, flip, layer order, screenshot, make element, link, convert, **solve**, delete.

| Feature | Behavior | From | Phase |
|---|---|---|---|
| Convert to text | Replace, copy or place beside. Always undoable | GN + NB | P2 |
| Copy as text | Selection, page or document | OL | P2 |
| Handwriting reflow | Drag the side handle; words wrap to the new width | GN | P5 |
| Straighten and align | Level several lines; left, center or right | GN | P5 |
| Spellcheck | Underlines a word, then suggests a fix | GN | P5 |
| Fix in your handwriting | Builds the word from your own past letters | GN | P6, Test first |
| Neaten | Evens size, slant and spacing, with a strength slider | GN | P6, Test first |

The last four are the hardest parts to match in Goodnotes. They need research, not only app building.

---

## 10. Math

Works on any page, whiteboard or text box. There is no separate math app. A **Math Page** is simply grid paper with math turned on.

### What you see
1. You write `24 × 3 =`.
2. After a short pause, **72** appears after the equals sign in the math color, styled like handwriting.
3. Tap the result for the math card:

```
+--------------------------------------+
|  Read as:   24 × 3                   |
|  = 72          [Exact] [Decimal]     |
|--------------------------------------|
| [Insert] [Copy] [LaTeX] [Graph] [Fix]|
| [Show steps]                         |
+--------------------------------------+
```

### Matching Apple's Math Notes
Apple's behavior below comes from its [Math Notes guide](https://support.apple.com/guide/iphone/iph46efa613a/ios).

| Behavior | Our version | Phase |
|---|---|---|
| Solve on `=` | Same, typed or handwritten | P2 typed, P3 written |
| Stacked sums with a line below | Same | P3 |
| Variables | `x = 5`, then `x + 10 =`. Read from top to bottom | P3 |
| Live updates | Change a value and every result and graph follows | P3 |
| Number slider | Tap a number, then slide to change it | P3 |
| Units and currency | `42 m + 143 ft`. Currency needs internet and shows the rate's date | P3 units, P4 currency |
| 2D graphs | Placed on the page; pinch to zoom, drag to move | P3 |
| 3D graphs | From equations with three variables | P6 |
| Unclear symbol | Blue dotted underline; tap to choose | P3 |
| Error | Red dotted underline; tap for the reason | P3 |
| Results setting | Insert, Suggest or Off. We start on **Suggest** | P2 |

### Extras
| Feature | From | Phase |
|---|---|---|
| Convert to clean typeset math; edit as LaTeX; copy as LaTeX or image | GN + NB | P3 |
| Several functions on one graph, with zeros, peaks, crossings and π axis | NB, improved | P3 |
| Sliders for letters in a graph, such as `a` in `y = ax²` | New | P4 |
| **Check my work:** finds the first line that does not follow from the one before | GN's Math Assist | P4 |
| Solve for x, systems, matrices, derivatives, integrals | GN | P4 |
| Steps, revealed one at a time so you can try first | GN's Teach Me | P5 |
| Turn a solved problem into a flashcard | New | P4 |

### How it works
```
Handwriting -> Math reader -> "Read as" -> Calculator -> Result on page
Typed text  -> the same calculator
```

**Math reader options**

| Option | Good | Bad |
|---|---|---|
| **A. MyScript SDK** (my pick for a first test) | Works on the device; reads equations and matrices; exports LaTeX; calculates | Live use needs a contract, and the price is not published. The [25 free licenses](https://developer.myscript.com/pricing) are for testing and development only |
| B. Apple's text recognizer plus our layout rules | Free and private | Not made for math. Likely weak on fractions, powers and roots. Test first |
| C. Our own trained model | No license fee; full control | A large project needing training data |

Keep the reader behind one swappable part, so changing options never affects the rest of the app.

**Rules**
- **The calculator gives the answer, never an AI guess.** AI may only explain steps.
- "Read as" is always one tap away, because most wrong answers will come from misread writing.
- When unsure, show nothing or ask. Never insert a doubtful answer.
- Results are separate from your ink. Erasing an equation also removes its result.
- Angle setting: degrees or radians, shown on the card.
- Keep values exact (`√2`, `1/3`) until you ask for decimals.

**Ready to ship when**, on 300 equations handwritten by several people:
- at least 95% of simple arithmetic is read correctly
- at least 85% of school algebra is read correctly
- no more than 1% of inserted answers are wrong
- results appear within half a second after the pause

---

## 11. Text and page objects

### Text on pages
- Text boxes, plus tap anywhere to type.
- Font, size, color, bold, italic, underline, strikethrough, super/subscript, alignment, spacing, lists and **checklists**. (GN + NB)
- Three saved text styles. (NB)
- **Full-page typing continues onto the next page.** (New; Goodnotes does not do this)
- Quote and code blocks. (NB)
- Links to websites, pages and other documents, with "linked from" shown on the target. (GN + New)
- Handwriting and images can carry links too. (New)
- Write with the Pencil in a text box, read aloud, right-to-left text.

### Text documents (P4)
- Block editor: type **/** for headings, lists, checklist, table, code, quote, image, math, graph, audio. (GN)
- Drag blocks by a handle. Merge and split table cells.
- **A drawing block** for handwriting. (New; Goodnotes has none)
- Export to PDF, Markdown and Word.

### Objects
| Object | Features | From | Phase |
|---|---|---|---|
| Images | Crop, rotate, flip, corners, caption, text wrap, lock, layer order, replace | GN + NB | P1 basic, P2 rest |
| Elements | Your own reusable ink and stickers, in groups | GN | P3 |
| Sticky notes | Type or write; paper styles; colors; collapse | All | P2 |
| Date stamp | Adds today's date | OL | P2 |
| Scan | Straightened pages, searchable text | GN + NB | P2 |
| Image to ink | Turns a photo of notes into ink | NB | P6 |
| Web clip | Picture of a page with its link | NB | P4 |
| GIFs | Search needs internet | GN + NB | P6 |
| Comments | Pins, replies, resolve | GN + NB | P6 |

Any object can be locked in place.

---

## 12. Pages, PDF and navigation

| Gesture | Result | From |
|---|---|---|
| Swipe, or scroll | Next page. Sideways, vertical or continuous | GN + NB |
| Pull past the last page | Adds a page | GN |
| Pinch | Zoom, 50% to 800% | New range |
| Two-finger tap / three-finger tap | Undo / redo. **Can be turned off** | NB + OL |
| Four-finger tap | Focus Mode | NB |
| Touch and hold | Menu | GN |
| Page curl | Optional; off at first | OL |

- **Page number pill:** tap to type a page number. (OL)
- **Pages panel:** thumbnails, filters (all, bookmarked, written on), select several, copy, move, rotate, duplicate, export, trash, drag to reorder.
- **Outline:** by hand, from the PDF, or from headings.
- **Bookmarks** can have names and also appear in Favorites.

### PDF
| Feature | From | Phase |
|---|---|---|
| Write on PDFs, follow links, keep contents list | All | P1 |
| Select, highlight, strike out, copy, define and speak text | GN | P2 |
| Add margin space left, right or both, per page or whole file | NB | P2 |
| Import a page range; add PDF pages into a notebook; merge | NB + OL | P2 |
| Open password-protected PDFs | New | P2 |
| **Highlights list:** every highlight in one place, with links and export | New | P4 |
| Make scanned PDFs searchable | New | P3 |
| Fill real form fields; reusable signature | New + GN | P5 |

---

## 13. Whiteboards

- A canvas that grows in every direction, with several boards in one file. (GN)
- Zoom 10% to 500%, minimap, zoom percentage button, dots, lines or blank. (GN + NB)
- All tools, math, connectors, sticky notes and images.
- Frames, for exporting or presenting one area. (New)
- Turn a notebook page into a board and back. (GN + New)
- Export as PDF, image or our own file.
- **Audio replay works here too.** (New; Goodnotes does not offer it)
- Phase: P3.

---

## 14. Search

- Finds titles, tags, typed text, handwriting, PDF text, scans, sticky notes, outlines, transcripts and math.
- Results are grouped by document and **open the exact page** with matches highlighted. (GN)
- Filters: folder, tag, type, date, favorites, handwriting only.
- Next and previous match inside a document.
- Handwriting is read on the device with Apple's recognizer, which supports 29 languages.
- Word positions are stored from the first version, so results can point to the exact word. Test first.
- Reading waits until you pause writing, to save battery.
- Locked documents match by title only until opened.
- Phase: P1 for titles and typed text; P2 for the rest.

---

## 15. Audio

| Feature | From | Phase |
|---|---|---|
| Record while writing. Every stroke and typed line is tied to its moment | GN + NB | P3 |
| **Tap a word to hear that moment** | NB | P3 |
| Replay styles: faded future ink, live reveal, or static | GN | P3 |
| Speeds 0.5x to 2x; skip 10 seconds; marks where you wrote | GN + NB | P3 |
| Import audio; trim, split, merge, rename | NB | P4 |
| Voice Boost and noise reduction | NB + GN | P4 |
| Transcript, live **or from any older recording** | NB | P4 |
| Tap a transcript line to jump to the audio and the page | NB | P4 |
| Speaker names | NB | P6, Test first |

- Recording keeps going when you switch notes or lock the screen, with a clear red timer.
- Audio is saved in short pieces, so a crash loses only a few seconds.
- No time limit except storage.
- A reminder to get people's permission shows the first time you record.
- Transcripts use Apple's on-device speech tools (iPadOS 26+), so they need no cloud service.

---

## 16. AI and study

| Feature | From | Phase |
|---|---|---|
| Ask about a note, folder or library, with links to the source page | GN + NB | P4 |
| Summary: short, normal or detailed | NB | P4 |
| Flashcards by hand: text, image or handwriting | GN | P4 |
| Flashcards and quizzes made from notes, saved and editable | NB | P4 |
| Spaced repetition: Again, Hard, Good, Easy | NB | P4 |
| Practice mode with scratch paper | GN | P4 |
| Quiz types: choice, fill in the blank, matching | NB | P5 |
| Import CSV, TXT and Anki; export CSV | NB + GN | P5 |
| Fill gaps in notes from the recording | NB | P5 |
| Action items to Apple Reminders | GN + NB | P5 |
| Diagrams from a prompt or note | GN | P6 |
| Two-voice podcast from notes | NB | P6 |

**Where AI runs**
- **On the device first**, using Apple's Foundation Models. This is private with no per-use fee, but needs an iPad that supports Apple Intelligence.
- **Cloud AI is optional and off at first.** Before sending, the app shows which pages will go. Locked notes are never sent.
- If AI is unavailable, everything else still works and its buttons are hidden.
- AI answers show their source pages. Anything added to a page is previewed first.

---

## 17. Import, export, sharing

- **Import:** PDF, images, Word, PowerPoint, Markdown, text, audio, ZIP and whole folders. **Nested folders are kept.** (NB + OL)
- **Moving from Goodnotes or Notability:** a guided import of exported PDFs. (OL)
  - Old handwriting arrives as part of the page and **cannot be edited as ink**. The app says this before starting.
  - Audio must be exported and imported separately.
- **Export:** PDF (flat or editable), image, Markdown, Word for text documents, and our own file with everything in it.
- Export choices: page range, paper, annotations, tape, comments, quality. No watermark.
- Ink exports as sharp vectors, not pictures. Test first.
- **Presenting:** mirror all, page without tools, or full page. Your tools stay private. (GN + NB)
- **Sharing a copy:** P2. **View-only link:** P6. **Live editing together:** P6, and it needs a server.

---

## 18. Saving, sync, backup, locks

These rules design out problems found in the audit and in user reviews.

### Saving
- Save within 1 second after each stroke, **at least once a second during steady writing**, and when leaving the app.
- An unreadable page is set aside and locked. It never opens blank, and is never backed up or synced as empty.
- Write to a new file, check it, then swap it in. Never overwrite the only good copy.
- **If the library index cannot be read, never replace it with an empty one.** Rebuild it from the documents.
- An unreadable document is set aside and reported, never deleted.
- P1 allows one window per document. Later, two windows share one live copy.

### Version history (NB)
- A version is kept every 10 minutes of editing, and before any large change.
- Keep all for 1 day, daily for 30 days, weekly for a year. Limit adjustable.
- Preview any version. Restore one page or everything, always as a **new copy**.
- Works offline.

### Sync
- iPad, iPhone and Mac through your own iCloud. No account with us.
- Works per page at first, keeping both versions. Merging single strokes comes later, and only if a test proves it safe.
- If two devices change the same ink, keep both and mark the page "Conflict". (OL)
- A page deleted on one device and edited on another returns as "Recovered". (OL)
- Always show the sync state and last sync time.

### Backup
- Automatic, free, to any folder in Files, including Google Drive, OneDrive, Dropbox or a USB drive. (OL)
- Keeps the last 7 daily and 4 weekly copies. Each copy is checked after writing.
- A read error stops the backup. It never counts as "the file is gone".
- Formats: our full file, with optional PDF copies.
- **Includes locked documents (still encrypted), templates, comments and audio.**
- Restore only adds. It never overwrites. (OL)
- Warn clearly if the last good backup is over 3 days old.

### Locks
- Lock one document, a folder or the whole app. Face ID, Touch ID or password.
- Locks arrive in P3, and only after notes have been recovered on a second device in a test.
- **Locked documents are truly encrypted.** Goodnotes' lock is not.
- **Recovery key:** setup makes you save one. Without the password or key, nobody can open the notes, including us.
- Changing or removing a lock always asks for the current one first. This closes OpenLeaf's bypass.
- Locked content is kept out of thumbnails, search, widgets, AI and the app switcher.
- Relocks after a chosen time: at once, 2 minutes (default) or 15 minutes.

---

## 19. Settings, iPhone, shortcuts, accessibility

### Settings
| Section | Contents |
|---|---|
| General | Theme, start screen, language |
| New notes | Name, paper, cover, size |
| Editor | Scroll direction, pull to add page, tool menu place, undo place, compact mode, page curl |
| Pencil and touch | Draw with Pencil only, palm rejection, double-tap, squeeze, each gesture on or off |
| Math | Results, angle unit, decimals, number format |
| Handwriting | Languages, spellcheck, personal dictionary |
| Audio | Quality, noise reduction, transcript language |
| AI | On or off, device or cloud, study level |
| Sync and backup | State, location, history length, restore |
| Privacy and locks | App lock, password, recovery key |
| Help | Tour, shortcuts, export problem report |

### iPhone (P6)
- Tabs at the bottom: Home, Documents, Search, New.
- The editor shows Pen, Highlighter, Eraser, Lasso, Text and More at the bottom. Panels slide up.
- **Text-only mode** reflows typed text to fit the screen. (NB)

### System features
- Widgets: new note, record, favorites, study cards. (P5)
- Siri and Shortcuts: new note, open, add text, record. (P5)
- Apple, Google or Outlook calendar events that open a note named after the event. (NB, P4)
- Drag and drop, share sheet, several windows.

### Keyboard
| Action | Keys | Action | Keys |
|---|---|---|---|
| New note | ⌘N | Find | ⌘F |
| New window | ⇧⌘N | Go to page | ⌥⌘G |
| Close tab | ⌘W | Next / previous tab | ⌃Tab / ⌃⇧Tab |
| Undo / redo | ⌘Z / ⇧⌘Z | Focus Mode | ⇧⌘F |
| Pen, Highlighter, Eraser | P, H, E | Lasso, Text, Shape | V, T, S |
| Solve selection | ⌘= | Actual size / fit | ⌘0 / ⌘9 |

Single keys work only when you are not typing.

### Accessibility
- VoiceOver labels on every control, and recognized handwriting read aloud.
- Larger text, bold text, Reduce Motion, stronger contrast.
- Color is never the only signal.
- Every gesture has a button. The full editor works left-handed.

---

## 20. Build order

### Windows first
| Step | Made on this PC | You can check it by |
|---|---|---|
| **W1 Clickable model** | Every screen, bar, menu and sheet in a browser, at iPad size, with simple drawing | Clicking through it here, or opening it on the iPad |
| **W2 Math calculator** | Arithmetic, variables, units, functions, graphs, steps | Typing math into the W1 model |
| **W3 Document core** | File format, saving, versions, trash, backup, restore, merge rules | Automatic tests, including forced quits |
| **W4 Study core** | Flashcard schedule, quizzes, CSV and Anki import | The W1 model |
| **W5 iPad code draft** | Screens and tools written, but **not compiled or run** | Only on the Mac |

- W2, W3 and W4 are written in plain **Swift**, which runs on Windows, so the same code goes into the iPad app. Swift is not installed here yet.
- W1 is a design model. Its look and numbers carry over, but its code does not.
- W1 comes first, because changing a layout there is quick and changing it later is not.

**Must wait for the Mac and iPad:** building the app, Apple Pencil feel, handwriting recognition, Apple's typed math, PDF tools, on-device AI, speech, Face ID, iCloud.

**First Mac session:** the P0 tests below. They decide the drawing engine and the math reader, so do them early, before writing much of W5.

### Starting from OpenLeaf
Because the app stays private, we can start the iPad side from [OpenLeaf's code](https://github.com/biggypanda/openleaf) instead of from nothing.
- **Use its unreleased branch `gelistirme/faz-1`**, which already fixes several of the worst bugs.
- **Useful:** drawing page, PDF display, covers, papers, tape, sticky notes, ZIP import, whole-page merging, backup as a base.
- **Must be fixed first:** its data-loss and lock bugs, listed in `design/openleaf-code-study.md`, section 6.
- **Must be replaced:** the storage (one file holds the whole library), the layout, one-level folders, and search that stops at the notebook.
- **Condition:** never give the app to anyone else without also giving them its source under GPL-3.0.

### First version
A complete daily notebook, and nothing half finished: Goodnotes-style bar, folders, papers, pen, highlighter, eraser, page panel, writing on PDFs, undo, safe saving, trash, checked backup and restore, search in typed text, and typed math.

**After that, once proven:** handwritten solving (select ink, tap **Solve**), live graphs, audio, study cards, whiteboards, iCloud, encrypted locks, AI. Unfinished tools stay out of the bar and keep their place for later.

### Phases

Each phase must pass its check before the next starts.

| Phase | What gets built | Done when |
|---|---|---|
| **P0 Test the risks** | Small trial apps: ink feel, math reader, export quality, reflow | You prefer or accept the writing feel, and a math reader is chosen |
| **P1 A notebook you can trust** | Library, folders, editor bars, basic tools, pages, PDF writing, saving, trash, backup to a folder, **typed math** | 2 weeks of your real use, and 500 forced quits while writing, with no lost ink beyond the last second |
| **P2 Everyday Goodnotes** | Page search, convert to text, scribble erase, circle lasso, tape, shapes, sticky notes, PDF text tools, margins, version history | You can do all your normal note work here |
| **P3 Math and lectures** | **Handwritten math, graphs**, locks, recording with replay, whiteboards, connectors, elements, iCloud sync | Math meets section 10's targets; two iPads edit offline and lose nothing |
| **P4 Study** | Transcripts, AI, flashcards, quizzes, advanced math, text documents, Home | A lecture becomes notes, transcript and flashcards without leaving the app |
| **P5 Power tools** | Reflow, spellcheck, layers, measuring, forms, widgets, Siri, math steps | Each works on 20 real documents |
| **P6 Later** | iPhone and Mac, neatening, 3D graphs, live sharing, comments, podcasts | Decided one by one |

**Smallest version worth using daily:** P1 plus search, tape and typed math.

**Do not start with** AI, live sharing or a store. They add the most work and matter least if saving is unreliable.

---

## 21. How it is built

| Part | Choice | Note |
|---|---|---|
| Ink | Apple PencilKit | Best starting point for feel. P0 must check dashed lines, layers, stabilization and vector export. Build our own ink engine only if these fail |
| Shapes and images | Our own objects; consider Apple PaperKit (26+) | PaperKit is quicker but gives less control |
| Handwriting to text | `PKStrokeRecognizer` (27+) | On the device, 29 languages |
| Typed math | Our own calculator | One source of answers. Apple's built-in solving stays off on pages |
| Handwritten math | Swappable math reader + our calculator | Section 10 |
| PDF | Apple PDFKit and Core Graphics | |
| Speech | Apple SpeechAnalyzer (26+) | Live or from a file |
| AI | Apple Foundation Models (26+) | Cloud model optional |
| Scan | Apple VisionKit | |
| Library index and search | SQLite with text search | Can always be rebuilt from the documents |
| Sync | CloudKit private database | Needs the paid developer program |
| Encryption | Apple CryptoKit and Keychain | |

### Modules
Everything in the first table is plain Swift with no Apple screen code, so it has unit tests on the PC.

| Tested module | Does |
|---|---|
| `NotesDomain` | IDs, pages, objects, positions, undo commands, format upgrades |
| `DocumentStore` | Saving, recovery, versions, trash, backup and restore |
| `MathCore` | Reading typed math, answers, units, variables, graph points |
| `SearchCore` | Index, matching, hit positions, leaving out locked notes |
| `MergeCore` | Conflict copies, deletions, page order |
| `EditorCore` | Tool state, selection, zoom maths, when to save |
| `StudyCore` | Cards and when they come back |

| Mac and iPad module | Does |
|---|---|
| `AppleServices` | Files access, encryption keys, iCloud, handwriting reading, PDF, audio |
| `PencilEditor` | Canvas, gestures, drawing |
| `NotesApp` | Library, menus, sheets |

### What a document contains
```
MyNotebook/
  manifest.json           page order, names, settings, which revision of each page is current
  manifest.previous.json  the last good one
  pages/<id>/<rev>.json   objects: text, shapes, tape, math, pictures
  pages/<id>/<rev>.ink    Apple's drawing data, treated as one sealed block
  files/<id>              PDFs, pictures, audio; never changed after import
```

**How a save works**
1. Write the new page revision to new files.
2. Read it back and check it.
3. Write the new manifest, then swap it in. Keep the old one as `previous`.
4. Delete old files only when no version, trash item or running backup needs them.

A crash at any step leaves the last good version readable. Saves have rising numbers, so a slow old save can never replace a newer one. The screen shows Saving, Saved or Failed.

**Positions:** every page uses its own fixed coordinates, with the origin at the top left. PDF crop boxes and rotation are turned into these once, at import.
**Undo:** one list per document, holding commands. A Pencil stroke is one command.
**Test first on the iPad:** whether stroke IDs and times survive erasing, undo and reopening. Until proven, only page-level merging is promised.

### Speed targets
| Item | Target |
|---|---|
| Ink | Never drops below the screen's refresh rate on the oldest supported iPad |
| Open a 200-page notebook | Under 1 second to the first page |
| Open a 1,000-page PDF | Under 2 seconds to the first page |
| Library with 2,000 documents | Smooth scrolling |
| Search the library | First results within half a second |

### Tests that must always pass
- Forced quit, full storage and dead battery during a save.
- The same document edited in two windows and on two devices.
- Backup, wipe, restore, then compare every page.
- Import, export and reopen a fixed set of difficult PDFs.
- The math set from section 10.

---

## 22. Risks and costs

| Risk | How serious | Plan |
|---|---|---|
| Matching Goodnotes' handwriting editing | High | Kept for P5 and P6. The app is useful without it |
| Handwritten math quality or license price | High | Test in P0. Ask MyScript for a price early |
| Losing notes | High | Section 18 rules, before extra features |
| Scope: this combines three mature products | High | Finish each phase before adding more |
| PencilKit may not allow every pen feature | Medium | Test in P0 |
| Drawing feel cannot be judged on Windows | Medium | Do the P0 tests early on the Mac and iPad |
| Weekly reinstall on a free Apple account | Low | Your notes need a backup folder outside the app; or join the paid program |

**Costs to expect**
- Apple developer program: optional, normally $99 a year.
- MyScript: not published. Ask whether its free test licenses cover long-term private use; its page says testing and development only.
- Cloud AI and live-sharing server: none unless you add them.

---

## 23. Decisions

| Question | Answer |
|---|---|
| Who is it for? | **Only you. Never published** |
| Mac? | **Yes, but Windows first** |
| Reuse OpenLeaf's code? | **Recommended**, now that the app is private |
| Paid Apple program? | Open. Not needed until iCloud sync, or if weekly reinstalls get annoying |
| App name | Open |

---

## 24. Sources

- [Apple: App Store review guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Apple: PencilKit session, WWDC26](https://developer.apple.com/videos/play/wwdc2026/203/)
- [Apple: recognizing handwriting](https://developer.apple.com/documentation/pencilkit/recognizing-handwriting-and-converting-to-text)
- [Apple: math completion in text boxes](https://developer.apple.com/documentation/uikit/uitextmathexpressioncompletiontype)
- [Apple: Math Notes guide](https://support.apple.com/guide/iphone/iph46efa613a/ios)
- [MyScript SDK](https://www.myscript.com/sdk) and [pricing](https://developer.myscript.com/pricing)
- Feature origins: `spec-goodnotes.md`, `spec-notability.md`, `spec-openleaf.md` and `6-scorecard.md` in this folder

**Not confirmed**
- That no hidden or new Apple math tool exists. I found none in Apple's documents.
- How well any math reader handles your handwriting.
- MyScript's price for a finished app.
- Whether PencilKit can do dashed lines, layers and vector export well enough.
- The $99 price, which is from general knowledge and was not rechecked.
- That Swift works on this particular PC; it is not installed yet.
