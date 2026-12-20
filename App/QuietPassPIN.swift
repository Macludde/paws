import CryptoKit
import Foundation
import Security

/// The trusted person's 4-digit code that approves emergency access at zero energy.
/// Lives only in this iPhone's Keychain; there is no sync, recovery or reset.
actor QuietPassPIN {
    static let shared = QuietPassPIN()

    private let store: QuietPassPINStore
    private let now: () -> Date

    init(store: QuietPassPINStore = KeychainQuietPassPINStore(), now: @escaping () -> Date = Date.init) {
        self.store = store
        self.now = now
    }

    func isConfigured() throws -> Bool {
        try store.load() != nil
    }

    /// Sets the first code when `currentPIN` is nil, otherwise changes it after checking `currentPIN`.
    func configure(newPIN: String, currentPIN: String?) throws {
        guard QuietPassPINRecord.isValid(newPIN) else { throw QuietPassPINError.invalidFormat }
        let replacement = try QuietPassPINRecord(pin: newPIN)
        guard let currentPIN else {
            guard try store.load() == nil else { throw QuietPassPINError.alreadyConfigured }
            try store.add(replacement)
            return
        }
        try attempt(currentPIN, replacingWith: replacement)
    }

    /// Returns normally only for the correct code outside a cooldown.
    func verify(_ pin: String) throws {
        try attempt(pin, replacingWith: nil)
    }

    private func attempt(_ pin: String, replacingWith replacement: QuietPassPINRecord?) throws {
        guard QuietPassPINRecord.isValid(pin) else { throw QuietPassPINError.invalidFormat }
        guard var record = try store.load() else { throw QuietPassPINError.notConfigured }
        let original = record
        let result = record.check(pin, at: now())
        if result == .accepted, let replacement { record = replacement }
        // A failure only counts once it is saved; if it cannot be saved, nothing is approved.
        if record != original { try store.update(record) }
        switch result {
        case .accepted: return
        case .rejected: throw QuietPassPINError.incorrect
        case .coolingDown(let until): throw QuietPassPINError.coolingDown(until: until)
        }
    }
}

// MARK: - Record

/// Salted HMAC of the code plus the wrong-code cooldown. Pure value logic, no Keychain access.
struct QuietPassPINRecord: Codable, Equatable {
    static let maxFailures = 5
    static let cooldown: TimeInterval = 5 * 60

    enum Check: Equatable {
        case accepted
        case rejected
        case coolingDown(until: Date)
    }

    private(set) var salt: Data
    private(set) var hash: Data
    private(set) var failures = 0
    private(set) var lockedUntil: Date?

    /// Exactly four ASCII digits; leading zeros count.
    static func isValid(_ pin: String) -> Bool {
        pin.utf8.count == 4 && pin.utf8.allSatisfy { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }
    }

    init(pin: String, salt: Data = QuietPassPINRecord.randomSalt()) throws {
        guard Self.isValid(pin) else { throw QuietPassPINError.invalidFormat }
        self.salt = salt
        hash = Data(HMAC<SHA256>.authenticationCode(for: Data(pin.utf8), using: SymmetricKey(data: salt)))
    }

    static func randomSalt() -> Data {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }

    /// Checks `pin`, updating the failure count and cooldown. Persist the record whenever it changes.
    mutating func check(_ pin: String, at now: Date) -> Check {
        if let until = lockedUntil {
            // A clock set backwards must not stretch the cooldown beyond its length.
            let capped = min(until, now.addingTimeInterval(Self.cooldown))
            if now < capped {
                lockedUntil = capped
                return .coolingDown(until: capped)
            }
            lockedUntil = nil
        }
        let valid = Self.isValid(pin)
            && HMAC<SHA256>.isValidAuthenticationCode(hash, authenticating: Data(pin.utf8), using: SymmetricKey(data: salt))
        if valid {
            failures = 0
            return .accepted
        }
        failures += 1
        guard failures >= Self.maxFailures else { return .rejected }
        failures = 0
        let until = now.addingTimeInterval(Self.cooldown)
        lockedUntil = until
        return .coolingDown(until: until)
    }
}

// MARK: - Errors

enum QuietPassPINError: LocalizedError, Equatable {
    case invalidFormat
    case notConfigured
    case alreadyConfigured
    case incorrect
    case coolingDown(until: Date)
    case unavailable

    var errorDescription: String? {
        switch self {
        case .invalidFormat:
            String(localized: "Enter a 4-digit code.")
        case .notConfigured:
            String(localized: "No Quiet Pass PIN is set on this iPhone.")
        case .alreadyConfigured:
            String(localized: "A Quiet Pass PIN is already set. Enter the current code to change it.")
        case .incorrect:
            String(localized: "That code isn’t right.")
        case .coolingDown(let until):
            String(localized: "Too many wrong codes. Try again at \(until.formatted(date: .omitted, time: .shortened)).")
        case .unavailable:
            String(localized: "The Quiet Pass PIN isn’t available right now. Unlock your iPhone and try again.")
        }
    }
}

// MARK: - Storage

protocol QuietPassPINStore {
    /// Nil only when no code was ever set; throws when the record exists but cannot be read.
    func load() throws -> QuietPassPINRecord?
    /// Fails rather than overwrite an existing record.
    func add(_ record: QuietPassPINRecord) throws
    func update(_ record: QuietPassPINRecord) throws
}

/// One generic-password item, readable only while this device is unlocked, never synced or backed up to another device.
struct KeychainQuietPassPINStore: QuietPassPINStore {
    // The original Keychain service must stay unchanged for existing PINs and cooldowns.
    var service = (Bundle.main.bundleIdentifier ?? "Paws") + ".defibrillator"
    var account = "pin"

    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
    }

    func load() throws -> QuietPassPINRecord? {
        var lookup = query
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        switch SecItemCopyMatching(lookup as CFDictionary, &result) {
        case errSecSuccess:
            guard let data = result as? Data,
                  let record = try? JSONDecoder().decode(QuietPassPINRecord.self, from: data)
            else { throw QuietPassPINError.unavailable }
            return record
        case errSecItemNotFound:
            return nil
        default:
            throw QuietPassPINError.unavailable
        }
    }

    func add(_ record: QuietPassPINRecord) throws {
        var item = query
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        item[kSecValueData as String] = try encode(record)
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw QuietPassPINError.unavailable }
    }

    func update(_ record: QuietPassPINRecord) throws {
        let changes = [kSecValueData as String: try encode(record)]
        guard SecItemUpdate(query as CFDictionary, changes as CFDictionary) == errSecSuccess else {
            throw QuietPassPINError.unavailable
        }
    }

    private func encode(_ record: QuietPassPINRecord) throws -> Data {
        do { return try JSONEncoder().encode(record) }
        catch { throw QuietPassPINError.unavailable }
    }
}
