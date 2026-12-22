import Foundation

// The folders that a documented command can make again. Each row has its official page in `source`.
// The same list, with what each page says, is in docs/designs/developer-cleanup-folders.md. A new row needs a page, a sample that matches and one that must not.

public enum DevKind: String, Codable, Sendable { case packages, build, cache }

public struct DevRule: Sendable, Identifiable, Hashable {
    public var id: String, language: String, tool: String
    /// The folder's name, or two names such as ".vercel/output". Empty when only `inside` decides.
    public var folder: String
    /// One of these is beside the folder. Empty when what is inside is proof enough.
    public var beside: [String] = []
    public var besideAll: [String] = []
    /// One of these is inside. Empty when the name and the file beside it are proof enough.
    public var inside: [String] = []
    public var notInside: [String] = []
    public var kind: DevKind
    public var rebuild: String, lose: String
    /// Without one of these, here or higher in the project, a rebuild can bring other versions.
    public var locks: [String] = []
    /// The tool itself puts Git clones there.
    public var clonesInside = false
    /// Never more than "Check first", with this reason.
    public var caution: String? = nil
    /// The same, but only with one of these inside.
    public var cautionIf: [String] = []
    /// One of these at any depth is yours, so the folder stays.
    public var keepIf: [String] = []
    /// Databases that the tool itself makes there.
    public var ownData: [String] = []
    /// Folders inside where the tool unpacks other people's files, with their test keys.
    public var ownDirs: [String] = []
    public var source: String
}

