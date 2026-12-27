import Combine
import FamilyControls
import ManagedSettings
import SwiftUI

@main
struct PawsApp: App {
    @StateObject private var model = PawsModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .fontDesign(.rounded)
                .foregroundStyle(Color.ink)
                .tint(.moss)
                .preferredColorScheme(.light)
        }
    }
}

// MARK: - Theme

extension Color {
    static let cream = Color(red: 0.98, green: 0.95, blue: 0.88)
    static let ink = Color(red: 0.10, green: 0.25, blue: 0.19)
    static let mint = Color(red: 0.84, green: 0.94, blue: 0.87)
    static let moss = Color(red: 0.27, green: 0.55, blue: 0.37)
    static let gold = Color(red: 0.89, green: 0.70, blue: 0.33)
}

private struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.mint, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

private extension View {
    func card() -> some View { modifier(Card()) }
}

private struct PillStyle: ButtonStyle {
    var filled = true
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .foregroundStyle(filled ? Color.cream : Color.ink)
            .background(filled ? Color.ink : Color.cream, in: Capsule())
            .opacity(enabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// The pet's energy for the day; only buying extra time spends it.
private let fullEnergy = 100

private extension FamilyActivitySelection {
    var isEmpty: Bool { applicationTokens.isEmpty && categoryTokens.isEmpty && webDomainTokens.isEmpty }

    var summary: String {
        let parts = [(applicationTokens.count, "app"), (categoryTokens.count, "category"), (webDomainTokens.count, "site")]
            .filter { $0.0 > 0 }
            .map { count, noun in "\(count) \(count == 1 ? noun : noun == "category" ? "categories" : noun + "s")" }
        return parts.isEmpty ? "Nothing chosen yet" : parts.joined(separator: " · ")
    }
}

private extension AppRule {
    /// A rule waiting out its removal, picked again: it comes back with the limit it was heading for, in its group.
    var reinstated: AppRule {
        var rule = self
        rule.minutes = pendingMinutes ?? minutes
        rule.pendingMinutes = nil
        rule.pendingAt = nil
        rule.removeAt = nil
        return rule
    }
}

private extension Plan {
    /// Reconciles groups with the selection. Apps picked again while waiting out their removal come back
    /// with their old limit and group instead of starting over.
    mutating func resync(restoring known: [AppRule]) {
        for token in selection.applicationTokens where !rules.contains(where: { $0.token == token }) {
            if let rule = known.first(where: { $0.token == token })?.reinstated,
               groups.contains(where: { $0.id == rule.groupID }) {
                rules.append(rule)
            }
        }
        syncGroups()
    }

    /// A name for text-only places such as menus and VoiceOver. Category groups start unnamed because
    /// Apple only reveals the category name inside its own label view.
    func title(of group: LimitGroup) -> String {
        if !group.name.isEmpty { return group.name }
        if group.category != nil {
            let unnamed = groups.filter { $0.name.isEmpty && $0.category != nil }
            let number = (unnamed.firstIndex { $0.id == group.id } ?? 0) + 1
            return unnamed.count == 1 ? "Category group" : "Category group \(number)"
        }
        return group.sites.isEmpty ? "Unnamed group" : LimitGroup.websitesName
    }
}

private extension PawsModel {
    /// Why extra time can't be bought right now, or nil when it can.
    func buyBlocker(at now: Date) -> String? {
        let cost = plan.costPerMinute
        if emergency?.active(at: now) == true { return "Daily limits are paused. No energy needed." }
        if scheduledNow { return "Extra time returns when quiet hours end." }
        if let end = focusEnd, end > now { return "Extra time is paused while you focus." }
        if cost == 0 { return "Spending energy is off in Settings." }
        if energy < cost { return "\(pet.name) needs \(cost) energy for 1 minute. Energy refills overnight." }
        return nil
    }

    /// Cancels a pending removal by putting the app back into the drafted selection.
    func keep(_ rule: AppRule) {
        var draft = plan.draft
        draft.selection.applicationTokens.insert(rule.token)
        draft.resync(restoring: rules)
        save(draft)
    }
}

private func minutesText(_ minutes: Int) -> String {
    minutes < 60 ? "\(minutes) min" : minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
}

/// -1 means the app only follows its group; 0 blocks.
private func limitText(_ minutes: Int) -> String {
    minutes < 0 ? "Group limit only" : minutes == 0 ? "Blocked" : "\(minutesText(minutes)) a day"
}

private func difficultyName(_ cost: Int) -> String {
    switch cost {
    case 0: "No extras"
    case ...2: "Easy"
    case 3: "Normal"
    case 5: "Hard"
    default: "Strict"
    }
}

// MARK: - Root

private struct RootView: View {
    @EnvironmentObject private var model: PawsModel
    @Environment(\.scenePhase) private var phase
    private let tick = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color.cream.ignoresSafeArea()
            switch model.startup {
            case .pending, .loading:
                Image(systemName: "pawprint.fill")
                    .font(.largeTitle)
                    .accessibilityLabel("Opening Paws")
            case .failed:
                VStack(spacing: 16) {
                    Text("Couldn’t load your settings.").font(.headline)
                    Button("Try again") { model.refresh() }.buttonStyle(ChipStyle())
                }
            case .ready:
                if model.authorized && model.plan.onboarded {
                    if UsageAnalytics.shared.shouldAsk {
                        AnalyticsQuestion(pet: model.pet)
                    } else {
                        HomeView()
                    }
                } else {
                    OnboardingView(plan: model.plan, pet: model.pet)
                }
            }
        }
        .onChange(of: phase, initial: true) { _, phase in
            if phase == .active {
                model.refresh()
                UsageAnalytics.shared.becameActive()
            } else if phase == .background {
                UsageAnalytics.shared.enteredBackground()
            }
        }
        .onReceive(tick) { _ in
            if phase == .active { model.refresh() }
        }
        .alert(
            "Paws hit a snag",
            isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.error ?? "")
        }
    }
}

private struct AnalyticsQuestion: View {
    let pet: Pet

    var body: some View {
        VStack(spacing: 20) {
            ScrollView {
                VStack(spacing: 20) {
                    PipScene(mood: .happy, pet: pet)
                        .aspectRatio(1.2, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                        .accessibilityHidden(true)
                    Text("Help improve Paws?")
                        .font(.system(.title, design: .rounded, weight: .bold))
                    Text("Share which parts of Paws you use, so we know what to fix and build next.")
                        .opacity(0.8)
                    Text(UsageAnalytics.explanation)
                        .font(.footnote)
                        .opacity(0.7)
                    Text("You can change this anytime in Settings → Privacy.")
                        .font(.footnote)
                        .opacity(0.7)
                }
                .multilineTextAlignment(.center)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center)
            HStack(spacing: 12) {
                Button("No thanks") { UsageAnalytics.shared.answer(false) }
                Button("Yes, share") { UsageAnalytics.shared.answer(true) }
            }
            .buttonStyle(PillStyle())
        }
        .padding(24)
    }
}

// MARK: - Onboarding

private struct OnboardingView: View {
    private enum Step: Int, Hashable {
        case welcome, how, pet, access, pick, limits, finish
    }

    @EnvironmentObject private var model: PawsModel
    private let reauthorizing: Bool
    @State private var draft: Plan
    @State private var pet: Pet
    @State private var step: Step
    @State private var includeAccess = true
    @State private var picking = false
    @State private var authorizing = false
    @State private var demoEnergy = fullEnergy

    init(plan: Plan, pet: Pet) {
        reauthorizing = plan.onboarded
        _draft = State(initialValue: plan.draft)
        _pet = State(initialValue: pet)
        _step = State(initialValue: plan.onboarded ? .access : .welcome)
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-preview-pick") { _step = State(initialValue: .pick) }
        #endif
    }

    private var petName: String {
        pet.named?.name ?? "your pet"
    }

    private var beforeAccess: Bool { step.rawValue < Step.access.rawValue }

    private var steps: [Step] {
        includeAccess ? [.how, .pet, .access, .pick, .limits, .finish] : [.how, .pet, .pick, .limits, .finish]
    }

