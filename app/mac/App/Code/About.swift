import AppKit
import SwiftUI

/// The version, the download page, and the parts that other people made.
@MainActor enum About {
    /// The page where people get new versions: the only web address in the app. TidyFiles never loads it, it asks the browser to open it.
    /// Set the final address here before the app goes out. A copy that is out keeps the address it was built with.
    static let downloads = URL(string: "https://github.com/nishantattrey07/tidyfiles/releases")!
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    static let copyright = Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String ?? ""
    static var opened: Bool? // what the browser said the last time, for the walk-through

    static func openDownloads() {
        let ok = NSWorkspace.shared.open(downloads); opened = ok; if ok { return }
        let a = NSAlert(); a.messageText = String(localized: "I could not open your browser"); a.informativeText = String(localized: "The download page is \(downloads.absoluteString)"); a.runModal()
    }

    struct Part: Identifiable, Hashable { let name: String; let licence: String; let file: String; let use: String.LocalizationValue; var id: String { name }
        var text: String { Bundle.main.url(forResource: file, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "" }
        static func == (a: Part, b: Part) -> Bool { a.id == b.id }; func hash(into h: inout Hasher) { h.combine(id) } }
    static let parts = [
        Part(name: "Tesseract 5.5.1", licence: "Apache License 2.0", file: "licence-tesseract", use: "Reads Hindi in photos and scans"),
        Part(name: "Leptonica 1.85.0", licence: "BSD 2-Clause", file: "licence-leptonica", use: "Gets the picture ready for Tesseract"),
        Part(name: "tessdata 4.1.0, hin", licence: "Apache License 2.0", file: "licence-tessdata", use: "Teaches Tesseract Hindi letters and words"),
        Part(name: "Barlow Condensed", licence: "SIL Open Font License 1.1", file: "licence-barlow", use: "The letters on labels, buttons and headings"),
    ]
}

struct AboutTab: View {
    @State private var shown: About.Part?
    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) { Text(verbatim: "TidyFiles").font(Face.label(28)); Text("Version \(About.version)").foregroundStyle(.secondary).textSelection(.enabled); Text(verbatim: About.copyright).font(.caption).foregroundStyle(.secondary) }
                }.padding(.vertical, 4)
                Button("Check for Updates…") { About.openDownloads() }
                Text("This opens the download page in your browser. If the number there is higher than yours, download it and drag it onto Applications again. TidyFiles itself does not go online.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Section("Made with") {
                ForEach(About.parts) { p in
                    HStack { VStack(alignment: .leading, spacing: 2) { Text(verbatim: p.name); Text(String(localized: p.use)).font(.caption).foregroundStyle(.secondary) }; Spacer(); Text(verbatim: p.licence).font(.caption).foregroundStyle(.secondary); Button("Licence") { shown = p }.accessibilityLabel(Text(verbatim: "\(p.name), \(p.licence)")) }
                }
                Text("Everything else is part of macOS or was made for TidyFiles.").font(.callout).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
        .sheet(item: $shown) { LicenceSheet(part: $0) }
        .onReceive(NotificationCenter.default.publisher(for: .init("TidyLicence"))) { n in shown = (n.object as? String).flatMap { f in About.parts.first { $0.file == f } } }
    }
}

private struct LicenceSheet: View {
    var part: About.Part; @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) { Text(verbatim: part.name).font(Face.label(23)); Text(verbatim: part.licence).font(.callout).foregroundStyle(.secondary) }.padding(20)
            Divider()
            ScrollView { Text(verbatim: part.text).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(20) }
            Divider()
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }.padding(14)
        }.frame(width: 580, height: 460)
    }
}
