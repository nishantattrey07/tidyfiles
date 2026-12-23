import Foundation
#if canImport(NaturalLanguage)
import NaturalLanguage
#endif

// The trained reader: a small model, made for TidyFiles from made-up papers only. It runs on this Mac and sends nothing.
// What it may decide is in `decide`; how it was measured is in docs/designs/smarter-sorting.md.

public final class PaperReader: @unchecked Sendable {
    /// It learned the first 4,000 letters of a paper, so that is what it reads.
    static let letters = 4000
    /// From here on it was right about the folder on papers it had not seen, but for a few. Below it is a hint.
    public static let limit = 0.5
    /// Nil only when the app is damaged: then everything works as it did without it.
    public static let shared: PaperReader? = Bundle.module.url(forResource: "Papers", withExtension: "mlmodelc").flatMap { PaperReader($0) }
    #if canImport(NaturalLanguage)
    private let model: NLModel, lock = NSLock()
    public init?(_ url: URL) { guard let m = try? NLModel(contentsOf: url) else { return nil }; model = m }
    /// The likely type, or "other" for none of them. Nil when there is too little to read.
    public func guess(_ text: String) -> (kind: String, p: Double)? {
        guard text.count >= 60 else { return nil }; lock.lock(); defer { lock.unlock() }
        return model.predictedLabelHypotheses(for: String(text.prefix(Self.letters)), maximumCount: 1).first.map { ($0.key == "quotation" ? "invoice" : $0.key, $0.value) }
    }
    /// Its best few answers, for the log. `guess` decides with the first one only.
    public func top(_ text: String, _ n: Int) -> [(kind: String, p: Double)] {
        guard text.count >= 60 else { return [] }; lock.lock(); defer { lock.unlock() }
        return model.predictedLabelHypotheses(for: String(text.prefix(Self.letters)), maximumCount: n).map { ($0.key, $0.value) }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
    }
    #else
    public func top(_ text: String, _ n: Int) -> [(kind: String, p: Double)] { [] }
    public init?(_ url: URL) { return nil }
    public func guess(_ text: String) -> (kind: String, p: Double)? { nil }
    #endif
}
