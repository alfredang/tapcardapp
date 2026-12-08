import XCTest
@testable import Tapcard

/// A screenshot of an email signature (Kwong Wai Shiu Hospital), as Vision
/// OCR reads it: the message above and the slogan below must not leak in.
final class SignatureReaderTests: XCTestCase {
    let ocr = [
        "Thank you for your time and consideration. We look forward to receiving your proposal and quotation.",
        "Natalie Oh",
        "Senior Executive, Community Training Institute | Community Training Institute",
        "KWONG WAI SHIU HOSPITAL",
        "705 Serangoon Road Singapore 328127",
        "Main: 6422 1200 | DID: 6422 1300",
        "Visit us at: www.kwsh.org.sg | Facebook | Instagram",
        "Always Professional, Always Caring",
    ]

    func testSignatureScreenshot() async {
        let c = await SignatureReader.contact(fromLines: ocr, useAI: false)
        XCTAssertEqual(c.name, "Natalie Oh")
        XCTAssertEqual(c.position, "Senior Executive, Community Training Institute")
        XCTAssertEqual(c.company, "KWONG WAI SHIU HOSPITAL")
        XCTAssertEqual(c.address, "705 Serangoon Road Singapore 328127")
        XCTAssertEqual(c.phone, "6422 1300")           // the direct line
        XCTAssertEqual(c.officePhone, "6422 1200")     // the main line
        XCTAssertEqual(c.website, "https://www.kwsh.org.sg")
        XCTAssertEqual(c.whatsapp, "")                 // a landline is never WhatsApp
        XCTAssertFalse(c.notes.contains("Always"))
        XCTAssertFalse(c.notes.contains("Thank you"))
    }

    /// Gmail's header details: the sender's address, never yours (To) or the Cc.
    func testEmailHeaderGivesSenderAddress() async {
        let header = [
            "RE: Request for Quotation - Training Management System (TPG & AIC LMS Integra",
            "Natalie Oh",
            "to me, tansc@tertiaryinfotech.com",
            "Dec 7, 2026, 8:24 AM",
            "from: Natalie Oh <Natalie_Oh@kwsh.org.sg>",
            "to: \"Dr. Alfred Ang\" <angch@tertiaryinfotech.com>",
            "cc: \"tansc@tertiaryinfotech.com\" <tansc@tertiaryinfotech.com>",
            "date: Dec 7, 2026, 8:24 AM",
            "Dear Dr Alfred,",
        ]
        let c = await SignatureReader.contact(fromLines: header, useAI: false,
                                              ownEmails: ["angch@tertiaryinfotech.com"])
        XCTAssertEqual(c.email, "natalie_oh@kwsh.org.sg")
        XCTAssertEqual(c.name, "Natalie Oh")
        XCTAssertEqual(c.phone, "")   // the date is not a number to call

        // Header and signature in one screenshot.
        let both = await SignatureReader.contact(fromLines: header + ocr, useAI: false,
                                                 ownEmails: ["angch@tertiaryinfotech.com"])
        XCTAssertEqual(both.email, "natalie_oh@kwsh.org.sg")
        XCTAssertEqual(both.company, "KWONG WAI SHIU HOSPITAL")
        XCTAssertEqual(both.phone, "6422 1300")
    }

    /// OCR that reads the label column first, then the values.
    func testEmailHeaderColumns() {
        let lines = ["from:", "to:", "cc:", "Natalie Oh <Natalie_Oh@kwsh.org.sg>",
                     "\"Dr. Alfred Ang\" <angch@tertiaryinfotech.com>"]
        XCTAssertEqual(ContactParser.emailSender(in: lines, excluding: ["angch@tertiaryinfotech.com"]),
                       .init(name: "Natalie Oh", email: "natalie_oh@kwsh.org.sg"))
        XCTAssertEqual(ContactParser.emailSender(in: ["From:", "Natalie Oh <natalie_oh@kwsh.org.sg>"])?.email,
                       "natalie_oh@kwsh.org.sg")
    }

    /// The captured header merges into the saved contact, filling the email.
    func testHeaderCaptureMergesIntoExistingContact() async {
        var saved = Contact()
        saved.id = "c1"; saved.name = "Natalie Oh"; saved.company = "KWONG WAI SHIU HOSPITAL"
        saved.phone = "6422 1300"
        let captured = await SignatureReader.contact(
            fromLines: ["from: Natalie Oh <Natalie_Oh@kwsh.org.sg>"], useAI: false)
        let draft = ContactMatcher.draft(for: captured, contacts: [saved], leads: [], countryCode: "65")
        XCTAssertEqual(draft.contact.id, "c1")
        XCTAssertEqual(draft.contact.email, "natalie_oh@kwsh.org.sg")
        XCTAssertEqual(draft.contact.company, "KWONG WAI SHIU HOSPITAL")
        XCTAssertEqual(draft.contact.phone, "6422 1300")
    }

    /// A misread "21300" never replaces "6422 1300"; a new email still lands.
    func testPartialNumberKeepsSavedPhone() {
        var saved = Contact()
        saved.id = "c1"; saved.name = "Natalie Oh"; saved.phone = "6422 1300"
        var captured = Contact()
        captured.phone = "21300"
        captured.email = "natalie_oh@kwsh.org.sg"
        let merged = saved.merged(with: captured, countryCode: "65")
        XCTAssertEqual(merged.contact.phone, "6422 1300")
        XCTAssertEqual(merged.contact.email, "natalie_oh@kwsh.org.sg")
        XCTAssertEqual(merged.changes, ["Email"])
        XCTAssertTrue(Contact.partial("1300", of: ""))           // too short to be a number
        XCTAssertFalse(Contact.partial("9123 4567", of: "6422 1300"))
    }

    /// A number the picture doesn't contain is dropped (the AI can invent one).
    func testUpdateFromHeaderOnlyAddsEmail() async {
        let c = await SignatureReader.contact(
            fromLines: ["from: Natalie Oh <Natalie_Oh@kwsh.org.sg>", "Dec 7, 2026, 8:24 AM"], useAI: false)
        XCTAssertEqual(c.phone, "")
        XCTAssertEqual(c.officePhone, "")
        var saved = Contact()
        saved.id = "c1"; saved.name = "Natalie Oh"; saved.phone = "6422 1300"
        var captured = c; captured.name = ""
        let merged = saved.merged(with: captured, countryCode: "65")
        XCTAssertEqual(merged.contact.phone, "6422 1300")
        XCTAssertEqual(merged.contact.email, "natalie_oh@kwsh.org.sg")
    }

    func testLabelledPhones() {
        let found = ContactParser.phones(in: "Tel: 6123 4567 | Mobile: 9123 4567 | Fax: 6123 4568")
        XCTAssertEqual(found.map(\.kind), [.office, .mobile, .fax])
        let card = ContactParser.parse(lines: ["Jane Tan", "Tel: 6123 4567 | Mobile: 9123 4567"])
        XCTAssertEqual(card.mobile, "9123 4567")
        XCTAssertEqual(card.officePhone, "6123 4567")
    }

    func testLandline() {
        XCTAssertTrue(PhoneNumber.isLikelyLandline("6422 1300"))
        XCTAssertFalse(PhoneNumber.isLikelyLandline("9123 4567"))
        XCTAssertTrue(PhoneNumber.isLikelyLandline("03-1234 5678", countryCode: "60"))
        XCTAssertFalse(PhoneNumber.isLikelyLandline("012-345 6789", countryCode: "60"))
    }
}
