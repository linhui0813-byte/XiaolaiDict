import AppKit
import DictionaryModel
import Testing
import XiaolaiDictCore
@testable import XiaolaiDict

@MainActor struct HoverDeliveryTests {
    @MainActor private final class PendingRead {
        var continuation: CheckedContinuation<HoverReader.Outcome, Never>?
        func read() async -> HoverReader.Outcome {
            await withCheckedContinuation { continuation = $0 }
        }
        func finish() {
            let selection = Selection(
                text: "model", sentence: nil, rangeInSentence: nil,
                quality: .accessibility(.accessibilityBoundsScan, context: .missing),
                place: .init(bundleID: "ai.perplexity.comet", name: "Comet"))
            continuation?.resume(returning: .selection(selection))
            continuation = nil
        }
    }

    private func started(_ read: PendingRead) async throws {
        for _ in 0..<1000 {
            if read.continuation != nil { return }
            await Task.yield()
        }
        throw CancellationError()
    }

    private func finished(_ watcher: HoverWatcher) async {
        for _ in 0..<1000 {
            if !watcher.isReading { return }
            await Task.yield()
        }
        Issue.record("the hover read did not finish")
    }

    private var screens: [ScreenMetrics] {
        [.init(frame: .init(x: 0, y: 0, width: 1000, height: 1000),
               visibleFrame: .init(x: 0, y: 0, width: 1000, height: 1000))]
    }

    @Test func pointerDriftDoesNotPostponeTheSettledRead() async throws {
        var pointer = UpPoint(x: 100, y: 200)
        var readCount = 0
        let watcher = HoverWatcher(screens: { screens }, pointer: { pointer }, heldModifiers: { [.option] },
                                   read: { _, _, _, _ in
                                       readCount += 1
                                       return .quiet(.samePlace)
                                   })
        defer { watcher.stop() }

        watcher.pointerChanged()
        for step in 0..<20 {
            try await Task.sleep(for: .milliseconds(20))
            pointer = UpPoint(x: 100 + CGFloat(step % 2), y: 200)
            watcher.pointerChanged()
        }

        #expect(readCount == 1)
    }

    @Test func movedPointerDiscardsAnInFlightResult() async throws {
        let read = PendingRead()
        var pointer = UpPoint(x: 100, y: 200)
        var delivered = false
        let watcher = HoverWatcher(screens: { screens }, pointer: { pointer }, heldModifiers: { [.option] },
                                   read: { _, _, _, _ in await read.read() })
        watcher.onWord = { _, _ in delivered = true }
        watcher.check()
        try await started(read)
        pointer = UpPoint(x: 300, y: 200)
        read.finish()
        await finished(watcher)
        #expect(!delivered)
    }

    @Test func releasedModifierDiscardsAnInFlightResult() async throws {
        let read = PendingRead()
        var held: Set<HoverModifier> = [.option]
        var delivered = false
        let watcher = HoverWatcher(screens: { screens }, pointer: { .init(x: 100, y: 200) }, heldModifiers: { held },
                                   read: { _, _, _, _ in await read.read() })
        watcher.onWord = { _, _ in delivered = true }
        watcher.check()
        try await started(read)
        held = []
        read.finish()
        await finished(watcher)
        #expect(!delivered)
    }

    @Test func scrollAtTheSamePointerDiscardsAnInFlightResult() async throws {
        let read = PendingRead()
        var delivered = false
        let watcher = HoverWatcher(screens: { screens }, pointer: { .init(x: 100, y: 200) }, heldModifiers: { [.option] },
                                   read: { _, _, _, _ in await read.read() })
        watcher.onWord = { _, _ in delivered = true }
        watcher.check()
        try await started(read)
        watcher.reader.lastLookedUp = "previous lookup"
        watcher.otherInput()
        read.finish()
        await finished(watcher)
        #expect(!delivered)
        #expect(watcher.reader.lastLookedUp == nil)
    }

    @Test func unchangedPointerDeliversTheRequestedWord() async throws {
        let read = PendingRead()
        var delivered: String?
        let watcher = HoverWatcher(screens: { screens }, pointer: { .init(x: 100, y: 200) }, heldModifiers: { [.option] },
                                   read: { _, _, _, _ in await read.read() })
        watcher.onWord = { selection, _ in delivered = selection.text }
        watcher.check()
        try await started(read)
        read.finish()
        await finished(watcher)
        #expect(delivered == "model")
    }

    @Test func completedDoubleTapSurvivesModifierRelease() async throws {
        let read = PendingRead()
        var held: Set<HoverModifier> = [.option]
        var delivered = false
        let watcher = HoverWatcher(screens: { screens }, pointer: { .init(x: 100, y: 200) }, heldModifiers: { held },
                                   read: { _, _, _, _ in await read.read() })
        watcher.onWord = { _, _ in delivered = true }
        watcher.check(tappedTwice: true)
        try await started(read)
        held = []
        read.finish()
        await finished(watcher)
        #expect(delivered)
    }
}
