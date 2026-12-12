import SwiftUI
import AppKit

enum MixerStyle {
    static let rail = Color(red: 0.075, green: 0.155, blue: 0.15)
    static let mint = Color(red: 0.67, green: 0.94, blue: 0.79)
    static let teal = Color(red: 0.12, green: 0.49, blue: 0.40)
    static let signals = [mint, Color(red: 1, green: 0.73, blue: 0.60), Color(red: 0.68, green: 0.83, blue: 1), Color(red: 0.9, green: 0.78, blue: 0.99)]
}

extension RoutingViewState {
    func outputs(for app: SoundApp) -> [SoundOutput] {
        if let active = activeOutputs[app.id] { return [active] }
        return inventory.outputs.filter { app.devices.contains($0.device) }
    }
}

struct AppGlyph: View {
    let app: SoundApp
    var size: CGFloat = 32
    var body: some View {
        Group {
            if let url = app.url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
            } else {
                Image(systemName: "waveform").resizable().scaledToFit().padding(5)
                    .foregroundStyle(.secondary)
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct ChannelControls: View {
    @ObservedObject var model: Model
    let app: SoundApp
    var compact = false
    private var level: Int { model.levels[app.id] ?? 100 }
    private var view: RoutingViewState { model.view }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: compact ? 7 : 12) {
                AppGlyph(app: app, size: compact ? 27 : 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name).fontWeight(.semibold).lineLimit(1).help(app.name)
                    Text(stateText).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button { model.toggleMute(app.id) } label: {
                    Image(systemName: level == 0 ? "speaker.slash.fill" : "speaker.wave.2")
                        .foregroundStyle(level == 0 ? Color.orange : Color.secondary)
                        .frame(width: 20, height: 22)
                }.buttonStyle(.plain)
                    .accessibilityLabel((level == 0 ? "Unmute " : "Mute ") + app.name)
                    .help(level == 0 ? "Restore previous volume" : "Mute " + app.name)
                Slider(value: Binding(get: { Double(level) }, set: { model.setLevel($0, for: app.id) }),
                       in: 0...100, step: 1) { Text("Volume for " + app.name) }
                    .labelsHidden().tint(MixerStyle.teal).frame(width: compact ? 76 : 92)
                    .accessibilityValue("\(level) percent")
                Text("\(level)%").font(.caption.monospacedDigit()).frame(width: 32, alignment: .trailing)
                    .accessibilityHidden(true)
                if !compact { destination }
            }
            if compact { destination.padding(.leading, 34) }
            if case let .failed(message) = view.states[app.id] {
                HStack {
                    Text(message).font(.caption).fixedSize(horizontal: false, vertical: true)
                    Button("Retry") { model.router.retry(app.id) }.controlSize(.small)
                }
            }
        }
    }

    private var destination: some View {
        let choice = view.choices[app.id]
        return Picker("Output for " + app.name, selection: Binding(
            get: { choice?.uid ?? "" },
            set: { id in model.router.choose(app.id, view.inventory.outputs.first { $0.id == id }) }
        )) {
            Text("System output").tag("")
            Divider()
            ForEach(view.inventory.outputs) { output in Text(output.name).tag(output.id) }
            if let choice, !view.inventory.outputs.contains(where: { $0.id == choice.uid }) {
                Text(choice.name + " · disconnected").tag(choice.uid)
            }
        }.labelsHidden().frame(width: compact ? 180 : 166).help("Output for " + app.name)
    }

    private var stateText: String {
        switch view.states[app.id] {
        case .failed: return "Routing interrupted"
        case .disconnected: return "Output disconnected"
        case .waiting: return "Waiting for audio"
        default:
            if level == 0 { return "Muted" }
            return app.playing ? "Playing" : "Idle"
        }
    }
}

struct QuickMixer: View {
    @ObservedObject var model: Model
    let showWindow: () -> Void
    var body: some View {
        let apps = model.view.inventory.apps.filter { $0.playing || model.view.choices[$0.id] != nil || model.levels[$0.id] != nil }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                Text("Sillage").font(.title3.bold())
                Spacer()
                Button("Open mixer", action: showWindow)
            }
            Divider()
            if apps.isEmpty {
                Text("Start playback to see your apps here.").foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(apps) { app in
                            ChannelControls(model: model, app: app, compact: true)
                            if app.id != apps.last?.id { Divider() }
                        }
                    }
                }.frame(height: min(CGFloat(apps.count * 80), 330))
            }
        }.padding(16).frame(width: 365).background(Color(nsColor: .windowBackgroundColor))
    }
}
