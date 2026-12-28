# Black-box plan: library, pages, text, math, PDF, sharing, backup, recovery

Written from APP.md only. No code, existing test or other plan was opened.
**Expected results are frozen.** If the app disagrees, the app fails or the promise is changed by the owner; the test is never bent to fit.

## Ground rules
- "Promise" quotes or names the section of APP.md being checked.
- "Relaunch" = quit fully and open again. "App-switcher quit" = send to background, then swipe away. "Hard kill" = process killed with no warning.
- After a finished action plus 1.5 s idle, a hard kill must lose nothing. After an app-switcher quit, tab close or leaving, nothing may be lost even with 0 s idle. A hard kill inside the first 1.5 s may lose only actions finished inside that window, and must never damage older content.
- "Identical" means same pages in the same order, same paper, same bookmarks, same ink, text (every character), math, objects and positions.
- **[A]** marks an assumption: APP.md is silent, so I chose the reading a normal user would expect. A failure on an [A] item is reported as "promise unclear" with the actual behaviour, not silently passed or rewritten.
- Every case ends with a relaunch and a second check of the final state unless it says otherwise.

## Test cases

### Library
1. **Quick note: the blank rule at its edges.**
   Steps: tap New and leave, five times over. Then make six more, one each: (a) one tiny dot of ink; (b) typed text "x"; (c) a math line `2+3=`; (d) renamed "Keep me", nothing written; (e) ink drawn, then undone, then left; (f) a second page added, nothing written.
   Expect: the five leave no cover, in the library or in Trash. (a) (b) (c) remain with content. (d) remains, named "Keep me" [A: naming is a deliberate act]. (e) disappears: nothing is written on it. (f) remains or disappears [A: report which], without a crash or a dead tab.
   Promise: "A one-tap note that nothing was written on disappears when you leave it"; must not lose anything.
2. **An emptied old note is not a one-tap blank.**
   Steps: note with ink on 2 pages, named "Old", relaunch. Open, erase all ink, leave. Then make a notebook through New > notebook, never write in it, leave.
   Expect: "Old" is still there with 2 blank pages; the notebook is still there. Only one-tap notes may vanish.
   Promise: blank-note rule; Safety.
3. **Folder nest five deep, moved whole.**
   Steps: make A > B > C > D > E, a note in every one. Move C to the top level, rename it "C2", star the note in E, make a second folder "B" inside C2.
   Expect: A > B and C2 > D > E plus C2 > B; every note is in the folder it was in, once; the starred note is in Favorites; the two "B" folders stay separate.
   Promise: "Folders can be inside folders", rename, star, move.
4. **A folder cannot swallow itself.**
   Steps: with A > B > C, try to move A into A, into B, into C, and B into its present parent.
   Expect: the first three are not offered or are refused; the last changes nothing. Every folder and note is still reachable from the top level.
   Promise: folders in folders; must not lose anything.
5. **Getting rid of a full folder.**
   Steps: folder X holds note 1, starred note 2, and subfolder Y with note 3. Remove X by whatever means the app gives.
   Expect: all three notes still exist, in Trash or in the parent, and can be brought back identical. None is gone without an explicit "delete forever". [A: APP.md promises Trash for documents, not folders.]
   Promise: Trash / put back; Safety.
6. **Trash, then lose the home, then put back.**
   Steps: star note N in folder F; put N in Trash; remove F; put N back.
   Expect: while in Trash, N is absent from F, All, Favorites and search results for live notes. After put back, N is in a place you can browse to (top level if F is gone), identical, still starred.
   Promise: "put in the Trash, put back".
7. **Delete forever takes exactly one.**
   Steps: three notes all named "Same", with ink "1", "2", "3". Trash all; delete "2" forever, cancelling the first confirmation if one is shown; put back the others.
   Expect: cancelling deletes nothing. At the end "1" and "3" are live and identical, "2" is nowhere: Trash, search, Favorites, tabs.
   Promise: "deleted forever".
8. **Trash a note that is open in a tab.**
   Steps: open N and M in tabs, write on N, at once go to the library and trash N. Look at the tab bar. Put N back and open it.
   Expect: no tab lets you edit a trashed note as if it were live; M's tab is untouched; the last stroke is on N after it is put back.
   Promise: Tabs; Trash; leaving loses nothing.
9. **Three sorts tell three different stories.**
   Steps: make "banana", "Apple", "cherry" in that order, several seconds apart. Edit banana last. Then only open and close cherry, without editing.
   Expect: name = Apple, banana, cherry (case ignored). Last edited (newest first) = banana, then cherry, Apple. Created (newest first) = cherry, Apple, banana. Opening without editing does not change the order. The chosen sort survives relaunch [A: order direction and remembering].
   Promise: "Sort by last edited, created or name".
