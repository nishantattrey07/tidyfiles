import SwiftUI
import TidyEngine

// The drawn parts of the sorting room: the red frame, the pigeonholes, the letters, the string and the stripes.

extension View {
    /// The red frame around a wall of holes or slots.
    func framed(_ gap: CGFloat = 5) -> some View { padding(gap).background(alignment: .top) { ZStack(alignment: .top) { Tint.frame; Tint.frameTop.frame(height: 2.5) } }.clipShape(RoundedRectangle(cornerRadius: 4)) }
}
/// The dark inside of a hole. Light falls in from below, so the top is darker.
struct Hole: View { var body: some View { Tint.hole.overlay(alignment: .top) { Hole.shade }.accessibilityHidden(true) }
    static var shade: some View { GeometryReader { g in LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom).frame(height: g.size.height * 0.45) } }
}

/// One letter is one file.
enum Letter {
    static func sheet(_ r: CGRect) -> Path { Path(roundedRect: r, cornerRadius: min(1.5, r.width * 0.08)) }
    static func fold(_ r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX + 0.8, y: r.minY + 1)); p.addLine(to: CGPoint(x: r.midX, y: r.minY + r.height * 0.56)); p.addLine(to: CGPoint(x: r.maxX - 0.8, y: r.minY + 1)); return p }
    static func draw(_ c: GraphicsContext, _ r: CGRect, _ k: Post) { c.fill(sheet(r), with: .color(k.color)); c.stroke(fold(r), with: .color(k.fold), lineWidth: max(0.8, r.width / 18)) }
}
struct LetterView: View { var kind: Post; var body: some View { Canvas { c, s in Letter.draw(c, CGRect(origin: .zero, size: s), kind) }.accessibilityHidden(true) } }

/// A small wall that fills with letters: 0 is empty, 1 is full.
struct Holes: View, Animatable {
    var done: Double; var columns = 4, rows = 3
    var animatableData: Double { get { done } set { done = newValue } }
    var body: some View {
        Canvas { ctx, size in
            let g = max(3, size.width / 44), w = (size.width - g * CGFloat(columns + 1)) / CGFloat(columns), h = (size.height - g * CGFloat(rows + 1)) / CGFloat(rows), all = columns * rows, box = CGRect(origin: .zero, size: size)
            ctx.clip(to: Path(roundedRect: box, cornerRadius: 4)); ctx.fill(Path(box), with: .color(Tint.frame)); ctx.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: 2.5)), with: .color(Tint.frameTop))
            for i in 0..<all {
                let r = CGRect(x: g + CGFloat(i % columns) * (w + g), y: g + CGFloat(i / columns) * (h + g), width: w, height: h), low = max(5, h * 0.2), hole = CGRect(x: r.minX, y: r.minY, width: w, height: h - low)
                ctx.fill(Path(roundedRect: r, cornerRadius: 1.5), with: .color(Tint.hole))
                ctx.fill(Path(CGRect(x: r.minX, y: r.minY, width: w, height: h * 0.4)), with: .linearGradient(Gradient(colors: [.black.opacity(0.6), .clear]), startPoint: CGPoint(x: 0, y: r.minY), endPoint: CGPoint(x: 0, y: r.minY + h * 0.4)))
                let n = [5, 2, 7, 3, 4, 8, 1, 6, 3, 5, 2, 4][i % 12], lw = w * 0.42, lh = min(hole.height * 0.62, lw * 0.72), room = w - lw - 6
                for k in 0..<n { // the letters come in from the top of the hole, one after the other
                    let at = min(1, max(0, done * Double(all + 8) - Double((i * 5) % all) - Double(k) * 0.7)); if at <= 0 { continue }
                    let x = r.minX + 3 + room * CGFloat(k) / 8, y = hole.maxY - lh - (1 - CGFloat(at)) * hole.height * 0.5; var c = ctx; c.clip(to: Path(hole)); c.opacity = at; Letter.draw(c, CGRect(x: x, y: y, width: lw, height: lh), Post.allCases[(i * 3 + 1) % 5])
                }
                ctx.fill(Path(roundedRect: CGRect(x: r.minX + 1.5, y: r.maxY - low + 1, width: w - 3, height: low - 2), cornerRadius: 1), with: .color(Tint.plate))
            }
        }.accessibilityHidden(true)
    }
}

/// The app's mark: four pigeonholes. Three hold a letter, and the fourth letter is on its way in.
struct Mark: Shape {
    var full = true
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height), b = CGRect(x: r.midX - s / 2, y: r.midY - s / 2, width: s, height: s), t = s * 0.1, w = (s - 3 * t) / 2; var p = Path(roundedRect: b, cornerRadius: s * 0.12)
        for i in 0..<4 {
            let h = CGRect(x: b.minX + t + CGFloat(i % 2) * (w + t), y: b.minY + t + CGFloat(i / 2) * (w + t), width: w, height: w); p.addRect(h)
            if full || i == 2 { p.addRect(CGRect(x: h.minX + w * 0.16, y: h.maxY - w * 0.52, width: w * 0.68, height: w * 0.52)) }
        }
        return p
    }
}
struct MarkView: View { var color: Color = Tint.accent; var size: CGFloat = 18; var body: some View { Mark().fill(color, style: FillStyle(eoFill: true)).frame(width: size, height: size).accessibilityHidden(true) } }

/// Leaning stripes: what can be made again.
struct Stripes: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let k = r.height * 0.306, g: CGFloat = 7.2, w: CGFloat = 3.7; var x = r.minX - k - g
        while x < r.maxX + g { p.move(to: CGPoint(x: x, y: r.maxY)); p.addLine(to: CGPoint(x: x + k, y: r.minY)); p.addLine(to: CGPoint(x: x + k + w, y: r.minY)); p.addLine(to: CGPoint(x: x + w, y: r.maxY)); p.closeSubpath(); x += g }
        return p
    }
}
struct Hatch: View { var color: Color; var body: some View { ZStack { color.opacity(0.38); Stripes().fill(color) }.clipped() } }

/// A red string around a bundle, tied once.
struct StringBow: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let c = CGPoint(x: r.midX, y: r.midY); p.move(to: CGPoint(x: r.minX, y: c.y - 5)); p.addQuadCurve(to: CGPoint(x: r.maxX, y: c.y - 9), control: CGPoint(x: c.x, y: c.y + 6))
        p.move(to: c); p.addQuadCurve(to: CGPoint(x: c.x - 20, y: c.y - 4), control: CGPoint(x: c.x - 16, y: c.y - 15)); p.addQuadCurve(to: c, control: CGPoint(x: c.x - 20, y: c.y + 5))
        p.addQuadCurve(to: CGPoint(x: c.x + 21, y: c.y - 6), control: CGPoint(x: c.x + 16, y: c.y - 16)); p.addQuadCurve(to: c, control: CGPoint(x: c.x + 22, y: c.y + 4))
        p.addLine(to: CGPoint(x: c.x - 8, y: c.y + 15)); p.move(to: c); p.addLine(to: CGPoint(x: c.x + 11, y: c.y + 14)); return p
    }
}
/// A luggage tag: two corners cut, and a hole for the string.
struct TagShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let k: CGFloat = 15; p.move(to: CGPoint(x: r.minX + k, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX + k, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY - k)); p.addLine(to: CGPoint(x: r.minX, y: r.minY + k)); p.closeSubpath()
        p.addEllipse(in: CGRect(x: r.minX + 9, y: r.midY - 4, width: 8, height: 8)); return p
    }
}
