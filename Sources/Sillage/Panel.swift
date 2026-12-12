import SwiftUI
import AppKit

struct Panel: View {
    @ObservedObject var model: Model
    @State private var showAll = false
    private let accent = Color(red: 0.12, green: 0.48, blue: 0.42)
    private var view: RoutingViewState { model.view }
    private var apps: [SoundApp] {
        view.inventory.apps.filter { showAll || !$0.processes.isEmpty || view.choices[$0.id] != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 52, height: 52)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Sillage").font(.system(size: 28, weight: .semibold, design: .rounded))
                    Text("Choose an audio output for each app.").foregroundStyle(.secondary)
                }
                Spacer()
            }.padding(.bottom, 23)

            HStack(spacing: 12) {
                let device = view.inventory.outputs.first { $0.device == view.inventory.defaultID }
                Image(systemName: device?.symbol ?? "speaker").font(.title3).foregroundStyle(accent)
                Text("System output").fontWeight(.medium)
                Spacer()
                Text(device?.name ?? "Unavailable").foregroundStyle(.secondary).lineLimit(1)
            }.padding(14).background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))

            HStack {
                Text("Applications").font(.title3.weight(.semibold))
                Spacer()
                Toggle("Show all apps", isOn: $showAll).toggleStyle(.switch).controlSize(.small)
            }.padding(.top, 24).padding(.bottom, 12)

            if apps.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "waveform").font(.largeTitle).foregroundStyle(accent)
                    Text("Waiting for an audio app").font(.headline)
                    Text("Play a song or video to choose its output.").foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(apps) { app in
                            row(app)
                            if app.id != apps.last?.id { Divider().padding(.leading, 60) }
                        }
                    }
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary))
                }
            }
        }
        .padding(24).frame(minWidth: 600, minHeight: 380)
    }

    private func row(_ app: SoundApp) -> some View {
        let state = view.states[app.id]
        let choice = view.choices[app.id]
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 12) {
                if let url = app.url {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 34, height: 34)
                } else {
                    Image(systemName: "waveform").font(.title3).frame(width: 34).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.name).fontWeight(.semibold).lineLimit(1)
                    Text(detail(app, state)).font(.caption).foregroundStyle(state == .routed ? accent : .secondary)
                }
                Spacer(minLength: 6)
                Picker("Output for " + app.name, selection: Binding(
                    get: { choice?.uid ?? "" },
                    set: { uid in model.router.choose(app.id, view.inventory.outputs.first { $0.id == uid }) }
                )) {
                    Text("System output").tag("")
                    Divider()
                    ForEach(view.inventory.outputs) { output in
                        Text(output.name).tag(output.id)
                    }
                    if let choice, !view.inventory.outputs.contains(where: { $0.id == choice.uid }) {
                        Text(choice.name + " · disconnected").tag(choice.uid)
                    }
                }.labelsHidden().frame(width: 215)
            }
            if case let .failed(message) = state {
                HStack(alignment: .top) {
                    Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Retry") { model.router.retry(app.id) }.controlSize(.small)
                }.padding(.leading, 46)
            }
        }.padding(.horizontal, 14).padding(.vertical, 12)
    }

    private func detail(_ app: SoundApp, _ state: RouteState?) -> String {
        switch state {
        case .routed: return app.playing ? "Playing on selected output" : "Output ready"
        case .disconnected: return "Output disconnected · using original output"
        case .waiting: return "Waiting for audio"
        case .failed: return "Routing interrupted"
        case nil: return app.playing ? "Playing" : "Idle"
        }
    }
}
