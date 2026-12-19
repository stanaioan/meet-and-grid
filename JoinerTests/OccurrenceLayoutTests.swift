import Foundation
import Testing
@testable import Joiner

struct OccurrenceLayoutTests {
    private func occ(_ startMin: Int, _ endMin: Int) -> Occurrence {
        Occurrence(meetingID: UUID(), start: Date(timeIntervalSince1970: Double(startMin) * 60),
                   end: Date(timeIntervalSince1970: Double(endMin) * 60))
    }

    @Test func nonOverlappingUseFullWidth() {
        let slots = OccurrenceLayout.slots(for: [occ(0, 30), occ(30, 60)])
        #expect(slots.map(\.laneCount) == [1, 1])
        #expect(slots.map(\.lane) == [0, 0])
    }

    @Test func overlappingSplitIntoLanes() {
        let slots = OccurrenceLayout.slots(for: [occ(0, 60), occ(30, 90), occ(120, 150)])
        #expect(slots.map(\.lane) == [0, 1, 0])
        #expect(slots.map(\.laneCount) == [2, 2, 1])
    }
}