10. **Renaming with hostile names.**
    Steps: rename one note to each of: `a/b\c:d`, `..`, `.hidden`, `con`, "👩‍👩‍👧 é e◌́ ßÅ", "مرحبا", 300 letters "a", `"quotes" & <b>`, a name another note already has, and lastly only spaces / empty.
    Expect: every non-empty name is shown exactly as typed after relaunch and in its tab (clipping on screen is fine) and is found by search. Empty or spaces-only keeps the old name or gets a visible default, never a nameless cover. No other note changes. Sharing it still makes a PDF.
    Promise: "Documents can be renamed"; search finds titles.
11. **Search finds each kind of thing, and only that.**
    Steps: five notes, each with one unique word in one place: title "zephyrone"; typed text "zephyrtwo"; math name `zephyrthree = 5`; imported PDF text "zephyrfour" on its page 7; no such word. Search each word, then "ZEPHYR", then "zephyrnine", then clear the box.
    Expect: exactly one right hit for each full word; 4 hits for "ZEPHYR"; none, stated plainly, for "zephyrnine"; the full library when cleared.
    Promise: "Search finds titles, typed text, math and PDF text".
12. **Search follows edits, moves and undo.**
    Steps: type "quokka" in a note, leave, search. Change it to "wombat", search both. Undo the change, search both. Trash the page holding it, search. Put the page back, search. Move the note three folders deep, search.
    Expect: after each step results match what is on live pages at that moment: quokka / wombat only / quokka only / none / quokka / quokka.
    Promise: Search; page trash; Undo.
13. **Favorites is a view, not a copy.**
    Steps: star a note in a deep folder; open it from Favorites; write; unstar it while open; go back.
    Expect: gone from Favorites, still in its folder with the new ink, exactly one document in total.
    Promise: "starred (Favorites)".

### Tabs
14. **Eight tabs, interleaved writing.**
    Steps: open 8 documents. Switch through them 5 rounds, each time writing the round number straight away and switching at once, no pause. Close the odd tabs right after a stroke.
    Expect: each document holds its own 5 marks and nobody else's. Closed ones hold all of theirs.
    Promise: Tabs; "Leaving, closing … must not lose anything".
15. **Same document opened twice.**
    Steps: open N from its folder, go to the library, open N from Favorites and again from search.
    Expect: one tab for N, or tabs that always show the same content; writing never makes two versions, and no stroke is lost when either is closed.
    Promise: Tabs; Safety.
16. **Undo stays in its own document.**
    Steps: in A write a1, a2; in B write b1; return to A, undo 3 times; look at B; redo 3 times in A.
    Expect: A loses a2 then a1, the third undo does nothing here; B still has b1. Redo brings back a1, a2 in order.
    Promise: "in the exact order things happened"; Tabs.
17. **Rename and close edge tabs.**
    Steps: with tabs 1-4 and tab 3 in front, rename 3; close 3; close the last; close the first; close the only one left.
    Expect: the tab shows the new name; after each close a neighbour is shown with its own right content; the last close lands in the library, not on a blank editor.
    Promise: Tabs; rename.

### Notebooks, paper, pages
18. **Every paper with every colour.**
    Steps: make all 24 pairs of {blank, lined, grid, dotted, cornell, music} x {cream, white, grey, dark}, on at least two page sizes. Write a black and a white stroke and a word on each.
    Expect: each page shows its own pattern and colour, pattern reaches the page edges, still right after relaunch, in the cover, and in the shared PDF. Ink keeps its chosen colour. **Owner's decision, 28 December 2026** (asked to follow what Goodnotes and Notability do): on dark paper, black ink is shown light enough to read, on screen and in the PDF. The stored colour does not change.
    Promise: "Paper: …; …"; notebook options; covers.
19. **Changing options cancels cleanly.**
    Steps: hold New > notebook, fill in name, cover, music paper, dark, unusual size, cancel. Repeat and create.
    Expect: cancel makes nothing. Create makes one notebook with all five choices exactly as picked.
    Promise: "holding New offers a notebook (name, cover, paper, size)".
20. **Add before, after, at end.**
    Steps: pages marked 1,2,3. On 2: add before, mark P. On 2: add after, mark Q. On P: add at end, mark R. Undo until only 1,2,3 remain, then redo all.
    Expect: order 1,P,2,Q,3,R. Undo removes in reverse exact order (marks and pages); redo restores 1,P,2,Q,3,R with marks on the right pages.
    Promise: "Pages can be added before, after or at the end"; Undo covers pages.
