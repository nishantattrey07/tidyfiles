# Performance: keep each decision, and keep the work off the window

*   **Author:** nishantattrey07
*   **Status:** Built
*   **Date:** 2026-12-22
*   **Measurements:** [1.1.0-issues.md](../testing/1.1.0-issues.md)

--------------------------------------------------------------------------------

## Overview

With about 440 files in one folder, TidyFiles 1.1.0 stops answering clicks and scrolling for a second or more at a time. The cause is how the work is arranged: a small change to one file makes the app decide about every file again, on the thread that draws the window.

This design makes two changes. The app keeps each decision until something it depends on changes, and it decides away from the window. How it decides stays the same.

Words used here:

*   **Main thread:** the one thread that draws the window and handles clicks. While it computes, the window is frozen.
*   **Card:** what the app remembers about one file (`Card`), with its text.
*   **Decision:** the kind, folder and name for one file (`Suggestion`), made by `decide`. This is the slow step, because it searches the whole text.
*   **Label:** the part of a decision that is saved on the card and used by search and other pages: kind, date, amount, sender, title.
*   **Context:** everything besides the file that a decision depends on: your rules, the habits the app learned from you, folder names, naming settings, the learned word model (`Bayes`) and today's date.
*   **Desk:** the state of one open folder (`Desk`), with its list of files.
*   **Second look:** after reading, Apple's on-device model is asked about each unclear file, one at a time (`lookCloser`).

## The Problem

These changes make the app decide about many files again. All of it runs on the main thread.

| Change | Decided again today | Evidence |
| --- | --- | --- |
| A file was read | All files read so far, after each of the first 59 and then every 12th | Calculated: about 9,600 decisions for 440 files. Seen in samples of the app. |
| The model answered | All files in the folder | Measured: 85% to 100% of main-thread samples |
| A rule, habit or naming setting changed, which includes "Choose a folder" | Every ready folder, then **every remembered file** | From the code, not measured in the app |
| A sort taught the app something | The same | From the code, not measured in the app |

One pass over 440 made-up files takes about 1.6 s on an Apple M2. Putting the finished decisions together into a list takes about 0.02 s to 0.04 s. So nearly all the time goes into decisions that come out the same as before.

There is also a bug in the same code. A file that the second look clears leaves "to check" but stays switched off, so Sort leaves it behind (issue 10).

## Goals

