# Notes

A private iPad notes app: Goodnotes' layout, typed math that solves itself, and saving that is hard to break.

**To continue the work, start with [HANDOFF.md](HANDOFF.md). To install the app, see [MAC.md](MAC.md).**

| Folder | What it is |
|---|---|
| `App/` | The iPad app: screens, PencilKit and PDF |
| `Sources/NotesCore/` | All the rules: saving, undo, math, search, backup. Runs on Windows too |
| `Tests/` | Tests for the core |
| `testing/` | What to test, written before looking at the code |
| `mini/` | The browser model used to try the design. Open `index.html` |
| `design/` | Design document (`index.html`) and `code-spec.md` |
| `audit/` | The research on Goodnotes, Notability and OpenLeaf, and the full product spec |

**Run the tests:** `swift test` on a Mac, or `powershell -File tools/test-windows.ps1` on Windows.
