import DeviceActivity
import SwiftUI

/// The host receives a rendered report, not selectable app tokens.
struct SuggestionReport: View {
    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        if let start = calendar.date(byAdding: .day, value: -6, to: today),
           let end = calendar.date(byAdding: .day, value: 1, to: today) {
            let filter = DeviceActivityFilter(segment: .daily(during: DateInterval(start: start, end: end)))
            VStack(alignment: .leading, spacing: 8) {
                Text("Most used · Last 7 days").font(.subheadline.bold())
                DeviceActivityReport(.init("PawsMostUsed"), filter: filter)
                    .frame(height: 132)
            }
        }
    }
}
