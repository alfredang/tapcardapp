import SwiftUI

/// Lays its children out left to right, wrapping onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

/// A category pill: filled when selected.
struct TagChip: View {
    let title: String
    var count: Int? = nil
    var selected: Bool
    var systemImage: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage { Image(systemName: systemImage).font(.caption.weight(.semibold)) }
                Text(title).font(.subheadline.weight(.medium))
                if let count { Text("\(count)").font(.caption).opacity(0.7) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(selected ? Color.white : Theme.primary)
            .background(
                Capsule().fill(selected ? Theme.primary : Theme.primary.opacity(0.10))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Add, rename, reorder and delete contact categories. Renaming or deleting
/// updates every contact that has the category.
struct TagManagerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AccountStore.self) private var account

    /// All contacts, to count and update.
    let contacts: [Contact]
    /// Called with the contacts as saved after a rename or delete.
    let onContactsChanged: ([Contact]) -> Void

    @State private var adding = false
    @State private var newName = ""
    @State private var renaming: String?
    @State private var renameText = ""
    @State private var confirmDelete: String?
    @State private var working = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(account.contactTags, id: \.self) { tag in
                        Button {
                            renameText = tag
                            renaming = tag
                        } label: {
                            HStack {
                                Label(tag, systemImage: "tag")
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text("\(count(tag))").foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button(role: .destructive) { confirmDelete = tag } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                    .onMove { account.moveTags(fromOffsets: $0, toOffset: $1) }

                    Button {
                        newName = ""
                        adding = true
                    } label: {
                        Label("Add category", systemImage: "plus.circle.fill")
                    }
                } footer: {
                    Text("Tap a category to rename it, swipe to delete. Changes apply to every contact in it, here and on the web.")
                }
            }
            .listStyle(.insetGrouped)
            .disabled(working)
            .overlay { if working { ProgressView().controlSize(.large) } }
            .navigationTitle("Categories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .alert("New category", isPresented: $adding) {
                TextField("Name", text: $newName)
                Button("Add") { account.addTag(newName) }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Rename category", isPresented: Binding(
                get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $renameText)
                Button("Save") {
                    if let old = renaming { run { try await account.renameTag(old, to: renameText, in: contacts) } }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                if let old = renaming, count(old) > 0 {
                    Text("\(count(old)) contact\(count(old) == 1 ? "" : "s") will move to the new name.")
                }
            }
            .confirmationDialog(
                "Delete “\(confirmDelete ?? "")”?",
                isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete category", role: .destructive) {
                    if let tag = confirmDelete { run { try await account.deleteTag(tag, in: contacts) } }
                }
            } message: {
                if let tag = confirmDelete, count(tag) > 0 {
                    Text("It is removed from \(count(tag)) contact\(count(tag) == 1 ? "" : "s"). The contacts are kept.")
                }
            }
            .alert("Couldn't update the category", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
    }

    private func count(_ tag: String) -> Int {
        contacts.filter { $0.hasTag(tag) }.count
    }

    private func run(_ change: @escaping () async throws -> [Contact]) {
        working = true
        Task {
            do { onContactsChanged(try await change()) }
            catch { errorMessage = error.localizedDescription }
            working = false
        }
    }
}
