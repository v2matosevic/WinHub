import AppKit
import Carbon.HIToolbox

/// Windows' Alt+Tab: hold ⌥ and press Tab to step through open windows, let go
/// to switch. Lists windows, where ⌘Tab lists apps.
final class WindowSwitcherModule: HubModule {
    let id = "window-switcher"
    let title = "Alt+Tab between windows"
    let summary = "Hold ⌥ and press Tab to step through every open window, then let go to switch. ⇧ goes back, Esc cancels."
    let requiredPermissions: [Permission] = [.accessibility, .screenRecording]
    private(set) var isRunning = false

    private var hotKeys: [HotKey] = []
    private let switcher = WindowSwitcher()

    func start() {
        guard !isRunning else { return }
        hotKeys = [
            HotKey(keyCode: kVK_Tab, modifiers: optionKey) { [weak self] in self?.switcher.step(1) },
            HotKey(keyCode: kVK_Tab, modifiers: optionKey | shiftKey) { [weak self] in self?.switcher.step(-1) },
        ].compactMap { $0 }
        isRunning = true
    }

    func stop() {
        guard isRunning else { return }
        hotKeys = []
        switcher.cancel()
        isRunning = false
    }
}

final class WindowSwitcher {
    private let panel = SnapAssistPanel()
    private let thumbnails = WindowThumbnailService()
    private var shots: [WindowShot] = []
    private var selected = 0
    private var releaseTimer: Timer?
    /// Only registered while switching, so these keys stay free otherwise.
    private var sessionKeys: [HotKey] = []
    private var session = 0

    init() {
        panel.onPick = { [weak self] shot in self?.finish(with: shot) }
        panel.onCancel = { [weak self] in self?.cancel() }
        panel.onHover = { [weak self] in self?.selected = $0 }
    }

    func step(_ delta: Int) {
        if releaseTimer == nil {
            shots = Self.openWindows()
            guard !shots.isEmpty else { return }
            selected = 0
            begin()
        }
        selected = SwitcherOrder.next(from: selected, by: delta, count: shots.count)
        panel.select(selected)
    }

    private func begin() {
        session += 1
        let current = session
        sessionKeys = [
            HotKey(keyCode: kVK_Escape, modifiers: optionKey) { [weak self] in self?.cancel() },
            HotKey(keyCode: kVK_RightArrow, modifiers: optionKey) { [weak self] in self?.step(1) },
            HotKey(keyCode: kVK_LeftArrow, modifiers: optionKey) { [weak self] in self?.step(-1) },
        ].compactMap { $0 }

        // Watch the key itself: no event can be missed, and it runs only while ⌥ is down.
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            guard let self, !NSEvent.modifierFlags.contains(.option) else { return }
            if self.shots.indices.contains(self.selected) { self.finish(with: self.shots[self.selected]) } else { self.cancel() }
        }
        RunLoop.main.add(timer, forMode: .common)
        releaseTimer = timer

        // A quick tap switches straight away, without flashing the panel.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, self.session == current, self.releaseTimer != nil else { return }
            self.showPanel()
            let ids = self.shots.map(\.windowID)
            Task { @MainActor in
                let images = await self.thumbnails.capture(windowIDs: ids)
                guard self.session == current, self.releaseTimer != nil else { return }
                self.panel.setImages(images)
            }
        }
    }

    private func showPanel() {
        let mouse = NSEvent.mouseLocation
        guard let visible = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame else { return }
        let columns = SwitcherOrder.columns(for: shots.count)
        let rows = (shots.count + columns - 1) / columns
        let size = CGSize(width: min(visible.width * 0.9, CGFloat(columns) * 240 + 96),
                          height: min(visible.height * 0.9, CGFloat(rows) * 190 + 96))
        panel.show(shots, zone: CGRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2,
                                       width: size.width, height: size.height),
                   columns: columns, takesKeyboard: false)
        panel.select(selected)
    }

    func cancel() {
        session += 1
        releaseTimer?.invalidate()
        releaseTimer = nil
        sessionKeys = []
        panel.dismiss()
    }

    private func finish(with shot: WindowShot) {
        cancel()
        NSRunningApplication(processIdentifier: shot.ownerPID)?.activate()
        guard let window = WindowAX.match(title: shot.title, frame: shot.frame, pid: shot.ownerPID, allowGuess: true) else { return }
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(shot.ownerPID), kAXFocusedWindowAttribute as CFString, window)
    }

    /// Windows on this Space, most recently used first, with app icons standing in
    /// until thumbnails arrive.
    private static func openWindows() -> [WindowShot] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let own = ProcessInfo.processInfo.processIdentifier
        var icons: [pid_t: CGImage] = [:]
        let shots: [WindowShot] = list.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  let number = info[kCGWindowNumber as String] as? CGWindowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != own,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds), frame.width > 100, frame.height > 60,
                  let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
                  let icon = icons[pid] ?? app.icon?.cgImageRep() else { return nil }
            icons[pid] = icon
            return WindowShot(windowID: number, ownerPID: pid, title: info[kCGWindowName as String] as? String ?? "",
                              frame: frame, image: icon)
        }
        return Array(shots.prefix(16))
    }
}
