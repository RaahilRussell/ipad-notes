# The handwriting model

`writer.bin` writes a word as pen strokes in the style of a sample. The app uses it to write a misspelled word again.

- Source: [X-rayLaser/pytorch-handwriting-synthesis-toolkit](https://github.com/X-rayLaser/pytorch-handwriting-synthesis-toolkit) at commit `899e9432dfe0998ba2ef31582d11c2d5f24a5185`, file `synthesis_network_52.onnx` (sha256 `7d49bacb57e59dfc3a0e3d8dd5a81b20997667b76f36801d49b3f9839ed93c2c`)
- License: MIT, see `PenWriter-LICENSE.txt`
- It was trained on IAM-OnDB, a data set for research. Keep it to private use.
- It was converted with `tools/convert-writer.py`. `Sources/NotesCore/Ink/PenWriter.swift` runs it.
