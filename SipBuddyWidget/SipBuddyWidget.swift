import SwiftUI
import WidgetKit

struct SipEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct SipProvider: TimelineProvider {
    func placeholder(in context: Context) -> SipEntry { SipEntry(date: Date(), snapshot: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (SipEntry) -> Void) {
        completion(SipEntry(date: Date(), snapshot: context.isPreview ? (WidgetShared.read() ?? .placeholder) : WidgetShared.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SipEntry>) -> Void) {
        let now = Date()
        let snap = WidgetShared.read()
        var entries = [SipEntry(date: now, snapshot: snap)]
        // At midnight the ring empties for the new day even if the app hasn't written yet.
        if let midnight = Calendar.current.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime) {
            entries.append(SipEntry(date: midnight, snapshot: snap))
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(30 * 60))))
    }
}

private let water = Color(red: 0.20, green: 0.58, blue: 0.96)

struct Ring: View {
    let progress: Double
    var body: some View {
        ZStack {
            Circle().stroke(water.opacity(0.18), lineWidth: 9)
            Circle().trim(from: 0, to: max(0.001, progress))
                .stroke(water, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: progress >= 1 ? "checkmark" : "drop.fill")
                .font(.system(size: 18, weight: .semibold)).foregroundStyle(water)
        }
    }
}

struct SipWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SipEntry
    /// Lets previews and the render check pick a size; WidgetKit sets the real one.
    var size: WidgetFamily?

    var body: some View {
        Group {
            if let s = entry.snapshot {
                if (size ?? family) == .systemSmall { small(s) } else { medium(s) }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "drop.fill").font(.title).foregroundStyle(water)
                    Text("Open SipBuddy once to show today's water here.")
                        .font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
                }
            }
        }
        .containerBackground(for: .widget) { Color(nsColor: .windowBackgroundColor) }
        .widgetURL(WidgetShared.openURL)
    }

    private func small(_ s: WidgetSnapshot) -> some View {
        VStack(spacing: 8) {
            Ring(progress: s.progress(at: entry.date)).frame(width: 64, height: 64)
            VStack(spacing: 1) {
                Text(s.amountText(at: entry.date)).font(.headline).monospacedDigit()
                Text("of \(s.goalText)").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func medium(_ s: WidgetSnapshot) -> some View {
        let current = s.isCurrent(at: entry.date)
        return HStack(spacing: 16) {
            Ring(progress: s.progress(at: entry.date)).frame(width: 78, height: 78)
            VStack(alignment: .leading, spacing: 6) {
                Text(s.amountText(at: entry.date)).font(.title3.bold()).monospacedDigit()
                Text("\(Int((s.progress(at: entry.date) * 100).rounded()))% of \(s.goalText)")
                    .font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Label("\(current ? s.glasses : 0)", systemImage: "cup.and.saucer.fill")
                    Label("\(s.streak) day\(s.streak == 1 ? "" : "s")", systemImage: "flame.fill")
                }
                .font(.caption2).foregroundStyle(.secondary)
                Link(destination: WidgetShared.logURL(ml: s.glassML)) {
                    Label("Log \(s.glassText)", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(water.opacity(0.18)))
                }
            }
            Spacer(minLength: 0)
        }
    }
}

@main
struct SipBuddyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SipBuddyToday", provider: SipProvider()) { SipWidgetView(entry: $0) }
            .configurationDisplayName("Today's water")
            .description("Your progress towards today's goal, with a button to log a glass.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
