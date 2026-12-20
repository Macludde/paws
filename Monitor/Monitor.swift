import DeviceActivity
import OSLog

final class Monitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        reconcile()
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        reconcile()
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        if activity == .daily { reconcile(event) }
    }

    private func reconcile(_ event: DeviceActivityEvent.Name? = nil) {
        do {
            _ = try PawsState.change { state, now in
                // "<generation>:<cumulative minutes>:<a|g>:<app rule or group id>"; see PawsState.monitor.
                guard let parts = event?.rawValue.split(separator: ":"), parts.count == 4,
                      parts[0] == state.generation.uuidString, let minutes = Int(parts[1]),
                      let id = UUID(uuidString: String(parts[3])) else { return }
                switch parts[2] {
                case "a": state.pasture.record(app: id, minutes: minutes, at: now)
                case "g": state.pasture.record(group: id, minutes: minutes, at: now)
                default: break
                }
            }
        } catch {
            Logger().error("Could not refresh Paws restrictions: \(error.localizedDescription)")
        }
    }
}
