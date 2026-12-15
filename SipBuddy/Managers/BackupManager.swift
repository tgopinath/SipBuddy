import AppKit
import Combine

/// JSON backups of the whole log. A backup file can be restored on any Mac running
/// SipBuddy. Nothing is uploaded anywhere: the file goes wherever you save it.
enum Backup {
    struct File: Codable {
        var app = "SipBuddy"
        var format = 1
        var exportedAt: Date
        var entries: [WaterEntry]
    }

    enum Failure: LocalizedError {
        case notABackup
        var errorDescription: String? { "That file isn't a SipBuddy backup." }
    }

    static let syncFileName = "SipBuddy Backup.json"

    private static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    static func encode(_ entries: [WaterEntry], now: Date = Date()) throws -> Data {
        try encoder.encode(File(exportedAt: now, entries: entries.sorted { $0.date < $1.date }))
    }

    /// Reads a backup file, or a bare `entries.json` from the app's own folder.
    static func decode(_ data: Data) throws -> [WaterEntry] {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        if let file = try? d.decode(File.self, from: data), file.app == "SipBuddy" { return file.entries }
        if let entries = try? d.decode([WaterEntry].self, from: data) { return entries }
        throw Failure.notABackup
    }

    /// Adds entries that aren't already in the log. Entries are matched by id, and
    /// also by time and amount, so restoring the same backup twice adds nothing.
    static func merge(_ current: [WaterEntry], with incoming: [WaterEntry]) -> (entries: [WaterEntry], added: Int) {
        var ids = Set(current.map(\.id))
        var keys = Set(current.map(key))
        var result = current
        var added = 0
        for e in incoming where !ids.contains(e.id) && !keys.contains(key(e)) {
            result.append(e)
            ids.insert(e.id)
            keys.insert(key(e))
            added += 1
        }
        return (result.sorted { $0.date < $1.date }, added)
    }

    private static func key(_ e: WaterEntry) -> String {
        "\(Int(e.date.timeIntervalSince1970))-\(e.amountML)-\(e.drink.rawValue)"
    }
}

/// An optional folder (for example in iCloud Drive) that always holds an up-to-date
/// backup. The folder is remembered with a security-scoped bookmark, so the sandbox
/// lets SipBuddy write there after a restart.
final class SyncFolderManager: ObservableObject {
    @Published private(set) var folderName: String?
    @Published private(set) var lastWrite: Date?
    @Published private(set) var errorMessage: String?

    private let defaults: UserDefaults
    private let bookmarkKey = "syncFolderBookmark"
    private var cancellable: AnyCancellable?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let url = resolve() { folderName = Self.displayName(url) }
    }

    var isOn: Bool { defaults.data(forKey: bookmarkKey) != nil }

    /// Writes a backup to the folder a few seconds after the log changes.
    func watch(_ hydration: HydrationManager) {
        cancellable = hydration.$entries
            .dropFirst()
            .debounce(for: .seconds(3), scheduler: RunLoop.main)
            .sink { [weak self] entries in self?.write(entries) }
    }

    func choose(current entries: [WaterEntry]) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Use This Folder"
        panel.message = "Pick a folder for SipBuddy's backup, for example one in iCloud Drive."
        let iCloud = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        if FileManager.default.fileExists(atPath: iCloud.path) { panel.directoryURL = iCloud }
        NSApp.activate()
        panel.begin { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            do {
                let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
                self.defaults.set(data, forKey: self.bookmarkKey)
                self.folderName = Self.displayName(url)
                self.errorMessage = nil
                self.write(entries)
            } catch {
                self.errorMessage = "Couldn't remember that folder: \(error.localizedDescription)"
            }
        }
    }

    func turnOff() {
        defaults.removeObject(forKey: bookmarkKey)
        folderName = nil
        lastWrite = nil
        errorMessage = nil
    }

    func write(_ entries: [WaterEntry]) {
        guard isOn else { return }
        guard let folder = resolve() else {
            errorMessage = "Can't reach the backup folder. Choose it again."
            return
        }
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        do {
            try Self.writeBackup(entries, to: folder)
            lastWrite = Date()
            errorMessage = nil
        } catch {
            errorMessage = "Backup to folder failed: \(error.localizedDescription)"
        }
    }

    /// The entries in the folder's backup, if there is one.
    func readBackup() throws -> [WaterEntry]? {
        guard let folder = resolve() else { return nil }
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        let file = folder.appendingPathComponent(Backup.syncFileName)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try Backup.decode(Data(contentsOf: file))
    }

    static func writeBackup(_ entries: [WaterEntry], to folder: URL) throws {
        try Backup.encode(entries).write(to: folder.appendingPathComponent(Backup.syncFileName), options: [.atomic])
    }

    private func resolve() -> URL? {
        guard let data = defaults.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
            defaults.set(fresh, forKey: bookmarkKey)
        }
        return url
    }

    private static func displayName(_ url: URL) -> String {
        url.path.contains("com~apple~CloudDocs") ? "iCloud Drive › \(url.lastPathComponent)" : url.lastPathComponent
    }
}
