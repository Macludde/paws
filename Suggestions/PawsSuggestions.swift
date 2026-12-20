import DeviceActivity
import FamilyControls
import ManagedSettings
import SwiftUI

@main
struct PawsSuggestions: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        MostUsed(rank: 0)
        MostUsed(rank: 1)
        MostUsed(rank: 2)
    }
}

private struct Row: Identifiable {
    let id: ApplicationToken
    let seconds: TimeInterval
}

// Screen Time data stays in the report sandbox. Only the user's picker
// selections can become rules in the main app.
private struct MostUsed: DeviceActivityReportScene {
    let rank: Int
    var context: DeviceActivityReport.Context { .init("PawsSuggestion\(rank)") }
    let content: ([Row]) -> Suggestions = { Suggestions(rows: $0) }

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> [Row] {
        var totals: [ApplicationToken: TimeInterval] = [:]
        for await device in data {
            for await segment in device.activitySegments {
                for await category in segment.categories {
                    for await activity in category.applications {
                        guard let token = activity.application.token, activity.totalActivityDuration > 0 else { continue }
                        totals[token, default: 0] += activity.totalActivityDuration
                    }
                }
            }
        }
        return totals.sorted { $0.value > $1.value }.dropFirst(rank).prefix(1).map { Row(id: $0.key, seconds: $0.value) }
    }
}

private struct Suggestions: View {
    let rows: [Row]

    var body: some View {
        VStack(spacing: 8) {
            if rows.isEmpty { Text("No usage yet").foregroundStyle(.secondary) }
            ForEach(rows) { row in
                HStack {
                    Label(row.id).lineLimit(1)
                    Spacer()
                    Text(Duration.seconds(row.seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                }
            }
        }
        .font(.subheadline)
    }
}
