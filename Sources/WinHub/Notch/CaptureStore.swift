import AppKit

/// WinHub's link to Snipper and Notepad Air: recent captures from Snipper's
/// folder, whether it's recording, and commands sent to either app.
@MainActor
final class CaptureStore: ObservableObject {
    struct Item: Identifiable, Equatable {
        let url: URL
        let modified: Date
        var isRecording: Bool { url.pathExtension.lowercased() == "mov" }
        var id: String { "\(url.path)#\(modified.timeIntervalSinceReferenceDate)" }
    }

    enum Command: String { case capture, record, text, history }

    @Published private(set) var items: [Item] = []
    /// When the running Snipper recording began.
    @Published private(set) var recordingSince: Date?
    @Published private(set) var hasSnipper = false
    @Published private(set) var hasNotepad = false

    private static let snipperID = "com.version2.snipper"
    private static let notepadID = "com.version2.notepadair"
    private static let recordingState = Notification.Name("com.version2.snipper.recordingState")
    private static let recordingStateRequest = Notification.Name("com.version2.snipper.recordingStateRequest")

    private let folder: URL
    private var watcher: DispatchSourceFileSystemObject?
    private var observers: [(NotificationCenter, Any)] = []

    init(folder: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures/Snipper")) {
        self.folder = folder
    }

    func start() {
        let center = DistributedNotificationCenter.default()
        observers.append((center, center.addObserver(forName: Self.recordingState, object: nil, queue: .main) { [weak self] note in
            let start = (note.object as? String).flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
            MainActor.assumeIsolated { self?.recordingSince = start }
        }))
        // If Snipper dies mid-recording nobody announces the end.
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append((workspace, workspace.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.bundleIdentifier == Self.snipperID else { return }
            MainActor.assumeIsolated { self?.recordingSince = nil }
        }))
        center.postNotificationName(Self.recordingStateRequest, object: nil, userInfo: nil, deliverImmediately: true)
        refresh()
    }

    func stop() {
        observers.forEach { $0.0.removeObserver($0.1) }
        observers = []
        watcher?.cancel()
        watcher = nil
        recordingSince = nil
    }

    /// Cheap enough to run every time the notch opens.
    func refresh() {
        let workspace = NSWorkspace.shared
        hasSnipper = workspace.urlForApplication(withBundleIdentifier: Self.snipperID) != nil
        hasNotepad = workspace.urlForApplication(withBundleIdentifier: Self.notepadID) != nil
        reload()
        watch()
    }

    private func reload() {
        let fresh = Self.recent(in: folder)
        if fresh != items { items = fresh }
    }

    nonisolated static func recent(in folder: URL, limit: Int = 12) -> [Item] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles)) ?? []
        // The names carry the capture time, so sorting on them is sorting by time.
        func stamp(_ url: URL) -> Substring { url.lastPathComponent.drop { $0 != " " } }
        return files.filter {
            ($0.lastPathComponent.hasPrefix("Snip ") && $0.pathExtension == "png")
                || ($0.lastPathComponent.hasPrefix("Recording ") && $0.pathExtension == "mov")
        }
        .sorted { stamp($0) > stamp($1) }
        .prefix(limit)
        .map { Item(url: $0, modified: (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) }
    }

    private func watch() {
        guard watcher == nil else { return }
        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: .main)
        source.setEventHandler { [weak self, weak source] in
            MainActor.assumeIsolated {
                guard let self, let source else { return }
                // The folder itself went away: watch again once it's back.
                if !source.data.intersection([.delete, .rename]).isEmpty {
                    self.watcher?.cancel()
                    self.watcher = nil
                }
                self.reload()
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        watcher = source
    }

    // MARK: - Commands

    func run(_ command: Command) {
        send("snipper://\(command.rawValue)", to: Self.snipperID, activates: command == .history)
    }

    func newNote() { send("notepadair://new", to: Self.notepadID, activates: true) }

    func edit(_ item: Item) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.snipperID) else { return }
        NSWorkspace.shared.open([item.url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    func copy(_ item: Item) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if !item.isRecording, let data = try? Data(contentsOf: item.url) {
            pasteboard.setData(data, forType: .png)
        } else {
            pasteboard.writeObjects([item.url as NSURL])
        }
    }

    private func send(_ command: String, to bundleID: String, activates: Bool) {
        guard let url = URL(string: command),
              let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        // A capture must leave the app being captured in front.
        configuration.activates = activates
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: configuration)
    }
}
