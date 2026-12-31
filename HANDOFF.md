# Handoff

## Crash fix, 2026-12-30: branch `claude/crash-fix`, on top of `claude/build-17`

**Continue here. Installed as build 18 over Wi-Fi on 2026-12-31**, 141 files of notes identical before and after; 361 core tests passed. This branch contains every other branch, on GitHub and on the Mac.

Build 14 crashed twice on the iPad on 2026-12-29 (7:48 and 8:43 PM EST). Both times, while tidying in the background, the system copied the picture `PKDrawing.image(from:scale:)` had made and wrote to address 0. Why it had no memory to write to is not known, and it could not be made to happen in the simulator (320 pictures, 8 at a time). Builds 16 and 17 have the same code.

- Everything that runs by itself now draws ink with `InkShapes` and never asks PencilKit for a picture: tidying, spelling, search, handwriting to text, page thumbnails, Ask AI pictures, free space, PDFs in the notes folder. A pencil has no grain in those; exported PDFs keep it.
- Still PencilKit's picture, only after a tap: a pencil in an exported PDF, moving ink with the lasso, playing back sound over a highlighter.
- `InkPicturePatterns/testNothingInTheBackgroundAsksPencilKitForAPicture` counts the calls. It fails on build 17 and passes here.
- **Reading:** 744 made-up words, misread: 154 from PencilKit's picture, 169 from the shapes, 148 with lines 0.3 wider (used now).
- **Two tests that passed on build 17 fail, each on what single words are read as:** `PDFExportPatterns/testHandwritingInThePDFCanBeSearched` ("garden" is read "yarden") and `SpellingPatterns/testMisspelledWordsAreFoundAndWrittenAgain` (3 good words marked, 2 allowed; 11 of 15 mistakes found, as in build 17). Which words are misread changes with the smallest change of the drawing. Their expectations were left alone.
- **Strokes before a crash:** a save starts 0.4 s after a stroke and at the latest 1 s after the first change, and waits up to 2 s more for a stroke that is being drawn. Tidying starts after 0.9 s, so what set it off is normally saved. Only strokes made while it was still reading, about the last 1 to 3 seconds, could be lost. Read from the code, not tested.

## Build 17 is on the iPad, 2026-12-30: branch `claude/build-17`

Build 16 plus the ruled lines fix (a26a3e3). Installed over Wi-Fi, 141 files of notes identical before and after. 361 core tests, the four `VideoTests`, both `PictureTests` ways and `testZoomAndRotationKeepInkInPlace` pass. Page turning times are within the noise of build 16. The ruled lines gap described under build 16 is fixed; the keyboard button question there is still open.

## Build 16 is on the iPad, 2026-12-30, 5:55 AM EST: branch `claude/build-16`

Videos above notes, hiding bars, the pinch fix, the question box and the curved Pencil menu together. Installed over the old app (`private.notes.ipad.28N3GP9MWX`), 141 files of notes identical before and after. Signing ends 2027-01-05, 3:29 PM EST. `devicectl` also reaches the iPad over Wi-Fi.

- Pass on the 13-inch simulator, iPadOS 26: both `VideoTests` for opening and bars, `PictureTests` both ways, all of `LassoPatterns`, `testTwoFingerTapUndoes`, `testPinchAndTapsLeaveNoInk`, `testSmallPinchIsNotUndo`. 358 core tests passed before the Pencil menu came in; after it only the `TipArc` and `Ask` ones were run. The video and picture tests were run before the menu came in.
- **`AskTests/testKeyboardAndPages` fails** at "The button brings it too". After Hide Keyboard the box keeps the cursor and the simulator keeps only the small bar, as with a hardware keyboard. Waiting 0.3 s between giving up and taking the cursor did not help there, nor did changing `inputView`. The rest of the test passes without that step. Whether the button works on the iPad after the Pencil is not known yet.
- **Ruled lines:** in build 16 a patch without lines still shows for a moment right after a video opens (picture `video-1-above`). **Fixed after build 16 on `claude/project-thread-srkgnt`, written in the cloud and not compiled:** the lines were only in a tiled layer, which draws its parts later and drops them when the views around it move. The earlier fix emptied it once more after 0.35 s, so it added a gap of its own. Now `PaperView` has the whole paper as one picture under the tiles, drawn before the page shows and shared by pages with the same paper, and that earlier fix is gone. `VideoTests.expectLinesAllAlong` looks again and again for two seconds, starting about 0.3 s after the change (sooner, the page still slides). To run: `VideoTests`, `PictureTests`, `testZoomAndRotationKeepInkInPlace`, and compare the page turning times of `SpeedTests`.
- Not seen yet: build 16 opening on the iPad, a real squeeze or double tap.