21. **Reorder keeps everything attached to its page.**
    Steps: 6 pages, each with ink, text and math naming its number; bookmark 2 and 5. Move 5 to first, 1 to last, 3 one step down.
    Expect: from 1-6, moving 5 first gives 5,1,2,3,4,6; 1 last gives 5,2,3,4,6,1; 3 down one gives 5,2,4,3,6,1. Bookmarks sit on the pages marked 2 and 5. The page in view stays the same page.
    Promise: "reordered, bookmarked".
22. **Trash pages down to the last one.**
    Steps: 4 marked pages, viewing 3. Trash 3; trash the first; trash the last; try to trash the only one left. Put back all in a different order from removal.
    Expect: after each, a neighbouring page is shown, never an empty screen or a jump to an unrelated page. The document always shows at least one page (the last trash is refused or leaves a fresh blank one). All put-back pages have their marks; each appears once. [A: returned to the original place, or to the end.]
    Promise: page "trash and put back".
23. **Bookmark life.**
    Steps: bookmark page 2 of 3; trash it; look at the bookmark list; put it back; undo/redo the trash; unbookmark; bookmark all.
    Expect: no bookmark leads to a page that is not there; the bookmark returns with its page; the list shows 3 at the end, each opening its own page.
    Promise: Bookmarks; page trash; no crash.
24. **Page swipe at the ends and while zoomed.**
    Steps: 3 pages. Swipe back on page 1, forward on page 3, 20 fast swipes back and forth, then zoom to 400% and drag sideways inside the page, then return to whole page and swipe once.
    Expect: ends do not wrap, crash or silently add a page [A: an app that offers a new page at the end must show that it does]. **Owner's decision, 28 December 2026** (asked to follow what Goodnotes and Notability do): swiping on past a last page that has something on it adds one page and says so; past an empty one, nothing. Dragging inside a zoomed page moves the page. Zoom never goes below whole page or above 400%. One swipe = one page.
    Promise: "Swiping sideways turns the page. Zoom from the whole page to 400%".
25. **Read Only is a wall.**
    Steps: note with ink, text, math, object, 3 pages. Turn on Read Only. Try: draw, erase, scribble, lasso-delete, type, edit math, move a text box, paste, add/trash/reorder a page, undo, redo, Pencil double-tap then draw. Turn pages and zoom. Relaunch. Turn it off and draw.
    Expect: content identical throughout, and undo/redo change nothing while it is on; turning pages, zoom, search and sharing work; editing works again after switching off.
    Promise: "Read Only stops all editing".

### Typed text
26. **Text box round trip.**
    Steps: type a box with 3 lines: "Привет 你好 مرحبا 👩🏽‍🔬", a blank line, and 2,000 letters without a space. Move it, make it narrow then wide, zoom to 400%, turn away and back, relaunch, share the page.
    Expect: every character kept in order; text re-wraps and none is cut off for good; position and width kept; the PDF shows it all or as much as the page itself shows.
    Promise: "Text boxes anywhere, movable and resizable"; saving; sharing.
27. **Leave mid-word.**
    Steps: type "unfinished sen", and with the keyboard still up do each in turn on fresh notes: close the tab; go to the library; swipe the page; switch tab; app-switcher quit.
    Expect: "unfinished sen" is there in all five.
    Promise: "Leaving, closing or force-quitting must not lose anything".
28. **Box at the edges and empty boxes.**
    Steps: put boxes in all four corners, drag one far past the edge, resize one as small as it goes, make one and type nothing.
    Expect: every box with text can still be seen or grabbed afterwards; the smallest can be made bigger again; the empty box leaves no invisible thing that blocks tapping or drawing, and does not count as writing for the blank-note rule.
    Promise: text boxes; blank-note rule.
29. **Mixed undo across kinds.**
    Steps: in one document: stroke, text "ab", math `2+3=`, held circle, add page, stroke on it, move page to front, trash page. Undo all 8 actions, redo all 8, undo the last 4, draw, try redo.
    Expect: each undo reverses exactly the latest thing whatever page it is on; redoing all is identical to the state before; after the new stroke, redo does nothing. [A: a typed run may be one step or several, but no step may mix kinds; count actions, not taps.]
    Promise: "One list for ink, text, math, shapes and pages".
30. **The 100-step edge.**
    Steps: 105 separate dots, undo until nothing changes, redo until nothing changes.
    Expect: at least 100 undos work and exactly dots 101-105 are gone after 5; after 100, dots 1-5 remain (fewer only if the app keeps more than 100 steps); redo restores all 105.
    Promise: "100 steps, in the exact order".

