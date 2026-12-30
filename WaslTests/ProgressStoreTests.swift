import SwiftData
import XCTest
@testable import Wasl

@MainActor
final class ProgressStoreTests: XCTestCase {
    func testSavedPlaceStaysPinnedAfterRebuild() throws {
        let container = try Persistence.container(inMemory: true)
        let clock = FixedClock(instant: Date(timeIntervalSince1970: 1_800_000_000), calendar: Calendar(identifier: .gregorian))
        let progress = ProgressRepository(context: ModelContext(container), clock: clock)
        let key = "hafs-tanzil-uthmani-1.1|1.1|67|1|2"
        let attempt = AttemptRecord(
            id: UUID(),
            sessionID: UUID(),
            boundaryKey: key,
            time: clock.now(),
            localDay: "2026-12-30",
            outcome: .assisted,
            hintLevel: 1,
            evidenceSource: .manual,
            ignored: false
        )
        try progress.pinBoundary(key)
        try progress.saveAttempt(attempt)
        let saved = progress.reviewItems().filter(\.pinned)
        XCTAssertEqual(saved.map(\.boundaryKey), [key])
    }

    func testWordNoteCanBeSavedAndResolved() throws {
        let container = try Persistence.container(inMemory: true)
        let clock = FixedClock(instant: Date(timeIntervalSince1970: 1_800_000_000), calendar: Calendar(identifier: .gregorian))
        let progress = ProgressRepository(context: ModelContext(container), clock: clock)
        let word = WordID(editionID: "hafs-tanzil-uthmani-1.1", surah: 67, ayah: 1, word: 2)
        try progress.addWordNote(word: word, category: "check")
        let open = progress.wordNotes().filter { $0.status == "open" }
        XCTAssertEqual(open.count, 1)
        try progress.resolveWordNote(try XCTUnwrap(open.first))
        XCTAssertTrue(progress.wordNotes().filter { $0.status == "open" }.isEmpty)
    }
}
