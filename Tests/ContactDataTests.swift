import XCTest
@testable import Tapcard

/// Contact matching, merging, notes, categories, WhatsApp default and the
/// analytics summary format: the rules Android and the web copy.
final class ContactDataTests: XCTestCase {

    func testSavedContactBeatsLeadAndPhoneMatchesOnLastEightDigits() {
        let saved = Contact(id: "c1", name: "Tan Ah Kow", phone: "+65 9123 4567")
        let lead = Lead(id: "l1", name: "Tan Ah Kow", email: "tan@example.com")
        let captured = Contact(name: "Tan Ah Kow", email: "tan@example.com", phone: "91234567")
        let match = ContactMatcher.bestMatch(for: captured, contacts: [saved], leads: [lead], countryCode: "65")
        XCTAssertEqual(match, .contact(saved))
    }

    func testOneWordNameIsNotAMatch() {
        let saved = Contact(id: "c1", name: "Alfred")
        XCTAssertNil(ContactMatcher.bestMatch(for: Contact(name: "Alfred"), contacts: [saved],
                                              leads: [], countryCode: "65"))
    }

    func testMergeTakesNewValuesAndKeepsReplacedOnesInNotes() {
        let saved = Contact(id: "c1", name: "Tan Ah Kow", company: "Old Pte Ltd",
                            email: "tan@old.com", tags: "Clients", cardImageAt: "2026-12-01T00:00:00.000Z")
        let captured = Contact(name: "Tan Ah Kow", company: "New Pte Ltd", email: "tan@new.com")
        let (merged, changes) = saved.merged(with: captured, countryCode: "65")
        XCTAssertEqual(merged.id, "c1")
        XCTAssertEqual(merged.company, "New Pte Ltd")
        XCTAssertEqual(merged.email, "tan@new.com")
        XCTAssertEqual(merged.tags, "Clients")
        XCTAssertEqual(merged.cardImageAt, saved.cardImageAt)
        XCTAssertTrue(changes.contains("Email"))
        XCTAssertTrue(merged.notes.contains(ContactNotes.historyPrefix))
        XCTAssertTrue(merged.notes.contains("tan@old.com"))
    }

    func testNotesRoundTrip() {
        let notes = ContactNotes(parsing: "Office: 6123 4567\nWebsite: example.com\nFollow up on training")
        XCTAssertEqual(notes.office, "6123 4567")
        XCTAssertEqual(notes.website, "example.com")
        XCTAssertEqual(notes.opportunities, "Follow up on training")
        XCTAssertEqual(ContactNotes(parsing: notes.composed), notes)
    }

    func testTagsParseDeduplicatesIgnoringCase() {
        XCTAssertEqual(ContactTags.parse("Work, clients ,work,,Clients"), ["Work", "clients"])
        var contact = Contact(tags: "Work")
        contact.tagList.append("Investors")
        XCTAssertEqual(contact.tags, "Work, Investors")
    }

    func testAbbreviationsAreNotWebsites() {
        XCTAssertFalse(ContactParser.isLikelyWebsite("Grad.Dip"))
        XCTAssertFalse(ContactParser.isLikelyWebsite("B.Sc"))
        XCTAssertTrue(ContactParser.isLikelyWebsite("tertiaryinfotech.com"))
        XCTAssertTrue(ContactParser.isLikelyWebsite("www.example.sg"))
    }

    func testWhatsAppDefaultsToMobileOnly() {
        var card = BusinessCard()
        card.officePhone = "6123 4567"
        XCTAssertFalse(card.fillWhatsAppFromMobile())
        card.mobile = "9698 3731"
        XCTAssertTrue(card.fillWhatsAppFromMobile())
        XCTAssertEqual(card.whatsapp, "9698 3731")
        card.mobile = "8000 0000"
        XCTAssertFalse(card.fillWhatsAppFromMobile(), "an existing WhatsApp number is kept")
    }

    func testAnalyticsDecodesCurrentServer() throws {
        let json = """
        {"totals":{"views":5,"taps":11,"leads":3,"contacts":42},
         "last30d":{"views":1,"taps":2,"leads":1,"contacts":7},"last30dViews":1,
         "byType":{"VIEW":5,"QR_SCAN":4},"labels":{"QR_SCAN":"QR scans"},
         "cards":[{"id":"a","name":"Me","slug":"me","views":5,"taps":11,"leads":3}]}
        """
        let summary = try JSONDecoder().decode(AnalyticsSummary.self, from: Data(json.utf8))
        XCTAssertEqual(summary.totals.contacts, 42)
        XCTAssertEqual(summary.last30d.leads, 1)
        XCTAssertEqual(summary.cards.first?.leads, 3)
        XCTAssertEqual(summary.label(for: "QR_SCAN"), "QR scans")
        XCTAssertEqual(summary.label(for: "VCF_DOWNLOAD"), "Contact downloads")
    }

    func testAnalyticsDecodesServerBefore170() throws {
        let json = """
        {"totals":{"views":5,"taps":11,"leads":0},"byType":{"VIEW":5},"last30dViews":2,
         "cards":[{"id":"a","name":"Me","slug":"me","views":5,"taps":11}]}
        """
        let summary = try JSONDecoder().decode(AnalyticsSummary.self, from: Data(json.utf8))
        XCTAssertEqual(summary.last30d.views, 2)
        XCTAssertEqual(summary.totals.contacts, 0)
        XCTAssertEqual(summary.cards.first?.leads, 0)
    }
}
