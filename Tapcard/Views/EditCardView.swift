import SwiftUI

/// In-app editor for a published card — the mobile-first "revert and edit"
/// loop. Same shared form + live preview as the scan flow; saving PATCHes the
/// backend and refreshes the local list, so the web card updates instantly.
struct EditCardView: View {
    @Environment(AccountStore.self) private var account
    @Environment(\.dismiss) private var dismiss

    let cardID: String
    @State private var card: BusinessCard
    /// The card as the editor opened it; saving sends what differs from it.
    private let original: BusinessCard
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var focusedField: CardField?

    init(saved: SavedCard) {
        cardID = saved.id
        var initial = saved.details ?? BusinessCard()
        if initial.fullName.trimmed.isEmpty { initial.fullName = saved.fullName }
        if initial.company.trimmed.isEmpty { initial.company = saved.company }
        original = initial
        var editing = initial
        editing.fillWhatsAppFromMobile()
        _card = State(initialValue: editing)
    }

    var body: some View {
        Form {
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.subheadline)
                }
            }

            Section {
                CardPreviewView(editing: $card, ctaTitle: "Save changes") {
                    save()
                }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                Button {
                    focusedField = .fullName
                } label: {
                    Label("Edit fields", systemImage: "pencil")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
            } header: {
                Text("Your card — tap any line to edit")
            } footer: {
                Text("Edit directly on the card; more fields below.")
            }

            CardFormFields(card: $card, focus: $focusedField)

            Section {
                Button {
                    save()
                } label: {
                    HStack(spacing: 8) {
                        if isSaving { ProgressView() }
                        Text("Save changes").font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(isSaving || !card.isValid)
            } footer: {
                Text("Changes publish immediately to your live card.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Edit card")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func save() {
        errorMessage = nil
        isSaving = true
        Task {
            if let error = await account.saveCard(cardID, details: card, editedFrom: original) {
                errorMessage = error
            } else {
                dismiss()
            }
            isSaving = false
        }
    }
}
