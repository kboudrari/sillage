import SwiftUI
import AppKit

private enum MixerFilter: Equatable {
    case mixer, playing, output(String)
}

struct Panel: View {
    @ObservedObject var model: Model
    @State private var filter = MixerFilter.mixer
    @State private var showAll = false
    @State private var showPro = false
    private var view: RoutingViewState { model.view }
    private var availableApps: [SoundApp] {
        view.inventory.apps.filter { showAll || !$0.processes.isEmpty || view.choices[$0.id] != nil || model.levels[$0.id] != nil }
    }
    private var apps: [SoundApp] {
        switch filter {
        case .mixer: return availableApps
        case .playing: return availableApps.filter(\.playing)
        case .output(let id):
            return availableApps.filter { app in view.outputs(for: app).contains { $0.id == id } }
        }
    }
    private var title: String {
        switch filter {
        case .mixer: return "App mixer"
        case .playing: return "Now playing"
        case .output(let id): return view.inventory.outputs.first { $0.id == id }?.name ?? "Output"
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 17) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.system(size: 28, weight: .semibold, design: .rounded)).lineLimit(1)
                        Text("Volume and output by application")
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button { showPro = true } label: {
                        Label("Save mix", systemImage: "lock")
                    }.help("About saved mixes in Pro")
                }
                SignalPaths(view: view, apps: apps, levels: model.levels)
                HStack {
                    Text("Applications").font(.headline)
                    Spacer()
                    if filter == .mixer {
                        Toggle("Show all apps", isOn: $showAll).toggleStyle(.switch).controlSize(.small)
                    }
                }
                if apps.isEmpty {
                    ContentUnavailableView {
                        Label("No apps in this view", systemImage: "speaker.wave.2")
                    } description: {
                        Text(filter == .mixer ? "Play audio or turn on Show all apps." : "Apps appear here when they play through this output or match the selected filter.")
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(apps) { app in
                                ChannelControls(model: model, app: app)
                                    .padding(.horizontal, 13).padding(.vertical, 13)
                                if app.id != apps.last?.id { Divider().padding(.leading, 58) }
                            }
                        }
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary))
                    }
                }
                Spacer(minLength: 0)
            }.padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 796, minHeight: 470)
        .onChange(of: view.inventory.outputs) { _, outputs in
            if case let .output(id) = filter, !outputs.contains(where: { $0.id == id }) { filter = .mixer }
        }
        .alert("Saved mixes in Sillage Pro", isPresented: $showPro) {
            Button("Done") {}
        } message: {
            Text("Save a mix for work, music or calls and recall it in one click. Planned launch price: US$4.95, paid once for lifetime access. Planned regular price: US$10.")
        }

    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 35, height: 35)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Sillage").font(.system(size: 21, weight: .semibold, design: .rounded))
                    Text("Free").font(.caption).foregroundStyle(MixerStyle.mint)
                }
            }.padding(.bottom, 23)
            sidebarItem("App mixer", "slider.horizontal.3", .mixer)
            sidebarItem("Now playing", "waveform", .playing)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    railHeading("Outputs")
                    ForEach(view.inventory.outputs) { device in
                        sidebarItem(device.name, device.symbol, .output(device.id))
                    }
                    if view.inventory.outputs.isEmpty { Text("No outputs connected").font(.caption) }
                    railHeading("Saved mixes")
                    Button { showPro = true } label: {
                        Label("Explore Pro mixes", systemImage: "lock")
                    }.buttonStyle(.plain).padding(7)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 12)
            Divider().overlay(Color.white.opacity(0.2))
            VStack(alignment: .leading, spacing: 5) {
                Text("System output").font(.caption).foregroundStyle(MixerStyle.mint)
                Text(view.inventory.outputs.first { $0.device == view.inventory.defaultID }?.name ?? "Unavailable")
                    .font(.callout.weight(.medium)).lineLimit(2)
            }.padding(.top, 13)
        }.padding(.horizontal, 12).padding(.vertical, 20).frame(width: 179)
            .foregroundStyle(.white).background(MixerStyle.rail)
            .environment(\.colorScheme, .dark)
    }

    private func railHeading(_ title: String) -> some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(MixerStyle.mint)
            .padding(.leading, 7).padding(.top, 21).padding(.bottom, 4)
    }

    private func sidebarItem(_ name: String, _ symbol: String, _ value: MixerFilter) -> some View {
        Button { filter = value } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol).frame(width: 18)
                Text(name).lineLimit(2)
                Spacer(minLength: 0)
            }.padding(.horizontal, 8).padding(.vertical, 8)
                .background(filter == value ? Color.white.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(name)
            .accessibilityAddTraits(filter == value ? .isSelected : [])
    }

}
