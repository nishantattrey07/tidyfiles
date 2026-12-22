import Foundation

// Caches that tools share between all your projects. They are outside the folders you chose, so TidyFiles looks at exactly these places, and only when you ask.
// What each official page says is in docs/designs/developer-cleanup-folders.md.

public struct DevCacheRule: Sendable, Identifiable, Hashable {
    public var id: String, language: String, tool: String
    /// Folders in your home folder.
    public var paths: [String]
    public var back: String, lose: String
    /// While one of these runs, the cache is in use.
    public var apps: [String] = []
    public var caution: String? = nil
    /// The tool's own page says that only the tool may clear it. TidyFiles shows this command and moves nothing.
    public var command: String? = nil
    public var source: String
}
public struct DevCache: Identifiable, Hashable, Sendable {
    public var rule: DevCacheRule, parts: [Part] = [], state = DevState.keep, reasons: [DevReason] = []
    public struct Part: Hashable, Sendable { public var path: String, own: Int64, inode: UInt64 }
    public var id: String { rule.id }; public var own: Int64 { parts.reduce(0) { $0 + $1.own } }
}
public enum DevCaches {
    public static let all: [DevCacheRule] = [
        DevCacheRule(id: "xcode", language: "Swift and Objective-C", tool: "Xcode build data", paths: ["Library/Developer/Xcode/DerivedData"], back: "Build the project in Xcode", lose: "Nothing of yours. Each project builds from the start once", apps: ["Xcode", "xcodebuild"], caution: "Apple has no manual page on this folder, only answers on its forum. Each project builds from the start once", source: "https://developer.apple.com/forums/thread/81265"),
        DevCacheRule(id: "npm", language: "JavaScript and TypeScript", tool: "npm", paths: [".npm/_cacache"], back: "npm install", lose: "Nothing of yours", apps: ["npm", "npm install"], source: "https://docs.npmjs.com/cli/v11/commands/npm-cache"),
        DevCacheRule(id: "yarn", language: "JavaScript and TypeScript", tool: "Yarn", paths: ["Library/Caches/Yarn"], back: "yarn install", lose: "Nothing of yours", apps: ["yarn"], source: "https://classic.yarnpkg.com/en/docs/cli/cache"),
        DevCacheRule(id: "bun", language: "JavaScript and TypeScript", tool: "Bun", paths: [".bun/install/cache"], back: "bun install", lose: "Nothing of yours. A project that links to it needs bun install again", apps: ["bun"], caution: "A project that links to this store needs bun install again before it runs", source: "https://bun.com/docs/pm/cli/pm"),
        DevCacheRule(id: "pnpm", language: "JavaScript and TypeScript", tool: "pnpm", paths: ["Library/pnpm/store"], back: "pnpm install", lose: "", command: "pnpm store prune", source: "https://pnpm.io/cli/store"),
        DevCacheRule(id: "cypress", language: "JavaScript and TypeScript", tool: "Cypress", paths: ["Library/Caches/Cypress"], back: "npx cypress install", lose: "Nothing of yours", apps: ["Cypress"], source: "https://docs.cypress.io/app/references/advanced-installation"),
        DevCacheRule(id: "playwright", language: "JavaScript and TypeScript", tool: "Playwright browsers", paths: ["Library/Caches/ms-playwright"], back: "npx playwright install", lose: "Nothing of yours", source: "https://playwright.dev/docs/browsers"),
        DevCacheRule(id: "cargo", language: "Rust", tool: "Cargo downloads", paths: [".cargo/registry/cache", ".cargo/registry/src", ".cargo/git/checkouts", ".cargo/git/db"], back: "cargo build", lose: "Nothing of yours. Your sign-in in credentials.toml stays", apps: ["cargo", "rustc"], source: "https://doc.rust-lang.org/cargo/guide/cargo-home.html"),
        DevCacheRule(id: "go.mod", language: "Go", tool: "Go modules", paths: ["go/pkg/mod"], back: "go mod download", lose: "Nothing of yours", apps: ["go"], source: "https://pkg.go.dev/cmd/go"),
        DevCacheRule(id: "go.build", language: "Go", tool: "Go build cache", paths: ["Library/Caches/go-build"], back: "go build ./...", lose: "Nothing of yours; the next build is slower", apps: ["go"], source: "https://pkg.go.dev/cmd/go"),
        DevCacheRule(id: "pip", language: "Python", tool: "pip", paths: ["Library/Caches/pip"], back: "pip install", lose: "Nothing of yours", apps: ["pip"], source: "https://pip.pypa.io/en/stable/topics/caching/"),
        DevCacheRule(id: "poetry", language: "Python", tool: "Poetry downloads", paths: ["Library/Caches/pypoetry/cache", "Library/Caches/pypoetry/artifacts"], back: "poetry install", lose: "Nothing of yours. The environments beside them stay", apps: ["poetry"], source: "https://python-poetry.org/docs/configuration/"),
        DevCacheRule(id: "uv", language: "Python", tool: "uv", paths: [".cache/uv"], back: "uv sync", lose: "", command: "uv cache clean", source: "https://docs.astral.sh/uv/concepts/cache/"),
        DevCacheRule(id: "huggingface", language: "Python", tool: "Hugging Face models", paths: [".cache/huggingface/hub"], back: "hf download", lose: "Models can be many gigabytes, and some need your access again. Your sign-in stays", caution: "Large models take long to download again, and some need permission", source: "https://huggingface.co/docs/huggingface_hub/guides/manage-cache"),
        DevCacheRule(id: "gradle", language: "Java and Kotlin", tool: "Gradle", paths: [".gradle/caches", ".gradle/wrapper/dists"], back: "./gradlew build", lose: "Nothing of yours. gradle.properties stays", apps: ["java", "Android Studio", "studio"], source: "https://docs.gradle.org/current/userguide/directory_layout.html"),
        DevCacheRule(id: "maven", language: "Java and Kotlin", tool: "Maven", paths: [".m2/repository"], back: "mvn package", lose: "Packages that you built and installed only here", apps: ["java", "mvn"], caution: "It can hold packages that you built here and published nowhere", source: "https://maven.apache.org/guides/introduction/introduction-to-repositories.html"),
        DevCacheRule(id: "composer", language: "PHP", tool: "Composer", paths: ["Library/Caches/composer", ".composer/cache"], back: "composer install", lose: "Nothing of yours", apps: ["composer"], source: "https://getcomposer.org/doc/03-cli.md"),
        DevCacheRule(id: "cocoapods", language: "Swift and Objective-C", tool: "CocoaPods", paths: ["Library/Caches/CocoaPods"], back: "pod install", lose: "Nothing of yours", apps: ["pod"], source: "https://guides.cocoapods.org/terminal/commands.html"),
        DevCacheRule(id: "nuget", language: "C# and .NET", tool: "NuGet", paths: [".nuget/packages"], back: "dotnet restore", lose: "Nothing of yours", apps: ["dotnet"], source: "https://learn.microsoft.com/en-us/nuget/consume-packages/managing-the-global-packages-and-cache-folders"),
        DevCacheRule(id: "pub", language: "Dart", tool: "Dart and Flutter packages", paths: [".pub-cache/hosted"], back: "dart pub get", lose: "Nothing of yours. Tools that you activated may need activating again", apps: ["dart", "flutter"], caution: "Tools that you activated with dart pub global may need activating again", source: "https://dart.dev/tools/pub/cmd/pub-cache"),
        DevCacheRule(id: "homebrew", language: "Shell", tool: "Homebrew downloads", paths: ["Library/Caches/Homebrew"], back: "brew install", lose: "Nothing of yours. Installed programs stay", apps: ["brew"], source: "https://docs.brew.sh/FAQ"),
    ]
    /// The caches that exist on this Mac, the largest first.
    public static func look(home: String, scan: DevScan, stopped: () -> Bool = { false }) -> [DevCache] {
        let running = Set(scan.programs().map(\.name)); return all.compactMap { stopped() ? nil : one($0, home, scan, running) }.sorted { ($0.own, $1.id) > ($1.own, $0.id) }
    }
    private static func one(_ r: DevCacheRule, _ home: String, _ scan: DevScan, _ running: Set<String>) -> DevCache? {
        var c = DevCache(rule: r), keep: [DevReason] = [], check: [DevReason] = []
        for p in r.paths.map({ join(home, $0) }) {
            guard let s = (try? scan.disk.stat(p)) ?? nil else { continue }; if s.isLink { keep.append(DevReason("link")); continue }; guard s.isDir else { continue }
            var seen = Set<UInt64>(); let w = scan.weigh(p, look: false, seen: &seen); c.parts.append(DevCache.Part(path: p, own: w.own, inode: s.inode)); if w.unreadable > 0 { keep.append(DevReason("unread")) }; if w.cloudOnly { keep.append(DevReason("cloud")) }
        }
        guard !c.parts.isEmpty || !keep.isEmpty else { return nil }
        if let m = r.command { keep.append(DevReason("command", m)) }
        if let a = r.apps.first(where: running.contains) { check.append(DevReason("open", a)) }
        if let w = r.caution { check.append(DevReason("rule", w)) }
        c.state = keep.isEmpty ? check.isEmpty ? .ready : .check : .keep; c.reasons = keep + check; return c
    }
    /// Looks once more, just before the move. Nil when it is still what the person saw.
    public static func check(_ c: DevCache, _ part: DevCache.Part, scan: DevScan) -> String? {
        guard let s = (try? scan.disk.stat(part.path)) ?? nil else { return "The folder is no longer there" }
        if let a = c.rule.apps.first(where: Set(scan.programs().map(\.name)).contains), !c.reasons.contains(DevReason("open", a)) { return "\(a) is running now, so I left it" }
        var seen = Set<UInt64>(); let w = scan.weigh(part.path, look: false, seen: &seen)
        return s.isDir && s.inode == part.inode && c.state != .keep && w.unreadable == 0 && !w.cloudOnly ? nil : "It changed after the preview, so I left it"
    }
}
