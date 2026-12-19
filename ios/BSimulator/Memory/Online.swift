import CoreImage
import Foundation

/// The optional online check: sends up to three photos to our own AWS service, where Claude says whether the thing is there and where.
/// Off by default. Any failure is safe: the skill then checks with Moondream on the phone.
/// The address and key live in Documents/online.json on the phone (made by cloud/deploy.sh), never in the code.
struct Online {
    static let switchKey = "online"
    static var isOn: Bool { UserDefaults.standard.bool(forKey: switchKey) }

    struct Verdict: Decodable { let present: Bool; let sure: Int; let place: String }
    struct Answer: Decodable { let photos: [Verdict]; let trace: String; let ms: Int; let usd: Double }
    private struct Config: Decodable { let url: URL; let key: String }
    private struct Question: Encodable { let thing: String; let photos: [Data]; var warm = false }

    private let config: Config
    private static let context = CIContext()

    /// Nil when the phone has no online.json.
    init?() {
        guard let data = try? Data(contentsOf: .documentsDirectory.appending(path: "online.json")),
              let config = try? JSONDecoder().decode(Config.self, from: data) else { return nil }
        self.config = config
    }

    /// One verdict per photo, in the same order.
    func look(for thing: String, in photos: [Data]) async throws -> Answer {
        let answer = try JSONDecoder().decode(Answer.self, from: try await send(Question(thing: thing, photos: photos), timeout: 8))
        guard answer.photos.count == photos.count else { throw URLError(.cannotParseResponse) }
        return answer
    }

    /// Wakes the service so the first question isn't the slow one. Sends no photo.
    func warm() async { _ = try? await send(Question(thing: "", photos: [], warm: true), timeout: 10) }

    /// Smaller copy for sending: 768 pixels wide, with no location or other camera details.
    static func shrink(_ photo: CIImage) -> Data? {
        let scale = min(1, 768 / photo.extent.width)
        let small = photo.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).settingProperties([:])
        return context.jpegRepresentation(of: small, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.65])
    }

    private func send(_ question: Question, timeout: TimeInterval) async throws -> Data {
        var request = URLRequest(url: config.url, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(config.key, forHTTPHeaderField: "x-trinetra-key")
        request.httpBody = try JSONEncoder().encode(question)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
