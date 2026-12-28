# Black-box test plan: writing

Source: `APP.md` only. No source code or existing test was read. **Expected results are frozen.** If the app disagrees, the app has a bug or the promise in `APP.md` must be changed by its owner; the test is not edited to match the code.

## Conventions

- **Page state** = every stroke (tool, pen type, color, width, points, order), shape, text box and math line on a page, plus the page's paper, position, bookmark and trash state. "Same" means equal in all of these, not just similar on screen. Coordinates may differ by at most 0.5 pt after a save and reopen; counts, tools, colors, widths and order may not differ at all.
- **Ink fixture F**: on one page, separate non-touching strokes P (pen, red, thick), C (pencil, grey, thin), H (highlighter, yellow, medium), plus text box T ("alpha").
- **Reopen** = close the tab, return to the library, open again. **Kill** = force-quit, then launch and open again.
- **Pencil input** may be injected in a test. A finger is not a substitute for Pencil input unless "fingers draw" is on.
- **[PENCIL]** = only a real Pencil on a real iPad can prove it. **[PENCIL+]** = logic is testable without one, but final feel or hardware delivery needs one.
- **[READING]** = `APP.md` does not settle a detail; the reading used here is stated and frozen. These are listed at the end for the owner.
- Undo means undo by button; two-finger tap is covered in W25 and must do the same thing.

## Test cases

### Tools, colors, modes

**W01. Pen > eraser > pen keeps my pen**
Steps: choose fountain pen, red, thickest. Draw A. Choose eraser, erase nothing. Choose pen. Draw B.
Expected: B is fountain, red, thickest, identical in style to A. No setting was touched by the eraser.
Promise: every tool remembers its own width and color.

**W02. Three tools do not leak into each other**
Steps: set pen red/thick, pencil blue/thin, highlighter green/medium. Draw one stroke each in the order pen, highlighter, pencil, pen, pencil, highlighter without opening settings again.
Expected: six strokes; each pair from the same tool has identical color and width; the three pairs are red/thick, green/medium, blue/thin.
Promise: every tool remembers its own width and color.

**W03. Tool memory survives leaving, another document and a kill**
Steps: set up as W02. Open a second document in a new tab and draw with each tool. Kill. Reopen the first document and draw with each tool.
Expected: all strokes, in both documents and after the kill, have W02's settings. [READING: remembered settings belong to the tool, not the document, and persist across launches.]
Promise: every tool remembers; force-quitting must not lose anything.

**W04. Changing settings never repaints old ink**
Steps: draw A with ball pen, black, thin. Change to crayon, orange, thick. Draw B. Undo B. Redo B.
Expected: A stays ball/black/thin throughout. After redo B is crayon/orange/thick. The changes of setting add no undo steps: exactly one undo removed B.
Promise: pen settings; one undo list for ink, text, math, shapes and pages (settings are not in it).

**W05. All five pen types are really different and survive saving**
Steps: with the same color and width, draw the same curve once each with ball, fountain, brush, crayon, monoline. Reopen, then kill.
Expected: five strokes, each still its own type, in the same order. No two of the five render as identical images.
Promise: pen (ball, fountain, brush, crayon, monoline).

**W06. The twelve-color limit**
Steps: add colors to the pen until 12 exist. Try to add a 13th. Draw with the 1st and the 12th. Check the pencil's colors.
Expected: 12 colors exist and all are usable; the 13th is not added and no existing color is replaced silently; strokes have exactly the selected colors; the pencil's color list is unchanged.
Promise: up to 12 colors each.

**W07. Removing the color I am using**
Steps: draw A in color X. Remove X from the pen's colors while it is selected. Draw B. Reopen.
Expected: A is still X. B is drawn, visible, in a color that is in the remaining list and shown as selected. No crash.
Promise: colors per tool; never losing ink.

**W08. Pencil double-tap goes there and back** [PENCIL+]
Steps: choose highlighter green/medium. Double-tap. Double-tap. Draw. Then double-tap four more times and draw.
Expected: after an odd number of double-taps the eraser is active; after an even number the highlighter (not the pen) is active, green/medium. Both drawn strokes match.
Promise: double-tapping switches to the eraser and back.

