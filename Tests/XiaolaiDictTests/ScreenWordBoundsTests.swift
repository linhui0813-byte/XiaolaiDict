import AppKit
import DictionaryModel
import Testing
@testable import XiaolaiDict

struct ScreenWordBoundsTests {
    private struct Paragraph {
        let text: String
        let ranges: [NSRange]
        let boxes: [CGRect]

        init(words: Int) {
            let text = (0..<words).map { "word\($0)" }.joined(separator: " ")
            let ranges = TextSegmenter.wordRanges(in: text).map { NSRange($0, in: text) }
            self.text = text
            self.ranges = ranges
            boxes = ranges.indices.map {
                CGRect(x: 100 + ($0 % 10) * 60, y: 100 + ($0 / 10) * 25, width: 50, height: 20)
            }
        }

        func bounds(_ range: NSRange) -> CGRect? {
            let covered = ranges.indices.filter { NSIntersectionRange(range, ranges[$0]).length > 0 }
            return covered.map { boxes[$0] }.reduce(nil as CGRect?) { $0?.union($1) ?? $1 }
        }
    }

    @Test func longWrappedParagraphUsesTheWordUnderThePointer() throws {
        let paragraph = Paragraph(words: 300)
        for index in [0, 9, 10, 120, 147, 298, 299] {
            let box = paragraph.boxes[index]
            var calls = 0
            let word = try #require(ScreenWordReader.boundsScan(
                in: paragraph.text, at: CGPoint(x: box.midX, y: box.midY)
            ) { range in
                calls += 1
                return paragraph.bounds(range)
            })
            #expect(word.word == "word\(index)")
            #expect(calls < 40)
            let selection = try #require(word.sentence.selection)
            #expect((word.sentence.text as NSString).substring(with: selection) == word.word)
        }
    }

    @Test func wrappedRangeEnclosingBlankSpaceDoesNotInventAWord() {
        let paragraph = Paragraph(words: 145)
        #expect(ScreenWordReader.boundsScan(
            in: paragraph.text, at: CGPoint(x: 680, y: 460), bounds: paragraph.bounds
        ) == nil)
    }

    @Test func exactWordBeatsANearbyWordWithinTheTolerance() throws {
        let text = "a longer"
        let word = try #require(ScreenWordReader.boundsScan(
            in: text, at: CGPoint(x: 111, y: 110)
        ) { range in
            if range.length == text.utf16.count { return CGRect(x: 100, y: 100, width: 70, height: 20) }
            return range.location == 0
                ? CGRect(x: 100, y: 100, width: 10, height: 20)
                : CGRect(x: 111, y: 100, width: 59, height: 20)
        })
        #expect(word.word == "longer")
    }

    @Test func overlappingOrBrokenBoundsCannotExceedTheAXBudget() {
        let paragraph = Paragraph(words: 500)
        var calls = 0
        _ = ScreenWordReader.boundsScan(in: paragraph.text, at: CGPoint(x: 110, y: 110)) { _ in
            calls += 1
            return CGRect(x: 100, y: 100, width: 50, height: 20)
        }
        #expect(calls <= ScreenWordReader.maximumScannedWords)
    }

    @Test func unsupportedBoundsLeaveOCRAvailable() {
        #expect(ScreenWordReader.boundsScan(in: "some text", at: .zero) { _ in nil } == nil)
    }

    @Test func shortTextStillWorksWhenOnlyIndividualWordBoundsAreSupported() throws {
        let word = try #require(ScreenWordReader.boundsScan(
            in: "first second", at: CGPoint(x: 180, y: 110)
        ) { range in
            guard range.length <= 6 else { return nil }
            return CGRect(x: range.location == 0 ? 100 : 160, y: 100, width: 50, height: 20)
        })
        #expect(word.word == "second")
    }
}