*   After one model answer, one new decision, not one for each file.
*   While reading, one decision for each file.
*   Never more than one file decided at a time on the main thread. Files you picked yourself for a rename or a search command are the exception and stay as they are.
*   No block of the main thread longer than 100 ms while reading, during the second look, after "Choose a folder" and at the end of a sort. 100 ms is where Apple says a delay [starts to be noticeable](https://developer.apple.com/documentation/xcode/improving-app-responsiveness).
*   The same decision as today for the same file and settings.
*   Files cleared by the second look are sorted with the others.
*   Model answers never remove or move a row in the open "to check" list.
*   The answers of the second look survive a quit.

## Non-Goals

*   No change to how a kind, folder or name is chosen.
*   No faster text recognition, and no change to the two helper processes that read files.
*   No database and no new package.
*   No change to `Mover`, which moves files, or to Undo.
*   No change to Code Projects.

## Open Questions

*   **Scrolling:** with the second look off, CPU still reached 50% to 75% of one core in short bursts, probably while scrolling. The cause is not known. Phase 4 starts with a recording.
*   **Memory:** pictures took 89 MB of a 235 MB snapshot. Another 90 MB of small allocations has no known owner, so this design sets no target for total memory yet.
*   **The window itself:** no measurement shows how long SwiftUI needs to take in a new list of 440 rows. The check at the end of Phase 2 answers this. If it takes more than 100 ms, Phase 2 is not finished.

## Critical User Journeys (CUJs)

### CUJ 1: Scroll while the second look runs

*   **Given**: 440 files are read, 157 need a check, and the model is on.
*   **When**: you open "to check" and scroll while answers arrive.
*   **Then**: the list opens within 100 ms and keeps scrolling. A row that the model cleared stays where it is and says which folder the file will go to. It is gone the next time you open the list.

### CUJ 2: Choose a folder

*   **Given**: the same folder, and 5,000 remembered files in other folders.
*   **When**: you choose a folder for one file.
*   **Then**: that row changes within 100 ms. If the app learned a habit from it, the other files follow about 2 s later, and the window works in the meantime.

### CUJ 3: A new rule, then Sort

*   **Given**: a folder is ready to sort.
*   **When**: you add the rule "leave .psd files alone" and go to Sort at once.
*   **Then**: Sort is off, with the text "Updating the list", until the list follows the rule. The keyboard, the search page and the Shortcut wait in the same way. No .psd file moves.

### CUJ 4: Sort during the second look

*   **Given**: the button says "Sort 281 Files" and answers still arrive.
*   **When**: you press it.
*   **Then**: the 281 files on the screen move, to the folders and names shown. A file that is cleared after the press stays.

### CUJ 5: Quit in the middle

*   **Given**: the model has answered 75 of 157 files.
*   **When**: you quit and open the app again.
*   **Then**: the 75 answers are there, and the second look goes on with the rest.

## Technical Plan (Architecture)

```mermaid
flowchart LR
    R["Reader and model"] -->|"one card changed"| M["AppModel and Desk<br/>(main thread)"]
    U["You"] -->|"edit, rule, setting"| M
    M -->|"copy of cards and context"| L["ListMaker<br/>(background)"]
    L --- K["Kept decisions"]
    L -->|"finished list"| Q{"Has the desk changed<br/>since the copy?"}
    Q -->|no| W["Show it"]
    Q -->|"a new file or answer"| W2["Show it, then run once more"]
    Q -->|"an edit or a removal"| M
    Q -->|"sorting, sorted or read again"| X["Drop it"]
```

### ListMaker keeps decisions

`ListMaker` is an actor in the engine, so its work never runs on the main thread. For each path it keeps the last decision and what it was made from. If that is the same, the decision is used again.

**What it compares:** only what `decide` reads. That is the file's name, ending, group and creation date, its `Reading`, the model's answer, and the context number. It does not compare the whole card. The card also holds results such as labels and search vectors, and writing those must not cause a new decision.

**The context number** goes up when anything in the context changes, and when the day changes. `AppModel` makes the context and its number in one place. For habits, only `memory.sender`, `memory.kind` and `memory.papers` count. Turning down a suggested rule changes neither decision nor number.

**Taking turns:** an actor does not stop in the middle of its work. `ListMaker` therefore pauses after about 20 ms of deciding and lets other requests in. A folder you just clicked waits for one such part, not for a whole pass.

### One path for every list change

*   Each `Desk` keeps **all cards that were found**, also those a "leave alone" rule hides. Every run starts from them. When such a rule is switched off, its files come back without a new reading.
*   Each `Desk` has a **revision**. It goes up when you edit or leave out a file, when a file is moved or removed, and at a new reading, a sort, an Undo or forgotten readings. One function makes all these changes.
*   A finished list carries the revision and context number it was made from. If the revision has changed, the list is not shown: it is made again, or dropped when the folder is being sorted, was sorted, is read again or is closed.
*   A new file from the reader and an answer of the model do **not** raise the revision. The finished list is shown and one more run follows. Otherwise steady arrivals could keep the list from ever showing.
*   Each desk has one run at a time, however many changes come in. A cancelled run gives no list at all, never a part of one.
*   A run also starts whenever a desk becomes ready, or shows a list, with an old context number. So Sort cannot stay off. A reading becomes "ready" only when its last list, with the copies, is shown.
*   Changes from the reader and the model are shown at most twice a second. Your own changes do not wait for that pause.
*   **Your edits stay direct.** Today an edit changes its row and puts the names together at once, without a new decision, in 0.02 s to 0.04 s. That stays, so the list on the screen is always ready for Sort. On a slow network drive this step also reads folders and may take longer. That case is not measured.

### Results never overwrite newer data

*   A background result changes only its own fields of a card: the label, the model's answer, or what was heard (text, segments, title and how it was read). It does so only if the card is still there and what was compared is still the same. It never puts back a card that was removed, moved or forgotten.
*   "Forget readings" and removing a folder raise a **reading number**. Results of the reader, the model and `ListMaker` from an older number are ignored.
*   When a file moves, its current card moves with it, not the older copy in the list. Today that copy could bring back a forgotten text.
*   All saving of cards goes through one writer that saves in order, also the empty save of "forget readings".

### Rules, habits and labels

*   A changed context starts a new list for each ready folder. The day is checked when the app becomes active and before each sort.
*   Today every remembered file is decided again too, only to renew its label. A label does not depend on habits, folder names, naming, dates in names, photo groups or the financial year, so that pass is dropped for them.
*   Labels do depend on "leave alone" rules and on the learned word model. For these two, the pass stays, in the background at the lowest priority. A newer change stops it and starts it again. For 5,000 files it would need about 20 s of one core, estimated from the times above. Search is refreshed once, at the end.
*   At the end of a sort, the words of the approved papers are collected in the background. The main thread then adds only these papers to the current memory, unless you pressed "Forget All of It" in between. Habits you changed meanwhile stay. The word model is rebuilt in the background whenever the papers change, also after "Forget All of It", which 1.1.0 does not do. The history is read in the background, and an older result never replaces a newer one.

### Sort

*   The check is in `AppModel.sort`, not in the button, because Sort is also started from the keyboard, the search page and a Shortcut. If the list is older than the context, `sort` waits for the current list first.
*   A press of the button is only possible with a current list, so it moves what you see. The desk is set to "sorting" before anything else is waited for, so a second press or a late list cannot get in.
*   **A new file that is sorted by itself** (`arrive`) is decided and moved in one step on the main thread, as today. One decision takes about 4 ms on average, 14 ms for the longest text tested. No rule can change in between.
*   `Mover` still checks each file and never overwrites.

### Second look

*   It takes the current card for each file and skips files that are gone or that you changed by hand.
*   One loop for each desk, as a task that the desk holds. A new reading, a sort or quitting cancels it. An answer that comes back from a cancelled question is thrown away, not saved as "no answer", so the file is asked again later.
*   A card with a new answer gets its new label at once. Today search shows the old one until a rule or habit changes.
*   It shows its progress: "second look 40 of 157".
*   Answers are saved after every 20 answers and when the loop ends. Every way to quit stops the loop, starts a save and waits for it.
*   Still one question at a time. No source was found that says more at once is faster. Apple's `prewarm` could shorten the first answer; that is not needed here.

### Window

*   The "to check" list keeps the files it opened with, in the same order. A row is still to check, or cleared, with "Goes to Finance". A file that was moved or removed elsewhere leaves the list. Your own choice takes a row out.
*   Pictures get a limit in bytes, 96 MB, in place of 900 pictures. A crop of a page [keeps the whole page picture](https://developer.apple.com/documentation/coregraphics/cgimage/cropping(to:)) in memory, so the part is drawn into a picture of its own. The largest place that shows them needs 208 × 208 pixels, about 170 KB, so 96 MB holds about 580. A picture that was dropped is asked for again when its row is shown.
*   Scrolling fixes are **not** designed here. They get their own plan after the recording in Phase 4. Candidates from the code: every arriving picture redraws all rows, each waiting row sorts all files for its folder menu, and the board behind the open list is still drawn. Apple names slow work inside views as [a common cause of slow updates](https://developer.apple.com/documentation/xcode/understanding-and-improving-swiftui-performance).

## Targets

| Measure | 1.1.0 | Target | Checked by |
| --- | --- | --- | --- |
| Decisions after one model answer, 440 files | 440 | 1 | Engine test, counts |
| Decisions while reading 440 files | about 9,600 | 440 | Engine test, counts |
| Computing for reading 440 files | 30 s to 36 s | about 2 s | Prototype: 1.8 s |
| Computing for 77 model answers | 119 s to 129 s | about 2 s | Prototype: 1.9 s |
| Longest main-thread block | about 1.6 s, estimated | under 100 ms | Stall meter in the app, not proven yet |

The times are for made-up files and leave out reading the files and the model itself.

## Alternatives Considered

### Alternative A: Only refresh the list less often

*   **Pros**: A few lines.
*   **Cons**: Each refresh still freezes the window for about 1.6 s.
*   **Reason for Rejection**: Fewer freezes are still freezes.

### Alternative B: Only move today's code to the background

*   **Pros**: The window stays free.
*   **Cons**: The second look still keeps one core busy for minutes and shows its results late.
*   **Reason for Rejection**: It hides the waste.

### Alternative C: Also keep what was found in each text

*   **Pros**: A new habit or rule would take about 0.1 s to 0.2 s in place of 1.5 s for 440 files. The prototype confirmed this.
*   **Cons**: It rewrites five files of the code that decides, with a risk of other results, and saved findings need their own version check.
*   **Reason for Rejection**: For reading and the second look it gains almost nothing on top of this design. The 1.5 s no longer blocks the window. It stays possible later, inside `ListMaker`.

### Alternative D: Faster search code

*   **Pros**: Each decision gets faster.
*   **Cons**: The same risk as C.
*   **Reason for Rejection**: At one decision for each file, about 4 ms on average is small next to reading the file.

### Alternative E: Keep the cards in a database

*   **Pros**: Saves one card at a time.
*   **Cons**: A new format and a migration.
*   **Reason for Rejection**: Encoding 440 cards took 4 ms, off the main thread.

--------------------------------------------------------------------------------

## Non-Functional Requirements

*   **Privacy:** nothing new is saved and nothing goes online.
*   **Going back to 1.1.0:** the files on disk keep their format.
*   **Memory:** kept decisions share their texts with the cards. They are forgotten when a folder is removed or readings are forgotten.
*   **What you will notice:** cleared files now join the sort, so the number on the Sort button grows during the second look. Sort is off for a moment after a new rule or habit.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

All paths are under `app/mac/`. Each phase builds, passes all tests, and records its numbers in [1.1.0-issues.md](../testing/1.1.0-issues.md).

### Phase 1: Measure, and two small fixes

#### 1. `App/Code/Shots.swift`, `App/Code/Brain.swift` (Modify)

*   **Type / Scope**: Walk-through (`TidyFiles --shots`)
*   **Proposed Changes**: a stall meter: a background thread asks the main thread for an answer every 5 ms and keeps the longest wait. `many` also writes long texts and logs the longest wait for the steps in "Checks for each journey" below. The test is in `App/Code/Speed.swift`. In this test only, `AppleModel.state` is ready and `AppleModel.facts` gives `kind: "invoice"` after 100 ms, which clears a file with no other sign.

#### 2. `Engine/Sources/TidyEngine/Tray.swift`, `Engine/Tests/TidyEngineTests/TrayTests.swift` (Modify)

*   **Type / Scope**: Fix for issue 10
*   **Proposed Changes**: `makeTray` carries over only `byHand` items from `before`. Test: a file that a model answer or a new rule clears is on; a file changed by hand keeps its folder, name and switch.

#### 3. `App/Code/AppModel.swift` (Modify)

*   **Type / Scope**: Fix for the slow click
*   **Proposed Changes**: `replan` goes through `shelf.all` only when `rules` or `memory.papers` changed. `lookCloser` and `arrive` label a card again after a new answer, before `shelf.put`. `finish` copies the memory, learns into the copy, makes `bayes` from the copy, and only then assigns the copy to `settings.memory`.

### Phase 2: ListMaker

#### 4. `Engine/Sources/TidyEngine/ListMaker.swift` (Create)

*   **Type / Scope**: Swift
*   **Proposed Changes**:

    ```swift
    public actor ListMaker {
        public struct Order: Sendable {
            public var root: String, cards: [Card], context: Context, number: Int
            public var copies: [CopySet], leaveOut: Set<String>, before: [TrayItem], existing: [String]
        }
        public private(set) var decided = 0                       // for tests
        public func decide(_ cards: [Card], _ c: Context, _ number: Int) async throws -> [String: Suggestion]
        public func list(_ o: Order) async throws -> [TrayItem]   // decide, makeTray, settle
        public func forget(under root: String?)                   // nil: everything
    }
    ```

    `makeTray` gets a parameter `decide: ((Card) -> Suggestion)? = nil`; without it, `suggest` is used. So there is one version of the list code. `list` calls `settle` outside the actor. A cancelled task throws `CancellationError` at its next pause. A pass that was running during `forget` keeps nothing.

#### 5. `Engine/Sources/TidyEngine/Library.swift` (Modify)

*   **Type / Scope**: Swift
*   **Proposed Changes**: `struct DecisionInput: Hashable`, made from a card: name, ending, group, creation date, `Reading`, model answer. `Prefs.context` sets `today`. And:

    ```swift
    /// Changes the card at this path if it is there and still has this input. Never inserts.
    @discardableResult public mutating func update(_ path: String, ifSame: DecisionInput, _ change: (inout Card) -> Void) -> Bool
    ```

#### 6. `App/Code/AppModel.swift` (Modify)

*   **Type / Scope**: Swift
*   **Proposed Changes**: the context with its number; `Desk.cards`, `Desk.revision` and one function for list changes, used by `change`, `leaveOut`, `arrive`, `read`, `sort`, `finish`, `undo`, `perform`, `changed`, `remove` and `forgetReadings`; the reading number; the check in `sort`. `plan`, `replace` and `replan` ask `ListMaker`. `took` and the quick files in `read` no longer decide: the list does it, and labels go to the shelf when it is shown. `indexAll` asks `ListMaker` in its batches. `arrive` and `hear` keep their single decision. `follow` moves the current shelf card. The background label pass keeps `Desk.epoch` in step, so a sorted page does not lose its result and Undo button. `Intents.swift` needs no change, because `sort` waits.

#### 7. `App/Code/SortPage.swift`, `App/Localizable.xcstrings` (Modify)

*   **Type / Scope**: SwiftUI, translations
*   **Proposed Changes**: Sort is off with "Updating the list" while the list is older than the context.

#### 8. `Engine/Tests/TidyEngineTests/ListMakerTests.swift` (Create)

*   **Type / Scope**: Unit tests
*   **Proposed Changes**:
    *   One model answer causes one decision; 440 files read in steps cause 440.
    *   After a few hundred random changes (texts, answers, rules, habits, names, settings, edits), the list equals one made from nothing with `makeTray` and `settle`.
    *   A new rule, a new day and a new text each renew decisions. A new label or search vector does not.
    *   `Shelf.update` ignores a card that was removed, moved, or given a model answer in the meantime.
    *   A short request finishes while a long pass is still running.
    *   A "leave alone" rule switched on and off again gives the first list back.
    *   A cancelled `list` throws and gives no list.

The rename window and its buttons (`renameTray` in `Browse.swift`, `SearchPage.swift` and `SmallWindows.swift`) use other settings and only the files you picked. They and `carryOut` stay as they are; the stall meter does not cover them.

### Phase 3: Second look and the open list

#### 9. `App/Code/AppModel.swift`, `App/Code/MainApp.swift`, `App/Code/Sheets.swift`, `App/Code/SortPage.swift`, `App/Localizable.xcstrings` (Modify)

*   **Type / Scope**: Swift, SwiftUI, translations
*   **Proposed Changes**: "Second look" above; the fixed rows; the ordered writer; all three branches of `applicationShouldTerminate` stop the loops, save and wait. If the save takes more than 5 s, the app quits anyway.

### Phase 4: Pictures and scrolling

#### 10. `App/Code/Thumbs.swift` (Modify)

*   **Type / Scope**: SwiftUI
*   **Proposed Changes**: the byte limit, the redrawn crop and asking again for dropped pictures. Then a recording in Instruments while scrolling. Its result goes into the issue list, and fixes get their own plan.

The two small texts of the issue list (issues 7 and 8) are separate changes and can go first.

### Checks for each journey

All run in the walk-through with 440 made-up files, at least 150 of them unclear, and 5,000 extra remembered cards. Each step logs its longest main-thread wait.

| Journey | Check | From phase |
| --- | --- | --- |
| Reading | Wait under 100 ms | 2 |
| CUJ 1 | "To check" opens during the second look: wait under 100 ms. Its rows and their order are the same after 20 answers. | 2, rows in 3 |
| CUJ 2 | A folder is chosen twice for the same kind, so a habit is learned: wait under 100 ms, and the other files follow. | 2 |
| CUJ 3 | A "leave alone" rule is added and `sort` is called at once: no such file moves. The same with the Shortcut's call. | 2 |
| CUJ 4 | `sort` is called while answers arrive: the moved files, folders and names are those of the list before the call. Undo brings all back. | 2 |
| CUJ 5 | After 75 answers the app's quit steps run. The saved cards hold 75 answers. | 3 |

### What was built differently

*   The background pass over all labels runs only when a "leave alone" rule or the learned words change, and it rests in Low Power Mode or when the Mac is hot. In the first test it used most of a core for a minute on battery.
*   The second look does not rest in Low Power Mode, because someone is looking at that folder. 1.1.0 did not rest either.
*   The results are in [1.1.0-issues.md](../testing/1.1.0-issues.md).

### Verification Plan

*   **Unit tests**: `swift test --package-path app/mac/Engine` after each change.
*   **Walk-through**: the stall meter before Phase 1 and after each phase. Phase 2 passes only if every step marked 2 stays under 100 ms.
*   **On a normal Mac**: the 1.1.0 recording again with the same steps, after Phases 2 and 4.
*   **Not covered by tests**: how scrolling feels, and the speed of the real model. Both need a person at a Mac.

--------------------------------------------------------------------------------

*Drafted with EGM*
