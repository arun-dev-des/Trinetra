import CoreImage
import Foundation

/// Everything the camera has seen, kept on the phone and searchable by any words.
///
/// Each view is two files in Documents/memory: <milliseconds>.jpg and <milliseconds>.vec (its Clip vectors).
/// A view replaces an older one only when every part of it still looks the same. If anything appeared
/// or disappeared, both stay: the old one may hold the last sighting of something.
actor SightMemory {
    struct View { let id: Int; let vectors: [Float]; var time: Date { Date(timeIntervalSince1970: Double(id) / 1000) } }
    struct Match { let id: Int; let time: Date; let score: Float; let region: CGRect; let looksLikeCard: Bool }
    enum Outcome { case new, replaced }

    static let keepDays = 7.0
    static let maxViews = 2000
    /// How alike (1 = identical) every region must be for a view to count as unchanged.
    private let sameView: Float

    let folder: URL
    private let clip: Clip
    private var views: [View] = []
    private var generic: [Float] = []
    private var cards: [[Float]] = [], ordinary: [[Float]] = []
    private let context = CIContext()

    init(clip: Clip, folder: URL, sameView: Float = 0.80) throws {
        self.sameView = sameView
        self.clip = clip
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = folder
        try? url.setResourceValues(values)
        let length = Clip.regions.count * Clip.size
        views = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "vec" }
            .compactMap { file in
                guard let id = Int(file.deletingPathExtension().lastPathComponent), let data = try? Data(contentsOf: file),
                      data.count == length * MemoryLayout<Float>.size else { return nil }
                return View(id: id, vectors: data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) })
            }
            .sorted { $0.id < $1.id }
    }

    var count: Int { views.count }
    var oldest: Date? { views.first?.time }

    var ids: Set<Int> { Set(views.map(\.id)) }
    static func id(at time: Date) -> Int { Int(time.timeIntervalSince1970 * 1000) }

    func embed(_ buffer: CVPixelBuffer) throws -> [Float] { try clip.embed(buffer) }

    /// `keeping`: views that must stay even if this one looks the same.
    func add(_ buffer: CVPixelBuffer, _ vectors: [Float], at time: Date, keeping: Set<Int> = []) throws -> Outcome {
        let unchanged = views.filter { !keeping.contains($0.id) && Self.likeness($0.vectors, vectors) >= sameView }
        let view = View(id: Self.id(at: time), vectors: vectors)

        let image = CIImage(cvPixelBuffer: buffer)
        let quality = [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.7]
        guard let jpeg = context.jpegRepresentation(of: image, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: quality) else { throw ClipError.badOutput }
        try jpeg.write(to: photo(view.id), options: .completeFileProtection)
        try vectors.withUnsafeBytes { Data($0) }.write(to: file(view.id), options: .completeFileProtection)
        views.append(view)

        remove(unchanged.map(\.id))
        let expired = views.filter { Date().timeIntervalSince($0.time) > Self.keepDays * 86400 }
        remove(expired.map(\.id))
        if views.count > Self.maxViews { remove(views.prefix(views.count - Self.maxViews).map(\.id)) }
        return unchanged.isEmpty ? .new : .replaced
    }

    /// The views that look most like `thing`, best first. It always finds something,
    /// even for a thing that was never there: a match is a suggestion, not proof.
    func search(_ thing: String, limit: Int = 6) throws -> [Match] {
        if generic.isEmpty {
            generic = Self.sum(try ["a photo of a room", "a photo of a wall", "a photo of a floor", "a blurry photo", "a photo"].map { try clip.embed(text: $0) })
                .map { $0 / 5 }
        }
        var query = Self.sum(try ["a photo of \(thing)", "a photo of \(thing) lying around in a room", "a close-up photo of \(thing)"].map { try clip.embed(text: $0) })
        if cards.isEmpty {
            ordinary = try PrivacyGuard.ordinary.map { try clip.embed(text: $0) }
            cards = try PrivacyGuard.cards.map { try clip.embed(text: $0) }
        }
        let length = Clip.dot(query, query).squareRoot()
        query = zip(query, generic).map { $0 / length - $1 }  // how much more than "just a room"

        let ranked = views.map { view in
            let scores = view.vectors.withUnsafeBufferPointer { v in
                Clip.regions.indices.map { Clip.dot(v.baseAddress! + $0 * Clip.size, query) }
            }
            let best = scores.indices.max { scores[$0] < scores[$1] }!
            return (view: view, score: scores[best], region: Clip.regions[best])
        }
        .sorted { $0.score > $1.score }
        .prefix(limit)
        return ranked.map { view, score, region in
            let likeCard = view.vectors.withUnsafeBufferPointer { v in
                Clip.regions.indices.map { tile in
                    let best = { (words: [[Float]]) in words.map { Clip.dot(v.baseAddress! + tile * Clip.size, $0) }.max()! }
                    return best(cards) - best(ordinary)
                }.max()!
            }
            return Match(id: view.id, time: view.time, score: score, region: region, looksLikeCard: likeCard >= PrivacyGuard.cardLimit)
        }
    }

    func forgetEverything() { remove(views.map(\.id)) }

    nonisolated func photo(_ id: Int) -> URL { folder.appending(path: "\(id).jpg") }
    private func file(_ id: Int) -> URL { folder.appending(path: "\(id).vec") }

    private func remove(_ ids: [Int]) {
        guard !ids.isEmpty else { return }
        for id in ids {
            try? FileManager.default.removeItem(at: photo(id))
            try? FileManager.default.removeItem(at: file(id))
        }
        let gone = Set(ids)
        views.removeAll { gone.contains($0.id) }
    }

    /// The least alike region decides: one changed corner makes it a different view.
    static func likeness(_ a: [Float], _ b: [Float]) -> Float {
        a.withUnsafeBufferPointer { a in
            b.withUnsafeBufferPointer { b in
                Clip.regions.indices.map { Clip.dot(a.baseAddress! + $0 * Clip.size, b.baseAddress! + $0 * Clip.size) }.min()!
            }
        }
    }

    private static func sum(_ vectors: [[Float]]) -> [Float] {
        vectors.dropFirst().reduce(vectors[0]) { zip($0, $1).map(+) }
    }
}
