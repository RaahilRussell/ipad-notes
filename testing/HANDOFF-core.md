# Handoff: core tests and fixes

28 December 2026. Branch `claude/project-thread-bhzxoy`. This covers the core only (saving, math, library, backup). The iPad app has its own handoff on `claude/ready-for-ipad`.

## Where it stands
- All 124 core tests passed on Linux with Swift 6.2.4.
- **Not done:** this branch is not merged into `claude/ready-for-ipad`, and the iPad app has not been built with it. It contains that branch up to `9ca7449`.

## What was finished
| Area | Change |
| --- | --- |
| Backup | A backup made after the clock moves back is no longer deleted at once. The last backup holding a note is kept, unless the note was deleted on purpose. Damaged page files no longer replace good copies |
| Restore | A note whose files hold nothing readable can be restored. The old files move to `Damaged/`. Large restores no longer rescan every backup for each note |
| Saving | A damaged list is copied aside before a save takes its place. Whole numbers past 2^53 from a newer version survive |
| Math | Only digits that are certain are shown. `x = x+1` works. `5^0..5` is refused |
| Tests | `LibraryPatterns.swift`, `MathPatterns.swift` and `math-cases.tsv` are new. `SafetyTests.swift` got back checks that were missing |
| Comparison | `COMPARISON.md`: Goodnotes, Notability, Apple Notes and OneNote |

New in the code: `Library.deleted`, `JSONValue.whole`, `MathError.notExact`.

## How to continue
1. `git checkout claude/ready-for-ipad && git merge origin/claude/project-thread-bhzxoy`
2. Run `swift test`, then build the app in Xcode.
3. Work through the open items below.

## Run the tests
- Everything: `swift test`
- One part: `swift test --filter MathPatterns`
- A failure in a random test prints its seed and the shortest steps that still fail. `README.md` here says how the math answers are made.
- Expected results come from the plans. If the app disagrees, fix the app or report it. Do not change the plan.

## Open items
1. Choosing a backup folder does not start a first backup (`App/Notes/Library/SettingsScreen.swift`).
2. A last backup dated in the future stops automatic backups until that date (`dailyBackup` in `App/Notes/NotesApp.swift`).
3. Older versions are kept only when a tab closes, and no screen shows them.
4. Old page files pile up while a note stays open: 600 saves of a 300 KB page leave 180 MB. `cleanUp` runs only when a note is opened (`Sources/NotesCore/App/NotesModel.swift`).
5. A backup cannot roll back a note that is still readable. Restore only adds what is missing.
6. If a note's page list is damaged, old backups are not thinned until that note is saved again.
7. A blank one-tap note stays if the app is quit while it is open. The plan does not settle this.
8. `100 km/h to m/s =` is refused. Only single units work after `to`.
