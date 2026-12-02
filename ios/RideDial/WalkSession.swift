import CoreLocation
import Foundation

final class WalkSession: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum Phase { case idle, recording, returning, arrived }
    @Published private(set) var phase = Phase.idle
    @Published private(set) var note = "出发时记录去程，走过一个路口后可按原路返回。"
    @Published private(set) var distance = 0.0
    var active: Bool { phase == .recording || phase == .returning }
    var canReturn: Bool { phase == .recording && distance >= 30 && track.count >= 2 }

    let link: DialLink
    private let manager = CLLocationManager()
    private var origin: CLLocationCoordinate2D?
    private var track = [TrailPoint]()
    private var trail: ReturnTrail?
    private var lastFix: CLLocation?
    private var lastMatch: Date?
    private var lastSampleTime: Date?

    init(link: DialLink) {
        self.link = link
        super.init()
        manager.delegate = self
        manager.activityType = .fitness
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
    }

    func start() {
        guard !active else { return }
        track.removeAll()
        origin = nil
        lastFix = nil
        lastSampleTime = nil
        lastMatch = nil
        distance = 0
        trail = nil
        phase = .recording
        note = "正在获取起点，精确定位后可锁屏步行。"
        link.updateWalk(.locating)
        authorize()
    }

    private func authorize() {
        guard active else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            guard manager.accuracyAuthorization == .fullAccuracy else {
                stop(message: "请在 iPhone 设置中为行迹圆屏开启精确位置。")
                return
            }
            manager.allowsBackgroundLocationUpdates = true
            manager.startUpdatingLocation()
        default: stop(message: "请在 iPhone 设置中允许行迹圆屏在使用期间访问位置。")
        }
    }

    func beginReturn() {
        guard canReturn else { return }
        guard let route = ReturnTrail(outbound: track) else {
            note = "有效路线还太短，请再步行一段。"
            return
        }
        trail = route
        phase = .returning
        note = "沿刚才的路线返回，圆屏显示距下一次转向的距离。"
        if let fix = lastFix, Date().timeIntervalSince(fix.timestamp) < 10 {
            guide(fix)
        } else {
            link.updateWalk(.locating)
        }
    }

    private func stopLocation() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
    }

    func stop(message: String = "行程已结束，定位已关闭。") {
        stopLocation()
        phase = .idle
        note = message
        track.removeAll()
        trail = nil
        lastFix = nil
        origin = nil
        link.stop()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if active { authorize() }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard active else { return }
        if (error as? CLError)?.code == .denied {
            stop(message: "定位权限已关闭。")
        } else {
            link.updateWalk(.locating)
            note = "GPS 信号较弱，正在等待新的定位。"
        }
    }

    private func point(for fix: CLLocation) -> TrailPoint {
        let from = origin!
        let lat = fix.coordinate.latitude * .pi / 180
        let delta = (fix.coordinate.longitude - from.longitude) * .pi / 180
        return TrailPoint(x: atan2(sin(delta), cos(delta)) * cos(lat) * 6_371_000,
                          y: (fix.coordinate.latitude - from.latitude) * .pi / 180 * 6_371_000)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for fix in locations {
            guard active else { break }
            let age = Date().timeIntervalSince(fix.timestamp)
            guard (0..<10).contains(age), fix.timestamp > (lastFix?.timestamp ?? .distantPast) else { continue }
            guard fix.horizontalAccuracy >= 0, fix.horizontalAccuracy <= 20 else {
                link.updateWalk(.locating)
                note = "正在等待更准确的 GPS 定位。"
                continue
            }
            if origin == nil { origin = fix.coordinate }
            lastFix = fix
            if phase == .recording { record(fix) } else { guide(fix) }
        }
    }

    private func record(_ fix: CLLocation) {
        let p = point(for: fix)
        if let previous = track.last, let lastSampleTime {
            let moved = p.distance(to: previous)
            if moved >= max(8, fix.horizontalAccuracy) {
                let seconds = fix.timestamp.timeIntervalSince(lastSampleTime)
                guard moved < 100, moved <= max(22, seconds * 4 + 8) else {
                    stop(message: "定位出现跳点，去程已中断。请在开阔处重新记录。")
                    return
                }
                guard track.count < 4096 else {
                    note = "本次记录已满，请回到最后记录处开始返程。"
                    link.updateWalk(.recording, meters: distance, fixTime: fix.timestamp)
                    return
                }
                track.append(p)
                self.lastSampleTime = fix.timestamp
                distance += moved
            }
        } else {
            track.append(p)
            lastSampleTime = fix.timestamp
        }
        note = canReturn ? "已记录去程，可在折返点开始返程。" : "已收到定位，可锁屏步行。记录至少 30 米后可返程。"
        link.updateWalk(.recording, meters: distance, fixTime: fix.timestamp)
    }

    private func guide(_ fix: CLLocation) {
        let elapsed = lastMatch.map { fix.timestamp.timeIntervalSince($0) } ?? 0
        guard let (turn, meters) = trail?.guidance(at: point(for: fix), accuracy: fix.horizontalAccuracy,
                                                    secondsSinceMatch: elapsed) else { return }
        if turn != .offRoute { lastMatch = fix.timestamp }
        note = turn == .offRoute ? "已偏离去程，请回到原路线再继续。" : "沿去程原路返回。"
        if turn == .arrived {
            phase = .arrived
            note = "已回到起点，定位已关闭。"
            stopLocation()
        }
        link.updateWalk(turn, meters: meters, fixTime: turn == .arrived ? nil : fix.timestamp)
    }
}
