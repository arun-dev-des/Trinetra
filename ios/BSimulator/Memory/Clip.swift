import Accelerate
import CoreImage
import CoreML

/// MobileCLIP2-S0 (Apple), on the phone: turns pictures and words into vectors that can be compared.
/// Every vector has length 1, so a dot product says how well a picture matches some words.
/// Models/ClipImage, Models/ClipText and Models/clip-merges.txt (the text tokenizer's table).
final class Clip: @unchecked Sendable {
    static let size = 512

    /// What gets a vector in each frame: the middle square, then 3 x 6 overlapping zoomed tiles,
    /// so small things are not lost. Normalized, origin top-left.
    static let regions: [CGRect] = {
        let aspect = 1080.0 / 1920.0
        var all = [CGRect(x: 0, y: (1 - aspect) / 2, width: 1, height: aspect)]
        for row in 0..<6 {
            for column in 0..<3 {
                all.append(CGRect(x: Double(column) * 0.25, y: Double(row) * (1 - aspect / 2) / 5, width: 0.5, height: aspect / 2))
            }
        }
        return all
    }()

    private let imageModel: MLModel
    private let textModel: MLModel
    private let ranks: [String: Int]
    private let context = CIContext(options: [.workingColorSpace: NSNull(), .cacheIntermediates: false])

    convenience init() throws {
        guard let image = Bundle.main.url(forResource: "ClipImage", withExtension: "mlmodelc"),
              let text = Bundle.main.url(forResource: "ClipText", withExtension: "mlmodelc"),
              let merges = Bundle.main.url(forResource: "clip-merges", withExtension: "txt") else { throw ClipError.missingModel }
        try self.init(image: image, text: text, merges: merges)
    }

    init(image: URL, text: URL, merges: URL) throws {
        imageModel = try MLModel(contentsOf: image)
        textModel = try MLModel(contentsOf: text)
        var ranks: [String: Int] = [:]
        for (i, line) in try String(contentsOf: merges, encoding: .utf8).split(separator: "\n").enumerated() { ranks[String(line)] = i }
        self.ranks = ranks
    }

    /// One vector per region, joined end to end (regions.count * size numbers).
    func embed(_ buffer: CVPixelBuffer) throws -> [Float] { try embed(buffer, Self.regions) }

    /// One vector for a square in the middle of the frame. `side` is its width, as a part of the frame's width.
    func embed(_ buffer: CVPixelBuffer, square side: Double) throws -> [Float] {
        let height = side * Double(CVPixelBufferGetWidth(buffer)) / Double(CVPixelBufferGetHeight(buffer))
        return try embed(buffer, [CGRect(x: (1 - side) / 2, y: (1 - height) / 2, width: side, height: height)])
    }

    private func embed(_ buffer: CVPixelBuffer, _ regions: [CGRect]) throws -> [Float] {
        let frame = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: NSNull()])
        let w = frame.extent.width, h = frame.extent.height
        let inputs = try regions.map { r -> MLFeatureProvider in
            let rect = CGRect(x: r.minX * w, y: (1 - r.maxY) * h, width: r.width * w, height: r.height * h)
            let scaled = frame.cropped(to: rect)
                .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
                .clampedToExtent()
                .applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": 256 / rect.height, "inputAspectRatio": rect.height / rect.width])
            var tile: CVPixelBuffer?
            CVPixelBufferCreate(nil, 256, 256, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &tile)
            guard let tile else { throw ClipError.badOutput }
            context.render(scaled, to: tile, bounds: CGRect(x: 0, y: 0, width: 256, height: 256), colorSpace: nil)
            return try MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: tile)])
        }
        let outputs = try imageModel.predictions(from: MLArrayBatchProvider(array: inputs), options: MLPredictionOptions())
        return try (0..<outputs.count).flatMap { try Self.vector(outputs.features(at: $0)) }
    }

    func embed(text: String) throws -> [Float] {
        let tokens = try MLMultiArray(shape: [1, 77], dataType: .int32)
        let ids = tokenize(text)
        for i in 0..<77 { tokens[i] = NSNumber(value: i < ids.count ? ids[i] : 0) }
        return try Self.vector(textModel.prediction(from: MLDictionaryFeatureProvider(dictionary: ["tokens": tokens])))
    }

    static func dot(_ a: UnsafePointer<Float>, _ b: UnsafePointer<Float>) -> Float {
        var result: Float = 0
        vDSP_dotpr(a, 1, b, 1, &result, vDSP_Length(size))
        return result
    }

    private static func vector(_ output: MLFeatureProvider) throws -> [Float] {
        guard let array = output.featureValue(for: "embedding")?.multiArrayValue, array.count == size else { throw ClipError.badOutput }
        return (0..<size).map { array[$0].floatValue }
    }

    /// CLIP's byte-pair tokenizer, for plain English letters and digits.
    func tokenize(_ text: String) -> [Int] {
        var ids = [49406]  // start
        for word in text.lowercased().split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber)) }) {
            // Letters form words; digits stand alone.
            var groups: [String] = []
            for c in word {
                if c.isLetter, let last = groups.last, last.last!.isLetter { groups[groups.count - 1].append(c) } else { groups.append(String(c)) }
            }
            for group in groups {
                var parts = group.map(String.init)
                parts[parts.count - 1] += "</w>"
                while parts.count > 1 {
                    let pairs = (0..<parts.count - 1).compactMap { i in ranks[parts[i] + " " + parts[i + 1]].map { (rank: $0, at: i) } }
                    guard let best = pairs.min(by: { $0.rank < $1.rank }) else { break }
                    parts.replaceSubrange(best.at...best.at + 1, with: [parts[best.at] + parts[best.at + 1]])
                }
                ids += parts.compactMap(id)
            }
        }
        return Array(ids.prefix(76)) + [49407]  // end
    }

    private lazy var merged: [String: Int] = Dictionary(ranks.map { ($0.key.replacingOccurrences(of: " ", with: ""), 512 + $0.value) }, uniquingKeysWith: min)

    private func id(_ part: String) -> Int? {
        let bare = part.hasSuffix("</w>") ? String(part.dropLast(4)) : part
        if bare.count == 1, let ascii = bare.first?.asciiValue { return Int(ascii) - 33 + (part == bare ? 0 : 256) }
        return merged[part]
    }
}

enum ClipError: LocalizedError {
    case missingModel, badOutput
    var errorDescription: String? { self == .missingModel ? "The MobileCLIP model is missing from the app." : "MobileCLIP gave an unexpected result." }
}
