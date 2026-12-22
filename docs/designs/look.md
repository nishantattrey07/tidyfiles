# The look: a sorting office

TidyFiles looks like the sorting room of a post office. Loose files lie in a pile. A wall of pigeonholes stands next to it, one hole for each folder. Sort moves the pile into the wall.

## Rules

- **A cream plate is always a folder.** It shows the whole name and the number of files.
- **A yellow label is always something that needs you.** Nothing else is yellow.
- **Red is the frame**, the selected row and the one main button on a page.
- **Stripes mean "can be made again".** Solid colour means "yours".
- **One letter is one file** on the File Map. Its colour is its kind, and the five kind colours are the same on every page.
- **All holes on the Sort page have the same size.** The fuller a hole, the more files: 4 files leave room, 84 fill it. The filled width grows with the square root of the count.
- Files keep their own shape and full colour. Nothing decorative is behind text or buttons.

## Parts

| Part | Where |
| --- | --- |
| Colours (`Tint`), kinds (`Post`), type, buttons, `Plate`, `Sticker`, `Tabs`, `Title` | `App/Code/Theme.swift` |
| Frame, `Hole`, `Letter`, `Holes`, `Mark`, `Hatch`, string and tag | `App/Code/Art.swift` |
| The wall, the pile and the flight between them (`Stand`, `PiecesLayer`) | `App/Code/SortPage.swift` |

Corners are 2 to 4 points. There are no pills and no glass.

## Type

Headings, labels and buttons use Barlow Condensed (SIL Open Font License 1.1), which comes with the app. Sentences and details use the system font. Letters that Barlow Condensed does not have, such as Hindi and Japanese, come from the system font.

## Colour

Text and its background have a contrast of 4.5 to 1 or more in the light and the dark look. White text goes only on `mark` and `button`; `accent` is for text.
