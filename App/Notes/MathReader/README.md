# Handwritten math reader

Turns the strokes of one handwritten formula into LaTeX tokens, on the device. The model is m6 from
[professor-euler-math-recognition](https://github.com/dawei7/professor-euler-math-recognition) (see `MODEL.md`).
**Its weights are CC BY-NC-SA 4.0: non-commercial use only, with credit, and changed versions under the same licence**
(`LICENSE`). Changed here: rebuilt from ONNX as Core ML, with float16 weights and arithmetic.

- `MathEncoder.mlpackage` (3.1 MB): the image, once per formula.
- `MathDecoder.mlpackage` (6.1 MB): one token at a time, for 5 beams at once.
- `vocab.json`: 231 token strings; a token's number is its index. 0 `<pad>`, 1 `<s>` (start), 2 `</s>` (end), 3 `<unk>`.

Rebuild with `tools/convert-math-reader.py`; compare with the original with `tools/check-math-reader.py`.

## Loading

iOS 18 or later. Each package holds three functions that share weights. Set `MLModelConfiguration.functionName`, and use
the same name for both packages:

| function | image H x W | n = H/16 * W/16 |
|---|---|---|
| `small` (default) | 96 x 384 | 144 |
| `medium` | 128 x 768 | 384 |
| `large` | 256 x 1280 | 1280 |

Take the first one that holds the drawing; `large` holds every drawing the rules below can make. Load `medium` and
`large` when first needed.

**Set `computeUnits = .cpuOnly`.** On the Mac tested it was the fastest and matched the original closely. The Neural
Engine is less exact here (encoder values up to 1.1 off, against 0.07).

## Encoder

| | name | shape | type |
|---|---|---|---|
| in | `pixels` | [1, 1, H, W] | Float32, ink 1 on 0; the drawing in the top left corner, the rest 0 |
| in | `size` | [2] | Int32: the drawing's own height, then width, in pixels |
| out | `cross` | [6, 8, n, 32] | Float16; hand it to the decoder as it is |
| out | `cross_mask` | [1, 1, 1, n] | Float16; the same |

`size` matters: with it, the empty space around the drawing changes nothing.

## Decoder

| | name | shape | type |
|---|---|---|---|
| in | `tokens` | [5] | Int32: each beam's last token |
| in | `parents` | [5] | Int32: which row of the previous step each beam continues |
| in | `position` | [1] | Int32: 0 for the first step, then 1, 2, ... up to 199 |
| in | `cross`, `cross_mask` | as above | Float16, from the encoder |
| in | `past` | [6, 5, 8, 200, 32] | Float16: all zeros at first, then the previous step's `past_out` |
| out | `logp` | [5, 231] | Float32: natural log probabilities of each beam's next token |
| out | `past_out` | [6, 5, 8, 200, 32] | Float16: the next step's `past`, as it is |

The model reorders `past` by `parents` itself; never do it outside. With fewer than 5 beams alive, fill `tokens` and
`parents` with 0 and ignore those rows of `logp`. In the first step only row 0 counts: `tokens` [1,0,0,0,0], `parents` all 0.

**Read `logp` through its `strides`** (or by index): its rows are padded, 240 floats apart rather than 231 on the Mac tested.

## Drawing (`render` in recognizer/data.py)

Strokes are lists of points, y downwards, in any unit; use Double.

1. Symbol size: for each stroke of more than one point, the larger of its width and height; then the median (the mean of
   the middle two for an even count). 1 if there is no such stroke.
2. `low` = smallest x and y of all points; `extent` = largest minus smallest, at least 1e-6 each.
3. `scale` = min(28 / max(symbol size, 1e-6), 1268 / extent.x, 244 / extent.y).
4. `w` = ceil(extent.x * scale) + 12; `h` = max(ceil(extent.y * scale) + 12, 32). These go in `size`.
5. Each point becomes ((x - low.x) * scale + 6, (y - low.y) * scale + (h - extent.y * scale) / 2).
6. For each segment (a one-point stroke is a segment of no length), a pixel (column i, row j) with its centre at
   (i + 0.5, j + 0.5), at distance d from the segment, gets max(what it has, min(1.7 - d, 1)). Pixels start at 0.

## Beam search (`OnnxReader.read` in recognizer/export.py)

Scores are sums of log probabilities, in Double. Start with one beam: sequence [1], score 0. For t = 0 to 199:

1. Run the decoder with position t.
2. For each beam in order, take its 5 likeliest tokens (equal ones: lower number first), as candidates: the sequence with
   the token added, score + logp, and the beam's row as parent.
3. Sort all candidates by score, highest first; the sort must be stable. Go down the list: one that ends in token 2 goes to
   `done`, with score / (sequence length - 1), and without its first and last token; any other becomes a beam. Stop as
   soon as there are 5 beams.
4. Stop if there are no beams, or if `done` has at least 5 and its best score is above
   (first beam's score) / (first beam's sequence length). Lengths count the start token.
5. Otherwise go on with the beams' last tokens and their parents.

At the end add the beams still alive to `done`, with score / sequence length and without the first token. The answer is
the first one with the highest score.

LaTeX: join the token strings, with a space where the text so far ends in a command (`\\[a-zA-Z]+`) and the next token
starts with a letter a-z or A-Z.

## How close it is

Checked on a Mac (M3 Pro, CPU only) with 20 synthetic formulas in 5 wobbled versions each, not with real handwriting:
the same final tokens as the published ONNX files in 100 of 100. Largest difference in log probability (tokens likelier
than e^-12): 0.50 to the published decoder, 0.15 to the same decoder without its on-the-fly 8-bit rounding, which this
one leaves out. The published model and this one both read 93 of the 100 as written, with the same mistakes: for example
6 as 5 or b, and a lone 7 as `\rceil`.
