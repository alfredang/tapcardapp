import Foundation

/// How long LahLah Card stays signed in on this device before asking again
/// (Settings → Security → Stay signed in). A device setting, not synced.
///
/// When it runs out the app asks to sign in again: with Face ID when that's
/// on, otherwise on the sign-in screen (email code, Apple, Google, password).
/// The server's own token (30 days, renewed daily while the app is used) is
/// separate: this only ever asks sooner.
enum SessionDuration: Int, CaseIterable, Identifiable, Sendable {
    /// Every time the app opens, or comes back after a minute away.
    case always = 0
    case threeDays = 3
    case sevenDays = 7
    case thirtyDays = 30

    static let `default`: SessionDuration = .sevenDays
    /// Time away that counts as "opening the app again" under `.always`.
    static let alwaysGrace: TimeInterval = 60

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .always: "Every time I open the app"
        case .threeDays: "3 days"
        case .sevenDays: "7 days"
        case .thirtyDays: "30 days"
        }
    }

    /// Seconds a sign-in lasts; nil for `.always`.
    var lifetime: TimeInterval? {
        self == .always ? nil : TimeInterval(rawValue) * 86_400
    }

    // ─── Storage ────────────────────────────────────────────────────────────

    private static let key = "tapcard.sessionDuration"

    /// The saved choice. Someone who already used Face ID unlock (which used
    /// to ask on every open) keeps that until they pick a duration.
    static func load(biometricEnabled: Bool) -> SessionDuration {
        guard let raw = UserDefaults.standard.object(forKey: key) as? Int,
              let value = SessionDuration(rawValue: raw) else {
            return biometricEnabled ? .always : .default
        }
        return value
    }

    func save() { UserDefaults.standard.set(rawValue, forKey: Self.key) }
}
