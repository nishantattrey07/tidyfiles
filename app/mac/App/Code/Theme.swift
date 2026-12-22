import SwiftUI
import TidyEngine

// Colours, type and the small parts that every page uses.
// The look is stone inlay: pale marble, and a coloured stone for each folder.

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
    static let marble = Color(0xF1F3F0, 0x111614), marbleEdge = Color(0xE4E8E3, 0x0C100E), side = Color(0xE7EBE6, 0x161C1A), card = Color(0xFFFFFF, 0x1C2421), cardEdge = Color(0x1B2A24, 0xDDEBE4, 0.09, 0.10), well = Color(0x1B2A24, 0xE6F2EC, 0.05, 0.06)
    static let ink = Color(0x16211D, 0xEDF3EF), soft = Color(0x55645E, 0xA3B2AB), faint = Color(0x7C8984, 0x7A8882)
    static let green = Color(0x0B6B50, 0x4CCBA0), greenDeep = Color(0x0A5C45, 0x2FA97F), onGreen = Color(0xFFFFFF, 0x06231A), blue = Color(0x24458F, 0x86A5F2), red = Color(0xAE3B25, 0xF08A72), gold = Color(0xB07A12, 0xF0BE55)
    /// Each folder is a stone.
    static func stone(_ folder: String) -> Color {
        switch folder.split(separator: "/").first.map(String.init) ?? folder {
        case "Finance": Color(0x0C6B50, 0x3BB88F); case "Travel": Color(0x24458F, 0x6D8FE6); case "IDs": Color(0x8A2C49, 0xD9738F); case "Documents": Color(0x4A6170, 0x8FA9B8)
        case "Work": Color(0x9A5B1E, 0xE0A15F); case "Study": Color(0x634A94, 0xA48BDB); case "Books": Color(0x96602F, 0xD09A67); case "Screenshots": Color(0x1D7F92, 0x50B7CA); case "Photos": Color(0xB5402A, 0xE57A62)
        case "Audio": Color(0xC48A1E, 0xEDBB5A); case "Video": Color(0x3C4450, 0x9AA5B4); case "Screen recordings": Color(0x2C6A6F, 0x6FB3B8); case "Design": Color(0xB04C78, 0xE08DB2)
        case "Installers": Color(0x757C84, 0xA7AFB6); case "Archives": Color(0x79683A, 0xC0AD78); case "Code": Color(0x558538, 0x93C873); case "Duplicates": Color(0x87918C, 0x8B9791); case HOLDING: Color(0x87918C, 0x8B9791)
        default: { let c: [Color] = [Color(0x0C6B50, 0x3BB88F), Color(0x24458F, 0x6D8FE6), Color(0xB5402A, 0xE57A62), Color(0xC48A1E, 0xEDBB5A), Color(0x634A94, 0xA48BDB), Color(0x1D7F92, 0x50B7CA)]; return c[folder.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % c.count] }()
        }
    }
    static func symbol(_ folder: String) -> String {
        let last = folder.split(separator: "/").last.map(String.init) ?? folder
        let s: [String: String] = ["Finance": "indianrupeesign.circle", "Travel": "airplane", "IDs": "person.text.rectangle", "Documents": "doc.text", "Work": "briefcase", "Study": "graduationcap", "Books": "book.closed", "Screenshots": "camera.viewfinder", "Photos": "photo", "Audio": "waveform", "Video": "film", "Screen recordings": "record.circle", "Design": "paintbrush.pointed", "Installers": "shippingbox", "Archives": "archivebox", "Code": "chevron.left.forwardslash.chevron.right", "Duplicates": "square.on.square", HOLDING: "tray.and.arrow.down", "Food and drink": "fork.knife", "Places": "mountain.2", "People": "person.2", "Animals and plants": "leaf", "Work and desk": "desktopcomputer", "Text and notes": "text.alignleft", "Things": "cube"]
        return s[last] ?? s[folder.split(separator: "/").first.map(String.init) ?? ""] ?? "folder"
    }
}

/// Text sizes follow the size you choose in Settings.
struct TextScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
extension EnvironmentValues { var textScale: CGFloat { get { self[TextScaleKey.self] } set { self[TextScaleKey.self] = newValue } } }
struct TypeSize: ViewModifier {
    @Environment(\.textScale) var k; var size: CGFloat; var weight: Font.Weight; var design: Font.Design
    func body(content: Content) -> some View { content.font(.system(size: size * k, weight: weight, design: design)) }
}
extension View {
    func type(_ size: CGFloat, _ weight: Font.Weight = .regular, _ design: Font.Design = .default) -> some View { modifier(TypeSize(size: size, weight: weight, design: design)) }
    func panel(_ radius: CGFloat = 14, fill: Color = Tint.card) -> some View { background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill).shadow(color: .black.opacity(0.05), radius: 5, y: 2)).overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Tint.cardEdge)) }
    @ViewBuilder func glass(_ shape: some InsettableShape = Capsule()) -> some View {
        if #available(macOS 26, *) { self.glassEffect(.regular, in: shape) } else { self.background(.regularMaterial, in: shape).overlay(shape.strokeBorder(Tint.cardEdge)) }
    }
    func say(_ s: String) -> some View { accessibilityLabel(Text(s)).help(s) }
}