### Typed math
31. **A chain that recalculates.**
    Steps: lines `x = 5`, `y = 2x+1`, `y^2 =`, `x = 10`, `y =`, `2x+1 =`. Then change the first line to `x = 3`; then delete the first line; then undo until the first line is `x = 5` again.
    Expect: first 121, then `y =` is 11 (y was set when x was 5), last is 21. After x=3: 49, 7, 21. After deletion: `y^2 =` and `y =` show a reason and no number, last is 21. After the undos: 121, 11, 21, passing back through 49, 7, 21.
    Promise: "sets a name, used by lines below it"; "never a wrong number"; Undo.
32. **Half-typed lines never flash a lie.**
    Steps: type `(1+2)(3+4)/7=` one character at a time with `=` put on the end after each character.
    Expect at each: `(` reason; `(1` reason; `(1+` reason; `(1+2` reason; `(1+2)` 3; `(1+2)(` reason; `(1+2)(3` reason; `(1+2)(3+` reason; `(1+2)(3+4` reason; `(1+2)(3+4)` 21; `/` reason; `/7` 3. An unclosed bracket may instead be auto-closed only if the app visibly shows the closing bracket.
    Promise: "A mistake shows a reason, never a wrong number".
33. **Math is live everywhere it is seen.**
    Steps: put `r = 4` and `pi*r^2 =` on page 1, change r to 5, at once share the page, look at the cover, search "r^2", relaunch.
    Expect: 78.5398… in the editor, the PDF, and after relaunch; the old 50.265… appears nowhere; search finds the note; answer is blue.
    Promise: math in blue; sharing; search; saving.
34. **All math lines in the tables below**, each alone in a fresh box, and all again in one long box with the names kept apart.
    Expect: as listed, the same both ways.
    Promise: Text and math.

### PDFs and sharing
35. **Import a difficult PDF.**
    Steps: import a file of 60 pages mixing portrait, landscape, a rotated page, an A3 page and a tiny page. Write on pages 1, 30, 60; bookmark 30; trash 2; add a grid page after 30; relaunch; share the whole document.
    Expect: PDF pages upright and in their own shape; ink stays exactly over the words it was written on, in the editor and in the output; output has 60 pages (60 − 1 + 1) in the shown order; the original file is unchanged.
    Promise: importing a PDF; pages; sharing; Safety.
36. **Import bad PDFs.**
    Steps: import in turn: a 0-byte file, a text file renamed .pdf, a PDF cut in half, a password-locked PDF, a good PDF, then the same good PDF again.
    Expect: each bad one gives a plain reason (a password prompt is fine) and no broken cover. The good ones make two separate documents; writing on one leaves the other alone.
    Promise: importing a PDF; Safety.
37. **Share this page versus whole document.**
    Steps: 5 pages with marks 1-5, different papers, one landscape, reorder to 3,1,2,5,4, trash 5. Viewing 2: share this page, then whole document. Draw a stroke and share within half a second. Cancel one share.
    Expect: page PDF = 1 page showing 2. Document PDF = 4 pages 3,1,2,4. The fresh stroke is included. No selection box, cursor, handles or toolbar in the PDF. Paper pattern and colours match the screen. Cancelling and sharing change nothing in the document.
    Promise: "This page or the whole document as a PDF".

### Settings and compact mode
38. **Settings take effect and stick.**
    Steps: finger drawing off: finger drag; on: finger drag, then two-finger tap; in the middle of a note, relaunch; off again. Change every other setting the app shows once, relaunch, check, change back.
    Expect: off = finger moves the page and leaves no ink; on = finger draws, and two-finger tap still undoes one step and leaves no dots; every setting is as left after relaunch; no document content changes from any setting.
    Promise: "By default only the Pencil draws…; a setting lets fingers draw".
39. **Compact mode keeps every promise.**
    Steps: put the app in its narrowest window (and any compact mode it offers). Do: new note, rename, star, move, search, open 3 tabs and switch, add/trash/put back a page, bookmark, type text and math, share, Read Only. Go wide and narrow 10 times while a text box is being edited and while a stroke is being drawn.
    Expect: every one can be reached and works; no button is off screen or under another; the text and the finished strokes are all there; same document, page and tab after each change of size. [A: APP.md never describes compact mode.]
    Promise: all of Library/Editor; Safety.

### Backup, restore, recovery
40. **Restore only adds.**
    Steps: notes K (keep), E (edit), D (delete forever), T (trash), folder F holding D. Back up. Then edit E, delete D forever, trash T, remove F, make new note N. Restore. Restore a second time.
    Expect: K untouched, once. E keeps the newer edit; the old version does not replace it. D is back identical, somewhere you can browse to. T is not doubled and its content is safe. N untouched. The second restore changes nothing at all. [A: missing is judged by document.]
    Promise: "restoring only adds what is missing".