    var body: some View {
        VStack(spacing: 20) {
            if !reauthorizing && step != .welcome {
                progressHeader
            }

            ScrollView {
                page
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(step == .access || step == .welcome ? .center : .top)
            .id(step)
            .transition(.opacity)

            action
        }
        .padding(24)
        .animation(.easeInOut(duration: 0.25), value: step)
        .familyActivityPicker(isPresented: $picking, selection: $draft.selection)
        .onAppear {
            if !reauthorizing && beforeAccess && model.authorized {
                includeAccess = false
            }
        }
        .onChange(of: draft.selection) { _, _ in draft.resync(restoring: model.rules) }
        .onChange(of: model.authorized) { _, authorized in
            guard authorized else { return }
            if beforeAccess && !reauthorizing {
                includeAccess = false
            } else if step == .access && !reauthorizing {
                step = .pick
            }
        }
    }

    private var progressHeader: some View {
        let currentIndex = steps.firstIndex(of: step) ?? 0
        return HStack(spacing: 8) {
            Button(action: goBack) {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Back")
            Spacer()
            HStack(spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.element) { index, _ in
                    Capsule()
                        .fill(index <= currentIndex ? Color.ink : Color.ink.opacity(0.15))
                        .frame(width: index == currentIndex ? 28 : 8, height: 8)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(currentIndex + 1) of \(steps.count)")
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .animation(.spring(duration: 0.3), value: step)
    }

    private func goBack() {
        switch step {
        case .welcome: break
        case .how: step = .welcome
        case .pet: step = .how
        case .access, .pick: step = .pet
        case .limits: step = .pick
        case .finish: step = .limits
        }
    }

    @ViewBuilder private var page: some View {
        switch step {
        case .welcome:
            VStack(spacing: 24) {
                PipScene(mood: .happy, pet: pet)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                    .accessibilityHidden(true)
                VStack(spacing: 10) {
                    Text("Welcome to Paws")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text("Scroll less, with a little help from a pet who’d rather you stayed off your phone.")
                        .font(.body)
                        .opacity(0.75)
                }
                .multilineTextAlignment(.center)
            }
        case .how:
            VStack(spacing: 18) {
                Text("How Paws works")
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                energyDemo
                VStack(alignment: .leading, spacing: 14) {
                    accessRow(icon: "hourglass", title: "Set daily limits", detail: "Pick the apps that eat your time. They’re blocked when their time is up.")
                    accessRow(icon: "bolt.fill", title: "Extra minutes cost energy", detail: "You can always ask for more, but it makes your pet sleepy.")
                    accessRow(icon: "moon.stars.fill", title: "Every day is a fresh start", detail: "Limits and energy reset overnight, at 03:00.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
        case .pet:
            VStack(spacing: 12) {
                VStack(spacing: 6) {
                    Text(pet.named.map { "Meet \($0.name)" } ?? "Meet your pet")
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                    Text("Pick a breed, name and colors. You can change them later.")
                        .font(.subheadline)
                        .opacity(0.75)
                        .multilineTextAlignment(.center)
                }
                PetEditor(pet: $pet)
            }
        case .access:
            VStack(spacing: 18) {
                PipScene(mood: .happy, pet: pet)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .accessibilityHidden(true)
                VStack(spacing: 8) {
                    Text(reauthorizing ? "Reconnect Screen Time" : "Allow Screen Time")
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                    Text(reauthorizing
                         ? "Turn Screen Time back on so Paws can resume your daily limits on this iPhone."
                         : "Screen Time lets Paws pause the apps you choose when their time runs out.")
                        .font(.subheadline)
                        .opacity(0.75)
                        .multilineTextAlignment(.center)
                }
                if !reauthorizing {
                    VStack(alignment: .leading, spacing: 12) {
                        accessRow(
                            icon: "hourglass",
                            title: "Only what you pick",
                            detail: "Limit specific apps, categories and websites."
                        )
                        accessRow(
                            icon: "pawprint.fill",
                            title: "Need more time?",
                            detail: "Trade some of \(petName)’s energy for a few more minutes."
                        )
                        accessRow(
                            icon: "lock.shield.fill",
                            title: "No account needed",
                            detail: "Paws keeps your settings and activity on this iPhone."
                        )
                    }
                    .card()
                }
            }
        case .pick:
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    Text("What keeps you scrolling?")
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                    Text("Choose a whole category or just a few apps and websites. Each category starts at 30 minutes a day.")
                        .font(.subheadline)
                        .opacity(0.75)
                        .multilineTextAlignment(.center)
                }
                if draft.selection.isEmpty {
                    if model.authorized {
                        SuggestionReport().card()
                    }
                    Text("Search by app name in Screen Time, or tap the arrow beside a category to see its apps.")
                        .font(.subheadline)
                    Button { picking = true } label: {
                        Label("Choose categories & apps", systemImage: "square.grid.2x2")
                    }
                    .buttonStyle(PillStyle())
                    Text("Try 30 minutes for Social, with 5 of those minutes for Facebook.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                } else {
                    SelectedActivities(selection: $draft.selection) { picking = true }
                    Text("Next, set daily limits for your categories and individual apps.")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                }
            }
        case .limits:
            VStack(spacing: 18) {
                VStack(spacing: 8) {
                    Text("Daily limits")
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                    Text("Tap a time to change it. An app’s own limit counts toward its group, not on top of it.")
                        .font(.subheadline)
                        .opacity(0.75)
                        .multilineTextAlignment(.center)
                }
                GroupEditor(plan: $draft, suggestions: false)
            }
        case .finish:
            VStack(spacing: 18) {
                VStack(spacing: 8) {
                    Text("Extra time")
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                    Text("When a limit runs out, you can use \(petName)’s energy for extra minutes today.")
                        .font(.subheadline)
                        .opacity(0.75)
                        .multilineTextAlignment(.center)
                }
                VStack(alignment: .leading, spacing: 14) {
                    difficultyPreview
                    CostPicker(cost: $draft.costPerMinute, fill: .cream)
                }
                .card()
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Filter adult websites", isOn: $draft.adultFilter)
                        .font(.headline)
                    Text("Uses Screen Time’s built-in web content filter in Safari.")
                        .font(.caption)
                        .opacity(0.7)
                }
                .card()
                Text("You can also set quiet hours or a local Quiet Pass PIN anytime in Settings.")
                    .font(.caption)
                    .opacity(0.6)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func accessRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(Color.moss)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.bold())
                Text(detail).font(.caption).opacity(0.75)
            }
        }
    }

    /// Lets people feel the trade before they set anything up. Uses the default price of extra time.
    private var energyDemo: some View {
        let mood = PipMood(energy: demoEnergy)
        let spend = 10 * Plan().costPerMinute
        let canSpend = demoEnergy >= spend
        return VStack(spacing: 12) {
            PipScene(mood: mood, pet: pet)
                .aspectRatio(16 / 10, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityHidden(true)
            HStack {
                Text(mood.line(for: "Your pet"))
                Spacer()
                Text("\(demoEnergy) energy")
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .font(.subheadline.bold())
            ProgressView(value: Double(demoEnergy), total: Double(fullEnergy))
                .tint(demoEnergy >= 25 ? Color.moss : Color.gold)
                .accessibilityLabel("Energy")
                .accessibilityValue("\(demoEnergy) of \(fullEnergy)")
            Button {
                demoEnergy = canSpend ? demoEnergy - spend : fullEnergy
            } label: {
                Label(canSpend ? "Try it: 10 more minutes" : "Sleep until morning", systemImage: canSpend ? "plus" : "sunrise.fill")
            }
            .buttonStyle(PillStyle(filled: false))
        }
        .card()
        .animation(.snappy, value: demoEnergy)
        .sensoryFeedback(.selection, trigger: demoEnergy)
    }

    private var difficultyPreview: some View {
        let cost = draft.costPerMinute
        let afterTen = cost == 0 ? fullEnergy : max(0, fullEnergy - 10 * cost)
        let mood = PipMood(energy: afterTen)
        return HStack(spacing: 12) {
            PipScene(mood: mood, pet: pet)
                .frame(width: 100, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(cost == 0 ? "No extra time with energy" : "10 extra min → \(afterTen) energy left")
                    .font(.subheadline.bold())
                    .monospacedDigit()
                    .contentTransition(.numericText())
                ProgressView(value: Double(afterTen), total: Double(fullEnergy))
                    .tint(afterTen >= 25 ? Color.moss : Color.gold)
                    .accessibilityLabel("Energy after 10 extra minutes")
                    .accessibilityValue("\(afterTen) of \(fullEnergy)")
                Text(cost == 0
                     ? "\(pet.named?.name ?? "Your pet") keeps all \(fullEnergy) energy."
                     : "Up to \(minutesText(fullEnergy / cost)) of extra time a day.")
                    .font(.caption)
                    .opacity(0.75)
            }
        }
        .animation(.snappy, value: cost)
    }

    @ViewBuilder private var action: some View {
        switch step {
        case .welcome:
            Button("Get started") { step = .how }
                .buttonStyle(PillStyle())
        case .how:
            Button("Meet your pet") { step = .pet }
                .buttonStyle(PillStyle())
        case .pet:
            Button("Continue") {
                guard let named = pet.named else { return }
                pet = named
                if named != model.pet { model.save(pet: named) }
                if model.authorized {
                    includeAccess = false
                    step = .pick
                } else {
                    step = .access
                }
            }
            .buttonStyle(PillStyle())
            .disabled(pet.named == nil)
        case .access:
            Button {
                guard !authorizing else { return }
                authorizing = true
                Task {
                    defer { authorizing = false }
                    await model.authorize()
                    if model.authorized && !reauthorizing && step == .access {
                        step = .pick
                    }
                }
            } label: {
                if authorizing {
                    HStack(spacing: 10) {
                        ProgressView().tint(Color.cream)
                        Text("Allowing Screen Time…")
                    }
                } else {
                    Text("Allow Screen Time")
                }
            }
            .buttonStyle(PillStyle())
            .disabled(authorizing)
        case .pick:
            Button("Next") { step = .limits }
                .buttonStyle(PillStyle())
                .disabled(draft.selection.isEmpty)
        case .limits:
            Button("Next") { step = .finish }
                .buttonStyle(PillStyle())
                .disabled(!draft.isConfigured)
        case .finish:
            Button(model.saving ? "Setting up Screen Time…" : "Start my limits") { model.save(draft) }
                .buttonStyle(PillStyle())
                .disabled(model.saving || !draft.isConfigured)
        }
    }
}

// MARK: - Pet customization

extension Pet {
    /// Keep a draft while typing; only save a clean, non-empty name.
    var named: Pet? {
        var copy = self
        copy.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let scalars = copy.name.unicodeScalars
        guard (1...20).contains(scalars.count),
              !scalars.contains(where: { $0.properties.generalCategory == .control }) else { return nil }
        return copy
    }
}

/// A grid of selectable chips, e.g. extra-minute options or difficulty levels.
private struct ChoiceGrid<Value: Hashable>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let options: [Value]
    @Binding var selection: Value
    var columns = 3
    var fill = Color.mint
    var enabled: (Value) -> Bool = { _ in true }
    let title: (Value) -> String

    var body: some View {
        let count = typeSize.isAccessibilitySize ? min(2, columns) : columns
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: count), spacing: 10) {
            ForEach(options, id: \.self) { option in
                let selected = selection == option
                Button { selection = option } label: {
                    Text(title(option))
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(selected ? Color.cream : Color.ink)
                        .background(selected ? Color.ink : fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!enabled(option))
                .opacity(enabled(option) ? 1 : 0.4)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(.snappy, value: selection)
    }
}

private struct AllowancePicker: View {
    @Binding var minutes: Int

    var body: some View {
        let minutes = max(self.minutes, 0)
        let hours = Binding { minutes / 60 } set: { self.minutes = min($0 * 60 + minutes % 60, 1440) }
        let rest = Binding { minutes % 60 } set: { self.minutes = min(minutes / 60 * 60 + $0, 1440) }
        HStack(spacing: 0) {
            Picker("Hours", selection: hours) {
                ForEach(0...24, id: \.self) { Text("\($0) h").tag($0) }
            }
            .frame(maxWidth: .infinity)
            .clipped()
            Picker("Minutes", selection: rest) {
                ForEach(minutes >= 1440 ? 0..<1 : 0..<60, id: \.self) { Text("\($0) min").tag($0) }
            }
            .frame(maxWidth: .infinity)
            .clipped()
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        .frame(height: 140)
        .monospacedDigit()
    }
}

private struct CostPicker: View {
    @Binding var cost: Int
    var fill = Color.mint

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ChoiceGrid(options: Plan.costs, selection: $cost, fill: fill) { difficultyName($0) }
            Text(cost == 0
                 ? "Extra time with energy is off. Your trusted person can still approve a 10-minute Quiet Pass with their PIN."
                 : "Each extra minute uses \(cost) energy (up to \(minutesText(fullEnergy / cost)) a day). Adding time to an app also extends its group.")
                .font(.caption)
                .opacity(0.7)
        }
    }
}

// MARK: - Group editing

/// A dragged app or website as plain text, so it can travel through drag and drop.
private enum Dragged {
    case app(UUID)
    case site(WebDomainToken)

    init?(_ text: String) {
        if text.hasPrefix("app:"), let id = UUID(uuidString: String(text.dropFirst(4))) {
            self = .app(id)
        } else if text.hasPrefix("site:"), let data = Data(base64Encoded: String(text.dropFirst(5))),
                  let site = try? JSONDecoder().decode(WebDomainToken.self, from: data) {
            self = .site(site)
        } else {
            return nil
        }
    }

    static func text(app id: UUID) -> String { "app:\(id.uuidString)" }

    static func text(site: WebDomainToken) -> String {
        "site:" + ((try? JSONEncoder().encode(site))?.base64EncodedString() ?? "")
    }
}

/// A small capsule button for dense screens.
private struct ChipStyle: ButtonStyle {
    var filled = true
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.bold())
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .foregroundStyle(filled ? Color.cream : Color.ink)
            .background(filled ? Color.ink : Color.mint, in: Capsule())
            .opacity(enabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// The groups and limits page in a sheet or settings: one compact editor over a draft plan.
private struct LimitsPage: View {
    @EnvironmentObject private var model: PawsModel
    @Binding var plan: Plan

    var body: some View {
        ScrollView {
            GroupEditor(plan: $plan, locked: model.focusEnd.map { $0 > .now } ?? false)
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
        }
        .background(Color.cream.ignoresSafeArea())
        .navigationTitle("Groups and limits")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.cream, for: .navigationBar)
    }
}

/// The groups and limits page on its own, opened from the Limits tab.
private struct LimitsSheet: View {
    @EnvironmentObject private var model: PawsModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Plan

    init(plan: Plan) {
        _draft = State(initialValue: plan.draft)
    }

    var body: some View {
        NavigationStack {
            LimitsPage(plan: $draft)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            model.save(draft)
                            dismiss()
                        }
                        .bold()
                        .disabled(model.saving)
                    }
                }
        }
        .fontDesign(.rounded)
        .foregroundStyle(Color.ink)
        .tint(.moss)
    }
}

private struct SelectedActivities: View {
    @Binding var selection: FamilyActivitySelection
    let edit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Selected").font(.headline)
                Spacer()
                Button("Add or edit", action: edit).buttonStyle(ChipStyle(filled: false))
            }
            ForEach(Array(selection.categoryTokens), id: \.self) { token in
                row { Label(token) } remove: { selection.categoryTokens.remove(token) }
            }
            ForEach(Array(selection.applicationTokens), id: \.self) { token in
                row { Label(token) } remove: { selection.applicationTokens.remove(token) }
            }
            ForEach(Array(selection.webDomainTokens), id: \.self) { token in
                row { Label(token) } remove: { selection.webDomainTokens.remove(token) }
            }
        }
        .card()
    }

