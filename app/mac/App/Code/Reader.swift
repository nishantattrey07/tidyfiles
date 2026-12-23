import AppKit
import AVFoundation
import ImageIO
import NaturalLanguage
import PDFKit
import TidyEngine
import Vision

// Reads what is inside a file, with the reading tools that are part of macOS. Runs in a helper process of its own,
// so a broken file can stop the helper but not the app, and the memory goes back when the helper ends.

enum Reader {
    static func read(_ f: FileInfo) -> Reading {
        switch f.group {
        case "pdf": pdf(f)
        case "image": image(f)
        case "office": f.size > 80_000_000 ? tooBig() : readOffice((try? Data(contentsOf: URL(fileURLWithPath: f.path))) ?? Data(), ext: f.ext)
        case "text": text(f)
        case "oldoffice": rich(f)
        case "book": f.ext == "epub" ? readOffice((try? Data(contentsOf: URL(fileURLWithPath: f.path))) ?? Data(), ext: "epub") : Reading()
        case "audio", "video": media(f)
        default: Reading()
        }
    }
    private static func tooBig() -> Reading { var r = Reading(); r.problem = "it is too large to read quickly"; return r }
    private static func text(_ f: FileInfo) -> Reading {
        guard let h = FileHandle(forReadingAtPath: f.path) else { var r = Reading(); r.problem = "macOS did not let me open it"; return r }
        defer { try? h.close() }
        var r = readText((try? h.read(upToCount: WEB_ENDINGS.contains(f.ext) ? WEB_CAP : 400_000)) ?? Data(), ext: f.ext)
        if ["csv", "tsv"].contains(f.ext), r.title == nil { r.title = csvTitle(r.text) }
        return r
    }
    private static func rich(_ f: FileInfo) -> Reading {
        var r = Reading()
        if ["rtf", "doc"].contains(f.ext), let d = try? Data(contentsOf: URL(fileURLWithPath: f.path)), let s = try? NSAttributedString(data: d, options: [.documentType: f.ext == "rtf" ? NSAttributedString.DocumentType.rtf : .docFormat], documentAttributes: nil) { r.text = String(s.string.prefix(200_000)); r.title = headline(r.text) }
        else if ["pages", "numbers", "key"].contains(f.ext), let z = (try? Data(contentsOf: URL(fileURLWithPath: f.path))).flatMap({ ZipReader($0) }), let j = z.read("preview.jpg"), let img = CGImageSourceCreateWithData(Data(j) as CFData, nil).flatMap({ CGImageSourceCreateImageAtIndex($0, 0, nil) }) { r.text = ocr(img); r.how = "ocr"; r.title = headline(r.text) }
        return r
    }

    // MARK: PDF