## Question box in Ask AI, 2026-12-29, night (written in the cloud; built and tested on the Mac, see above)

Asked for because the keyboard did not come up in ChatGPT's own box on the iPad. Likely an iPadOS fault after the Pencil has touched a website's text field (developer.apple.com/forums/thread/848865), not proven, and an app cannot fix it there. So the app has its own box, `WritingBox`, with a button that turns handwriting off for it and starts it again with the full keyboard. The same box is in the circled question and in the button editor.

- `AskAI.draft`, `pages`, `askDraft()`, `AskPages` (core, tested). Several pages go as several pictures, because one tall one is made too small to read.
- The script for ChatGPT takes any number of pictures, or none, and stops before Send if there is no question. It ran right on imitation pages, not on the real website with several pictures.
- `UITests/AskTests` needs a simulator with no hardware keyboard connected. Run `PictureTests` too.
- Only a real iPad can show: whether the keyboard button works after the Pencil, handwriting in the box, the palm, and pasting several pictures into Claude and Gemini.

## Curved tools at the Pencil tip, 2026-12-30: branch `claude/project-thread-799pcz`

Built on `claude/project-thread-srkgnt` (bc53975), apart from the question box. Written in the cloud, built and tested on the Mac, see above. The geometry (`TipArc`) has core tests that pass.

- A squeeze opens a curved row beside the tip, like Apple's: More, color, lasso, highlighter, pen, eraser, redo, undo (`TipPalette`). It opens away from the hand, by the way the Pencil leans, and moves in at the edges of the page. A tool or color puts it away; undo and redo leave it open; writing, scrolling, a finger tap beside it or another squeeze close it. The chosen pen again, or More, shows the earlier card with every pen, thickness and color (`TipMenu`).
- **A double tap now follows the iPad's setting** (Settings > Apple Pencil). Show Color Palette opens the same row. The switching choices still go between eraser and pen, and Off does nothing. `testPencilGestures` expected the eraser for the palette choices too; that was changed because the owner asked for Apple's behavior.
- If the Pencil is too high to say where it is, the row opens where the last stroke ended.
- Apple's own palette comes only with PKToolPicker, which would replace the app's pens, eraser and lasso. So this one is drawn by the app.

**To run on the Mac:** build, `tools/test-app.sh inside -only-testing:SpeedTests/LassoPatterns` (its pictures "tip menu" show the row), and the screen tests `testTwoFingerTapUndoes` and `testPinchAndTapsLeaveNoInk`, because an overlay on the page changed. Only the real iPad can show the squeeze, the double tap and which side it opens on.

## Mac check of the videos and hiding bars, 2026-12-29, 6:15 PM EST

5060749 builds in Xcode without errors. On the 13-inch simulator (iPadOS 26.5): `testBesideOnItsSide`, `testTwoFingerTapUndoes`, `testZoomAndRotationKeepInkInPlace`, `testPinchAndTapsLeaveNoInk`, `testOneUndoOrderForEverything`, `testUpright`, `testOnItsSide` and both compact mode tests (class `LibraryScreenTests`, not `LibraryTests`) pass. 355 core tests pass, `theNewestLibraryIsSavedLast` 5 of 5 alone. `testRealVideoPlays` passed 5 of 6 times: YouTube accepts the app. Once the video had loaded but was not playing within 20 seconds. Nothing of this is on the iPad.

`testBarsGoAwayWhileWriting` and `testOpensAboveAndEverythingComesBack` fail. The counts of 0 strokes were a slip in the tests (the message was given as the kind of ink) and are fixed. What is left is the app:

