import AppKit
import Observation
import QuickLookThumbnailing
import SwiftUI
import TidyEngine

/// Small pictures of files, made by macOS and kept in memory only.
@MainActor @Observable final class Thumbs {
    static let shared = Thumbs()
    /// One picture that a row waits for. Only that row is drawn again when it comes.
    @MainActor @Observable final class Picture { var image: NSImage?; @ObservationIgnored var bytes = 0 }
    var turn = 0 // for the board, which draws hundreds at once
    @ObservationIgnored private var got: [String: Picture] = [:]; @ObservationIgnored private var bytes = 0; private let most = 96 << 20; @ObservationIgnored private var asked = Set<String>(); @ObservationIgnored private var order: [String] = []; @ObservationIgnored private var due = false
    private func key(_ c: Card) -> String { c.inode != 0 ? "\(c.inode)-\(Int(c.mtime))" : c.path } // a file keeps its picture when it moves
    func picture(_ c: Card) -> Picture { let k = key(c); if let p = got[k] { return p }; let p = Picture(); got[k] = p; return p }
    func image(_ c: Card) -> NSImage? { got[key(c)]?.image }
    func want(_ c: Card, _ side: CGFloat = 96) {
        if PrivateFolders.shared.coversReally(c.path) { return }; let k = key(c); guard asked.insert(k).inserted else { return }
        let paper = Self.papers.contains(c.ext), side = paper ? max(side, 170) : side
        let r = QLThumbnailGenerator.Request(fileAt: URL(fileURLWithPath: c.path), size: CGSize(width: side, height: side), scale: 2, representationTypes: [.thumbnail, .icon]); r.iconMode = false
        QLThumbnailGenerator.shared.generateBestRepresentation(for: r) { rep, _ in let i = paper && rep?.type == .thumbnail ? rep.flatMap { Self.topOf($0.cgImage) } ?? rep?.nsImage : rep?.nsImage; let n = (rep?.cgImage).map { min($0.width, 208) * min($0.height, 208) * 4 } ?? 160_000; Task { @MainActor in guard let i, !PrivateFolders.shared.covers(c.path) else { self.asked.remove(k); return }; self.keep(k, i, n) } }
    }
    func forget() { got = [:]; bytes = 0; asked = []; order = []; turn += 1 }
    private func keep(_ k: String, _ i: NSImage, _ n: Int) {
        let p = got[k] ?? Picture(); got[k] = p; p.image = i; p.bytes = n; bytes += n; order.append(k)
        while bytes > most, order.count > 1 { let o = order.removeFirst(); if let x = got.removeValue(forKey: o) { bytes -= x.bytes }; asked.remove(o) } // asked for again when its row comes back
        soon()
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
        return i.cropping(to: CGRect(x: left * k, y: top * k, width: side * k, height: min(side * k, CGFloat(i.height) - top * k))).flatMap(small).map { NSImage(cgImage: $0, size: NSSize(width: $0.width / 2, height: $0.height / 2)) }
    }
    /// A cut-out keeps the whole page in memory. This is a picture of its own, as large as the largest place that shows one.
    private nonisolated static func small(_ i: CGImage) -> CGImage? {
        let k = min(1, 208 / CGFloat(max(i.width, i.height))), w = max(1, Int(CGFloat(i.width) * k)), h = max(1, Int(CGFloat(i.height) * k))
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return i }
        c.interpolationQuality = .high; c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); return c.makeImage()
    }
    private func soon() { guard !due else { return }; due = true; Task { try? await Task.sleep(for: .milliseconds(80)); due = false; turn += 1 } } // many at once make one redraw
}
struct Thumb: View {
    var card: Card; var size: CGFloat = 44; @State private var thumbs = Thumbs.shared
    var body: some View {
        let r = size * 0.18, image = thumbs.picture(card).image
        ZStack {
            RoundedRectangle(cornerRadius: r, style: .continuous).fill(Tint.well)
            if let i = image { Image(nsImage: i).resizable().aspectRatio(contentMode: .fill).frame(width: size, height: size, alignment: .top).clipped() } else { Image(systemName: Tint.symbol(KINDS[card.kind]?.folder ?? "")).font(.system(size: size * 0.38)).foregroundStyle(Tint.stone(KINDS[card.kind]?.folder ?? "")) }
        }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: r, style: .continuous)).overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(Tint.cardEdge)).task(id: [card.path, image == nil ? "" : "seen"]) { thumbs.want(card) }.accessibilityHidden(true)
    }
}