**W09. Double-tap after choosing the eraser by hand** [PENCIL+]
Steps: pencil blue > pick eraser from the toolbar > double-tap > draw. Then pick lasso > double-tap > double-tap.
Expected: first double-tap returns to pencil blue and draws. The second pair goes lasso > eraser > lasso. [READING: "back" means the tool used just before the eraser, however the eraser was reached.]
Promise: switches to the eraser and back.

**W10. Changing tool in the middle of a stroke** [PENCIL+]
Steps: with red pen, put the Pencil down and draw; while it is still down, press eraser in the toolbar with a finger; finish the stroke; lift. Then make a new stroke across it.
Expected: the first stroke is one complete red pen stroke, never cut or turned into erasing. The second contact erases. Undo twice gives an empty page in two steps.
Promise: switching between tools; never losing ink.

### Pencil and fingers

**W11. By default fingers never leave ink**
Steps: fresh install, default settings. With each of pen, pencil, highlighter: one-finger drag vertically, diagonally, and tap, on a zoomed page.
Expected: zero strokes added, zero undo steps added; drags move the page.
Promise: only the Pencil draws and fingers move the page.

**W12. Fingers never erase or scribble by default**
Steps: fixture F. Choose whole-stroke eraser. Drag one finger over P, C, H. Choose pen; rub a finger back and forth over P.
Expected: page state is the same as F; no undo steps added.
Promise: only the Pencil draws and fingers move the page.

**W13. Turning finger drawing on and off mid-document**
Steps: turn on finger drawing; draw A by finger and B by Pencil with the same tool; pinch with two fingers; turn it off; drag one finger.
Expected: A and B both exist with the same tool settings; the pinch only zooms and leaves no dot or stroke; the last drag moves the page and adds nothing. Exactly two undo steps exist.
Promise: a setting lets fingers draw.

**W14. Two-finger undo with finger drawing on**
Steps: finger drawing on. Draw A, B, C by finger. Two-finger tap. Three-finger tap. Two-finger tap twice.
Expected: AB, then ABC, then A. The taps never add a dot, and so never clear the redo list.
Promise: two-finger tap undoes, three-finger tap redoes; fingers draw.

**W15. Resting palm while writing** [PENCIL]
Steps: rest the palm on the page, write a full paragraph, lift and re-rest the palm several times, both hands in turn, finger drawing off.
Expected: only Pencil strokes; the page does not move, zoom, turn or undo during writing.
Promise: only the Pencil draws.

**W16. Pressure, tilt, latency and lost first points** [PENCIL]
Steps: write fast small letters, dots, and light-to-hard strokes with every pen type; dot 20 i's quickly; tilt the pencil tool.
Expected: every dot and letter is present (20 of 20); no missing starts or ends; ink follows the tip without a visible gap at normal writing speed; pressure-sensitive types vary, monoline keeps a constant width.
Promise: Apple Pencil; the five pen types; never losing ink.

### Erasers

**W17. Precise eraser splits, whole-stroke eraser removes**
Steps: draw a long horizontal line L. Precise eraser: cross its middle once. Undo. Whole-stroke eraser: cross the middle once.
Expected: precise leaves two visible pieces with a gap at the crossing, each with L's tool, color and width. Undo restores exactly L (one stroke). Whole-stroke removes all of L.
Promise: eraser: precise or whole stroke.

**W18. Eraser filter, all eight combinations**
Steps: for each on/off combination of pen, pencil, highlighter and each eraser type (16 runs), start from F and sweep one eraser drag over P, C, H and T.
Expected: exactly the enabled kinds are affected (whole stroke: removed; precise: cut); disabled kinds are the same as before; T is never erased. With all three off nothing changes and no undo step is added.
Promise: you can choose which of pen, pencil and highlighter it may erase.

