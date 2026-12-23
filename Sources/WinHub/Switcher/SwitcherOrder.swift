/// Index and grid math for the window switcher.
enum SwitcherOrder {
    /// Steps wrap around at both ends.
    static func next(from index: Int, by delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((index + delta) % count + count) % count
    }

    static func columns(for count: Int) -> Int {
        switch count {
        case ...4: return max(1, count)
        case 5...6: return 3
        case 7...12: return 4
        default: return 5
        }
    }
}
