import SwiftUI
import TidyEngine

/// The medallion in the middle of the sort page. Each ring takes the colour of a folder, so every folder of yours makes its own pattern.
struct Medallion: View {
    var counts: [String: Int]; var done: Double // 0: only the outline is carved. 1: every stone is set.
    var body: some View {
        let colors = Self.rings(counts)
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2), r = min(size.width, size.height) / 2, n = Rosette.stones.count
            for i in 0..<n {
                let p = Rosette.path(i, center: c, radius: r), at = min(1, max(0, done * Double(n + 14) - Double(i)) / 14)
                ctx.fill(p, with: .color(Tint.well)); ctx.stroke(p, with: .color(Tint.cardEdge), lineWidth: 0.6)
                if at > 0 { let q = Rosette.path(i, center: c, radius: r, scale: 1.25 - 0.25 * at); ctx.opacity = at; ctx.fill(q, with: .color(colors[Rosette.ringOf[i]])); ctx.stroke(q, with: .color(.white.opacity(0.22)), lineWidth: 0.5); ctx.opacity = 1 }
            }
        }.accessibilityHidden(true)
    }
    /// The largest folder takes the largest rings.
    static func rings(_ counts: [String: Int]) -> [Color] {
        let usual = ["Audio", "Finance", "Photos", "Travel", "Screenshots", "Finance", "Audio", "Travel", "Photos", "Finance", "Documents"]
        var left = counts.filter { $0.value > 0 }.mapValues(Double.init); guard !left.isEmpty else { return usual.map(Tint.stone) }
        var out = [Color](repeating: Tint.stone("Audio"), count: Rosette.rings.count)
        for r in Rosette.rings.indices.sorted(by: { Rosette.rings[$0] > Rosette.rings[$1] }) { let top = left.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }!; out[r] = Tint.stone(top.key); left[top.key] = top.value * 0.45 - 0.01 }
        return out
    }
}

enum Season: String, CaseIterable {
    case winter, spring, summer, monsoon, autumn
    static var now: Season { switch Calendar.current.component(.month, from: Date()) { case 12, 1, 2: .winter; case 3, 4: .spring; case 5, 6: .summer; case 7, 8, 9: .monsoon; default: .autumn } }
    var stones: [Color] { switch self { case .winter: [Tint.stone("Travel"), Tint.stone("Screenshots"), Tint.stone("Documents")]; case .spring: [Tint.stone("Code"), Tint.stone("Design"), Tint.stone("Audio")]; case .summer: [Tint.stone("Audio"), Tint.stone("Photos"), Tint.stone("Books")]; case .monsoon: [Tint.stone("Finance"), Tint.stone("Screenshots"), Tint.stone("Travel")]; case .autumn: [Tint.stone("Photos"), Tint.stone("Books"), Tint.stone("Audio")] } }
}

/// Behind every page: marble, a carved lattice that fades out, and a medallion that runs off the corner.
struct Backdrop: View {
    var season: Season?
    var body: some View {
        ZStack {
            LinearGradient(colors: [Tint.marble, Tint.marbleEdge], startPoint: .topLeading, endPoint: .bottomTrailing)
            Canvas { ctx, size in // the lattice: eight-point stars and the crosses between them
                let t: CGFloat = 84; var p = Path()
                for y in stride(from: 0, through: size.height + t, by: t) { for x in stride(from: 0, through: size.width + t, by: t) {
                    p.addPath(StoneShape().path(in: CGRect(x: x - 27, y: y - 27, width: 54, height: 54)))
                    let c = CGPoint(x: x + t / 2, y: y + t / 2); p.addPath(StoneShape(points: 4, inner: 0.42).path(in: CGRect(x: c.x - 21, y: c.y - 21, width: 42, height: 42)))
                    p.move(to: CGPoint(x: x + 27, y: y)); p.addLine(to: CGPoint(x: x + t - 27, y: y)); p.move(to: CGPoint(x: x, y: y + 27)); p.addLine(to: CGPoint(x: x, y: y + t - 27))
                } }
                ctx.stroke(p, with: .color(Tint.ink.opacity(0.055)), lineWidth: 0.8)
            }.mask(LinearGradient(stops: [.init(color: .black.opacity(0.9), location: 0), .init(color: .black.opacity(0.18), location: 0.55), .init(color: .black.opacity(0.5), location: 1)], startPoint: .topTrailing, endPoint: .bottomLeading))
            GeometryReader { g in
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2), s = (season ?? .monsoon).stones
                    for i in Rosette.stones.indices where Rosette.ringOf[i] > 2 { ctx.fill(Rosette.path(i, center: c, radius: size.width / 2), with: .color(s[Rosette.ringOf[i] % 3].opacity(0.17))) }
                }.frame(width: 430, height: 430).position(x: g.size.width - 30, y: 0)
            }
        }.drawingGroup().ignoresSafeArea().accessibilityHidden(true)
    }
}