**W19. Erasing only highlight under writing**
Steps: write a pen word, highlight straight across it, set the eraser to highlighter only, whole stroke, and sweep over the word. Undo, redo, reopen.
Expected: highlight gone, pen word unchanged point for point; undo brings back the highlight in its original layer order; redo removes it; after reopening it is still removed.
Promise: eraser filter; undo; saving.

**W20. One eraser drag is one undo step**
Steps: draw 10 separate strokes. In one eraser drag without lifting, cross all 10. Undo once. Redo once. Undo eleven times.
Expected: 0 strokes; then all 10 in original order; then 0; then after the first of eleven undos 10, and one fewer for each until empty.
Promise: one list in the exact order things happened. [READING: one contact, from touch down to lift, is one thing that happened.]

**W21. Erasing nothing costs nothing**
Steps: draw A, B. Undo B. Drag the eraser over blank paper. Redo.
Expected: B returns. The empty erase added no undo step and did not clear redo.
Promise: undo is a list of things that happened.

### Lasso

**W22. Lasso move, copy, delete across mixed content**
Steps: F with a circle shape S. Lasso P, H, S and T, but not C. Move by (100, 50). Copy and paste. Delete the pasted copy. Undo four times (or until F, counting).
Expected: after the move the four items shift by exactly (100, 50) relative to F, keep style and relative order, and C stays put. Paste adds four equal items and does not change the originals. Delete removes only those four. Undo reverses delete, paste, move, in that order: three undos give F, copying itself adds no step.
Promise: lasso picks ink or objects to move, copy or delete; undo order. [READING: one lasso may hold ink and objects together. If the product means ink OR objects, run the case once for ink and once for objects, with the same results.]

**W23. Lasso while zoomed and moved off the edge**
Steps: at 400%, lasso a small stroke; move it by a known on-screen distance; go to whole-page zoom; then lasso and drag it partly past the page edge; reopen.
Expected: the first move in page units = screen distance / zoom, within 1 pt. After the edge drag the stroke still exists, can be selected again, and undo returns it exactly. Nothing is destroyed for being out of view.
Promise: lasso move; zoom to 400%; never losing ink.

**W24. A live selection when something else happens**
Steps: lasso and move P, and without deselecting, do each in a separate run: switch to pen and draw; turn the page and return; undo; rotate; kill.
Expected: P exists exactly once in every run, never zero or twice. It is at the moved position in all runs but undo, where it is at its original position. The new pen stroke is drawn as ink and does not drag the selection.
Promise: lasso; undo; leaving or force-quitting must not lose anything.

### Undo and redo

**W25. One order across ink, text, math, shapes and pages**
Steps: (1) pen stroke, (2) text box "alpha", (3) math line `2+3=`, (4) held circle, (5) add a page after, (6) pencil stroke on the new page, (7) return to page 1 and erase the stroke of (1). Undo all, checking after each, then redo all, checking after each.
Expected: undo takes away exactly 7, 6, 5, 4, 3, 2, 1 in that order, whichever page is showing; redo restores 1 to 7. Each checkpoint equals the state recorded on the way in, including the answer 5 beside the math line. Typing one text box may take several steps, but they must all lie between (1) and (3). Repeat using two- and three-finger taps: identical results.
Promise: one list for ink, text, math, shapes and pages, in the exact order things happened; taps.

**W26. Exactly one hundred steps**
Steps: draw 101 separate numbered strokes. Undo 101 times. Redo 101 times.
Expected: after 100 undos only stroke 1 remains; the 101st does nothing. Redo restores all 101 in order; the extra redo does nothing. No crash.
Promise: 100 steps.

**W27. A new action after undo drops the old future**
Steps: draw A, B, C. Undo twice. Type a text box. Try redo. Undo until empty, redo until full.
Expected: redo does nothing after the text; B and C never return; full state is A plus the text box.
Promise: one list in the exact order things happened.

**W28. Undoing a page change with ink on it**
Steps: 3 pages with ink; on page 2 draw X; put page 2 in the trash; reorder so page 3 comes first; undo; undo; undo; redo three times.
Expected: undo 1 restores the order; undo 2 returns page 2 between 1 and 3 with X; undo 3 removes X. Redo repeats them. All three pages' ink is unchanged at the end, and the trashed page is still in the trash with X.
Promise: one list including pages; pages trashed and put back.

