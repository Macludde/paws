// Run with scripts/check.sh on macOS. Uses an in-memory test store.
import Foundation

// No Keychain operations or live PINs in this test.
private final class TestStore: QuietPassPINStore {
    var data: Data?
    var unavailable = false
    var now = Date(timeIntervalSinceReferenceDate: 700_000_000)

    func load() throws -> QuietPassPINRecord? {
        if unavailable { throw QuietPassPINError.unavailable }
        return try data.map { try JSONDecoder().decode(QuietPassPINRecord.self, from: $0) }
    }

    func add(_ record: QuietPassPINRecord) throws {
        precondition(data == nil)
        try update(record)
    }

    func update(_ record: QuietPassPINRecord) throws {
        data = try JSONEncoder().encode(record)
    }
}

@main
struct PINTests {
    static func expect(_ error: QuietPassPINError, _ operation: () async throws -> Void) async throws {
        do {
            try await operation()
            preconditionFailure("Unexpected approval")
        } catch let actual as QuietPassPINError {
            precondition(actual == error)
        }
    }

    static func main() async throws {
        let store = TestStore()
        let pin = QuietPassPIN(store: store, now: { store.now })
        try await expect(.notConfigured) { try await pin.verify("0012") }
        for invalid in ["123", "12345", "12ab", "１２３４", "123 "] {
            try await expect(.invalidFormat) { try await pin.configure(newPIN: invalid, currentPIN: nil) }
        }
        try await pin.configure(newPIN: "0012", currentPIN: nil)
        try await expect(.alreadyConfigured) { try await pin.configure(newPIN: "4321", currentPIN: nil) }
        try await pin.verify("0012")
        for _ in 1...4 { try await expect(.incorrect) { try await pin.verify("9999") } }
        let cooldown = QuietPassPINError.coolingDown(until: store.now.addingTimeInterval(300))
        try await expect(cooldown) { try await pin.configure(newPIN: "0000", currentPIN: "9999") }
        let reopened = QuietPassPIN(store: store, now: { store.now })
        store.now.addTimeInterval(299)
        try await expect(cooldown) { try await reopened.verify("0012") }
        store.now.addTimeInterval(1)
        try await reopened.configure(newPIN: "4321", currentPIN: "0012")
        try await expect(.incorrect) { try await reopened.verify("0012") }
        try await reopened.verify("4321")
        store.unavailable = true
        try await expect(.unavailable) { try await reopened.configure(newPIN: "0000", currentPIN: nil) }
        try await expect(.unavailable) { try await reopened.verify("4321") }
        store.unavailable = false
        try await reopened.verify("4321")
        print("PASS: PIN format, setup, change, persisted cooldown, unavailable storage")
    }
}
