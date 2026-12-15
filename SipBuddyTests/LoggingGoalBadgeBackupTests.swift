import XCTest
@testable import SipBuddy

/// Manual logging, drink types, the goal calculator, badges, the plant and backups.
/// Everything runs against throwaway folders and UserDefaults suites.
final class LoggingGoalBadgeBackupTests: XCTestCase {
    private var dir: URL!
    private var suiteName: String!
    private var settings: SettingsManager!
    private let cal = Calendar.current

    override func setUp() {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        suiteName = "test-\(UUID().uuidString)"
        settings = SettingsManager(defaults: UserDefaults(suiteName: suiteName)!)
        settings.soundEnabled = false
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: dir)
    }

    private func day(_ offset: Int, hour: Int = 10) -> Date {
        cal.date(byAdding: .day, value: offset, to: cal.date(bySettingHour: hour, minute: 0, second: 0, of: Date())!)!
    }

    // MARK: Drinks

    func testDrinkTypesCountTowardsGoalByFactor() {
        let h = HydrationManager(settings: settings, persistence: PersistenceManager(directory: dir))
        h.add(250)                    // water 100%
        h.add(200, drink: .tea)       // 90% → 180
        h.add(100, drink: .juice)     // 85% → 85
        XCTAssertEqual(h.todayTotal, 515)
        XCTAssertEqual(h.todayEntries.map(\.amountML).reduce(0, +), 550)
        XCTAssertEqual(DrinkType.water.hydrationFactor, 1)
        XCTAssertEqual(DrinkType.coffee.hydrationFactor, 0.9, accuracy: 0.001)

        let reloaded = HydrationManager(settings: settings, persistence: PersistenceManager(directory: dir))
        XCTAssertEqual(reloaded.todayEntries.map(\.drink), [.water, .tea, .juice])
    }

    func testOldFilesWithoutDrinkStillLoad() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let json = #"[{"amountML":300,"date":"2026-01-02T10:00:00Z","id":"6F9619FF-8B86-D011-B42D-00C04FC964FF"}]"#
        try json.data(using: .utf8)!.write(to: dir.appendingPathComponent("entries.json"))
        let entries = PersistenceManager(directory: dir).loadEntries()
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].drink, .water)
        XCTAssertEqual(entries[0].hydrationML, 300)
    }

    // MARK: Goal calculator

    func testGoalCalculator() {
        XCTAssertEqual(GoalCalculator.goal(weightKg: 70, activity: .low, hotWeather: false), 2300)      // 2310 → 2300
        XCTAssertEqual(GoalCalculator.goal(weightKg: 70, activity: .moderate, hotWeather: true), 3300)  // 2310 + 500 + 500
        XCTAssertEqual(GoalCalculator.goal(weightKg: 20, activity: .low, hotWeather: false), 1000)      // clamped
        XCTAssertEqual(GoalCalculator.goal(weightKg: 200, activity: .veryActive, hotWeather: true), 6000)
        XCTAssertEqual(GoalCalculator.pounds(fromKg: 70), 154)
    }

    func testCalculatedGoalFollowsSettings() {
        settings.dailyGoalML = 2000
        settings.weightKg = 80
        XCTAssertEqual(settings.dailyGoalML, 2000, "manual goal untouched while the calculator is off")
        settings.activity = .low
        settings.useCalculatedGoal = true
        XCTAssertEqual(settings.dailyGoalML, 2650)   // 2640 → 2650
        settings.hotWeather = true
        XCTAssertEqual(settings.dailyGoalML, 3150)
    }

    // MARK: Badges and plant

    func testBadgesAndLongestStreak() {
        settings.dailyGoalML = 2000
        XCTAssertTrue(Achievements.earnedIDs([], goal: 2000).isEmpty)
        var entries = (-9 ... -3).map { WaterEntry(amountML: 2000, date: day($0)) }   // 7 goal days in a row
        entries.append(WaterEntry(amountML: 3000, date: day(-1, hour: 7), drink: .tea)) // 2700 hydration, before 8 am
        let earned = Achievements.earnedIDs(entries, goal: 2000)
        XCTAssertEqual(StatisticsManager.longestStreak(totals: StatisticsManager.dailyTotals(entries), goal: 2000), 7)
        for id in ["firstSip", "firstGoal", "streak3", "streak7", "litres10", "earlyBird"] {
            XCTAssertTrue(earned.contains(id), id)
        }
        XCTAssertFalse(earned.contains("streak30"))
        XCTAssertFalse(earned.contains("overachiever"))   // 2700 / 2000 = 135%
        XCTAssertFalse(earned.contains("variety"))
        let streak30 = Achievements.evaluate(entries, goal: 2000).first { $0.id == "streak30" }!
        XCTAssertEqual(streak30.progress, 7.0 / 30, accuracy: 0.001)
    }

    func testNewBadgeAnnouncedOnAdd() {
        let h = HydrationManager(settings: settings, persistence: PersistenceManager(directory: dir))
        h.add(250)
        XCTAssertTrue(h.toast?.text.contains("First sip") == true, h.toast?.text ?? "no toast")
        h.add(250)
        XCTAssertFalse(h.toast?.text.contains("badge") == true)
    }

    func testPlantStages() {
        XCTAssertEqual(PlantStage(progress: 0), .seed)
        XCTAssertEqual(PlantStage(progress: 0.1), .sprout)
        XCTAssertEqual(PlantStage(progress: 0.3), .seedling)
        XCTAssertEqual(PlantStage(progress: 0.6), .growing)
        XCTAssertEqual(PlantStage(progress: 0.9), .budding)
        XCTAssertEqual(PlantStage(progress: 1.4), .blooming)
    }

    // MARK: Backup

    func testBackupRoundTripMergeAndReplace() throws {
        let h = HydrationManager(settings: settings, persistence: PersistenceManager(directory: dir))
        h.add(250, at: day(-1))
        h.add(300, drink: .coffee, at: day(0, hour: 9))
        let data = try Backup.encode(h.entries)
        let decoded = try Backup.decode(data)
        XCTAssertEqual(decoded, h.entries)

        // Restoring the same backup adds nothing.
        XCTAssertEqual(h.restore(decoded, replace: false), 0)
        XCTAssertEqual(h.entries.count, 2)

        // A backup from elsewhere with one new entry merges just that one.
        let other = decoded + [WaterEntry(amountML: 500, date: day(-2))]
        XCTAssertEqual(h.restore(other, replace: false), 1)
        XCTAssertEqual(h.entries.count, 3)

        // Replace swaps the log and keeps a safety copy.
        h.restore([WaterEntry(amountML: 100, date: day(-5))], replace: true)
        XCTAssertEqual(h.entries.count, 1)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertTrue(files.contains { $0.hasPrefix("entries-before-restore-") })

        // A bare entries.json is accepted; anything else is refused.
        let bare = try Data(contentsOf: dir.appendingPathComponent("entries.json"))
        XCTAssertEqual(try Backup.decode(bare).count, 1)
        XCTAssertThrowsError(try Backup.decode(Data(#"{"hello":"world"}"#.utf8)))
    }

    func testSyncFolderWrite() throws {
        let folder = dir.appendingPathComponent("iCloud-ish", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let entries = [WaterEntry(amountML: 250, date: day(0), drink: .milk)]
        try SyncFolderManager.writeBackup(entries, to: folder)
        let back = try Backup.decode(Data(contentsOf: folder.appendingPathComponent(Backup.syncFileName)))
        XCTAssertEqual(back, entries)
    }
}