**W29. Undo while writing fast**
Steps: 50 times without pauses: draw a stroke, undo at once, redo at once, draw another. Repeat with undo pressed while a stroke is still in progress.
Expected: 100 strokes in drawn order in the first part, no duplicates, none missing. In the second part each result is a clean one: the in-progress stroke is either complete or absent, never partly there, and never appears after it was undone unless redo is used.
Promise: undo order; never losing ink.

**W30. Undo has no reach into another document**
Steps: open documents A and B in tabs. Draw a1 in A, b1 in B, a2 in A. In B, undo twice. Go to A, undo once.
Expected: B loses b1, its second undo does nothing; A still has a1 and a2 until its own undo removes a2. [READING: one list per open document.]
Promise: tabs; one undo list.

### Shapes and scribble

**W31. Draw and hold makes four clean shapes**
Steps: hand-draw a wobbly circle, box, triangle and line; hold still at the end of each. Draw the same four without holding.
Expected: held ones become a circle, a box with four straight sides, a triangle with three straight sides, and one straight line, each at the drawn place and size (bounding box within 10%), in the current tool's color and width. The four that were not held stay exactly as drawn.
Promise: draw and hold still becomes a clean shape. Hold feel: [PENCIL+].

**W32. A shape is undone in order**
Steps: draw stroke A, a held circle S, stroke B. Undo B. Undo again (and once more if the raw stroke shows). Redo to the end. Reopen.
Expected: undo never touches A before S is gone. S goes in one step, or in two with only its original hand-drawn stroke in between; no other state is allowed. Redo ends with A, clean S, B, in that order, still so after reopening.
Promise: shapes in the undo list; exact order. [READING: both one-step and two-step undo are accepted.]

**W33. Holding on something that is not a shape**
Steps: write "S", a spiral and a signature, holding still at the end of each. Also pause for a second in the middle of a word and go on.
Expected: no ink disappears. The word stays one continuous stroke as drawn. If an end-held scrawl is changed at all, one undo path (as W32) gets the original back exactly.
Promise: only circle, box, triangle, line; never losing ink.

**W34. Scribble erases what is under it and nothing else**
Steps: write three words far enough apart. Scribble hard over the middle one. Undo. Redo.
Expected: the middle word is gone and the scribble itself is not left behind; the outer words are the same. One undo restores the middle word exactly with no scribble on the page; redo removes it again.
Promise: scribbling over ink erases it; undo.

**W35. Scribble-like writing on blank paper is ink**
Steps: on blank paper draw a zigzag, "mmmm", "wwww" and shading. Then hatch shading inside a held box without touching its outline.
Expected: everything drawn stays, with the same tool settings. The box is unchanged.
Promise: scribble erases ink *under it*; never losing ink.

**W36. Scribble against the eraser filter and other content**
Steps: F, with the eraser allowed to erase pencil only. With the pen, scribble over P; then over T (text box).
Expected: P is erased, since the filter belongs to the eraser, not to scribble. T is not erased and its text is unchanged. [READING: "scribbling over ink" is neither limited by the eraser setting nor applied to text.]
Promise: scribble erases ink; eraser filter.

### Zoom, page turning, rotation

**W37. Ink lands under the tip at every zoom**
Steps: at whole page, 100%, 237% and 400%, scrolled to each corner, draw a small cross on a printed grid intersection. View at whole page. Reopen.
Expected: every cross is centered on its intersection within 1 pt in page units, at every zoom. Zooming changes no page state and adds no undo step. Pinching beyond the ends settles at whole page and at 400% of the width, never outside them.
Promise: zoom from the whole page to 400%. Tip accuracy: [PENCIL+].

**W38. Page turn right after writing**
Steps: write a stroke on page 1 and swipe to page 2 within 100 ms of lifting; write; swipe back within 100 ms; repeat 20 times. Then swipe while a Pencil stroke is still in progress.
Expected: page 1 has exactly its strokes and page 2 its own, none lost, none on the wrong page. The in-progress stroke is whole and on the page where it began. Swipes add no undo steps.
Promise: swiping turns the page; must not lose anything.

