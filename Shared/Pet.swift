import Foundation

/// Unset color zones follow the breed.
struct Pet: Codable, Equatable {
    enum Species: String, Codable, CaseIterable { case dog, cat }
    enum Coat: String, Codable, CaseIterable {
        case caramel, cream, charcoal, ginger, snow, silver, chocolate, black, honey, cinnamon, blue, sable
    }
    static let starterNames = [
        "Mochi", "Bean", "Luna", "Milo", "Pepper", "Coco", "Otis", "Maple", "Olive", "Finn",
        "Poppy", "Biscuit", "Nori", "Pip", "Teddy", "Sunny", "Miso", "Clover", "Ziggy", "Scout",
        "Willow", "Peanut", "Basil", "Tofu", "Hazel", "Louie", "Loki", "Pickles", "Honey", "Remy",
        "Waffles", "Ruby", "Simba", "Boba", "Daisy", "Pixel", "Archie", "Nova", "Chai", "Pebble",
        "Rocket", "Skye", "Pumpkin", "Alfie", "Ginger", "Sage", "Taco", "Mango", "Panda", "Kiwi"
    ]
    var name = "Mochi"
    var species = Species.dog
    var breed = "Corgi"
    var coat = Coat.caramel
    var ears: Coat?
    var bib: Coat?
    var markings: Coat?
    var pattern: Pattern?

    enum Pattern: String, Codable, CaseIterable {
        case solid, blaze, mask, patch, stripes, spots, points, tricolor, speckles, socks, marbled
    }
    enum EarShape { case pointed, floppy, folded, round, tufted, long, curly }
    struct Breed: Identifiable {
        let species: Species
        let name: String
        let coat: Coat
        let ears: EarShape
        let size: Double
        let pattern: Pattern
        let accent: Coat
        let earColor: Coat?
        let fluffy: Bool
        let aliases: String
        var id: String { name }

        init(_ species: Species, _ name: String, _ coat: Coat, _ ears: EarShape, _ size: Double,
             _ pattern: Pattern, _ accent: Coat, earColor: Coat? = nil, fluffy: Bool = false, aliases: String = "") {
            self.species = species; self.name = name; self.coat = coat; self.ears = ears; self.size = size
            self.pattern = pattern; self.accent = accent; self.earColor = earColor; self.fluffy = fluffy; self.aliases = aliases
        }
    }

