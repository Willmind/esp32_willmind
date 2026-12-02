import Foundation

/// Local metre coordinates on a short walk. Positive axes point east and north.
struct TrailPoint: Equatable {
    let x: Double
    let y: Double
    func distance(to other: Self) -> Double { hypot(other.x - x, other.y - y) }

    func projection(from start: Self, to end: Self) -> (fraction: Double, gap: Double) {
        let dx = end.x - start.x, dy = end.y - start.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return (0, distance(to: start)) }
        let fraction = min(1, max(0, ((x - start.x) * dx + (y - start.y) * dy) / lengthSquared))
        return (fraction, hypot(x - start.x - fraction * dx, y - start.y - fraction * dy))
    }
}

struct ReturnTrail {
    private let points: [TrailPoint]
    private let lengths: [Double]
    private let turns: [(index: Int, turn: Turn)]
    private(set) var progress: Double = 0

    init?(outbound: [TrailPoint]) {
        guard outbound.count >= 2 else { return nil }
        let route = Self.corners(Array(outbound.reversed()))
        var lengths = [0.0]
        for (a, b) in zip(route, route.dropFirst()) {
            lengths.append(lengths.last! + a.distance(to: b))
        }
        guard lengths.last! >= 30 else { return nil }
        self.points = route
        self.lengths = lengths
        self.turns = (1..<(route.count - 1)).compactMap { i in
            let a = route[i - 1], b = route[i], c = route[i + 1]
            let dx = b.x - a.x, dy = b.y - a.y, ex = c.x - b.x, ey = c.y - b.y
            let angle = atan2(dx * ey - dy * ex, dx * ex + dy * ey) * 180 / .pi
            guard abs(angle) >= 35 else { return nil }
            return (i, abs(angle) > 155 ? .uTurn : angle > 0 ? .left : .right)
        }
    }

    // Split at deviations from the chord to suppress GPS jitter on straight paths.
    private static func corners(_ track: [TrailPoint]) -> [TrailPoint] {
        var keep = Set([0, track.count - 1])
        var ranges = [(0, track.count - 1)]
        while let (start, end) = ranges.popLast() {
            var peak = 7.0
            var split: Int?
            for i in (start + 1)..<end {
                let gap = track[i].projection(from: track[start], to: track[end]).gap
                if gap > peak { peak = gap; split = i }
            }
            if let split {
                keep.insert(split)
                ranges.append((start, split))
                ranges.append((split, end))
            }
        }
        return keep.sorted().map { track[$0] }
    }

    mutating func guidance(at point: TrailPoint, accuracy: Double, secondsSinceMatch: Double) -> (Turn, Double) {
        let reach = min(150, max(35, secondsSinceMatch * 3 + 15))
        var closest: (offset: Double, gap: Double)?
        for i in 0..<(points.count - 1) {
            if lengths[i] > progress + reach { break }
            if lengths[i + 1] < progress - 22 { continue }
            let hit = point.projection(from: points[i], to: points[i + 1])
            let offset = lengths[i] + hit.fraction * (lengths[i + 1] - lengths[i])
            guard offset >= progress - 22, offset <= progress + reach else { continue }
            if closest == nil || hit.gap < closest!.gap - 1 {
                closest = (offset, hit.gap)
            }
        }
        guard let closest, closest.gap <= max(15, min(22, accuracy + 5)) else { return (.offRoute, 0) }
        progress = max(progress, closest.offset)
        let end = lengths.last!
        if end - progress <= 9 && point.distance(to: points.last!) <= 9 { return (.arrived, 0) }
        if let upcoming = turns.first(where: { lengths[$0.index] + 2 >= progress }) {
            return (upcoming.turn, max(0, lengths[upcoming.index] - progress))
        }
        return (.straight, max(0, end - progress))
    }
}