    private func row<Content: View>(@ViewBuilder label: () -> Content, remove: @escaping () -> Void) -> some View {
        HStack {
            label().lineLimit(1)
            Spacer()
            Button(action: remove) {
                Image(systemName: "minus.circle").frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove")
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Remove"), remove)
    }
}

/// A separate selection lets someone expand a category and pick one app without
/// replacing the whole-category token in the main Screen Time picker.
private struct CategoryAppPicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selection = FamilyActivitySelection()
    let add: (Set<ApplicationToken>) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                Text("Expand the same category and choose individual apps. Apps you already track will move here and keep their own limits.")
                    .font(.subheadline).padding(.horizontal)
                FamilyActivityPicker(selection: $selection)
            }
            .navigationTitle("Add an app limit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add(selection.applicationTokens); dismiss() }
                        .disabled(selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty)
                }
            }
        }
    }
}

/// Edits groups and per-app limits in a draft plan on one dense page. A single picker adds apps, categories and
/// sites, which the plan places in a fitting group (or the group the picker was opened for). Rows drag between
/// groups; tapping a limit opens its wheels inline. Moves apply at once, keeping a stricter old limit for a day.
private struct GroupEditor: View {
    @EnvironmentObject private var model: PawsModel
    @Binding var plan: Plan
    /// Disables adding and removing, e.g. while a focus session forbids changing the selection.
    var locked = false
    /// Offers the most-used apps report; onboarding shows it on the previous step instead.
    var suggestions = true

    private enum Naming: Identifiable {
        /// A new group, optionally taking an app along; otherwise the picker opens for it.
        case create(moving: UUID?)
        case rename(UUID)

        var id: String {
            switch self {
            case .create(let moving): "create-\(moving?.uuidString ?? "")"
            case .rename(let id): "rename-\(id.uuidString)"
            }
        }

        var isCreate: Bool {
            if case .create = self { return true }
            return false
        }
    }

    /// The one row whose wheels are open.
    private enum Open: Hashable {
        case group(UUID)
        case app(UUID)
    }

    private struct MoveChoice: Identifiable {
        let id = UUID()
        let item: Dragged
        let destinations: [LimitGroup]
    }

    @State private var appTarget: LimitGroup?
    @State private var moveChoice: MoveChoice?
    @State private var naming: Naming?
    @State private var name = ""
    @State private var picking = false
    @State private var picked = FamilyActivitySelection()
    /// The group that apps and sites newly chosen in the picker join; nil lets the plan place them.
    @State private var pickTarget: UUID?
    @State private var dropTarget: UUID?
    @State private var open: Open?
    @State private var deleting: LimitGroup?
    @State private var showingSuggestions = false

