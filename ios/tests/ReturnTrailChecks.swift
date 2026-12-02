import Foundation

@main
enum ReturnTrailChecks {
    static func main() {
        func p(_ x: Double, _ y: Double) -> TrailPoint { .init(x: x, y: y) }
        func check(_ route: inout ReturnTrail, _ point: TrailPoint, _ turn: Turn, _ meters: Double) {
            let cue = route.guidance(at: point, accuracy: 4, secondsSinceMatch: 6)
            precondition(cue.0 == turn && abs(cue.1 - meters) < 1, "Unexpected cue at \(point): \(cue)")
        }
        precondition(ReturnTrail(outbound: []) == nil)
        precondition(ReturnTrail(outbound: [p(0, 0), p(0, 15)]) == nil)
        var route = ReturnTrail(outbound: [p(0, 0), p(0, 15), p(1, 31), p(0, 60),
                                           p(25, 60), p(50, 60), p(50, 85), p(50, 110)])!
        check(&route, p(50, 110), .right, 50)
        check(&route, p(50, 80), .right, 20)
        check(&route, p(74, 80), .offRoute, 0)
        check(&route, p(50, 70), .right, 10)
        check(&route, p(40, 60), .left, 40)
        check(&route, p(18, 60), .left, 18)
        check(&route, p(0, 50), .straight, 50)
        check(&route, p(0, 25), .straight, 25)
        check(&route, p(0, 5), .arrived, 0)
        var crossing = ReturnTrail(outbound: [p(0, 0), p(0, 90), p(90, 90), p(90, 0), p(0, 0)])!
        let opening = crossing.guidance(at: p(0, 0), accuracy: 5, secondsSinceMatch: 0)
        precondition(opening.0 != .arrived && crossing.progress == 0)
        precondition(Array(Cue.route[2].packet) == [1, 2, 60, 0, 2, 4])
        precondition(Array(Cue(turn: .right, meters: 300, step: 0, live: true).packet) == [2, 3, 44, 1, 0, 0])
        print("折返方向、距离、偏离恢复、到达、闭环起点和 BLE 兼容性均通过")
    }
}
