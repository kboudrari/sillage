import AppKit
import AudioBridge
import SwiftUI

struct Choice: Codable, Equatable {
    let uid: String
    let name: String
}
struct RouteKey: Equatable {
    let processes: [AudioObjectID]
    let output: SoundOutput
    let systemOutput: AudioDeviceID
    let systemRate: Double
}

enum RouteState: Equatable {
    case routed, waiting, disconnected, failed(String)
}

struct RoutingViewState {
    var inventory = Inventory()
    var choices = [String: Choice]()
    var states = [String: RouteState]()
    var activeOutputs = [String: SoundOutput]()
}

// Own all HAL resources on one serial queue, including creation and teardown.
// The periodic scan also picks up browser helper replacement and Bluetooth reconnections.
final class Router {
    private let queue = DispatchQueue(label: "audio.sillage.routing")
    private var choices: [String: Choice]
    private var levels: [String: Int]
    private var active = [String: (RouteKey, SGAudioRoute)]()
    private var failures = [String: (RouteKey, String)]()
    private var timer: DispatchSourceTimer?
    private let storage = "Sillage.outputChoices.v1"
    var publish: ((RoutingViewState) -> Void)?

    init(levels: [String: Int]) {
        self.levels = levels
        choices = UserDefaults.standard.data(forKey: storage).flatMap {
            try? JSONDecoder().decode([String: Choice].self, from: $0)
        } ?? [:]
    }

    func start() {
        let clock = DispatchSource.makeTimerSource(queue: queue)
        clock.schedule(deadline: .now(), repeating: 2, leeway: .milliseconds(200))
        clock.setEventHandler { [weak self] in self?.refresh() }
        timer = clock
        clock.resume()
    }

    func choose(_ id: String, _ output: SoundOutput?) {
        queue.async {
            self.choices[id] = output.map { Choice(uid: $0.id, name: $0.name) }
            self.failures[id] = nil
            self.saveChoices()
            self.refresh()
        }
    }

    private func saveChoices() {
        if let data = try? JSONEncoder().encode(choices.filter { !$0.key.hasPrefix("pid.") }) {
            UserDefaults.standard.set(data, forKey: storage)
        }
    }

    func setLevel(_ level: Int, for id: String) {
        queue.async {
            let previous = self.levels[id] ?? 100
            self.levels[id] = level == 100 ? nil : level
            self.active[id]?.1.setGain(Float(level) / 100)
            if (level == 100) != (previous == 100) { self.refresh() }
        }
    }

    func retry(_ id: String) {
        queue.async { self.failures[id] = nil; self.refresh() }
    }

    func stop() {
        timer?.cancel()
        queue.sync {
            active.values.forEach { $0.1.stop() }
            active.removeAll()
        }
    }

    private func refresh() {
        let inventory = Inventory.scan()
        var states = [String: RouteState]()
        var desired = [String: RouteKey]()
        let systemOutput = inventory.outputs.first { $0.device == inventory.defaultID }
        for app in inventory.apps {
            let level = levels[app.id] ?? 100
            let choice = choices[app.id]
            guard choice != nil || level < 100 else { continue }
            let chosenOutput = choice.flatMap { choice in inventory.outputs.first { $0.id == choice.uid } }
            if choice != nil && chosenOutput == nil {
                states[app.id] = .disconnected
                if level == 100 { continue }
            }
            guard let output = chosenOutput ?? systemOutput else { states[app.id] = .disconnected; continue }
            guard !app.processes.isEmpty else { states[app.id] = .waiting; continue }
            // A process already playing on the selected output needs no capture.
            if level == 100 && app.devices == [output.device] {
                states[app.id] = .routed
                continue
            }
            desired[app.id] = RouteKey(processes: app.processes, output: output,
                                       systemOutput: inventory.defaultID,
                                       systemRate: systemOutput?.rate ?? 0)
        }
        for (id, current) in active where desired[id] != current.0 {
            current.1.stop()
            active[id] = nil
        }
        failures = failures.filter { desired[$0.key] == $0.value.0 }
        for (id, key) in desired {
            if let route = active[id] {
                route.1.setGain(Float(levels[id] ?? 100) / 100)
                states[id] = states[id] ?? .routed
                continue
            }
            if let failed = failures[id] { states[id] = .failed(failed.1); continue }
            do {
                let handle = try SGAudioRoute.start(processes: key.processes.map { NSNumber(value: $0) },
                                                    device: key.output.device, gain: Float(levels[id] ?? 100) / 100)
                active[id] = (key, handle)
                states[id] = states[id] ?? .routed
            } catch {
                failures[id] = (key, error.localizedDescription)
                states[id] = .failed(error.localizedDescription)
            }
        }
        publish?(RoutingViewState(inventory: inventory, choices: choices, states: states, activeOutputs: active.mapValues { $0.0.output }))
    }
}

final class Model: ObservableObject {
    @Published var view = RoutingViewState()
    @Published private(set) var levels: [String: Int]
    private static let audibleKey = "Sillage.lastAudiblePercent.v1"
    private var lastAudible: [String: Int] = [:]
    private static let volumeKey = "Sillage.volumePercent.v1"
    let router: Router

    func setLevel(_ value: Double, for id: String) {
        let level = min(100, max(0, Int(value.rounded())))
        guard level != (levels[id] ?? 100) else { return }
        if level == 0 {
            lastAudible[id] = levels[id] ?? 100
            if !id.hasPrefix("pid.") { saveAudibleLevels() }
        }
        levels[id] = level == 100 ? nil : level
        if !id.hasPrefix("pid.") {
            UserDefaults.standard.set(levels.filter { !$0.key.hasPrefix("pid.") }, forKey: Self.volumeKey)
        }
        router.setLevel(level, for: id)
    }

    private func saveAudibleLevels() {
        UserDefaults.standard.set(lastAudible.filter { !$0.key.hasPrefix("pid.") }, forKey: Self.audibleKey)
    }

    func toggleMute(_ id: String) {
        setLevel(levels[id] == 0 ? Double(lastAudible[id] ?? 100) : 0, for: id)
    }

    init() {
        let audible = UserDefaults.standard.dictionary(forKey: Self.audibleKey) as? [String: Int] ?? [:]
        lastAudible = audible.filter { (1...100).contains($0.value) }
        let saved = UserDefaults.standard.dictionary(forKey: Self.volumeKey) as? [String: Int] ?? [:]
        let restored = saved.filter { (0..<100).contains($0.value) }
        levels = restored
        router = Router(levels: restored)
        router.publish = { [weak self] view in DispatchQueue.main.async { self?.view = view } }
        router.start()
    }
}
