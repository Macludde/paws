import SwiftUI

struct PetEditor: View {
    @Binding var pet: Pet
    @State private var browsing = false
    @State private var previous: Pet?
    @State private var detailed = false
    @State private var region = Region.coat
    @FocusState private var naming: Bool

    private enum Region: String, CaseIterable {
        case coat = "Coat", ears = "Ears", bib = "Bib", marks = "Marks"
    }

    var body: some View {
        VStack(spacing: 10) {
            PipScene(mood: .happy, pet: pet)
                .frame(height: 190)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .accessibilityLabel("\(pet.coat.rawValue) \(pet.breed) with \(pet.design.rawValue) pattern")
                .overlay(alignment: .topLeading) {
                    if let previous {
                        Button {
                            var restored = previous
                            restored.name = pet.name
                            pet = restored
                            self.previous = nil
                        } label: {
                            Image(systemName: "arrow.uturn.backward").frame(width: 44, height: 44)
                                .background(Color.cream, in: Circle())
                        }
                        .accessibilityLabel("Undo appearance change")
                        .padding(8)
                    }
                }

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "tag.fill").foregroundStyle(Color.moss).accessibilityHidden(true)
                    TextField("Pet’s name", text: $pet.name)
                        .focused($naming)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .font(.headline)
                    if naming {
                        Button { pet.name = "" } label: {
                            Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Clear name")
                    }
                }
                .padding(.leading, 14).padding(.trailing, naming ? 2 : 14)
                .frame(minHeight: 46)
                .background(.white.opacity(0.8), in: Capsule())
                Button {
                    naming = false
                    previous = pet
                    pet.randomize(detailed: detailed)
                } label: {
                    Label("Randomize", systemImage: "dice.fill")
                        .font(.subheadline.bold()).padding(.horizontal, 14).frame(minHeight: 46)
                        .foregroundStyle(Color.cream).background(Color.ink, in: Capsule())
                }
                .accessibilityHint("Changes your \(pet.species.rawValue)’s appearance but keeps the name.")
            }
            if pet.named == nil {
                Text("Choose a name with 1 to 20 characters.").font(.caption.bold()).foregroundStyle(.red)
            }