    private static func pdf(_ f: FileInfo) -> Reading {
        var r = Reading()
        guard let d = PDFDocument(url: URL(fileURLWithPath: f.path)) else { r.problem = "it is damaged"; return r }
        if d.isLocked { r.locked = true; return r }
        r.pages = d.pageCount
        var t = ""; for i in 0..<min(d.pageCount, 12) { t += (d.page(at: i)?.string ?? "") + "\n"; if t.count > 60_000 { break } }
        r.text = t.trimmingCharacters(in: .whitespacesAndNewlines)
        r.title = goodTitle(d.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String)
        if brokenHindi(r.text) { // the letters are stored in drawing order: read the picture of the page
            var o = ""; for i in 0..<min(d.pageCount, 3) { if let p = d.page(at: i), let img = render(p) { o += ocr(img, hindi: true) + "\n" } }; if hindiLetters(o) > 12 { r.text = o.trimmingCharacters(in: .whitespacesAndNewlines); r.how = "ocr" }
        }
        if r.text.count < 40 { // a scan: read the picture of the page
            var o = ""; for i in 0..<min(d.pageCount, 3) { if let p = d.page(at: i), let img = render(p) { o += ocr(img) + "\n"; if i == 0 { r.look = look(img, w: img.width, h: img.height) } } }
            let s = o.trimmingCharacters(in: .whitespacesAndNewlines); if s.count > r.text.count { r.text = s; r.how = "ocr" }
        }
        notes?.titleFrom = r.how == "ocr" ? "line" : r.title != nil ? "pdf" : bigLine(d) != nil ? "big" : "line"
        if r.title == nil || r.how == "ocr" { r.title = (r.how == "ocr" ? nil : bigLine(d)) ?? headline(r.text) ?? r.title }
        return r
    }
    /// The title of a paper is usually the largest line near the top of page one.
    private static func bigLine(_ d: PDFDocument) -> String? {
        guard let p = d.page(at: 0), let s = p.attributedString, s.length > 0 else { return nil }
        var best: (CGFloat, String) = (0, ""); var last: CGFloat = 0
        s.enumerateAttribute(.font, in: NSRange(location: 0, length: min(s.length, 1500))) { v, r, _ in
            let z = (v as? NSFont)?.pointSize ?? 0, t = (s.string as NSString).substring(with: r)
            if z > best.0 + 0.5 { best = (z, t) } else if abs(z - best.0) <= 0.5, abs(last - z) < 0.5, best.1.count < 160 { best.1 += t }
            last = z
        }
        return goodTitle(squash(best.1)).flatMap { $0.count > 5 && $0.count < 140 ? $0 : nil }
    }
    private static func render(_ p: PDFPage) -> CGImage? {
        let b = p.bounds(for: .mediaBox), k = min(3, 2200 / max(b.width, b.height, 1)); let w = Int(b.width * k), h = Int(b.height * k)
        guard w > 0, h > 0, let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.setFillColor(.white); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); c.scaleBy(x: k, y: k); c.translateBy(x: -b.minX, y: -b.minY); p.draw(with: .mediaBox, to: c); return c.makeImage()
    }

    // MARK: Pictures

    private static func image(_ f: FileInfo) -> Reading {
        var r = Reading()
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: f.path) as CFURL, nil) else { r.problem = "it is damaged"; return r }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:], exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        if let t = (exif[kCGImagePropertyExifDateTimeOriginal] ?? exif[kCGImagePropertyExifDateTimeDigitized]) as? String { let p = t.split(whereSeparator: { ": ".contains($0) }).map(String.init); if p.count >= 5, p[0] != "0000" { r.takenDate = "\(p[0])-\(p[1])-\(p[2])"; r.takenTime = "\(p[3]).\(p[4])" } }
        r.camera = (props[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel] as? String
        let W = props[kCGImagePropertyPixelWidth] as? Int ?? 0, H = props[kCGImagePropertyPixelHeight] as? Int ?? 0
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2400, kCGImageSourceCreateThumbnailWithTransform: true]
        guard let img = CGImageSourceCreateThumbnailAtIndex(src, 0, o as CFDictionary) else { return r }
        var letters: [Double] = []
        r.look = look(img, w: W, h: H); r.text = ocr(img) { letters = $0 }
        r.text = rupeeSign(r.text); if r.text.count > 25 { r.how = "ocr"; r.look?.card = cardShape(img, letters) }
        let shot = Rx(any: #"^(screen ?shot|simulator screen|bildschirmfoto)|\bscreenshot\b"#).test(f.name)
        if shot { r.title = headline(r.text) } else {
            let s = see(img); r.labels = s.labels; r.photoGroup = r.text.count > 220 ? "Text and notes" : s.group
            if r.text.count < 120 { r.about = s.title; if s.title != nil { r.how = "describe" } } else { r.title = headline(r.text) }
        }
        return r
    }
    /// Reads the letters in a picture with the Mac's own reader. Where that is unsure of much of the page, the Hindi reader looks at it too.
    static func ocr(_ img: CGImage, hindi: Bool = false, letters: (([Double]) -> Void)? = nil) -> String {
        let q = VNRecognizeTextRequest(); q.recognitionLevel = .accurate; q.usesLanguageCorrection = true; q.automaticallyDetectsLanguage = true
        do { try VNImageRequestHandler(cgImage: img).perform([q]) } catch { return "" }
        let l = (q.results ?? []).compactMap { o in o.topCandidates(1).first.map { (o.boundingBox, $0) } }
        if let letters { let w = Double(img.width), h = Double(img.height); letters((q.results ?? []).filter { ($0.topCandidates(1).first?.string.count ?? 0) > 3 }.map { hypot(($0.topLeft.x - $0.bottomLeft.x) * w, ($0.topLeft.y - $0.bottomLeft.y) * h) }) }
        notes?.lines += l.count; notes?.sureness += l.reduce(0) { $0 + Double($1.1.confidence) }; notes?.unsure += l.filter { $0.1.confidence < 0.55 }.count
        if trace { for (b, c) in l { print("  \(c.confidence)  \(c.string)  \(String(format: "%.2f %.2f", b.minX, 1 - b.maxY))") } }
        let odd = l.filter { $0.1.confidence < 0.55 || $0.1.string.unicodeScalars.contains { (0x0370...0x058F).contains($0.value) || (0x0590...0x08FF).contains($0.value) || (0x0E00...0x0FFF).contains($0.value) } }.count
        if hindi || (l.count > 2 && Double(odd) / Double(l.count) >= 0.2), notes?.wantsHindi() ?? true, let h = Hindi.words(img) {
            let mac = l.flatMap { b, c -> [SeenWord] in c.string.split(separator: " ").map { p in let r = (try? c.boundingBox(for: p.startIndex..<p.endIndex))?.boundingBox ?? b; return SeenWord(String(p), x: r.minX, y: 1 - r.maxY, w: r.width, h: r.height, sure: Double(c.confidence)) } }
            if let t = joinReadings(mac: mac, hindi: h) { return t }
        }
        return linesOf(l.filter { $0.1.confidence > 0.28 }.map { b, c in SeenWord(c.string, x: b.minX, y: 1 - b.maxY, w: b.width, h: b.height, sure: Double(c.confidence)) })
    }
    /// Finds the paper in the picture and says whether it has the shape of a card. `letters` holds the height of each line of text, in pixels.
    static func cardShape(_ img: CGImage, _ letters: [Double]) -> Bool {
        guard !letters.isEmpty else { return false }
        let w = Double(img.width), h = Double(img.height), q = VNDetectDocumentSegmentationRequest(); var long = max(w, h), short = min(w, h)
        try? VNImageRequestHandler(cgImage: img).perform([q])
        if let o = q.results?.first, o.confidence >= 0.7 { // when none is found, the picture may be cut to the edges of the card
            func side(_ a: CGPoint, _ b: CGPoint) -> Double { hypot((a.x - b.x) * w, (a.y - b.y) * h) }
            let a = (side(o.topLeft, o.topRight) + side(o.bottomLeft, o.bottomRight)) / 2, b = (side(o.topLeft, o.bottomLeft) + side(o.topRight, o.bottomRight)) / 2
            if a * b >= 0.08 * w * h { long = max(a, b); short = min(a, b) }
        }
        return looksLikeCard(long: long, short: short, letter: letters.sorted()[letters.count / 2], lines: letters.count)
    }
    nonisolated(unsafe) static var trace = false
    /// What the reader noticed about the file it reads now, for the log. Nil in normal use.
    nonisolated(unsafe) static var notes: ReadNotes?
    private static let GROUPS: [(String, [String])] = [
        ("Food and drink", ["food", "drink", "meal", "fruit", "vegetable", "dessert", "pizza", "bread", "cake", "coffee", "tea", "beverage", "plate", "bowl", "cuisine", "salad", "noodle", "rice", "soup", "sandwich", "burger", "snack", "wine", "beer", "cocktail"]),
        ("People", ["people", "person", "adult", "child", "baby", "portrait", "selfie", "crowd", "wedding", "bride", "groom"]),
        ("Animals and plants", ["animal", "dog", "cat", "bird", "fish", "insect", "horse", "mammal", "flower", "plant", "tree_leaf", "garden", "reptile", "canine", "feline"]),
        ("Work and desk", ["computer", "laptop", "keyboard", "monitor", "desk", "office", "whiteboard", "screen", "printer", "phone", "electronics"]),
        ("Text and notes", ["document", "text", "handwriting", "book", "newspaper", "receipt", "chart", "diagram", "poster", "sign"]),
        ("Places", ["outdoor", "sky", "mountain", "hill", "beach", "ocean", "sea", "water", "river", "lake", "land", "city", "street", "building", "bridge", "road", "sunset", "sunrise", "cloud", "forest", "desert", "snow", "house", "room", "interior", "architecture", "temple", "tower", "park", "monument", "skyline"]),
    ]
    private static let VAGUE = Set("outdoor indoor structure material object people adult other entertainment material sky blue_sky land daytime machine wood_processed textile conveyance container liquid decoration raw_glass recreation celestial_body sun cuisine illustrations art graphics screenshot document printed_page text".split(separator: " ").map(String.init))
    private static let SAY = ["celestial_body": "sky", "sunset_sunrise": "sunset", "night_sky": "night sky", "canine": "dog", "feline": "cat", "automobile": "car", "footwear": "shoes", "seafood": "food", "tableware": "table", "consumer_electronics": "computer", "adult_cat": "cat", "body_of_water": "water", "house_single": "house", "tree_leaf": "leaves"]
    static func see(_ img: CGImage) -> (labels: [String], group: String?, title: String?) {
        let q = VNClassifyImageRequest(); do { try VNImageRequestHandler(cgImage: img).perform([q]) } catch { return ([], nil, nil) }
        let l = (q.results ?? []).filter { $0.hasMinimumRecall(0.01, forPrecision: 0.8) || $0.confidence > 0.6 }.sorted { $0.confidence > $1.confidence }.prefix(12).map(\.identifier)
        var score: [String: Int] = [:]; for (i, x) in l.enumerated() { for (g, w) in GROUPS where w.contains(where: { x == $0 || x.hasPrefix($0 + "_") || x.hasSuffix("_" + $0) }) { score[g, default: 0] += 12 - i } }
        let real = l.filter { !VAGUE.contains($0) }.map { SAY[$0] ?? $0 }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(2).map { $0.replacingOccurrences(of: "_", with: " ") }
        return (l.map { $0.replacingOccurrences(of: "_", with: " ") }, l.isEmpty ? nil : score.max { $0.value < $1.value }?.key ?? "Things", real.isEmpty ? nil : real.count == 1 ? real[0].capitalizedFirst + " photo" : "\(real[0].capitalizedFirst) and \(real[1])")
    }
    static func look(_ img: CGImage, w: Int, h: Int) -> Look? {
        func gray(_ a: Int, _ b: Int) -> [UInt8]? { var buf = [UInt8](repeating: 0, count: a * b); let ok = buf.withUnsafeMutableBytes { p -> Bool in guard let c = CGContext(data: p.baseAddress, width: a, height: b, bitsPerComponent: 8, bytesPerRow: a, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }; c.interpolationQuality = .high; c.draw(img, in: CGRect(x: 0, y: 0, width: a, height: b)); return true }; return ok ? buf : nil }
        guard let m = gray(9, 8), let s = gray(256, 256) else { return nil }
        return Look(mark: pictureMark(gray: m), sharp: sharpness(gray: s, side: 256), pixels: w * h, w: w, h: h)
    }

    // MARK: Sound and film

    private static func media(_ f: FileInfo) -> Reading {
        var r = Reading(); let a = AVURLAsset(url: URL(fileURLWithPath: f.path)), done = DispatchSemaphore(value: 0)
        Task.detached { // what the file says about itself
            if let d = try? await a.load(.duration), d.isNumeric { r.duration = d.seconds }
            for m in (try? await a.load(.commonMetadata)) ?? [] {
                if m.commonKey == .commonKeyTitle, let t = try? await m.load(.stringValue) { r.title = goodTitle(t) }
                if m.commonKey == .commonKeyArtist, let t = try? await m.load(.stringValue), let x = r.title, !t.isEmpty { r.title = "\(t) - \(x)" }
                if m.commonKey == .commonKeyCreationDate, let t = try? await m.load(.stringValue), f.group == "video", t.count >= 10 { r.takenDate = findDates(String(t.prefix(10))).first?.iso }
            }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 8); return r
    }
}
extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }

/// The Hindi reader: Tesseract, a free program that comes inside the app. It gets one grey picture and gives words with their places.
enum Hindi {
    private static let program = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/tesseract"), data = Bundle.main.resourceURL?.path ?? ""
    static let ready = FileManager.default.isExecutableFile(atPath: program.path) && FileManager.default.fileExists(atPath: join(data, "hin.traineddata"))
    static func words(_ img: CGImage) -> [SeenWord]? {
        guard ready else { return nil }
        let k = min(1, 2000 / CGFloat(max(img.width, img.height, 1))), w = Int(CGFloat(img.width) * k), h = Int(CGFloat(img.height) * k); guard w > 20, h > 20 else { return nil }
        var g = [UInt8](repeating: 255, count: w * h)
        guard g.withUnsafeMutableBytes({ p -> Bool in guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }; c.interpolationQuality = .high; c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h)); return true }) else { return nil }
        let q = Process(), i = Pipe(), o = Pipe(); q.executableURL = program; q.arguments = ["stdin", "stdout", "--tessdata-dir", data, "-l", "hin", "--psm", "3", "-c", "tessedit_create_tsv=1", "-c", "tessedit_create_txt=0"]; q.standardInput = i; q.standardOutput = o; q.standardError = FileHandle.nullDevice
        do { try q.run() } catch { return nil }
        let pic = Data("P5\n\(w) \(h)\n255\n".utf8) + Data(g); DispatchQueue.global().async { try? i.fileHandleForWriting.write(contentsOf: pic); try? i.fileHandleForWriting.close() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 20) { if q.isRunning { q.terminate() } }
        let d = o.fileHandleForReading.readDataToEndOfFile(); q.waitUntilExit(); return q.terminationStatus == 0 ? wordsFromTSV(String(decoding: d, as: UTF8.self), width: w, height: h) : nil
    }
}

