import XCTest
import Contacts
@testable import Tapcard

/// What a LahLah Card contact becomes in the iPhone's Contacts, and how an
/// existing entry is completed without losing what the user typed there.
final class PhoneContactsTests: XCTestCase {
    private func anna() -> Contact {
        var c = Contact()
        c.id = "c1"
        c.name = "Anna Sumino"
        c.company = "Acme Pte Ltd"
        c.position = "Sales Director"
        c.email = "anna@acme.com"
        c.phone = "9022 4491"
        c.address = "1 Raffles Place"
        c.notes = "Office: 6123 4567\nWebsite: https://acme.com\nLinkedIn: https://linkedin.com/in/anna"
        return c
    }

    func testEntryHasNameCompanyAndInternationalNumbers() {
        let e = PhoneContacts.entry(for: anna(), countryCode: "65")
        XCTAssertEqual(e.givenName, "Anna")
        XCTAssertEqual(e.familyName, "Sumino")
        XCTAssertEqual(e.company, "Acme Pte Ltd")
        XCTAssertEqual(e.jobTitle, "Sales Director")
        XCTAssertEqual(e.email, "anna@acme.com")
        XCTAssertEqual(e.website, "https://acme.com")
        XCTAssertEqual(e.linkedin, "https://linkedin.com/in/anna")
        // Mobile and office, both with +65, so WhatsApp matches them.
        XCTAssertEqual(e.phones.map(\.label), [CNLabelPhoneNumberMobile, CNLabelWork])
        XCTAssertTrue(e.phones[0].number.filter(\.isNumber).hasPrefix("6590224491"))
        XCTAssertTrue(e.phones[1].number.filter(\.isNumber).hasPrefix("6561234567"))
    }

    func testWhatsAppSameAsMobileIsNotRepeated() {
        var c = anna()
        c.whatsapp = "+65 9022 4491"
        XCTAssertEqual(PhoneContacts.entry(for: c, countryCode: "65").phones.count, 2)
        c.whatsapp = "8111 2222"
        let phones = PhoneContacts.entry(for: c, countryCode: "65").phones
        XCTAssertEqual(phones.map(\.label), [CNLabelPhoneNumberMobile, "WhatsApp", CNLabelWork])
    }

    func testMultiWordNameKeepsItsOrder() {
        var c = anna()
        c.name = "Tan Ah Kow"
        let e = PhoneContacts.entry(for: c, countryCode: "65")
        XCTAssertEqual("\(e.givenName) \(e.familyName)", "Tan Ah Kow")
        c.name = "Madonna"
        XCTAssertEqual(PhoneContacts.entry(for: c, countryCode: "65").givenName, "Madonna")
    }

    func testEmptyContactIsSkipped() {
        var c = Contact()
        c.company = "Acme"
        XCTAssertTrue(PhoneContacts.entry(for: c, countryCode: "65").isEmpty)
    }

    func testNewContactGetsEveryField() {
        let made = PhoneContacts.makeContact(PhoneContacts.entry(for: anna(), countryCode: "65"))
        XCTAssertEqual(made.givenName, "Anna")
        XCTAssertEqual(made.organizationName, "Acme Pte Ltd")
        XCTAssertEqual(made.jobTitle, "Sales Director")
        XCTAssertEqual(made.phoneNumbers.count, 2)
        XCTAssertEqual(made.emailAddresses.first?.value as String?, "anna@acme.com")
        XCTAssertEqual(made.postalAddresses.first?.value.street, "1 Raffles Place")
        XCTAssertEqual(made.urlAddresses.first?.value as String?, "https://acme.com")
        XCTAssertEqual(made.socialProfiles.first?.value.service, CNSocialProfileServiceLinkedIn)
    }

    func testMergeOnlyFillsWhatIsMissing() {
        let existing = CNMutableContact()
        existing.givenName = "Anna S."
        existing.organizationName = "Acme (old name)"
        // Same mobile, written the local way.
        existing.phoneNumbers = [CNLabeledValue(label: CNLabelHome, value: CNPhoneNumber(stringValue: "9022 4491"))]
        existing.emailAddresses = [CNLabeledValue(label: CNLabelHome, value: "ANNA@acme.com" as NSString)]

        let changed = PhoneContacts.merge(PhoneContacts.entry(for: anna(), countryCode: "65"), into: existing)
        XCTAssertTrue(changed)
        XCTAssertEqual(existing.givenName, "Anna S.", "a name already there is kept")
        XCTAssertEqual(existing.familyName, "")
        XCTAssertEqual(existing.organizationName, "Acme (old name)")
        XCTAssertEqual(existing.jobTitle, "Sales Director")
        // The mobile was already there; only the office line is added.
        XCTAssertEqual(existing.phoneNumbers.count, 2)
        XCTAssertEqual(existing.emailAddresses.count, 1, "email matched ignoring case")

        // A second merge has nothing left to add.
        XCTAssertFalse(PhoneContacts.merge(PhoneContacts.entry(for: anna(), countryCode: "65"), into: existing))
    }
}
