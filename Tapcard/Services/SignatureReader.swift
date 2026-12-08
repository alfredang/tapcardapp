import Foundation
import CoreGraphics

/// Reads the sender's contact details from a screenshot of an email
/// signature, on-device: Vision OCR, then `ContactParser` in signature mode
/// (the message around the signature is dropped), then the Apple
/// Intelligence pass where available. There's no paper card, so the contact's
/// card photo is drawn from the details (`ContactBanner`).
enum SignatureReader {

    static func read(_ cgImage: CGImage) async throws -> Contact {
        let lines = try await OCRService.recognizeLines(in: cgImage)
        return await contact(fromLines: lines)
    }

    /// The contact in OCR lines of a screenshot. `useAI: false` gives the
    /// heuristic parse alone (tests, devices without Apple Intelligence).
    static func contact(fromLines rawLines: [String], useAI: Bool = true) async -> Contact {
        let lines = ContactParser.signatureLines(rawLines)
        var card = ContactParser.parse(lines: lines, signature: true)
        let labelled = (mobile: card.mobile, office: card.officePhone)
        if useAI, #available(iOS 26.0, *), AIContactExtractor.isAvailable,
           let ai = try? await AIContactExtractor.extract(fromLines: lines, signature: true) {
            card.refine(with: ai)
            // The labels (M, DID, Main) say which number is which; the model
            // only fills numbers the labels didn't find.
            if !labelled.mobile.isEmpty || !labelled.office.isEmpty {
                card.mobile = labelled.mobile
                card.officePhone = labelled.office
            }
        }
        card.decomposeAddressIfNeeded()
        card.fillWhatsAppFromMobile()

        var contact = card.toContact()
        // "Main: 6422 1200 | DID: 6422 1300": the direct line is the person's
        // phone, the organisation's main line goes in Office.
        let digits = { (s: String) in s.filter { $0.isASCII && $0.isNumber } }
        let taken = Set([contact.phone, contact.officePhone].map(digits).filter { !$0.isEmpty })
        if contact.officePhone.trimmed.isEmpty,
           let main = ContactParser.phones(inLines: lines)
            .first(where: { $0.kind == .office && !taken.contains(digits($0.number)) }) {
            contact.officePhone = main.number
        }
        return contact
    }
}