// MARK: The helper process

/// `TidyFiles --read <file> …`: prints what the reader finds in a file and the name it would give. Changes nothing.
func readAndPrint(_ paths: [String]) -> Never {
    if paths.first == "--log" { logFolder(Array(paths.dropFirst())) }
    Reader.trace = true
    for p in paths { print("== \(baseOf(p))"); guard let s = try? Disk().stat(p) else { print("  not found"); continue }; let f = withStat(FileInfo(path: p), s), r = Reader.read(f); var c = Context(); c.bayes = Bayes(); let plain = decide(f, r, c); c.trained = .shared; let d = decide(f, r, c), t = c.trained?.guess(r.text); print("  read by: \(r.how ?? "text")\(r.problem.map { ", problem: \($0)" } ?? "")\n  labels: \(r.labels)\n  text: \(r.text.prefix(400).replacingOccurrences(of: "\n", with: " | "))\n  -> \(d.folder)/\(d.stem) [\(d.kind) \(d.conf)]\(d.sure ? "" : " waits")\n  trained reader: \(t.map { "\($0.kind) \(($0.p * 100).rounded() / 100)" } ?? "nothing"); without it: \(plain.folder) [\(plain.kind) \(plain.conf)]\(plain.sure ? "" : " waits")") }
    exit(0)
}

