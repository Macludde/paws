import SwiftUI

/// The trusted person sets or changes the PIN in Settings, or enters it to request a break.
/// Setting up a code never starts emergency access.
struct QuietPassView: View {
    let managing: Bool
    @EnvironmentObject private var model: PawsModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    /// `nil` until the keychain answers.
    @State private var configured: Bool?
    @State private var loadError: String?
    /// The existing code: needed to change it, or to approve emergency access.
    @State private var current = ""
    @State private var fresh = ""
    @State private var confirmation = ""
    @State private var error: String?
    @State private var busy = false
    @FocusState private var focused: Field?

    private enum Field: Hashable { case current, fresh, confirmation }

    private var settingUp: Bool { managing || configured == false }
    private let minutes = 10

    var body: some View {
        NavigationStack {
            Form {
                Section { header }
                    .listRowBackground(Color.clear)
                if let configured {
                    if settingUp {
                        setup(changing: configured)
                    } else {
                        request
                    }
                } else if let loadError {
                    Section {
                        Text(loadError).foregroundStyle(.red)
                        Button("Try again") { Task { await load() } }
                    }
                } else {
                    Section {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Checking for a code…")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.cream.ignoresSafeArea())
            .navigationTitle(settingUp ? "Quiet Pass PIN" : "Quiet Pass")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(busy)
                }
            }
        }
        .task { await load() }
        .onChange(of: phase) { _, phase in
            if phase == .background { clear() }
        }
        .interactiveDismissDisabled(busy)
        .fontDesign(.rounded)
        .foregroundStyle(Color.ink)
        .tint(.moss)
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: "ticket.fill")
                .font(.system(size: 44))
                .foregroundStyle(Color.moss)
                .accessibilityHidden(true)
            Text(settingUp ? "Hand over your iPhone" : "Pause daily limits")
                .font(.title2.bold())
            Text(settingUp
                 ? "Ask someone you trust to choose a four-digit PIN and keep it private. They’ll enter it when you need a 10-minute break."
                 : "Ask your trusted person to enter their PIN to pause daily limits on this iPhone.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .opacity(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Setting the code

    @ViewBuilder
    private func setup(changing: Bool) -> some View {
        if changing {
            Section {
                pinField("Current code", text: $current, field: .current)
            } header: {
                Text("Current code")
            } footer: {
                Text("There’s no reset. Only someone who knows the current code can change it.")
            }
        }
        Section {
            pinField("New code", text: $fresh, field: .fresh)
            pinField("Enter it again", text: $confirmation, field: .confirmation)
        } header: {
            Text(changing ? "New code" : "Choose a code")
        } footer: {
            Text(changing
                 ? "Paws never shows the code or shares it."
                 : "Keep the PIN safe. You’ll need it to make changes, and there’s no reset. Saving it doesn’t start a break.")
        }
        Section {
            Button {
                Task { await save(changing: changing) }
            } label: {
                progressLabel(changing ? "Change code" : "Save code", systemImage: "checkmark.shield")
            }
            .disabled(busy || fresh.count != 4 || confirmation.count != 4 || (changing && current.count != 4))
        } footer: {
            errorText
        }
    }

    private func save(changing: Bool) async {
        guard !busy, fresh.count == 4, confirmation.count == 4, !changing || current.count == 4 else { return }
        let old = changing ? current : nil
        let new = fresh
        let matches = new == confirmation
        clear()
        guard matches else {
            error = "The new codes don’t match. Enter them again."
            focused = changing ? .current : .fresh
            return
        }
        busy = true
        defer { busy = false }
        do {
            try await QuietPassPIN.shared.configure(newPIN: new, currentPIN: old)
            dismiss()
        } catch {
            self.error = error.localizedDescription
            focused = changing ? .current : .fresh
        }
    }

    // MARK: - Emergency access

    @ViewBuilder
    private var request: some View {
        Section {
            LabeledContent("Lasts", value: "\(minutes) minutes")
            LabeledContent("Pauses", value: "All daily limits")
            LabeledContent("Energy", value: "None spent")
        } footer: {
            Text("Focus sessions, quiet hours and the adult website filter stay on. Daily limits return after \(minutes) minutes.")
        }
        Section {
            pinField("Trusted person’s code", text: $current, field: .current)
        } header: {
            Text("Trusted person’s code")
        }
        Section {
            Button {
                Task { await start() }
            } label: {
                progressLabel("Approve \(minutes) minutes", systemImage: "ticket")
            }
            .disabled(busy || current.count != 4)
        } footer: {
            errorText
        }
    }

    private func start() async {
        guard !busy, current.count == 4 else { return }
        let pin = current
        clear()
        busy = true
        defer { busy = false }
        do {
            try await model.startEmergency(pin: pin)
            UsageAnalytics.shared.capture(.quietPassUsed)
            dismiss()
        } catch {
            self.error = error.localizedDescription
            focused = .current
        }
    }

    // MARK: - Shared

    private func load() async {
        loadError = nil
        #if DEBUG && targetEnvironment(simulator)
        // Unsigned UI tests have no Keychain access.
        if ProcessInfo.processInfo.arguments.contains("-quiet-pass") {
            configured = true
            focused = .current
            return
        }
        #endif
        do {
            let ready = try await QuietPassPIN.shared.isConfigured()
            configured = ready
            if settingUp {
                focused = ready ? .current : .fresh
            } else if ready {
                focused = .current
            }
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func pinField(_ title: String, text: Binding<String>, field: Field) -> some View {
        SecureField(title, text: digits(text))
            .keyboardType(.numberPad)
            .textContentType(nil)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .privacySensitive()
            .monospacedDigit()
            .focused($focused, equals: field)
            .disabled(busy)
    }

    /// Keeps only ASCII digits, at most four, so leading zeroes survive and nothing else gets in.
    private func digits(_ text: Binding<String>) -> Binding<String> {
        Binding {
            text.wrappedValue
        } set: { value in
            let kept = String(value.filter { $0.isASCII && $0.isNumber }.prefix(4))
            if kept != text.wrappedValue { error = nil }
            text.wrappedValue = kept
        }
    }

    private func progressLabel(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 10) {
            if busy {
                ProgressView()
            } else {
                Image(systemName: systemImage)
            }
            Text(title)
        }
        .font(.headline)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var errorText: some View {
        if let error {
            Text(error).foregroundStyle(.red)
        }
    }

    private func clear() {
        current = ""
        fresh = ""
        confirmation = ""
    }
}
