# Test plan: reading handwritten math

Written before the code. **Expected results are frozen.** `MATH-NOTES.md` rows 1, 3, 5 and 8 are what these tests serve.

**Change of plan, 28 December 2026.** A small ready-made model will read the symbols, not shapes of our own. So this plan covers everything around it: finding the lines, turning what was read into a sum, and deciding whether to answer. The model is not here yet, so **no test here says how well handwriting is read**. The rows that need it are listed under "Waits for the model", unchanged.

The tests write with a made-up writer that knows what it wrote, and use stand-in readers that repeat it, get it wrong, or are unsure. They say whether the right strokes reach the reader and whether a doubtful reading stays quiet. Only Raahil's own writing on the iPad can say more.

## Words used
- **Certain**: the app may show an answer. **Doubtful**: it shows a dotted blue line and says which symbol. **Not math**: it shows nothing.
- **Wrong but certain**: the reader says certain and the text is not what was written. This is the number that matters most.

## Lines
| # | What is written | Expected |
| --- | --- | --- |
| R1 | `5+5=`, 200 ways | `5+5=`, the answer to the right of the `=`, on the baseline, about as tall as the digits |
| R2 | Random lines: sums, decimals, brackets, powers, stacked fractions, roots, percent, factorial, names, functions, units | Right or silent. Wrong but certain under 0.5% of lines |
| R4 | `x=5` then `x+2=` below it | The second line knows `x` |
| R5 | `x+2=` with `x` never set | Never an answer. The line says the name is unknown, or stays silent |
| R6 | `3×4=` with and without a name `x` set | `×` both times |
| R7 | A stacked fraction, with sums above and below | `(1+2)/3=`; a minus sign stays a minus |
| R8 | `2^3=`, `2^(1+2)=` | A small raised symbol is a power |
| R9 | A root with a line over its contents | `sqrt(16)=`, and what follows the line is outside |
| R10 | A dot on the baseline, and a dot at mid height | `2.5` and `2*5` |
| R11 | `5+5=10`, already answered | Silent |
| R12 | `5=` alone | Silent |
| R13 | `1) 5+5=` | `5+5=`, the number in front is only a list number |
| R14 | A small 3 in the crook of a root | Never read as 3 times the root |

## Columns
| # | What is written | Expected |
| --- | --- | --- |
| C1 | Two to four numbers over a line, no signs | Added up |
| C2 | A sign left of a number | That row uses the sign |
| C3 | Numbers over a line with something already under it | Silent |

## Not math
| # | What is written | Expected |
| --- | --- | --- |
| N1 | Joined-up words, printed words, with and without underline or double underline | Silent |
| N2 | A list with dashes, dots or numbers in front | Silent |
| N3 | Arrows, boxes, tables with words and numbers, circles, random scrawl | Silent |
| N4 | Words with an `=` between them, such as `cat = dog` | Silent. Under 1% are taken for math, and none is certain |

## Changes and learning
| # | What | Expected |
| --- | --- | --- |
| L1 | One stroke is added to a page of 30 lines | Same result as reading the whole page again, but only the touched line is read |
| L2 | Any order of adding and removing strokes | Same result as reading the page fresh |
| L5 | Empty strokes, one point, equal points, huge, NaN | No crash, silent |
| S1 | A full page, release build: finding the lines again after one stroke | Under 15 ms |

## From LaTeX to a sum
| # | What was read | Expected |
| --- | --- | --- |
| T1 | The two test sheets' kinds of formula: `\frac`, `^`, `_`, `\sqrt`, `\times`, `\cdot`, `\div`, `%`, `!`, bars, degrees, functions as a command or as letters | The answer worked out by hand |
| T2 | `6\div\frac{1}{2}`, `\frac{1}{2}^{2}`, `2e+3`, `2\frac{1}{2}` | 12, a quarter, 2 × e + 3, and refused: a mixed number is never taken for a product |
| T3 | Any other token, a missing brace, an empty side | Reported with its place. Never skipped, never guessed |
| T4 | Any random run of tokens | No crash, and never an answer that skips a token |

## The verdict
| # | What | Expected |
| --- | --- | --- |
| V1 | One reading, every token sure | Answer |
| V2 | Two readings close together that give different sums | Unclear, with the strokes of the symbol they differ in |
| V3 | Two readings close together that mean the same, such as `\cdot` and `\times` | Answer |
| V4 | One token unsure | Unclear, with its strokes |
| V5 | A decimal point read where the dot is at mid height, or a wide gap inside a number | Unclear |
| V6 | Divide by zero, a name with no value | Cannot be solved, with the engine's reason |
| V7 | `x=` something that cannot be read, then `x+1=` | The older value of `x` is never used |

## The model's own steps
Taken from github.com/dawei7/professor-euler-math-recognition, so the results must be the same as there.
| # | What | Expected |
| --- | --- | --- |
| M1 | Small drawings worked out by hand from the rule in `data.py` | The same size and the same pixels |
| M2 | The three cases of its own `decodesLatex` test | The same |
| M3 | Beam search over small made-up tables of chances | The best reading by trying every sequence, or, where a narrow beam misses it, the one worked out by hand |
| M4 | The kept keys and values after beams change places | Each beam keeps its own |

## Waits for the model
| # | What | Expected |
| --- | --- | --- |
| R3 | Each symbol inside a line where it makes sense | Accuracy for each symbol, reported. Weak ones are named |
| L3 | An odd shape for 4 is read wrong or doubted, then taught | Read as 4 from then on. Other symbols still read right |
| L4 | Taught shapes are saved and opened again | The same shapes |
| S1b | A line of 15 symbols, release build | Under 15 ms was asked of our own reader. The model needs its own limit |
