import SwiftUI

struct SignalPaths: View {
    let view: RoutingViewState
    let apps: [SoundApp]
    let levels: [String: Int]
    private var sources: [SoundApp] {
        apps.filter { $0.playing && levels[$0.id] != 0 && !view.outputs(for: $0).isEmpty }
    }

    var body: some View {
        let visible = Array(sources.prefix(4))
        let ids = Set(visible.flatMap { view.outputs(for: $0).map(\.id) })
        let outputs = view.inventory.outputs.filter { ids.contains($0.id) }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Signal paths", systemImage: "point.3.connected.trianglepath.dotted")
                    .font(.headline)
                Spacer()
                Text(sources.count > 4 ? "4 of \(sources.count) apps" : "\(visible.count) active")
                    .font(.caption.monospacedDigit()).foregroundStyle(MixerStyle.mint)
            }
            if visible.isEmpty {
                Text("Routes appear here during playback.").font(.callout).foregroundStyle(.white.opacity(0.8))
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            } else {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(visible.enumerated()), id: \.element.id) { i, app in
                            HStack(spacing: 8) {
                                AppGlyph(app: app, size: 20)
                                Text(app.name).lineLimit(1)
                                Spacer(minLength: 2)
                                Circle().fill(MixerStyle.signals[i]).frame(width: 6, height: 6)
                            }.frame(maxHeight: .infinity)
                        }
                    }.frame(width: 128)
                    Canvas { ctx, size in
                        let w = size.width, h = size.height
                        for (i, app) in visible.enumerated() {
                            let y = h * (CGFloat(i) + 0.5) / CGFloat(visible.count)
                            for output in view.outputs(for: app) {
                                guard let j = outputs.firstIndex(of: output) else { continue }
                                let end = h * (CGFloat(j) + 0.5) / CGFloat(outputs.count)
                                var path = Path()
                                path.move(to: CGPoint(x: 0, y: y))
                                path.addCurve(to: CGPoint(x: w, y: end),
                                              control1: CGPoint(x: w * 0.55, y: y),
                                              control2: CGPoint(x: w * 0.45, y: end))
                                ctx.stroke(path, with: .color(MixerStyle.signals[i]), lineWidth: 2)
                            }
                        }
                    }.accessibilityHidden(true)
                    VStack(spacing: 0) {
                        ForEach(outputs) { output in
                            HStack(spacing: 8) {
                                Circle().strokeBorder(MixerStyle.mint).frame(width: 7, height: 7)
                                Image(systemName: output.symbol)
                                Text(output.name).lineLimit(1).help(output.name)
                                Spacer(minLength: 0)
                            }.frame(maxHeight: .infinity)
                        }
                    }.frame(width: 195)
                }.font(.callout.weight(.medium)).frame(height: CGFloat(max(visible.count, outputs.count)) * 29)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(visible.map { app in app.name + " to " + view.outputs(for: app).map(\.name).joined(separator: ", ") }.joined(separator: ". "))
            }
        }.padding(16).foregroundStyle(.white)
            .background(Color(red: 0.085, green: 0.225, blue: 0.20), in: RoundedRectangle(cornerRadius: 12))
    }
}