    static let catalog: [Breed] = [
        Breed(.dog, "Corgi", .caramel, .pointed, 1, .blaze, .snow, aliases: "Pembroke Welsh Corgi Cardigan Welsh Corgi"),
        Breed(.dog, "Labrador", .cream, .floppy, 1, .solid, .honey, aliases: "Labrador Retriever Lab"),
        Breed(.dog, "Shiba", .ginger, .pointed, 0.68, .socks, .snow, aliases: "Shiba Inu"),
        Breed(.dog, "Golden Retriever", .honey, .long, 0.84, .socks, .cream, fluffy: true),
        Breed(.dog, "German Shepherd", .sable, .pointed, 0.94, .mask, .charcoal, earColor: .charcoal, aliases: "GSD Alsatian"),
        Breed(.dog, "Husky", .silver, .pointed, 0.88, .tricolor, .charcoal, earColor: .charcoal, aliases: "Siberian Husky"),
        Breed(.dog, "Border Collie", .black, .folded, 0.93, .blaze, .snow, fluffy: true),
        Breed(.dog, "Australian Shepherd", .silver, .folded, 1, .marbled, .charcoal, earColor: .black, fluffy: true, aliases: "Aussie merle"),
        Breed(.dog, "Poodle", .cream, .curly, 1, .solid, .honey, fluffy: true, aliases: "toy miniature doodle"),
        Breed(.dog, "Dachshund", .chocolate, .long, 1.1, .points, .caramel, aliases: "Doxie sausage wiener"),
        Breed(.dog, "Beagle", .caramel, .long, 1, .blaze, .snow, earColor: .chocolate),
        Breed(.dog, "French Bulldog", .cream, .round, 1, .patch, .charcoal, earColor: .charcoal, aliases: "Frenchie"),
        Breed(.dog, "Pug", .cream, .folded, 0.69, .mask, .chocolate, earColor: .chocolate),
        Breed(.dog, "Chihuahua", .honey, .round, 1.15, .blaze, .cream),
        Breed(.dog, "Dalmatian", .snow, .floppy, 0.94, .spots, .black, earColor: .black),
        Breed(.dog, "Cocker Spaniel", .cinnamon, .curly, 1.12, .blaze, .cream, earColor: .chocolate),
        Breed(.dog, "Pomeranian", .ginger, .pointed, 0.77, .points, .cream, fluffy: true, aliases: "Pom spitz"),
        Breed(.dog, "Jack Russell", .snow, .folded, 0.85, .patch, .cinnamon, earColor: .cinnamon, aliases: "Terrier"),
        Breed(.dog, "Rottweiler", .black, .folded, 1, .points, .cinnamon, aliases: "Rottie"),
        Breed(.dog, "German Shorthaired Pointer", .snow, .floppy, 1.12, .speckles, .chocolate, earColor: .chocolate, aliases: "GSP"),
        Breed(.dog, "Bulldog", .snow, .folded, 0.8, .marbled, .cinnamon, earColor: .honey, aliases: "English Bulldog British Bulldog"),
        Breed(.dog, "Cane Corso", .charcoal, .floppy, 0.88, .mask, .black, aliases: "Italian Mastiff"),
        Breed(.dog, "Cavalier King Charles Spaniel", .snow, .curly, 1.08, .tricolor, .cinnamon, earColor: .cinnamon, aliases: "Cav CKCS Blenheim"),
        Breed(.dog, "Yorkshire Terrier", .caramel, .pointed, 0.74, .tricolor, .charcoal, earColor: .sable, fluffy: true, aliases: "Yorkie"),
        Breed(.dog, "Doberman Pinscher", .black, .pointed, 0.9, .points, .cinnamon, aliases: "Dobermann Dobie"),
        Breed(.dog, "Miniature Schnauzer", .charcoal, .folded, 1.03, .points, .silver, fluffy: true, aliases: "Mini Schnauzer"),
        Breed(.dog, "Boxer", .cinnamon, .folded, 1.04, .mask, .black, earColor: .chocolate),
        Breed(.dog, "Bernese Mountain Dog", .black, .floppy, 1.12, .blaze, .snow, fluffy: true, aliases: "Berner Sennenhund"),
        Breed(.dog, "Shih Tzu", .cream, .long, 0.95, .tricolor, .sable, earColor: .chocolate, fluffy: true),
        Breed(.dog, "Great Dane", .snow, .floppy, 1.16, .marbled, .black, earColor: .charcoal, aliases: "Harlequin Grand Danois"),
        Breed(.dog, "Boston Terrier", .black, .round, 0.94, .blaze, .snow),
        Breed(.dog, "Havanese", .snow, .curly, 0.89, .patch, .sable, earColor: .sable, fluffy: true),
        Breed(.dog, "English Springer Spaniel", .snow, .long, 1.08, .tricolor, .chocolate, earColor: .chocolate),
        Breed(.dog, "Miniature American Shepherd", .cream, .folded, 0.8, .marbled, .cinnamon, earColor: .chocolate, fluffy: true, aliases: "Mini Aussie Mini Australian Shepherd"),
        Breed(.dog, "Shetland Sheepdog", .sable, .pointed, 0.82, .blaze, .snow, earColor: .chocolate, fluffy: true, aliases: "Sheltie"),
        Breed(.dog, "Brittany", .snow, .floppy, 1, .patch, .ginger, earColor: .ginger, aliases: "Brittany Spaniel"),
        Breed(.dog, "Belgian Malinois", .honey, .pointed, 0.86, .mask, .black, earColor: .black, aliases: "Belgian Shepherd"),
        Breed(.dog, "Basset Hound", .snow, .long, 1.2, .marbled, .caramel, earColor: .chocolate),
        Breed(.dog, "English Cocker Spaniel", .honey, .curly, 1.14, .solid, .cream, earColor: .cinnamon),
        Breed(.dog, "Vizsla", .cinnamon, .long, 0.88, .solid, .ginger, aliases: "Hungarian Pointer"),
        Breed(.dog, "Maltese", .snow, .floppy, 1.06, .solid, .cream, fluffy: true),
        Breed(.dog, "Collie", .caramel, .folded, 0.87, .tricolor, .sable, earColor: .chocolate, fluffy: true, aliases: "Rough Collie Smooth Collie"),
        Breed(.dog, "Mastiff", .cream, .floppy, 0.98, .mask, .charcoal, earColor: .charcoal, aliases: "English Mastiff"),
        Breed(.dog, "Samoyed", .snow, .pointed, 0.84, .solid, .cream, fluffy: true, aliases: "Sammy"),
        Breed(.dog, "Whippet", .silver, .folded, 0.78, .blaze, .snow, earColor: .charcoal),
        Breed(.dog, "Goldendoodle", .honey, .curly, 0.92, .socks, .cream, fluffy: true, aliases: "Golden Doodle"),
        Breed(.dog, "Akita", .sable, .pointed, 0.88, .blaze, .cream, fluffy: true, aliases: "Akita Inu"),
        Breed(.dog, "Newfoundland", .black, .floppy, 1, .solid, .charcoal, fluffy: true, aliases: "Newfie"),
        Breed(.dog, "West Highland White Terrier", .snow, .pointed, 1.12, .solid, .cream, fluffy: true, aliases: "Westie"),
        Breed(.dog, "Australian Cattle Dog", .blue, .pointed, 0.98, .speckles, .charcoal, earColor: .black, aliases: "Blue Heeler Red Heeler"),
        Breed(.cat, "Tabby", .ginger, .pointed, 0.84, .stripes, .cinnamon, aliases: "Domestic shorthair DSH orange mackerel"),
        Breed(.cat, "Siamese", .cream, .pointed, 0.89, .mask, .chocolate, earColor: .chocolate, aliases: "Meezer seal point colorpoint"),
        Breed(.cat, "Tuxedo", .black, .pointed, 0.84, .blaze, .snow, aliases: "Bicolor black and white"),
        Breed(.cat, "Maine Coon", .sable, .tufted, 0.98, .stripes, .chocolate, fluffy: true, aliases: "Coon cat gentle giant"),
        Breed(.cat, "Persian", .snow, .round, 0.65, .solid, .cream, fluffy: true, aliases: "Longhair flat face"),
        Breed(.cat, "Bengal", .caramel, .pointed, 0.77, .speckles, .chocolate, aliases: "Leopard rosetted"),
        Breed(.cat, "Ragdoll", .cream, .pointed, 0.76, .tricolor, .sable, earColor: .sable, fluffy: true, aliases: "Raggie"),
        Breed(.cat, "British Shorthair", .blue, .round, 0.74, .solid, .silver, aliases: "BSH British Blue"),
        Breed(.cat, "Scottish Fold", .silver, .folded, 0.75, .stripes, .blue, aliases: "Fold Highland Fold"),
        Breed(.cat, "Russian Blue", .blue, .pointed, 0.95, .socks, .silver, aliases: "Archangel Blue"),
        Breed(.cat, "Calico", .snow, .pointed, 0.84, .marbled, .ginger, earColor: .charcoal, aliases: "tortoiseshell tortie tricolor"),
        Breed(.cat, "Norwegian Forest", .charcoal, .tufted, 0.85, .blaze, .snow, fluffy: true, aliases: "Wegie NFC Skogkatt"),
        Breed(.cat, "Sphynx", .cream, .pointed, 1.12, .solid, .caramel, earColor: .caramel, aliases: "Hairless Canadian Sphynx bald"),
        Breed(.cat, "Abyssinian", .cinnamon, .pointed, 1.04, .solid, .chocolate, earColor: .chocolate, aliases: "Aby ruddy ticked"),
        Breed(.cat, "Devon Rex", .silver, .pointed, 1.14, .patch, .charcoal, earColor: .charcoal, aliases: "Pixie cat elf curly"),
        Breed(.cat, "Exotic Shorthair", .honey, .round, 0.62, .stripes, .cinnamon, aliases: "Exotic short-haired Persian"),
        Breed(.cat, "American Shorthair", .silver, .pointed, 0.8, .stripes, .charcoal, earColor: .charcoal, aliases: "ASH silver tabby"),
        Breed(.cat, "Birman", .snow, .pointed, 0.8, .mask, .blue, earColor: .blue, fluffy: true, aliases: "Sacred Cat of Burma gloved"),
        Breed(.cat, "Siberian", .honey, .tufted, 0.86, .stripes, .sable, earColor: .sable, fluffy: true, aliases: "Siberian Cat Neva Masquerade"),
        Breed(.cat, "Burmese", .chocolate, .round, 0.78, .mask, .black, earColor: .black, aliases: "Burm sable"),
        Breed(.cat, "Oriental Shorthair", .charcoal, .pointed, 1.22, .solid, .black, earColor: .black, aliases: "OSH Oriental"),
        Breed(.cat, "Bombay", .black, .round, 0.82, .solid, .charcoal, aliases: "Black cat panther"),
        Breed(.cat, "Savannah", .honey, .tufted, 1.16, .spots, .black, earColor: .black, aliases: "Serval hybrid"),
        Breed(.cat, "Egyptian Mau", .silver, .pointed, 0.94, .spots, .charcoal, earColor: .charcoal, aliases: "Mau spotted"),
        Breed(.cat, "Munchkin", .caramel, .pointed, 0.86, .blaze, .snow, aliases: "Sausage cat short legs dwarf"),
        Breed(.cat, "Himalayan", .snow, .round, 0.64, .mask, .chocolate, earColor: .chocolate, fluffy: true, aliases: "Himmie colorpoint Persian"),
        Breed(.cat, "Chartreux", .blue, .pointed, 0.8, .solid, .charcoal, aliases: "French blue"),
        Breed(.cat, "Cornish Rex", .snow, .pointed, 1.18, .patch, .charcoal, earColor: .charcoal, aliases: "Rex wavy curly"),
        Breed(.cat, "Turkish Angora", .snow, .pointed, 0.98, .solid, .cream, fluffy: true, aliases: "Angora odd-eyed white"),
        Breed(.cat, "Turkish Van", .snow, .tufted, 0.9, .tricolor, .ginger, earColor: .ginger, fluffy: true, aliases: "Van swimming cat odd-eyed"),
        Breed(.cat, "American Curl", .sable, .pointed, 0.9, .blaze, .snow, earColor: .chocolate, fluffy: true, aliases: "Curl curled ears"),
        Breed(.cat, "Japanese Bobtail", .snow, .pointed, 0.94, .patch, .ginger, earColor: .ginger, aliases: "Maneki-neko lucky cat Mi-ke bobtail"),
        Breed(.cat, "Manx", .caramel, .round, 0.8, .stripes, .chocolate, aliases: "Tailless rumpy Isle of Man"),
        Breed(.cat, "Tonkinese", .sable, .pointed, 0.9, .mask, .chocolate, earColor: .chocolate, aliases: "Tonk mink"),
        Breed(.cat, "Balinese", .cream, .pointed, 1.05, .mask, .sable, earColor: .sable, fluffy: true, aliases: "Long-haired Siamese Javanese"),
        Breed(.cat, "Somali", .ginger, .tufted, 1, .solid, .cinnamon, earColor: .cinnamon, fluffy: true, aliases: "Fox cat long-haired Abyssinian"),
        Breed(.cat, "Snowshoe", .sable, .pointed, 0.86, .tricolor, .chocolate, earColor: .chocolate, aliases: "Mittens white paws"),
        Breed(.cat, "Ocicat", .cinnamon, .pointed, 0.94, .spots, .chocolate, earColor: .chocolate, aliases: "Oci spotted"),
        Breed(.cat, "Selkirk Rex", .cream, .round, 0.72, .solid, .honey, fluffy: true, aliases: "Sheep cat curly"),
        Breed(.cat, "Singapura", .cream, .pointed, 1.1, .points, .sable, earColor: .sable, aliases: "Kucinta smallest cat sepia"),
        Breed(.cat, "Nebelung", .blue, .tufted, 0.9, .socks, .silver, fluffy: true, aliases: "Long-haired Russian Blue"),
        Breed(.cat, "Ragamuffin", .cream, .round, 0.76, .marbled, .cinnamon, earColor: .sable, fluffy: true, aliases: "Muffin teddy bear"),
        Breed(.cat, "Toyger", .ginger, .round, 0.74, .stripes, .black, earColor: .black, aliases: "Toy tiger mini tiger"),
        Breed(.cat, "Korat", .blue, .pointed, 1.04, .solid, .silver, aliases: "Si Sawat"),
        Breed(.cat, "Khao Manee", .snow, .pointed, 1.06, .solid, .cream, aliases: "Diamond Eye"),
        Breed(.cat, "British Longhair", .silver, .round, 0.86, .solid, .cream, fluffy: true),
        Breed(.cat, "LaPerm", .honey, .tufted, 0.95, .marbled, .cinnamon, fluffy: true, aliases: "La Perm"),
        Breed(.cat, "Burmilla", .snow, .round, 0.93, .points, .silver, earColor: .silver),
        Breed(.cat, "Thai", .cream, .pointed, 1, .mask, .chocolate, earColor: .chocolate, aliases: "Old Style Siamese"),
        Breed(.cat, "Chausie", .sable, .tufted, 0.76, .stripes, .charcoal, aliases: "Jungle Curl")
    ]