public enum DevRules {
    public static let all: [DevRule] = [
        DevRule(id: "node.modules", language: "JavaScript and TypeScript", tool: "npm, pnpm, Yarn, Bun", folder: "node_modules", beside: ["package.json"], kind: .packages, rebuild: "npm ci", lose: "Edits made by hand inside it", locks: nodeLocks, source: "https://docs.npmjs.com/cli/v11/commands/npm-ci"),
        DevRule(id: "next.build", language: "JavaScript and TypeScript", tool: "Next.js", folder: ".next", beside: ["next.config.*", "package.json"], inside: ["cache", "server", "static", "dev", "trace", "build-manifest.json", "BUILD_ID"], kind: .build, rebuild: "npx next build", lose: "Nothing of yours", source: "https://nextjs.org/docs/app/api-reference/config/next-config-js/distDir"),
        DevRule(id: "nuxt.dev", language: "JavaScript and TypeScript", tool: "Nuxt", folder: ".nuxt", beside: ["nuxt.config.*"], kind: .build, rebuild: "npx nuxt prepare", lose: "Nothing of yours", source: "https://nuxt.com/docs/4.x/directory-structure/nuxt"),
        DevRule(id: "nuxt.output", language: "JavaScript and TypeScript", tool: "Nuxt", folder: ".output", beside: ["nuxt.config.*"], inside: ["nitro.json"], kind: .build, rebuild: "npx nuxt build", lose: "Nothing of yours", source: "https://nuxt.com/docs/4.x/directory-structure/output"),
        DevRule(id: "svelte.kit", language: "JavaScript and TypeScript", tool: "SvelteKit", folder: ".svelte-kit", beside: ["svelte.config.*", "vite.config.*"], kind: .build, rebuild: "npx vite build", lose: "Nothing of yours", source: "https://svelte.dev/docs/kit/project-structure"),
        DevRule(id: "angular.cache", language: "JavaScript and TypeScript", tool: "Angular", folder: ".angular/cache", beside: ["angular.json"], kind: .cache, rebuild: "npx ng build", lose: "Nothing of yours; the next build is slower", source: "https://angular.dev/cli/cache"),
        DevRule(id: "turbo.cache", language: "JavaScript and TypeScript", tool: "Turborepo", folder: ".turbo/cache", beside: ["turbo.json", "turbo.jsonc"], kind: .cache, rebuild: "npx turbo run build", lose: "Nothing of yours; the next build is slower", source: "https://turborepo.dev/docs/crafting-your-repository/caching"),
        DevRule(id: "parcel.cache", language: "JavaScript and TypeScript", tool: "Parcel", folder: ".parcel-cache", beside: ["package.json"], kind: .cache, rebuild: "npx parcel build", lose: "Nothing of yours; the next build is slower", source: "https://parceljs.org/features/development/"),
        DevRule(id: "vite.dist", language: "JavaScript and TypeScript", tool: "Vite", folder: "dist", beside: ["vite.config.*"], inside: ["index.html", "assets"], notInside: ["*.dmg", "*.exe", "*.AppImage", "*-unpacked", "mac", "mac-arm64", "builder-*"], kind: .build, rebuild: "npx vite build", lose: "Files that you put there by hand; Vite empties it on each build too", source: "https://vite.dev/config/build-options"),
        DevRule(id: "astro.dist", language: "JavaScript and TypeScript", tool: "Astro", folder: "dist", beside: ["astro.config.*"], inside: ["_astro", "index.html"], kind: .build, rebuild: "npx astro build", lose: "Files that you put there by hand", source: "https://docs.astro.build/en/reference/configuration-reference/"),
        DevRule(id: "docusaurus.cache", language: "JavaScript and TypeScript", tool: "Docusaurus", folder: ".docusaurus", beside: ["docusaurus.config.*"], kind: .cache, rebuild: "npx docusaurus build", lose: "Nothing of yours", source: "https://docusaurus.io/docs/cli"),
        DevRule(id: "docusaurus.build", language: "JavaScript and TypeScript", tool: "Docusaurus", folder: "build", beside: ["docusaurus.config.*"], inside: ["index.html"], kind: .build, rebuild: "npx docusaurus build", lose: "Files that you put there by hand", source: "https://docusaurus.io/docs/cli"),
        DevRule(id: "gatsby.cache", language: "JavaScript and TypeScript", tool: "Gatsby", folder: ".cache", beside: ["gatsby-config.*"], kind: .cache, rebuild: "npx gatsby build", lose: "Nothing of yours", source: "https://www.gatsbyjs.com/docs/reference/gatsby-cli/"),
        DevRule(id: "gatsby.public", language: "JavaScript and TypeScript", tool: "Gatsby", folder: "public", beside: ["gatsby-config.*"], inside: ["page-data"], kind: .build, rebuild: "npx gatsby build", lose: "Files that you put there by hand", source: "https://www.gatsbyjs.com/docs/reference/gatsby-cli/"),
        DevRule(id: "vercel.output", language: "JavaScript and TypeScript", tool: "Vercel", folder: ".vercel/output", inside: ["config.json", "builds.json"], kind: .build, rebuild: "npx vercel build", lose: "Nothing of yours. The rest of .vercel stays: it links the project and can hold keys", source: "https://vercel.com/docs/cli/build"),
        DevRule(id: "rust.target", language: "Rust", tool: "Cargo", folder: "target", beside: ["Cargo.toml"], inside: ["CACHEDIR.TAG", ".rustc_info.json"], kind: .build, rebuild: "cargo build", lose: "Programs you copied nowhere else. A signing key inside makes it Keep", ownDirs: ["build"], source: "https://doc.rust-lang.org/cargo/commands/cargo-clean.html"),
        DevRule(id: "python.dotvenv", language: "Python", tool: "venv, uv, Poetry", folder: ".venv", inside: ["pyvenv.cfg"], kind: .packages, rebuild: "python3 -m venv {folder} && {folder}/bin/pip install -r requirements.txt", lose: "Packages you installed by hand and did not write in a list", locks: pythonLists, source: "https://docs.python.org/3/library/venv.html"),
        DevRule(id: "python.venv", language: "Python", tool: "venv", folder: "venv", inside: ["pyvenv.cfg"], kind: .packages, rebuild: "python3 -m venv {folder} && {folder}/bin/pip install -r requirements.txt", lose: "Packages you installed by hand and did not write in a list", locks: pythonLists, source: "https://docs.python.org/3/library/venv.html"),
        DevRule(id: "python.env", language: "Python", tool: "venv", folder: "env", inside: ["pyvenv.cfg"], kind: .packages, rebuild: "python3 -m venv {folder} && {folder}/bin/pip install -r requirements.txt", lose: "Packages you installed by hand and did not write in a list", locks: pythonLists, source: "https://docs.python.org/3/library/venv.html"),
        DevRule(id: "python.pytest", language: "Python", tool: "pytest", folder: ".pytest_cache", inside: ["CACHEDIR.TAG"], kind: .cache, rebuild: "pytest", lose: "The list of tests that failed last time", source: "https://docs.pytest.org/en/stable/how-to/cache.html"),
        DevRule(id: "python.mypy", language: "Python", tool: "mypy", folder: ".mypy_cache", inside: ["CACHEDIR.TAG"], kind: .cache, rebuild: "mypy .", lose: "Nothing of yours; the next check is slower", source: "https://mypy.readthedocs.io/en/stable/command_line.html"),
        DevRule(id: "python.ruff", language: "Python", tool: "Ruff", folder: ".ruff_cache", inside: ["CACHEDIR.TAG"], kind: .cache, rebuild: "ruff check", lose: "Nothing of yours", source: "https://docs.astral.sh/ruff/settings/"),
        DevRule(id: "python.tox", language: "Python", tool: "tox", folder: ".tox", beside: ["tox.ini", "tox.toml", "pyproject.toml", "setup.cfg"], kind: .packages, rebuild: "tox", lose: "Nothing of yours", source: "https://tox.wiki/en/latest/explanation.html"),
        DevRule(id: "python.nox", language: "Python", tool: "Nox", folder: ".nox", beside: ["noxfile.py"], kind: .packages, rebuild: "nox", lose: "Nothing of yours", source: "https://nox.thea.codes/en/stable/usage.html"),
        DevRule(id: "maven.target", language: "Java and Kotlin", tool: "Maven", folder: "target", beside: ["pom.xml"], inside: ["classes", "test-classes", "generated-sources", "maven-status", "maven-archiver", "surefire-reports", "*.jar", "*.war"], kind: .build, rebuild: "mvn package", lose: "Packages you did not publish", source: "https://maven.apache.org/plugins/maven-clean-plugin/"),
        DevRule(id: "gradle.build", language: "Java and Kotlin", tool: "Gradle, Android", folder: "build", beside: ["build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts"], inside: ["classes", "libs", "tmp", "reports", "intermediates", "outputs", "generated", "kotlin", "resources"], kind: .build, rebuild: "./gradlew build", lose: "Android: the app files and mapping.txt of a release you published. With an outputs folder it is Check first", cautionIf: ["outputs"], source: "https://docs.gradle.org/current/userguide/base_plugin.html"),
        DevRule(id: "gradle.cache", language: "Java and Kotlin", tool: "Gradle", folder: ".gradle", beside: ["build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts", "gradlew"], kind: .cache, rebuild: "./gradlew build", lose: "Nothing of yours; the next build is slower", source: "https://docs.gradle.org/current/userguide/directory_layout.html"),
        DevRule(id: "swift.build", language: "Swift and Objective-C", tool: "Swift Package Manager", folder: ".build", beside: ["Package.swift"], inside: ["checkouts", "repositories", "artifacts", "debug", "release", "workspace-state.json", "build.db"], kind: .build, rebuild: "swift build", lose: "Programs you copied nowhere else", clonesInside: true, ownData: ["build.db"], source: "https://github.com/swiftlang/swift-package-manager/blob/main/Sources/PackageManagerDocs/Documentation.docc/Package/PackageReset.md"),
        DevRule(id: "cocoapods.pods", language: "Swift and Objective-C", tool: "CocoaPods", folder: "Pods", beside: ["Podfile"], inside: ["Manifest.lock"], kind: .packages, rebuild: "pod install", lose: "Edits made by hand inside it. CocoaPods recommends committing this folder; then it is Keep", locks: ["Podfile.lock"], source: "https://guides.cocoapods.org/using/using-cocoapods.html"),
        DevRule(id: "carthage.build", language: "Swift and Objective-C", tool: "Carthage", folder: "Carthage/Build", beside: ["Cartfile", "Cartfile.resolved"], kind: .build, rebuild: "carthage bootstrap --use-xcframeworks", lose: "Built versions that can no longer be downloaded", locks: ["Cartfile.resolved"], source: "https://github.com/Carthage/Carthage/blob/master/Documentation/Artifacts.md"),
        DevRule(id: "carthage.checkouts", language: "Swift and Objective-C", tool: "Carthage", folder: "Carthage/Checkouts", beside: ["Cartfile", "Cartfile.resolved"], kind: .packages, rebuild: "carthage checkout", lose: "Edits made by hand inside it", locks: ["Cartfile.resolved"], clonesInside: true, source: "https://github.com/Carthage/Carthage/blob/master/Documentation/Artifacts.md"),
        DevRule(id: "go.vendor", language: "Go", tool: "Go modules", folder: "vendor", beside: ["go.mod"], inside: ["modules.txt"], kind: .packages, rebuild: "go mod vendor", lose: "Edits made by hand inside it", locks: ["go.sum"], source: "https://go.dev/ref/mod"),
        DevRule(id: "php.vendor", language: "PHP", tool: "Composer", folder: "vendor", beside: ["composer.json"], inside: ["autoload.php"], kind: .packages, rebuild: "composer install", lose: "Edits made by hand inside it", locks: ["composer.lock"], source: "https://getcomposer.org/doc/01-basic-usage.md"),
        DevRule(id: "dotnet.bin", language: "C# and .NET", tool: ".NET", folder: "bin", beside: ["*.csproj", "*.fsproj", "*.vbproj"], inside: ["Debug", "Release"], kind: .build, rebuild: "dotnet build", lose: "Files that a program saved beside itself, such as a database", caution: "Your program may have saved files beside itself here", source: "https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-clean"),
        DevRule(id: "dotnet.obj", language: "C# and .NET", tool: ".NET", folder: "obj", beside: ["*.csproj", "*.fsproj", "*.vbproj"], inside: ["project.assets.json", "*.nuget.*", "Debug", "Release"], kind: .build, rebuild: "dotnet build", lose: "Nothing of yours", source: "https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-clean"),
        DevRule(id: "flutter.build", language: "Dart", tool: "Flutter, Dart", folder: "build", beside: ["pubspec.yaml"], kind: .build, rebuild: "flutter build", lose: "The app files of a release you published", caution: "It can hold the app files of a release you published", source: "https://docs.flutter.dev/reference/flutter-cli"),
        DevRule(id: "dart.tool", language: "Dart", tool: "Flutter, Dart", folder: ".dart_tool", beside: ["pubspec.yaml"], kind: .cache, rebuild: "dart pub get", lose: "Nothing of yours", source: "https://docs.flutter.dev/reference/flutter-cli"),
        DevRule(id: "cmake.build", language: "C and C++", tool: "CMake", folder: "", inside: ["CMakeCache.txt"], notInside: ["CMakeLists.txt"], kind: .build, rebuild: "cmake -S . -B {folder} && cmake --build {folder}", lose: "The options you typed for this build; they are only in CMakeCache.txt", caution: "Options you typed for this build are kept only here", source: "https://cmake.org/cmake/help/latest/manual/cmake.1.html"),
        DevRule(id: "elixir.build", language: "Elixir and Erlang", tool: "Mix", folder: "_build", beside: ["mix.exs"], kind: .build, rebuild: "mix compile", lose: "Nothing of yours", source: "https://mix.hexdocs.pm/Mix.Tasks.Clean.html"),
        DevRule(id: "elixir.deps", language: "Elixir and Erlang", tool: "Mix", folder: "deps", beside: ["mix.exs"], kind: .packages, rebuild: "mix deps.get", lose: "Edits made by hand inside it", locks: ["mix.lock"], clonesInside: true, source: "https://mix.hexdocs.pm/Mix.Tasks.Deps.Get.html"),
        DevRule(id: "haskell.stack", language: "Haskell", tool: "Stack", folder: ".stack-work", beside: ["stack.yaml", "package.yaml", "*.cabal"], kind: .build, rebuild: "stack build", lose: "Nothing of yours", source: "https://docs.haskellstack.org/en/stable/commands/clean_command/"),
        DevRule(id: "haskell.cabal", language: "Haskell", tool: "Cabal", folder: "dist-newstyle", beside: ["*.cabal", "cabal.project"], kind: .build, rebuild: "cabal build", lose: "Nothing of yours", source: "https://cabal.readthedocs.io/en/stable/cabal-commands.html"),
        DevRule(id: "scala.target", language: "Scala", tool: "sbt", folder: "target", beside: ["build.sbt", "build.properties"], kind: .build, rebuild: "sbt compile", lose: "Packages you did not publish", source: "https://www.scala-sbt.org/1.x/docs/Directories.html"),
        DevRule(id: "ocaml.build", language: "OCaml", tool: "Dune", folder: "_build", beside: ["dune-project", "dune-workspace"], kind: .build, rebuild: "dune build", lose: "Nothing of yours", ownData: [".db"], source: "https://dune.readthedocs.io/en/stable/usage.html"),
        DevRule(id: "zig.cache", language: "Zig", tool: "Zig", folder: ".zig-cache", beside: ["build.zig"], kind: .cache, rebuild: "zig build", lose: "Nothing of yours", source: "https://ziglang.org/learn/build-system/"),
        DevRule(id: "clojure.cache", language: "Clojure", tool: "Clojure CLI", folder: ".cpcache", beside: ["deps.edn"], kind: .cache, rebuild: "clojure -P", lose: "Nothing of yours", source: "https://clojure.org/reference/clojure_cli"),
        DevRule(id: "rails.cache", language: "Ruby", tool: "Rails", folder: "tmp/cache", beside: ["Gemfile"], kind: .cache, rebuild: "bin/rails server", lose: "Nothing of yours", source: "https://guides.rubyonrails.org/command_line.html"),
        DevRule(id: "ruby.bundle", language: "Ruby", tool: "Bundler", folder: "vendor/bundle", beside: ["Gemfile"], inside: ["ruby"], kind: .packages, rebuild: "bundle install", lose: "Edits made by hand inside it", locks: ["Gemfile.lock"], source: "https://guides.rubygems.org/using_bundler_in_applications/"),
        DevRule(id: "unity.library", language: "Game engines", tool: "Unity", folder: "Library", besideAll: ["Assets", "ProjectSettings"], kind: .cache, rebuild: "Open the project in Unity", lose: "Nothing of yours. A large project takes long to import again", caution: "Unity imports everything again, which can take long", source: "https://docs.unity.com/en-us/engine/6000.6/manual/get-started/project-configuration/default-directories"),
        DevRule(id: "unreal.intermediate", language: "Game engines", tool: "Unreal", folder: "Intermediate", beside: ["*.uproject"], kind: .build, rebuild: "Open the project in Unreal Editor", lose: "Nothing of yours", source: "https://dev.epicgames.com/documentation/en-us/unreal-engine/unreal-engine-directory-structure"),
        DevRule(id: "godot.cache", language: "Game engines", tool: "Godot 4", folder: ".godot", beside: ["project.godot"], kind: .cache, rebuild: "Open the project in Godot", lose: "Passwords and keys for exporting, in export_credentials.cfg. With that file inside it is Keep", keepIf: ["export_credentials.cfg"], source: "https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/import_process.html"),
        DevRule(id: "terragrunt.cache", language: "Terraform", tool: "Terragrunt", folder: ".terragrunt-cache", beside: ["terragrunt.hcl", "root.hcl", "*.hcl"], kind: .cache, rebuild: "terragrunt init", lose: "Nothing, if the state is in a backend. A state file inside makes it Keep", keepIf: ["*.tfstate", "*.tfstate.backup"], source: "https://docs.terragrunt.com/process/faq/is-it-safe-to-delete-the-terragrunt-cache-directory/"),
        DevRule(id: "r.renv", language: "R", tool: "renv", folder: "renv/library", beside: ["renv.lock"], kind: .packages, rebuild: "Rscript -e 'renv::restore()'", lose: "Packages you installed and did not write in renv.lock", locks: ["renv.lock"], source: "https://rstudio.github.io/renv/articles/renv.html"),
        DevRule(id: "solidity.out", language: "Solidity", tool: "Foundry", folder: "out", beside: ["foundry.toml"], kind: .build, rebuild: "forge build", lose: "Nothing of yours", source: "https://getfoundry.sh/forge/reference/clean"),
        DevRule(id: "solidity.cache", language: "Solidity", tool: "Foundry", folder: "cache", beside: ["foundry.toml"], inside: ["solidity-files-cache.json", "fuzz", "invariant"], kind: .cache, rebuild: "forge build", lose: "Failing examples that fuzz tests found", caution: "It can hold failing examples that your fuzz tests found", source: "https://getfoundry.sh/forge/reference/clean"),
        DevRule(id: "node.dist", language: "JavaScript and TypeScript", tool: "Other build tools", folder: "dist", beside: ["package.json"], kind: .build, rebuild: "npm run build", lose: "Files that you put there by hand", caution: "Your own build script makes this folder, so I can’t confirm what is in it", source: "https://docs.npmjs.com/cli/v11/using-npm/scripts"),
        DevRule(id: "node.build", language: "JavaScript and TypeScript", tool: "Other build tools", folder: "build", beside: ["package.json"], kind: .build, rebuild: "npm run build", lose: "Files that you put there by hand", caution: "Your own build script makes this folder, so I can’t confirm what is in it", source: "https://docs.npmjs.com/cli/v11/using-npm/scripts"),
    ]
    static let nodeLocks = ["package-lock.json", "npm-shrinkwrap.json", "pnpm-lock.yaml", "yarn.lock", "bun.lock", "bun.lockb"]
    static let pythonLists = ["uv.lock", "poetry.lock", "Pipfile.lock", "pdm.lock", "requirements*.txt", "pyproject.toml", "environment.yml", "setup.py"]
    public static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// The command that fits the lock files that are there. `name` is the folder's own name.
    public static func rebuild(_ r: DevRule, locks: Set<String>, name: String) -> String {
        func has(_ l: String...) -> Bool { l.contains { locks.contains($0) } }
        if r.id == "node.modules" {
            if has("package-lock.json", "npm-shrinkwrap.json") { return "npm ci" }; if has("pnpm-lock.yaml") { return "pnpm install --frozen-lockfile" }
            if has("yarn.lock") { return "yarn install" }; if has("bun.lock", "bun.lockb") { return "bun install --frozen-lockfile" }; return "npm install"
        }
        if r.id.hasPrefix("python."), r.locks == pythonLists {
            if has("uv.lock") { return "uv sync" }; if has("poetry.lock") { return "poetry install" }; if has("Pipfile.lock") { return "pipenv sync" }; if has("pdm.lock") { return "pdm sync" }
            let make = "python3 -m venv \(name) && \(name)/bin/pip install "
            if let q = locks.filter({ $0.hasPrefix("requirements") }).min(by: { $0.count < $1.count }) { return make + "-r \(q)" }; if has("pyproject.toml", "setup.py") { return make + "-e ." }
            return "python3 -m venv \(name)"
        }
        return r.rebuild.replacingOccurrences(of: "{folder}", with: name)
    }
}

