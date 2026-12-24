import AppKit
import SwiftUI
import TidyEngine
import UniformTypeIdentifiers

// Text in the viewer. macOS's own preview of text changes its size while it is laid out; inside our window that never ended, and macOS closed the app.
// Here the window decides the size, and the text only fills it.

struct TextLook: View {
    var path: String; var key: (NSEvent) -> Bool
    private struct Ready: @unchecked Sendable { var path: String; var text: NSAttributedString?; var paper: NSColor?; var cut = false; var page = false; var problem: LookPage.Problem? } // never changed after it is made
    @State private var last: Ready?
    private var ready: Ready? { last.flatMap { $0.path == path ? $0 : nil } } // the text of another file is never shown under this name
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                let page = ready?.page ?? isMarkdown(path) // a formatted page has a text view of its own, because tables need macOS's older way to lay out text. Both stay, so the keys never lose the one that has them.
                TextBox(text: page ? nil : ready?.text, paper: ready?.paper, page: false, key: key).opacity(ready?.problem == nil && !page ? 1 : 0).allowsHitTesting(!page)
                if isMarkdown(path) { TextBox(text: page ? ready?.text : nil, paper: MarkdownPage.paper, page: true, key: key).opacity(ready?.problem == nil && page ? 1 : 0).allowsHitTesting(page) }
                if let p = ready?.problem { VStack(spacing: 14) { Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: extOf(path)) ?? .data)).resizable().frame(width: 96, height: 96); Text(say(p)).type(13).foregroundStyle(Tint.soft).multilineTextAlignment(.center) }.padding(30).accessibilityElement(children: .combine) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            if ready?.cut == true { Tint.cardEdge.frame(height: 1); Text("This is only a part of the file. Open shows all of it.").type(12).foregroundStyle(Tint.soft).padding(.vertical, 8) }
        }
        .task(id: path) { let p = path, r = await Task.detached(priority: .userInitiated) { Self.make(p) }.value; if !Task.isCancelled { last = r } }
    }
    private func say(_ p: LookPage.Problem) -> LocalizedStringKey {
        switch p {
        case .hidden: "This file is in a private folder, so TidyFiles does not open it."
        case .missing: "This file is not here any more."
        case .cloud: "This file is still in iCloud. Open downloads it."
        case .closed: "macOS did not let TidyFiles open this file."
        case .empty: "This file is empty."
        case .notText: "This file can’t be read as text."
        case .tooBig: "This file is too large to show here. Open shows all of it."
        }
    }
    /// Reads the file and gives the letters their fonts, away from the main thread.
    private nonisolated static func make(_ path: String) -> Ready {
        let p = readLook(path); if let x = p.problem { return Ready(path: path, problem: x) }
        var info: NSDictionary?; let rich: NSAttributedString?
        switch p.body {
        case .plain(let t):
            if isMarkdown(path), let b = readMarkdown(t), let page = MarkdownPage.make(b) { return Ready(path: path, text: page, cut: p.cut, page: true) }
            return Ready(path: path, text: NSAttributedString(string: t, attributes: [.font: NSFont(name: "Menlo", size: extOf(path) == "json" ? 10 : 11) ?? .monospacedSystemFont(ofSize: 11, weight: .regular), .foregroundColor: NSColor.textColor]), cut: p.cut) // as macOS's preview has it
        case .rtf(let d): rich = NSAttributedString(rtf: d, documentAttributes: &info)
        case .odt(let d): rich = try? NSAttributedString(data: d, options: [.documentType: NSAttributedString.DocumentType.openDocument], documentAttributes: &info)
        case .rtfd: rich = (try? FileWrapper(url: URL(fileURLWithPath: path))).flatMap { NSAttributedString(rtfdFileWrapper: $0, documentAttributes: &info) }
        }
        guard let rich else { return Ready(path: path, problem: .notText) }; if rich.length == 0 { return Ready(path: path, problem: .empty) }
        let most = 300_000, out = NSMutableAttributedString(attributedString: rich.length > most ? rich.attributedSubstring(from: (rich.string as NSString).rangeOfComposedCharacterSequences(for: NSRange(location: 0, length: most))) : rich); var cut = rich.length > most, at = out.length
        while at > 0 { // from the end, so that the places before it stay right
            let t = out.string as NSString, r = t.paragraphRange(for: NSRange(location: at - 1, length: 0)); at = r.location; let s = r.length > LOOK_LINE / 3 ? t.substring(with: r) : "", (short, over) = cutLines(s, LOOK_LINE)
            if over { let keep = (short as NSString).range(of: " …", options: .backwards).location, end = r.location + r.length - (s.last?.isNewline == true ? 1 : 0); cut = true; out.replaceCharacters(in: NSRange(location: r.location + keep, length: end - r.location - keep), with: " …") }
        }
        return Ready(path: path, text: out, paper: info?[NSAttributedString.DocumentAttributeKey.backgroundColor] as? NSColor ?? .white, cut: cut)
    }
}

private struct TextBox: NSViewRepresentable {
    var text: NSAttributedString?; var paper: NSColor?; var page: Bool; var key: (NSEvent) -> Bool
    func makeNSView(context: NSViewRepresentableContext<TextBox>) -> NSScrollView {
        let s = NSScrollView(), t = PageText(usingTextLayoutManager: !page); s.hasVerticalScroller = true; s.autohidesScrollers = false; s.documentView = t
        t.isEditable = false; t.isSelectable = true; t.usesAdaptiveColorMappingForDarkAppearance = !page; t.textContainerInset = page ? NSSize(width: 23, height: 22) : NSSize(width: 3, height: 3); if page { t.layoutManager?.allowsNonContiguousLayout = true }
        t.isVerticallyResizable = true; t.autoresizingMask = .width; t.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude); t.textContainer?.widthTracksTextView = true
        return s
    }
    func updateNSView(_ s: NSScrollView, context: NSViewRepresentableContext<TextBox>) {
        guard let t = s.documentView as? PageText else { return }; t.key = key
        guard t.shown !== text else { return }; t.shown = text // the place and the selection stay while only the side panel changes
        t.backgroundColor = paper ?? .textBackgroundColor; t.textStorage?.setAttributedString(text ?? NSAttributedString()); t.setSelectedRange(NSRange(location: 0, length: 0)); t.scroll(.zero)
    }
    /// The place in the window decides the size, never the text.
    func sizeThatFits(_ p: ProposedViewSize, nsView: NSScrollView, context: NSViewRepresentableContext<TextBox>) -> CGSize? { p.replacingUnspecifiedDimensions() }
}
private final class PageText: NSTextView {
    var key: (NSEvent) -> Bool = { _ in false }; var shown: NSAttributedString?
    override func keyDown(with e: NSEvent) { if !key(e) { super.keyDown(with: e) } }
    override func clicked(onLink link: Any, at i: Int) {} // a preview opens nothing by itself
}