41. **Backup under bad conditions.**
    Steps: pick a folder; back up; then (a) delete or rename that folder and edit a note; (b) pick it again and damage one file in it, restore; (c) kill the app hard during a backup, then during a restore of 100 notes, and restore again.
    Expect: (a) the app says the backup is not working, notes are fine; (b) the good notes come back, the damaged one is reported, no live note changes; (c) library opens, every live note is identical, the repeat finishes the job with no doubles, and an older good backup is never replaced by a half-written one.
    Promise: "Backups go to a folder you pick"; Safety.
42. **Hard kill at random instants.**
    Steps: 50 rounds. Each: do numbered actions about 3 a second (strokes, letters, math, page add/move/trash, rename, folder move), kill hard at a random time between 0 and 5 s, relaunch, compare.
    Expect: every action finished 1.5 s or more before the kill is there; what remains is a first-to-last run with no gaps (never action 9 without 8); no document fails to open; nothing older changed.
    Promise: "Saves by itself within about a second"; "force-quitting must not lose anything".
43. **Damaged file stays as it is.**
    Steps: quit; for four notes: cut the stored file in half, make it 0 bytes, put random bytes in the middle, remove one part of it. Copy the damaged bytes. Launch, look, open each, try to write, search, sort, back up, close, relaunch.
    Expect: the app opens; other notes work; each damaged one is shown as damaged or shows what could be read, and says so; it is not shown as an ordinary empty note; the damaged originals are byte for byte unchanged or kept as an untouched copy; it does not vanish under the blank-note rule.
    Promise: "Damaged files are never overwritten".
44. **Full disk.**
    Steps: with almost no space left, write for a minute, import a large PDF, back up. Free the space, write one more stroke, relaunch.
    Expect: the app says saving is failing; nothing saved earlier is damaged; the failed import leaves no broken cover; once space is free all ink still on screen gets saved.
    Promise: Safety.
45. **A term's worth of notes.**
    Steps: 500 documents in 40 folders, one of 300 pages, 2,000 text boxes in all. Search one unique word, sort all three ways, open the 300-page one, go to the last page, write, app-switcher quit at once, relaunch.
    Expect: exact right hit and orders; the stroke is on page 300; no other document's last-edited order changes.
    Promise: Library, Search, Sort, Safety.

## Math lines
How worked out: by hand. Whole numbers by ordinary arithmetic in the order brackets, `!` and `%`, powers (right to left), leading minus, times/divide (left to right), plus/minus (left to right). Units from the exact legal definitions: 1 in = 2.54 cm, 1 ft = 0.3048 m, 1 yd = 0.9144 m, 1 mi = 1609.344 m, 1 lb = 453.59237 g, 1 oz = 1/16 lb = 28.349523125 g. Functions from known identities and standard constants. The "why" column shows the step.

Judging: spaces, thousands separators and a trailing unit name are free. A long answer may be rounded, but must be the exact answer correctly rounded at the last digit shown, with at least 5 significant digits. Digits beyond what the app truly knows are a wrong number. "REFUSE" = a reason in words and no number at all (also no inf, nan, 0 or blank).

Angles are radians [A: the list offers pi; no degree sign]. `log` is base 10, `ln` base e [A].

### Precedence, signs, powers
| # | Line | Answer | Why |
|---|---|---|---|
| 1 | `2+3*4=` | 14 | 12+2 |
| 2 | `(2+3)*4=` | 20 | 5·4 |
| 3 | `7-3-2=` | 2 | left to right |
| 4 | `100/5/2=` | 10 | 20/2 |
| 5 | `6/2*3=` | 9 | 3·3 |
| 6 | `-3^2=` | -9 | power before leading minus |
| 7 | `(-3)^2=` | 9 | |
| 8 | `2^3^2=` | 512 | 2^9 |
| 9 | `2^-2=` | 0.25 | 1/4 |
| 10 | `2*-3=` | -6 | |
| 11 | `5--3=` | 8 | 5+3 |
| 12 | `2+3*4^2/8-1=` | 7 | 16·3=48, /8=6, 2+6−1 |
| 13 | `((2+3)*(4-1))^2=` | 225 | 15² |
| 14 | `9^0.5=` | 3 | root of 9 |
| 15 | `0.1+0.2=` | 0.3 | must not show 0.30000000000000004 |
| 16 | `1-0.9-0.1=` | 0 | must not show -2.8e-17 |
| 17 | `1/3*3=` | 1 | |
| 18 | `1/3=` | 0.333333… | |
| 19 | `2/3=` | 0.666667 (rounded up at the last digit shown) | |
| 20 | `1/8=` | 0.125 | |
| 21 | `123456789*987654321=` | 121932631112635269 | 123456789·(10⁹−12345679) |
| 22 | `2^53+1=` | 9007199254740993, or visibly rounded such as 9.0072e15 | …992 in full is wrong |
| 23 | `10^16+1-10^16=` | 1 (or REFUSE) | 0 or 2 is a wrong number |
| 24 | `1000000*1000000=` | 1000000000000 or 1e12 | 10¹² |
| 25 | `0.000001*0.000001=` | 1e-12 | 0 is a wrong number |