**W39. Swiping when zoomed, and at the first and last page**
Steps: 3 pages. At 300% drag sideways inside page 2. At whole page swipe back from page 1 and forward from page 3. Swipe with pen, eraser and lasso active.
Expected: the drag inside the page moves the view and leaves page 2 showing while there is more page in that direction. At the ends the same page stays showing, with no crash and no blank view. The number of pages is still 3 and the active tool is unchanged. [READING: swiping past the last page does not create a page.] **Owner's decision, 28 December 2026** (asked to follow what Goodnotes and Notability do): this reading no longer holds when the last page has something on it. Then one page with the same paper is added, as one undo step, and the app says so. An empty last page still adds nothing.
Promise: swiping sideways turns the page; fingers move the page; one page at a time.

**W40. Rotate during everything**
Steps: at 250% with a red highlighter chosen and one undone stroke, rotate through all four orientations. Repeat with a lasso selection, with an open text box, and in the middle of a stroke.
Expected: page state unchanged; the same page shows; tool, color and width unchanged; redo still restores the stroke. The next stroke lands under the tip in every orientation. The in-progress stroke is either kept whole or kept up to the moment of rotation, never lost entirely.
Promise: tools remember; undo; never losing ink.

### Read-only

**W41. Read Only stops every way of editing**
Steps: F plus shape S, with something to undo and something to redo. Turn on Read Only. Try: Pencil and finger drawing with each tool, both erasers, scribble, draw-and-hold, lasso move/copy-paste/delete, text and math edits, page add/reorder/trash, paper change, undo and redo by button and by taps, double-tap then draw. Zoom and turn pages.
Expected: page state and page list are the same as before; zoom and page turning work. Turn Read Only off: undo and redo still have what they had, and the previous tool with its color writes at once.
Promise: Read Only stops all editing.

**W42. Read Only switched on in the middle**
Steps: start a stroke; turn on Read Only before lifting; lift; kill; reopen. Separately, turn it on 50 ms after lifting and kill after one second.
Expected: a stroke completed before the switch is saved in full. The one in progress is entirely present or entirely absent, the same before and after the kill. No drawing is accepted after the switch.
Promise: Read Only stops all editing; never losing ink.

### Never losing ink

**W43. Kill one second after the last stroke**
Steps: draw 30 strokes over 3 pages; draw the last one, wait 1.5 s, kill. Repeat 20 times. Repeat with the last action being an erase, a lasso move, an undo and a shape.
Expected: 20 of 20 runs reopen with exactly the last state, including the removal in the erase and undo runs (nothing comes back from the dead).
Promise: saves by itself within about a second; force-quitting must not lose anything.