    var body: some View {
        let now = Date()
        let preview = model.preview(plan)
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Button { pick() } label: { Label("Choose apps", systemImage: "square.grid.2x2") }
                    .buttonStyle(ChipStyle())
                    .disabled(locked)
                    .accessibilityLabel("Add apps, categories or websites")
                Button { startNaming(.create(moving: nil)) } label: { Label("New group", systemImage: "folder.badge.plus") }
                    .buttonStyle(ChipStyle(filled: false))
                Spacer(minLength: 0)
                if suggestions && plan.selection.isEmpty {
                    Button { withAnimation(.snappy) { showingSuggestions.toggle() } } label: {
                        Image(systemName: showingSuggestions ? "lightbulb.fill" : "lightbulb")
                    }
                    .buttonStyle(ChipStyle(filled: showingSuggestions))
                    .disabled(locked)
                    .accessibilityLabel(showingSuggestions ? "Hide suggestions" : "Show suggestions")
                }
            }
            if showingSuggestions && suggestions && plan.selection.isEmpty && !locked {
                SuggestionReport()
                    .padding(12)
                    .background(Color.mint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            ForEach(plan.groups) { group in
                section(group, preview: preview, now: now)
            }
            if !leaving.isEmpty {
                leavingList(now: now)
            }
        }
        .animation(.snappy, value: plan.rules.map(\.id))
        .animation(.snappy, value: plan.groups.map(\.id))
        .animation(.snappy, value: open)
        .sheet(item: $appTarget) { group in
            CategoryAppPicker { tokens in
                guard !locked, let current = plan.group(group.id) else { return }
                for token in tokens {
                    plan.selection.applicationTokens.insert(token)
                    if let index = plan.rules.firstIndex(where: { $0.token == token }) {
                        plan.rules[index].groupID = current.id
                        if plan.rules[index].minutes < 0 { plan.rules[index].minutes = min(5, current.minutes) }
                    } else {
                        plan.rules.append(AppRule(token: token, minutes: min(5, current.minutes), groupID: current.id))
                    }
                }
                if let rule = plan.rules.first(where: { tokens.contains($0.token) }) { open = .app(rule.id) }
            }
        }
        .sheet(item: $moveChoice) { choice in
            // Native menus flatten labels into strings. Screen Time category
            // names are private views, so render them in a regular SwiftUI list.
            NavigationStack {
                List(choice.destinations) { group in
                    Button {
                        moveChoice = nil
                        move(choice.item, to: group.id)
                    } label: {
                        HStack {
                            GroupName(group: group)
                            Spacer()
                            Text(minutesText(group.minutes)).foregroundStyle(.secondary)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .navigationTitle("Move to")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { moveChoice = nil }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .alert(naming.map { $0.isCreate ? "New group" : "Rename group" } ?? "",
               isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } }),
               presenting: naming) { naming in
            TextField("Social", text: $name)
            Button(naming.isCreate ? "Create" : "Save") { finish(naming) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(deleting.map { "Delete \(plan.title(of: $0))?" } ?? "",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { group in
            if !plan.members(of: group).isEmpty && (!locked || group.sites.isEmpty) {
                Button("Delete, apps go to \(plan.fallbackGroup(excluding: group.id).map(plan.title(of:)) ?? LimitGroup.appsName)") {
                    delete(group, keepingApps: true)
                }
            }
            if !locked || (group.sites.isEmpty && plan.members(of: group).isEmpty) {
                Button(plan.members(of: group).isEmpty ? "Delete group" : "Delete group and its apps", role: .destructive) {
                    delete(group, keepingApps: false)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { group in
            Text(group.sites.isEmpty ? "Removed apps stay limited for 24 hours." : "Its websites stop being limited. Removed apps stay limited for 24 hours.")
        }
        .familyActivityPicker(
            headerText: pickTarget.flatMap { plan.group($0) }.map { "New picks join \(plan.title(of: $0))" },
            isPresented: $picking,
            selection: $picked
        )
        .onChange(of: picked) { _, selection in apply(selection) }
        .onChange(of: locked) { _, locked in
            guard locked else { return }
            // Focus forbids removing sites, so drop unsaved removals and additions.
            picking = false
            plan.selection = model.plan.draft.selection
            plan.resync(restoring: model.rules)
        }
    }

    // MARK: Rows

    private func section(_ group: LimitGroup, preview: Plan, now: Date) -> some View {
        let apps = plan.members(of: group)
        let sites = Array(group.sites)
        let others = plan.groups.filter { $0.id != group.id }
        let title = plan.title(of: group)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Button { startNaming(.rename(group.id)) } label: {
                    GroupName(group: group)
                        .font(.subheadline.bold())
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Renames the group")
                if let category = group.category, !group.name.isEmpty {
                    Label(category).labelStyle(.iconOnly).font(.caption)
                }
                Spacer(minLength: 4)
                limitChip(group.minutes == 0 ? "Blocked" : minutesText(group.minutes), open: open == .group(group.id)) {
                    toggle(.group(group.id))
                }
                .accessibilityLabel("\(title) daily limit")
                .accessibilityValue(limitText(group.minutes))
                Menu {
                    Button { startNaming(.rename(group.id)) } label: { Label("Rename", systemImage: "pencil") }
                    Button(role: .destructive) { requestDelete(group) } label: { Label("Delete group", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 32, height: 36)
                }
                .accessibilityLabel("\(title) options")
            }
            .frame(minHeight: 40)
            if open == .group(group.id) {
                AllowancePicker(minutes: groupBinding(group).minutes)
                    .transition(.opacity)
            }
            ForEach(apps) { rule in
                Divider().opacity(0.5)
                appRow(rule, group: group, others: others, preview: preview, now: now)
            }
            ForEach(sites, id: \.self) { site in
                Divider().opacity(0.5)
                siteRow(site, others: others)
            }
            if group.category != nil && !locked {
                Button { appTarget = group } label: {
                    Label("Add an app limit", systemImage: "plus.circle.fill")
                        .font(.subheadline.bold()).frame(minHeight: 44)
                }
            }
            if apps.isEmpty && sites.isEmpty && group.category == nil {
                Text("Drag apps here")
                    .font(.caption)
                    .opacity(0.5)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
        .background(Color.mint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.moss, lineWidth: 2)
                .opacity(dropTarget == group.id ? 1 : 0)
        }
        .dropDestination(for: String.self) { items, _ in
            let dragged = items.compactMap(Dragged.init)
            for item in dragged { move(item, to: group.id) }
            return !dragged.isEmpty
        } isTargeted: { targeted in
            if targeted { dropTarget = group.id } else if dropTarget == group.id { dropTarget = nil }
        }
    }

    private func appRow(_ rule: AppRule, group: LimitGroup, others: [LimitGroup], preview: Plan, now: Date) -> some View {
        let binding = ruleBinding(rule)
        let isOpen = open == .app(rule.id)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Label(rule.token).font(.subheadline).lineLimit(1)
                Spacer(minLength: 4)
                limitChip(rule.minutes < 0 ? "Set app limit" : rule.minutes == 0 ? "Blocked" : minutesText(rule.minutes),
                          open: isOpen, faint: rule.minutes < 0) {
                    toggle(.app(rule.id))
                }
                .accessibilityLabel("Own limit")
                .accessibilityValue(limitText(rule.minutes))
                moveMenu(.app(rule.id), others: others) {
                    Button(role: .destructive) { remove(rule) } label: { Label("Remove app", systemImage: "minus.circle") }
                        .disabled(locked)
                }
            }
            .frame(minHeight: 40)
            .contentShape(Rectangle())
            .onTapGesture { toggle(.app(rule.id)) }
            .draggable(Dragged.text(app: rule.id)) {
                Label(rule.token)
                    .padding(10)
                    .background(Color.cream, in: Capsule())
            }
            if let note = holdNote(for: rule, in: preview, now: now) {
                note.font(.caption2).monospacedDigit().opacity(0.7).padding(.bottom, 4)
            }
            if isOpen {
                VStack(spacing: 4) {
                    Picker("Limit", selection: Binding {
                        binding.wrappedValue.minutes >= 0
                    } set: { own in
                        binding.wrappedValue.minutes = own ? min(max(group.minutes, 0), 5) : -1
                    }) {
                        Text("Group time only").tag(false)
                        Text("Own limit too").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if binding.wrappedValue.minutes >= 0 {
                        AllowancePicker(minutes: binding.minutes)
                    }
                }
                .padding(.bottom, 6)
                .transition(.opacity)
            }
        }
        .accessibilityActions {
            if !others.isEmpty {
                Button("Move to…") { moveChoice = MoveChoice(item: .app(rule.id), destinations: others) }
            }
            Button("Move to a new group") { startNaming(.create(moving: rule.id)) }
            if !locked { Button("Remove app") { remove(rule) } }
        }
    }

    private func siteRow(_ site: WebDomainToken, others: [LimitGroup]) -> some View {
        HStack(spacing: 6) {
            Label(site).font(.subheadline).lineLimit(1)
            Spacer(minLength: 4)
            moveMenu(.site(site), others: others) {
                Button(role: .destructive) { remove(site) } label: { Label("Remove website", systemImage: "minus.circle") }
                    .disabled(locked)
            }
        }
        .frame(minHeight: 40)
        .contentShape(Rectangle())
        .draggable(Dragged.text(site: site)) {
            Label(site)
                .padding(10)
                .background(Color.cream, in: Capsule())
        }
        .accessibilityActions {
            if !others.isEmpty {
                Button("Move to…") { moveChoice = MoveChoice(item: .site(site), destinations: others) }
            }
            if !locked { Button("Remove website") { remove(site) } }
        }
    }

    private func moveMenu<Extra: View>(_ item: Dragged, others: [LimitGroup], @ViewBuilder extra: () -> Extra) -> some View {
        Menu {
            if !others.isEmpty {
                Button {
                    moveChoice = MoveChoice(item: item, destinations: others)
                } label: {
                    Label("Move to…", systemImage: "folder")
                }
            }
            if case .app(let id) = item {
                Button { startNaming(.create(moving: id)) } label: { Label("New group…", systemImage: "folder.badge.plus") }
            }
            extra()
        } label: {
            Image(systemName: "line.3.horizontal")
                .font(.footnote.bold())
                .opacity(0.45)
                .frame(width: 32, height: 36)
        }
        .accessibilityLabel("Move or remove")
    }

    private func limitChip(_ text: String, open: Bool, faint: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(minHeight: 28)
                .foregroundStyle(open ? Color.cream : Color.ink.opacity(faint ? 0.55 : 1))
                .background(open ? Color.ink : Color.cream, in: Capsule())
                .frame(minHeight: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func leavingList(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Leaving").font(.subheadline.bold()).frame(minHeight: 36)
            ForEach(leaving) { rule in
                Divider().opacity(0.5)
                HStack(spacing: 6) {
                    Label(rule.token).font(.subheadline).lineLimit(1)
                    Spacer(minLength: 4)
                    Group {
                        if let at = rule.removeAt, at > now {
                            Text(timerInterval: now...at, countsDown: true)
                        } else {
                            Text("in 24 h")
                        }
                    }
                    .font(.caption)
                    .monospacedDigit()
                    .opacity(0.7)
                    Button("Keep") { keep(rule) }
                        .font(.caption.bold())
                        .frame(minHeight: 36)
                        .disabled(locked)
                }
                .frame(minHeight: 40)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
        .background(Color.mint.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// "5 min limit kept for 23:59:59" when a move made this app's limit looser than before.
    private func holdNote(for rule: AppRule, in preview: Plan, now: Date) -> Text? {
        guard let held = preview.rule(for: rule.token), let minutes = held.heldMinutes,
              let until = held.heldUntil, until > now else { return nil }
        return Text(minutes == 0 ? "Block kept for " : "\(minutesText(minutes)) limit kept for ")
            + Text(timerInterval: now...until, countsDown: true)
    }

    // MARK: State

    /// Saved apps this draft leaves out: queued removals and apps removed since the page opened.
    private var leaving: [AppRule] {
        model.rules.filter { !plan.selection.applicationTokens.contains($0.token) }
    }

    private func toggle(_ row: Open) {
        open = open == row ? nil : row
    }

    private func groupBinding(_ group: LimitGroup) -> Binding<LimitGroup> {
        Binding {
            plan.group(group.id) ?? group
        } set: { value in
            if let index = plan.groups.firstIndex(where: { $0.id == group.id }) { plan.groups[index] = value }
        }
    }

    private func ruleBinding(_ rule: AppRule) -> Binding<AppRule> {
        Binding {
            plan.rules.first { $0.id == rule.id } ?? rule
        } set: { value in
            if let index = plan.rules.firstIndex(where: { $0.id == rule.id }) { plan.rules[index] = value }
        }
    }

    private func move(_ item: Dragged, to group: UUID) {
        guard plan.group(group) != nil else { return }
        switch item {
        case .app(let id):
            guard let index = plan.rules.firstIndex(where: { $0.id == id }) else { return }
            plan.rules[index].groupID = group
        case .site(let site):
            guard plan.selection.webDomainTokens.contains(site), let target = plan.group(group), !target.sites.contains(site) else { return }
            let source = plan.group(for: site)?.id
            for index in plan.groups.indices { plan.groups[index].sites.remove(site) }
            if let index = plan.groups.firstIndex(where: { $0.id == group }) { plan.groups[index].sites.insert(site) }
            // A websites group that just gave away its last site served nothing else.
            let rules = plan.rules
            plan.groups.removeAll { other in
                other.id == source && other.sites.isEmpty && other.category == nil && !rules.contains { $0.groupID == other.id }
            }
            plan.syncGroups()
        }
    }

    private func remove(_ rule: AppRule) {
        guard !locked else { return }
        if open == .app(rule.id) { open = nil }
        plan.selection.applicationTokens.remove(rule.token)
        plan.rules.removeAll { $0.token == rule.token }
        plan.syncGroups()
    }

    private func remove(_ site: WebDomainToken) {
        guard !locked else { return }
        let source = plan.group(for: site)?.id
        plan.selection.webDomainTokens.remove(site)
        for index in plan.groups.indices { plan.groups[index].sites.remove(site) }
        let rules = plan.rules
        plan.groups.removeAll { other in
            other.id == source && other.sites.isEmpty && other.category == nil && !rules.contains { $0.groupID == other.id }
        }
        plan.syncGroups()
    }

    private func keep(_ rule: AppRule) {
        plan.selection.applicationTokens.insert(rule.token)
        plan.resync(restoring: model.rules)
    }

    /// Empty groups go at once; anything holding apps, a category or sites asks first.
    private func requestDelete(_ group: LimitGroup) {
        if plan.members(of: group).isEmpty && group.sites.isEmpty && group.category == nil {
            delete(group, keepingApps: true)
        } else {
            deleting = group
        }
    }

    /// Deletes any group, the last one too. Its sites and category leave the plan; its apps move to the fallback
    /// group or leave with it after the usual day.
    private func delete(_ group: LimitGroup, keepingApps: Bool) {
        if open == .group(group.id) { open = nil }
        if !keepingApps {
            let apps = Set(plan.members(of: group).map(\.token))
            plan.rules.removeAll { apps.contains($0.token) }
            plan.selection.applicationTokens.subtract(apps)
        }
        plan.deleteGroup(group.id)
    }

    private func startNaming(_ value: Naming) {
        if case .rename(let id) = value { name = plan.group(id)?.name ?? "" } else { name = "" }
        naming = value
    }

    private func finish(_ naming: Naming) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        switch naming {
        case .rename(let id):
            guard !trimmed.isEmpty, let index = plan.groups.firstIndex(where: { $0.id == id }) else { return }
            plan.groups[index].name = trimmed
        case .create(let moving):
            let group = LimitGroup(name: trimmed.isEmpty ? "Social" : trimmed)
            plan.groups.append(group)
            if let moving {
                move(.app(moving), to: group.id)
            } else if !locked {
                // Let the alert finish dismissing before the picker presents.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(500))
                    pick(for: group.id)
                }
            }
        }
    }

    /// Opens the one picker over the whole selection. New picks join `group` when given, else the plan places them;
    /// unpicked apps leave after the usual day.
    private func pick(for group: UUID? = nil) {
        guard !locked else { return }
        pickTarget = group
        picked = plan.selection
        picking = true
    }

    private func apply(_ selection: FamilyActivitySelection) {
        guard selection != plan.selection else { return }
        let newApps = selection.applicationTokens.subtracting(plan.selection.applicationTokens)
        let newSites = selection.webDomainTokens.subtracting(plan.selection.webDomainTokens)
        plan.selection = selection
        plan.resync(restoring: model.rules)
        guard let target = pickTarget, let index = plan.groups.firstIndex(where: { $0.id == target }) else { return }
        for rule in plan.rules.indices where newApps.contains(plan.rules[rule].token) { plan.rules[rule].groupID = target }
        if !newSites.isEmpty {
            for other in plan.groups.indices where other != index { plan.groups[other].sites.subtract(newSites) }
            plan.groups[index].sites.formUnion(newSites)
            let rules = plan.rules
            plan.groups.removeAll { other in
                other.id != target && other.sites.isEmpty && other.category == nil && other.name == LimitGroup.websitesName
                    && !rules.contains { $0.groupID == other.id }
            }
        }
        plan.syncGroups()
    }
}

// MARK: - Home

/// Which limit to buy extra time for: an app's own limit and/or its group, or a group alone.
private struct BuyRequest: Identifiable, Hashable {
    let rule: UUID?
    let group: UUID
    var id: Self { self }

    init(rule: AppRule) {
        self.rule = rule.id
        group = rule.groupID
    }

    init(group: UUID) {
        rule = nil
        self.group = group
    }
}

private struct HomeView: View {
    @EnvironmentObject private var model: PawsModel
    @State private var settings = false
    @State private var editing = false
    @State private var quietPass = false
    @State private var requested: BuyRequest?

    private var shieldRequest: BuyRequest? {
        model.request.map(BuyRequest.init(rule:)) ?? model.requestGroup.map { BuyRequest(group: $0.id) }
    }

    var body: some View {
        TabView {
            section("Paws", fit: true) {
                PetCard()
                EmergencyControl(presenting: $quietPass)
                FocusCard()
            }
            .tabItem { Label("Today", systemImage: "pawprint.fill") }
            section("Limits") {
                Button { editing = true } label: {
                    Label("Edit groups and limits", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(ChipStyle())
                .frame(maxWidth: .infinity, alignment: .trailing)
                EmergencyControl(presenting: $quietPass)
                LimitsOverview()
            }
            .tabItem { Label("Limits", systemImage: "hourglass") }
            section("Activity") {
                InsightsCard()
                TodayCard()
            }
            .tabItem { Label("Activity", systemImage: "chart.bar.fill") }
        }
        .tint(Color.ink)
        .sheet(isPresented: $settings) { SettingsView(plan: model.plan, pet: model.pet) }
        .sheet(isPresented: $editing) { LimitsSheet(plan: model.plan) }
        .sheet(isPresented: $quietPass) { QuietPassView(managing: false) }
        .sheet(item: $requested, onDismiss: {
            if model.request != nil || model.requestGroup != nil { model.dismissRequest() }
        }) { request in
            BuySheet(request: request) { requested = nil }
        }
        .onChange(of: shieldRequest, initial: true) { _, request in
            if let request { requested = request }
        }
    }

    private func section<Content: View>(_ title: String, fit: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        let body = VStack(spacing: fit ? 10 : 16, content: content)
            .padding(.horizontal, 18)
            .padding(.bottom, fit ? 8 : 24)
        return NavigationStack {
            ViewThatFits(in: .vertical) {
                // Let the illustration fit the available height. Keep scrolling for large type.
                if fit { body }
                ScrollView { body }.scrollBounceBehavior(.basedOnSize)
            }
            // The fitted Today cards can be shorter than the navigation content area.
            // Stretch the backdrop, not the cards, so it reaches both safe-area edges.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.cream.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.cream, for: .navigationBar, .tabBar)
            .toolbarBackground(.visible, for: .navigationBar, .tabBar)
            .toolbar {
                Button { settings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
            }
        }
    }
}

/// The screen presents Quiet Pass, not this control. The PIN keyboard can make `ViewThatFits`
/// swap layouts, which would close a sheet owned by a view inside it.
private struct EmergencyControl: View {
    @EnvironmentObject private var model: PawsModel
    @Binding var presenting: Bool

    private var available: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-quiet-pass") { return true }
        #endif
        return model.plan.isConfigured
    }

    var body: some View {
        if available {
            TimelineView(.periodic(from: .now, by: model.emergency == nil ? 60 : 1)) { context in
                if let emergency = model.emergency, emergency.active(at: context.date) {
                    HStack {
                        Image(systemName: "ticket.fill").foregroundStyle(Color.moss)
                        VStack(alignment: .leading) {
                            Text("Daily limits paused").font(.headline)
                            Text(timerInterval: context.date...emergency.end, countsDown: true)
                                .monospacedDigit().font(.subheadline)
                        }
                        Spacer()
                        Button("End now") { model.endEmergency() }
                            .buttonStyle(ChipStyle()).disabled(model.saving)
                    }
                    .padding(14).background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 18))
                } else {
                    Button { presenting = true } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "ticket.fill").foregroundStyle(Color.moss)
                            Text("Quiet Pass").bold()
                            Spacer()
                            Text("10 min · PIN").font(.subheadline)
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }
                        .padding(.horizontal, 16).frame(minHeight: 48)
                        .background(.white.opacity(0.65), in: Capsule())
                    }
                    .disabled(model.saving || model.scheduledNow || model.focusEnd != nil)
                }
            }
        }
    }
}

private struct PetCard: View {
    @EnvironmentObject private var model: PawsModel

    private var mood: PipMood { PipMood(energy: model.energy) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PipScene(mood: mood, pet: model.pet)
                .frame(minHeight: 140, idealHeight: 145, maxHeight: 250)
                .layoutPriority(-1)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityLabel("\(model.pet.name), a \(model.pet.coat.rawValue) \(model.pet.breed).")

            VStack(alignment: .leading, spacing: 2) {
                Text(mood.line(for: model.pet.name)).font(.headline)
                Text("\(minutesText(model.total)) tracked today").font(.subheadline)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Energy")
                    Spacer()
                    Text("\(model.energy) of \(fullEnergy)").monospacedDigit()
                }
                .font(.caption.bold())
                ProgressView(value: Double(min(model.energy, fullEnergy)), total: Double(fullEnergy))
                    .tint(model.energy >= 25 ? Color.moss : Color.gold)
                    .accessibilityLabel("Energy")
                    .accessibilityValue("\(model.energy) of \(fullEnergy)")
                Text(model.plan.costPerMinute == 0 ? "Extra minutes are off. \(model.pet.name) keeps all their energy." : "Extra minutes make \(model.pet.name) sleepy. Energy refills overnight.")
                    .font(.caption)
                    .opacity(0.6)
            }
        }
        .card()
    }
}

/// Today's usage for every group and app, dense enough to show a dozen apps at once, with extra time for whatever
/// has run out.
private struct LimitsOverview: View {
    @EnvironmentObject private var model: PawsModel
    @State private var buying: BuyRequest?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(spacing: 10) {
                if model.plan.groups.isEmpty {
                    Text("Nothing is limited yet.")
                        .font(.subheadline)
                        .opacity(0.6)
                        .frame(maxWidth: .infinity, minHeight: 80)
                }
                ForEach(model.plan.groups) { group in
                    GroupCard(group: group, now: context.date) { buying = $0 }
                }
                Text("Lower limits and moves apply now; a stricter old limit stays for 24 hours. Raising a limit or removing an app takes 24 hours.")
                    .font(.caption2)
                    .multilineTextAlignment(.center)
                    .opacity(0.55)
            }
        }
        .sheet(item: $buying) { request in
            BuySheet(request: request) { buying = nil }
        }
    }
}

private struct GroupCard: View {
    @EnvironmentObject private var model: PawsModel
    let group: LimitGroup
    let now: Date
    let buy: (BuyRequest) -> Void

    var body: some View {
        let title = model.plan.title(of: group)
        let sites = Array(group.sites)

        VStack(alignment: .leading, spacing: 6) {
            UsageMeter(title, used: model.used(for: group), minutes: group.minutes, extra: model.extra(for: group.id)) {
                GroupName(group: group)
            }
            if !sites.isEmpty {
                HStack(spacing: 10) {
                    ForEach(sites.prefix(3), id: \.self) { site in
                        Label(site).lineLimit(1)
                    }
                    if sites.count > 3 { Text("+\(sites.count - 3)") }
                }
                .font(.caption)
                .opacity(0.7)
            }
            if let pending = group.pendingMinutes, let at = group.pendingAt, at > now {
                PendingRise(minutes: pending, at: at, now: now)
            }
            if let removeAt = group.removeAt, removeAt > now {
                (Text("Leaves in ") + Text(timerInterval: now...removeAt, countsDown: true))
                    .font(.caption)
                    .monospacedDigit()
                    .opacity(0.7)
            }
            ForEach(model.members(of: group)) { rule in
                Divider().opacity(0.5)
                AppUsageRow(rule: rule, now: now, buy: buy)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.mint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// A group's name, or Apple's category label while the user hasn't named it.
private struct GroupName: View {
    let group: LimitGroup

    var body: some View {
        if let category = group.category, group.name.isEmpty {
            Label(category)
        } else {
            Text(group.name)
        }
    }
}

/// "12 of 30 min" with a bar; caps include extra time bought today.
private struct UsageMeter<Title: View>: View {
    /// Spoken name of the meter.
    let name: String
    let used: Int
    let minutes: Int
    let extra: Int
    let title: Title

    init(_ name: String, used: Int, minutes: Int, extra: Int, @ViewBuilder title: () -> Title) {
        self.name = name
        self.used = used
        self.minutes = minutes
        self.extra = extra
        self.title = title()
    }

    var body: some View {
        let cap = minutes + extra
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                title.font(.subheadline.bold()).lineLimit(1)
                Spacer()
                Text(cap == 0 ? "Blocked" : "\(used) of \(minutesText(cap))")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.black)
            }
            if cap > 0 {
                ProgressView(value: Double(min(used, cap)), total: Double(cap))
                    .tint(used >= cap ? Color.gold : Color.moss)
                    .accessibilityLabel(name)
                    .accessibilityValue("\(used) of \(cap) minutes used")
            }
            if extra > 0 {
                Text("Includes \(minutesText(extra)) of extra time today").font(.caption).opacity(0.7)
            }
        }
    }
}

extension UsageMeter where Title == Text {
    init(_ name: String, used: Int, minutes: Int, extra: Int) {
        self.init(name, used: used, minutes: minutes, extra: extra) { Text(name) }
    }
}

private struct PendingRise: View {
    let minutes: Int
    let at: Date
    let now: Date

    var body: some View {
        (Text(minutes < 0 ? "Follows only the group in " : "Rises to \(limitText(minutes).lowercased()) in ")
            + Text(timerInterval: now...at, countsDown: true))
            .font(.caption)
            .monospacedDigit()
            .opacity(0.7)
    }
}

private struct AppUsageRow: View {
    @EnvironmentObject private var model: PawsModel
    let rule: AppRule
    let now: Date
    let buy: (BuyRequest) -> Void

    var body: some View {
        let used = model.used(for: rule)
        // Its own limit, or a stricter one kept after a move, including extra time.
        let cap = model.limit(for: rule.id)

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Label(rule.token).font(.subheadline).lineLimit(1)
                Spacer(minLength: 6)
                Text(cap.map { $0 == 0 ? "Blocked" : "\(used) of \(minutesText($0))" } ?? "\(used) min")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.black)
                Button { buy(BuyRequest(rule: rule)) } label: {
                    Image(systemName: "plus.circle.fill").font(.title2)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add time to this app")
                .disabled(!model.blocked(rule) || model.emergency?.active(at: now) == true
                          || model.saving || model.scheduledNow || model.focusEnd != nil)
            }
            if let held = rule.heldMinutes, let until = rule.heldUntil, until > now {
                (Text(held == 0 ? "Block kept for " : "\(minutesText(held)) limit kept for ")
                    + Text(timerInterval: now...until, countsDown: true))
                    .font(.caption)
                    .monospacedDigit()
                    .opacity(0.7)
            }
            if let pending = rule.pendingMinutes, let at = rule.pendingAt, at > now {
                PendingRise(minutes: pending, at: at, now: now)
            }
            if let removeAt = rule.removeAt, removeAt > now {
                HStack {
                    (Text("Leaves in ") + Text(timerInterval: now...removeAt, countsDown: true))
                        .font(.caption)
                        .monospacedDigit()
                        .opacity(0.7)
                    Spacer()
                    Button("Keep blocking") { model.keep(rule) }
                        .font(.caption.bold())
                }
            }
        }
    }
}

private struct BuySheet: View {
    @EnvironmentObject private var model: PawsModel
    let request: BuyRequest
    let close: () -> Void
    @State private var minutes = 0
    @State private var quietPass = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let content = options(at: context.date)
            // Fixed on a phone at standard text sizes. Keep everything reachable at accessibility sizes.
            ViewThatFits(in: .vertical) {
                content.fixedSize(horizontal: false, vertical: true)
                ScrollView { content }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.cream.ignoresSafeArea())
        .presentationDetents([.height(560), .large])
        .sheet(isPresented: $quietPass) { QuietPassView(managing: false) }
        .fontDesign(.rounded)
        .foregroundStyle(Color.ink)
        .tint(.moss)
    }

    private func options(at now: Date) -> some View {
        let rule = request.rule.flatMap { id in model.rules.first { $0.id == id } }
        let group = model.plan.group(rule?.groupID ?? request.group)
        let target = request.rule ?? request.group
        let current = (rule.map { model.blocked($0) } ?? model.exhausted(target)) ? target : nil
        let cost = model.plan.costPerMinute
        let blocker = model.buyBlocker(at: now)
        let chosen = blocker == nil && minutes * cost <= model.energy && Pasture.purchaseOptions.contains(minutes)
        let price = chosen ? minutes * cost : 0
        let paused = model.emergency?.active(at: now) == true

        return VStack(spacing: 12) {
            HStack {
                Text("More time").font(.title.bold())
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").font(.headline)
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.7), in: Circle())
                }
                .accessibilityLabel("Close")
            }
            energyPreview(left: model.energy - price, cost: cost)
            VStack(spacing: 6) {
                if let rule {
                    usage(for: rule.id, used: model.used(for: rule)) { Label(rule.token) }
                }
                if let group {
                    usage(for: group.id, used: model.used(for: group)) { GroupName(group: group) }
                }
            }
            if let blocker {
                Text(blocker).font(.subheadline.bold()).multilineTextAlignment(.center)
            } else if let current {
                Text(rule.flatMap { model.limit(for: $0.id) } != nil
                     ? "Spend energy once to extend both this app and its group."
                     : "All apps in this group share the extra time today.")
                    .font(.subheadline).multilineTextAlignment(.center)
                ChoiceGrid(options: Pasture.purchaseOptions, selection: $minutes,
                           columns: Pasture.purchaseOptions.count,
                           enabled: { $0 * cost <= model.energy }) { minutesText($0) }
                Button {
                    model.buy(minutes: minutes, for: current)
                    minutes = 0
                    close()
                } label: {
                    Text(chosen ? "Add \(minutesText(minutes)) · \(price) energy" : "Choose minutes")
                }
                .buttonStyle(PillStyle())
                .disabled(!chosen || !model.canBuy(for: current))
            } else {
                Text("This limit has time left.").font(.subheadline)
            }
            if current != nil || paused { EmergencyControl(presenting: $quietPass) }
        }
    }

    private func energyPreview(left: Int, cost: Int) -> some View {
        HStack(spacing: 14) {
            PipScene(mood: PipMood(energy: left), pet: model.pet)
                .frame(width: 112, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(model.pet.name).font(.headline).lineLimit(1)
                Text("\(left) energy left").font(.subheadline.bold()).monospacedDigit()
                    .contentTransition(.numericText())
                ProgressView(value: Double(left), total: Double(fullEnergy))
                    .tint(left >= 25 ? Color.moss : Color.gold)
                    .accessibilityLabel("Energy after adding time")
                    .accessibilityValue("\(left) of \(fullEnergy)")
                if cost > 0 { Text("\(cost) energy per minute").font(.caption) }
            }
        }
        .padding(12)
        .background(Color.mint, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .animation(.snappy, value: left)
    }

    private func usage<Title: View>(for id: UUID, used: Int, @ViewBuilder title: () -> Title) -> some View {
        HStack {
            title().font(.subheadline.bold()).lineLimit(1)
            Spacer(minLength: 4)
            if let limit = model.limit(for: id) {
                Text(limit == 0 ? "Blocked" : "\(used) of \(limit) min")
            } else {
                Text(minutesText(used))
            }
        }
        .font(.subheadline)
        .monospacedDigit()
    }
}