1. **A quick small pinch undoes the last stroke. Also in build 14, on the iPad now, because this code has not changed.** Seen on the ordinary layout too: `pinch(1.6)` removes a stroke and does not zoom, `pinch(3)` zooms to about 134% and also removes a stroke, `pinch(8)` is right. Redo brings it back. In `PageView.manyTapped` only `fingers.haveMoved` stops it, and that needs 20 points for one finger. The tap also waits for the pinch of the canvas (`c.pinchGestureRecognizer`), which `PageCanvas` turns off; the one that zooms belongs to the scroll view. To try: compare the distance between the fingers, and do not undo if the zoom changed.
2. **Ruled lines are missing in patches of the page after a video opens or closes,** still 5 seconds later. The ink is there. Not seen with only the chat open. Likely the tiles of `PaperView` are not drawn again after the page area changes size. Not proven.
3. **After Show Toolbar, Ask AI and opening a video, the video's own button still says Hide Toolbar** and looks chosen, while the bars are away. So the first tap does not bring them. `VideoWatch` sets `barsAreShown` around there.

**All three have a fix now, written in the cloud and not yet run:** (1) `FingerWatch` also measures how far the fingers go apart, and a zoom that changed is never a tap; `testSmallPinchIsNotUndo`. (2) `PaperView.surroundingsChanged` draws the tiles once more when the page area has settled. The cause is a guess: the layer does not notice when the views around it move. `VideoTests.expectLines` counts the lines on screen. (3) The button gets its state from the view that draws the bars, and opening a video is one animation and not one within another. In the video tests the pinch that must zoom is now 8 (the size `testPinchAndTapsLeaveNoInk` uses), after a small one that must not undo. The palette showed pen and eraser twice while the bars were away; now it adds only the lasso there, so that test looks for Lasso and Erase.

## Newest, 2026-12-29, evening: branch `claude/project-thread-srkgnt`

Built on `claude/cable-build-14`. Two changes, each in its own commit so that either can be taken out. **Written in the cloud, where only the core can be compiled. See the bottom of this part for what has run.**

**Videos play with the notes** (`App/Notes/Video`, `Sources/NotesCore/Video`). A link to a video, tapped in ChatGPT or in a PDF, opens above the notes, or beside them on its side if one chose that. The chat tucks away and comes back on closing. Other links behave as before.

- **Claude and Gemini show in Safari's view, which does not tell the app what is tapped.** From there: hold the link, Copy, then Paste in the strip. Or, with the video open in there, Share > Play With My Notes. If the YouTube app is installed, Safari's view may open that instead.
- YouTube plays in its own player (IFrame API), with the app's ID as referrer, as YouTube asks. Without it: error 153. If the player refuses a video, YouTube's website shows in the same place. Nothing may lie over the player, so its buttons are in the row below.
- No package was added. YouTubePlayerKit (MIT) wraps the same player, and SplitView (MIT) a divider. Each would have replaced a few dozen lines.
- A video does not open during a recording, because its sound can take the microphone. One that is open is held until the recording ends.

**The purple bars go away while writing** (`AppState.barsAreShown`, `BarsHandle`, `BarsHover`). They go after the first stroke with a pen and come back over the page, which never moves: tap the small handle at the top, or hold the Pencil or pointer near the top edge. Meanwhile lasso, pen and eraser are in the palette. Under a video the button is in the video's row. The row of tabs shows only with two or more notes open. Off under Options > Hide Toolbar While Writing. Most screen tests run with it off (`NOTES_TEST_BARS`).

**The layout around the page changed**, so `testTwoFingerTapUndoes` and `testPinchAndTapsLeaveNoInk` must pass before this goes on the iPad, and `UITests/VideoTests` too, which does the same below a video and without the bars.

## Earlier, 2026-12-29, 3:30 PM EST: branch `claude/cable-build-14`

The code of `claude/project-thread-ma6lvf` (581b398), built and signed on the owner's Mac. No app code was changed. **Installed on the iPad by cable on 2026-12-29 at 3:32 PM EST**, over build 3. All 114 files of the app's library folder were identical before and after.

