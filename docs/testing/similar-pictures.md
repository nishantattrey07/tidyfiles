# Pictures that look almost the same

Measured on 24 December 2026 with about 2,000 made-up pictures and 16 of the pictures that come with macOS. Each picture was also saved smaller, lighter and with cut edges, some darker, with less quality, on another background or in another shape. The text is what the app itself reads.

This replaces an earlier version of this page. Its text came from another reader than the app's, and its pictures were too easy: on harder ones the earlier rule made mistakes that it did not show.

## What went wrong before

- The mark of a picture (64 bits) says how light and dark are spread. With a limit of 5 it joined many different pictures with one layout: payments, receipts and chats. A higher limit joins more.
- Apple's picture comparison alone is not enough either. To it, two QR codes, two charts or two drawn landscapes are almost the same.
- A round icon is often read as a 0 or an O, and other numbers mean another picture. So one design was never compared with itself.
- A large number that was not read made two different pictures look the same.

## The rule now

| Must agree, in one shape | Pictures with words | Pictures without words |
|---|---|---|
| Numbers in the text | all | all |
| Words | 70% or more, and no word in the place of another | |
| Mark, of 64 | 8 or less | 8 or less |
| Apple's comparison (version 2, on a picture of 512 points) | 0.5 or less | 0.35 or less |
| Colours in a grid of 24 by 24 | 0.98 or more | 0.98 or more |
| The place that differs most, after an even change of light | 1.5 or less | |

- A 0 or an O on a line of its own is left out of the words. All other numbers count.
- One design in two shapes needs the same words and numbers, a comparison of 0.8 or less, colours of 0.65 or more, and about as much of each colour (0.05) and of light and dark (0.2). A word may be read a little differently. A lone 0 needs a sign in the other picture too.

## Pairs

The limits were chosen with sets 1 to 4 and 6. Set 5 has other designs, letters and shapes. It was opened once, after the rule was fixed.

| Set | Pictures | Clean up: found | Clean up: wrong, before and now | Sort page: found | Sort page: wrong, before and now |
|---|---|---|---|---|---|
| 1 | 393 | 508 of 810 | 0, 0 | 540 of 810 | 0, 0 |
| 2 | 376 | 396 of 808 | 0, 0 | 396 of 808 | 0, 0 |
| 3 | 328 | 356 of 824 | 0, 0 | 466 of 824 | 36, 0 |
| 4, hard | 400 | 432 of 944 | 2, 0 | 476 of 944 | 34, 5 |
| 6, black and white | 96 | 96 of 240 | 0, 0 | 132 of 240 | 20, 16 |
| **5, final test** | 496 | 510 of 1,184 | **54, 0** | 645 of 1,184 | **85, 9** |

- The 54 were score cards: the same words, and only a large number that was not read.
- The mistakes that are left on the Sort page are the same words around another picture in another shape, mostly black and white: there are no colours to compare. There, a mistake only puts two ordinary pictures in one folder. The Clean up page uses the rule for one shape only.
- Fewer real pairs are found than before in set 5: 510 instead of 575, and 645 instead of 693. Missing one is better than joining two different ones.

## What can not be joined safely

- **A lower limit for colours, when words, mark and comparison agree strongly.** Two settings pages with one switch turned the other way have the same words, a mark of 0, a comparison of 0.04 and colours of 0.974. They are different, and agree more than many pairs that a person calls the same. An even change of light passes the limit of 0.98 already.
- **A picture with something added, such as a sticker in a corner.** To these signs it is like the switch. It is also not the same picture, and the one with the sticker may be the one to keep.
- **The same card drawn larger on the same background.**

Drawn pictures are simpler than photos. Two photos of one scene, taken a moment apart, were not measured.
