# Code Projects: folder list

The list behind [developer-cleanup.md](developer-cleanup.md). Each row was checked against the official page in its last column on 2026-12-22. TidyFiles offers a folder only when its row matches and the checks in the design pass.

**57 folders, 21 language groups.**

How to read it:

*   **Beside it:** one of these must be in the same place as the folder. **Inside it:** one of these must be inside.
*   **Lock file:** without one of these, the folder is Check first, because a rebuild can bring other versions.
*   **Always Check first:** the folder is never part of Select All Ready.
*   **Kind:** keys and databases are looked for in build output and caches. Installed packages ship their own test keys.
*   **Terraform:** `.terraform/terraform.tfstate` holds only backend settings, so it does not count as a state file.

## Covered

### JavaScript and TypeScript

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `node_modules` | npm, pnpm, Yarn, Bun | Beside it: `package.json`<br>Lock file: `package-lock.json`, `npm-shrinkwrap.json`, `pnpm-lock.yaml`, `yarn.lock`, `bun.lock`, `bun.lockb`<br>Kind: installed packages | `npm ci` | Edits made by hand inside it | “If a node_modules is already present, it will be automatically removed before npm ci begins its install.” ([page](https://docs.npmjs.com/cli/v11/commands/npm-ci)) |
| `.next` | Next.js | Beside it: `next.config.*`, `package.json`<br>Inside it: `cache`, `server`, `static`, `dev`, `trace`, `build-manifest.json`, `BUILD_ID`<br>Kind: build output | `npx next build` | Nothing of yours | “Next.js takes ownership of distDir and will sometimes delete its contents.” ([page](https://nextjs.org/docs/app/api-reference/config/next-config-js/distDir)) |
| `.nuxt` | Nuxt | Beside it: `nuxt.config.*`<br>Kind: build output | `npx nuxt prepare` | Nothing of yours | “the whole directory will be re-created when running nuxt dev” ([page](https://nuxt.com/docs/4.x/directory-structure/nuxt)) |
| `.output` | Nuxt | Beside it: `nuxt.config.*`<br>Inside it: `nitro.json`<br>Kind: build output | `npx nuxt build` | Nothing of yours | “the whole directory will be re-created when running nuxt build” ([page](https://nuxt.com/docs/4.x/directory-structure/output)) |
| `.svelte-kit` | SvelteKit | Beside it: `svelte.config.*`, `vite.config.*`<br>Kind: build output | `npx vite build` | Nothing of yours | “You can ignore its contents, and delete them at any time” ([page](https://svelte.dev/docs/kit/project-structure)) |
| `.angular/cache` | Angular | Beside it: `angular.json`<br>Kind: cache | `npx ng build` | Nothing of yours; the next build is slower | “.angular/cache is used as a base directory to store cache results”; the page lists `ng cache clean` ([page](https://angular.dev/cli/cache)) |
| `.turbo/cache` | Turborepo | Beside it: `turbo.json`, `turbo.jsonc`<br>Kind: cache | `npx turbo run build` | Nothing of yours; the next build is slower | “Turborepo stores the results of tasks in the .turbo/cache directory on your machine.” ([page](https://turborepo.dev/docs/crafting-your-repository/caching)) |
| `.parcel-cache` | Parcel | Beside it: `package.json`<br>Kind: cache | `npx parcel build` | Nothing of yours; the next build is slower | “By default, the cache is stored in the .parcel-cache folder inside your project.” ([page](https://parceljs.org/features/development/)) |
| `dist` | Vite | Beside it: `vite.config.*`<br>Inside it: `index.html`, `assets`<br>Not inside: `*.dmg`, `*.exe`, `*.AppImage`, `*-unpacked`, `mac`, `mac-arm64`, `builder-*`<br>Kind: build output | `npx vite build` | Files that you put there by hand; Vite empties it on each build too | “Vite will empty the outDir on build if it is inside project root”; `outDir` is `dist` ([page](https://vite.dev/config/build-options)) |
| `dist` | Astro | Beside it: `astro.config.*`<br>Inside it: `_astro`, `index.html`<br>Kind: build output | `npx astro build` | Files that you put there by hand | “Set the directory that astro build writes your final build to.” Default `./dist` ([page](https://docs.astro.build/en/reference/configuration-reference/)) |
| `.docusaurus` | Docusaurus | Beside it: `docusaurus.config.*`<br>Kind: cache | `npx docusaurus build` | Nothing of yours | `docusaurus clear` removes “generated assets, caches, build artifacts” ([page](https://docusaurus.io/docs/cli)) |
| `build` | Docusaurus | Beside it: `docusaurus.config.*`<br>Inside it: `index.html`<br>Kind: build output | `npx docusaurus build` | Files that you put there by hand | As above ([page](https://docusaurus.io/docs/cli)) |
| `.cache` | Gatsby | Beside it: `gatsby-config.*`<br>Kind: cache | `npx gatsby build` | Nothing of yours | `gatsby clean`: “Delete the .cache and public directories.” ([page](https://www.gatsbyjs.com/docs/reference/gatsby-cli/)) |
| `public` | Gatsby | Beside it: `gatsby-config.*`<br>Inside it: `page-data`<br>Kind: build output | `npx gatsby build` | Files that you put there by hand | As above ([page](https://www.gatsbyjs.com/docs/reference/gatsby-cli/)) |
| `.vercel/output` | Vercel | Inside it: `config.json`, `builds.json`<br>Kind: build output | `npx vercel build` | Nothing of yours. The rest of `.vercel` stays: it links the project and can hold keys | “Build artifacts are placed into the .vercel/output directory” ([page](https://vercel.com/docs/cli/build)) |
| `dist` | Other build tools | Beside it: `package.json`<br>**Always Check first**<br>Kind: build output | `npm run build` | Files that you put there by hand | No page can confirm this for every tool, so it is never Ready ([page](https://docs.npmjs.com/cli/v11/using-npm/scripts)) |
| `build` | Other build tools | Beside it: `package.json`<br>**Always Check first**<br>Kind: build output | `npm run build` | Files that you put there by hand | As above ([page](https://docs.npmjs.com/cli/v11/using-npm/scripts)) |

### Rust

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `target` | Cargo | Beside it: `Cargo.toml`<br>Inside it: `CACHEDIR.TAG`, `.rustc_info.json`<br>Kind: build output | `cargo build` | Programs you copied nowhere else. A signing key inside makes it Keep | “Remove artifacts from the target directory that Cargo has generated in the past.” ([page](https://doc.rust-lang.org/cargo/commands/cargo-clean.html)) |

### Python

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `.venv` | venv, uv, Poetry | Inside it: `pyvenv.cfg`<br>Lock file: `uv.lock`, `poetry.lock`, `Pipfile.lock`, `pdm.lock`, `requirements*.txt`, `pyproject.toml`, `environment.yml`, `setup.py`<br>Kind: installed packages | `python3 -m venv .venv && .venv/bin/pip install -r requirements.txt` | Packages you installed by hand and did not write in a list | “Considered as disposable – it should be simple to delete and recreate it from scratch.” ([page](https://docs.python.org/3/library/venv.html)) |
| `venv` | venv | Inside it: `pyvenv.cfg`<br>Lock file: `uv.lock`, `poetry.lock`, `Pipfile.lock`, `pdm.lock`, `requirements*.txt`, `pyproject.toml`, `environment.yml`, `setup.py`<br>Kind: installed packages | `python3 -m venv venv && venv/bin/pip install -r requirements.txt` | Packages you installed by hand and did not write in a list | “Considered as disposable – it should be simple to delete and recreate it from scratch.” ([page](https://docs.python.org/3/library/venv.html)) |
| `env` | venv | Inside it: `pyvenv.cfg`<br>Lock file: `uv.lock`, `poetry.lock`, `Pipfile.lock`, `pdm.lock`, `requirements*.txt`, `pyproject.toml`, `environment.yml`, `setup.py`<br>Kind: installed packages | `python3 -m venv env && env/bin/pip install -r requirements.txt` | Packages you installed by hand and did not write in a list | “Considered as disposable – it should be simple to delete and recreate it from scratch.” ([page](https://docs.python.org/3/library/venv.html)) |
| `.pytest_cache` | pytest | Inside it: `CACHEDIR.TAG`<br>Kind: cache | `pytest` | The list of tests that failed last time | `--cache-clear` clears “all cache files and values”; the folder marks itself as a cache with CACHEDIR.TAG ([page](https://docs.pytest.org/en/stable/how-to/cache.html)) |
| `.mypy_cache` | mypy | Inside it: `CACHEDIR.TAG`<br>Kind: cache | `mypy .` | Nothing of yours; the next check is slower | “mypy stores all cache data inside of a folder named .mypy_cache in the current directory” ([page](https://mypy.readthedocs.io/en/stable/command_line.html)) |
| `.ruff_cache` | Ruff | Inside it: `CACHEDIR.TAG`<br>Kind: cache | `ruff check` | Nothing of yours | “By default, Ruff stores cache results in a .ruff_cache directory in the current project root.” ([page](https://docs.astral.sh/ruff/settings/)) |
| `.tox` | tox | Beside it: `tox.ini`, `tox.toml`, `pyproject.toml`, `setup.cfg`<br>Kind: installed packages | `tox` | Nothing of yours | “Everything tox generates lives under one directory”; “files tox can regenerate at will” ([page](https://tox.wiki/en/latest/explanation.html)) |
| `.nox` | Nox | Beside it: `noxfile.py`<br>Kind: installed packages | `nox` | Nothing of yours | “By default, Nox deletes and recreates virtualenvs every time it is run.” ([page](https://nox.thea.codes/en/stable/usage.html)) |

### Java and Kotlin

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `target` | Maven | Beside it: `pom.xml`<br>Inside it: `classes`, `test-classes`, `generated-sources`, `maven-status`, `maven-archiver`, `surefire-reports`, `*.jar`, `*.war`<br>Kind: build output | `mvn package` | Packages you did not publish | “it discovers and deletes the directories configured in project.build.directory” ([page](https://maven.apache.org/plugins/maven-clean-plugin/)) |
| `build` | Gradle, Android | Beside it: `build.gradle`, `build.gradle.kts`, `settings.gradle`, `settings.gradle.kts`<br>Inside it: `classes`, `libs`, `tmp`, `reports`, `intermediates`, `outputs`, `generated`, `kotlin`, `resources`<br>**Check first** with `outputs` inside<br>Kind: build output | `./gradlew build` | Android: the app files and `mapping.txt` of a release you published. With an `outputs` folder it is Check first | `clean` deletes “the build directory and everything in it”. For Android: “[you must save a copy](https://developer.android.com/topic/performance/app-optimization/troubleshoot-the-optimization) each time you publish a new release” ([page](https://docs.gradle.org/current/userguide/base_plugin.html)) |
| `.gradle` | Gradle | Beside it: `build.gradle`, `build.gradle.kts`, `settings.gradle`, `settings.gradle.kts`, `gradlew`<br>Kind: cache | `./gradlew build` | Nothing of yours; the next build is slower | “Project-specific cache directory generated by Gradle.” ([page](https://docs.gradle.org/current/userguide/directory_layout.html)) |

### Swift and Objective-C

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `.build` | Swift Package Manager | Beside it: `Package.swift`<br>Inside it: `checkouts`, `repositories`, `artifacts`, `debug`, `release`, `workspace-state.json`, `build.db`<br>The tool makes Git clones inside<br>Kind: build output | `swift build` | Programs you copied nowhere else | `swift package reset`: “Reset the complete cache/build directory.” ([page](https://github.com/swiftlang/swift-package-manager/blob/main/Sources/PackageManagerDocs/Documentation.docc/Package/PackageReset.md)) |
| `Pods` | CocoaPods | Beside it: `Podfile`<br>Inside it: `Manifest.lock`<br>Lock file: `Podfile.lock`<br>Kind: installed packages | `pod install` | Edits made by hand inside it. CocoaPods recommends committing this folder; then it is Keep | `pod install` makes it; “We recommend that you keep the Pods directory under source control” ([page](https://guides.cocoapods.org/using/using-cocoapods.html)) |
| `Carthage/Build` | Carthage | Beside it: `Cartfile`, `Cartfile.resolved`<br>Lock file: `Cartfile.resolved`<br>Kind: build output | `carthage bootstrap --use-xcframeworks` | Built versions that can no longer be downloaded | “You are not required to commit this folder to your repository” ([page](https://github.com/Carthage/Carthage/blob/master/Documentation/Artifacts.md)) |
| `Carthage/Checkouts` | Carthage | Beside it: `Cartfile`, `Cartfile.resolved`<br>Lock file: `Cartfile.resolved`<br>The tool makes Git clones inside<br>Kind: installed packages | `carthage checkout` | Edits made by hand inside it | “the contents of this directory should not be modified, as they may be overwritten by a future carthage checkout” ([page](https://github.com/Carthage/Carthage/blob/master/Documentation/Artifacts.md)) |

### Go

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `vendor` | Go modules | Beside it: `go.mod`<br>Inside it: `modules.txt`<br>Lock file: `go.sum`<br>Kind: installed packages | `go mod vendor` | Edits made by hand inside it | “go mod vendor constructs a directory named vendor … containing copies of all packages needed” ([page](https://go.dev/ref/mod)) |

### PHP

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `vendor` | Composer | Beside it: `composer.json`<br>Inside it: `autoload.php`<br>Lock file: `composer.lock`<br>Kind: installed packages | `composer install` | Edits made by hand inside it | “you probably want to add vendor in your .gitignore” ([page](https://getcomposer.org/doc/01-basic-usage.md)) |

### C# and .NET

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `bin` | .NET | Beside it: `*.csproj`, `*.fsproj`, `*.vbproj`<br>Inside it: `Debug`, `Release`<br>**Always Check first**<br>Kind: build output | `dotnet build` | Files that a program saved beside itself, such as a database | “Both intermediate (obj) and final output (bin) folders are cleaned.” ([page](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-clean)) |
| `obj` | .NET | Beside it: `*.csproj`, `*.fsproj`, `*.vbproj`<br>Inside it: `project.assets.json`, `*.nuget.*`, `Debug`, `Release`<br>Kind: build output | `dotnet build` | Nothing of yours | As above ([page](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-clean)) |

### Dart

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `build` | Flutter, Dart | Beside it: `pubspec.yaml`<br>**Always Check first**<br>Kind: build output | `flutter build` | The app files of a release you published | `flutter clean`: “Delete the build/ and .dart_tool/ directories.” ([page](https://docs.flutter.dev/reference/flutter-cli)) |
| `.dart_tool` | Flutter, Dart | Beside it: `pubspec.yaml`<br>Kind: cache | `dart pub get` | Nothing of yours | As above ([page](https://docs.flutter.dev/reference/flutter-cli)) |

### C and C++

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| any folder with `CMakeCache.txt` | CMake | Inside it: `CMakeCache.txt`<br>Not inside: `CMakeLists.txt`<br>**Always Check first**<br>Kind: build output | `cmake -S . -B build && cmake --build build` | The options you typed for this build; they are only in CMakeCache.txt | A build tree is “the top-level directory in which buildsystem files and build output artifacts … are to be stored” ([page](https://cmake.org/cmake/help/latest/manual/cmake.1.html)) |

### Elixir and Erlang

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `_build` | Mix | Beside it: `mix.exs`<br>Kind: build output | `mix compile` | Nothing of yours | `mix clean` “deletes all build artifacts for the current project” ([page](https://mix.hexdocs.pm/Mix.Tasks.Clean.html)) |
| `deps` | Mix | Beside it: `mix.exs`<br>Lock file: `mix.lock`<br>The tool makes Git clones inside<br>Kind: installed packages | `mix deps.get` | Edits made by hand inside it | “Fetches unavailable and out of date dependencies.” ([page](https://mix.hexdocs.pm/Mix.Tasks.Deps.Get.html)) |

### Haskell

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `.stack-work` | Stack | Beside it: `stack.yaml`, `package.yaml`, `*.cabal`<br>Kind: build output | `stack build` | Nothing of yours | `stack clean` “deletes build artefacts for one or more project packages” ([page](https://docs.haskellstack.org/en/stable/commands/clean_command/)) |
| `dist-newstyle` | Cabal | Beside it: `*.cabal`, `cabal.project`<br>Kind: build output | `cabal build` | Nothing of yours | `cabal clean` “cleans up the temporary files and build artifacts stored in the dist-newstyle folder” ([page](https://cabal.readthedocs.io/en/stable/cabal-commands.html)) |

### Scala

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `target` | sbt | Beside it: `build.sbt`, `build.properties`<br>Kind: build output | `sbt compile` | Packages you did not publish | Generated files “will be written to the target directory by default” ([page](https://www.scala-sbt.org/1.x/docs/Directories.html)) |

### OCaml

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `_build` | Dune | Beside it: `dune-project`, `dune-workspace`<br>Kind: build output | `dune build` | Nothing of yours | “By default Dune places all build artifacts in the _build directory” ([page](https://dune.readthedocs.io/en/stable/usage.html)) |

### Zig

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `.zig-cache` | Zig | Beside it: `build.zig`<br>Kind: cache | `zig build` | Nothing of yours | “this directory can be completely deleted at any time with no consequences” ([page](https://ziglang.org/learn/build-system/)) |

### Clojure

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `.cpcache` | Clojure CLI | Beside it: `deps.edn`<br>Kind: cache | `clojure -P` | Nothing of yours | “a cache directory to store computed classpath and other files” ([page](https://clojure.org/reference/clojure_cli)) |

### Ruby

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `tmp/cache` | Rails | Beside it: `Gemfile`<br>Kind: cache | `bin/rails server` | Nothing of yours | `tmp:cache:clear` “clears tmp/cache” ([page](https://guides.rubyonrails.org/command_line.html)) |
| `vendor/bundle` | Bundler | Beside it: `Gemfile`<br>Inside it: `ruby`<br>Lock file: `Gemfile.lock`<br>Kind: installed packages | `bundle install` | Edits made by hand inside it | `bundle install --deployment` “will install all dependencies to ./vendor/bundle” ([page](https://guides.rubygems.org/using_bundler_in_applications/)) |

### Game engines

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `Library` | Unity | Beside it, all of: `Assets`, `ProjectSettings`<br>**Always Check first**<br>Kind: cache | Open the project in Unity | Nothing of yours. A large project takes long to import again | “Unity regenerates the folder the next time you open the project.” ([page](https://docs.unity.com/en-us/engine/6000.6/manual/get-started/project-configuration/default-directories)) |
| `Intermediate` | Unreal | Beside it: `*.uproject`<br>Kind: build output | Open the project in Unreal Editor | Nothing of yours | “These files can be deleted and rebuilt.” ([page](https://dev.epicgames.com/documentation/en-us/unreal-engine/unreal-engine-directory-structure)) |
| `.godot` | Godot 4 | Beside it: `project.godot`<br>**Keep** with `export_credentials.cfg` inside<br>Kind: cache | Open the project in Godot | Passwords and keys for exporting, in `export_credentials.cfg`. With that file inside it is Keep | “If any of the files present in this folder is erased (or the whole folder), the asset or assets will be reimported automatically.” ([page](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/import_process.html)) |

### Terraform

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `.terragrunt-cache` | Terragrunt | Beside it: `terragrunt.hcl`, `root.hcl`, `*.hcl`<br>**Keep** with `*.tfstate`, `*.tfstate.backup` inside<br>Kind: cache | `terragrunt init` | Nothing, if the state is in a backend. A state file inside makes it Keep | “It is scratch space that Terragrunt recreates as needed, and it holds no state.” ([page](https://docs.terragrunt.com/process/faq/is-it-safe-to-delete-the-terragrunt-cache-directory/)) |

### R

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `renv/library` | renv | Beside it: `renv.lock`<br>Lock file: `renv.lock`<br>Kind: installed packages | `Rscript -e 'renv::restore()'` | Packages you installed and did not write in renv.lock | `renv::restore()` “uses the metadata from the lockfile to install exactly the same version of every package” ([page](https://rstudio.github.io/renv/articles/renv.html)) |

### Solidity

| Folder | Tool | How it is recognised | Rebuild with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- | --- |
| `out` | Foundry | Beside it: `foundry.toml`<br>Kind: build output | `forge build` | Nothing of yours | `forge clean`: “Remove the build artifacts and cache directories” ([page](https://getfoundry.sh/forge/reference/clean)) |
| `cache` | Foundry | Beside it: `foundry.toml`<br>Inside it: `solidity-files-cache.json`, `fuzz`, `invariant`<br>**Always Check first**<br>Kind: cache | `forge build` | Failing examples that fuzz tests found | As above ([page](https://getfoundry.sh/forge/reference/clean)) |

## Shared caches

These are outside the folders you choose. TidyFiles looks at exactly these places, only after a press on **Look** in the Shared Caches part, and never at anything beside them. A tool that was told to use another place is not found.

| Tool | Folder in your home folder | Fill it again with | What you could lose | What the official page says |
| --- | --- | --- | --- | --- |
| Xcode build data | `~/Library/Developer/Xcode/DerivedData` | Build the project in Xcode | Nothing of yours. Each project builds from the start once<br>**Always Check first** | “You'll just cause the project to be re-indexed the next time you open it, and fully rebuilt the next time you build it.” This is an answer on Apple's forum, not an Apple manual ([page](https://developer.apple.com/forums/thread/81265)) |
| npm | `~/.npm/_cacache` | `npm install` | Nothing of yours | “The npm cache is strictly a cache: it should not be relied upon as a persistent and reliable data store for package data.” ([page](https://docs.npmjs.com/cli/v11/commands/npm-cache)) |
| Yarn | `~/Library/Caches/Yarn` | `yarn install` | Nothing of yours | `yarn cache clean` clears it, and the next `yarn` fills it again ([page](https://classic.yarnpkg.com/en/docs/cli/cache)) |
| Bun | `~/.bun/install/cache` | `bun install` | Nothing of yours. A project that links to it needs bun install again<br>**Always Check first** | `bun pm cache rm` “deletes everything in the cache directory, including the global store” ([page](https://bun.com/docs/pm/cli/pm)) |
| pnpm | `~/Library/pnpm/store` | `pnpm install` | **Not moved.** The tool has to do it: `pnpm store prune` | “Running pnpm store prune is not harmful and has no side effects on your projects.” ([page](https://pnpm.io/cli/store)) |
| Cypress | `~/Library/Caches/Cypress` | `npx cypress install` | Nothing of yours | `cypress cache clear` “Deletes all cached Cypress binaries.” ([page](https://docs.cypress.io/app/references/advanced-installation)) |
| Playwright browsers | `~/Library/Caches/ms-playwright` | `npx playwright install` | Nothing of yours | `npx playwright uninstall --all` removes them ([page](https://playwright.dev/docs/browsers)) |
| Cargo downloads | `~/.cargo/registry/cache`<br>`~/.cargo/registry/src`<br>`~/.cargo/git/checkouts`<br>`~/.cargo/git/db` | `cargo build` | Nothing of yours. Your sign-in in credentials.toml stays | “you can always remove any part of the cache and Cargo will do its best to restore sources if a crate needs them” ([page](https://doc.rust-lang.org/cargo/guide/cargo-home.html)) |
| Go modules | `~/go/pkg/mod` | `go mod download` | Nothing of yours | `go clean -modcache` removes “the entire module download cache” ([page](https://pkg.go.dev/cmd/go)) |
| Go build cache | `~/Library/Caches/go-build` | `go build ./...` | Nothing of yours; the next build is slower | `go clean -cache` removes “the entire go build cache” ([page](https://pkg.go.dev/cmd/go)) |
| pip | `~/Library/Caches/pip` | `pip install` | Nothing of yours | `pip cache purge` “will clear all files from pip's wheel and HTTP caches” ([page](https://pip.pypa.io/en/stable/topics/caching/)) |
| Poetry downloads | `~/Library/Caches/pypoetry/cache`<br>`~/Library/Caches/pypoetry/artifacts` | `poetry install` | Nothing of yours. The environments beside them stay | The environments are in `{cache-dir}/virtualenvs`, so only the two download folders are offered ([page](https://python-poetry.org/docs/configuration/)) |
| uv | `~/.cache/uv` | `uv sync` | **Not moved.** The tool has to do it: `uv cache clean` | “it's never safe to modify the cache directly (e.g., by removing a file or directory)”; `uv cache clean` “removes all cache entries” ([page](https://docs.astral.sh/uv/concepts/cache/)) |
| Hugging Face models | `~/.cache/huggingface/hub` | `hf download` | Models can be many gigabytes, and some need your access again. Your sign-in stays<br>**Always Check first** | “a deleted file is downloaded again the next time it is needed” ([page](https://huggingface.co/docs/huggingface_hub/guides/manage-cache)) |
| Gradle | `~/.gradle/caches`<br>`~/.gradle/wrapper/dists` | `./gradlew build` | Nothing of yours. gradle.properties stays | Shared caches and downloaded Gradle versions; “Gradle automatically cleans its caches” ([page](https://docs.gradle.org/current/userguide/directory_layout.html)) |
| Maven | `~/.m2/repository` | `mvn package` | Packages that you built and installed only here<br>**Always Check first** | “erase it completely if you are willing to download everything again”; it “contains temporary build artifacts that you have not yet released” ([page](https://maven.apache.org/guides/introduction/introduction-to-repositories.html)) |
| Composer | `~/Library/Caches/composer`<br>`~/.composer/cache` | `composer install` | Nothing of yours | `clear-cache`: “Deletes all content from Composer's cache directories.” ([page](https://getcomposer.org/doc/03-cli.md)) |
| CocoaPods | `~/Library/Caches/CocoaPods` | `pod install` | Nothing of yours | `pod cache clean --all`: “Remove all the cached pods without asking.” ([page](https://guides.cocoapods.org/terminal/commands.html)) |
| NuGet | `~/.nuget/packages` | `dotnet restore` | Nothing of yours | “you will need to restore your projects again to redownload all required packages” ([page](https://learn.microsoft.com/en-us/nuget/consume-packages/managing-the-global-packages-and-cache-folders)) |
| Dart and Flutter packages | `~/.pub-cache/hosted` | `dart pub get` | Nothing of yours. Tools that you activated may need activating again<br>**Always Check first** | “You can empty the entire system cache to reclaim extra disk space” ([page](https://dart.dev/tools/pub/cmd/pub-cache)) |
| Homebrew downloads | `~/Library/Caches/Homebrew` | `brew install` | Nothing of yours. Installed programs stay | Downloads are “usually” in `~/Library/Caches/Homebrew`; `brew cleanup --prune=all` removes them ([page](https://docs.brew.sh/FAQ)) |

**Not offered:** Xcode archives and device support, simulators, Docker, Conda packages, the SwiftPM cache, Android SDK and emulators, Ollama models. They hold things that you made or chose, their own app manages them, or no page confirmed that the folder can go.

## Not offered, and why

These stay on the disk. They count as own or other files.

| Folder | Tool | Why |
| --- | --- | --- |
| `.vercel`, except `output` | Vercel | `project.json` links the project and `.env.*.local` holds secret keys |
| `.wrangler` | Cloudflare Wrangler | The [local databases](https://developers.cloudflare.com/workers/local-development/local-data/) (D1, KV, R2) are inside |
| `.terraform` | Terraform | It remembers the workspace and [backend settings](https://developer.hashicorp.com/terraform/cli/init), and no page says that it can go |
| `.expo`, `.netlify`, `.firebase` | Expo, Netlify, Firebase | Settings and links to your account |
| `.astro` | Astro | Holds `settings.json` |
| `.bundle` | Bundler | Your settings for this project |
| `Saved` | Unreal | Autosaves and settings. Epic says a project’s `Saved` can be rebuilt, but autosaves can’t |
| `DerivedDataCache` | Unreal | The page only warns that load times grow; it does not say that it can go |
| `Temp`, `UserSettings`, `Logs` | Unity | `Temp` empties itself; `UserSettings` is yours |
| `.idea`, `.vscode`, `.vs`, `.fleet` | Editors | Your settings |
| `.kotlin`, `.metals`, `.bloop` | Kotlin, Scala tools | No page says that they can go |
| `zig-out` | Zig | The page gives no guidance |
| `coverage`, `htmlcov`, `test-results`, `playwright-report` | Test reports | Small, and you may want to read them |
| `__pycache__`, `*.egg-info` | Python | Small, and spread over many folders |
| `.ipynb_checkpoints` | Jupyter | Can be the only older copy of a notebook |
| `elm-stuff`, `.nx`, Hardhat `artifacts` | Elm, Nx, Hardhat | Not confirmed yet |
| Conda environments | Python | Usually outside projects; a list of packages is often missing |
| Data: `data`, `models`, `*.gguf`, `.dvc/cache` | Machine learning | Can be downloads or your own work. Counted as “Other files”, never offered |

## Languages that are only counted

The language view also counts the source files of languages that have no rebuildable folder in this list, such as shell, SQL, HTML, CSS, Lua, Perl, Julia, Nim, Assembly and Markdown.

## Adding a row

A new row needs an official page that says the folder can be made again, a sample project that matches, and a sample that looks alike and must not match. Without all three it does not go in.
