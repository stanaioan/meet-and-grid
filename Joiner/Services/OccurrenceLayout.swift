import Foundation

/// Pure lane assignment so overlapping occurrences render side by side.
enum OccurrenceLayout {
    struct Slot: Equatable {
        let occurrence: Occurrence
        let lane: Int
        let laneCount: Int
    }

    /// `minDisplayDuration`: very short meetings are drawn at least this long, so they must also claim that
    /// much room when deciding which meetings overlap.
    static func slots(for occurrences: [Occurrence], minDisplayDuration: TimeInterval = 0) -> [Slot] {
        func displayEnd(_ o: Occurrence) -> Date { max(o.end, o.start.addingTimeInterval(minDisplayDuration)) }
        let sorted = occurrences.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
        var result: [Slot] = []
        var cluster: [(Occurrence, Int)] = []
        var laneEnds: [Date] = []
        var clusterEnd = Date.distantPast

        func flush() {
            let count = max(laneEnds.count, 1)
            result += cluster.map { Slot(occurrence: $0.0, lane: $0.1, laneCount: count) }
            cluster = []
            laneEnds = []
        }

        for o in sorted {
            if o.start >= clusterEnd, !cluster.isEmpty { flush() }
            let lane = laneEnds.firstIndex { $0 <= o.start } ?? laneEnds.count
            if lane == laneEnds.count { laneEnds.append(displayEnd(o)) } else { laneEnds[lane] = displayEnd(o) }
            cluster.append((o, lane))
            clusterEnd = max(clusterEnd, displayEnd(o))
        }
        flush()
        return result
    }
}