- **Signed app, only on that Mac:** `/Users/raahil/ipadnotes/ipad-notes-cable/build/Ready-renewed/Notes.app`, build 14.
- **The app on the iPad is `private.notes.ipad.28N3GP9MWX`** (read from the iPad itself), not the project's `private.notes.ipad`. Set that ID before signing. With the plain ID a second, empty app appears.
- **SideStore uses the same ID, so it installs over the cable copy, not beside it.** SideStore's own log on the iPad shows it installed Notes as `private.notes.ipad.28N3GP9MWX` on December 28, 6:59 PM. That corrects the older notes below and in MAC.md. Installing over the cable copy with notes in it has not been tried yet. Copy the notes off first.
- **SideStore (0.7.0, on the iPad) still tracks its old Notes copy of December 28.** Its Refresh only installs a new profile (`RefreshAppOperation.swift`, and seen in its log), so it does not bring the old app back. Re-sign, Activate, Deactivate and Remove can replace or delete the app: do not use them.
- **SideStore file:** `build/Notes-14.ipa` in the same folder, the same program (UUID 1FA8B4E7) as the one on the iPad. It is also in SideStore's folder on the iPad. Not installed yet.
- **The iPad uses WireGuard for SideStore, not LocalDevVPN,** and it works: SideStore connected through it and renewed itself on December 29, 3:37 PM.
- The signing profile ends 2027-01-05, 20:29 UTC (3:29 PM EST). To renew: move the old profile for this ID out of Xcode's `Provisioning Profiles` folder, build with `-allowProvisioningUpdates` and `PRODUCT_BUNDLE_IDENTIFIER` set to this ID, then sign with the new profile. The build itself stopped on a stale profile name, but the new profile had arrived.
- **Notes copies, only on that Mac, never to be pushed:** `/Users/raahil/ipadnotes/ipad-backups/`.

**Checked on the 13-inch simulator, iPadOS 26.5:** 7 writing tests (two-finger undo, pinch, zoom and turning, mixed undo and redo, force quit), the three steps of Choose Folder (pick, update, delete and pick again) and all 10 `FolderPatterns` pass. 349 core tests pass on the Mac. A copy of the iPad's notes of 1:20 AM opens, its ink shows, and opening it changed no file. Not run: the other screen and inside tests, landscape, speed. The iPad has iPadOS 27.2, which was not tested.

**To install:** copy `Library` from the app's data container (`devicectl device copy from --domain-type appDataContainer --domain-identifier private.notes.ipad.28N3GP9MWX`), check it with `tools/check-notes.py`, `devicectl device install app` over the old one, copy again and compare. Never uninstall.

## Earlier, 2026-12-29, 3 PM EST: branch `claude/project-thread-ma6lvf`

Continue here. It is build 13 (`claude/project-thread-juy10f`, abb4f45) with a round-trip simulator and fixes for four bugs it found. **There is no install file with these fixes yet, and nothing here has run on a real iPad.**

**The simulator** ([tools/roundtrip](tools/roundtrip/README.md), run `tools/roundtrip.sh`) plays random note-taking sessions on the real saving code and compares every note after each trip. It needs no Mac. Run it after any change to saving, backups or the notes folder.

**The bugs were all in `LibraryMerge`, which moves notes into and out of a shared notes folder.** They are in build 13 and in the version installed by cable, so do not use Choose Folder in those:

1. A move that was cut off and run again: notes already copied lost their star and folder, and came out of the trash.
2. A folder deleted in the shared folder came back after moving out.
3. A note deleted for good in the shared folder, then put back from the trash in the app, disappeared at the next move in.
4. With a single note, a move cut off while the note was being replaced could never be finished.

**Back Up Now into a new, empty folder** is safe for writing in the cable version. One gap, fixed since build 13: sound of a recording that was cut off by a crash is left out until its note was opened once.

## Earlier, 2026-12-29, 7 AM EST: branch `claude/project-thread-juy10f`

Continue here. It holds everything from `claude/letters-in-math` (fcf45a4), the finished recording and transcripts, and the **Ask AI sidebar**. The spec is [docs/ask-ai-spec.md](docs/ask-ai-spec.md). The whole app was then audited, and it ran on a GitHub simulator. **Nothing here has run on a real iPad.** Do not install the file of build 10 or older: see the audit below.

