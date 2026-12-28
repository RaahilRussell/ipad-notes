# Test plans

`APP.md` describes the app the way a person sees it, with nothing about the code. `PLAN-writing.md` and `PLAN-library.md` were written from that description alone. The tests are then written with the code in view, but the expected results stay as planned. If the app disagrees with a plan, report it. Never change the plan to match the app.

| Where | What | How to run |
| --- | --- | --- |
| `Tests/NotesCoreTests` | Saving, folders, search, math, undo | `swift test`, on any computer |
| `App/UITests` | The app itself, used like a person would | `Notes` scheme, needs a Mac |
| `App/SpeedTests` | Speed, and checks that need Apple's ink or PDF code | `Speed` scheme, needs a Mac |
