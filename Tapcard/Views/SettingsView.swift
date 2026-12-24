import SwiftUI

struct SettingsView: View {
    @Environment(AccountStore.self) private var account
    @Environment(\.openURL) private var openURL

    @State private var showDeleteConfirm = false
    @State private var isDeleting = false
    @State private var deleteError: String?
    @State private var biometricError: String?
    @State private var changingBiometrics = false
    @State private var preferenceError: String?
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system
    @AppStorage(PhoneContacts.enabledKey) private var saveToPhoneContacts = true
    @State private var phoneContactsDenied = PhoneContacts.isDenied
    @State private var addingAll = false
    @State private var addAllResult: String?

    private func addAllContacts(everyone: Bool) async {
        addingAll = true
        defer { addingAll = false }
        let summary = await account.syncPhoneContacts(everyone: everyone)
        phoneContactsDenied = PhoneContacts.isDenied
        guard let summary, !summary.denied else {
            if summary == nil, everyone { addAllResult = "Couldn't load your contacts. Check your connection and try again." }
            return
        }
        guard everyone || summary.total > 0 else { return }
        let people = summary.total == 1 ? "1 contact" : "\(summary.total) contacts"
        addAllResult = summary.added + summary.updated == 0
            ? (summary.total == 1 ? "Your contact is already in your iPhone Contacts."
                                  : "All \(people) are already in your iPhone Contacts.")
            : "Added \(summary.added) and updated \(summary.updated) of your \(people) in your iPhone Contacts."
    }

    private var securityFooter: String {
        let how = account.biometricEnabled
            ? "unlock with \(BiometricAuthService.label)"
            : "sign in again with an email code, Apple, Google or your password"
        if account.sessionDuration == .always {
            return "Each time you open LahLah Card, or come back after a minute away, you \(how)."
        }
        return "LahLah Card stays signed in for \(account.sessionDuration.label). After that you \(how)."
    }

