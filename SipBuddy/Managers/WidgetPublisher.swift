import Combine
import Foundation
import WidgetKit

/// Keeps the desktop widget's snapshot up to date and reloads the widget after every change.
final class WidgetPublisher {
    private var cancellables = Set<AnyCancellable>()
    private var last: WidgetSnapshot?

    static func makeSnapshot(entries: [WaterEntry], goalML: Int, glassML: Int, unit: VolumeUnit,
                             nextReminder: Date?, now: Date = Date(), calendar: Calendar = .current) -> WidgetSnapshot {
        let today = calendar.startOfDay(for: now)
        let todays = entries.filter { calendar.isDate($0.date, inSameDayAs: now) }
        let total = todays.reduce(0) { $0 + $1.hydrationML }
        let totals = StatisticsManager.dailyTotals(entries, calendar: calendar)
        return WidgetSnapshot(day: today, todayML: total, goalML: goalML, glasses: todays.count,
                              streak: StatisticsManager.streak(totals: totals, goal: goalML, today: now, calendar: calendar),
                              todayText: unit.format(total), goalText: unit.format(goalML), zeroText: unit.format(0),
                              glassML: glassML, glassText: unit.format(glassML), nextReminder: nextReminder, written: now)
    }

    func watch(hydration: HydrationManager, settings: SettingsManager, scheduler: ReminderScheduler) {
        guard WidgetShared.fileURL != nil else { return } // ad-hoc build: no shared App Group, so no widget
        hydration.$entries.map { _ in () }
            .merge(with: hydration.$today.map { _ in () },
                   settings.$dailyGoalML.map { _ in () },
                   settings.$defaultGlassML.map { _ in () },
                   settings.$unit.map { _ in () },
                   scheduler.$nextReminderDate.map { _ in () })
            .debounce(for: .milliseconds(400), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.publish(hydration: hydration, settings: settings, scheduler: scheduler) }
            .store(in: &cancellables)
    }

    private func publish(hydration: HydrationManager, settings: SettingsManager, scheduler: ReminderScheduler) {
        guard let url = WidgetShared.fileURL else { return }
        var snap = Self.makeSnapshot(entries: hydration.entries, goalML: settings.dailyGoalML, glassML: settings.defaultGlassML,
                                     unit: settings.unit, nextReminder: scheduler.nextReminderDate)
        snap.written = last?.written ?? snap.written
        guard snap != last else { return }
        snap.written = Date()
        do {
            try WidgetShared.write(snap, to: url)
            last = snap
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            NSLog("SipBuddy: couldn't update the widget: \(error.localizedDescription)")
        }
    }
}
