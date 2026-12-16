import XCTest
@testable import SipBuddy

/// The desktop widget's data: what the app writes and how the widget reads it.
final class WidgetSnapshotTests: XCTestCase {
    private let cal = Calendar.current

    private func at(_ dayOffset: Int, _ hour: Int) -> Date {
        cal.date(byAdding: .day, value: dayOffset, to: cal.date(bySettingHour: hour, minute: 0, second: 0, of: Date())!)!
    }

    func testSnapshotCountsTodayStreakAndUnits() {
        let entries = [
            WaterEntry(amountML: 2000, date: at(-2, 10)),
            WaterEntry(amountML: 2000, date: at(-1, 10)),
            WaterEntry(amountML: 500, date: at(0, 9)),
            WaterEntry(amountML: 500, date: at(0, 11), drink: .coffee),
        ]
        let snap = WidgetPublisher.makeSnapshot(entries: entries, goalML: 2000, glassML: 250, unit: .milliliters,
                                                nextReminder: nil, now: at(0, 12))
        XCTAssertEqual(snap.todayML, 500 + DrinkType.coffee.hydrationML(for: 500))
        XCTAssertEqual(snap.glasses, 2)
        XCTAssertEqual(snap.streak, 2, "yesterday and the day before met the goal; unfinished today doesn't break it")
        XCTAssertEqual(snap.goalText, VolumeUnit.milliliters.format(2000))
        XCTAssertEqual(snap.progress(at: at(0, 12)), Double(snap.todayML) / 2000, accuracy: 0.0001)
    }

    func testOldSnapshotShowsAnEmptyRingOnANewDay() {
        let snap = WidgetPublisher.makeSnapshot(entries: [WaterEntry(amountML: 1500, date: at(0, 9))], goalML: 2000,
                                                glassML: 250, unit: .liters, nextReminder: nil, now: at(0, 10))
        XCTAssertEqual(snap.amountText(at: at(0, 20)), snap.todayText)
        XCTAssertEqual(snap.progress(at: at(1, 8)), 0)
        XCTAssertEqual(snap.amountText(at: at(1, 8)), VolumeUnit.liters.format(0))
    }

    func testSnapshotRoundTripsThroughTheSharedFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("widget-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var snap = WidgetSnapshot.placeholder
        snap.nextReminder = at(0, 15)
        try WidgetShared.write(snap, to: url)
        let read = try XCTUnwrap(WidgetShared.read(from: url))
        XCTAssertEqual(read.todayML, snap.todayML)
        XCTAssertEqual(read.nextReminder?.timeIntervalSince1970 ?? 0, snap.nextReminder!.timeIntervalSince1970, accuracy: 1)
    }

    func testWidgetLinks() {
        XCTAssertEqual(WidgetShared.command(for: WidgetShared.logURL(ml: 250)), .log(250))
        XCTAssertEqual(WidgetShared.command(for: WidgetShared.openURL), .open)
        XCTAssertNil(WidgetShared.command(for: URL(string: "sipbuddy://log?ml=0")!))
        XCTAssertNil(WidgetShared.command(for: URL(string: "sipbuddy://log?ml=99999")!))
        XCTAssertNil(WidgetShared.command(for: URL(string: "https://example.com/log?ml=250")!))
    }
}
