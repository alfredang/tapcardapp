import XCTest
@testable import Tapcard

/// Spoken opportunities and appointments, read without Apple Intelligence
/// (the rules every device has).
final class VoiceCommandParserTests: XCTestCase {
    let natalie = Contact(id: "c1", name: "Natalie Oh", company: "Kwong Wai Shiu Hospital")
    let alfred = Contact(id: "c2", name: "Dr. Alfred Ang", company: "Tertiary Infotech")

    func testOpportunityFromAContact() {
        let r = VoiceCommandParser.heuristicOpportunity(from: "explore copilot training and projects",
                                                        contacts: [natalie, alfred], knownTags: CRMTask.defaultTags)
        XCTAssertEqual(r.title, "Explore copilot training and projects")
        XCTAssertEqual(r.priority, "MEDIUM")
        XCTAssertEqual(Set(r.tags), ["Training", "Project", "Copilot"])
        XCTAssertNil(r.contactId)
        XCTAssertNil(r.due)
    }

    func testOpportunityNamesContactPriorityAndDue() {
        let r = VoiceCommandParser.heuristicOpportunity(
            from: "Add an opportunity: explore Copilot training with Natalie Oh by next Friday, high priority",
            contacts: [natalie, alfred], knownTags: CRMTask.defaultTags)
        XCTAssertEqual(r.contactId, "c1")
        XCTAssertEqual(r.priority, "HIGH")
        XCTAssertEqual(r.title, "Explore Copilot training")
        let due = try? XCTUnwrap(r.due)
        XCTAssertEqual(due.map { Calendar.current.component(.weekday, from: $0) }, 6)  // Friday
    }

    func testNotUrgentIsLow() {
        let r = VoiceCommandParser.heuristicOpportunity(from: "send the training proposal, not urgent",
                                                        contacts: [], knownTags: CRMTask.defaultTags)
        XCTAssertEqual(r.priority, "LOW")
        XCTAssertEqual(r.title, "Send the training proposal")
    }

    func testAppointment() {
        let r = VoiceCommandParser.heuristicAppointment(
            from: "Meet Natalie next Tuesday at 3pm for 45 minutes about Copilot training",
            contacts: [natalie, alfred])
        XCTAssertEqual(r.contactId, "c1")
        XCTAssertEqual(r.minutes, 45)
        XCTAssertEqual(r.topic, "Copilot training")
        let start = try? XCTUnwrap(r.start)
        XCTAssertEqual(start.map { Calendar.current.component(.weekday, from: $0) }, 3)  // Tuesday
        XCTAssertEqual(start.map { Calendar.current.component(.hour, from: $0) }, 15)
        XCTAssertGreaterThan(start ?? .distantPast, .now)
    }

    func testContactResolver() {
        XCTAssertEqual(ContactResolver.match(name: "Alfred Ang", in: [natalie, alfred])?.id, "c2")
        XCTAssertEqual(ContactResolver.find(in: "call alfred tomorrow", contacts: [natalie, alfred])?.contact.id, "c2")
        let natalie2 = Contact(id: "c3", name: "Natalie Tan")
        XCTAssertNil(ContactResolver.find(in: "meet natalie", contacts: [natalie, natalie2]))
        XCTAssertEqual(ContactResolver.find(in: "meet Natalie Tan", contacts: [natalie, natalie2])?.contact.id, "c3")
    }
}