**Install file.** Change `.github/build-request` and push. A GitHub Mac makes `Notes.ipa` in about 2 minutes and keeps it with the run on the Actions page for 7 days. (Runs 6, 9 and 10 also made draft releases. That step is gone, because cloud sessions are not allowed to make releases. The drafts can be deleted.) A cloud session can download the file only if its network allows `*.blob.core.windows.net`. The account has few free Mac minutes, so do this sparingly and never turn on paid usage.

**SideStore puts its copy beside the one installed by cable.** It adds the team's ID to `private.notes.ipad` (`FetchProvisioningProfilesOperation.swift` in AltStore, which SideStore is made from). So it starts empty, and the cable copy with the real notes stays. The file is named "Notes 2" to keep them apart (`NOTES_NAME`). Never delete the cable copy.

**Two copies and one folder.** Backups now carry the name of the copy that made them (`Snapshot.writer`), because after a restore both copies give different pages the same file name, and one trusted the other's. The cable copy still has the old code, so give each copy its own backup folder. Never have both open on one shared notes folder: the list of notes has no lock.

**The scroll handle is off** (`AppState.showsHandle`), because two-finger tests failed since it came. It is now a strip of 34 points and not the whole page area, which may be the fix. Turn it on only after those tests pass.

**Simulator in the cloud.** Change `.github/simulator-request` and push. The first line names the jobs (`pictures screens inside`), the others the tests. Results and small pictures are in the job's log. The free Mac minutes are few: ask for single tests. The `inside` job hung twice in the middle, so give it one or two classes at a time. On December 29 about 193 Mac minutes were used of roughly 200 free ones for the month, so wait for January.

**Two fingers on the page.** The cleanup made XCTest unable to put two fingers on the page, and a pinch undid a stroke. It passed again without `onGeometryChange` around the page, `ViewThatFits` around the tools and `.animation(nil)` on the page (compared side by side in one run). Which of the three it was is not known. Run `testTwoFingerTapUndoes` and `testPinchAndTapsLeaveNoInk` after any change to `EditorScreen`.

**The audit** (ten areas, each serious finding confirmed by a second reviewer). The two worst were also in every older version, the one on the iPad included:

- A daily backup trusted the name of a page file. After Open the Older Copy, or in a restored note, the same name holds newer writing, and the backup kept the old. Backups now read every page file. That is slower on purpose; a shortcut by unchanged lists failed `AuditTests`.
- Shading inside a drawn circle or box counted as scratching out and erased the outline (`Scribble.isShading`).

Also fixed: files that iCloud took off the iPad, blank notes that were not blank, versions pushed out by small changes, Redo lost to tidying, sound lost when a folder was busy, and many smaller things. See `git log`.

Known and left alone: the PDF preview is drawn on the main thread while scrolling; the search index is written whole after each pause; a pause reads the page with Vision up to three times; folder PDFs are made again in full; a box drawn as four separate lines still goes when it is shaded; `SoundPatterns/testRecordWritePauseAndPlay` expects 7.2 s and gets 8.2 s.

To test next:

1. The list at the end of the spec, on the real iPad with the owner's accounts.
2. On the iPad: two-finger undo, pinch, palm, a call during a recording, headphones, an iCloud folder.
3. Speed, with the sidebar closed and open.
4. All of `tools/test-app.sh inside` and `screens` on a Mac, when there is one.

## Earlier, 2026-12-29, 3:45 AM EST: branch `claude/letters-in-math`

Continue on `claude/letters-in-math`. It is built on `claude/all-features` (6ab3f90), which belongs to another tool: do not push there.

**Ready to install: commit c652420.** Easier scribble to erase, one-tap Add Page, no Saved label (only a failed save shows), pen menu, lasso erase, letters in handwritten math, stronger spelling and tidying. The commits after it are newer and not fully tested.

