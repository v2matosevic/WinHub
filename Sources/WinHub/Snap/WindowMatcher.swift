import CoreGraphics

/// Matches a captured window back to its accessibility window. There is no
/// public bridge between the two, so title comes first and position separates
/// windows that share a title.
enum WindowMatcher {
    struct Candidate {
        let title: String?
        let frame: CGRect?
        let isMinimized: Bool
    }

    /// `frame` is `.zero` for a minimized window, which was never captured.
    /// Without `allowGuess`, anything short of one clear match returns nil.
    static func index(title: String, frame: CGRect, in windows: [Candidate], allowGuess: Bool) -> Int? {
        let titled = title.isEmpty ? [] : windows.indices.filter { windows[$0].title == title }
        if titled.count == 1 { return titled[0] }

        let pool = titled.isEmpty ? Array(windows.indices) : titled
        let narrowed: [Int]
        if frame == .zero {
            narrowed = titled.filter { windows[$0].isMinimized }
        } else {
            narrowed = pool.filter { windows[$0].frame.map { isClose($0, frame) } ?? false }
        }
        if narrowed.count == 1 { return narrowed[0] }
        return allowGuess ? (narrowed.first ?? titled.first) : nil
    }

    private static func isClose(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 8 && abs(a.minY - b.minY) < 8 &&
            abs(a.width - b.width) < 8 && abs(a.height - b.height) < 8
    }
}