    static func breeds(for species: Species, matching query: String = "") -> [Breed] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return catalog.filter { item in
            item.species == species && (term.isEmpty || "\(item.name) \(item.aliases) \(species.rawValue)s".localizedCaseInsensitiveContains(term))
        }
    }
    var style: Breed { Self.catalog.first { $0.name == breed && $0.species == species } ?? Self.catalog[0] }
    var earCoat: Coat { ears ?? style.earColor ?? coat }
    var bibCoat: Coat { bib ?? .snow }
    var accentCoat: Coat { markings ?? style.accent }
    var design: Pattern { pattern ?? style.pattern }

    mutating func choose(_ item: Breed) {
        self = Pet(name: name, species: item.species, breed: item.name, coat: item.coat)
    }

    /// Simple swatches stay the same across breeds. Only the marking contrast follows the pattern.
    /// Keep a chosen pattern when switching colors, and store only the existing avatar fields.
    func colored(_ base: Coat) -> Pet {
        var copy = self
        copy.coat = base
        let tones: (ears: Coat, bib: Coat, contrast: Coat) = switch base {
        case .caramel: (.cinnamon, .cream, .chocolate)
        case .cream: (.honey, .snow, .sable)
        case .charcoal: (.black, .silver, .black)
        case .ginger: (.cinnamon, .cream, .cinnamon)
        case .snow: (.silver, .snow, .charcoal)
        case .silver: (.blue, .snow, .charcoal)
        case .chocolate: (.black, .caramel, .black)
        case .black: (.charcoal, .snow, .silver)
        case .honey: (.caramel, .cream, .cinnamon)
        case .cinnamon: (.chocolate, .honey, .chocolate)
        case .blue: (.charcoal, .silver, .black)
        case .sable: (.chocolate, .cream, .chocolate)
        }
        copy.ears = tones.ears
        copy.bib = tones.bib
        switch design {
        case .blaze, .points, .socks, .solid: copy.markings = tones.bib == base ? tones.ears : tones.bib
        default: copy.markings = tones.contrast
        }
        return copy
    }

    func matchesColors(of other: Pet) -> Bool {
        coat == other.coat && earCoat == other.earCoat && bibCoat == other.bibCoat && accentCoat == other.accentCoat
    }

    func randomBreed(for species: Species) -> Breed? {
        Self.breeds(for: species).filter { $0.name != breed }.randomElement()
    }

    mutating func randomize(detailed: Bool) {
        guard let item = randomBreed(for: species) else { return }
        choose(item)
        let base = Coat.allCases.randomElement() ?? item.coat
        guard detailed else {
            self = colored(base)
            return
        }
        coat = base
        if Bool.random() { ears = Coat.allCases.randomElement() }
        if Bool.random() { markings = Coat.allCases.filter { $0 != coat }.randomElement() }
    }
}

/// Shared by the dashboard and the preview of an extra-time purchase in the editor.
enum PipMood {
    case happy, tired, empty

    init(energy: Int) {
        switch energy {
        case 60...: self = .happy
        case 25...: self = .tired
        default: self = .empty
        }
    }

    func line(for name: String) -> String {
        switch self {
        case .happy: "\(name) is ready to play!"
        case .tired: "\(name) is getting sleepy."
        case .empty: "\(name) is fast asleep."
        }
    }
}
