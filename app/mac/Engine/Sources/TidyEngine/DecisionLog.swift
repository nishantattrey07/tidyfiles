import Foundation

// How a decision was made, step by step, for finding mistakes. Off in normal use: nothing here runs unless a log is handed to `decide`.
// It only listens. What `decide` answers is the same with and without it; DecisionLogTests checks that.

public struct DecisionTrace: Codable, Sendable {
    /// Points for one type from the clue words, the name and the word counter.
    public struct Points: Codable, Sendable { public var kind: String; public var words = 0.0; public var name = 0.0; public var counter = 0.0; public var total = 0.0; public var hits: [String] = [] }
    public struct Guess: Codable, Sendable { public var kind: String; public var p: Double; public init(kind: String, p: Double) { self.kind = kind; self.p = p } }
    /// The answer before and after one step. `why` holds what the app itself would say about it, `note` what it keeps to itself.
    public struct Stage: Codable, Sendable { public var at: String; public var kind: String; public var conf: Double; public var wasKind: String?; public var was: Double?; public var why: [String]; public var note: String? }
    public struct Part: Codable, Sendable { public var what: String; public var value: String; public var from: String; public var near: String? }
    public var points: [Points] = [], counter: [Guess] = [], nameSays: [String] = [], trained: [Guess] = [], trainedHeldBy: String?, sums: [String] = [], stages: [Stage] = []
    public var folderBy = "", folderWhy: String?, unclear = false, nameWhy = "", parts: [Part] = [], facts: Int?, needed: Int?
    public init() {}
}

public final class DecisionLog {
    public private(set) var trace = DecisionTrace()
    private var seen: [String] = []
    public init() {}

    func change(_ fn: (inout DecisionTrace) -> Void) { fn(&trace) }
    func sum(_ s: String) { trace.sums.append(s) }
    /// Called after each step of `decide` with the answer as it stands.
    func stage(_ at: String, _ kind: String, _ conf: Double, _ why: [String], _ note: String? = nil) {
        let l = trace.stages.last
        trace.stages.append(.init(at: at, kind: kind, conf: conf, wasKind: l?.kind, was: l?.conf, why: why.filter { !seen.contains($0) }, note: note)); seen = why
    }
    func part(_ what: String, _ value: String?, _ from: String, near: String? = nil) { if let value, !value.isEmpty { trace.parts.append(.init(what: what, value: value, from: from, near: near)) } }
}
