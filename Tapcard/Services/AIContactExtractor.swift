import Foundation
import FoundationModels

/// Apple Intelligence pass over the OCR output. The heuristic `ContactParser`
/// gets line order and labels wrong on busy cards (e.g. picking the company
/// "Tertiary" as the person's name instead of "Dr. Alfred Ang"); the on-device
/// foundation model reads the card as a whole and reliably separates the
/// person from the brand. Runs entirely on-device — no card text leaves the
/// phone. Only available on Apple Intelligence hardware with iOS 26+; callers
/// fall back to `ContactParser` otherwise.
@available(iOS 26.0, *)
enum AIContactExtractor {

    @Generable
    struct ExtractedContact {
        @Guide(description: "The PERSON's full name, including honorifics (e.g. \"Dr. Alfred Ang\"). Never the company, brand or product name. Empty if no person is named.")
        var fullName: String
        @Guide(description: "The person's job title(s), e.g. \"Managing Director\".")
        var jobTitle: String
        @Guide(description: "The company or organisation name.")
        var company: String
        @Guide(description: "Email address, empty if absent.")
        var email: String
        @Guide(description: "Mobile phone number, empty if absent.")
        var mobile: String
        @Guide(description: "Office/landline phone number, empty if absent.")
        var officePhone: String
        @Guide(description: "Website URL, empty if absent.")
        var website: String
        @Guide(description: "Postal address only — street, unit, city, postcode. No slogans, certifications or contact details.")
        var address: String
    }

    /// True when the on-device model is ready (Apple Intelligence enabled,
    /// model downloaded).
    static var isAvailable: Bool {
        SystemLanguageModel.default.availability == .available
    }

    /// - Parameter signature: the lines are an email signature from a
    ///   screenshot rather than a printed card.
    static func extract(fromLines lines: [String], signature: Bool = false) async throws -> ExtractedContact {
        let session = LanguageModelSession(instructions: signature ? signatureInstructions : cardInstructions)
        let prompt = (signature ? "Email signature text:\n" : "Business card text:\n") + lines.joined(separator: "\n")
        let response = try await session.respond(to: prompt, generating: ExtractedContact.self)
        return response.content
    }

    private static let signatureInstructions = """
        You extract the SENDER's contact fields from the signature block of an \
        email, read by OCR from a screenshot. Ignore any message text, greeting, \
        sign-off, the recipient, legal disclaimers, social-network labels \
        (Facebook, Instagram) and slogans. The signature usually starts with the \
        sender's name, then their job title (which may include a department), \
        then the organisation. Example: "Natalie Oh" / "Senior Executive, \
        Community Training Institute" / "KWONG WAI SHIU HOSPITAL" gives fullName \
        "Natalie Oh", jobTitle "Senior Executive, Community Training Institute", \
        company "KWONG WAI SHIU HOSPITAL". A number labelled DID or Direct is the \
        officePhone; mobile only when it is labelled M, Mobile, HP or Cell. Copy \
        values verbatim from the text; leave a field empty when it is absent.
        """

    private static let cardInstructions = """
            You extract contact fields from business-card text produced by OCR. \
            The lines may be out of order and mixed with slogans, certification \
            lists and other noise. Distinguish carefully between the PERSON \
            (a human name, often marked by an honorific like Dr. or followed \
            by credentials) and the COMPANY (a brand, often the logo text). \
            A brand name like "Tertiary Infotech" is NEVER the person. \
            Example: the lines "Tertiary Infotech Pte Ltd" / "Dr. Alfred Ang, \
            DACE, ACTA, PMP" / "Managing Director" give fullName "Dr. Alfred \
            Ang", company "Tertiary Infotech Pte Ltd", jobTitle "Managing \
            Director". Copy values verbatim from the text; leave a field \
            empty when the card does not contain it.
            """
}

@available(iOS 26.0, *)
extension BusinessCard {
    /// Overlay the AI extraction on the heuristic parse — a non-empty AI field
    /// wins, anything the model left blank keeps the heuristic value.
    mutating func refine(with ai: AIContactExtractor.ExtractedContact) {
        func pick(_ new: String, _ old: String) -> String {
            new.trimmed.isEmpty ? old : new.trimmed
        }
        fullName = pick(ai.fullName, fullName)
        jobTitle = pick(ai.jobTitle, jobTitle)
        company = pick(ai.company, company)
        email = pick(ai.email, email)
        mobile = pick(ai.mobile, mobile)
        officePhone = pick(ai.officePhone, officePhone)
        if ContactParser.isLikelyWebsite(ai.website) { website = pick(ai.website, website) }
        address = pick(ai.address, address)
    }
}
