import SwiftUI
import TidyEngine

// Colours, type and the small parts that every page uses.
// The look is a post office's sorting room: loose files in a pile, and a wall of pigeonholes with a name plate on each.
// A cream plate is always a folder. A yellow label is always something that needs you. Red is the frame.

extension Color {
    init(_ light: UInt32, _ dark: UInt32, _ la: Double = 1, _ da: Double = 1) {
        self.init(nsColor: NSColor(name: nil) { a in
            let d = a.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua]).map { $0 == .darkAqua || $0 == .accessibilityHighContrastDarkAqua } ?? false
            let v = d ? dark : light
            return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: d ? da : la)
        })
    }
}

enum Tint {
    static let page = Color(0xF7F4F1, 0x1E1514), side = Color(0xECE4DE, 0x160F0E), panel = Color(0xFFFFFF, 0x2A1E1B), line = Color(0xD9CCC4, 0x4A3430), well = Color(0x241917, 0xF6ECE0, 0.06, 0.08)
    static let ink = Color(0x241917, 0xF6ECE0), soft = Color(0x5F4E48, 0xCDB9AC), faint = Color(0x75635C, 0xAB978A)
    /// Links and small marks in text. `mark` is the filled red under white text.
    static let accent = Color(0xA5301D, 0xFF9D84), mark = Color(0xB8402D, 0xB8402D), onMark = Color.white, button = Color(0xB93A26, 0xC63F2A), lip = Color(0x7F2516, 0x852817)
    static let good = Color(0x2C6B3F, 0x93D3A4), bad = Color(0xA5301D, 0xFF9D84), warn = Color(0x8A5A00, 0xF3C545)
    static let yellow = Color(0xF3C545, 0xF3C545), onYellow = Color(0x2A1D06, 0x2A1D06)
    // The wall
    static let frame = Color(0xC4432F, 0xA93A28), frameTop = Color(0xE07A66, 0xD65A44), frameLow = Color(0x93301F, 0x7C2718), hole = Color(0x3A2A26, 0x0F0908)
    static let plate = Color(0xFFFDF8, 0xF3EAD8), onPlate = Color(0x241917, 0x1E1514), plateSoft = Color(0x5F4E48, 0x4F423C), plateCount = Color(0xA5301D, 0x9C2F1E)
}

/// What is in the envelope. One colour each, the same on every page.
enum Post: CaseIterable {
    case papers, pictures, money, sound, code
    var color: Color { switch self { case .papers: Color(0xEFE6D2, 0xEFE6D2); case .pictures: Color(0x8FC6DE, 0x8FC6DE); case .money: Color(0x93D3A4, 0x93D3A4); case .sound: Color(0xF0CD5A, 0xF0CD5A); case .code: Color(0xC3A6EE, 0xC3A6EE) } }
    var fold: Color { switch self { case .papers: Color(0x877D73, 0x877D73); case .pictures: Color(0x566D79, 0x566D79); case .money: Color(0x59745C, 0x59745C); case .sound: Color(0x877137, 0x877137); case .code: Color(0x705D81, 0x705D81) } }
    var name: LocalizedStringKey { switch self { case .papers: "Documents"; case .pictures: "Pictures"; case .money: "Money"; case .sound: "Sound and video"; case .code: "Code and design" } }
    static func of(_ folder: String) -> Post { switch folder.split(separator: "/").first.map(String.init) ?? folder { case "Finance": .money; case "Photos", "Screenshots": .pictures; case "Audio", "Video", "Screen recordings": .sound; case "Code", "Design", "Installers", "Archives": .code; default: .papers } }
    static func of(_ c: Card) -> Post { of(KINDS[c.kind]?.folder ?? c.folder) }
}

/// Text sizes follow the size you choose in Settings.
struct TextScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
extension EnvironmentValues { var textScale: CGFloat { get { self[TextScaleKey.self] } set { self[TextScaleKey.self] = newValue } } }
struct TypeSize: ViewModifier {
    @Environment(\.textScale) var k; var size: CGFloat; var weight: Font.Weight; var design: Font.Design
    func body(content: Content) -> some View { content.font(.system(size: size * k, weight: weight, design: design)) }
}
/// Labels, buttons and headings are set in Barlow Condensed, which comes with the app. Letters it does not have, such as Hindi, come from the system font.
enum Face {
    private static let ready: Void = { for n in ["BarlowCondensed-SemiBold", "BarlowCondensed-Medium"] { if let u = Bundle.main.url(forResource: n, withExtension: "ttf") { CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil) } } }()
    static func label(_ size: CGFloat, light: Bool = false) -> Font { _ = ready; return .custom(light ? "BarlowCondensed-Medium" : "BarlowCondensed-SemiBold", fixedSize: size) }
}
struct LabelSize: ViewModifier {
    @Environment(\.textScale) var k; var size: CGFloat; var light: Bool
    func body(content: Content) -> some View { content.font(Face.label(size * k, light: light)) }
}
extension View {
    func type(_ size: CGFloat, _ weight: Font.Weight = .regular, _ design: Font.Design = .default) -> some View { modifier(TypeSize(size: size, weight: weight, design: design)) }
    func label(_ size: CGFloat, light: Bool = false) -> some View { modifier(LabelSize(size: size, light: light)) }
    func panel(_ radius: CGFloat = 3, fill: Color = Tint.panel) -> some View { background(RoundedRectangle(cornerRadius: radius).fill(fill)).overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Tint.line)) }
    func say(_ s: String) -> some View { accessibilityLabel(Text(s)).help(s) }
}