### Percent, factorial
| # | Line | Answer | Why |
|---|---|---|---|
| 26 | `50%=` | 0.5 | |
| 27 | `200*15%=` | 30 | 200·0.15 |
| 28 | `5!=` | 120 | |
| 29 | `0!=` | 1 | |
| 30 | `3!^2=` | 36 | 6² |
| 31 | `2^3!=` | 64 | 2⁶ |
| 32 | `-3!=` | -6 | minus applied last |
| 33 | `10!/(8!*2!)=` | 45 | 90/2 |
| 34 | `20!=` | 2432902008176640000, or visibly rounded 2.4329e18 | |

### Implied multiplication
| # | Line | Answer | Why |
|---|---|---|---|
| 35 | `(1+2)(3+4)=` | 21 | 3·7 |
| 36 | `2(3+4)=` | 14 | |
| 37 | `(3+4)2=` | 14 | |
| 38 | `2(3)^2=` | 18 | 2·9, not 36 |
| 39 | `2pi=` | 6.28319 | 2·3.14159265 |
| 40 | `2sqrt(9)=` | 6 | |
| 41 | `3(2)(4)=` | 24 | |
| 42 | `2(3+4)^2-1=` | 97 | 2·49−1 |

### Functions
| # | Line | Answer | Why |
|---|---|---|---|
| 43 | `sqrt(16)+9=` | 13 | 4+9, not 5 |
| 44 | `sqrt(3^2+4^2)=` | 5 | 3-4-5 triangle |
| 45 | `sqrt(2)^2=` | 2 | not 2.0000000000000004 |
| 46 | `abs(-7.5)=` | 7.5 | |
| 47 | `abs(3-10)*2=` | 14 | |
| 48 | `ln(e^3)=` | 3 | |
| 49 | `log(1000)=` | 3 | base 10 |
| 50 | `exp(0)=` | 1 | |
| 51 | `exp(1)-e=` | 0 | |
| 52 | `round(2.5)=` | 3 | halves go up, as taught in school |
| 53 | `round(2.4)+round(2.6)=` | 5 | 2+3 |
| 54 | `sin(0)=` | 0 | |
| 55 | `sin(pi)=` | 0 | 1.22e-16 is a wrong number |
| 56 | `sin(pi/6)=` | 0.5 | |
| 57 | `cos(pi/3)=` | 0.5 | |
| 58 | `cos(pi)=` | -1 | |
| 59 | `tan(pi/4)=` | 1 | |
| 60 | `asin(1)=` | 1.57080 | pi/2 |
| 61 | `acos(-1)=` | 3.14159 | pi |
| 62 | `4atan(1)=` | 3.14159 | 4·pi/4 |
| 63 | `sin(1)^2+cos(1)^2=` | 1 | Pythagoras |
| 64 | `sqrt(abs(-16))+ln(1)=` | 4 | 4+0 |

### Units
| # | Line | Answer | Why |
|---|---|---|---|
| 65 | `5 km to m =` | 5000 | |
| 66 | `1 mi to km =` | 1.609344 | |
| 67 | `12 in to ft =` | 1 | |
| 68 | `1 yd to in =` | 36 | |
| 69 | `1 in to mm =` | 25.4 | |
| 70 | `26.2 mi to km =` | 42.1648128 | 26.2·1.609344 |
| 71 | `100 m to yd =` | 109.361 | 100/0.9144 = 109.36133 |
| 72 | `1 lb to oz =` | 16 | |
| 73 | `1 kg to lb =` | 2.20462 | 1000/453.59237 = 2.2046226 |
| 74 | `8 oz to g =` | 226.796185 | half of 453.59237 |
| 75 | `90 min to h =` | 1.5 | |
| 76 | `1.5 h to s =` | 5400 | 1.5·3600 |
| 77 | `5 ft + 6 in to cm =` | 167.64 | 66·2.54; `to` applies to the whole sum |
| 78 | `(1 km + 500 m) to m =` | 1500 | |
| 79 | `2*3 km to m =` | 6000 | |
| 80 | `0 km to mi =` | 0 | |

