# Code Projects: find and clear rebuildable folders and old worktrees

*   **Author:** nishantattrey07
*   **Status:** Proposed
*   **Date:** 2026-12-22
*   **Folder list with sources:** [developer-cleanup-folders.md](developer-cleanup-folders.md)

--------------------------------------------------------------------------------

## Overview

TidyFiles sorts loose files on a Mac. This design adds one page, **Code Projects**, for the other thing that fills a developer's disk: folders that tools made and can make again, such as `node_modules`, `target` and `.next`, and Git worktrees that nobody uses any more.

The person picks the folders where their code lives. The page shows each project, how much of it is the person's own work and how much can be rebuilt, split by language. The person ticks what they want gone, sees a preview, and TidyFiles moves it to the Trash. One press of Undo puts it back.

Words used here:

*   **Rebuildable folder:** a folder whose content a documented command can make again from files that stay in the project.
*   **Rule:** one row of the folder list. It says which folder, how to recognise it, what rebuilds it and what could be lost.
*   **Worktree:** a second working copy of one Git repository, in its own folder, made with [`git worktree`](https://git-scm.com/docs/git-worktree). Coding agents make many of them.
*   **Worktree record:** the small folder that Git keeps inside the main repository (`.git/worktrees/<name>`) for each worktree. It holds the worktree's position (`HEAD`), its staging area (`index`) and its path.
*   **Mover:** the part of TidyFiles that makes every change on disk. It writes a journal line before each step, never overwrites, and can undo a run (`app/mac/Engine/Sources/TidyEngine/Mover.swift`).

## The Problem

A few old projects can hold tens of gigabytes of installed packages and build output. macOS shows this as "Documents" or "System Data", so the person cannot see where it is. Tools for this exist, and many of them decide by folder name and then erase for good. Eleven were read for this design, with their bug reports. Three failures come back again and again:

1.  **A name is not proof.** A tool that looks only for `dist` or `node_modules` deletes a folder that another app needs, or one that holds something unique. Examples: a sweep of the home folder broke an editor's own language server ([kondo #191](https://github.com/tbillington/kondo/issues/191)); a Rust `target` folder held the only copy of a program's signing key ([Mole #1551](https://github.com/tw93/Mole/issues/1551)).
2.  **Erased means gone.** People asked for the Trash in [npkill #60](https://github.com/voidcosmos/npkill/issues/60) and [Mole #1373](https://github.com/tw93/Mole/issues/1373).
3.  **"Safe to delete" is a guess for worktrees.** `git worktree remove` refuses when there are uncommitted changes, but it deletes ignored files such as `.env` without a word. This was tested for this design with Git 2.43.

## Goals

*   Find rebuildable folders for every language and tool in the [folder list](developer-cleanup-folders.md), and offer only a folder that passes all of its checks.
*   Show every byte of the chosen folders once: rebuildable, own files, Git history, worktrees or other, and split by language.
*   Show every worktree of every repository found, with facts about its work, and never call one "safe".
*   Move only what the person ticked and confirmed, only to the Trash, and undo it in one press.
*   Leave a folder where it is if a new reason against moving it appeared between the look and the move.
*   Use no network. Read no file content except the marker files that a rule names.

## Non-Goals

*   No permanent delete, and TidyFiles never empties the Trash.
*   No scan of the whole disk or the home folder.
*   No look outside the chosen folders, except at the fixed places in the list of shared caches, and there only after a press.
*   No loss of Git commits or stashes, and nothing on a remote. A branch is put away, never deleted.
*   No automatic or scheduled clean-up.
*   No running of build or install commands. The page shows them; the person runs them.

## Open Questions

*   **Undo without Full Disk Access:** macOS guards `~/.Trash`. It is not known whether an app without Full Disk Access may rename its own item back out of it. A test app on GitHub's Mac could, four times out of four, but that machine gives every program Full Disk Access, so the test proves nothing about a normal Mac. The design works either way (see "Undo"), and the first real test on a normal Mac answers it.

## Critical User Journeys (CUJs)

### CUJ 1: Free space from projects that are not in use

*   **Given**: `~/code` holds 12 projects, 9 not touched for 60 days, and the person has added `~/code` to Code Projects.
*   **When**: they open the page, filter to "Not touched for 60 days", press **Select All Ready**, look at the preview and press **Move to Trash**.
*   **Then**: each ticked folder is in the Trash, no other file changed, History has one run called "Cleared from code projects", and the message says how much space returns when the Trash is emptied.

### CUJ 2: Change of mind

*   **Given**: the run of CUJ 1 is in History and the Trash was not emptied.
*   **When**: they press **Undo**.
*   **Then**: every folder is back at its old path with the same content. If a folder was rebuilt in the meantime, it stays as it is, and the old copy stays in the Trash with a line that says so.

### CUJ 3: A folder that looks rebuildable but is not

*   **Given**: a project whose `dist` folder is committed to Git, and a Rust `target` folder with `deploy/my-program-keypair.json`.
*   **When**: the page lists them.
*   **Then**: both say **Keep** with the reason, and neither can be ticked.

### CUJ 4: Clear old worktrees

*   **Given**: a repository with four worktrees: one clean and already in the main branch, one with commits that are not on a remote, one with uncommitted changes, one with its own `.env`.
*   **When**: they open the worktree list.
*   **Then**: the first is **Ready**, the second is **Check first** ("3 commits are only on this Mac. They stay in the repository."), and the last two are **Keep**. After a worktree goes to the Trash, its record stays in Git, locked, until the person presses **Tidy Record**. So Undo gives back a working worktree.

### CUJ 5: See where the space goes

*   **Given**: at least one folder was read.
*   **When**: they look at the top of the page.
*   **Then**: a bar and a list show each language with two numbers, own files and rebuildable, and the parts add up to the total of the chosen folders.

## Technical Plan (Architecture)

### How the parts connect

```mermaid
flowchart LR
    subgraph App["App (SwiftUI)"]
        Page["ProjectsPage<br/>list, ticks, preview"]
        Model["ProjectsModel<br/>state of the page"]
    end
    subgraph Engine["TidyEngine (no UI, tested on Linux and macOS)"]
        Scan["DevScan<br/>walk, evidence, sizes, languages"]
        Rules["DevRules<br/>the folder list as data"]
        Git["GitReader<br/>asks Git, read-only"]
        Trees["Worktrees<br/>facts and labels"]
        Mover["Mover<br/>journal, Trash, undo"]
    end
    Page --> Model
    Model --> Scan
    Scan --> Rules
    Scan --> Git
    Scan --> Trees
    Trees --> Git
    Model -->|"ticked and confirmed"| Mover
    Mover -->|"check again, just before each move"| Scan
    Mover --> Trash[("Trash")]
```

Only Mover moves things. `GitReader` writes in two places, both inside Git's record of one worktree that TidyFiles moves: it locks the record before the move, and it unlocks or removes it later. See "What happens to Git's record".

### From folder to label

```mermaid
flowchart TD
    A["Folder with a known name<br/>or a known file inside"] --> B{"Marker file beside it and<br/>evidence inside it?"}
    B -- no --> X["Not listed.<br/>Counted as own files."]
    B -- yes --> C{"Tracked by Git, a link, a key or a<br/>state file inside, unsaved work in a clone inside,<br/>or Git could not answer?"}
    C -- yes --> K["Keep: shown with the reason,<br/>cannot be ticked"]
    C -- no --> D{"Not ignored by Git, no Git, no lock file,<br/>a database inside, a program is running in<br/>the project, or the rule itself says so?"}
    D -- yes --> W["Check first: ticked one by one,<br/>with the reason"]
    D -- no --> R["Ready: can be ticked,<br/>part of Select All Ready"]
```

The label is a function of facts, `label(facts) -> (state, reasons)`, with no disk access. Tests cover it as a table.

### Finding projects

The walk starts at each chosen folder and goes down without following links and without leaving the disk.

*   **Project:** a folder with a `.git` entry. Without Git, the highest folder that holds a marker file. A repository inside another project is its own project.
*   **Skipped:** `Library` at the top of a home folder, app bundles and other packages, and hidden folders. Exceptions are the hidden folders that a rule names, `.git` (measured as Git history), and folders that Git lists as worktrees.
*   **Found folder:** the walk measures it and does not look for more projects or rules inside it.
*   **Refused as a chosen folder:** everything that `badRoot` in `Scan.swift` refuses today (the home folder, system folders, `/opt`, packages), and `/Users`, `/Volumes` and anything inside `~/Library`. The message is "Choose the folder that holds your projects, not your whole home folder." A folder inside a chosen one is refused too. A folder that holds a chosen one replaces it. So nothing is counted twice.
*   **Real paths:** each chosen folder and each path from Git goes through `realpath(3)` once, before it is stored or compared. A chosen folder may be a link; a link inside it is not followed.

The walk uses `fts(3)` with `FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV` on macOS, and `opendir` with `lstat` on Linux, where Swift has no `fts`. Both feed the same code. The same test app on GitHub's Mac read 80,000 small files in 0.07 seconds with a warm cache. Two projects are read at a time, at low priority, and results appear project by project. Nothing about the scan is saved; the page reads again when it opens and the last read is older than ten minutes.

### Recognising a folder

A rule matches only when **all** of these hold:

1.  The folder has the rule's name. CMake is the exception: any folder with `CMakeCache.txt` inside and no `CMakeLists.txt` inside.
2.  A marker file of the rule is beside it (`package.json` for `node_modules`), or the rule needs none because the inside evidence is unique (`pyvenv.cfg`).
3.  The evidence inside is there, when the rule names some (`CACHEDIR.TAG` or `.rustc_info.json` for `target`).

When two rules match one folder, the first in table order wins. The rows for "Other build tools" are last. So a `dist` that does not look like Vite's output falls through to that row, which is never Ready.

### Questions for Git

Git answers what no folder name can. `GitReader` runs the real Git and only reads.

| Question | Command | Use |
| --- | --- | --- |
| Is anything in it committed? | `ls-files -z -- :(top,literal)<path>…` | Any answer means **Keep** |
| Does Git ignore it? | `check-ignore -z --stdin`, with plain paths from the repository's top. Exit 1 means "none" | No means **Check first** |
| Which worktrees exist? | `worktree list --porcelain -z` | The worktree list |
| Is this folder really that worktree? | `rev-parse --git-common-dir` in it, and its `.git` is a file | If not, it is not listed as a worktree |
| What is uncommitted? | `status --porcelain=v2 --branch -z --untracked-files=normal` | **Keep** |
| Did someone tell Git to look away from a file? | `ls-files -v -z`: a tag `S` or in lower case, and the file exists | **Keep**: `status` does not show edits in these files |
| Which ignored files are there? | `ls-files --others --ignored --exclude-standard --directory -z`, then a walk of each folder in the answer | Finds `.env`, keys and local data at any depth |
| How many commits are only here? | `rev-list --count HEAD --not --remotes` | **Check first** |
| Is a commit on any branch or tag? | `for-each-ref --contains <commit> --count=1 refs/heads refs/tags refs/remotes` | None means **Keep** |
| Is the work in the main branch? | `merge-base --is-ancestor`, then `merge-tree --write-tree`. Exit 1 means no | A fact in the row, never a label |
| When was the last commit? | `log -1 --format=%ct` | "Last worked on" |

How it is run:

*   **Which Git:** the path in `/var/db/xcode_select_link` + `/usr/bin/git`, then `/Library/Developer/CommandLineTools/usr/bin/git`, `/opt/homebrew/bin/git`, `/usr/local/bin/git`, then the Xcode app's own. Never `/usr/bin/git`: on a Mac without developer tools it opens an install window. On Linux, for tests, `/usr/bin/git` is used. With no Git on the Mac, a project that has a `.git` is **Keep**, because nothing can show what is committed; worktrees are not listed; and the page says why in one line.
*   **Settings for each call:** `GIT_OPTIONAL_LOCKS=0`, `GIT_TERMINAL_PROMPT=0`, `LC_ALL=C`, `GIT_NO_LAZY_FETCH=1`, `-c core.fsmonitor=false`, `-c core.hooksPath=/dev/null`, `-c protocol.allow=never`, `-c maintenance.auto=false`, `-c gc.auto=0`. The protocol setting matters: in a partial clone, a plain read can download missing files.
*   **Folders that ignore themselves:** new Python environments, pytest, mypy, Ruff and uv put a `.gitignore` with only `*` inside the folder. `check-ignore` then says no for the folder itself. Such a folder counts as ignored.
*   **One bad path ends a whole `check-ignore` call.** When a call for many paths fails, each path is asked alone.
*   **`merge-tree` writes objects.** They go to a temporary folder with `GIT_OBJECT_DIRECTORY`, and the repository is given as `GIT_ALTERNATE_OBJECT_DIRECTORIES`. The repository does not change.
*   **Time limit:** 20 seconds a call. A timeout, an error or an answer that cannot be read counts as "Git could not answer", which is **Keep**.

### Labels for folders

First match wins from the top. All reasons are shown.

| State | Reason |
| --- | --- |
| Keep | It is a link to another place |
| Keep | Files in it are committed to Git |
| Keep | It holds a key: `*-keypair.json`, `*.p12`, `*.pfx`, `*.p8`, `*.keystore`, `*.jks`, `*.pem`, `*.key`. Not for folders of installed packages, which ship their own test keys |
| Keep | It holds a file that the rule names as yours: a Terraform state file in `.terragrunt-cache`, `export_credentials.cfg` in `.godot` |
| Keep | It holds a Git repository. In a folder where the tool itself makes clones (SwiftPM, Carthage, Mix), only a clone with uncommitted changes, a stash, or commits on no remote and no tag counts |
| Keep | Part of it is only in iCloud or another cloud drive |
| Keep | Git could not answer, or a part of it could not be read |
| Check first | Git does not ignore it |
| Check first | There is no Git here, so nothing shows whether you put your own files in it |
| Check first | No lock file or package list, so a rebuild can bring other versions |
| Check first | A program works in this project now: its name. Shells do not count |
| Check first | It holds a database (`*.sqlite`, `*.sqlite3`, `*.db`, `*.db3`, `*.mdf`) or a settings file (`.env*`). Not for installed packages, and not for a database that the rule names as the tool's own |
| Check first | The rule says so: .NET `bin`, Android and Flutter outputs, CMake options, long re-imports, a `dist` or `build` that the project's own script makes |
| Ready | None of the above |

Edits made by hand inside `node_modules` cannot be found in a way that works for npm, pnpm, Yarn and Bun, so the page does not pretend to check. The preview says for each folder of packages: "Edits made by hand inside it are lost."

### Worktrees

The main working copy is never offered. The reader asks Git for the list, so worktrees in hidden folders and outside the chosen folders appear too. One outside the chosen folders is shown with **Add Its Folder** and cannot be ticked.

| State | Reason |
| --- | --- |
| Keep | Uncommitted or untracked files (count), or edited files that Git was told not to look at |
| Keep | A merge, rebase, cherry-pick, revert or bisect is not finished |
| Keep | Git has it locked, with the lock's reason |
| Keep | It is not on a branch, and its commit is on no branch, tag or remote |
| Keep | It has its own secret or data file at any depth: `.env*` (not `.env.example`, `.env.sample` or `.env.template`), a key or a database from the lists above, and the main copy has no file with the same path and content. Folders of installed packages are left out |
| Keep | A rebuildable folder in it is **Keep** |
| Keep | It has submodules, or another repository or worktree is inside it |
| Keep | A program works in it now, or Git could not answer |
| Check first | Commits that are on no remote (count). They stay in the repository after the worktree goes |
| Check first | Other ignored files that no rule knows (first three names), or a rebuildable folder in it that its rule marks Check first |
| Check first | A shell is open in it |
| Ready | None of the above |

Each row also shows facts that do not change the label: branch, size, last worked on, and "Everything here is in main" or "Not in main yet". For the second fact, the main branch is `refs/remotes/origin/HEAD`, else `main`, else `master`. When `merge-tree` of main and the branch gives the same tree as main, the work is in main even after a squash merge.

**What happens to Git's record.** Moving the folder to the Trash leaves the record, and Undo needs it: without the record, the folder that comes back is broken, and `git worktree repair` does not fix it. But Git clears such records by itself. Its automatic clean-up removes the record of a missing worktree when the worktree's own index is older than three months ([`gc.worktreePruneExpire`](https://git-scm.com/docs/git-config#Documentation/git-config.txt-gcworktreePruneExpire)). Old worktrees are the ones this page is for, so this can happen minutes after the move. All of this was tested with Git 2.43.

So the order is:

1.  `git worktree lock --reason "In the Trash, moved by TidyFiles" <path>`. If this fails, the worktree does not move. If the move fails, the lock is taken off.
2.  Mover moves the folder.
3.  Undo puts the folder back and takes the lock off. Git then works in it as before.

While the record exists, Git refuses to delete the worktree's branch. So the page lists **Left-over records**, worktrees that Git knows and whose folder is gone:

*   **Moved by TidyFiles** (the lock has the reason above): **Tidy Record** unlocks it and runs `git worktree remove <path>` for that one record. It appears when the folder is not in the Trash any more. When macOS does not let TidyFiles look in the Trash, it appears with the question "Is it still in the Trash? After this, putting it back gives a broken worktree."
*   **All others** are only shown, with the command to copy. The folder may be on a disk that is not connected, or moved by hand, and then the record is what repairs it.

`git worktree prune` is never used, because it removes every such record at once.

### Sizes

*   **Size on disk** is `st_blocks × 512`, not the length of the file.
*   **Hard links:** pnpm and Cargo give one file several names. A file counts for a folder only if all of its names are inside that folder. The rest is shown as "shared with a package store, stays on the disk". For the totals of the page, each file counts once.
*   **APFS clones and snapshots:** macOS can share blocks between copies, and there is no cheap way to see it. So the page says "up to 4.2 GB".
*   Space returns when the Trash is emptied. The message after a run says so.

### Space by language

Each file falls in exactly one part: a found folder (its rule's language), Git history, a worktree, own files (language by extension) or other. Own files are code only: pictures, data and documents are "Other files". JavaScript and TypeScript are one language, because they share their folders. The table of extensions is in `DevLanguages.swift`.

### The move

```mermaid
sequenceDiagram
    actor P as Person
    participant M as ProjectsModel
    participant V as Mover
    participant S as DevScan
    participant D as Disk
    P->>M: tick, preview, Move to Trash
    M->>V: run(steps, check)
    V->>D: write the whole plan to the journal
    loop each folder
        V->>D: journal "start"
        V->>S: check(step): same folder, same evidence, Git, programs
        alt something changed
            V->>D: journal "fail" with the reason, leave it
        else the same
            V->>D: move to the Trash
            V->>D: journal "done" with the place in the Trash
        end
    end
    V-->>P: "Moved 12 folders. Up to 4.2 GB returns when you empty the Trash." Undo
```

*   A folder step is marked in the journal (`folder: true`). Mover refuses a folder in a step without the mark, and a file in a step with it.
*   For a file, Mover compares size and date. For a folder, both change for harmless reasons, so it compares the folder's number on disk (inode) and runs the full check again. A reason that the person did not see stops that step, even when the label is the same. For a worktree, a changed `HEAD` stops it too.
*   When a worktree and a folder inside it are both ticked, only the worktree moves.

### Undo

For a folder, Undo looks in this order:

1.  **The old path.** If the same folder (same inode) is there, the person already put it back in Finder. The step becomes "undone" and nothing moves. If another folder is there, it was rebuilt: nothing moves, and the line says "It was rebuilt since. The old one is still in the Trash." Files get a name such as "report (back 2)"; a folder never does, because `node_modules (back 2)` helps nobody.
2.  **The project folder.** If it is gone, nothing moves and nothing is created: "Its project folder is not there any more. Put that back first." This keeps an undone `node_modules` from taking the place of a worktree that is also in the Trash.
3.  **The Trash.** The folder is renamed back with the exclusive rename that Mover uses for files.
4.  **No access to the Trash.** The line says "macOS did not let TidyFiles take it back. Open the Trash, right-click it and choose Put Back", with a button that opens the Trash. Finder's Put Back is [reported](https://developer.apple.com/forums/thread/773997) to work only for the first of several items that an app trashed in quick succession. So when TidyFiles cannot list `~/.Trash`, it waits two seconds between folders.

After a stop in the middle (a crash or a power cut), `recover` compares inodes: if the folder at the old path is not the one that was moved, the move did happen. When the journal does not know the place in the Trash, it looks for the inode there.

### The page

**Code Projects** is a row in the sidebar under Browse. From top to bottom:

1.  **Heading and total:** "Your code takes 38 GB. **21 GB can be rebuilt.**"
2.  **Chosen folders:** a pill for each, with remove, and **Add Folder**. When there are none, the page explains itself and offers the usual places that exist (`~/Developer`, `~/code`, `~/Projects`, `~/dev`, `~/src`, `~/workspace`, `~/repos`). Nothing is read before a press.
3.  **By language:** one bar with a part for each language, and a row for each: own files and rebuildable. A press on a row filters the list.
4.  **Projects:** name, languages, last worked on, own size, rebuildable size. A row opens to its folders: name, size, state, the reason, the rebuild command with Copy, and what you would lose. Filters: age (any, 30, 60, 180 days). Sort: size, age, name.
5.  **Worktrees:** grouped by repository, then **Left-over records**.
6.  **Bottom bar**, when something is ticked: count, size, **Clear Ticks** and **Move to Trash**, which opens the preview.

The state is a word and a shape, not only a colour. All of it works with the keyboard: arrows move, space ticks, return opens a row, ⌘⌫ opens the preview.

### What we copy and what we do differently

| Tool | What it does well, and we copy as an idea | What we do differently, and why |
| --- | --- | --- |
| [npkill](https://github.com/voidcosmos/npkill) | Live list with sizes, warning on folders that apps own | Marker, evidence and Git instead of a name; Trash instead of `rm -rf` |
| [kondo](https://github.com/tbillington/kondo) | Project first, then its folders; filter by age | Evidence inside the folder too; the home folder is refused |
| [Mole](https://github.com/tw93/Mole) | Asks Git what is committed; looks for keys; says worktrees cannot be judged "safe" | A window with a reason for each folder; worktrees can go to the Trash because Undo works |
| [cargo-sweep](https://github.com/holmgr/cargo-sweep) | Knows one tool deeply | All languages, whole folders |
| [ClearDisk](https://github.com/bysiber/cleardisk), [TidyDisk](https://github.com/prateekcode/tidydisk), [TidyBug](https://github.com/xeveio/tidybug), [pumu](https://github.com/CarlosEduJs/pumu) | Mac look; counts hard links once | No shared caches yet; no app data |
| [wtkill](https://github.com/ohernandezdev/wtkill), [stalewood](https://github.com/retif/stalewood), [agent-gc](https://github.com/williamjeong2/agent-gc) | List worktrees with size, age and merge state; lock those with secrets | No `--force`; looks for keys at any depth; finds squash merges; the record stays and is locked, so Undo works |

No code is copied. Mole and TidyBug are GPL; TidyFiles is MIT.

### Shared caches

Tools also keep downloads and build data for all projects together, for example `~/.npm/_cacache` or Xcode's DerivedData. The [folder list](developer-cleanup-folders.md#shared-caches) has 21 of them, each with its page.

*   **Only when asked.** The part says what it will look at. It reads nothing before the person presses **Look**, and that press counts for that time only.
*   **Only those places.** The paths are fixed. A cache that a tool keeps somewhere else is not found, and the page says so.
*   **Same labels.** Check first when a program that uses the cache is running, or when the row has a warning (Maven's folder can hold packages that exist nowhere else).
*   **Two are never moved.** The pages of uv and pnpm say that the tool itself has to clear its store, because other files point into it. The page shows the command to copy.
*   **Same move.** Trash, one more check, History, Undo. For Mover, the parent folder of each cache is the allowed place, and nothing else is.

### Unfinished work

A list of projects with work that is only on this Mac: files that are not committed, commits that are on no remote (with the names of the branches), stashes, or no remote at all. A worktree has its own row for its files. It is a list to read; each row opens the project in Finder or Terminal. When Git cannot answer for a project, the row says so.

### Old branches

**Which ones.** Local branches whose work is in the main branch. Main is found as for worktrees. Left out: the current branch, main itself, names that teams keep (`develop`, `staging`, `release/*` and so on), any branch that a worktree uses, and any branch in the middle of a rebase or bisect. The page also says how many branches are not in main yet; they cannot be ticked.

| State | Reason |
| --- | --- |
| Ready | Every commit of the branch is in main |
| Check first | It came into main as one squashed commit, so its single commits are only on this branch |

**The way back.** A branch cannot go to the Trash. **Put Away** gives its last commit a second name in the same repository, `refs/tidyfiles/branches/1/<name>`, and takes the branch name away, both in one `git update-ref` transaction. It happens only if the branch is still at the commit that the person saw.

*   **How long it holds:** until the person puts it back. Git clears only commits that have no name, and these have one. The page says "Kept in the repository until you put it back."
*   **Why not `git branch -D`:** the commits of a squashed branch then have no name. Git keeps those for about two weeks ([`gc.pruneExpire`](https://git-scm.com/docs/git-gc)) and then they can go.
*   **Put Back** is the same transaction the other way. If a new branch has the name by then, nothing changes and the page says so.
*   The setting for the branch's remote stays, so a branch that comes back still knows it. Normal pushes do not send these names; `git push --mirror` does.
*   A remote is never asked and never changed.

`GitReader` therefore writes in one more place: these two names.

### Monthly reminder

Off until the person turns it on, and macOS then asks to allow notifications. When TidyFiles is running and 30 days have passed since the last time, it reads the chosen folders at low priority. If projects that nobody touched for 90 days hold 1 GB or more that can be made again, one notification says "5 projects you have not touched for 90 days hold 12 GB." A press opens the page with those projects. It ticks nothing and moves nothing. When there is less, it stays quiet for another 30 days.

### The page with these parts

The tabs are **Projects**, **Worktrees**, **Unfinished**, **Old Branches** and **Shared Caches**. The bottom bar counts folders. Branches have their own button in their tab, because they do not go to the Trash.

## Alternatives Considered

### Alternative A: Decide by folder name only

*   **Pros**: Very fast, and covers unknown tools.
*   **Cons**: This is the cause of the worst reports in the other tools.
*   **Reason for Rejection**: One lost signing key costs more than all the space found.

### Alternative B: Run each tool's own clean command (`cargo clean`, `mvn clean`)

*   **Pros**: The tool knows its own output best.
*   **Cons**: Needs every tool installed, runs project code (Gradle and npm scripts), and erases for good.
*   **Reason for Rejection**: It cannot be undone, and it runs code the person did not ask to run.

### Alternative C: Remove worktrees with `git worktree remove`

*   **Pros**: Folder and record go together, and Git checks for changes.
*   **Cons**: Erases for good, and deletes ignored files such as `.env` without a word.
*   **Reason for Rejection**: The Trash keeps a way back. The command is used only for a record whose folder is gone.

### Alternative D: Extend the existing Clean Up page

*   **Pros**: One place to clean.
*   **Cons**: Clean Up works on loose files in sorted folders. Its "old" and "large" lists make no sense for code, and sorted folders are not code folders.
*   **Reason for Rejection**: Two lists of folders with two meanings on one page confuse more than a second page.

### Alternative E: A plug-in file format for rules

*   **Pros**: People could add their own rules.
*   **Cons**: A wrong rule deletes work, and the file needs a parser, checks and a page.
*   **Reason for Rejection**: A Swift table is enough. A new rule needs a source and a test anyway.

--------------------------------------------------------------------------------

## Non-Functional Requirements

*   **Privacy:** no network. Names of projects stay in the journal on the Mac, as for files today. The journal never holds file content.
*   **Repositories are not trusted to be harmless:** hooks and the file-system monitor are off for each Git call. A Git filter set in a repository's own config (Git LFS, for example) can still run on `status`, as it does in any Git window.
*   **Memory:** no list of files is kept. Only files with more than one name are remembered while a folder is measured.
*   **Rollback:** an older version of TidyFiles ignores the list of code folders and drops it when it next saves its settings. They can read the journal, and they refuse to undo a folder step because they only move files. The folder then stays in the Trash.

### Additional Resources

*   [Elephant-Goldfish Model](https://github.com/google/elephant-goldfish-model), the method used for this document
*   [git-worktree](https://git-scm.com/docs/git-worktree), [CACHEDIR.TAG](https://bford.info/cachedir/)

### Future Improvements

1.  **Pack away a project:** clear it, compress it, and move it to a chosen disk or folder.
2.  **More caches:** simulators, Docker and Conda, through their own tools.
3.  **Rules by age:** "tick build output of projects older than 90 days" as a saved choice.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

Phases A to C leave the app as it is today, so each one builds and passes its tests. All paths are under `app/mac/` unless they start with `docs/` or `.github/`, or the text says otherwise.

### Phase A: Engine, looking only

#### 1. `Engine/Sources/TidyEngine/DevRules.swift` (Create)

*   **Type / Scope**: Swift, data
*   **Proposed Changes**:

    ```swift
    public enum DevKind: String, Codable, Sendable { case packages, build, cache }
    public struct DevRule: Sendable, Identifiable {
        public var id: String            // "node.modules"
        public var language: String      // "JavaScript and TypeScript"
        public var tool: String          // "npm, pnpm, Yarn, Bun"
        public var folder: String        // "node_modules", ".vercel/output"; "" when only `inside` decides
        public var beside: [String]      // any of these, "*" allowed; empty = no marker needed
        public var besideAll: [String]   // all of these
        public var inside: [String]      // any of these, "*" allowed; empty = no evidence needed
        public var notInside: [String]   // none of these
        public var kind: DevKind
        public var rebuild: String       // "npm ci"
        public var lose: String          // what could be lost, one sentence
        public var locks: [String]       // any of these in the folder's parent or above it, up to the project
        public var clonesInside: Bool    // the tool itself puts Git clones there
        public var caution: String?      // set = always at least Check first, with this reason
        public var cautionIf: [String]   // the same, but only when one of these is inside
        public var keepIf: [String]      // one of these at any depth = Keep
        public var ownData: [String]     // databases that the tool itself makes there
        public var source: String        // https address of the official page
    }
    public enum DevRules { public static let all: [DevRule]; public static func rebuild(_ r: DevRule, locks: Set<String>) -> String }
    ```

    One entry for each row of [developer-cleanup-folders.md](developer-cleanup-folders.md), in that order. `beside` for a two-part folder is looked up beside its first part. `rebuild(_:locks:)` turns `npm ci` into `pnpm install --frozen-lockfile`, `yarn install --immutable` or `bun install --frozen-lockfile` when that lock file is there, `npm install` when there is none, and picks `uv sync`, `poetry install`, `pipenv sync` or `pip install -r requirements.txt` for Python. The same file holds `Precious`, the one list of key, data and settings patterns for folders and worktrees.

#### 2. `Engine/Sources/TidyEngine/DevLanguages.swift` (Create)

*   **Type / Scope**: Swift, data
*   **Proposed Changes**: `public enum DevLanguages { public static func of(ext: String, name: String) -> String? }`, for about 50 languages, by extension and by whole name (`Dockerfile`, `Makefile`). `.h` counts as C, `.m` as Objective-C.

#### 3. `Engine/Sources/TidyEngine/GitReader.swift` (Create)

*   **Type / Scope**: Swift, runs Git
*   **Proposed Changes**: `public final class GitReader` with `init?(path: String? = GitReader.find())`, `static func find() -> String?`, and one function for each row of "Questions for Git". Each returns an optional; `nil` means "Git could not answer". `func run(_ dir: String, _ args: [String], input: Data? = nil, env: [String: String] = [:], ok: Set<Int32> = [0]) -> Data?` reads both pipes at the same time, stops the process after `limit` seconds (a property, 20), and refuses more than 32 MB of output. The table lists the exit codes that count as an answer. `lock(_:)`, `unlock(_:)` and `dropRecord(repo:path:)` are the only writers. `dropRecord` first makes sure that `lstat(path)` says `ENOENT` and that the lock has our reason. Each returns an error text or `nil`.

#### 4. `Engine/Sources/TidyEngine/DevScan.swift` (Create)

*   **Type / Scope**: Swift
*   **Proposed Changes**:

    ```swift
    public enum DevState: Int, Codable, Comparable, Sendable { case ready, check, keep }
    public struct DevReason: Hashable, Sendable { public var code: String; public var detail: String }  // the app turns codes into words
    public struct DevFolder: Identifiable, Sendable { path, rule: DevRule, own: Int64, shared: Int64, files: Int, inode: UInt64, state: DevState, reasons: [DevReason], rebuild: String }
    public struct DevProject: Identifiable, Sendable { path, name, hasGit: Bool, worktreeOf: String?, folders: [DevFolder], own: [String: Int64], other: Int64, history: Int64, lastWork: Date?, unreadable: Int }
    public struct FolderFacts { rule, isLink, hasGit, tracked: Bool?, ignored: Bool?, keys: [String], yours: [String], clones: Int, unsavedClones: Int, cloudOnly, unreadable, lockFound, data: [String], caution, programs: [String] }
    public final class DevScan {
        public init(git: GitReader?, programs: @escaping () -> [(name: String, folder: String)])
        public static func refuse(_ root: String, roots: [String], home: String) -> String?
        public func projects(in root: String, stopped: () -> Bool, found: (DevProject) -> Void)
        public static func label(_ f: FolderFacts) -> (DevState, [DevReason])
        public func check(_ folder: DevFolder, project: DevProject) -> String?   // nil = still as shown
    }
    ```

    `lastWork` is the newest of the last commit and the newest own file, without `.DS_Store`. `check` fails when the folder's inode differs, the rule no longer matches, or there is a reason code that was not shown. `tracked == nil` with `hasGit` is Keep; `hasGit == false` is Check first.

#### 5. `Engine/Sources/TidyEngine/Worktrees.swift` (Create)

*   **Type / Scope**: Swift
*   **Proposed Changes**: `public struct DevTree` (repo, path, branch, head, size, files, inode, lastWork, state, reasons, merged: Bool?, inRoots: Bool), `public struct DevRecord` (repo, path, branch, head, locked, onBranch), `public struct TreeFacts` (changed: Int?, hidden: Int, unfinished: String?, lock: String?, detachedAlone, secrets: [String], keepInside: [String], submodules, repoInside, programs: [String], shell, unpushed: Int?, unknownIgnored: [String], cautionInside: [String]), and `public final class Worktrees { init(git:scan:programs:) }` with `static func label(_:)`, `func trees(of repo: String, roots: [String]) -> (trees: [DevTree], records: [DevRecord])` and `func check(_ t: DevTree) -> String?`. `repo` is the main copy's real path; the caller asks once for each. A secret file is compared with the same path in the main copy byte by byte with `Disk.sameBytes`.

#### 6. `Engine/Tests/TidyEngineTests/ProjectsTests.swift` (Create)

*   **Type / Scope**: Unit tests, on Linux and macOS, with real Git and sample projects made in a temporary folder
*   **Proposed Changes**: for each rule, a sample that must match and one without its marker or evidence that must not; each row of both label tables; each byte counted once; hard links; a repository inside a project; a worktree in a hidden folder; a link to a folder; a name with a space, a quote, `*` and `é`; the refused roots; Git missing; Git that hangs (a script that sleeps); squash merge; a partial clone whose remote must not be asked; the repository's files are the same before and after a read. For worktrees: a key inside `target`, `config/.env` in an ignored folder, `skip-worktree` edits, another repository at a listed path, a worktree inside a worktree, a detached commit with a stash, a commit inside a dependency clone, a chosen folder that is a link.

### Phase B: Engine, moving

#### 7. `Engine/Sources/TidyEngine/Mover.swift` (Modify)

*   **Type / Scope**: Swift
*   **Proposed Changes**: `Step.folder: Bool = false`, `Op.folder`, and `folder: Bool?` in `Line`. `run` gets `check: (Step) throws -> Void = { _ in }`, called after "start" and before the act. A folder step may only be `.trash`; it compares inode, not size and date. `undo` for a folder follows the four steps of "Undo", logs `undoing` before the rename, and never makes a parent folder. `recover` compares inodes for folder steps, and looks in the Trash for the inode when `to` is empty. `EPERM` and `EACCES` on a path in the Trash give the Put Back text. `run` and `undo` get `after: (Op) -> Void`, which the app uses to lock and unlock worktree records. `run` gets `pause: Double = 0`, the wait between folder steps.

#### 8. `Engine/Sources/TidyEngine/Library.swift` (Modify)

*   **Type / Scope**: Swift
*   **Proposed Changes**: `Prefs.devRoots: [String] = []` and its line in `init(from:)`.

#### 9. `Engine/Tests/TidyEngineTests/MoverTests.swift` (Modify)

*   **Type / Scope**: Unit tests
*   **Proposed Changes**: a folder goes to the Trash and comes back with the same tree; a step without the mark refuses a folder; another folder with the same name is left; a check that fails leaves the folder and writes the reason; undo with the place taken moves nothing; a stop at each disk call, then `recover`, loses nothing; a worktree trashed and undone passes `git status`, also when its index is 100 days old and `git gc` ran in between; undo after Put Back; undo when the project folder is gone; stop after the move, rebuild, then `recover`.

### Phase C: The page

#### 10. `App/Code/ProjectsModel.swift` (Create)

*   **Type / Scope**: Swift, `@MainActor @Observable final class ProjectsModel`, held by `AppModel.projects`
*   **Proposed Changes**: roots, projects, trees, records, reading state, ticks, filters, language totals; `read()`, `stop()`, `tick(_:)`, `selectReady()`, `move()`, `dropRecord(_:)`. `programs()` uses `proc_listallpids` and `PROC_PIDVNODEPATHINFO`. `move()` calls `AppModel.perform`, which gets `check`, `pause` and `after` to pass on, so History, the message and Undo work as for other runs. One run for all chosen folders: `root` is the first, `also` the rest. In a step, `size` is the measured size, `mtime` and `inode` come from `stat`, and the note has the rule's id as `kind` and the project's name as `folder`.

#### 11. `App/Code/ProjectsPage.swift` (Create)

*   **Type / Scope**: SwiftUI
*   **Proposed Changes**: the page of "The page", with the existing `Scroll`, `Heading`, `panel()`, `QuietButton`, `MainButton`, `StoneShape` and `Tint`. `words(_ r: DevReason) -> String` has one localised sentence for each code.

#### 12. `App/Code/AppModel.swift`, `App/Code/MainWindow.swift`, `App/Code/Pages.swift` (Modify)

*   **Type / Scope**: SwiftUI
*   **Proposed Changes**: `Page.projects`; the sidebar row "Code Projects" with the icon `hammer`; the case in `PageView`; **Read again** calls `projects.read()`; the name of the run kind `code` in History, "3 folders" instead of "3 files", a folder icon in its rows; after an undo of kind `code`, read again. Runs of kind `code` stay out of Today, the sidebar count, the menu bar and the widget (`SmallWindows.swift`), which are about sorted files. The page gets a place in ⌘K (`SearchPage.swift`) and in the menu (`MainApp.swift`).

#### 13. `App/Code/Shots.swift`, `App/Localizable.xcstrings`, and `README.md` at the top of the repository (Modify)

*   **Type / Scope**: Walk-through, translations, documentation
*   **Proposed Changes**: the walk-through makes sample projects in its own support folder, opens the page, ticks, moves, undoes and compares; pictures in light and dark. Every new text in Hindi, Spanish, German and Japanese. A section in the README.

#### 14. `.github/workflows/mac-app.yml` (No change)

*   **Type / Scope**: Build
*   **Proposed Changes**: none. The workflow still runs only for `main`; the branch is built separately before it is merged.

### Phase D: Caches, unfinished work, branches and the reminder

#### 15. `Engine/Sources/TidyEngine/DevCaches.swift` (Create)

*   **Type / Scope**: Swift
*   **Proposed Changes**: the table of the folder list as `DevCacheRule`, `DevCaches.look(home:scan:)` and `DevCaches.check(_:_:scan:)`.

#### 16. `Engine/Sources/TidyEngine/Branches.swift` (Create)

*   **Type / Scope**: Swift, extension of `GitReader`
*   **Proposed Changes**: `oldBranches`, `putAway`, `putAwayBranches`, `putBack`, `work(_:)`, and `DevReminder` with `due` and `quiet`.

#### 17. `App/Code/ProjectsModel.swift`, `App/Code/ProjectsPage.swift`, `App/Code/ProjectsMore.swift` (Modify, Create)

*   **Type / Scope**: Swift, SwiftUI
*   **Proposed Changes**: the three new tabs, the reminder's switch, and its check once an hour while the app runs. `Prefs.devRemind` and `Prefs.devReminded` keep the switch and the last time.

#### 18. `Engine/Tests/TidyEngineTests/ProjectsTests.swift` (Modify)

*   **Type / Scope**: Unit tests
*   **Proposed Changes**: branches in main, squashed, open, current, in a worktree, in a rebase and with lasting names; put away, `git gc --prune=now`, put back, and a new branch with the same name; a branch that moved since; each kind of unfinished work; caches with links, with running programs and with neighbours that must stay; the limits of the reminder.

### Verification Plan

*   **Compilation/Build**: `swift build` in `app/mac/Engine` on Linux; the workflow on macOS.
*   **Unit Tests**: `swift test` in `app/mac/Engine`: the 53 tests of before and the new ones.
*   **E2E/Integration**: the walk-through on GitHub's Mac: move 10 sample folders and one worktree, undo, and compare a hash of the whole tree before and after.
*   **On a normal Mac**: one sample project, Move to Trash, Undo. This answers the open question.
*   **Measured**: time and memory for a sample folder of 200,000 files.

--------------------------------------------------------------------------------

*Drafted with EGM*
