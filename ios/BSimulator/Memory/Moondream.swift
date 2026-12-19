import CoreImage
import Foundation
import llama

/// Moondream 2 on the phone, through llama.cpp: looks at one picture and says how sure it is that something is there.
/// Far too slow to run on every frame, so it only checks the few photos that Clip shortlists.
/// The two model files are too big for the app bundle; they live in Documents/models.
actor Moondream {
    static let folder = URL.documentsDirectory.appending(path: "models")
    static let textFile = "moondream2-text-q4.gguf", visionFile = "moondream2-vision-f16.gguf"
    static var isInstalled: Bool {
        [textFile, visionFile].allSatisfy { FileManager.default.fileExists(atPath: folder.appending(path: $0).path) }
    }

    enum Failure: LocalizedError {
        case load(String), run(String)
        var errorDescription: String? {
            switch self {
            case .load(let what): "Moondream couldn't load: \(what)."
            case .run(let what): "Moondream couldn't look: \(what)."
            }
        }
    }

    private static let side = 378  // the picture size Moondream was trained on
    private let model: OpaquePointer
    private let context: OpaquePointer
    private let vision: OpaquePointer
    private let pictures = CIContext(options: [.cacheIntermediates: false])
    private let yes: [llama_token], no: [llama_token]

    init(text: URL, vision visionURL: URL, gpu: Bool = true) throws {
        llama_backend_init()
        llama_log_set({ level, message, _ in
            if level == GGML_LOG_LEVEL_ERROR, let message { print("[llama]", String(cString: message), terminator: "") }
        }, nil)
        mtmd_helper_log_set({ level, message, _ in
            if level == GGML_LOG_LEVEL_ERROR, let message { print("[mtmd]", String(cString: message), terminator: "") }
        }, nil)

        var modelParams = llama_model_default_params()
        modelParams.n_gpu_layers = gpu ? -1 : 0
        guard let model = llama_model_load_from_file(text.path, modelParams) else { throw Failure.load("language part") }

        var contextParams = llama_context_default_params()
        contextParams.n_ctx = 1024  // 729 for the picture, the rest for the question
        contextParams.n_batch = 1024
        contextParams.n_ubatch = 512
        contextParams.n_threads = 4
        contextParams.n_threads_batch = 4
        contextParams.offload_kqv = gpu
        contextParams.op_offload = gpu
        guard let context = llama_init_from_model(model, contextParams) else {
            llama_model_free(model)
            throw Failure.load("not enough memory")
        }

        var visionParams = mtmd_context_params_default()
        visionParams.use_gpu = gpu
        visionParams.print_timings = false
        visionParams.warmup = false
        visionParams.n_threads = 4
        guard let vision = mtmd_init_from_file(visionURL.path, model, visionParams) else {
            llama_free(context)
            llama_model_free(model)
            throw Failure.load("vision part")
        }
        self.model = model
        self.context = context
        self.vision = vision
        let vocab = llama_model_get_vocab(model)
        yes = [" Yes", "Yes", " yes", "yes"].compactMap { Self.token($0, vocab) }
        no = [" No", "No", " no", "no"].compactMap { Self.token($0, vocab) }
        guard !yes.isEmpty, !no.isEmpty else { throw Failure.load("unexpected vocabulary") }
    }

    deinit {
        mtmd_free(vision)
        llama_free(context)
        llama_model_free(model)
    }

    /// How sure the model is that `thing` is in this part of the photo, 0 to 1.
    /// `region` is normalized with its origin at the top left, as in `SightMemory.Match`.
    func sees(_ thing: String, in photo: CIImage, region: CGRect) throws -> Float {
        try autoreleasepool {
            try answer("Is there \(Self.withArticle(thing)) in this picture? Answer yes or no.", about: pixels(photo, region))
        }
    }

    /// The chance of "yes" against "no" as the first word of the answer.
    private func answer(_ question: String, about pixels: [UInt8]) throws -> Float {
        guard let bitmap = mtmd_bitmap_init(UInt32(Self.side), UInt32(Self.side), pixels) else { throw Failure.run("bad picture") }
        defer { mtmd_bitmap_free(bitmap) }
        guard let chunks = mtmd_input_chunks_init() else { throw Failure.run("no memory") }
        defer { mtmd_input_chunks_free(chunks) }

        let prompt = "<|endoftext|>\(String(cString: mtmd_default_marker()))\n\nQuestion: \(question)\n\nAnswer:"
        let status = prompt.withCString { text -> Int32 in
            var input = mtmd_input_text(text: text, text_len: strlen(text), add_special: false, parse_special: true)
            var bitmaps: [OpaquePointer?] = [bitmap]
            return mtmd_tokenize(vision, chunks, &input, &bitmaps, 1)
        }
        guard status == 0 else { throw Failure.run("couldn't read the question") }

        llama_memory_clear(llama_get_memory(context), true)
        var past: llama_pos = 0
        guard mtmd_helper_eval_chunks(vision, context, chunks, 0, 0, 1024, true, &past) == 0,
              let logits = llama_get_logits_ith(context, -1) else { throw Failure.run("the model stopped") }
        let top = (yes + no).map { logits[Int($0)] }.max()!
        let weight = { (tokens: [llama_token]) in tokens.reduce(Float(0)) { $0 + exp(logits[Int($1)] - top) } }
        return weight(yes) / (weight(yes) + weight(no))
    }

    /// The region as tightly packed RGB, stretched to the model's square.
    private func pixels(_ photo: CIImage, _ region: CGRect) -> [UInt8] {
        let w = photo.extent.width, h = photo.extent.height, side = Self.side
        let rect = CGRect(x: region.minX * w, y: (1 - region.maxY) * h, width: region.width * w, height: region.height * h)
        let scaled = photo.cropped(to: rect)
            .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
            .clampedToExtent()
            .applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": CGFloat(side) / rect.height, "inputAspectRatio": rect.height / rect.width])
        var rgba = [UInt8](repeating: 0, count: side * side * 4)
        pictures.render(scaled, toBitmap: &rgba, rowBytes: side * 4, bounds: CGRect(x: 0, y: 0, width: side, height: side),
                        format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        var rgb = [UInt8](repeating: 0, count: side * side * 3)
        for i in 0..<side * side {
            for c in 0..<3 { rgb[i * 3 + c] = rgba[i * 4 + c] }
        }
        return rgb
    }

    static func withArticle(_ thing: String) -> String {
        let first = thing.split(separator: " ").first.map(String.init) ?? thing, last = thing.split(separator: " ").last.map(String.init) ?? thing
        if ["a", "an", "the", "some", "any"].contains(first) { return thing }
        if last.hasSuffix("s") && !last.hasSuffix("ss") { return "any \(thing)" }
        return ("aeiou".contains(first.prefix(1)) ? "an " : "a ") + thing
    }

    private static func token(_ text: String, _ vocab: OpaquePointer?) -> llama_token? {
        var tokens = [llama_token](repeating: 0, count: 8)
        return llama_tokenize(vocab, text, Int32(text.utf8.count), &tokens, 8, false, false) == 1 ? tokens[0] : nil
    }
}
