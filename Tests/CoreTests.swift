import CoreGraphics
import Foundation

/// Plain checks for logic that can be tested without permissions or windows.
@main
struct CoreTests {
    static var failures = 0

    static func check(_ condition: Bool, _ name: String) {
        print("\(condition ? "PASS" : "FAIL"): \(name)")
        if !condition { failures += 1 }
    }

    static func main() {
        windowMatching()
        audioOverlap()
        switcherOrder()
        exit(failures == 0 ? 0 : 1)
    }

    static func windowMatching() {
        let left = CGRect(x: 0, y: 30, width: 700, height: 800)
        let right = CGRect(x: 720, y: 30, width: 700, height: 800)
        func window(_ title: String?, _ frame: CGRect?, minimized: Bool = false) -> WindowMatcher.Candidate {
            .init(title: title, frame: frame, isMinimized: minimized)
        }
        func match(_ title: String, _ frame: CGRect, _ windows: [WindowMatcher.Candidate], guess: Bool = false) -> Int? {
            WindowMatcher.index(title: title, frame: frame, in: windows, allowGuess: guess)
        }
        let twins = [window("Untitled", left), window("Untitled", right)]
        check(match("Untitled", right, twins) == 1, "Same title: position picks the right window")
        check(match("Untitled", CGRect(x: 300, y: 300, width: 50, height: 50), twins) == nil, "Same title, no position match: close does nothing")
        check(match("Untitled", CGRect(x: 300, y: 300, width: 50, height: 50), twins, guess: true) == 0, "Same title, no position match: raise may guess")
        check(match("Untitled", left, [window("Untitled", left), window("Untitled", left)]) == nil, "Identical windows: close does nothing")
        check(match("Notes", left, [window("Mail", left), window("Notes", right)]) == 1, "A unique title wins over position")
        check(match("Old title", right, [window("New title", right), window("Mail", left)]) == 0, "Renamed window is found by position")
        check(match("", right, twins) == 1, "Untitled capture is found by position")
        check(match("Untitled", .zero, [window("Untitled", left), window("Untitled", right, minimized: true)]) == 1, "Minimized thumbnail picks the minimized twin")
        check(match("Gone", .zero, twins) == nil, "Missing minimized window: close does nothing")
        check(match("Untitled", left, []) == nil, "No windows")
    }

    static func switcherOrder() {
        check(SwitcherOrder.next(from: 0, by: 1, count: 3) == 1, "First Tab picks the previous window")
        check(SwitcherOrder.next(from: 2, by: 1, count: 3) == 0, "Tab wraps at the end")
        check(SwitcherOrder.next(from: 0, by: -1, count: 3) == 2, "Shift-Tab wraps at the start")
        check(SwitcherOrder.next(from: 0, by: 1, count: 1) == 0 && SwitcherOrder.next(from: 0, by: 1, count: 0) == 0, "One or no windows")
        check((1...16).allSatisfy { ($0 + SwitcherOrder.columns(for: $0) - 1) / SwitcherOrder.columns(for: $0) <= 4 }, "The grid stays within four rows")
    }

    static func audioOverlap() {
        var buffer = OverlapBuffer(size: 1024)
        var chunks: [[Float]] = []
        for i in 0..<5000 where buffer.append(Float(i)) {
            chunks.append(buffer.samples)
            buffer.advance()
        }
        let expected = stride(from: 0, through: 5000 - 1024, by: 512).map { start in (start..<start + 1024).map(Float.init) }
        check(chunks == expected, "Audio chunks are complete, in order and overlap by half")
    }
}
