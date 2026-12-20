import DeviceActivity
import SwiftUI

struct SuggestionReport: View {
    let onAdd: () -> Void
    @State private var dismissed: Set<Int> = []

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        if dismissed.count < 3,
           let start = calendar.date(byAdding: .day, value: -6, to: today),
           let end = calendar.date(byAdding: .day, value: 1, to: today) {
            let filter = DeviceActivityFilter(segment: .daily(during: DateInterval(start: start, end: end)))
            VStack(alignment: .leading, spacing: 2) {
                Text("Most used · Last 7 days").font(.subheadline.bold())
                // Screen Time only gives the host a rendered view, not the app token.
                // Keep dismissal local so a future app at this rank isn't hidden.
                ForEach(0..<3, id: \.self) { rank in
                    if !dismissed.contains(rank) {
                        HStack(spacing: 0) {
                            DeviceActivityReport(.init("PawsSuggestion\(rank)"), filter: filter)
                                .frame(height: 44)
                            Button(action: onAdd) {
                                Image(systemName: "plus.circle.fill").font(.title2).frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Choose apps for suggestion \(rank + 1)")
                            Button { dismissed.insert(rank) } label: {
                                Image(systemName: "xmark").frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Dismiss suggestion \(rank + 1)")
                        }
                    }
                }
                Text("Tap + to select one or more apps in Screen Time.").font(.caption)
            }
            .buttonStyle(.borderless)
        }
    }
}