/// The page heading: large, condensed and in one colour.
struct Heading: View {
    var text: Text; var size: CGFloat = 44
    init(_ t: LocalizedStringKey, size: CGFloat = 44) { text = Text(t); self.size = size }
    init(verbatim t: String, size: CGFloat = 44) { text = Text(verbatim: t); self.size = size }
    init(parts: [LocalizedStringKey], size: CGFloat = 44) { text = parts.reduce(Text(verbatim: "")) { a, b in Text("\(a)\(Text(b))") }; self.size = size }
    var body: some View { text.label(size).foregroundStyle(Tint.ink).accessibilityAddTraits(.isHeader).fixedSize(horizontal: false, vertical: true) }
}
/// The name of a page and one line about it.
struct Title<S: View>: View {
    var text: Heading; @ViewBuilder var line: S
    init(_ t: LocalizedStringKey, @ViewBuilder line: () -> S) { text = Heading(t); self.line = line() }
    init(_ h: Heading, @ViewBuilder line: () -> S) { text = h; self.line = line() }
    var body: some View { VStack(alignment: .leading, spacing: 2) { text; line.type(13.5).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true) } }
}
/// A small heading over a group.
struct Small: View { var t: LocalizedStringKey; init(_ t: LocalizedStringKey) { self.t = t }; var body: some View { Text(t).label(16).foregroundStyle(Tint.soft).accessibilityAddTraits(.isHeader) } }