            HStack(spacing: 10) {
                Button {
                    naming = false
                    browsing = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: pet.species == .dog ? "dog.fill" : "cat.fill")
                        Text(pet.breed).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "magnifyingglass").font(.caption.bold())
                    }
                    .padding(.horizontal, 14).frame(minHeight: 46)
                    .background(Color.mint, in: RoundedRectangle(cornerRadius: 16))
                }
                .accessibilityLabel("Find a dog or cat breed. Selected: \(pet.breed)")
                if detailed {
                    Menu {
                        Picker("Pattern", selection: Binding(get: { pet.design }, set: { pet.pattern = $0 })) {
                            ForEach(Pet.Pattern.allCases, id: \.self) { design in
                                Text(design.rawValue.capitalized).tag(design)
                            }
                        }
                        Button("Reset breed colors and pattern", systemImage: "arrow.counterclockwise", action: resetBreed)
                    } label: {
                        HStack(spacing: 6) {
                            Text(pet.design.rawValue.capitalized)
                            Image(systemName: "chevron.up.chevron.down").font(.caption.bold())
                        }
                        .padding(.horizontal, 14).frame(minHeight: 46)
                        .background(Color.mint, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .accessibilityLabel("Pattern: \(pet.design.rawValue)")
                } else {
                    Button(action: resetBreed) {
                        Label("Natural", systemImage: "arrow.counterclockwise")
                            .padding(.horizontal, 14).frame(minHeight: 46)
                            .background(Color.mint, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .accessibilityHint("Restore this breed’s colors and pattern.")
                }
            }
            .font(.subheadline.bold())

            Picker("Color controls", selection: $detailed) {
                Text("Simple").tag(false)
                Text("Detailed").tag(true)
            }
            .pickerStyle(.segmented)
            palette
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $browsing) {
            BreedPicker(pet: pet) { breed in
                if breed.name != pet.breed {
                    previous = pet
                    pet.choose(breed)
                }
                browsing = false
            }
        }
        .sensoryFeedback(.selection, trigger: detailed ? color(for: region) : pet.coat)
        .sensoryFeedback(.selection, trigger: pet.breed)
    }

    private func resetBreed() {
        naming = false
        var natural = pet
        natural.choose(pet.style)
        guard pet != natural else { return }
        previous = pet
        pet = natural
    }

    private func color(for zone: Region) -> Pet.Coat {
        switch zone {
        case .coat: pet.coat
        case .ears: pet.earCoat
        case .bib: pet.bibCoat
        case .marks: pet.accentCoat
        }
    }

    private func paint(_ coat: Pet.Coat) {
        switch region {
        case .coat:
            // Once the user starts painting, changing the base must not repaint the ears.
            pet.ears = pet.earCoat
            pet.coat = coat
        case .ears: pet.ears = coat
        case .bib: pet.bib = coat
        case .marks: pet.markings = coat
        }
    }

    private var palette: some View {
        VStack(spacing: 2) {
            if detailed {
                HStack(spacing: 0) {
                    ForEach(Region.allCases, id: \.self) { zone in
                        let selected = region == zone
                        Button { naming = false; region = zone } label: {
                            HStack(spacing: 5) {
                                Circle().fill(color(for: zone).color).frame(width: 12, height: 12)
                                    .overlay(Circle().strokeBorder(.white.opacity(0.8)))
                                Text(zone.rawValue).font(.subheadline.bold())
                            }
                            .foregroundStyle(selected ? Color.cream : Color.ink)
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(selected ? Color.ink : Color.clear, in: Capsule())
                            .frame(minHeight: 44)
                        }
                        .accessibilityValue(color(for: zone).rawValue)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 6), spacing: 0) {
                ForEach(Pet.Coat.allCases, id: \.self) { coat in
                    let look = pet.colored(coat)
                    let selected = detailed ? color(for: region) == coat : pet.matchesColors(of: look)
                    Button {
                        naming = false
                        if detailed {
                            paint(coat)
                        } else if !selected {
                            previous = pet
                            pet = look
                        }
                    } label: {
                        Circle().fill(coat.color)
                            .overlay {
                                if !detailed {
                                    Circle().fill(look.earCoat.color).offset(x: -17, y: -14)
                                    Circle().fill(look.bibCoat.color).offset(x: 8, y: 20)
                                }
                            }
                            .clipShape(Circle())
                            .frame(width: 32, height: 32)
                            .overlay(Circle().strokeBorder(Color.ink.opacity(0.1)))
                            .padding(4)
                            .overlay(Circle().strokeBorder(selected ? Color.ink : .clear, lineWidth: 2.5))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(detailed ? "\(coat.rawValue.capitalized) \(region.rawValue.lowercased())"
                                        : "\(coat.rawValue.capitalized) preset")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .padding(6).background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 24))
    }
}

private struct BreedPicker: View {
    let pet: Pet
    let select: (Pet.Breed) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(Pet.Species.allCases, id: \.self) { species in
                        let breeds = Pet.breeds(for: species)
                        NavigationLink {
                            BreedList(pet: pet, species: species, select: select)
                        } label: {
                            VStack(spacing: 0) {
                                PipScene(mood: .happy, pet: preview(for: species))
                                    .frame(height: 174)
                                    .accessibilityHidden(true)
                                HStack {
                                    Text(species.rawValue.capitalized).font(.title3.bold())
                                    Spacer()
                                    Text("\(breeds.count) breeds").font(.subheadline)
                                    Image(systemName: "chevron.right").font(.caption.bold())
                                }
                                .padding(16)
                            }
                            .background(Color.mint, in: RoundedRectangle(cornerRadius: 24))
                            .clipShape(RoundedRectangle(cornerRadius: 24))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(species.rawValue.capitalized)
                    }
                }
                .padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.cream)
            .navigationTitle("Dog or cat?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func preview(for species: Pet.Species) -> Pet {
        var preview = pet
        if species != pet.species, let first = Pet.breeds(for: species).first { preview.choose(first) }
        return preview
    }
}

private struct BreedList: View {
    let pet: Pet
    let species: Pet.Species
    let select: (Pet.Breed) -> Void
    @State private var query = ""

    var body: some View {
        let results = Pet.breeds(for: species, matching: query).sorted { $0.name < $1.name }
        List {
            if query.isEmpty {
                Section {
                    Button {
                        if let breed = pet.randomBreed(for: species) { select(breed) }
                    } label: {
                        Label("Randomize for me", systemImage: "dice.fill")
                            .font(.headline).foregroundStyle(Color.ink)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .contentShape(Rectangle())
                    }
                    .listRowBackground(Color.mint)
                }
            }
            Section {
                ForEach(results) { breed in
                    Button { select(breed) } label: { row(breed) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(breed.name == pet.breed ? .isSelected : [])
                }
            }
        }
        .overlay { if results.isEmpty { ContentUnavailableView.search(text: query) } }
        .scrollDismissesKeyboard(.immediately)
        .scrollContentBackground(.hidden)
        .background(Color.cream)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search breeds")
        .navigationTitle(species == .dog ? "Dog breeds" : "Cat breeds")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ breed: Pet.Breed) -> some View {
        var preview = pet
        if breed.name != pet.breed { preview.choose(breed) }
        return HStack(spacing: 12) {
            PipScene(mood: .happy, pet: preview)
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            Text(breed.name).font(.headline)
            Spacer()
            if breed.name == pet.breed {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.moss)
            }
        }
        .contentShape(Rectangle())
    }
}
