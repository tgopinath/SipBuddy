import Foundation

/// What the desktop widget shows. The app writes it to the shared App Group folder after every change;
/// the widget only reads it. Kept tiny and free of app types so both targets can compile it.
struct WidgetSnapshot: Codable, Equatable {
    /// Start of the day the totals belong to.
    var day: Date
    var todayML: Int
    var goalML: Int
    var glasses: Int
    var streak: Int
    /// Unit symbol and pre-formatted strings, so the widget matches the app's unit setting.
    var todayText: String
    var goalText: String
    /// Nothing logged yet, in the same unit ("0 ml").
    var zeroText: String
    var glassML: Int
    var glassText: String
    var nextReminder: Date?
    var written: Date

    /// Progress for the given moment. A snapshot from an earlier day means nothing was logged yet today.
    func progress(at now: Date = Date(), calendar: Calendar = .current) -> Double {
        guard goalML > 0, isCurrent(at: now, calendar: calendar) else { return 0 }
        return min(1, Double(todayML) / Double(goalML))
    }

    func isCurrent(at now: Date = Date(), calendar: Calendar = .current) -> Bool {
        calendar.isDate(day, inSameDayAs: now)
    }

    /// Today's amount as text, or zero when the snapshot is from an earlier day.
    func amountText(at now: Date = Date(), calendar: Calendar = .current) -> String {
        isCurrent(at: now, calendar: calendar) ? todayText : zeroText
    }

    static let placeholder = WidgetSnapshot(day: Date(), todayML: 1250, goalML: 2000, glasses: 5, streak: 3,
                                            todayText: "1,250 ml", goalText: "2,000 ml", zeroText: "0 ml", glassML: 250, glassText: "250 ml",
                                            nextReminder: nil, written: Date())
}

enum WidgetShared {
    /// "<TEAMID>.com.gopinath.SipBuddy", set in Info.plist from the signing team.
    static var groupID: String? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String else { return nil }
        // Only a team-prefixed group works without a provisioning profile; an ad-hoc build has none,
        // so it skips the widget file rather than trigger a macOS privacy prompt.
        let prefix = id.split(separator: ".").first.map(String.init) ?? ""
        return prefix.count == 10 && prefix.allSatisfy({ $0.isUppercase || $0.isNumber }) ? id : nil
    }

    static var fileURL: URL? {
        guard let groupID,
              let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else { return nil }
        return dir.appendingPathComponent("widget.json")
    }

    static func read(from url: URL? = fileURL) -> WidgetSnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return try? d.decode(WidgetSnapshot.self, from: data)
    }

    static func write(_ snapshot: WidgetSnapshot, to url: URL) throws {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        try e.encode(snapshot).write(to: url, options: .atomic)
    }

    /// sipbuddy://log?ml=250 logs a drink of water; sipbuddy://open opens the popover.
    static func logURL(ml: Int) -> URL { URL(string: "sipbuddy://log?ml=\(ml)")! }
    static let openURL = URL(string: "sipbuddy://open")!

    enum Command: Equatable { case log(Int), open }

    static func command(for url: URL) -> Command? {
        guard url.scheme == "sipbuddy" else { return nil }
        switch url.host {
        case "log":
            let ml = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
                .first(where: { $0.name == "ml" })?.value.flatMap(Int.init) ?? 0
            return (1...2000).contains(ml) ? .log(ml) : nil
        case "open": return .open
        default: return nil
        }
    }
}
