import AppIntents
import Observation

/// A voice capture asked for from outside the app (Siri, Shortcuts, the
/// Action button): the app opens on Planner, already listening.
@MainActor
@Observable
final class VoiceLaunch {
    enum Request: Equatable { case opportunity, appointment }

    static let shared = VoiceLaunch()
    var request: Request?
}

struct AddOpportunityIntent: AppIntent {
    static let title: LocalizedStringResource = "Add an opportunity"
    static let description = IntentDescription("Opens LahLah Card listening, so you can say the opportunity.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        VoiceLaunch.shared.request = .opportunity
        return .result()
    }
}

struct SetAppointmentIntent: AppIntent {
    static let title: LocalizedStringResource = "Set an appointment"
    static let description = IntentDescription("Opens LahLah Card listening, so you can say who and when.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        VoiceLaunch.shared.request = .appointment
        return .result()
    }
}

/// "Hey Siri, add an opportunity in LahLah Card."
struct TapcardShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddOpportunityIntent(),
                    phrases: ["Add an opportunity in \(.applicationName)",
                              "New opportunity in \(.applicationName)",
                              "Add opportunity to \(.applicationName)"],
                    shortTitle: "Add opportunity",
                    systemImageName: "lightbulb")
        AppShortcut(intent: SetAppointmentIntent(),
                    phrases: ["Set an appointment in \(.applicationName)",
                              "Book an appointment in \(.applicationName)",
                              "New appointment in \(.applicationName)"],
                    shortTitle: "Set appointment",
                    systemImageName: "calendar.badge.plus")
    }
}