/// The page heading: plain words, with one part in the accent stone.
struct Heading: View {
    var parts: [(LocalizedStringKey, Bool)]; var size: CGFloat = 34
    @Environment(\.textScale) var k
    var body: some View {
        parts.reduce(Text("")) { t, p in Text("\(t)\(Text(p.0).foregroundStyle(p.1 ? Tint.green : Tint.ink).italic(p.1))") }
            .font(.system(size: size * k, weight: .medium, design: .serif)).tracking(-0.5).lineSpacing(2).accessibilityAddTraits(.isHeader).fixedSize(horizontal: false, vertical: true)
    }
}

struct MainButton: ButtonStyle {
    @Environment(\.isEnabled) var on
    func makeBody(configuration c: Configuration) -> some View {
        c.label.type(14, .semibold).foregroundStyle(Tint.onGreen).padding(.horizontal, 20).frame(height: 40)
            .background(Capsule().fill(on ? AnyShapeStyle(LinearGradient(colors: [Tint.green, Tint.greenDeep], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Tint.faint.opacity(0.5))))
            .overlay(Capsule().strokeBorder(.white.opacity(0.16))).scaleEffect(c.isPressed ? 0.97 : 1).animation(.easeOut(duration: 0.12), value: c.isPressed).contentShape(Capsule())
    }
}
struct QuietButton: ButtonStyle {
    var tint: Color = Tint.ink; @State private var over = false; @Environment(\.isEnabled) var on
    func makeBody(configuration c: Configuration) -> some View {
        c.label.type(12.5, .medium).foregroundStyle(on ? tint : Tint.faint).padding(.horizontal, 13).frame(height: 30)
            .background(Capsule().fill(Tint.card).shadow(color: .black.opacity(0.05), radius: 2, y: 1)).overlay(Capsule().fill(over && on ? Tint.well : .clear)).overlay(Capsule().strokeBorder(Tint.cardEdge))
            .scaleEffect(c.isPressed ? 0.97 : 1).contentShape(Capsule()).onHover { over = $0 }
    }
}
struct LinkButton: ButtonStyle {
    var tint: Color = Tint.green; @State private var over = false
    func makeBody(configuration c: Configuration) -> some View { c.label.type(12.5, .medium).foregroundStyle(tint).underline(over).opacity(c.isPressed ? 0.6 : 1).contentShape(Rectangle()).onHover { over = $0 } }
}
struct RoundButton: ButtonStyle {
    var size: CGFloat = 28; @State private var over = false
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: size * 0.46, weight: .medium)).foregroundStyle(over ? Tint.ink : Tint.soft).frame(width: size, height: size).background(Circle().fill(over ? Tint.well : Tint.card)).overlay(Circle().strokeBorder(Tint.cardEdge)).scaleEffect(c.isPressed ? 0.94 : 1).contentShape(Circle()).onHover { over = $0 }
    }
}

/// A folder's name with its stone.
struct FolderPill: View {
    var folder: String
    var body: some View {
        HStack(spacing: 5) { StoneShape().fill(Tint.stone(folder)).frame(width: 9, height: 9); Text(verbatim: folder.isEmpty ? String(localized: "Stays here") : folder.replacingOccurrences(of: "/", with: " › ")).type(11.5, .medium).lineLimit(1) }
            .foregroundStyle(Tint.soft).padding(.horizontal, 9).frame(height: 22).background(Capsule().fill(Tint.well))
    }
}
/// Eight-sided star, the small mark used across the app.
struct StoneShape: Shape {
    var points = 8; var inner: CGFloat = 0.7654
    func path(in r: CGRect) -> Path {
        var p = Path(); let c = CGPoint(x: r.midX, y: r.midY), R = min(r.width, r.height) / 2
        for i in 0..<(points * 2) { let a = Double(i) * .pi / Double(points) - .pi / 2, q = i % 2 == 0 ? R : R * inner, pt = CGPoint(x: c.x + cos(a) * q, y: c.y + sin(a) * q); i == 0 ? p.move(to: pt) : p.addLine(to: pt) }
        p.closeSubpath(); return p
    }
}
/// Nothing here yet: a small medallion and one sentence.
struct Empty: View {
    var title: LocalizedStringKey; var text: LocalizedStringKey
    var body: some View {
        VStack(spacing: 12) {
            Medallion(counts: [:], done: 0.0).frame(width: 128, height: 128)
            Text(title).type(20, .medium, .serif).foregroundStyle(Tint.ink); Text(text).type(13).foregroundStyle(Tint.soft).multilineTextAlignment(.center).frame(maxWidth: 380)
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