/// `TidyFiles --reader`: takes one path on each line, gives one line of JSON back.
func runReaderHelper() -> Never {
    setvbuf(stdout, nil, _IONBF, 0)
    let a = CommandLine.arguments, notes = a.firstIndex(of: "--notes").flatMap { $0 + 1 < a.count ? FileHandle(forWritingAtPath: a[$0 + 1]) : nil }
    while let p = readLine() {
        if notes != nil { Reader.notes = ReadNotes(path: p) }; let began = Date()
        let r = autoreleasepool { () -> Reading in guard let s = try? Disk().stat(p) else { var r = Reading(); r.problem = "it is no longer there"; return r }; return Reader.read(withStat(FileInfo(path: p), s)) }
        if let notes, var n = Reader.notes { n.seconds = Date().timeIntervalSince(began); n.letters = r.text.count; if var d = try? JSONEncoder().encode(n) { d.append(10); _ = try? notes.seekToEnd(); try? notes.write(contentsOf: d) } }
        var d = (try? JSONEncoder().encode(r)) ?? Data("{}".utf8); d.append(10); FileHandle.standardOutput.write(d)
    }
    exit(0)
}

extension ReaderPool {
    /// The readers of this app: the app itself, started with `--reader`.
    static func own() -> ReaderPool { ReaderPool(Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0]), ["--reader"]) }
}