private struct TodayCard: View {
    @EnvironmentObject private var model: PawsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Today").font(.headline).opacity(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(model.total) min").font(.system(size: 36, weight: .bold, design: .rounded)).monospacedDigit()
                Text("tracked").font(.headline).opacity(0.7)
            }
            ForEach(model.plan.groups) { group in
                UsageMeter(model.plan.title(of: group), used: model.used(for: group), minutes: group.minutes, extra: model.extra(for: group.id)) {
                    GroupName(group: group)
                }
            }
            if model.scheduledNow {
                Label("Quiet hours. Your selected apps are blocked.", systemImage: "moon.stars.fill").font(.subheadline)
            }
            Text("Screen Time reports usage in steps, so totals can lag a little. An app counts toward both its own limit and its group.")
                .font(.caption)
                .opacity(0.6)
        }
        .card()
    }
}

private struct FocusCard: View {
    @EnvironmentObject private var model: PawsModel
    @State private var minutes = 30

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 10) {
                if let end = model.focusEnd, end > context.date {
                    Text(timerInterval: context.date...end, countsDown: true)
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("Your selected apps are blocked. \(model.pet.name) is keeping you company.")
                        .font(.subheadline)
                        .opacity(0.7)
                    Button("End early", role: .destructive) { model.cancelFocus() }
                        .buttonStyle(PillStyle(filled: false))
                } else {
                    Stepper(value: $minutes, in: 15...120, step: 15) {
                        Text("Focus · \(minutesText(minutes))").font(.headline).monospacedDigit()
                    }
                    Text("Block selected apps until the timer ends.")
                        .font(.subheadline)
                        .opacity(0.7)
                    Button {
                        model.focus(minutes: minutes)
                        UsageAnalytics.shared.capture(.focusStarted)
                    } label: {
                        Label("Start focus", systemImage: "timer")
                    }
                    .buttonStyle(PillStyle())
                    .disabled(!model.plan.isConfigured)
                }
            }
        }
        .card()
    }
}