| After c652420 | State |
| --- | --- |
| Selected ink changes color from the lasso bar (`Lasso.color`, `chooseColor`) | Test passes, tried by hand |
| The page moves up while writing (`Gliding.swift`, ••• menu, "Move Up While Writing") and a scroll handle for the Pencil | Tests inside the app pass, tried by hand. **Two-finger screen tests fail since then**, see 1 below |
| Recording: Record and Stop with words, playback ready after Stop, a tap on ink plays from there | New test `testStoppingOffersTheRecording` passes. Its pictures have not been looked at |
| Transcripts (`Listener.swift`, `Transcripts.swift`, `Transcript.swift`) | New test `testTranscripts` passes in the app, with a made-up transcriber. The panel has not been looked at. The real transcriber itself was tried on a Mac: an hour of made-up speech in 79 s, right times. The real one has not been run in the app |

What is left, in order:

1. **Two-finger touches in the screen tests.** `WritingTests/testOneUndoOrderForEverything`, `testPinchAndTapsLeaveNoInk`, `testReadOnlyStopsTouches` and `ChecklistTests/testTwoFingerTapUndoes` stop with "unable to compute coordinates for gesture": XCTest cannot place two fingers on the canvas. They passed before the scroll handle. Hiding the handle from accessibility (the last commit) did not help: two of them were run again and still fail. Likely cause, not proven: `ScrollHandle` is as large as the whole page area and lies over the canvas, and only its `point(inside:)` lets touches through. Next try: make its frame only the strip or the grip at the edge, in `PageStackView.layoutSubviews` and `PageHandle`. Whether two fingers work for a person has not been tried by hand since the handle came.
2. `WritingTests/testTheNumberSlider` failed once at line 374 (Undo after the slider did not bring "5+5=" back). It passed before these changes. Not looked into, not run again.
   `SoundPatterns/testRecordWritePauseAndPlay` still expects 7.2 s and got 8.2 s, the same as before this branch (see the older notes). The other seven recording tests pass.
3. Two core tests failed once each while the Mac was busy and pass alone: `searchFindsWhatIsThereNow`, `theNewestLibraryIsSavedLast`. Not explained further.
4. Not run: landscape, speed (`tools/test-app.sh speed`).
5. Only the real iPad can show: Pencil double tap and squeeze, the feel of scribbling and of the page moving up, a real microphone, Apple's speech model being fetched the first time, and how good a transcript of a real room is.

**Build and test**

```bash
swift test                                   # the core, on any machine with Swift 6
tools/test-app.sh inside                     # needs a Mac with Xcode, as do the next two
tools/test-app.sh screens
BUILT=1 PART=x tools/test-app.sh inside -only-testing:SpeedTests/SoundPatterns   # some tests, without building again; the log is build/test-inside-x.log
```

`Notes` is the scheme for the app and `UITests`, `Speed` the one for `SpeedTests`. Use the simulator "iPad Pro 13-inch (M5)", one run at a time.

**What needs a Mac.** Everything in `App` needs a Mac with Xcode: building, the simulator, `SpeedTests` and `UITests`. A Linux machine can only edit it and test `Sources/NotesCore`.

**What needs the owner's own Mac.** Installing by cable, and signing: the certificate, the Apple account in Xcode and the paired iPad are there and must stay there. Copying the app's Library from the iPad first is also done there. A finished, signed build of c652420 is there in `build/agents/math/build/Ready` (inside the main checkout).

