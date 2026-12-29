# Notes

A private iPad notes app: Goodnotes' layout, typed and handwritten math that solves itself, and saving that is hard to break.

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

**Work by others:** the handwriting model in `App/Notes/MathReader/` is Professor Euler's, under CC BY-NC-SA 4.0. It may not be used in anything sold. The model in `App/Notes/PenWriter/` that writes a corrected word is Evgenii Dolotov's (MIT), trained on research data, so it is for private use. Parts of the editor follow OpenLeaf (GPL-3) and OwlLuna (MIT); see `ThirdParty/`.