private struct InsightsCard: View {
    @EnvironmentObject private var model: PawsModel

    /// Days without any activity keep full energy, so they don't count as good days.
    private func tracked(_ day: Day) -> Bool { day.total > 0 || day.focus > 0 || day.spent > 0 }

    private func recap(_ days: [Day]) -> String {
        let name = model.pet.name
        let known = days.filter(tracked)
        let asleep = known.filter { PipMood(energy: $0.energy) == .empty }.count
        if known.isEmpty { return "\(name) is ready for your first day." }
        if asleep == 0 { return known.count == 7 ? "\(name) stayed awake all week!" : "\(name) has stayed awake so far!" }
        return "\(name) fell asleep on \(asleep) \(asleep == 1 ? "day" : "days")."
    }

    var body: some View {
        let days = model.history
        let peak = max(days.map { max($0.total, $0.focus) }.max() ?? 0, 1)
        let average = days.isEmpty ? 0 : days.map(\.total).reduce(0, +) / days.count
        let focused = days.map(\.focus).reduce(0, +)

        VStack(alignment: .leading, spacing: 16) {
            PipScene(mood: PipMood(energy: model.energy), pet: model.pet)
                .frame(height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Last 7 days").font(.subheadline.bold()).opacity(0.6)
                Text(recap(days)).font(.system(.title3, design: .rounded, weight: .bold))
            }
            HStack(spacing: 24) {
                Stat(value: minutesText(average), label: "min. daily usage (avg.)")
                Stat(value: minutesText(focused), label: "focused")
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(days, id: \.date) { day in
                    VStack(spacing: 6) {
                        PipScene(mood: PipMood(energy: day.energy), pet: model.pet)
                            .aspectRatio(1, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .opacity(tracked(day) ? 1 : 0.3)
                        HStack(alignment: .bottom, spacing: 3) {
                            Bar(value: day.total, peak: peak, color: .ink)
                            Bar(value: day.focus, peak: peak, color: .moss)
                        }
                        .frame(height: 110, alignment: .bottom)
                        Text(day.date.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption2.bold())
                            .opacity(AllowanceDay.contains(day.date, at: Date()) ? 1 : 0.5)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day.date.formatted(.dateTime.weekday(.wide))): \(day.total) minutes scrolling, \(day.focus) minutes focus, \(day.energy) energy left")
                }
            }
            HStack(spacing: 16) {
                Legend(color: .ink, text: "Scrolling")
                Legend(color: .moss, text: "Focus")
            }
            .font(.caption)
        }
        .card()
    }
}

private struct Stat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.bold()).monospacedDigit()
            Text(label).font(.caption).opacity(0.6)
        }
    }
}

