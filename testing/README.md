# Test plans

`APP.md` describes the app the way a person sees it, with nothing about the code. `PLAN-writing.md` and `PLAN-library.md` were written from that description alone. The tests are then written with the code in view, but the expected results stay as planned. If the app disagrees with a plan, report it. Never change the plan to match the app.

| Where | What | How to run |
| --- | --- | --- |
| `Tests/NotesCoreTests` | Saving, folders, search, math, undo | `swift test`, on any computer |
| `App/UITests` | The app itself, used like a person would | `Notes` scheme, needs a Mac |
| `App/SpeedTests` | Speed, and checks that need Apple's ink or PDF code | `Speed` scheme, needs a Mac |

| Tests | From | What they try |
| --- | --- | --- |
| `LibraryPatterns.swift` | P1, P2, P5, P6 | 250 random sequences of library actions; the app killed at every write; every file damaged in four ways; backups stopped at every step |
| `MathPatterns.swift` | P7 and the 120 lines | Every planned line, and about 14,000 made-up ones |
| `WritingPatterns.swift` | `PLAN-writing.md` | Random editing and undo |

A failure prints its seed and the shortest steps that still fail. The answers for the made-up math lines come from `oracle/math_oracle.py`, which shares no code with the app. To make them again: `python3 testing/oracle/math_oracle.py > Tests/NotesCoreTests/math-cases.tsv` (needs `pip install mpmath`).
