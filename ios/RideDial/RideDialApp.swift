import SwiftUI

@main
struct RideDialApp: App {
    @StateObject private var link = DialLink()
    var body: some Scene { WindowGroup { RideView(link: link) } }
}

struct RideView: View {
    @ObservedObject var link: DialLink
    private let lime = Color(red: 0.76, green: 1, blue: 0.46)
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("行迹").font(.largeTitle.bold())
                Spacer()
                Circle().fill(link.ready ? lime : .orange).frame(width: 8, height: 8)
                Text(link.status).font(.subheadline)
            }
            Spacer()
            ZStack {
                Circle().strokeBorder(lime.opacity(0.23), lineWidth: 2)
                Circle().inset(by: 12).strokeBorder(lime.opacity(0.12), lineWidth: 1)
                VStack(spacing: 12) {
                    Text(link.cue.step == 0 ? "模拟导航" : "模拟导航  ·  \(link.cue.step) / 4").font(.callout)
                    Image(systemName: link.cue.turn.icon).font(.system(size: 58, weight: .semibold)).foregroundStyle(lime)
                    Text(link.cue.meters > 0 ? "\(link.cue.meters) 米" : link.cue.turn.title)
                        .font(.system(size: 38, weight: .bold, design: .rounded)).monospacedDigit()
                    if link.cue.meters > 0 { Text(link.cue.turn.title).font(.headline) }
                }
            }.aspectRatio(1, contentMode: .fit).accessibilityElement(children: .combine)
            Spacer()
            Text("模拟路线").font(.title2.bold())
            Text("直行  →  左转  →  右转  →  到达").foregroundStyle(.secondary)
            Button {
                if link.playing { link.stop() } else { link.start() }
            } label: {
                Text(link.playing ? "停止演示" : link.cue.turn == .arrived ? "重新演示" : "开始演示")
                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 15)
            }
            .background(lime, in: Capsule()).foregroundStyle(.black)
            .disabled(!link.ready && !link.playing).opacity(link.ready || link.playing ? 1 : 0.48)
        }.padding(26).frame(maxWidth: .infinity,maxHeight: .infinity)
        .background(Color(red: 0.025, green: 0.067, blue: 0.05)).preferredColorScheme(.dark)
    }
}
