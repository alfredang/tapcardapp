import SwiftUI

/// The "speak instead of typing" card at the top of the opportunity and
/// appointment forms: a big mic, what's being heard, and what happens next.
struct VoiceInputCard: View {
    let speech: SpeechRecognizer
    let hint: String
    /// The sentence is being read into the form.
    var understanding = false

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Button {
                if speech.isListening { speech.finish() } else { Task { await speech.start() } }
            } label: {
                Image(systemName: speech.isListening ? "waveform" : "mic.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .symbolEffect(.variableColor.iterative, isActive: speech.isListening)
                    .foregroundStyle(.white)
                    .frame(width: 60, height: 60)
                    .background(
                        Circle().fill(speech.isListening ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.gradientPrimary))
                    )
                    .shadow(color: Theme.primary.opacity(0.3), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(speech.isListening ? "Stop listening" : "Speak")

            VStack(alignment: .leading, spacing: 4) {
                Text(status)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isError ? .red : .primary)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if understanding { ProgressView() }
        }
        .padding(.vertical, 6)
    }

    private var isError: Bool {
        if case .unavailable = speech.phase { true } else { false }
    }

    private var status: String {
        if understanding { return "Filling in the form…" }
        switch speech.phase {
        case .listening: return "Listening…"
        case .finished: return speech.transcript.isEmpty ? "Didn't catch that" : "Heard"
        case .unavailable: return "Voice is off"
        case .idle: return "Tap the mic and speak"
        }
    }

    private var detail: String {
        switch speech.phase {
        case .unavailable(let message): return message
        case .listening, .finished:
            return speech.transcript.isEmpty ? hint : "“\(speech.transcript)”"
        case .idle: return hint
        }
    }
}

/// Pick one of your contacts (search by name or company), or none.
struct ContactPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let contacts: [Contact]
    let selectedId: String?
    let onPick: (Contact?) -> Void
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                Button {
                    onPick(nil); dismiss()
                } label: {
                    Label("No contact", systemImage: "person.crop.circle.badge.xmark")
                }
                ForEach(filtered) { contact in
                    Button {
                        onPick(contact); dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(contact.displayName).foregroundStyle(.primary)
                                if !contact.subtitle.isEmpty {
                                    Text(contact.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if contact.id == selectedId {
                                Image(systemName: "checkmark").foregroundStyle(Theme.primary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Name or company")
            .navigationTitle("Choose a contact")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private var filtered: [Contact] {
        let sorted = contacts.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        let q = query.trimmed
        guard !q.isEmpty else { return sorted }
        return sorted.filter {
            $0.name.localizedCaseInsensitiveContains(q) || $0.company.localizedCaseInsensitiveContains(q)
        }
    }
}

/// A coloured capsule for an opportunity's priority.
struct PriorityBadge: View {
    let priority: String

    var body: some View {
        Text(CRMTask.priorityLabel(priority))
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: Capsule())
    }

    private var color: Color {
        switch priority {
        case "HIGH": .red
        case "LOW": .gray
        default: .orange
        }
    }
}

/// One opportunity in a list: done toggle, title, contact, priority, tags, due.
struct OpportunityRow: View {
    let task: CRMTask
    var contactName: String?
    let onToggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.isDone ? .green : .secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isDone ? "Mark as open" : "Mark as done")

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.headline)
                    .strikethrough(task.isDone)
                    .foregroundStyle(task.isDone ? .secondary : .primary)
                HStack(spacing: 6) {
                    PriorityBadge(priority: task.priority)
                    if let contactName {
                        Label(contactName, systemImage: "person.fill")
                            .labelStyle(.titleAndIcon)
                            .lineLimit(1)
                    }
                    if let due = ISO8601.date(from: task.dueAt) {
                        Text("· due \(due.formatted(date: .abbreviated, time: .omitted))")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if !task.tagList.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(task.tagList, id: \.self) { tag in
                            Text(tag)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .foregroundStyle(Theme.primary)
                                .background(Theme.primary.opacity(0.1), in: Capsule())
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

/// One appointment in a list.
struct AppointmentRow: View {
    let appointment: Appointment
    var contactName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(contactName ?? appointment.name).font(.headline)
            if let start = ISO8601.date(from: appointment.startAt) {
                let end = ISO8601.date(from: appointment.endAt)
                Text(start.formatted(date: .abbreviated, time: .shortened)
                     + (end.map { " – " + $0.formatted(date: .omitted, time: .shortened) } ?? ""))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if let notes = appointment.notes, !notes.trimmed.isEmpty {
                Text(notes).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Text(Appointment.statusLabel(appointment.status))
                .font(.caption.weight(.semibold))
                .foregroundStyle(appointment.status == "CONFIRMED" ? .green : .secondary)
        }
        .contentShape(Rectangle())
    }
}

/// A text field with ✕ to clear it, for a dictation that came out wrong:
/// clear, then tap the mic and say it again.
struct ClearableField: View {
    let placeholder: String
    @Binding var text: String
    var onClear: () -> Void = {}

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(1...4)
            if !text.isEmpty {
                Button {
                    text = ""
                    onClear()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear")
            }
        }
    }
}