**W44. Leave in the same instant as lifting**
Steps: lift the Pencil and within 50 ms do one of: close tab, go to library, switch tab, open another document, go to the home screen, lock the iPad, kill. 20 runs each. Also close the tab with the Pencil still down.
Expected: the last completed stroke is there in every run of every exit. For Pencil still down, the ink drawn up to then is kept. Documents never receive each other's strokes.
Promise: leaving, closing or force-quitting must not lose anything. (APP.md's "about a second" is accepted as a limit for kill only; a kill within 1 s may lose at most the final stroke and nothing earlier.)

**W45. A single dot saves a quick note**
Steps: New; draw one tiny dot; leave. New; draw a stroke, undo it; leave. New; draw a stroke, erase it; undo the erase; leave.
Expected: the first and third notes exist with their ink. The second has nothing written on it and disappears; no other document is affected.
Promise: a one-tap note that nothing was written on disappears; never losing ink. [READING: a note whose only stroke was undone counts as nothing written.]

## Patterns (must hold for ANY sequence)

**Shared generator.** Length 1 to 150 actions, random seed logged, failing sequences shrunk to the shortest one. Documents of 1 to 5 pages. Actions and values:

| Action | Values |
|---|---|
| Choose tool | pen, pencil, highlighter, eraser, lasso, text, math |
| Pen type | ball, fountain, brush, crayon, monoline |
| Width | each of the 3 |
| Color | each of 1 to 12 slots; add; remove; change (incl. pure black, white, paper color) |
| Draw | dot, 2 points, line, curve, zigzag, letter-like, 5,000 points; inside, on the edge, crossing the edge; repeated identical points |
| Draw and hold | circle, box, triangle, line, non-shape; sizes 5 pt to full page |
| Scribble | over nothing, one, many, mixed kinds, text |
| Erase | precise or whole; each of 8 filters; path over nothing, one, many |
| Lasso | none, one, many, all; then move (0, tiny, large, past the edge), copy-paste (same or other page), delete, deselect |
| Text and math | add, type ("", "a", emoji, 2,000 characters, `2+3=`, `1/0=`), move, resize, delete |
| Page | add before/after/end, reorder any to any, bookmark, trash, put back, change paper (6) and color (4) |
| Undo, redo | 1 to 120 times; button or tap |
| View | zoom whole page, 100, 237, 400%; pan; swipe left/right; 4 orientations |
| Mode | double-tap; finger drawing on/off; Read Only on/off |
| Input | Pencil or finger |
| Life cycle | reopen, switch tab, background, kill after 1.5 s; pause 0, 50, 500, 1,500 ms between actions |

**X1. All the way back, all the way forward.** After any sequence with n steps (n <= 100), undo n times gives the exact starting document; redo n times gives the exact final one. Every state on the way back equals the one recorded on the way in.

**X2. Undo then redo is nothing.** At any point where undo is possible, undo followed by redo leaves the document the same. The same holds for redo followed by undo.

**X3. Compared with a simple model.** A plain list model (strokes, objects, pages, undo list of 100, tool settings) runs the same sequence. After every action the app and the model agree on the number, order and kind of items on each page, page order, whether undo/redo are possible, and the active tool with its color and width.

**X4. Looking is not editing.** Any sequence made only of tool choice, settings, zoom, pan, swipe, rotation, double-tap, deselect and finger drags (finger drawing off) leaves the document the same, adds no undo step and does not clear redo.

**X5. Saved is what you saw.** After any sequence, reopen and kill (after 1.5 s) both give the same document as before leaving. Doing it twice gives the same as once.

**X6. Ink never vanishes by itself.** Every completed stroke is on its page, or was removed by an eraser, scribble, lasso delete, conversion to a shape, page trash or undo that appears in the sequence. An action on one page never changes ink on another, nor in another document (a paste onto another page only adds there).

**X7. Tool memory.** Each new stroke has exactly the pen type, color and width last set for that tool, whatever happened in between, including erasers, double-taps, undo, Read Only, rotation, reopen and kill. If the color was removed, W07 applies.

**X8. Read Only is a wall.** Insert Read Only on at a random place in any sequence: from there until it is turned off, the document does not change whatever the actions are, and undo/redo afterwards work as if those actions had never been tried.

## What only a real Pencil can prove

- Entirely: W15 (palm rejection), W16 (pressure, tilt, latency, dropped first points).
- Final confirmation after an automated pass: W08, W09 (the hardware double-tap arrives, and respects the iPad's own Pencil setting), W10 (finger and Pencil at once), W31 (how long "hold still" feels with natural hand tremor), W37 (tip accuracy at the glass, at the edges).
- An injected or simulated touch passing these is reported as "logic passed", never as "Pencil works".

## Readings for the owner to confirm

`APP.md` is silent on these; the frozen reading is in the case named: tool settings shared by all documents (W03), "back" after choosing the eraser by hand (W09), one contact = one step (W20), mixed ink and objects in one lasso (W22), undo list per document (W30), one- or two-step undo of a shape (W32), scribble ignores the eraser filter and spares text (W36), no page created by swiping past the end (W39), written-then-undone note counts as blank (W45). If the owner decides otherwise, `APP.md` changes first and then this plan; the code's behavior alone is not a reason.