/// Names of files that are likely the only copy of something: keys, databases and settings.
public enum Precious {
    static let keys = ["*-keypair.json", "*.p12", "*.pfx", "*.p8", "*.keystore", "*.jks", "*.pem", "*.key"]
    static let data = ["*.sqlite", "*.sqlite3", "*.db", "*.db3", "*.mdf"]
    static let samples = [".env.example", ".env.sample", ".env.template", ".env.dist"]
    public static func key(_ n: String) -> Bool { any(keys, n.lowercased()) }
    public static func data(_ n: String) -> Bool { any(data, n.lowercased()) }
    public static func settings(_ n: String) -> Bool { n.hasPrefix(".env") && (n.count == 4 || n.dropFirst(4).first == ".") && !samples.contains(n) }
}

/// "*" stands for any text. Nothing else is special.
func fits(_ pattern: String, _ name: String) -> Bool {
    guard pattern.contains("*") else { return pattern == name }
    let parts = pattern.split(separator: "*", omittingEmptySubsequences: false).map(String.init); var rest = Substring(name)
    guard rest.hasPrefix(parts[0]) else { return false }; rest = rest.dropFirst(parts[0].count)
    for p in parts.dropFirst().dropLast() where !p.isEmpty { guard let r = rest.range(of: p) else { return false }; rest = rest[r.upperBound...] }
    return rest.hasSuffix(parts.last!)
}
func any(_ patterns: [String], _ name: String) -> Bool { patterns.contains { fits($0, name) } }
