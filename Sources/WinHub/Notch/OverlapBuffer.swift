/// Collects samples into fixed-size chunks with 50% overlap. The storage never
/// grows or reallocates, so the audio callback can feed it directly.
struct OverlapBuffer {
    private(set) var samples: [Float]
    private var filled = 0

    init(size: Int) {
        samples = [Float](repeating: 0, count: size)
    }

    /// True when `samples` holds a full chunk. Process it, then call `advance()`.
    mutating func append(_ sample: Float) -> Bool {
        samples[filled] = sample
        filled += 1
        return filled == samples.count
    }

    /// Keep the newer half as the start of the next chunk.
    mutating func advance() {
        let half = samples.count / 2
        for i in 0..<half { samples[i] = samples[i + half] }
        filled = half
    }
}