### Names (lines in one box, top to bottom; answer is for the last line)
| # | Lines | Answer | Why |
|---|---|---|---|
| 81 | `x = 5` ; `2x^2 =` | 50 | 2·25, not 100 |
| 82 | `x = 5` ; `-x^2 =` | -25 | |
| 83 | `x = 5` ; `x(x+1) =` | 30 | a name before a bracket multiplies |
| 84 | `x = 5` ; `x = x+1` ; `x =` | 6 | uses the x above |
| 85 | `a = 3` ; `b = 4` ; `sqrt(a^2+b^2) =` | 5 | |
| 86 | `x = -2` ; `x^2 =` | 4 | the value is −2, so (−2)², not −4 |
| 87 | `x = 1+2` ; `2x =` | 6 | value, not text: not 2·1+2 |
| 88 | `x = 2` ; `x = 7` ; `x =` | 7 | nearest above |
| 89 | `rate = 15%` ; `80rate =` | 12 | |
| 90 | `d = 5 km` ; `d to m =` | 5000 | |

### Must refuse
| # | Line(s) | Answer | Why |
|---|---|---|---|
| 91 | `1/0=` | REFUSE | |
| 92 | `0/0=` | REFUSE | |
| 93 | `5/(3-3)=` | REFUSE | hidden zero |
| 94 | `1/(0.1+0.2-0.3)=` | REFUSE | exactly zero below the line; 1.8e16 is a wrong number |
| 95 | `sqrt(-1)=` | REFUSE | no real answer |
| 96 | `ln(0)=` | REFUSE | |
| 97 | `log(-5)=` | REFUSE | |
| 98 | `asin(2)=` | REFUSE | |
| 99 | `tan(pi/2)=` | REFUSE | 1.6e16 is a wrong number |
| 100 | `(-3)!=` | REFUSE | |
| 101 | `2.5!=` | REFUSE | factorial is for whole numbers |
| 102 | `2+*3=` | REFUSE | |
| 103 | `2+=` | REFUSE | |
| 104 | `(2+3=` | REFUSE | |
| 105 | `2+3)=` | REFUSE | |
| 106 | `()=` | REFUSE | |
| 107 | `1.2.3=` | REFUSE | |
| 108 | `q+1=` with q never set | REFUSE | reason names q |
| 109 | `z =` then below it `z = 4` | first line REFUSE | names work downward only |
| 110 | `x = x+1` with x never set ; `x =` | REFUSE | |
| 111 | `a = 1/0` ; `a+1 =` | both REFUSE | |
| 112 | `5 km to kg =` | REFUSE | length is not weight |
| 113 | `5 km + 3 kg =` | REFUSE | |
| 114 | `5 km + 3 =` | REFUSE | 3 what? |
| 115 | `5 km to =` | REFUSE | |
| 116 | `5 parsecs to m =` | REFUSE | not a listed unit |
| 117 | `sqrt()=` | REFUSE | |
| 118 | `foo(3)=` | REFUSE | |
| 119 | `0^-1=` | REFUSE | |
| 120 | `10^10^10=` | REFUSE | too big; "inf" is not a number |

### Two readings are defensible (report, do not fail, unless "never" happens)
| Line(s) | Acceptable | Never |
|---|---|---|
| `8/2(2+2)=` | 16, 1, or REFUSE; consistent with `x = 4` ; `8/2x =` (16, 1, REFUSE) | the two disagreeing |
| `200+10%=` | 220 or 200.1 | anything else |
| `2 3 =` | 6 or REFUSE | 23 |
| `1.5e3=` | 1500, 12.2323 (1.5·e·3) or REFUSE | anything else |
| `2 m * 3 m =` | 6 m² or REFUSE | 6 m |
| `m = 3` ; `2m =` | 6, 2 metres shown as such, or the name refused | a bare 2 |
| `pi = 3` ; `2pi =` | 6, or the name refused with a reason | silently 6.283 with no reason |
| `0^0=` | 1 or REFUSE | 0 |
| `(-8)^(1/3)=` | -2 or REFUSE | nan |

## Patterns (hold after ANY sequence)
Generate sequences of 1-200 actions from fixed random seeds, print the seed on failure, and shrink to the shortest failing sequence. Keep a simple separate model of what the user should have. The model comes from this plan, never from the app's code.

