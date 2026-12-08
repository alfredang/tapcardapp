import Foundation
import Observation

/// Opportunities and appointments, shared by the Planner tab and each
/// contact's form so a change in one shows in the other. Both are linked to
/// contacts (`contactId`) and synced to the account (web CRM, Android).
@MainActor
@Observable
final class PlannerStore {
    private(set) var opportunities: [CRMTask] = []
    private(set) var appointments: [Appointment] = []
    /// The account's contacts, to link and to recognise names in speech.
    private(set) var contacts: [Contact] = []
    private(set) var isLoading = false

    func reload(token: String?) async {
        guard let token else {
            opportunities = []; appointments = []; contacts = []
            return
        }
        isLoading = true
        async let t = try? TapcardAPI.fetchTasks(token: token)
        async let a = try? TapcardAPI.fetchAppointments(token: token)
        async let c = try? TapcardAPI.fetchContacts(token: token)
        if let fetched = await t { opportunities = fetched }
        if let fetched = await a { appointments = fetched }
        if let fetched = await c { contacts = fetched }
        isLoading = false
    }

    // MARK: - Opportunities

    /// Open first, then high → low priority, then soonest due, newest.
    var sortedOpportunities: [CRMTask] {
        opportunities.sorted { a, b in
            if a.isDone != b.isDone { return !a.isDone }
            if a.priorityRank != b.priorityRank { return a.priorityRank < b.priorityRank }
            let da = ISO8601.date(from: a.dueAt) ?? .distantFuture
            let db = ISO8601.date(from: b.dueAt) ?? .distantFuture
            if da != db { return da < db }
            return a.createdAt > b.createdAt
        }
    }

    func opportunities(for contactId: String) -> [CRMTask] {
        guard !contactId.isEmpty else { return [] }
        return sortedOpportunities.filter { $0.contactId == contactId }
    }

    /// Tags in use first, then the defaults not yet used.
    var opportunityTags: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for tag in opportunities.flatMap(\.tagList) + CRMTask.defaultTags
        where seen.insert(tag.lowercased()).inserted {
            result.append(tag)
        }
        return result
    }

    @discardableResult
    func save(_ task: CRMTask, token: String) async throws -> CRMTask {
        let saved = try await TapcardAPI.saveTask(token: token, task)
        if let i = opportunities.firstIndex(where: { $0.id == saved.id }) {
            opportunities[i] = saved
        } else {
            opportunities.insert(saved, at: 0)
        }
        return saved
    }

    func toggleDone(_ task: CRMTask, token: String) async throws {
        let updated = try await TapcardAPI.setTaskStatus(token: token, id: task.id,
                                                         status: task.isDone ? "TODO" : "DONE")
        if let i = opportunities.firstIndex(where: { $0.id == updated.id }) { opportunities[i] = updated }
    }

    func delete(_ task: CRMTask, token: String) async throws {
        try await TapcardAPI.deleteTask(token: token, id: task.id)
        opportunities.removeAll { $0.id == task.id }
    }

    // MARK: - Appointments

    /// Upcoming first (soonest), then past (most recent).
    var sortedAppointments: [Appointment] {
        let now = Date()
        let dated = appointments.map { ($0, ISO8601.date(from: $0.startAt) ?? .distantPast) }
        let upcoming = dated.filter { $0.1 >= now }.sorted { $0.1 < $1.1 }
        let past = dated.filter { $0.1 < now }.sorted { $0.1 > $1.1 }
        return (upcoming + past).map(\.0)
    }

    /// A contact's appointments: linked ones, and older ones booked under
    /// their email before appointments had a contact.
    func appointments(for contact: Contact) -> [Appointment] {
        guard !contact.id.isEmpty else { return [] }
        let email = contact.email.trimmed.lowercased()
        return sortedAppointments.filter { appt in
            if let id = appt.contactId { return id == contact.id }
            return !email.isEmpty && appt.email?.trimmed.lowercased() == email
        }
    }

    @discardableResult
    func save(_ appointment: Appointment, token: String) async throws -> Appointment {
        let saved = try await TapcardAPI.saveAppointment(token: token, appointment)
        if let i = appointments.firstIndex(where: { $0.id == saved.id }) {
            appointments[i] = saved
        } else {
            appointments.append(saved)
        }
        return saved
    }

    func delete(_ appointment: Appointment, token: String) async throws {
        try await TapcardAPI.deleteAppointment(token: token, id: appointment.id)
        appointments.removeAll { $0.id == appointment.id }
    }

    // MARK: - Contacts

    func contact(id: String?) -> Contact? {
        guard let id, !id.isEmpty else { return nil }
        return contacts.first { $0.id == id }
    }

    /// Keep a contact saved elsewhere (the form) in the list.
    func remember(_ contact: Contact) {
        guard !contact.id.isEmpty else { return }
        if let i = contacts.firstIndex(where: { $0.id == contact.id }) { contacts[i] = contact }
        else { contacts.append(contact) }
    }
}
