import SwiftUI

/// Contacts hub — mirrors the Android screen: a Leads inbox (captured from
/// your public cards; save-as-contact or dismiss) and your saved Contacts
/// (full CRUD, synced to the web CRM). Also hosts the QR-scan capture entry.
struct ContactsView: View {
    @Environment(AccountStore.self) private var account

    @State private var section: Section = .contacts
    @State private var leads: [Lead] = []
    @State private var contacts: [Contact] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var editing: Draft?
    /// Bumped when card photos change, so row thumbnails reload.
    @State private var photoVersion = 0
    /// Contacts list filter: one category, or nil for everyone.
    @State private var filterTag: String?
    @State private var showTagManager = false
    @State private var showQRScanner = false
    @State private var showCardScanner = false
    /// Read a screenshot (e.g. an email signature) into a new contact.
    @State private var screenshotRequest: ScreenshotRequest?
    /// A screenshot taken in the last few minutes, offered at the top.
    @State private var freshScreenshotID: String?
    @Environment(\.scenePhase) private var scenePhase

    /// What the edit form opens with: a contact, and the record it matched
    /// when a QR capture is someone already saved.
    struct Draft: Identifiable {
        let id = UUID()
        var contact: Contact
        var merge: ContactMerge? = nil
    }

    enum Section: String, CaseIterable, Identifiable {
        case contacts = "Contacts"
        case leads = "Leads"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $section) {
                    ForEach(Section.allCases) { s in
                        Text(s == .leads && !leads.isEmpty ? "Leads (\(leads.count))" : s.rawValue).tag(s)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)

                if section == .contacts { categoryBar }

                list
            }
            .navigationTitle("Contacts")
            .settingsGear()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showCardScanner = true } label: {
                            Label("Scan a business card", systemImage: "camera.viewfinder")
                        }
                        Button { screenshotRequest = .camera } label: {
                            Label("Photo of an email signature", systemImage: "camera")
                        }
                        Button { screenshotRequest = .latest } label: {
                            Label("Latest screenshot", systemImage: "clock.arrow.circlepath")
                        }
                        Button { screenshotRequest = .choose } label: {
                            Label("Screenshot from Photos", systemImage: "photo.on.rectangle")
                        }
                        if UIPasteboard.general.hasImages {
                            Button { screenshotRequest = .paste } label: {
                                Label("Paste a screenshot", systemImage: "doc.on.clipboard")
                            }
                        }
                    } label: { Image(systemName: "camera.viewfinder") }
                        .accessibilityLabel("Capture a contact")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showQRScanner = true } label: { Image(systemName: "qrcode.viewfinder") }
                        .accessibilityLabel("Scan a QR code")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editing = Draft(contact: Contact()) } label: { Image(systemName: "plus") }
                }
            }
            .sheet(item: $editing) { draft in
                ContactEditSheet(contact: draft.contact, merge: draft.merge) {
                    try await save(contact: $0)
                }
            }
            .sheet(isPresented: $showQRScanner) {
                QRScanView { scanned in
                    showQRScanner = false
                    // Someone already saved: update them, not a duplicate.
                    // (Leads aren't offered here: a lead becomes a contact
                    // through its own "Save as contact".)
                    let draft = ContactMatcher.draft(for: scanned, contacts: contacts, leads: [],
                                                     countryCode: account.preferences.countryCode)
                    editing = Draft(contact: draft.contact, merge: draft.merge)
                }
            }
            .sheet(isPresented: $showTagManager) {
                TagManagerView(contacts: contacts) { updated in
                    contacts = updated
                    if let tag = filterTag, !account.contactTags.contains(where: { ContactTags.same($0, tag) }) {
                        filterTag = nil
                    }
                }
            }
            .fullScreenCover(isPresented: $showCardScanner) {
                ContactScanFlowView { saved in
                    upsert(saved)
                    photoVersion += 1
                    section = .contacts
                    // A matched lead was moved into Contacts.
                    Task { await reload() }
                }
            }
            .screenshotContactCapture($screenshotRequest) { saved in
                upsert(saved)
                photoVersion += 1
                section = .contacts
                freshScreenshotID = nil
                Task { await reload() }
            }
            .onAppear { checkFreshScreenshot() }
            .onChange(of: scenePhase) { _, phase in if phase == .active { checkFreshScreenshot() } }
            // Every visit, not just the first: a card scanned from the Cards
            // tab lands here too.
            .onAppear { Task { await reload() } }
            .refreshable { await reload() }
            .alert("Something went wrong", isPresented: errorBinding) {
                Button("OK", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
    }

    @ViewBuilder
    private var list: some View {
        if isLoading && contacts.isEmpty && leads.isEmpty {
            Spacer()
            ProgressView()
            Spacer()
        } else if section == .contacts {
            contactsList
        } else {
            leadsList
        }
    }

    /// "All · Work · Personal · …" filter chips, and the way into editing them.
    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                TagChip(title: "All", count: contacts.count, selected: filterTag == nil) {
                    filterTag = nil
                }
                ForEach(account.contactTags, id: \.self) { tag in
                    TagChip(title: tag, count: contacts.filter { $0.hasTag(tag) }.count,
                            selected: filterTag.map { ContactTags.same($0, tag) } ?? false) {
                        filterTag = filterTag.map { ContactTags.same($0, tag) } == true ? nil : tag
                    }
                }
                Button { showTagManager = true } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.primary)
                        .frame(width: 36, height: 34)
                        .background(Circle().fill(Theme.primary.opacity(0.10)))
                }
                .accessibilityLabel("Edit categories")
            }
            .padding(.horizontal)
        }
        .padding(.bottom, 6)
    }

    private var filteredContacts: [Contact] {
        guard let filterTag else { return contacts }
        return contacts.filter { $0.hasTag(filterTag) }
    }

    private func checkFreshScreenshot() {
        freshScreenshotID = ScreenshotLibrary.fresh()?.localIdentifier
    }

    /// Only for a screenshot taken a moment ago ("You just took a screenshot — Add").
    /// The signature and screenshot choices otherwise live in the camera menu.
    @ViewBuilder
    private var screenshotSection: some View {
        if freshScreenshotID != nil {
            SwiftUI.Section {
                ScreenshotEntryRow(freshScreenshot: true) { request in
                    screenshotRequest = request
                } onDismissFresh: {
                    if let id = freshScreenshotID { ScreenshotLibrary.markHandled(id) }
                    freshScreenshotID = nil
                }
            }
        }
    }

    @ViewBuilder
    private var contactsList: some View {
        if contacts.isEmpty {
            List {
                screenshotSection
                SwiftUI.Section {
                    emptyState("person.crop.circle.badge.plus", "No contacts yet",
                               "Scan someone's business card or QR code, add one from a screenshot of their email signature, or add a contact by hand.")
                        .frame(minHeight: 260)
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
        } else if filteredContacts.isEmpty, let filterTag {
            emptyState("tag", "No contacts in \(filterTag)",
                       "Open a contact and tap \(filterTag) under Categories to add it here.")
        } else {
            List {
                screenshotSection
                ForEach(filteredContacts) { contact in
                    Button { editing = Draft(contact: contact) } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(contact.displayName).font(.headline)
                                if !contact.subtitle.isEmpty {
                                    Text(contact.subtitle).font(.subheadline).foregroundStyle(.secondary)
                                }
                                if !contact.email.isEmpty {
                                    Text(contact.email).font(.caption).foregroundStyle(.secondary)
                                }
                                if !contact.tagList.isEmpty {
                                    Label(contact.tagList.joined(separator: " · "), systemImage: "tag.fill")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(Theme.primary)
                                        .labelStyle(.titleAndIcon)
                                        .lineLimit(1)
                                        .padding(.top, 2)
                                }
                            }
                            Spacer(minLength: 0)
                            CardPhotoThumbnail(contactID: contact.id, imageAt: contact.cardImageAt, version: photoVersion)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contactActionsMenu(ContactLinks(contact, countryCode: account.preferences.countryCode))
                    .swipeActions {
                        Button(role: .destructive) {
                            Task { await delete(contact: contact) }
                        } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
        }
    }

    @ViewBuilder
    private var leadsList: some View {
        if leads.isEmpty {
            emptyState("tray", "No leads yet",
                       "When someone shares their details on your public card, they appear here.")
        } else {
            List {
                ForEach(leads) { lead in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(lead.displayName).font(.headline)
                        if !lead.company.isEmpty {
                            Text(lead.company).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if !lead.message.isEmpty {
                            Text(lead.message).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Button("Save as contact") {
                            Task { await saveLead(lead) }
                        }
                        .font(.footnote.weight(.semibold))
                        .padding(.top, 2)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            Task { await dismissLead(lead) }
                        } label: { Label("Dismiss", systemImage: "trash") }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
        }
    }

    private func emptyState(_ icon: String, _ title: String, _ message: String) -> some View {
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

    private func reload() async {
        guard let token = account.token else { return }
        isLoading = true
        async let c = try? TapcardAPI.fetchContacts(token: token)
        async let l = try? TapcardAPI.fetchLeads(token: token)
        if let fetched = await c {
            contacts = fetched
            account.learnTags(from: fetched)
            // Anyone not yet in the iPhone's Contacts (made on the web, Android…).
            let countryCode = account.preferences.countryCode
            Task { await PhoneContacts.saveAll(fetched, countryCode: countryCode) }
        }
        if let fetched = await l { leads = fetched }
        isLoading = false
        // Card photos saved offline, or kept only on this phone before 1.7.0,
        // go up to the account.
        if let fetched = await c {
            let uploaded = await CardImageStore.shared.syncUploads(contacts: fetched, token: token)
            for (id, version) in uploaded {
                if let i = contacts.firstIndex(where: { $0.id == id }) { contacts[i].cardImageAt = version }
            }
        }
    }

    /// Throws so the form stays up with the error and nothing typed is lost.
    private func save(contact: Contact) async throws {
        upsert(try await account.saveContact(contact))
    }

    private func upsert(_ saved: Contact) {
        if let idx = contacts.firstIndex(where: { $0.id == saved.id }) {
            contacts[idx] = saved
        } else {
            contacts.insert(saved, at: 0)
        }
    }

    private func delete(contact: Contact) async {
        guard let token = account.token else { return }
        do {
            try await TapcardAPI.deleteContact(token: token, id: contact.id)
            contacts.removeAll { $0.id == contact.id }
            await CardImageStore.shared.delete(contact.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveLead(_ lead: Lead) async {
        guard let token = account.token else { return }
        do {
            // Someone already in Contacts gets the lead's details added
            // instead of a second entry.
            let draft = ContactMatcher.draft(for: lead.toContact(), contacts: contacts, leads: [],
                                             countryCode: account.preferences.countryCode)
            upsert(try await account.saveContact(draft.contact))
            try await TapcardAPI.deleteLead(token: token, id: lead.id)
            leads.removeAll { $0.id == lead.id }
            section = .contacts
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func dismissLead(_ lead: Lead) async {
        guard let token = account.token else { return }
        do {
            try await TapcardAPI.deleteLead(token: token, id: lead.id)
            leads.removeAll { $0.id == lead.id }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Add/edit form for a contact. An empty `id` means "create".
struct ContactEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AccountStore.self) private var account
    @Environment(PlannerStore.self) private var planner
    @State private var opportunityEditor: OpportunityEditor?
    @State private var appointmentEditor: AppointmentEditor?

    @State private var contact: Contact
    /// Office, website, LinkedIn and opportunities: kept inside `notes` on
    /// the server, edited here as fields and written back on save.
    @State private var details: ContactNotes
    /// A just-scanned card's photo. When nil, a saved contact's stored photo
    /// is shown, if it has one.
    let cardImage: UIImage?
    /// A capture with no paper card (a signature screenshot): show the card
    /// drawn from the fields instead, updating as they're edited.
    let bannerPreview: Bool
    /// Set when the capture matched someone already in Contacts or Leads:
    /// `contact` is that record with the new details filled in.
    let merge: ContactMerge?
    /// The user chose "Save as a new contact instead".
    let onKeepSeparate: () -> Void
    /// A throw keeps the form up with the error, so nothing typed is lost.
    let onSave: (Contact) async throws -> Void

    init(contact: Contact, cardImage: UIImage? = nil, bannerPreview: Bool = false,
         merge: ContactMerge? = nil,
         onKeepSeparate: @escaping () -> Void = {},
         onSave: @escaping (Contact) async throws -> Void) {
        var contact = contact
        // WhatsApp defaults to the mobile (no way to look a number up on WhatsApp),
        // never a landline.
        if contact.whatsapp.trimmed.isEmpty, contact.phone.filter(\.isNumber).count >= 6,
           !PhoneNumber.isLikelyLandline(contact.phone) {
            contact.whatsapp = contact.phone.trimmed
        }
        _contact = State(initialValue: contact)
        _details = State(initialValue: ContactNotes(parsing: contact.notes))
        self.cardImage = cardImage
        self.bannerPreview = bannerPreview
        self.merge = merge
        self.onKeepSeparate = onKeepSeparate
        self.onSave = onSave
    }
    @State private var isSaving = false
    @State private var saveError: String?
    @State private var deleteError: String?
    @State private var pictureRequest: ScreenshotRequest?
    @State private var readingPicture = false
    @State private var pictureNote: String?
    @State private var storedImage: UIImage?
    @State private var keptSeparate = false
    @State private var addingTag = false
    @State private var newTag = ""

    private var photo: UIImage? { cardImage ?? storedImage }

    /// The form as it stands, office/website included, for the live banner.
    private var bannerContact: Contact {
        var c = contact
        c.notes = details.composed
        return c
    }

    var body: some View {
        NavigationStack {
            Form {
                if bannerPreview {
                    Section {
                        ContactBannerView(contact: bannerContact)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                            )
                            .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    } footer: {
                        Text("Made from the screenshot. It changes as you edit and is saved as the contact's card.")
                    }
                } else if let photo {
                    Section {
                        CardPhotoHeader(image: photo)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }
                if let merge, !keptSeparate {
                    mergeBanner(merge)
                }
                updateFromPictureSection
                if !links.isEmpty {
                    Section {
                        ContactActionBar(links: links)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }
                if !contact.id.isEmpty {
                    opportunitiesSection
                    appointmentsSection
                }
                Section("Person") {
                    TextField("Name", text: $contact.name)
                    TextField("Position", text: $contact.position)
                }
                Section("Company") {
                    TextField("Company name", text: $contact.company)
                    TextField("Office no.", text: $details.office)
                        .keyboardType(.phonePad)
                    HStack {
                        TextField("Website", text: $details.website)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        if let url = Self.webURL(details.website) {
                            Link(destination: url) {
                                Image(systemName: "arrow.up.right.square")
                            }
                            .accessibilityLabel("Open website")
                        }
                    }
                }
                Section("Reach them") {
                    TextField("Email", text: $contact.email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                    TextField("Mobile", text: $contact.phone)
                        .keyboardType(.phonePad)
                    HStack {
                        TextField("WhatsApp", text: $contact.whatsapp)
                            .keyboardType(.phonePad)
                        // There's no way to look a number up on WhatsApp;
                        // most mobiles are on it.
                        if contact.whatsapp.trimmed.isEmpty, !contact.phone.trimmed.isEmpty {
                            Button("Same as mobile") { contact.whatsapp = contact.phone.trimmed }
                                .font(.footnote.weight(.semibold))
                                .buttonStyle(.borderless)
                        }
                    }
                    TextField("LinkedIn", text: $details.linkedin)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Address", text: $contact.address)
                }
                Section {
                    FlowLayout(spacing: 8) {
                        ForEach(categoryOptions, id: \.self) { tag in
                            TagChip(title: tag, selected: contact.hasTag(tag)) { toggle(tag) }
                        }
                        TagChip(title: "New", selected: false, systemImage: "plus") {
                            newTag = ""
                            addingTag = true
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Categories")
                }
                Section {
                    TextField("Anything to remember about them",
                              text: $details.opportunities, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("Notes")
                } footer: {
                    if !details.history.isEmpty {
                        Text(details.history.joined(separator: "\n"))
                    }
                }
            }
            .sheet(item: $opportunityEditor) { editor in
                OpportunityEditSheet(task: editor.task, listen: editor.listen, fixedContact: editor.fixedContact)
            }
            .sheet(item: $appointmentEditor) { editor in
                AppointmentEditSheet(appointment: editor.appointment, listen: editor.listen,
                                     fixedContact: editor.fixedContact)
            }
            .alert("New category", isPresented: $addingTag) {
                TextField("Name", text: $newTag)
                Button("Add") {
                    if let tag = account.addTag(newTag), !contact.hasTag(tag) { contact.tagList.append(tag) }
                }
                Button("Cancel", role: .cancel) {}
            }
            .task {
                if !contact.id.isEmpty {
                    planner.remember(contact)
                    if planner.contacts.count <= 1 { await planner.reload(token: account.token) }
                }
            }
            .task {
                account.learnTags(from: [contact])
                guard cardImage == nil, !contact.id.isEmpty else { return }
                storedImage = await CardImageStore.shared.image(for: contact.id, version: contact.cardImageAt,
                                                                  token: account.token)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        isSaving = true
                        Task {
                            do {
                                var toSave = contact
                                toSave.notes = details.composed
                                try await onSave(toSave)
                                dismiss()
                            } catch {
                                // An expired session takes the app to sign-in,
                                // which says why; the contact reopens after.
                                if case APIError.sessionExpired = error {} else {
                                    saveError = error.localizedDescription
                                }
                                isSaving = false
                            }
                        }
                    }
                    .disabled(contact.name.trimmed.isEmpty || isSaving)
                }
            }
            .alert("Couldn't save the contact", isPresented: Binding(
                get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(saveError ?? "") }
            .alert("Couldn't delete", isPresented: Binding(
                get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(deleteError ?? "") }
            .pictureCapture($pictureRequest) { image in Task { await update(from: image) } }
        }
    }

    /// Read a photo (a new card, an email signature or header) or a screenshot
    /// and fill in what's new on this contact; saved only with Save.
    private var updateFromPictureSection: some View {
        Section {
            Menu {
                Button { pictureRequest = .camera } label: { Label("Take a photo", systemImage: "camera") }
                Button { pictureRequest = .latest } label: { Label("Latest screenshot", systemImage: "clock.arrow.circlepath") }
                Button { pictureRequest = .choose } label: { Label("Choose from Photos", systemImage: "photo.on.rectangle") }
                if UIPasteboard.general.hasImages {
                    Button { pictureRequest = .paste } label: { Label("Paste", systemImage: "doc.on.clipboard") }
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Theme.gradientPrimary, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update from a photo or screenshot")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Text("Fills in a new email, phone or other details")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if readingPicture { ProgressView() }
                }
                .contentShape(Rectangle())
            }
            .disabled(readingPicture)
            .accessibilityIdentifier("updateFromPicture")
        } footer: {
            if let pictureNote { Text(pictureNote) }
        }
    }

    /// The picture read as a signature (header included) and merged into the
    /// form: new values win, replaced ones go to the notes' history.
    private func update(from image: UIImage) async {
        readingPicture = true
        defer { readingPicture = false }
        guard let cgImage = image.cgImage,
              var captured = try? await SignatureReader.read(cgImage, ownEmails: account.ownEmails) else {
            pictureNote = "Couldn't read the picture."
            return
        }
        // It's this person: keep the name on the form.
        if !contact.name.trimmed.isEmpty { captured.name = "" }
        let merged = bannerContact.merged(with: captured, countryCode: account.preferences.countryCode)
        guard !merged.changes.isEmpty else {
            pictureNote = "Nothing new found in the picture."
            return
        }
        contact = merged.contact
        details = ContactNotes(parsing: merged.contact.notes)
        if contact.whatsapp.trimmed.isEmpty, contact.phone.filter(\.isNumber).count >= 6,
           !PhoneNumber.isLikelyLandline(contact.phone) {
            contact.whatsapp = contact.phone.trimmed
        }
        let names = merged.changes.map { $0 == "Phone" ? "Mobile" : $0 }
        pictureNote = "Updated \(names.joined(separator: ", ")) from the picture. Check and Save."
    }

    /// Swipe left on an opportunity or appointment: deleted from the account.
    private func deletePlanned(_ work: @escaping (String) async throws -> Void) {
        Task {
            guard let token = account.token else { return }
            do { try await work(token) } catch { deleteError = error.localizedDescription }
        }
    }

    /// This contact's opportunities; a tap on "Say an opportunity" opens the
    /// form listening. Saved straight away, and listed in Planner too.
    private var opportunitiesSection: some View {
        Section {
            ForEach(planner.opportunities(for: contact.id)) { task in
                OpportunityRow(task: task) {
                    Task {
                        guard let token = account.token else { return }
                        try? await planner.toggleDone(task, token: token)
                    }
                }
                .onTapGesture {
                    opportunityEditor = OpportunityEditor(task: task, listen: false, fixedContact: true)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        deletePlanned { try await planner.delete(task, token: $0) }
                    } label: { Label("Delete", systemImage: "trash") }
                }
            }
            Button {
                planner.remember(contact)
                var task = CRMTask()
                task.contactId = contact.id
                opportunityEditor = OpportunityEditor(task: task, listen: true, fixedContact: true)
            } label: {
                Label("Say an opportunity", systemImage: "mic.fill")
                    .font(.body.weight(.semibold))
            }
        } header: {
            Text("Opportunities")
        } footer: {
            Text("Tap and speak, e.g. “Explore Copilot training and projects, high priority”. Swipe left to delete. Also in Planner.")
        }
    }

    /// Appointments with this contact, and "Set an appointment" by voice.
    private var appointmentsSection: some View {
        Section {
            ForEach(planner.appointments(for: contact)) { appt in
                AppointmentRow(appointment: appt, contactName: contact.displayName)
                    .onTapGesture {
                        appointmentEditor = AppointmentEditor(appointment: appt, listen: false, fixedContact: true)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            deletePlanned { try await planner.delete(appt, token: $0) }
                        } label: { Label("Delete", systemImage: "trash") }
                    }
            }
            Button {
                planner.remember(contact)
                appointmentEditor = AppointmentEditor(appointment: AppointmentEditSheet.newAppointment(with: contact),
                                                      listen: true, fixedContact: true)
            } label: {
                Label("Set an appointment", systemImage: "calendar.badge.plus")
                    .font(.body.weight(.semibold))
            }
        } header: {
            Text("Appointments")
        } footer: {
            Text("Tap and say when, e.g. “Next Tuesday at 3pm for an hour about Copilot training”.")
        }
    }

    private var links: ContactLinks {
        ContactLinks(contact, office: details.office, countryCode: account.preferences.countryCode)
    }

    /// "seatown.com" → https://seatown.com; nil when it isn't a web address.
    static func webURL(_ raw: String) -> URL? {
        let text = raw.trimmed
        guard text.contains("."), !text.contains(" ") else { return nil }
        let full = text.lowercased().hasPrefix("http") ? text : "https://" + text
        guard let url = URL(string: full), url.host?.contains(".") == true else { return nil }
        return url
    }

    /// Every category, plus any this contact has that the list doesn't.
    private var categoryOptions: [String] {
        account.contactTags + contact.tagList.filter { tag in
            !account.contactTags.contains { ContactTags.same($0, tag) }
        }
    }

    private func toggle(_ tag: String) {
        if contact.hasTag(tag) {
            contact.tagList.removeAll { ContactTags.same($0, tag) }
        } else {
            contact.tagList.append(tag)
        }
    }

    private var title: String {
        if let merge, !keptSeparate { return merge.isLead ? "Update lead" : "Update contact" }
        return contact.id.isEmpty ? "New contact" : "Edit contact"
    }

    /// "Already in your contacts": what the scan adds, and a way out when
    /// the match is wrong.
    private func mergeBanner(_ merge: ContactMerge) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Label(merge.isLead
                      ? "\(merge.match.displayName) is already in your leads"
                      : "\(merge.match.displayName) is already in your contacts",
                      systemImage: "person.crop.circle.badge.checkmark")
                    .font(.subheadline.weight(.semibold))
                Text(mergeSummary(merge))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 2)
            Button("Save as a new contact instead") {
                contact = merge.asNew
                details = ContactNotes(parsing: merge.asNew.notes)
                keptSeparate = true
                onKeepSeparate()
            }
            .font(.footnote.weight(.semibold))
        }
    }

    private func mergeSummary(_ merge: ContactMerge) -> String {
        var parts = merge.changes.map { $0 == "Opportunities" ? "opportunities" : $0 }
        if cardImage != nil { parts.append("card photo") }
        let target = merge.isLead ? "Saving moves the lead to Contacts" : "Saving updates the contact"
        guard !parts.isEmpty else { return "Nothing new on this card. \(target) unchanged." }
        let list = ListFormatter.localizedString(byJoining: parts)
        let kept = merge.changes.isEmpty ? "" : " The old details are listed under Opportunities."
        return "\(target) with the new \(list).\(kept)"
    }
}
