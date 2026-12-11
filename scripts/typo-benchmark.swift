import AppKit
import Foundation
import Synchronization

// Compiled beside unchanged production sources. No NSApplication or AppDelegate.
// Existing clock seam observes the production deadline; returns real monotonic time.
final class ClockProbe: Sendable {
    struct State { var first: UInt64?; var last: UInt64?; var calls = 0; var expired = false }
    let state = Mutex(State())
    func now() -> UInt64 {
        let tick = DispatchTime.now().uptimeNanoseconds
        state.withLock {
            if let first = $0.first { $0.expired = $0.expired || tick - first >= 50_000_000 }
            else { $0.first = tick }
            $0.last = tick
            $0.calls += 1
        }
        return tick
    }
    func reset() { state.withLock { $0 = State() } }
}

struct CorpusCase: Decodable {
    struct Expected: Codable, Equatable { let headword: String; let language: String; let fold: String }
    struct Ordinary: Decodable { let tier: String; let example: String }
    let query: String
    let eligible: Bool
    let ordinary: Ordinary?
    let suggestions: [String: [Expected]]
    var timed: Bool { eligible && ordinary == nil }
}
struct Sample: Codable {
    let mode: String; let repetition: Int; let query: String; let eligibleNoMatch: Bool
    let connectionMS: Double?; let ordinaryAndDispatchMS: Double
    let candidateThroughReturnMS: Double?; let candidateThroughLastCheckMS: Double?
    let totalLookupMS: Double; let deadlineObserved: Bool; let clockCalls: Int
    let ordinaryCount: Int; let suggestions: [CorpusCase.Expected]; let parity: Bool
}
func ms(_ ticks: UInt64) -> Double { Double(ticks) / 1_000_000 }

@main struct Benchmark {
    static func sample(_ item: CorpusCase, store: DictionaryStore, probe: ClockProbe,
                       mode: String, repetition: Int, connectionMS: Double?) async throws -> Sample {
        probe.reset()
        let start = DispatchTime.now().uptimeNanoseconds
        let page = await store.lookup(item.query)
        let end = DispatchTime.now().uptimeNanoseconds
        let clock = probe.state.withLock { $0 }
        if case .databaseUnavailable(let reason) = page.state { throw NSError(domain: reason, code: 1) }
        guard !page.isCancelled else { throw NSError(domain: "Unexpected cancellation", code: 2) }
        let actual = page.suggestions.map { CorpusCase.Expected(headword: $0.headword, language: $0.lang.rawValue, fold: $0.fold) }
        let expected = item.suggestions["generated_index_probes"] ?? []
        let parity = actual == expected && (item.ordinary != nil) == !page.results.isEmpty
        return Sample(mode: mode, repetition: repetition, query: item.query, eligibleNoMatch: item.timed,
                      connectionMS: connectionMS, ordinaryAndDispatchMS: ms((clock.first ?? end) - start),
                      candidateThroughReturnMS: clock.first.map { ms(end - $0) },
                      candidateThroughLastCheckMS: clock.first.map { ms(clock.last! - $0) },
                      totalLookupMS: ms(end - start), deadlineObserved: clock.expired,
                      clockCalls: clock.calls, ordinaryCount: page.results.count, suggestions: actual, parity: parity)
    }

    @MainActor static func main() async throws {
        let args = CommandLine.arguments
        let database = URL(fileURLWithPath: args[1])
        let corpus = try JSONDecoder().decode([CorpusCase].self, from: Data(contentsOf: URL(fileURLWithPath: args[2])))
        var samples: [Sample] = []
        for item in corpus {
            let probe = ClockProbe()
            let start = DispatchTime.now().uptimeNanoseconds
            let store = DictionaryStore(databaseURL: database, suggestionConfiguration: .init(now: { probe.now() }))
            let elapsed = ms(DispatchTime.now().uptimeNanoseconds - start)
            samples.append(try await sample(item, store: store, probe: probe, mode: "connection-cold", repetition: 0, connectionMS: elapsed))
        }
        let warmProbe = ClockProbe()
        let warmStore = DictionaryStore(databaseURL: database, suggestionConfiguration: .init(now: { warmProbe.now() }))
        for item in corpus where item.timed {
            samples.append(try await sample(item, store: warmStore, probe: warmProbe, mode: "warm-prime", repetition: 0, connectionMS: nil))
            for repetition in 1...5 {
                samples.append(try await sample(item, store: warmStore, probe: warmProbe, mode: "warm", repetition: repetition, connectionMS: nil))
            }
        }
        // Actual query-change scheduling/default sleep, with lookup entry isolated
        // from service cost. Never calls a clipboard operation or constructs the app.
        let board = NSPasteboard(name: .init("SmallDictionary.TS3.Benchmark.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let entryClock = Mutex<UInt64>(0)
        let model = LookupViewModel(store: warmStore, pasteboard: board, lookup: { _ in
            entryClock.withLock { $0 = DispatchTime.now().uptimeNanoseconds }
            return .noMatch
        })
        var debounce: [Double] = []
        for index in 0..<20 {
            let start = DispatchTime.now().uptimeNanoseconds
            model.query = "debounce\(index)"
            await model.searchTask?.value
            debounce.append(ms(entryClock.withLock { $0 } - start))
        }
        struct Output: Encodable { let pid: Int32; let samples: [Sample]; let debounceMS: [Double] }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(Output(pid: ProcessInfo.processInfo.processIdentifier, samples: samples, debounceMS: debounce))
            .write(to: URL(fileURLWithPath: args[3]))
        print("Finished \(samples.count) real-store samples and \(debounce.count) real-view-model debounce samples")
    }
}
