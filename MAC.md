# Putting Notes on the iPad

**What is proven:** the core passes its tests on Windows and Mac, and the app is tested in the iPad simulator.
**What is not:** how writing feels with a real Apple Pencil (delay, pressure, resting your palm) and speed on your iPad. Only the list in part 2 can show that.

There are two ways. Pick one and stay with it: each way makes a separate copy of the app, with its own notes.

## 1a. With SideStore
The app refreshes itself on the iPad, so it does not need the Mac every week. These steps come from guides on the web, not from Apple, and may change.

1. **Make the file.** In Terminal, in this folder, run `tools/make-ipa.sh`. It makes `build/Notes.ipa`.
2. **Install SideStore, once.** Get [iloader](https://github.com/nab138/iloader/releases) 2.4.8 or later: older ones refuse the right password on iPadOS 27.3.1 (error -20970). Connect the iPad to the Mac with a cable. Open iloader, sign in with your Apple account, choose the iPad, and install SideStore. It also puts a pairing file on the iPad. If SideStore itself later refuses to sign in with error 503, it is version 0.6.4 or older. Get 0.7.0 or later.
3. **On the iPad:** a passcode must be set. Trust yourself under Settings > General > VPN & Device Management, and turn on Developer Mode under Settings > Privacy & Security.
4. Install **LocalDevVPN** from the App Store and connect it. SideStore needs it, and Wi-Fi, whenever it installs or refreshes.
5. Open SideStore. If it asks for the pairing file, it is in Files under On My iPad > SideStore.
6. Send `Notes.ipa` to the iPad with AirDrop and save it in Files. In SideStore, open **My Apps**, tap **+**, and choose it.

**Every 7 days** the app must be refreshed in SideStore: connect LocalDevVPN and tap **Refresh All**. If you miss it, the app will not open until you do, but the notes stay. A free Apple account allows 3 such apps at once, and SideStore is one of them.

**If SideStore cannot refresh on your iPad.** On 23 December 2026 someone reported that refreshing fails on an iPad with iPadOS 27.3 ("early eof"), while it works on their iPhone. There is no fix yet ([report](https://github.com/SideStore/SideStore/issues/1847)). Then use the cable instead: connect the iPad, open iloader, and install `Notes.ipa` with it every 7 days, over the old one. The notes stay. So before writing real notes, tap **Refresh All** once on the first day and see that it works.

**To update the app,** run `tools/make-ipa.sh` again and install the new file the same way, over the old one. Your notes stay.

**If the app is already on the iPad by cable,** SideStore puts a second one beside it, with nothing in it. To move the notes:

1. In the old app, **before** signing in to iloader or SideStore: Settings > Backup, choose a new folder, tap Back Up Now, and check the time of the newest backup. Signing in may stop the old app from opening. Its notes stay inside it, so never delete it.
2. Install the new one. In its settings choose the same folder, tap the newest backup, and add what is missing.
3. At once choose another, empty backup folder in the new app, and write only there. Moving a second time does not bring over changes to notes that are already there.

## 1b. With Xcode
1. Open `App/Notes.xcodeproj`. Click **Notes** at the top left, then **Signing & Capabilities**, and choose your team. If Xcode says the bundle ID is taken, change `private.notes.ipad` to something of your own.
2. Connect the iPad, choose it at the top, and press **Run**.

With a free Apple account the app stops opening after 7 days. Run it from Xcode again and your notes are still there.

## Your notes are only inside the app
**Do not delete the app**, and do not deactivate or remove it in SideStore, because that deletes its notes. Choose a backup folder in the app's settings on the first day, such as one in iCloud Drive, and back up often.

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
- [ ] Write `5 + 5 =`, `12 - 7 =` and `3 × 4 =` in your own handwriting. The answer appears in blue. Tap a wrong one to see what was read.
- [ ] Write a normal sentence and a formula from class. No answer appears where you did not ask for one.
- [ ] Write `y = x^2` by hand, tap the small graph sign, and choose Make Graph. Move, pinch and delete the graph.
- [ ] Choose the lasso, tap Insert Space, and drag down between two lines. Everything below moves, and one Undo puts it back.
- [ ] Loop some ink. Change its color, thickness and size, then undo each.
- [ ] Turn on Options > Scroll Through Pages. Write on two pages that are both on screen, scroll away at once, and come back. At 400% too, with your palm resting.
- [ ] Add a PDF to a note, use its Contents tab, and tap a link.
- [ ] Search for a word you wrote by hand. It is marked on the page.
- [ ] Turn on Compact mode, dark mode and VoiceOver, one at a time.

## 3. Tests on the Mac
- Core: `swift test`
- The app, used like a person would: the **Notes** scheme, then Product > Test
- Speed: the **Speed** scheme, with `ENABLE_TESTABILITY=YES`

`PARALLEL=2 tools/test-app.sh screens` shares the screen tests between two simulators. Three are too many for 18 GB of memory. The plans are in `testing/`.

## 4. Not made yet
Sticky notes, tape, a shape tool, laser, audio, study cards, iCloud sync, locks, and choosing several notes at once. The product spec, `audit/7-ideal-app-spec.md`, has the order. The core already understands sticky notes and tape, so files will not need to change.