/// The one red button on a page. Its lower edge goes down when you press it.
struct MainButton: ButtonStyle {
    var size: CGFloat = 18; @Environment(\.isEnabled) var on; @Environment(\.textScale) var k
    func makeBody(configuration c: Configuration) -> some View {
        let down = c.isPressed && on
        c.label.label(size).foregroundStyle(on ? Color.white : Tint.faint).lineLimit(1).padding(.horizontal, 18).padding(.bottom, down ? 0 : 3).padding(.top, down ? 3 : 0).frame(height: (size * 2.2).rounded() * k)
            .background(alignment: .bottom) { if on { ZStack(alignment: .bottom) { Tint.button; if !down { Tint.lip.frame(height: 4) } } } else { Tint.well } }
            .clipShape(RoundedRectangle(cornerRadius: 3)).contentShape(Rectangle())
    }
}
struct QuietButton: ButtonStyle {
    var tint: Color = Tint.ink; @State private var over = false; @Environment(\.isEnabled) var on; @Environment(\.textScale) var k
    func makeBody(configuration c: Configuration) -> some View {
        c.label.label(15.5).foregroundStyle(on ? tint : Tint.faint).lineLimit(1).padding(.horizontal, 12).frame(height: 30 * k)
            .background(RoundedRectangle(cornerRadius: 3).fill(Tint.panel)).overlay(RoundedRectangle(cornerRadius: 3).fill(c.isPressed ? Tint.line : over && on ? Tint.well : .clear)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(over && on ? Tint.faint : Tint.line))
            .contentShape(Rectangle()).onHover { over = $0 }
    }
}
struct LinkButton: ButtonStyle {
    var tint: Color = Tint.accent; @State private var over = false
    func makeBody(configuration c: Configuration) -> some View { c.label.label(15.5).foregroundStyle(tint).underline(over).opacity(c.isPressed ? 0.6 : 1).contentShape(Rectangle()).onHover { over = $0 } }
}
/// A small square button with one sign on it.
struct SignButton: ButtonStyle {
    var size: CGFloat = 28; @State private var over = false
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: size * 0.44, weight: .medium)).foregroundStyle(over ? Tint.ink : Tint.soft).frame(width: size, height: size).background(RoundedRectangle(cornerRadius: 3).fill(over ? Tint.well : Tint.panel)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Tint.line)).opacity(c.isPressed ? 0.7 : 1).contentShape(Rectangle()).onHover { over = $0 }
    }
}
/// Red tabs in a row: one is on.
struct Tabs<T: Hashable>: View {
    var items: [(T, LocalizedStringKey, Int)]; @Binding var at: T; var size: CGFloat = 17
    var body: some View {
        HStack(spacing: 6) {
            ForEach(items, id: \.0) { x in let on = x.0 == at
                Button { at = x.0 } label: { HStack(spacing: 7) { Text(x.1).label(size); if x.2 > 0 { Text(verbatim: x.2.formatted()).label(size - 1, light: true).opacity(0.85) } }.lineLimit(1).fixedSize().foregroundStyle(on ? Tint.onMark : Tint.ink).padding(.horizontal, 14).padding(.vertical, 6).background(RoundedRectangle(cornerRadius: 3).fill(on ? Tint.mark : Tint.panel)).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// A folder's name plate: cream, with its name, the folder around it when there is room, and how many files it holds.
struct Plate<N: View>: View {
    enum Look { case folder, chosen, needsYou }
    var name: String; var parent: String?; var size: CGFloat; var look: Look; var count: N
    init(_ name: String, parent: String? = nil, size: CGFloat = 15.5, look: Look = .folder, @ViewBuilder count: () -> N) { self.name = name; self.parent = parent; self.size = size; self.look = look; self.count = count() }
    private var ink: Color { switch look { case .folder: Tint.onPlate; case .chosen: .white; case .needsYou: Tint.onYellow } }
    var body: some View {
        HStack(spacing: 6) {
            ViewThatFits(in: .horizontal) {
                if let parent { HStack(alignment: .firstTextBaseline, spacing: 6) { Text(verbatim: name).label(size); Text(verbatim: parent).label(size - 3, light: true).foregroundStyle(look == .folder ? Tint.plateSoft : ink) }.fixedSize() }
                Text(verbatim: name).label(size).fixedSize()
                Text(verbatim: name).label(size).lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.8)
            }.frame(maxWidth: .infinity, alignment: .leading)
            count.label(size).monospacedDigit().foregroundStyle(look == .folder ? Tint.plateCount : ink).fixedSize()
        }.foregroundStyle(ink).padding(.horizontal, 7).padding(.vertical, size > 20 ? 3 : 1).background(RoundedRectangle(cornerRadius: 2).fill(look == .folder ? Tint.plate : look == .chosen ? Tint.onPlate : Tint.yellow))
    }
}
extension Plate where N == Text { init(_ name: String, _ n: Int, parent: String? = nil, size: CGFloat = 15.5, look: Look = .folder) { self.init(name, parent: parent, size: size, look: look) { Text(verbatim: n.formatted()) } } }
/// "Photos/People" is the folder People, inside Photos.
func plateNames(_ folder: String) -> (String, String?) { let p = folder.split(separator: "/").map(String.init); return (p.last ?? folder, p.count > 1 ? p.dropLast().joined(separator: " › ") : nil) }
/// A folder's name in a row of text.
struct FolderTag: View {
    var folder: String; var size: CGFloat = 13.5
    var body: some View { Text(verbatim: folder.isEmpty ? String(localized: "Stays here") : folder.replacingOccurrences(of: "/", with: " › ")).label(size).lineLimit(1).foregroundStyle(Tint.onPlate).padding(.horizontal, 7).padding(.vertical, 1.5).background(RoundedRectangle(cornerRadius: 2).fill(Tint.plate)).overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Tint.line)) }
}
/// Yellow: this one needs you.
struct Sticker: View { var t: Text; var size: CGFloat = 15; init(_ t: LocalizedStringKey, size: CGFloat = 15) { self.t = Text(t); self.size = size }; var body: some View { t.label(size).lineLimit(1).foregroundStyle(Tint.onYellow).padding(.horizontal, 8).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: 2).fill(Tint.yellow)).fixedSize() } }
/// A small square of one colour, in front of a word.
struct Dab: View { var color: Color; var size: CGFloat = 10; var body: some View { RoundedRectangle(cornerRadius: 1).fill(color).frame(width: size, height: size).accessibilityHidden(true) } }

/// Nothing here yet: an empty set of pigeonholes and one sentence.
struct Empty: View {
    var title: LocalizedStringKey; var text: LocalizedStringKey
    var body: some View {
        VStack(spacing: 10) {
            Holes(done: 0).frame(width: 168, height: 104).padding(.bottom, 8)
            Text(title).label(24).foregroundStyle(Tint.ink); Text(text).type(13).foregroundStyle(Tint.soft).multilineTextAlignment(.center).frame(maxWidth: 400)
        }.frame(maxWidth: .infinity).padding(.vertical, 60).accessibilityElement(children: .combine)
    }
}
/// Small lines of text in a row, split by dots.
struct Dots: View { var items: [String]; var body: some View { Text(verbatim: items.filter { !$0.isEmpty }.joined(separator: "  ·  ")).type(12).foregroundStyle(Tint.soft) } }
func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n.formatted()) \(n == 1 ? one : many)" }

/// "1 file", "12 files": the count and its word, ready to stand in a sentence.
func files(_ n: Int) -> String { n == 1 ? String(localized: "1 file") : String(localized: "\(n) files") }
func folders(_ n: Int) -> String { n == 1 ? String(localized: "1 folder") : String(localized: "\(n) folders") }
func photos(_ n: Int) -> String { n == 1 ? String(localized: "1 photo") : String(localized: "\(n) photos") }
