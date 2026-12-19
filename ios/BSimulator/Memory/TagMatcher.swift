import Foundation

/// Compares a camera frame with the photos of each B Tag. Takes well under a millisecond once Clip has seen the frame.
///
/// Clip vectors of any two household photos are fairly alike, so the average photo is subtracted first
/// (Models/clip-average.bin). What is left says how much a part of the frame looks like this very thing.
struct TagMatcher {
    /// At or above: clearly the thing. Tested on frames from another day, nothing wrong scored this high.
    static let sure: Float = 0.55
    /// At or above: maybe. Saved, and checked by Moondream after the recording. Below: not it.
    static let maybe: Float = 0.42

    struct Hit { let tag: UUID; let score: Float; let region: Int; var sure: Bool { score >= TagMatcher.sure } }

    private let average: [Float]
    private let tags: [(id: UUID, photos: [[Float]])]

    static let average: [Float]? = {
        guard let url = Bundle.main.url(forResource: "clip-average", withExtension: "bin"), let data = try? Data(contentsOf: url),
              data.count == Clip.size * MemoryLayout<Float>.size else { return nil }
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }()

    init(average: [Float], tags: [(id: UUID, photos: [[Float]])]) {
        self.average = average
        self.tags = tags.map { ($0.id, $0.photos.map { Self.centred($0[...], average) }) }
    }

    /// `frame` is one vector per Clip region, joined end to end. Best match first.
    func hits(in frame: [Float]) -> [Hit] {
        let regions = Clip.regions.indices.map { Self.centred(frame[($0 * Clip.size)..<(($0 + 1) * Clip.size)], average) }
        return tags.compactMap { tag in
            var best = Hit(tag: tag.id, score: -1, region: 0)
            for (i, region) in regions.enumerated() {
                for photo in tag.photos {
                    let score = Clip.dot(region, photo)
                    if score > best.score { best = Hit(tag: tag.id, score: score, region: i) }
                }
            }
            return best.score >= Self.maybe ? best : nil
        }
        .sorted { $0.score > $1.score }
    }

    private static func centred(_ vector: ArraySlice<Float>, _ average: [Float]) -> [Float] {
        let moved = zip(vector, average).map { $0 - $1 }
        let length = max(Clip.dot(moved, moved).squareRoot(), 1e-6)
        return moved.map { $0 / length }
    }
}
