import UIKit

/// Photos of scanned business cards, one per contact (keyed by contact id).
///
/// Stored with the account on the LahLah Card server
/// (`/api/mobile/contacts/{id}/card-image`), so they follow the user to a new
/// iPhone or Android phone and show on the web CRM. A copy is cached on this
/// device for offline use. A contact's `cardImageAt` says when its photo last
/// changed: a cached copy older than that is downloaded again. A photo saved
/// offline is uploaded on the next sync (`syncUploads`). A new scan of the
/// same person replaces the photo; deleting the contact deletes it on the
/// server too.
actor CardImageStore {
    static let shared = CardImageStore()

    /// Holds a scanned card's photo while its contact waits on sign-in.
    static let pendingID = "pending"

    private static let maxSide: CGFloat = 1600
    private static let versionsKey = "tapcard.cardImageVersions"
    private static let uploadsKey = "tapcard.cardImageUploads"
    private let fm = FileManager.default

    /// contact id → the server's `cardImageAt` of the cached copy.
    private var versions: [String: String] =
        UserDefaults.standard.dictionary(forKey: versionsKey) as? [String: String] ?? [:]
    /// Contact ids whose cached photo still has to be uploaded.
    private var uploads: Set<String> =
        Set(UserDefaults.standard.stringArray(forKey: uploadsKey) ?? [])

    // ─── Public API ─────────────────────────────────────────────────────────

    /// Keep the photo for a contact and upload it. Returns the server's
    /// `cardImageAt`, or nil when it is waiting to upload.
    @discardableResult
    func save(_ image: UIImage, for id: String, token: String?) async -> String? {
        guard !id.isEmpty, let data = Self.jpeg(image) else { return nil }
        try? data.write(to: localURL(id), options: .atomic)
        guard id != Self.pendingID else { return nil }
        uploads.insert(id)
        persist()
        return await upload(id, data: data, token: token)
    }

    /// The contact's photo: the cached copy when it is current, else the
    /// server's. `version` is the contact's `cardImageAt` ("" = none known).
    func image(for id: String, version: String, token: String?) async -> UIImage? {
        guard !id.isEmpty else { return nil }
        let cached = (try? Data(contentsOf: localURL(id))).flatMap(UIImage.init(data:))
        let current = version.isEmpty || versions[id] == version || uploads.contains(id)
        if let cached, current { return cached }
        guard !version.isEmpty, let token,
              let data = try? await TapcardAPI.fetchCardImage(token: token, contactID: id),
              let image = UIImage(data: data) else { return cached }
        try? data.write(to: localURL(id), options: .atomic)
        versions[id] = version
        persist()
        return image
    }

    /// Forget the cached copy. `remote` also removes it from the account
    /// (deleting a contact does that on the server by itself).
    func delete(_ id: String, remote: Bool = false, token: String? = nil) async {
        guard !id.isEmpty else { return }
        try? fm.removeItem(at: localURL(id))
        versions[id] = nil
        uploads.remove(id)
        persist()
        if remote, let token { try? await TapcardAPI.deleteCardImage(token: token, contactID: id) }
    }

    /// The pending photo becomes the saved contact's.
    func adoptPending(as id: String, token: String?) async {
        guard let data = try? Data(contentsOf: localURL(Self.pendingID)),
              let image = UIImage(data: data) else { return }
        await save(image, for: id, token: token)
        await delete(Self.pendingID)
    }

    /// Upload photos saved offline, and photos kept only on this phone by
    /// app versions before 1.7.0 (a cached file for a contact the server has
    /// no photo for). Returns contact id → new `cardImageAt`.
    func syncUploads(contacts: [Contact], token: String) async -> [String: String] {
        let withoutPhoto = Set(contacts.filter { $0.cardImageAt.isEmpty }.map(\.id))
        let known = Set(contacts.map(\.id))
        for id in withoutPhoto where fm.fileExists(atPath: localURL(id).path) && versions[id] == nil {
            uploads.insert(id)
        }
        uploads = uploads.filter(known.contains)
        persist()
        var saved: [String: String] = [:]
        for id in uploads {
            guard let data = try? Data(contentsOf: localURL(id)) else { uploads.remove(id); continue }
            if let version = await upload(id, data: data, token: token) { saved[id] = version }
        }
        persist()
        return saved
    }

    /// Sign-out: other people's card photos leave this device. They stay in
    /// the account for the next sign-in.
    func clearLocalCache() {
        try? fm.removeItem(at: localDir)
        versions = [:]
        uploads = []
        persist()
    }

    // ─── Internals ──────────────────────────────────────────────────────────

    private func upload(_ id: String, data: Data, token: String?) async -> String? {
        guard let token,
              let version = try? await TapcardAPI.uploadCardImage(token: token, contactID: id, jpeg: data)
        else { return nil }
        uploads.remove(id)
        versions[id] = version
        persist()
        return version
    }

    private func persist() {
        UserDefaults.standard.set(versions, forKey: Self.versionsKey)
        UserDefaults.standard.set(Array(uploads), forKey: Self.uploadsKey)
    }

    private var localDir: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("CardImages", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private func localURL(_ id: String) -> URL {
        let safe = id.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return localDir.appendingPathComponent((safe.isEmpty ? "card" : safe) + ".jpg")
    }

    /// Longest side capped at 1600 px — sharp enough to read, ~200–400 KB.
    private static func jpeg(_ image: UIImage) -> Data? {
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height, 1))
        guard scale < 1 else { return image.jpegData(compressionQuality: 0.8) }
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }
}
