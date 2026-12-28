# Test plan: reading handwritten math

Written before the code. **Expected results are frozen.** `MATH-NOTES.md` rows 1, 3, 5 and 8 are what these tests serve.

**There is no real handwriting here.** A made-up writer draws every symbol from its own shapes, which share nothing with the reader's stored shapes, then bends, slants, shakes and spaces them from fixed seeds. The results say how the reader copes with that writer. They do not say how it copes with a person. Only Raahil's own writing on the iPad can.

The writer has two sets of shapes. **Set A** is used while building. **Set B** has other ways of writing the symbols. It is written before the reader is tuned, and its first result is reported as it is.

## Words used
- **Certain**: the app may show an answer. **Doubtful**: it shows a dotted blue line and says which symbol. **Not math**: it shows nothing.
- **Wrong but certain**: the reader says certain and the text is not what was written. This is the number that matters most.

## Lines
| # | What is written | Expected |
| --- | --- | --- |
| R1 | `5+5=`, 200 ways | `5+5=`, the answer to the right of the `=`, on the baseline, about as tall as the digits |
| R2 | Random lines: sums, decimals, brackets, powers, stacked fractions, roots, percent, factorial, names, functions, units | Right or silent. Wrong but certain under 0.5% of lines |
| R3 | Each symbol inside a line where it makes sense | Accuracy for each symbol, reported. Weak ones are named |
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
| L3 | An odd shape for 4 is read wrong or doubted, then taught | Read as 4 from then on. Other symbols still read right |
| L4 | Taught shapes are saved and opened again | The same shapes |
| L5 | Empty strokes, one point, equal points, huge, NaN | No crash, silent |
| S1 | A line of 15 symbols, release build | Under 15 ms |
