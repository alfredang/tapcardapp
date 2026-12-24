import Foundation

/// Result of a successful onboarding call.
struct OnboardResponse: Codable {
    let ok: Bool
    let isNewAccount: Bool
    let email: String
    let password: String?
    let card: PublishedCard
}

enum APIError: LocalizedError {
    case server(String)
    case invalidResponse
    /// The bearer token was rejected (HTTP 401) — it has expired or been
    /// revoked. `AccountStore` hears about it and returns the app to sign-in.
    case sessionExpired

    static let sessionExpiredMessage = "Your session has expired. Please sign in again."

    var errorDescription: String? {
        switch self {
        case .server(let message): message
        case .invalidResponse: "The server returned an unexpected response."
        case .sessionExpired: Self.sessionExpiredMessage
        }
    }
}

extension Notification.Name {
    /// Posted when the server rejects the session's token. `object` is the
    /// rejected token, so a reply to an older session can't end a newer one.
    static let tapcardSessionExpired = Notification.Name("tapcard.sessionExpired")
}

/// Thin client for the LahLah Card backend deployed on Coolify.
enum TapcardAPI {
    /// POST the scanned + edited card to `/api/mobile/onboard`. The backend
    /// finds-or-creates the account and publishes the digital card, persisting
    /// everything to the Coolify Postgres. Returns the public card URL.
    /// Signed in, `token` attaches the card to that account; without it the
    /// backend files the card under the card's own email.
    static func onboard(_ card: BusinessCard, token: String? = nil) async throws -> OnboardResponse {
        let url = Constants.apiBaseURL.appendingPathComponent(Constants.onboardPath)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !Constants.mobileKey.isEmpty {
            request.setValue(Constants.mobileKey, forHTTPHeaderField: "x-tapcard-key")
        }
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(OnboardRequest(card))
        request.timeoutInterval = 30

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }

        if !(200...299).contains(http.statusCode) {
            if http.statusCode == 401, let token { throw sessionExpired(token) }
            if let err = try? JSONDecoder().decode(ServerError.self, from: data) {
                throw APIError.server(err.error)
            }
            throw APIError.server("Request failed (HTTP \(http.statusCode)).")
        }

        do {
            return try JSONDecoder().decode(OnboardResponse.self, from: data)
        } catch {
            throw APIError.invalidResponse
        }
    }

    /// DELETE the account behind `email` via `/api/mobile/delete-account`. The
    /// backend deactivates + anonymizes the account (App Store Guideline
    /// 5.1.1(v)). `password` is sent when the app holds it (Keychain) so the
    /// backend can verify ownership; it is optional because returning accounts
    /// are not issued a password on this device.
    static func deleteAccount(email: String, password: String?) async throws {
        let url = Constants.apiBaseURL.appendingPathComponent(Constants.deleteAccountPath)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !Constants.mobileKey.isEmpty {
            request.setValue(Constants.mobileKey, forHTTPHeaderField: "x-tapcard-key")
        }
        request.httpBody = try JSONEncoder().encode(DeleteAccountRequest(email: email, password: password))
        request.timeoutInterval = 30

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }

        if !(200...299).contains(http.statusCode) {
            if let err = try? JSONDecoder().decode(ServerError.self, from: data) {
                throw APIError.server(err.error)
            }
            throw APIError.server("Request failed (HTTP \(http.statusCode)).")
        }
    }

    private struct ServerError: Codable { let error: String }

    /// Tell the app the token was rejected, and give the caller the error to
    /// throw. Every token-authenticated request funnels a 401 through here.
    static func sessionExpired(_ token: String) -> APIError {
        NotificationCenter.default.post(name: .tapcardSessionExpired, object: token)
        return .sessionExpired
    }
}

/// Wire format for the account-deletion request. `password` is omitted from the
/// JSON when nil so the backend treats it as "not provided".
private struct DeleteAccountRequest: Encodable {
    let email: String
    let password: String?
}

/// Wire format for the onboarding request — non-empty fields only, so the
/// backend's optional-URL/email validators don't reject blank strings.
private struct OnboardRequest: Encodable {
    let fullName: String
    let email: String
    let jobTitle: String?
    let tagline: String?
    let company: String?
    let mobile: String?
    let officePhone: String?
    let whatsapp: String?
    let website: String?
    let address: String?
    let bio: String?
    let profilePhoto: String?
    let coverBanner: String?
    let linkedin: String?
    let facebook: String?
    let instagram: String?
    let twitter: String?
    let theme: String
    let accentColor: String

    init(_ card: BusinessCard) {
        func opt(_ s: String) -> String? {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        fullName = card.fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        email = card.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        jobTitle = opt(card.jobTitle)
        tagline = opt(card.tagline)
        company = opt(card.company)
        mobile = opt(card.mobile)
        officePhone = opt(card.officePhone)
        whatsapp = opt(card.whatsapp)
        website = opt(card.website)
        address = opt(card.composedAddress)
        bio = opt(card.bio)
        profilePhoto = opt(card.profilePhoto)
        coverBanner = opt(card.coverBanner)
        linkedin = opt(card.linkedin)
        facebook = opt(card.facebook)
        instagram = opt(card.instagram)
        twitter = opt(card.twitter)
        theme = card.theme.rawValue
        accentColor = card.accentColor
    }
}