    var body: some View {
        Form {
            if let card = primaryCard {
                Section {
                    NavigationLink {
                        CardDesignSettingsView(cardID: card.id)
                    } label: {
                        HStack {
                            Label("Card design", systemImage: "paintpalette")
                            Spacer()
                            // An uploaded or Apple Intelligence banner is "Custom".
                            if let banner = customBanner(of: card) {
                                Text("Custom").foregroundStyle(.secondary)
                                Color.clear.frame(width: 34, height: 22)
                                    .overlay { CardImageView(source: banner) }
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                            } else {
                                Text(design(of: card).designName)
                                    .foregroundStyle(.secondary)
                                CardDesignBanner(theme: design(of: card))
                                    .frame(width: 34, height: 22)
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                        }
                    }
                    NavigationLink {
                        EditCardView(saved: card)
                    } label: {
                        Label("Edit card details", systemImage: "pencil")
                    }
                } header: {
                    Text("Your card")
                } footer: {
                    Text("Designs, colours and details update your live card on the web instantly.")
                }
            }

            Section {
                Picker(selection: Binding(
                    get: { account.preferences.countryCode },
                    set: { code in Task { preferenceError = await account.updatePreferences(countryCode: code) } })
                ) {
                    ForEach(countries) { country in
                        Text("\(country.label)  +\(country.code)").tag(country.code)
                    }
                } label: {
                    Label("Country code", systemImage: "globe.asia.australia")
                }
                .pickerStyle(.navigationLink)

                Picker(selection: Binding(
                    get: { account.preferences.qrMode },
                    set: { mode in Task { preferenceError = await account.updatePreferences(qrMode: mode) } })
                ) {
                    ForEach(QRMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                } label: {
                    Label("QR code opens", systemImage: "qrcode")
                }

                if let card = primaryCard {
                    whatsappStatus(for: card)
                }

                NavigationLink {
                    WhatsAppQRLinkView()
                } label: {
                    LabeledContent {
                        Text(account.preferences.whatsappQr.isEmpty ? "Opens a chat" : "Adds contact")
                            .foregroundStyle(.secondary)
                    } label: {
                        Label("WhatsApp QR", systemImage: "qrcode.viewfinder")
                    }
                }
            } header: {
                Text("Sharing")
            } footer: {
                Text("Local numbers on your card get +\(account.preferences.countryCode) added, so anyone who scans your QR lands in a WhatsApp chat with you — or, with your WhatsApp QR added, saves you as a contact. Synced with your account — also at tapcard.tertiaryinfotech.com/settings.")
            }

            Section {
                Picker(selection: $appearance) {
                    ForEach(AppAppearance.allCases) { option in
                        Text(option.label).tag(option)
                    }
                } label: {
                    Label("Theme", systemImage: "circle.lefthalf.filled")
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Appearance")
            } footer: {
                Text("System follows your iPhone's light or dark setting. Your card designs keep their own colours.")
            }

            if account.isSignedIn {
                Section {
                    Toggle(isOn: Binding(
                        get: { account.biometricEnabled },
                        set: { enabled in
                            changingBiometrics = true
                            Task {
                                do { try await account.setBiometricEnabled(enabled) }
                                catch { biometricError = error.localizedDescription }
                                changingBiometrics = false
                            }
                        })) {
                        Label("Log in with \(BiometricAuthService.label)",
                              systemImage: BiometricAuthService.label == "Touch ID" ? "touchid" : "faceid")
                    }
                    .disabled(changingBiometrics || (!account.biometricEnabled && !BiometricAuthService.isAvailable))
                    Picker(selection: Binding(
                        get: { account.sessionDuration },
                        set: { account.setSessionDuration($0) })) {
                        ForEach(SessionDuration.allCases) { Text($0.label).tag($0) }
                    } label: {
                        Label("Stay signed in", systemImage: "clock.badge.checkmark")
                    }
                    .pickerStyle(.menu)
                } header: { Text("Security") }
                footer: { Text(securityFooter) }
            }

            if account.isSignedIn {
                Section {
                    Toggle(isOn: $saveToPhoneContacts) {
                        Label("Save to iPhone Contacts", systemImage: "person.crop.circle.badge.plus")
                    }
                    .accessibilityIdentifier("settings.saveToPhoneContacts")
                    .onChange(of: saveToPhoneContacts) { _, on in
                        if on { Task { await addAllContacts(everyone: false) } }
                    }
                    Button {
                        Task { await addAllContacts(everyone: true) }
                    } label: {
                        HStack {
                            Label("Add all contacts now", systemImage: "square.and.arrow.down.on.square")
                            Spacer()
                            if addingAll { ProgressView() }
                        }
                    }
                    .disabled(addingAll)
                    .accessibilityIdentifier("settings.addAllContacts")
                    if phoneContactsDenied {
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        } label: {
                            Label("Allow Contacts in Settings", systemImage: "gear")
                        }
                    }
                } header: {
                    Text("Contacts")
                } footer: {
                    Text(addAllResult ?? (phoneContactsDenied
                        ? "LahLah Card isn't allowed to use your Contacts. Allow it in Settings → Apps → LahLah Card → Contacts."
                        : "People you save in LahLah Card are added to your iPhone Contacts, so WhatsApp, Phone and Messages show their names. Someone already there only gets the missing details."))
                }
            }

            Section {
                aiRow("Smart card parsing", available: parsingAvailable)
                if !parsingAvailable {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    } label: {
                        Label("Enable in Settings", systemImage: "gear")
                    }
                }
            } header: {
                Text("Apple Intelligence")
            } footer: {
                Text(parsingAvailable
                     ? "Apple Intelligence is active: scanned cards are parsed by the on-device model."
                     : "Turn on Apple Intelligence (Settings → Apple Intelligence & Siri) and wait for the model download. It powers smarter card parsing — everything runs on-device.")
            }

            if account.isSignedIn {
                Section {
                    Button("Sign Out", role: .destructive) {
                        account.signOut()
                    }
                } footer: {
                    Text("Signs out on this device. Your cards, contacts and planner stay in your account.")
                }
            }

            if account.email != nil {
                Section {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        if isDeleting {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Deleting account…")
                            }
                        } else {
                            Text("Delete Account")
                        }
                    }
                    .disabled(isDeleting)
                } footer: {
                    Text("Permanently deletes your LahLah Card account and published cards. This cannot be undone.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Delete your LahLah Card account?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Account", role: .destructive, action: deleteAccount)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes your account and all cards you've published. This cannot be undone.")
        }

        .alert("Biometric login", isPresented: Binding(get: { biometricError != nil }, set: { if !$0 { biometricError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(biometricError ?? "") }
        .alert("Couldn't save setting", isPresented: Binding(get: { preferenceError != nil }, set: { if !$0 { preferenceError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(preferenceError ?? "") }
        .alert("Couldn't delete account", isPresented: errorBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteError ?? "")
        }
    }

    private var primaryCard: SavedCard? { account.cards.first }

    private func design(of card: SavedCard) -> CardTheme { card.details?.theme ?? .modern }

    private func customBanner(of card: SavedCard) -> String? {
        guard let banner = card.details?.coverBanner.trimmed, !banner.isEmpty else { return nil }
        return banner
    }

    /// The picker list, plus the saved code if it isn't one of ours.
    private var countries: [DialCountry] {
        let code = account.preferences.countryCode
        return DialCountry.all.contains { $0.code == code } ? DialCountry.all : [DialCountry.named(code)] + DialCountry.all
    }

    /// Which number the WhatsApp QR chats with — the thing that was broken
    /// when local numbers lacked a country code — so it's checkable at a glance.
    @ViewBuilder
    private func whatsappStatus(for card: SavedCard) -> some View {
        let code = account.preferences.countryCode
        if let details = card.details, let number = WhatsAppLink.number(for: details, countryCode: code) {
            LabeledContent {
                Text(PhoneNumber.display(digits: number, countryCode: code))
                    .foregroundStyle(.secondary)
            } label: {
                HStack(spacing: 8) {
                    WhatsAppGlyph().frame(width: 18, height: 18)
                    Text("WhatsApp chats with")
                }
            }
        } else {
            NavigationLink {
                EditCardView(saved: card)
            } label: {
                Label("Add a mobile or WhatsApp number", systemImage: "exclamationmark.circle")
                    .foregroundStyle(.orange)
            }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })
    }

    private func deleteAccount() {
        isDeleting = true
        Task {
            do {
                try await account.deleteAccount()
            } catch {
                deleteError = error.localizedDescription
            }
            isDeleting = false
        }
    }

    private func aiRow(_ title: String, available: Bool) -> some View {
        HStack {
            Label(title, systemImage: "sparkles")
            Spacer()
            Text(available ? "On" : "Off")
                .foregroundStyle(available ? Theme.success : .secondary)
                .fontWeight(.medium)
        }
    }

    private var parsingAvailable: Bool {
        if #available(iOS 26.0, *) { AIContactExtractor.isAvailable } else { false }
    }
}