**Only on that Mac, not in the repository:** `build/` (test output, signed builds, copies of the owner's notes, which must never be pushed) and three small helper scripts that only wrap the commands above. The models the app uses (`App/Notes/MathReader`, `App/Notes/PenWriter`) are in the repository, so nothing has to be fetched to build. The original files they were converted from are only needed to convert them again with `tools/convert-*.py`.

**Rules:** only install over the app on the iPad, never delete it there; copy its Library first. Never change a test's expected result to make it pass. Keep the repository private.

## Earlier, 2026-12-29, 1:33 AM EST

- Fixed: a brand new install said "Your notes folder can't be opened" (`NotesPlace.init`). Its new test `testANewInstallIsNotALostFolder` has not been built or run.
- `tools/test-folder.sh` (build first, simulator only): picking a folder passes, and deleting the app, reinstalling and picking the folder again brings the note back with all 3 strokes. The update step opened the note by itself, then failed on a slip in the new test: `p.marks(1)` expects 1 stroke in all, but there are rightly 3. Draw one stroke and expect 3.
- Next: a copy signed by SideStore opening the same folder (not proven), then make the install file again with `tools/make-ipa.sh`. An older `Notes.ipa` on the Mac lacks the new-install fix, so do not use it.
- Never delete the app on the iPad: its notes are still inside it. Never change a test's expected result to make it pass. Keep the repository private.

## State on 2026-12-29, 1:30 AM EST (read this first; everything below it is older)

Work is on `claude/all-features`. It has notes in a Files folder, audio, PDF export with links, search in scans, typing, palette, double tap, tidying, handwriting to text, turning ink, page dragging. The copy on the iPad was installed by cable and is this code.

**The owner's base need: one folder that every later version of the app uses.** Do this first.

- `FolderTests` (the real picker) passes on the main 13-inch simulator, also on the newest code. In a fresh clone it failed with "no New Folder button": the test did not find its way in the picker. Not proven to be only the test.
- Still to prove in a simulator: pick a folder, install an update over the app, it opens by itself; delete the app, install, pick the same folder, all notes are back; then the same with a different bundle id (as SideStore signs it).

Then:

1. `testDraggingAPageInThePagesPanel` fails: the page did not move. App or test, not known.
2. Screen tests upright: 74 passed, 2 failed (above), stopped by an empty battery. `testP5_AnySequenceThenAHardKill` and the rest were cut off. Sideways not run. Speed not measured.
3. `testRecordWritePauseAndPlay` expects 7.2 s and gets 8.15 s. The clock says 8.150 s too, so the recording is right. Its number was left alone.
4. `testCase18_InkKeepsItsColorOnEveryPaper` fails for white ink put straight on dark paper. Changing the paper of a page is fixed and tested.
5. `build/Notes.ipa` is made from this code, not tried in SideStore.

Fixed tonight: leaving the app could freeze it until iPadOS closed it (`FolderPDFs.run`; crash report of 12:16 AM).
Only install over the app on the iPad. Never uninstall it there. Copy its Library to the Mac first.

## Older

28 December 2026. Continue on the branch `claude/ready-for-ipad`. It holds everything, including the core work from `claude/project-thread-bhzxoy`. `main` has not been changed. There is no pull request.

**The app is not ready for real notes yet.** It builds and the main parts work in the simulator, but most tests that tap the screens have not been run, speed has not been measured, and nothing has been tried on a real iPad or with a Pencil. Until then, use only test notes. Deleting the app deletes its notes.

## State on 2026-12-28, evening (read this first)

Branch `claude/all-features` holds everything meant for the first install: handwritten math, graphs, scrolling through pages, search marks and near matches, PDFs in notes, insert space, restyling selected ink, and nine speed fixes. `claude/ready-for-ipad` is older: only handwritten math and the speed fixes.

- Core tests: 246 of 246 pass. Screen tests of the new features: 6 pass, `testInsertSpace` and `testAnEquationBecomesAGraph` fail (cause not looked at), and `testSearchMarksTheWordsOnThePage` gave no result.
- Next: fix those two, run the search test, then one short check of the combined app (writing, erasing, undo, force quit, page turns, landscape, `tools/test-app.sh inside`), a separate reviewer, timing (`tools/test-app.sh speed`, before = 809211a), then `tools/make-ipa.sh`.
- Not timed yet: none of the speed fixes is proven faster.

## Where it stands

| Check | Result |
| --- | --- |
| Core tests (`swift test`) | 125 of 125 pass |
| Tests inside the app, 13-inch iPad simulator | 32 of 34 pass. Two of those only record an open question (see below) |
| Tests that tap the screens | 17 of 63 were run, on an 11-inch simulator, before the latest changes: 13 passed, 4 failed. None run on 13 inches |
| Install file | Was made once with `tools/make-ipa.sh`, before the latest changes. Never installed on an iPad |
| Speed with 2,000 notes (debug build) | Search 145 to 32 ms, saving the library 200 to 41 ms. Writing and turning pages: not measured |

## How to continue

On the Mac:

```bash
git checkout claude/ready-for-ipad && git pull
swift test
tools/test-app.sh inside
tools/test-app.sh screens
```

Then, in this order:

1. **Two failing tests inside the app.** `testAnySequence` and `testAnySequenceWithEraserFilters` in `App/SpeedTests/WritingPatterns.swift`. A few of 40 sequences fail with "The eraser is not the one chosen", when erasing comes right after picking the precise eraser (seeds 9 and 28; 9, 22 and 39). The cause is not known. Either the canvas gets the new tool late, or the test does not wait for it. Start at `applyTool` in `App/Notes/Editor/PageView.swift`.
2. **Screen tests.** Run all 63. The 4 that failed:
   - `testDraggingATextBoxMovesItAndDrawsNothing`: the cause is fixed and dragging worked by hand. Not rerun.
   - `testFoldersStarsTrashAndSearch`: the test's own typing step was fragile and is rewritten. Not rerun.
   - `testTwoFingerTapUndoes`: a two-finger tap did not undo. Not looked into.
   - `testZoomAndRotationKeepInkInPlace`: ink had the same reported size after turning the iPad. PencilKit's accessibility positions looked out of date after zooming, so this may be the test. Not confirmed. On 13 inches the page hardly changes size, so also try it on a smaller iPad.
3. **By hand, on 13 inches, upright and sideways.** So far only the editor and the library's first screen were looked at. Still to try: pictures, handwriting search, opening a PDF from Files, sharing a PDF, backup and restore with a real folder, dark mode, narrow windows, compact mode.
4. **Speed.** `tools/test-app.sh speed`, then improve writing and page turning. No earlier numbers exist to compare with.
5. **One more attempt to break it,** by someone who did not write it.
6. **Install.** `tools/make-ipa.sh`, then the steps in [MAC.md](MAC.md).

Only a real iPad and Pencil can prove the feel of writing, delay, palm rejection, pressure, double tap and real speed.

## Changed last

- **New lasso** (`Lasso.swift`). PencilKit's cannot move ink unless the page is at exactly its own size. Ours picks ink and objects together, and moves, cuts, copies, duplicates and deletes them as one undo step.
- **Text boxes** can be picked anywhere on them. Before, only the top edge worked.
- **Menus** open beside what is chosen, so it can still be dragged.
- **Read Only** stops every edit at once, also undo and redo.
- **Eraser and scribble** also remove clean shapes. Rubbing only protected ink no longer adds an undo step.
- **Narrow windows:** the library's sidebar slides over, and buttons that do not fit are in Options. Compiled, not looked at.
- **Backups:** the first one runs as soon as a folder is chosen, a wrong clock no longer stops them, and the daily check also runs when the app comes back. Compiled, not tried with a real folder.
- **Files of old saves** are tidied every 40 saves and when a tab closes.
- One window only, because two windows would share one canvas.

## Decisions for the owner

- **Swiping past the last page** adds a page if the last one has ink. The plan (W39) says it should not. The test is kept and marked as a known conflict.
- **Dark paper:** black ink is lightened so it can be read, on screen and in PDFs. A plan says ink keeps its color. Also marked as a known conflict.
- **Two gaps found by the comparison:** no way to open older versions of a note, and no handwritten math. Neither is started. Old versions are saved when a tab closes, but no screen shows them.
- A blank one-tap note stays if the app is quit while it is open. The suggestion is to leave it, since that loses nothing.
- Smaller questions are listed at the end of [PLAN-writing.md](testing/PLAN-writing.md) and [PLAN-library.md](testing/PLAN-library.md).

## Good to know

- Test on "iPad Pro 13-inch (M5)": the owner's iPad is a 13-inch. Use one simulator at a time. Two made the Mac too slow to trust the results.
- Tests use their own library (`NOTES_TEST_LIBRARY`), never the real one. Do not touch the simulator while they run: a stray tap draws ink.
- Expected results come from the plans in [testing](testing/README.md). If the app disagrees, fix the app or report it. Do not change the plan.
- The core has its own handoff: [testing/HANDOFF-core.md](testing/HANDOFF-core.md). Its merge step and open items 1, 2 and 4 are done.
- Some drawing code comes from OpenLeaf (GPL 3.0). Private use is fine. Whoever gets the app must also get its source.
