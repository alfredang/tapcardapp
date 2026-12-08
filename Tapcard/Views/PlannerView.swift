import SwiftUI

/// Planner: Opportunities (what to pursue with whom, with a priority and
/// tags) and Appointments, both linked to contacts and synced to the CRM.
/// Made to be used by voice: the big mic opens the form already listening,
/// and what's said fills it in (contact, priority, tags, date).
struct PlannerView: View {
    @Environment(AccountStore.self) private var account
    @Environment(PlannerStore.self) private var planner
    @Environment(VoiceLaunch.self) private var voiceLaunch

    @State private var section: Section = .opportunities
    @State private var errorMessage: String?
    @State private var editingOpportunity: OpportunityEditor?
    @State private var editingAppointment: AppointmentEditor?
    @State private var filterTag: String?

    enum Section: String, CaseIterable, Identifiable {
        case opportunities = "Opportunities"
        case appointments = "Appointments"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $section) {
                    ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)

                if section == .opportunities, !planner.opportunities.isEmpty { tagBar }
                list
            }
            .overlay(alignment: .bottomTrailing) { micButton }
            .navigationTitle("Planner")
            .settingsGear()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { add(listening: false) } label: { Image(systemName: "plus") }
                        .accessibilityLabel(section == .opportunities ? "Add an opportunity" : "Add an appointment")
                }
            }
            .sheet(item: $editingOpportunity) { editor in
                OpportunityEditSheet(task: editor.task, listen: editor.listen)
            }
            .sheet(item: $editingAppointment) { editor in
                AppointmentEditSheet(appointment: editor.appointment, listen: editor.listen)
            }
            .task { await planner.reload(token: account.token) }
            .refreshable { await planner.reload(token: account.token) }
            .onAppear { handleVoiceLaunch() }
            .onChange(of: voiceLaunch.request) { _, _ in handleVoiceLaunch() }
            .alert("Something went wrong", isPresented: errorBinding) {
                Button("OK", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
    }

    /// The big "speak" button: a new opportunity or appointment by voice.
    private var micButton: some View {
        Button { add(listening: true) } label: {
            Image(systemName: "mic.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 66, height: 66)
                .background(Theme.gradientPrimary, in: Circle())
                .shadow(color: Theme.primary.opacity(0.35), radius: 12, y: 6)
        }
        .padding(.trailing, 20)
        .padding(.bottom, 16)
        .accessibilityLabel(section == .opportunities ? "Say an opportunity" : "Say an appointment")
    }

    private func add(listening: Bool) {
        if section == .opportunities {
            editingOpportunity = OpportunityEditor(task: CRMTask(), listen: listening)
        } else {
            editingAppointment = AppointmentEditor(appointment: AppointmentEditSheet.newAppointment(), listen: listening)
        }
    }

    /// "Hey Siri, add an opportunity in Tapcard" lands here, listening.
    private func handleVoiceLaunch() {
        guard let request = voiceLaunch.request else { return }
        voiceLaunch.request = nil
        switch request {
        case .opportunity:
            section = .opportunities
            editingOpportunity = OpportunityEditor(task: CRMTask(), listen: true)
        case .appointment:
            section = .appointments
            editingAppointment = AppointmentEditor(appointment: AppointmentEditSheet.newAppointment(), listen: true)
        }
    }

    private var tagBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                TagChip(title: "All", count: planner.opportunities.count, selected: filterTag == nil) { filterTag = nil }
                ForEach(tagsInUse, id: \.self) { tag in
                    TagChip(title: tag, count: planner.opportunities.filter { $0.tagList.contains(tag) }.count,
                            selected: filterTag == tag) {
                        filterTag = filterTag == tag ? nil : tag
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }

    private var tagsInUse: [String] {
        var seen = Set<String>()
        return planner.opportunities.flatMap(\.tagList).filter { seen.insert($0).inserted }
    }

    @ViewBuilder
    private var list: some View {
        if planner.isLoading && planner.opportunities.isEmpty && planner.appointments.isEmpty {
            Spacer(); ProgressView(); Spacer()
        } else if section == .opportunities {
            opportunitiesList
        } else {
            appointmentsList
        }
    }

    private var shownOpportunities: [CRMTask] {
        guard let filterTag else { return planner.sortedOpportunities }
        return planner.sortedOpportunities.filter { $0.tagList.contains(filterTag) }
    }

    @ViewBuilder
    private var opportunitiesList: some View {
        if planner.opportunities.isEmpty {
            plannerEmpty("lightbulb", "No opportunities yet",
                         "Tap the mic and say what you'd like to pursue, e.g. “Explore Copilot training and projects with Natalie Oh, high priority”.")
        } else {
            List {
                ForEach(shownOpportunities) { task in
                    OpportunityRow(task: task, contactName: planner.contact(id: task.contactId)?.displayName) {
                        Task { await toggle(task) }
                    }
                    .onTapGesture { editingOpportunity = OpportunityEditor(task: task, listen: false) }
                    .swipeActions {
                        Button(role: .destructive) {
                            Task { await delete(task) }
                        } label: { Label("Delete", systemImage: "trash") }
                    }
                }
                Color.clear.frame(height: 70).listRowBackground(Color.clear)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
        }
    }

    @ViewBuilder
    private var appointmentsList: some View {
        if planner.appointments.isEmpty {
            plannerEmpty("calendar.badge.plus", "No appointments yet",
                         "Tap the mic and say who and when, e.g. “Meet Natalie Oh next Tuesday at 3pm for an hour about Copilot training”.")
        } else {
            List {
                ForEach(planner.sortedAppointments) { appt in
                    AppointmentRow(appointment: appt, contactName: planner.contact(id: appt.contactId)?.displayName)
                        .onTapGesture { editingAppointment = AppointmentEditor(appointment: appt, listen: false) }
                        .swipeActions {
                            Button(role: .destructive) {
                                Task { await delete(appt) }
                            } label: { Label("Delete", systemImage: "trash") }
                        }
                }
                Color.clear.frame(height: 70).listRowBackground(Color.clear)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
        }
    }

    private func plannerEmpty(_ icon: String, _ title: String, _ message: String) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: icon).font(.largeTitle).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(message)
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // ─── Data ───────────────────────────────────────────────────────────────

    private var errorBinding: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func toggle(_ task: CRMTask) async {
        guard let token = account.token else { return }
        do { try await planner.toggleDone(task, token: token) } catch { errorMessage = error.localizedDescription }
    }

    private func delete(_ task: CRMTask) async {
        guard let token = account.token else { return }
        do { try await planner.delete(task, token: token) } catch { errorMessage = error.localizedDescription }
    }

    private func delete(_ appt: Appointment) async {
        guard let token = account.token else { return }
        do { try await planner.delete(appt, token: token) } catch { errorMessage = error.localizedDescription }
    }
}

/// What an opportunity sheet opens with.
struct OpportunityEditor: Identifiable {
    let id = UUID()
    var task: CRMTask
    /// Start listening straight away.
    var listen: Bool
    /// Opened from a contact: the contact is fixed.
    var fixedContact = false
}

struct AppointmentEditor: Identifiable {
    let id = UUID()
    var appointment: Appointment
    var listen: Bool
    var fixedContact = false
}

// ─── Opportunity form ───────────────────────────────────────────────────────

/// Add or edit an opportunity. Speak, and the sentence fills the title,
/// contact, priority, tags and due date; everything else is a tap.
struct OpportunityEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AccountStore.self) private var account
    @Environment(PlannerStore.self) private var planner

    @State private var task: CRMTask
    private let listen: Bool
    private let fixedContact: Bool

    @State private var speech = SpeechRecognizer()
    @State private var understanding = false
    @State private var unknownName = ""
    @State private var hasDue: Bool
    @State private var dueDate: Date
    @State private var pickingContact = false
    @State private var addingTag = false
    @State private var newTag = ""
    @State private var isSaving = false
    @State private var saveError: String?

    init(task: CRMTask, listen: Bool, fixedContact: Bool = false) {
        _task = State(initialValue: task)
        self.listen = listen
        self.fixedContact = fixedContact
        let due = ISO8601.date(from: task.dueAt)
        _hasDue = State(initialValue: due != nil)
        _dueDate = State(initialValue: due ?? Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VoiceInputCard(speech: speech,
                                   hint: "Say it, e.g. “Explore Copilot training and projects, high priority”.",
                                   understanding: understanding)
                }
                Section("Opportunity") {
                    TextField("What's the opportunity?", text: $task.title, axis: .vertical)
                        .lineLimit(1...4)
                }
                Section {
                    contactRow
                } header: {
                    Text("Contact")
                } footer: {
                    if !unknownName.isEmpty, task.contactId == nil {
                        Text("“\(unknownName)” isn't in your contacts. Tap to choose someone.")
                    }
                }
                Section("Priority") {
                    Picker("Priority", selection: $task.priority) {
                        ForEach(CRMTask.priorities, id: \.self) { Text(CRMTask.priorityLabel($0)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Tags") {
                    FlowLayout(spacing: 8) {
                        ForEach(tagOptions, id: \.self) { tag in
                            TagChip(title: tag, selected: hasTag(tag)) { toggle(tag) }
                        }
                        TagChip(title: "New", selected: false, systemImage: "plus") {
                            newTag = ""
                            addingTag = true
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    Toggle("Due date", isOn: $hasDue.animation())
                    if hasDue {
                        DatePicker("Due", selection: $dueDate, displayedComponents: .date)
                    }
                }
                if !task.id.isEmpty {
                    Section {
                        Toggle("Done", isOn: Binding(
                            get: { task.status == "DONE" },
                            set: { task.status = $0 ? "DONE" : "TODO" }))
                    }
                }
            }
            .navigationTitle(task.id.isEmpty ? "New opportunity" : "Opportunity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(task.title.trimmed.isEmpty || isSaving)
                }
            }
            .sheet(isPresented: $pickingContact) {
                ContactPickerSheet(contacts: planner.contacts, selectedId: task.contactId) { picked in
                    task.contactId = picked?.id
                    if picked != nil { unknownName = "" }
                }
            }
            .alert("New tag", isPresented: $addingTag) {
                TextField("Tag", text: $newTag)
                Button("Add") {
                    let tag = newTag.trimmed
                    if !tag.isEmpty, !hasTag(tag) { task.tagList.append(String(tag.prefix(30))) }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Couldn't save", isPresented: Binding(
                get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(saveError ?? "") }
            .task {
                speech.contextualStrings = planner.contacts.map(\.name) + planner.opportunityTags
                if listen { await speech.start() }
            }
            .onChange(of: speech.phase) { _, phase in
                if phase == .finished, !speech.transcript.isEmpty { Task { await apply(speech.transcript) } }
            }
            .onDisappear { speech.cancel() }
        }
    }

    @ViewBuilder
    private var contactRow: some View {
        let contact = planner.contact(id: task.contactId)
        if fixedContact {
            Label(contact?.displayName ?? "This contact", systemImage: "person.crop.circle.fill")
        } else {
            Button { pickingContact = true } label: {
                HStack {
                    Label(contact?.displayName ?? "Choose a contact", systemImage: "person.crop.circle")
                        .foregroundStyle(contact == nil ? Theme.primary : .primary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
            }
        }
    }

    private var tagOptions: [String] {
        planner.opportunityTags + task.tagList.filter { t in
            !planner.opportunityTags.contains { $0.caseInsensitiveCompare(t) == .orderedSame }
        }
    }

    private func hasTag(_ tag: String) -> Bool {
        task.tagList.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
    }

    private func toggle(_ tag: String) {
        if hasTag(tag) { task.tagList.removeAll { $0.caseInsensitiveCompare(tag) == .orderedSame } }
        else { task.tagList.append(tag) }
    }

    private func apply(_ text: String) async {
        understanding = true
        let result = await VoiceCommandParser.opportunity(from: text, contacts: planner.contacts,
                                                         knownTags: planner.opportunityTags)
        understanding = false
        withAnimation {
            if !result.title.isEmpty { task.title = result.title }
            task.priority = result.priority
            if !result.tags.isEmpty { task.tagList = result.tags }
            if !fixedContact {
                if let id = result.contactId { task.contactId = id; unknownName = "" }
                else { unknownName = result.unknownName }
            }
            if let due = result.due { hasDue = true; dueDate = due }
        }
    }

    private func save() async {
        guard let token = account.token else { return }
        isSaving = true
        task.dueAt = hasDue ? ISO8601.string(from: Calendar.current.startOfDay(for: dueDate).addingTimeInterval(9 * 3600)) : nil
        do {
            try await planner.save(task, token: token)
            dismiss()
        } catch {
            saveError = error.localizedDescription
            isSaving = false
        }
    }
}

// ─── Appointment form ───────────────────────────────────────────────────────

/// Book or edit an appointment with a contact. Speak who, when, how long
/// and what about; durations are one tap.
struct AppointmentEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AccountStore.self) private var account
    @Environment(PlannerStore.self) private var planner

    @State private var appointment: Appointment
    @State private var start: Date
    @State private var end: Date
    private let listen: Bool
    private let fixedContact: Bool

    @State private var speech = SpeechRecognizer()
    @State private var understanding = false
    @State private var unknownName = ""
    @State private var pickingContact = false
    @State private var isSaving = false
    @State private var saveError: String?

    static let statuses = ["CONFIRMED", "REQUESTED", "COMPLETED", "CANCELLED"]

    /// A new appointment at the next full hour, for an hour.
    static func newAppointment(with contact: Contact? = nil) -> Appointment {
        let cal = Calendar.current
        let nextHour = cal.nextDate(after: .now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? .now
        var appt = Appointment(startAt: ISO8601.string(from: nextHour),
                               endAt: ISO8601.string(from: nextHour.addingTimeInterval(3600)),
                               status: "CONFIRMED")
        if let contact {
            appt.contactId = contact.id
            appt.name = contact.displayName
            appt.email = contact.email
        }
        return appt
    }

    init(appointment: Appointment, listen: Bool, fixedContact: Bool = false) {
        _appointment = State(initialValue: appointment)
        let s = ISO8601.date(from: appointment.startAt) ?? .now
        _start = State(initialValue: s)
        _end = State(initialValue: ISO8601.date(from: appointment.endAt) ?? s.addingTimeInterval(3600))
        self.listen = listen
        self.fixedContact = fixedContact
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VoiceInputCard(speech: speech,
                                   hint: "Say it, e.g. “Meet Natalie Oh next Tuesday at 3pm for an hour about Copilot training”.",
                                   understanding: understanding)
                }
                Section {
                    contactRow
                    if appointment.contactId == nil {
                        TextField("Name (not in contacts)", text: $appointment.name)
                    }
                } header: {
                    Text("With")
                } footer: {
                    if !unknownName.isEmpty, appointment.contactId == nil {
                        Text("“\(unknownName)” isn't in your contacts. Tap to choose someone.")
                    }
                }
                Section("When") {
                    DatePicker("Starts", selection: $start)
                        .onChange(of: start) { old, new in end = new.addingTimeInterval(end.timeIntervalSince(old)) }
                    DatePicker("Ends", selection: $end, in: start...)
                    HStack(spacing: 8) {
                        ForEach([30, 60, 90, 120], id: \.self) { minutes in
                            TagChip(title: minutes < 60 ? "\(minutes) min" : String(format: "%g h", Double(minutes) / 60),
                                    selected: Int(end.timeIntervalSince(start) / 60) == minutes) {
                                end = start.addingTimeInterval(Double(minutes) * 60)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                Section("About") {
                    TextField("What's it about? (optional)", text: Binding(
                        get: { appointment.notes ?? "" }, set: { appointment.notes = $0 }), axis: .vertical)
                        .lineLimit(1...4)
                    Picker("Status", selection: $appointment.status) {
                        ForEach(Self.statuses, id: \.self) { Text(Appointment.statusLabel($0)).tag($0) }
                    }
                }
            }
            .navigationTitle(appointment.id.isEmpty ? "Set appointment" : "Appointment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(appointment.name.trimmed.isEmpty || end <= start || isSaving)
                }
            }
            .sheet(isPresented: $pickingContact) {
                ContactPickerSheet(contacts: planner.contacts, selectedId: appointment.contactId) { link($0) }
            }
            .alert("Couldn't save", isPresented: Binding(
                get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(saveError ?? "") }
            .task {
                speech.contextualStrings = planner.contacts.map(\.name)
                if listen { await speech.start() }
            }
            .onChange(of: speech.phase) { _, phase in
                if phase == .finished, !speech.transcript.isEmpty { Task { await apply(speech.transcript) } }
            }
            .onDisappear { speech.cancel() }
        }
    }

    @ViewBuilder
    private var contactRow: some View {
        let contact = planner.contact(id: appointment.contactId)
        if fixedContact {
            Label(contact?.displayName ?? appointment.name, systemImage: "person.crop.circle.fill")
        } else {
            Button { pickingContact = true } label: {
                HStack {
                    Label(contact?.displayName ?? "Choose a contact", systemImage: "person.crop.circle")
                        .foregroundStyle(contact == nil ? Theme.primary : .primary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func link(_ contact: Contact?) {
        appointment.contactId = contact?.id
        if let contact {
            appointment.name = contact.displayName
            appointment.email = contact.email
            unknownName = ""
        }
    }

    private func apply(_ text: String) async {
        understanding = true
        let result = await VoiceCommandParser.appointment(from: text, contacts: planner.contacts)
        understanding = false
        withAnimation {
            if !fixedContact {
                if let id = result.contactId, let contact = planner.contact(id: id) { link(contact) }
                else if !result.unknownName.isEmpty {
                    unknownName = result.unknownName
                    if appointment.contactId == nil { appointment.name = result.unknownName }
                }
            }
            if let s = result.start {
                start = s
                end = s.addingTimeInterval(Double(result.minutes) * 60)
            } else {
                end = start.addingTimeInterval(Double(result.minutes) * 60)
            }
            if !result.topic.isEmpty { appointment.notes = result.topic }
        }
    }

    private func save() async {
        guard let token = account.token else { return }
        isSaving = true
        appointment.startAt = ISO8601.string(from: start)
        appointment.endAt = ISO8601.string(from: end)
        do {
            try await planner.save(appointment, token: token)
            dismiss()
        } catch {
            saveError = error.localizedDescription
            isSaving = false
        }
    }
}
