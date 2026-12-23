import AppKit
import SwiftUI

/// Per-window state for the notch UI: closed/open, hover, the active tab, and
/// the geometry the hosting panel needs for hit-testing.
@MainActor
final class NotchViewModel: ObservableObject {
    enum NotchState { case closed, open }
    enum Tab { case home, shelf }

    @Published private(set) var state: NotchState = .closed
    @Published var tab: Tab = .home
    @Published var isHovering = false
    /// While true (drag hovering the shelf, share sheet up) auto-close is refused.
    @Published var holdOpen = false
    /// True while an external drag is over the island (drives the drop glow).
    @Published var isDropTargeted = false

    let closedSize: CGSize
    let media: MediaWatcher
    let shelf: ShelfStore
    let captures: CaptureStore
    let audioLevels: SystemAudioLevels

    static let openSpring = Animation.spring(response: 0.42, dampingFraction: 0.8)
    static let closeSpring = Animation.spring(response: 0.45, dampingFraction: 1.0)

    init(closedSize: CGSize, media: MediaWatcher, shelf: ShelfStore,
         captures: CaptureStore, audioLevels: SystemAudioLevels) {
        self.closedSize = closedSize
        self.media = media
        self.shelf = shelf
        self.captures = captures
        self.audioLevels = audioLevels
    }

    func open(tab: Tab? = nil) {
        if let tab { self.tab = tab }
        guard state == .closed else { return }
        if showsCaptures { captures.refresh() }
        withAnimation(Self.openSpring) { state = .open }
    }

    func close() {
        guard state == .open, !holdOpen, !shelf.isSharing else { return }
        withAnimation(Self.closeSpring) { state = .closed }
    }

    /// Close at once, for an action that needs the screen clear.
    func closeNow() {
        holdOpen = false
        isHovering = false
        close()
    }

    var showsCaptures: Bool { NotchSettings.capturesEnabled }

    var showsRecording: Bool { showsCaptures && captures.recordingSince != nil }

    var showsActivity: Bool {
        NotchSettings.liveActivity && media.isAvailable && media.hasActivity
    }

    /// Closed pill width: the cutout plus the top-corner flares, widened with
    /// two thumbnail "wings" while the music live activity is showing.
    /// Each wing = outer margin (14, measured from the frame so it clears the
    /// shape's corner curves) + content + gap to the cutout (6).
    var closedContentWidth: CGFloat {
        // Room for "12:34" beside the cutout.
        if showsRecording { return closedSize.width + 2 * 58 }
        guard showsActivity else { return closedSize.width + 12 }
        return closedSize.width + 2 * (max(0, closedSize.height - 12) + 20)
    }

    /// Hit-test region in the panel content view's bottom-left-origin coords.
    /// Everything outside falls through to the menu bar below.
    var interactiveRect: CGRect {
        let w = NotchGeometry.windowSize.width
        let h = NotchGeometry.windowSize.height
        switch state {
        case .open:
            return CGRect(x: 0, y: h - NotchGeometry.openSize.height,
                          width: w, height: NotchGeometry.openSize.height)
        case .closed:
            let cw = closedContentWidth + 8
            return CGRect(x: (w - cw) / 2, y: h - closedSize.height - 2,
                          width: cw, height: closedSize.height + 2)
        }
    }
}
