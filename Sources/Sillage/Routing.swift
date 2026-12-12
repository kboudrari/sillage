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
}

// Own all HAL resources on one serial queue, including creation and teardown.
// The periodic scan also picks up browser helper replacement and Bluetooth reconnections.
final class Router {
    private let queue = DispatchQueue(label: "audio.sillage.routing")
    private var choices: [String: Choice]
    private var active = [String: (RouteKey, SGAudioRoute)]()
    private var failures = [String: (RouteKey, String)]()
    private var timer: DispatchSourceTimer?
    private let storage = "Sillage.outputChoices.v1"
    var publish: ((RoutingViewState) -> Void)?

    init() {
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
            if let data = try? JSONEncoder().encode(self.choices.filter { !$0.key.hasPrefix("pid.") }) {
                UserDefaults.standard.set(data, forKey: self.storage)
            }
            self.refresh()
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
        for app in inventory.apps {
            guard let choice = choices[app.id] else { continue }
            guard let output = inventory.outputs.first(where: { $0.id == choice.uid }) else {
                states[app.id] = .disconnected
                continue
            }
            guard !app.processes.isEmpty else { states[app.id] = .waiting; continue }
            // A process already playing on the selected output needs no capture.
            if app.devices == [output.device] {
                states[app.id] = .routed
                continue
            }
            desired[app.id] = RouteKey(processes: app.processes, output: output,
                                       systemOutput: inventory.defaultID,
                                       systemRate: inventory.outputs.first { $0.device == inventory.defaultID }?.rate ?? 0)
        }
        for (id, current) in active where desired[id] != current.0 {
            current.1.stop()
            active[id] = nil
        }
        failures = failures.filter { desired[$0.key] == $0.value.0 }
        for (id, key) in desired {
            if active[id] != nil { states[id] = .routed; continue }
            if let failed = failures[id] { states[id] = .failed(failed.1); continue }
            do {
                let handle = try SGAudioRoute.start(processes: key.processes.map { NSNumber(value: $0) },
                                                    device: key.output.device)
                active[id] = (key, handle)
                states[id] = .routed
            } catch {
                failures[id] = (key, error.localizedDescription)
                states[id] = .failed(error.localizedDescription)
            }
        }
        publish?(RoutingViewState(inventory: inventory, choices: choices, states: states))
    }
}

final class Model: ObservableObject {
    @Published var view = RoutingViewState()
    let router = Router()
    init() {
        router.publish = { [weak self] view in DispatchQueue.main.async { self?.view = view } }
        router.start()
    }
}
