import Foundation

enum Turn: UInt8 {
    case ready, straight, left, right, arrived
    case recording = 7, locating, offRoute, uTurn

    var title: String {
        switch self {
        case .recording: return "记录去程"
        case .locating: return "等待定位"
        case .offRoute: return "请回到去程路线"
        case .uTurn: return "掉头"
        case .ready: return "准备出发"
        case .straight: return "继续直行"
        case .left: return "向左转"
        case .right: return "向右转"
        case .arrived: return "已到达终点"
        }
    }

    var icon: String {
        switch self {
        case .recording: return "figure.walk"
        case .locating: return "location.magnifyingglass"
        case .offRoute: return "exclamationmark.triangle"
        case .uTurn: return "arrow.uturn.backward"
        case .ready: return "location.north"
        case .straight: return "arrow.up"
        case .left: return "arrow.turn.up.left"
        case .right: return "arrow.turn.up.right"
        case .arrived: return "flag.checkered"
        }
    }
}

struct Cue: Equatable {
    let turn: Turn
    let meters: UInt16
    let step: UInt8
    var live = false
    static let idle = Cue(turn: .ready, meters: 0, step: 0)
    static let route: [Cue] = [
        .init(turn: .straight, meters: 180, step: 1), .init(turn: .straight, meters: 80, step: 1),
        .init(turn: .left, meters: 60, step: 2), .init(turn: .left, meters: 20, step: 2),
        .init(turn: .right, meters: 100, step: 3), .init(turn: .right, meters: 30, step: 3),
        .init(turn: .arrived, meters: 0, step: 4)
    ]
    var packet: Data {
        Data([live ? 2 : 1, turn.rawValue, UInt8(truncatingIfNeeded: meters), UInt8(meters >> 8), step, step == 0 ? 0 : 4])
    }
}
