import Foundation

// Which language a file is written in, by its name. Only code: pictures, data and documents are "other files".

public enum DevLanguages {
    private static let table: [(String, String)] = [
        ("JavaScript and TypeScript", "js jsx mjs cjs ts tsx mts cts vue svelte astro"), ("Python", "py pyi pyx ipynb"), ("Rust", "rs"), ("Go", "go templ"),
        ("Java and Kotlin", "java kt kts gradle groovy"), ("Swift and Objective-C", "swift m mm xib storyboard metal"), ("C and C++", "c h cc cpp cxx hh hpp hxx ino cu"), ("C# and .NET", "cs fs vb razor cshtml xaml csproj fsproj sln"),
        ("PHP", "php phtml"), ("Ruby", "rb erb rake gemspec slim haml"), ("Dart", "dart"), ("Elixir and Erlang", "ex exs erl hrl heex eex"), ("Haskell", "hs lhs cabal"), ("Scala", "scala sbt sc"), ("OCaml", "ml mli re rei"),
        ("Zig", "zig zon"), ("Clojure", "clj cljs cljc edn"), ("Game engines", "gd tscn tres gdshader uplugin uproject unity prefab shader hlsl glsl wgsl"), ("Terraform", "tf tfvars hcl"), ("R", "r rmd"), ("Solidity", "sol vy"),
        ("HTML and CSS", "html htm css scss sass less"), ("Shell", "sh bash zsh fish ps1 bat cmd"), ("SQL", "sql prisma"), ("Lua", "lua luau"), ("Perl", "pl pm"), ("Julia", "jl"), ("Nim", "nim"), ("Assembly", "asm s"), ("Fortran", "f f90 f95"), ("Lisp", "lisp el scm rkt"), ("Elm", "elm"), ("Nix", "nix"), ("Crystal", "cr"), ("V", "v"), ("D", "d"), ("Pascal", "pas"), ("Protobuf and GraphQL", "proto graphql gql thrift"),
    ]
    private static let byExt: [String: String] = { var o: [String: String] = [:]; for (l, e) in table { for x in e.split(separator: " ") { o[String(x)] = l } }; return o }()
    private static let byName: [String: String] = ["Dockerfile": "Shell", "Makefile": "C and C++", "CMakeLists.txt": "C and C++", "Rakefile": "Ruby", "Gemfile": "Ruby", "Podfile": "Ruby", "Jenkinsfile": "Java and Kotlin", "mix.lock": "Elixir and Erlang", "Justfile": "Shell"]
    public static func of(_ name: String) -> String? {
        if let l = byName[name] { return l }
        guard let i = name.lastIndex(of: "."), i != name.startIndex else { return nil }
        return byExt[name[name.index(after: i)...].lowercased()]
    }
}
