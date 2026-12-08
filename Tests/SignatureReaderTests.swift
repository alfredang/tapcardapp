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
