import Foundation

// What the app keeps between starts: your choices, your rules, what it learned, and what it read in each file.

public struct Source: Codable, Hashable, Identifiable, Sendable {
    public var path: String; public var on = true; public var auto = true; public var note: String? = nil
    public var id: String { path }; public var name: String { baseOf(path) }
    public init(_ path: String, on: Bool = true, auto: Bool = true, note: String? = nil) { self.path = path; self.on = on; self.auto = auto; self.note = note }
}
public struct Prefs: Codable, Hashable, Sendable {
    public var sources: [Source] = []; public var destination: String? = nil; public var folderNames: [String: String] = [:]; public var rename = RenameWhich.unclear; public var dateAt = DateAt.start; public var photoGroups = true; public var fyStart = 4; public var rules: [Rule] = []; public var memory = Memory()
    public var auto = false; public var toured = false; public var tried = false; public var appleModel = true; public var meaning = true; public var eventsForPhotos = false; public var arrivals = "top"; public var quietFocus = true; public var quietFull = true; public var sounds = false; public var hideFromCapture = false; public var menuBar = true; public var atLogin = false; public var look = "auto"; public var icon = "marble"; public var seasons = true; public var motion = true; public var textScale = 1.0; public var mail = false; public var camera = true; public var language = ""; public var speech = "en-IN"
    public var autoWhen = AutoWhen.once; public var autoAt = 1140; public var autoLast = 0.0 // the evening time in minutes from midnight, and the last sort that was due
    public var clean = [String: Double](); public var cleanIgnore: [String] = []; public var leaveOut: [String] = []; public var unlock: Bool? = nil; public var devRoots: [String] = []; public var devRemind = false; public var devReminded = 0.0; public var readers: Int? = nil; public var labels: Int? = nil
    public init() {}
    /// Missing keys take their usual value, so an older settings file always opens.
    public init(from d: Decoder) throws {
        self.init(); let c = try d.container(keyedBy: CodingKeys.self)
        func g<T: Decodable>(_ k: CodingKeys, _ v: inout T) { if let x = try? c.decodeIfPresent(T.self, forKey: k) { v = x } }
        g(.sources, &sources); destination = try? c.decodeIfPresent(String.self, forKey: .destination); g(.folderNames, &folderNames); g(.rename, &rename); g(.dateAt, &dateAt); g(.photoGroups, &photoGroups); g(.fyStart, &fyStart); g(.rules, &rules); g(.memory, &memory)
        g(.auto, &auto); g(.toured, &toured); g(.tried, &tried); g(.appleModel, &appleModel); g(.meaning, &meaning); g(.eventsForPhotos, &eventsForPhotos); g(.arrivals, &arrivals); g(.quietFocus, &quietFocus); g(.quietFull, &quietFull); g(.sounds, &sounds); g(.hideFromCapture, &hideFromCapture); g(.menuBar, &menuBar); g(.atLogin, &atLogin); g(.look, &look); g(.icon, &icon); g(.seasons, &seasons); g(.motion, &motion); g(.textScale, &textScale); g(.mail, &mail); g(.camera, &camera); g(.language, &language); g(.speech, &speech); g(.autoWhen, &autoWhen); g(.autoAt, &autoAt); g(.autoLast, &autoLast)
        g(.clean, &clean); g(.cleanIgnore, &cleanIgnore); g(.leaveOut, &leaveOut); g(.devRoots, &devRoots); g(.devRemind, &devRemind); g(.devReminded, &devReminded); readers = try? c.decodeIfPresent(Int.self, forKey: .readers); labels = try? c.decodeIfPresent(Int.self, forKey: .labels)
    }
    public func context(_ bayes: Bayes?) -> Context { var c = Context(); c.bayes = bayes; c.trained = PaperReader.shared; c.rules = rules; c.learned = memory; c.folderNames = folderNames; c.rename = rename; c.dateAt = dateAt; c.photoGroups = photoGroups; c.fyStart = fyStart; c.today = isoLocal(Date()); return c }
}

/// Keeps one JSON file safe: writes a new file beside it and swaps, so a stop in the middle leaves the old one whole.
public final class Store: @unchecked Sendable {
    public let support: String; private let lock = NSLock()
    public init(support: String) { self.support = support; try? Disk().mkdirAll(support); try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: support) }
    public func load<T: Decodable>(_ t: T.Type, _ name: String) -> T? {
        let p = join(support, name); guard let d = FileManager.default.contents(atPath: p) else { return nil }
        if let x = try? JSONDecoder().decode(t, from: d) { return x }
        try? FileManager.default.moveItem(atPath: p, toPath: p + ".unreadable-\(Int(Date().timeIntervalSince1970))"); return nil // keep what could not be read
    }
    public func save<T: Encodable>(_ v: T, _ name: String) { lock.lock(); defer { lock.unlock() }; let e = JSONEncoder(); e.outputFormatting = [.withoutEscapingSlashes]; guard let d = try? e.encode(v) else { return }; let u = URL(fileURLWithPath: join(support, name)); try? d.write(to: u, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path) }
}

/// What was read, by file. A file that moved keeps its card, because the disk number stays the same.
public struct Shelf: Sendable {
    public private(set) var cards: [String: Card] = [:]
    private var byInode: [UInt64: String] = [:]; private let walls: PrivateFolders
    public init(_ l: [Card] = [], walls: PrivateFolders = .shared) { self.walls = walls; for c in l { put(c) } }
    public var all: [Card] { cards.values.sorted { $0.path < $1.path } }
    /// Nothing about a file in a private folder is kept.
    public mutating func put(_ c: Card) { if walls.covers(c.path) { return }; cards[c.path] = c; if c.inode != 0 { byInode[c.inode] = c.path } }
    /// Changes the card at this path if it is there and nothing a decision depends on changed since. Never adds a card.
    @discardableResult public mutating func update(_ path: String, ifSame i: DecisionInput, _ change: (inout Card) -> Void) -> Bool { guard var c = cards[path], DecisionInput(c) == i else { return false }; change(&c); cards[path] = c; return true }
    public mutating func drop(_ path: String) { if let c = cards.removeValue(forKey: path), byInode[c.inode] == path { byInode[c.inode] = nil } }
    /// The saved card for this file if nothing in it changed, moved to its new place when needed.
    public mutating func known(_ f: FileInfo, root: String) -> Card? {
        func same(_ c: Card) -> Bool { c.size == f.size && abs(c.mtime - f.mtime) < 1 && c.ext == f.ext && c.group == f.group } // a newer version may open files that an older one did not
        if var c = cards[f.path], same(c) { if let s = f.site, s != c.site { c.site = s; put(c) }; return c }
        guard let p = byInode[f.inode], f.inode != 0, var c = cards[p], same(c) else { return nil }
        drop(p); c.path = f.path; c.name = f.name; c.folder = f.folder; c.root = root; if let s = f.site { c.site = s }; put(c); return c
    }
    /// Forget files that are gone from this folder.
    public mutating func keep(_ paths: Set<String>, under root: String) { for p in cards.keys where p.hasPrefix(root + "/") && !paths.contains(p) { drop(p) } }
}
