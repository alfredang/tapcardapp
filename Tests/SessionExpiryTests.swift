import XCTest
@testable import Tapcard

/// Answers every request the app makes with a canned status, so the tests
/// never touch the live backend.
private final class StubProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var unauthorized = false
    nonisolated(unsafe) static var refreshStatus = 200
    nonisolated(unsafe) static var requestedPaths: [String] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let path = request.url?.path ?? ""
        Self.requestedPaths.append(path)
        var status = 200
        var body = "{}"
        if path == "/api/mobile/token/refresh" {
            status = Self.unauthorized ? 401 : Self.refreshStatus
            body = status == 200
                ? #"{"token":"fresh-token","user":{"id":"u1","name":"Jane","email":"jane@acme.sg"}}"#
                : #"{"error":"Unauthorized"}"#
        } else if Self.unauthorized {
            status = 401
            body = #"{"error":"Unauthorized"}"#
        } else if path == "/api/mobile/contacts" {
            body = #"{"contact":{"id":"c1","name":"Terence Tan","company":"CPLC Singapore"}}"#
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
final class SessionExpiryTests: XCTestCase {
    override func setUp() async throws {
        URLProtocol.registerClass(StubProtocol.self)
        StubProtocol.unauthorized = false
        StubProtocol.refreshStatus = 200
        StubProtocol.requestedPaths = []
        UserDefaults.standard.removeObject(forKey: "tapcard.tokenRefreshedAt")
    }

    override func tearDown() async throws {
        URLProtocol.unregisterClass(StubProtocol.self)
    }

    private var scanned: Contact {
        var c = Contact()
        c.name = "Terence Tan"; c.position = "Director, Carbon Management"; c.company = "CPLC Singapore"
        return c
    }

    /// Let the main queue deliver the session-expired notification.
    private func settle() async { try? await Task.sleep(for: .milliseconds(200)) }

    /// The reported bug: a save answered 401 showed "Unauthorized" and went
    /// nowhere. Now it ends the session with a reason and keeps the contact.
    func testRejectedTokenEndsSessionAndKeepsTheScannedContact() async {
        let store = AccountStore()
        store.startSession(AuthResult(token: "stale-token", name: "Jane", email: "jane@acme.sg"))
        await settle()
        StubProtocol.unauthorized = true

        do {
            _ = try await store.saveContact(scanned)
            XCTFail("a rejected token must not save")
        } catch {
            XCTAssertEqual(error.localizedDescription, "Your session has expired. Please sign in again.")
            XCTAssertFalse(error.localizedDescription.contains("Unauthorized"))
        }
        await settle()

        XCTAssertFalse(store.isSignedIn)
        XCTAssertEqual(store.sessionNotice, "Your session has expired. Please sign in again.")
        XCTAssertEqual(store.pendingContact, scanned, "the scan is kept for after sign-in")
        XCTAssertEqual(store.email, "jane@acme.sg", "the account stays known on this device")

        // Signing in again clears the notice; the kept contact then saves.
        StubProtocol.unauthorized = false
        store.startSession(AuthResult(token: "new-token", name: "Jane", email: "jane@acme.sg"))
        XCTAssertNil(store.sessionNotice)
        let saved = try? await store.saveContact(store.pendingContact ?? Contact())
        XCTAssertEqual(saved?.id, "c1")
        store.signOut()
    }

    func testOpeningTheAppRenewsTheTokenOnceADay() async {
        let store = AccountStore()
        store.startSession(AuthResult(token: "old-token", name: nil, email: "jane@acme.sg"))
        await settle()
        // A fresh sign-in counts as renewed; a day later the app asks again.
        await store.refreshSession()
        XCTAssertEqual(store.token, "old-token")
        UserDefaults.standard.removeObject(forKey: "tapcard.tokenRefreshedAt")
        await store.refreshSession()
        XCTAssertEqual(store.token, "fresh-token")
        store.signOut()
    }

    /// Before the backend has the renewal route (404), or offline, the
    /// session carries on with the token it has.
    func testRenewalFailureOtherThanRejectionKeepsTheSession() async {
        let store = AccountStore()
        store.startSession(AuthResult(token: "old-token", name: nil, email: "jane@acme.sg"))
        await settle()
        UserDefaults.standard.removeObject(forKey: "tapcard.tokenRefreshedAt")
        StubProtocol.refreshStatus = 404
        await store.refreshSession()
        await settle()
        XCTAssertEqual(store.token, "old-token")
        XCTAssertNil(store.sessionNotice)
        store.signOut()
    }

    func testAppearanceDefaultsToSystem() {
        XCTAssertNil(AppAppearance.system.colorScheme)
        XCTAssertEqual(AppAppearance.light.colorScheme, .light)
        XCTAssertEqual(AppAppearance.dark.colorScheme, .dark)
        XCTAssertEqual(AppAppearance(rawValue: "") ?? .system, .system)
        // The welcome screen is light by default; a chosen Dark still wins.
        XCTAssertEqual(AppAppearance.system.shown(signedOut: true), .light)
        XCTAssertEqual(AppAppearance.dark.shown(signedOut: true), .dark)
        XCTAssertEqual(AppAppearance.system.shown(signedOut: false), .system)
    }
}
