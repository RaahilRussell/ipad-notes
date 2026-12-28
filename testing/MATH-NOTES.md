# Handwritten math: what Apple's Math Notes does, and what this app will do

28 December 2026. Raahil asked to match everything Apple documents for Math Notes, then make it better, with our own code and artwork. The "Here now" column says what is built.
Read through a page reader that summarizes, so exact wording is not quoted. Sources: [math], [formulas], [graphs], [calculator], [units].

## Apple's documented list
| # | Math Notes | Here now (typed math only) | Plan |
| --- | --- | --- | --- |
| 1 | An expression and `=`, typed or handwritten, gets its answer [math] | Typed only | Match |
| 2 | Insert Results, Suggest Results or Off [math] | Always on | Match |
| 3 | Tapping `=` shows how the writing was read [math] | - | Match |
| 4 | Dotted red line: cannot be read or solved. Tap for the reason [math] | Reason shown | Match |
| 5 | Dotted blue line: unclear character. Tap to say which [math] | - | Match |
| 6 | Names set with a letter or word, used after that [math] | Yes | Match |
| 7 | Tap a number and slide to change it, or hover with the Pencil. Answers and graphs follow [math] | Engine only, no screen yet | Match |
| 8 | A column with a line under it is added up. A sign left of a number changes the operation [math] | Engine only, also with names and units | Match |
| 9 | The scientific calculator's functions: powers, roots, factorial, 1/x, EE, ln, log, sin to tanh and inverses, pi, e, degrees or radians [calculator] | Yes | Match |
| 10 | Random number and calculator memory [calculator] | - | Leave out: they make no sense in a note that must give the same answer tomorrow |
| 11 | Units in one line, also mixed systems (42 m + 143 ft) [math, units] | Yes, 48 units of all the everyday kinds, and powers | Match the everyday kinds: add speed, area, volume, temperature, data, energy, power, pressure, angle |
| 12 | Currency [math, units] | - | Open: rates need the internet, and this app uses none |
| 13 | 2D graph from an equation with two unknowns; pan, pinch, touch the line for values, colors, several lines, axis settings [graphs] | - | Match |
| 14 | 3D graph `z = ...`, turned by dragging [graphs] | - | Match, last |

## Better than Apple's
- What was read is shown small beside a doubtful answer, not only after a tap.
- Never a wrong digit: only digits that are certain are shown (already true for typed math).
- Names and units work together, and in vertical math (Apple: no names there).
- A misread that is corrected is remembered, so the reader learns this one person's writing.
- Any written line can become typed math, and back out with undo.

## Not documented by Apple, so nothing to copy
Answer color and look, percent, fractions, lists, statistics, calculus and matrices. Fractions, percent, powers and roots are in our plan anyway.

## Reading the ink
No math reader is offered to other apps. iPadOS 27 has `PKStrokeRecognizer` (text, 29 languages, says nothing about math, and needs Xcode 27). This Mac has Xcode 26.6.
Plan: split ink into symbols, match each against stored shapes, check with Apple's text reader, then work out fractions, powers and roots from places and sizes.

[math]: https://support.apple.com/guide/ipad/solve-math-with-math-notes-ipadeb38d0f8/ipados
[formulas]: https://support.apple.com/guide/ipad/enter-formulas-and-equations-ipad10f28bec/ipados
[graphs]: https://support.apple.com/guide/ipad/work-with-graphs-in-math-notes-ipad7dfe4006/27/ipados/27
[calculator]: https://support.apple.com/guide/ipad/use-the-scientific-calculator-ipad1de3c540/27/ipados/27
[units]: https://support.apple.com/guide/ipad/convert-units-or-currency-ipadc8aa1771/27/ipados/27
