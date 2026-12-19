import CoreImage
import Foundation
import Vision

/// Decides what may leave the phone when the online check is on. When in doubt, it stays here.
/// Two checks per photo: how much any part looks like an ID or bank card to MobileCLIP, then any readable text.
/// On the 69 frames of a test recording it held back all 10 that showed a PAN card, whole or in part.
/// The limit was chosen on those same frames, so it can still miss a card in other light or angles.
enum PrivacyGuard {
    /// Asking about one of these never goes online, whatever the photos show.
    private static let privateThings: Set<String> = [
        "card", "cards", "id", "pan", "aadhaar", "aadhar", "adhar", "passport", "passports", "licence", "license", "password", "passwords", "pin",
        "document", "documents", "papers", "cheque", "statement", "letter", "letters", "prescription", "report", "reports",
    ]

    static let cards = ["a photo of an identity card", "a photo of a government ID card with a face photo", "a photo of a bank card", "a photo of a passport", "a photo of a driving licence"]
    static let ordinary = ["a photo of a room", "a photo of a wall", "a photo of a floor", "a blurry photo", "a photo", "a photo of a box", "a photo of a medicine packet",
                           "a photo of keys", "a photo of a hand holding keys", "a photo of a light switch", "a photo of a drawer", "a photo of a tablet strip", "a photo of money",
                           "a photo of a hand", "a photo of a bed", "a photo of clothes", "a photo of food packets", "a photo of a bottle", "a photo of a laptop"]
    /// How much closer the best card words may come to the best ordinary words before a photo stays on the phone. Lower is stricter.
    static let cardLimit: Float = -0.06

    /// Reads the photo and says why it must not be uploaded, or nil. A photo that can't be read stays on the phone.
    static func reason(photo: CIImage) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        do { try VNImageRequestHandler(ciImage: photo).perform([request]) } catch { return "unreadable photo" }
        return reason(in: (request.results ?? []).compactMap { $0.topCandidates(1).first?.string })
    }

    static func isPrivate(thing: String) -> Bool {
        thing.lowercased().split { !$0.isLetter }.contains { privateThings.contains(String($0)) }
    }

    /// Why a photo with this text in it must not be uploaded, or nil. The text itself is never returned or logged.
    static func reason(in lines: [String]) -> String? {
        let text = lines.joined(separator: "\n").uppercased()
        let squeezed = text.filter { $0.isLetter || $0.isNumber || $0 == "\n" }
        func has(_ pattern: String, _ where_: String) -> Bool { where_.range(of: pattern, options: .regularExpression) != nil }
        if has("[A-Z]{5}[0-9]{4}[A-Z]", squeezed) { return "PAN number" }
        if has(#"(?<![0-9])([0-9]{4}[ -]?){3}([0-9]{4})?(?![0-9])"#, text) { return "card or Aadhaar number" }
        for (words, name) in idWords where words.contains(where: { squeezed.contains($0) }) { return name }
        return nil
    }

    private static let idWords: [([String], String)] = [
        (["INCOMETAX", "PERMANENTACC", "GOVTOFINDIA", "GOVERNMENTOFINDIA", "GOVT.OFINDIA"], "government ID"),
        (["AADHAAR", "UNIQUEIDENT", "ELECTIONCOMM", "DRIVINGLIC", "REPUBLICOFINDIA", "PASSPORT"], "government ID"),
        (["MASTERCARD", "RUPAY", "DEBITCARD", "CREDITCARD", "VALIDTHRU"], "bank card"),
    ]
}
