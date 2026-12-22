import AppKit
import Observation
import QuickLookThumbnailing
import SwiftUI
import TidyEngine

/// Small pictures of files, made by macOS and kept in memory only.
@MainActor @Observable final class Thumbs {
    static let shared = Thumbs()
    var turn = 0
    @ObservationIgnored private var got: [String: NSImage] = [:]; @ObservationIgnored private var asked = Set<String>(); @ObservationIgnored private var order: [String] = []; @ObservationIgnored private var due = false
    private func key(_ c: Card) -> String { c.inode != 0 ? "\(c.inode)-\(Int(c.mtime))" : c.path } // a file keeps its picture when it moves
    func image(_ c: Card) -> NSImage? { got[key(c)] }
    func want(_ c: Card, _ side: CGFloat = 96) {
        let k = key(c); guard asked.insert(k).inserted else { return }
        let paper = Self.papers.contains(c.ext), side = paper ? max(side, 170) : side
        let r = QLThumbnailGenerator.Request(fileAt: URL(fileURLWithPath: c.path), size: CGSize(width: side, height: side), scale: 2, representationTypes: [.thumbnail, .icon]); r.iconMode = false
        QLThumbnailGenerator.shared.generateBestRepresentation(for: r) { rep, _ in let i = paper && rep?.type == .thumbnail ? rep.flatMap { Self.topOf($0.cgImage) } ?? rep?.nsImage : rep?.nsImage; Task { @MainActor in guard let i else { return }; self.got[k] = i; self.order.append(k); if self.order.count > 900 { let o = self.order.removeFirst(); self.got[o] = nil; self.asked.remove(o) }; self.soon() } }
    }
    private static let papers: Set<String> = ["pdf", "doc", "docx", "rtf", "odt", "pages", "txt", "md", "csv", "tsv", "xlsx", "xls", "ods", "numbers", "py", "js", "ts", "swift", "rs", "json", "html", "log", "tex"]
    /// A whole page is white and grey at this size. The part where the writing starts tells you which paper it is.
    private nonisolated static func topOf(_ i: CGImage) -> NSImage? {
        let w = 96, h = max(8, i.height * 96 / max(1, i.width)); var g = [UInt8](repeating: 255, count: w * h)
        let ok = g.withUnsafeMutableBytes { p -> Bool in guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }; c.setFillColor(gray: 1, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); c.interpolationQuality = .medium; c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); return true }
        guard ok, g[w + 1] > 225, g[2 * w - 2] > 225 else { return nil } // not a white page
        var x0 = w, x1 = 0, y0 = h, y1 = 0; for y in 1..<(h - 1) { for x in 1..<(w - 1) where g[y * w + x] < 205 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
        guard x1 > x0, y1 > y0 else { return nil }
        let k = CGFloat(i.width) / CGFloat(w), pad: CGFloat = 5, side = min(CGFloat(w), max(40, CGFloat(min(x1 - x0, 66)) + pad * 2)), left = max(0, min(CGFloat(w) - side, CGFloat(x0) - pad)), top = max(0, CGFloat(y0) - pad)
        return i.cropping(to: CGRect(x: left * k, y: top * k, width: side * k, height: min(side * k, CGFloat(i.height) - top * k))).map { NSImage(cgImage: $0, size: NSSize(width: $0.width / 2, height: $0.height / 2)) }
    }
    private func soon() { guard !due else { return }; due = true; Task { try? await Task.sleep(for: .milliseconds(80)); due = false; turn += 1 } } // many at once make one redraw
}
struct Thumb: View {
    var card: Card; var size: CGFloat = 44; @State private var thumbs = Thumbs.shared
    var body: some View {
        let _ = thumbs.turn, r = size * 0.18
        ZStack {
            RoundedRectangle(cornerRadius: r, style: .continuous).fill(Tint.well)
            if let i = thumbs.image(card) { Image(nsImage: i).resizable().aspectRatio(contentMode: .fill).frame(width: size, height: size, alignment: .top).clipped() } else { Image(systemName: Tint.symbol(KINDS[card.kind]?.folder ?? "")).font(.system(size: size * 0.38)).foregroundStyle(Tint.stone(KINDS[card.kind]?.folder ?? "")) }
        }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: r, style: .continuous)).overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(Tint.cardEdge)).onAppear { thumbs.want(card) }.onChange(of: card.path) { thumbs.want(card) }.accessibilityHidden(true)
    }
}
