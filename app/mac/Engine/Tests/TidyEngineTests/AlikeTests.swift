import XCTest
@testable import TidyEngine

/// Pictures that look almost the same share a folder. Different ones stay apart. All made up.
final class AlikeTests: XCTestCase {
    private let mark: UInt64 = 0xAAAA_AAAA_AAAA_AAAA, same = PicturePrint(seen: [1, 0], fine: [1, 0])
    private func pic(_ n: String, _ text: String = "", _ m: UInt64? = nil, w: Int = 400, h: Int = 300, pixels: Int? = nil) -> Card {
        var c = Card(FileInfo(path: "/r/\(n)"), root: "/r"), r = Reading(); r.text = text; r.look = Look(mark: m ?? mark, sharp: 1, pixels: pixels ?? w * h, w: w, h: h); c.keep(r); return c
    }
    private func names(_ l: [[String]]) -> [[String]] { l.map { $0.map(baseOf) } }
    private let poster = "The quiet half of every garden Orchid Farm opens in the spring"

    func testWhatIsAlike() {
        func sets(_ l: [Card], any: Bool = false, _ p: @escaping (Card) -> PicturePrint? = { _ in PicturePrint(seen: [1, 0], fine: [1, 0]) }) -> [[String]] { names(alikeSets(l, anyShape: any, print: p)) }
        XCTAssertEqual(sets([pic("b.png"), pic("a.png", "", mark ^ 0xFF)]), [["a.png", "b.png"]], "8 of 64 may differ"); XCTAssertEqual(sets([pic("a.png"), pic("b.png", "", mark ^ 0x1FF)]), [])
        XCTAssertEqual(sets([pic("a.png"), pic("b.png")]) { PicturePrint(seen: $0.name == "a.png" ? [1, 0] : [0.5, 0], fine: [1, 0]) }, [], "the layout is the same, the picture is not"); XCTAssertEqual(sets([pic("a.png"), pic("b.png")]) { PicturePrint(seen: [1, 0], fine: $0.name == "a.png" ? [1, 0] : [0, 1]) }, [], "other colours")
        XCTAssertEqual(sets([pic("a.png"), pic("b.png")]) { _ in nil }, [], "a picture that can't be opened is like no other")
        let pay = "Payment successful Paid to Lake House From savings account Reference"; XCTAssertEqual(sets([pic("a.png", pay + " 5510 ₹450"), pic("b.png", pay + " 5520 ₹450")]), [], "another number is another payment"); XCTAssertEqual(sets([pic("a.png", pay + " 5510"), pic("b.png", pay + " 5510")]), [["a.png", "b.png"]])
        let card = "Garden club visitor please return this at the gate"; XCTAssertEqual(sets([pic("a.png", card + " Meera"), pic("b.png", card + " Heera")]), [], "another name"); XCTAssertEqual(sets([pic("a.png", card + " Row A"), pic("b.png", card + " Row B")]), [], "another seat"); XCTAssertEqual(sets([pic("a.png", card), pic("b.png", card + " today")]), [["a.png", "b.png"]])
        XCTAssertEqual(sets([pic("a.png", poster), pic("b.png", poster, w: 300, h: 300)]), [], "never for the Clean up page"); XCTAssertEqual(sets([pic("a.png", poster), pic("b.png", poster.replacingOccurrences(of: "Farm", with: "Fanm"), w: 300, h: 300)], any: true), [["a.png", "b.png"]], "one design in two shapes, with a reading mistake")
        XCTAssertEqual(sets([pic("a.png"), pic("b.png", "", mark ^ 0xFF), pic("c.png", "", mark ^ 0xFFFF)]), [["a.png", "b.png"]], "a is like b and b is like c, but a is not like c")
    }
    /// A round icon is often read as a 0 or an O. Real numbers still count.
    func testAnIconIsNotANumber() {
        func sets(_ a: String, _ b: String, w: Int = 400, _ p: @escaping (Card) -> PicturePrint = { _ in PicturePrint(seen: [1, 0], fine: [1, 0]) }) -> Int { alikeSets([pic("a.png", a), pic("b.png", b, w: w)], anyShape: true, print: p).count }
        XCTAssertEqual(sets("0\n" + poster, "O.\n" + poster), 1); XCTAssertEqual(sets("0\n" + poster, poster), 1); XCTAssertEqual(sets("0\n" + poster, "O.\n" + poster, w: 300), 1, "in two shapes too")
        XCTAssertEqual(sets("0\n" + poster, poster, w: 300), 0, "in two shapes, the 0 may be a number that was not read in the other"); XCTAssertEqual(sets("1\n" + poster, "2\n" + poster), 0); XCTAssertEqual(sets("0\n" + poster, "3\n" + poster), 0); XCTAssertEqual(sets("Level 1\n" + poster, "Level 2\n" + poster), 0); XCTAssertEqual(sets(poster + "\nRow 0", poster + "\nRow O"), 0, "only on a line of its own")
        var g = (0..<2304).map { UInt8($0 % 48 * 3) }; let plain = g, lighter = g.map { $0 / 2 + 90 }; for y in 20..<28 { for x in 20..<28 { g[y * 48 + x] = 255 } }; let other = g
        func grey(_ b: [UInt8]) -> (Card) -> PicturePrint { { PicturePrint(seen: [1, 0], fine: [1, 0], grey: $0.name == "a.png" ? plain : b) } }
        XCTAssertEqual(sets(poster, poster, grey(lighter)), 1, "only lighter"); XCTAssertEqual(sets("0\n" + poster, poster, grey(other)), 0, "one place is different: a number that was not read")
    }
    /// In another shape, about as much of each colour must be there.
    func testTwoShapesNeedTheSameColours() {
        func fine(_ red: Int) -> [Float] { let v = (0..<576).flatMap { i -> [Float] in i < red ? [0.6, -0.2, -0.2] : [-0.1, 0.1, 0.1] }, n = v.reduce(0) { $0 + $1 * $1 }.squareRoot(); return v.map { $0 / n } }
        func sets(_ a: Int, _ b: Int) -> Int { alikeSets([pic("a.png", poster), pic("b.png", poster, w: 300)], anyShape: true) { PicturePrint(seen: [1, 0], fine: fine($0.name == "a.png" ? a : b)) }.count }
        XCTAssertEqual(sets(200, 200), 1); XCTAssertEqual(sets(200, 300), 0)
    }
    private func tray(_ l: [Card], _ fn: (inout Context) -> Void = { _ in }, before: [TrayItem] = []) -> [String: TrayItem] {
        var c = Context(); c.bayes = Bayes(); fn(&c); let s = alikeSets(l, anyShape: true) { _ in same }
        return Dictionary(uniqueKeysWithValues: makeTray(l, ctx: c, alike: s, before: before).map { ($0.card.name, $0) })
    }
    func testOneFolder() throws {
        let l = [pic("Screenshot 2026-12-04 at 10.00.png", poster, pixels: 5), pic("Screenshot 2026-12-05 at 11.00.png", poster, pixels: 6), pic("garden.png", poster, pixels: 9)]
        var t = tray(l); XCTAssertEqual(Set(t.values.map(\.folder)), ["Screenshots"], "most of them are there"); XCTAssertEqual(t["garden.png"]?.near, "Screenshot 2026-12-05 at 11.00.png"); XCTAssertTrue(t["garden.png"]!.plan.why.contains { $0.contains("almost the same") }); XCTAssertNil(t["garden.png"]?.copyOf, "it is not a copy")
        t = tray([l[0], l[2]]); XCTAssertEqual(Set(t.values.map(\.folder)), ["Photos"], "one each: the larger picture decides")
        t = tray(l) { $0.rules = [try! parseRule("files named garden go to Lake")] }; XCTAssertEqual(Set(t.values.map(\.folder)), ["Lake"], "a rule wins, and the others follow")
        t = tray(l) { $0.rules = [try! parseRule("files named garden go to Lake"), try! parseRule("screenshots go to Shed")] }; XCTAssertEqual(t["garden.png"]?.folder, "Lake"); XCTAssertEqual(t[l[0].name]?.folder, "Shed", "two rules: each file keeps its own")
        var h = tray(l)[l[0].name]!; h.folder = "Mine"; h.byHand = true; h.on = true; t = tray(l, before: [h]); XCTAssertEqual(Set(t.values.map(\.folder)), ["Mine"], "your own choice wins")
    }
    func testPapersDoNotFollow() {
        let pay = "Payment successful\nPaid to Lake House\nAmount paid ₹450.00\nUPI transaction ID 5510\nFrom savings account", l = [pic("a.png", pay, pixels: 5), pic("Screenshot 2026-12-04 at 10.00.png", pay, pixels: 9)]
        XCTAssertFalse(plainPicture("photo", nil, l[0])); XCTAssertFalse(plainPicture("upi", nil, l[0])); XCTAssertFalse(plainPicture("identity", nil, pic("c.png"))); XCTAssertTrue(plainPicture("photo", nil, pic("c.png", poster)))
        XCTAssertTrue(tray(l).values.allSatisfy { $0.near == nil }); XCTAssertEqual(lookAlikes(l, [l.map(\.path)]), [], "never shown on the Clean up page")
    }
    func testOnePictureAlwaysStays() {
        let l = [pic("a.png", pixels: 9), pic("b.png", pixels: 9), pic("c.png", pixels: 5), pic("d.png", pixels: 4)].map { var c = $0; c.kind = "photo"; return c }, all = [l.map(\.path)], copy = CopySet(keep: l[0].info, extra: [l[1].info])
        let g = cleanUp(l, apps: [], copies: [copy], alike: all, now: 9e15), gone = Set(g.flatMap(\.items).map(\.file.name)); XCTAssertEqual(gone, ["b.png", "c.png", "d.png"]); XCTAssertEqual(g.map(\.id), ["copies", "alike"]); XCTAssertEqual(g[1].items.map(\.keep), ["/r/a.png", "/r/a.png"])
    }
    func testAWaitingPictureStillWaits() {
        let long = Array(repeating: poster, count: 4).joined(separator: " and "), l = [pic("garden.png", long), pic("Screenshot 2026-12-04 at 10.00.png", long)], alone = tray([l[0]])["garden.png"]!; XCTAssertTrue(alone.waits)
        let t = tray(l)["garden.png"]!; XCTAssertEqual(t.folder, "Screenshots"); XCTAssertTrue(t.waits, "a likeness makes nothing sure")
    }
    /// Apple's comparison on this Mac, with pictures drawn here.
    func testRealPictures() throws {
        let w = World([:]); func draw(_ n: String, _ size: Int, _ round: Bool) throws -> Card {
            let c = CGContext(data: nil, width: size * 4, height: size * 3, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!, s = CGFloat(size)
            c.setFillColor(CGColor(red: 0.9, green: 0.8, blue: 0.6, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: s * 4, height: s * 3)); c.setFillColor(CGColor(red: 0.1, green: 0.4, blue: 0.3, alpha: 1)); if round { c.fillEllipse(in: CGRect(x: s, y: s / 2, width: s * 2, height: s * 2)) } else { c.fill(CGRect(x: s / 4, y: s / 4, width: s, height: s * 2.5)) }
            let p = join(w.root, n), d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: p) as CFURL, "public.png" as CFString, 1, nil)!; CGImageDestinationAddImage(d, c.makeImage()!, nil); CGImageDestinationFinalize(d)
            var x = Card(FileInfo(path: p), root: w.root), r = Reading(); r.look = Look(mark: mark, sharp: 1, pixels: size * size * 12, w: size * 4, h: size * 3); x.keep(r); return x
        }
        let l = [try draw("big.png", 200, true), try draw("other.png", 200, false), try draw("small.png", 150, true)]; guard picturePrint(l[0].path, disk: w.disk) != nil else { throw XCTSkip("Apple's picture comparison does not run here") }
        XCTAssertEqual(names(alikeSets(l) { picturePrint($0.path, disk: w.disk) }), [["big.png", "small.png"]])
    }
}
