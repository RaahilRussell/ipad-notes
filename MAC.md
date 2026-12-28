# Taking over on the Mac

**What is proven:** the core in `Sources/NotesCore` builds and passes its tests on Windows.
**What is not:** the app in `App/` has never been compiled or run. It was checked for syntax and reviewed by reading. Expect to fix some build errors first.

## 1. Build
1. Install Xcode 26 or newer from the App Store and open it once.
2. In Terminal, in this folder, run `swift test`. Everything should pass.
3. Open `App/Notes.xcodeproj`.
4. Click **Notes** at the top left, then **Signing & Capabilities**. Choose your team. If Xcode says the bundle ID is taken, change `private.notes.ipad` to something of your own.
5. Connect the iPad, choose it at the top, and press **Run**. The iPad may ask you to turn on Developer Mode and to trust yourself under Settings > General > VPN & Device Management.

With a free Apple account the app stops opening after 7 days. Run it from Xcode again and your notes are still there. **Do not delete the app**, because that deletes its notes.

If something does not build, copy the errors to Claude Code on the Mac and say: "Read MAC.md and design/code-spec.md, then fix these build errors."

## 2. Check on the iPad
Use test notes until all of these pass.

- [ ] Write a full page fast. No lag, no missing strokes.
- [ ] Write a word, swipe the app away at once, and open it again. The word is there.
- [ ] Write, turn the page at once, and turn back. The ink is on the right page.
- [ ] Mix ink, text and math, then undo it all and redo it all. The order is right.
- [ ] Zoom to 400% on paper and on a PDF. Both are sharp.
- [ ] Turn the iPad. The ink stays in place on the page.
- [ ] Turn off Pen in the eraser's options and erase over pen and highlighter. The pen stays.
- [ ] Draw a rough circle and hold still. It becomes a clean oval, without the rough one under it.
- [ ] Scratch out a word. Only that word goes. Normal writing never disappears.
- [ ] Zoom in, then choose Math. The page stays where it was.
- [ ] Type at the bottom of a page. The keyboard does not cover it.
- [ ] Tap Next while still writing a stroke. Nothing lands on the next page.
- [ ] Drag a text box. It moves, and nothing is drawn.
- [ ] Import a long PDF, write on page 3, and share it as a PDF.
- [ ] Choose a backup folder, back up, and restore into a fresh copy of the app.
- [ ] Turn on Compact mode, dark mode and VoiceOver, one at a time.

## 3. Not made yet
Handwritten math, graphs on the page, handwriting search, pictures, sticky notes, tape, laser, audio, study cards, iCloud, locks and continuous scrolling. The product spec, `audit/7-ideal-app-spec.md`, has the order. The core already understands graphs, sticky notes and tape, so files will not need to change.
