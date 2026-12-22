# TidyFiles

TidyFiles helps you sort a crowded folder on your Mac. Choose a folder, review the suggested names and destinations, then approve the moves you want. File processing happens on your Mac, without an account.

## What you can do

- Give scans, photos and documents useful names based on their contents.
- Find a file by describing it, even if you forget its name.
- Group related files and review possible duplicates before cleaning up.
- Set rules for incoming files and undo moves from History.
- Keep private folders closed: paste a path in Settings, Folders, and TidyFiles never opens that folder, even inside one it keeps tidy.
- Clear the folders that build tools can make again from your code projects.

## Code projects

Open **Code Projects** and add the folder that holds your code. TidyFiles looks only there. It shows:

- **Projects:** folders such as `node_modules`, `target`, `.next`, `.venv` and `build`, for 21 groups of languages, and the space that each language uses.
- **Worktrees:** the work in each one that is not committed or not on a remote.
- **Unfinished:** changes, commits and stashes that are only on this Mac.
- **Old Branches:** branches whose work is already in the main branch. **Put Away** hides one and keeps its commits until you put it back.
- **Shared Caches:** downloads of tools such as Xcode, npm, Cargo and Gradle. TidyFiles looks at them only when you ask.

A name alone proves nothing, so each folder gets a label:

- **Ready:** the project shows which tool made the folder, Git ignores it, and it holds no key, no database and no file of your own.
- **Check first:** something in it may matter to you. TidyFiles says what.
- **Keep:** Git tracks files in it, or it holds a key, a database or a repository. You cannot select it.

You select, look at a preview, and then folders move to the Trash. Nothing is deleted, and **Undo** puts them back while they are in the Trash. The space comes back when you empty it. [The design](docs/designs/developer-cleanup.md) and [the list of folders with their official sources](docs/designs/developer-cleanup-folders.md) explain each rule.

## Build from source

Use an Apple silicon Mac with Xcode 26, Git and CMake. The app requires macOS 15 or later. Some features require macOS 26.

From the repository root, build the Hindi OCR helper once. This downloads Tesseract and Leptonica.

```sh
app/mac/Vendor/build-tesseract.sh
open app/mac/TidyFiles.xcodeproj
```

In Xcode, select the **TidyFiles** scheme and **My Mac**, then choose **Product → Run**. To try sorting without touching personal files, use copies of the sample files in `app/mac/Practice`.

## Run the engine tests

The engine tests run independently of the app and OCR helper:

```sh
swift test --package-path app/mac/Engine
```

## Third-party software

Hindi OCR uses Tesseract and tessdata (Apache 2.0) and Leptonica (BSD 2-Clause). Their [license notices](app/mac/App/Resources/) are also available in **Settings → About**.

## License

TidyFiles is available under the [MIT License](LICENSE). Third-party components retain their own licenses.

## GitHub Actions

The **Mac app** workflow runs on pushes to `main` that change `app/mac/` or the workflow itself. It builds the app, runs engine tests and UI walkthroughs, and packages a disk image.

To install a build, open **Actions → Mac app**, select a successful run and download **TidyFiles-app** under **Artifacts**. Unzip it, open `TidyFiles.dmg` and drag TidyFiles to Applications.