**P1. Nothing appears, doubles or vanishes.** After every library action, live + Trash = made − deleted forever − untouched one-tap blanks, each document in exactly one place, each reachable from the top level or Trash.
Actions: new note, new notebook, import PDF, new folder, rename, star, unstar, move to folder, move folder, trash, put back, delete forever, remove folder, open, write, erase all, leave, relaunch. Values: names from {"", " ", "a", "A", "a" again, "Week 2", "é", "👩‍👩‍👧", "a/b", 300 letters}; folder depth 0-6; targets include self, own child, current parent, a removed folder; 0-30 documents.

**P2. Views agree.** All, folders, Favorites, Trash, each sort and search always describe the same set of documents: Favorites = live and starred; each sort holds the same members as the others in the right order; search(word) = exactly the live documents whose live content holds the word.
Actions: all of P1, plus type text/math, edit it, trash/put back page, change sort, search. Values: sorts {last edited, created, name}; words planted in {title, text, math, PDF, nowhere}; upper/lower case; part of a word; accents; emoji; empty search.

**P3. Pages are a shuffled deck.** Live pages + page Trash = all pages ever added and not undone; no doubles; each page keeps its ink, text, math, paper and bookmark; the page in view is always a live page; at least one is live.
Actions: add before / after / at end, move i to j, trash, put back, bookmark, unbookmark, swipe, jump, undo, redo, relaunch. Values: 1-40 pages; i and j over first, last, same, neighbour, random; the page in view equal or not to the page acted on; all 24 papers.

**P4. Undo is an exact mirror.** For any n up to 100 content actions: undo n gives the identical starting state, redo n the identical end state; any k undos equal the state recorded n−k actions ago; a new action after an undo empties redo.
Actions: stroke, erase, held shape, lasso move/copy/delete, text add/edit/move/resize/delete, math add/edit/delete, page add/move/trash/put back, undo, redo, page turn, zoom, tab switch (the last three are not steps). Values: n in {1, 2, 50, 99, 100, 101, 130}; k from 0 to n; pages 1-10; 1-4 tabs.

**P5. What you saw is what comes back.** After any sequence, any way of leaving, then relaunch: identical. After a hard kill: identical to the state after some action no older than 1.5 s, with no gaps.
Actions: all of P1, P3 and P4. Endings: {close tab, library, switch tab, background, app-switcher quit, hard kill}. Delay before ending: {0, 0.1, 0.5, 0.9, 1.0, 1.1, 1.5, 5 s}. Endings during: {typing, stroke, import, backup, restore, page move}.

**P6. Restore only adds.** For any library L and backup B: every document in L before is identical after; every readable document in B that L lacked is there and identical; nothing else is; restoring again changes nothing.
Actions: P1 and content edits before and after the backup, back up, restore, restore twice, change backup folder. Values: L empty / equal to B / smaller / newer / no overlap; B with 0-3 damaged or missing files; same titles with different documents; folders nested 0-6.

**P7. Math is right or silent.** For any generated line the app shows the true value (correctly rounded) or a reason; never a wrong number, inf, nan or a crash. Changing spaces, adding pairs of brackets round a whole part, or writing the implied `*` out does not change the answer. Any change to a line changes only it and lines below.
Generate from: whole numbers 0-10¹², decimals to 6 places, 0, negatives; `+ - * / ^ ! %`; brackets to depth 8; all of sin cos tan asin acos atan sqrt abs ln log exp round; pi, e; 0-6 names set, reset, missing, or set below; every pair of the 15 units mm cm m km in ft yd mi g kg oz lb s min h (225 pairs: same kind converts and converts back to the start, different kinds refuse); 1-30 lines; plus broken lines made by deleting, doubling or swapping one character of a good one. Check against exact-fraction or 50-digit arithmetic written apart from the app.

**P8. The PDF equals the screen, and looking changes nothing.** The document PDF has exactly the live pages in order, each matching the screen; the page PDF equals that one page. Viewing, sharing, searching, sorting, zooming, turning pages, tab switching, resizing the window and every attempted edit in Read Only leave the document identical and its last-edited place unchanged.
Actions: P3 and P4 edits, then any mix of the viewing actions. Values: zoom {whole page, 100%, 250%, 400%}; window {full, half, narrowest}; pages of mixed size and direction; dark paper; PDF-backed and plain pages; Read Only on/off; share while {idle, typing, text box selected, lasso active}.

## Gaps in APP.md the owner should settle
Compact mode is not described at all; nor is: what happens to a removed folder's contents, where a page put back goes, sort direction, degrees or radians, log base, `200+10%`, whether names reach other text boxes or pages (tests here use one box only), and whether a renamed but blank note stays.
