import Foundation
import CoreGraphics

/// Reads the sender's contact details from a screenshot of an email
/// signature, on-device: Vision OCR, then `ContactParser` in signature mode
/// (the message around the signature is dropped), then the Apple
/// Intelligence pass where available. There's no paper card, so the contact's
/// card photo is drawn from the details (`ContactBanner`).
enum SignatureReader {

    static func read(_ cgImage: CGImage, ownEmails: Set<String> = []) async throws -> Contact {
        let lines = try await OCRService.recognizeLines(in: cgImage)
        return await contact(fromLines: lines, ownEmails: ownEmails)
    }

    /// The contact in OCR lines of a screenshot. `useAI: false` gives the
    /// heuristic parse alone (tests, devices without Apple Intelligence).
    /// `ownEmails` are yours (account, your cards): the To/Cc of an email, never the contact's.
    static func contact(fromLines rawLines: [String], useAI: Bool = true,
                        ownEmails: Set<String> = []) async -> Contact {
        let own = Set(ownEmails.map { $0.lowercased() })
        // An email header in view ("from: Natalie Oh <natalie_oh@…>"): the sender's
        // address is the contact's email, and their name when no signature shows.
        let sender = ContactParser.emailSender(in: rawLines, excluding: own)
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
        // The model can make up or shorten a number ("21300"): keep only numbers
        // with 7+ digits that are really in the picture.
        let seen = rawLines.joined().filter { $0.isASCII && $0.isNumber }
        func real(_ number: String) -> String {
            let d = number.filter { $0.isASCII && $0.isNumber }
            return d.count >= 7 && seen.contains(d) ? number : ""
        }
        card.mobile = real(card.mobile)
        card.officePhone = real(card.officePhone)
        card.whatsapp = real(card.whatsapp)
        if own.contains(card.email.lowercased()) { card.email = "" }
        if let sender {
            card.email = sender.email
            if card.fullName.trimmingCharacters(in: .whitespaces).isEmpty { card.fullName = sender.name }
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
