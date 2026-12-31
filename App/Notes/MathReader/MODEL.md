# Professor Euler handwriting model m6

Reads a handwritten formula, drawn as `recognizer/data.py` (or `kotlin/reader`) draws its strokes, and writes it as LaTeX
tokens. A MobileNetV2-style encoder (`encoder.onnx`, float32) and a Transformer decoder read one token at a time with
each layer's keys and values kept (`step.onnx`, 8-bit matrix products), with beam search of 5 (`kotlin/reader`,
`recognizer/export.py`). About 4.3 M parameters.

Trained on MathWriting and on calculator-style formulas typeset from its handwritten symbols (`tools/calc_synth.py`).
Results are in the repository's README. It reads on the device; it sends nothing anywhere.

Licence: CC BY-NC-SA 4.0 (see LICENSE).