private struct Bar: View {
    let value: Int
    let peak: Int
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            VStack {
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(color)
                    .frame(height: max(4, proxy.size.height * CGFloat(value) / CGFloat(peak)))
                    .opacity(value == 0 ? 0.2 : 1)
            }
        }
    }
}

private struct Legend: View {
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).opacity(0.7)
        }
    }
}

// MARK: - Settings

private struct SettingsView: View {
    @EnvironmentObject private var model: PawsModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Plan
    @State private var pet: Pet
    private enum Page: Hashable { case pet, limits, privacy }
    @State private var path: [Page] = []
    @State private var managingPIN = false
    @State private var hasPIN: Bool?

    init(plan: Plan, pet: Pet) {
        _draft = State(initialValue: plan.draft)
        _pet = State(initialValue: pet)
    }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section {
                    NavigationLink(value: Page.pet) {
                        HStack(spacing: 12) {
                            PipScene(mood: .happy, pet: pet)
                                .frame(width: 52, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pet.named?.name ?? "Choose a name")
                                    .font(.headline)
                                    .lineLimit(1)
                                Text(pet.breed)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .accessibilityLabel("Your pet: \(pet.named?.name ?? "Choose a name"), \(pet.breed)")
                }
                Section {
                    NavigationLink(value: Page.limits) {
                        LabeledContent {
                            Text(draft.selection.summary)
                                .lineLimit(1)
                        } label: {
                            Label("Groups and limits", systemImage: "hourglass")
                        }
                    }
                    .disabled(model.saving)
                } header: {
                    Text("Daily limits")
                } footer: {
                    Text(focusing
                         ? "Apps and websites can be changed once this focus session ends."
                         : "Choose apps, categories and websites. Tap Save here to apply your changes.")
                }
                Section {
                    CostPicker(cost: $draft.costPerMinute)
                        .padding(.vertical, 4)
                } header: {
                    Text("Extra time")
                } footer: {
                    Text("Extra minutes apply for today. Energy refills overnight.")
                }
                Section {
                    Button { managingPIN = true } label: {
                        LabeledContent {
                            HStack(spacing: 6) {
                                if let hasPIN {
                                    Text(hasPIN ? "Set" : "Not set")
                                        .foregroundStyle(hasPIN ? Color.moss : Color.secondary)
                                }
                                Image(systemName: "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(.tertiary)
                            }
                        } label: {
                            Label {
                                Text("Quiet Pass PIN").foregroundStyle(Color.ink)
                            } icon: {
                                Image(systemName: "ticket.fill").foregroundStyle(Color.moss)
                            }
                        }
                    }
                    .accessibilityLabel("Quiet Pass PIN")
                    .accessibilityValue(hasPIN == true ? "Set" : hasPIN == false ? "Not set" : "")
                } header: {
                    Text("Quiet Pass")
                } footer: {
                    Text("Stored only on this iPhone. Hand your phone to someone you trust so their 4-digit PIN can pause daily limits for 10 minutes, even at 0 energy.")
                }
                Section {
                    Toggle(isOn: $draft.schedule.animation()) {
                        Label("Recurring quiet hours", systemImage: "moon.stars.fill")
                    }
                    if draft.schedule {
                        DatePicker("From", selection: time(\.start), displayedComponents: .hourAndMinute)
                        DatePicker("Until", selection: time(\.end), displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("Schedule")
                } footer: {
                    if draft.schedule {
                        if !scheduleValid {
                            Text("Quiet hours need to last at least 15 minutes.").foregroundStyle(.red)
                        } else {
                            Text(draft.end < draft.start ? "Runs overnight, into the next morning." : "Selected apps and websites are blocked during these hours every day.")
                        }
                    }
                }
                Section {
                    Toggle(isOn: $draft.adultFilter) {
                        Label("Filter adult websites", systemImage: "safari.fill")
                    }
                } header: {
                    Text("Web filter")
                } footer: {
                    Text("Uses Screen Time’s built-in web content filter in Safari.")
                }
                Section {
                    NavigationLink(value: Page.privacy) {
                        Label("Privacy", systemImage: "hand.raised.fill")
                    }
                } footer: {
                    Text("No account or ads. Screen Time data stays on this iPhone.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.cream.ignoresSafeArea())
            .toolbarBackground(Color.cream, for: .navigationBar)
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .pet:
                    ScrollView {
                        PetEditor(pet: $pet).padding(24)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .scrollBounceBehavior(.basedOnSize)
                    .background(Color.cream.ignoresSafeArea())
                    .toolbarBackground(Color.cream, for: .navigationBar)
                    .onAppear { UsageAnalytics.shared.capture(.petEditorOpened) }
                    .navigationTitle("Your pet")
                    .navigationBarTitleDisplayMode(.inline)
                case .limits:
                    LimitsPage(plan: $draft)
                case .privacy:
                    PrivacyView(pet: pet)
                        .toolbarBackground(Color.cream, for: .navigationBar)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let named = pet.named, named != model.pet { model.save(pet: named) }
                        if draft != model.plan.draft { model.save(draft) }
                        dismiss()
                    }
                    .bold()
                    .disabled(!scheduleValid || pet.named == nil || model.saving)
                }
            }
        }
        .task { await refreshPIN() }
        .onChange(of: managingPIN) { _, open in
            if !open { Task { await refreshPIN() } }
        }
        .interactiveDismissDisabled(draft != model.plan.draft || pet != model.pet)
        .sheet(isPresented: $managingPIN) { QuietPassView(managing: true) }
        .fontDesign(.rounded)
        .foregroundStyle(Color.ink)
        .tint(.moss)
    }

    private var focusing: Bool { model.focusEnd.map { $0 > .now } ?? false }

    /// Quiet hours wrap past midnight when `end < start`; equal times would mean zero length.
    private var scheduleValid: Bool {
        !draft.schedule || (draft.end - draft.start + 1440) % 1440 >= 15
    }

    private func refreshPIN() async {
        hasPIN = try? await QuietPassPIN.shared.isConfigured()
    }

    private func time(_ key: WritableKeyPath<Plan, Int>) -> Binding<Date> {
        Binding {
            let minutes = draft[keyPath: key]
            return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            draft[keyPath: key] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
    }
}
