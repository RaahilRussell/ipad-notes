# Code from other projects

**OpenLeaf**, https://github.com/biggypanda/openleaf, branch `gelistirme/faz-1`, commit `475306a`. License: GPL-3.0, in `OpenLeaf/LICENSE`. Adapted in December 2026:

| Our file | From |
|---|---|
| `App/Notes/Editor/PaperView.swift` | `PaperUIView` in `Canvas.swift`: tiled paper, PDF picture with sharp tiles, neighbor pages made early |
| `App/Notes/Editor/PDFStore.swift` | `PDFRender` in `PDFSupport.swift` |
| `App/Notes/Editor/PageCanvas.swift`, `PageView.swift` | The layering and gesture setup of the canvas in `Canvas.swift` |

**OwlLuna**, https://github.com/owaisazmal/OwlLuna. License: MIT, in `OwlLuna/LICENSE`. `App/Notes/Editor/InkRestyle.swift` is adapted from its `Canvas/InkRestyle.swift`: new colors and widths for ink.

Private use is fine. If you give the app to anyone, GPL-3.0 means you must also give them the full source code under the same license.
