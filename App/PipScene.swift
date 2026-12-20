import SwiftUI

struct PipScene: View {
    let mood: PipMood
    var pet = Pet()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    var body: some View {
        // Keep the landscape out of the animation loop, especially in lists of pets.
        Canvas { context, size in
            if let paper = Paper.scene(context, size) {
                Portrait(pet: pet, mood: mood, time: 0).landscape(paper)
            }
        }
        .overlay {
            GeometryReader { proxy in
                let still = reduceMotion || proxy.size.height < 100
                TimelineView(.animation(minimumInterval: 1.0 / 24, paused: still || phase != .active)) { frame in
                    Canvas { context, size in
                        if let paper = Paper.scene(context, size) {
                            let time = still ? 0 : frame.date.timeIntervalSinceReferenceDate
                            Portrait(pet: pet, mood: mood, time: time).companion(paper)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(pet.name), \(pet.breed)")
    }
}

extension Pet.Coat {
    var color: Color { Color(rgb: fur.middle) }

    fileprivate var fur: (light: Int, middle: Int, dark: Int) {
        switch self {
        case .caramel: (0xFFCA69, 0xE99745, 0xB66132)
        case .cream: (0xFFF3CF, 0xF9DEAA, 0xD79865)
        case .charcoal: (0x797788, 0x555564, 0x353044)
        case .ginger: (0xFFAE59, 0xDD673C, 0xA7442C)
        case .snow: (0xFFFAE9, 0xFFE7C6, 0xF4C994)
        case .silver: (0xE2E4ED, 0xB0B5CA, 0x797C9B)
        case .chocolate: (0xA96D54, 0x714136, 0x492835)
        case .black: (0x545365, 0x302C3D, 0x211C2A)
        case .honey: (0xFFE395, 0xF9B94F, 0xCD7736)
        case .cinnamon: (0xE08A55, 0xAE5133, 0x763734)
        case .blue: (0xA2BBD1, 0x6985A5, 0x465274)
        case .sable: (0xD5A97D, 0x9F7155, 0x684644)
        }
    }
}

private extension Color {
    init(rgb: Int) {
        self.init(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

// Each layer gets its own copy of the canvas transform. Paths use local coordinates,
// with the head, ears and tail turning around the origin of their respective layer.
private struct Paper {
    var context: GraphicsContext

    static func scene(_ context: GraphicsContext, _ size: CGSize) -> Self? {
        let width = Double(size.width), height = Double(size.height)
        let scale = min(height / 280, width / 235)
        guard scale > 0 else { return nil }
        return Paper(context: context).at(width / 2, (height - 280 * scale) / 2, scale: scale)
    }

    func at(_ x: Double, _ y: Double, scale: Double = 1, angle: Double = 0, flip: Bool = false) -> Self {
        var copy = self
        copy.context.translateBy(x: x, y: y)
        copy.context.rotate(by: .degrees(angle))
        copy.context.scaleBy(x: flip ? -scale : scale, y: scale)
        return copy
    }

    func clipped(_ path: Path) -> Self {
        var copy = self
        copy.context.clip(to: path)
        return copy
    }

    func fill(_ path: Path, _ top: Int, _ bottom: Int? = nil, outline: Int? = nil, width: Double = 3, alpha: Double = 1) {
        let color = Color(rgb: top).opacity(alpha)
        if let bottom {
            let box = path.boundingRect
            let gradient = Gradient(colors: [color, Color(rgb: bottom).opacity(alpha)])
            context.fill(path, with: .linearGradient(gradient, startPoint: CGPoint(x: 0, y: box.minY), endPoint: CGPoint(x: 0, y: box.maxY)))
        } else {
            context.fill(path, with: .color(color))
        }
        if let outline { stroke(path, outline, width) }
    }

    func stroke(_ path: Path, _ color: Int, _ width: Double, alpha: Double = 1) {
        context.stroke(path, with: .color(Color(rgb: color).opacity(alpha)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
}

private func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) -> Path {
    Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry))
}

private extension Path {
    init(_ x: Double, _ y: Double) {
        self.init()
        move(to: CGPoint(x: x, y: y))
    }

    func line(_ x: Double, _ y: Double) -> Path {
        var path = self
        path.addLine(to: CGPoint(x: x, y: y))
        return path
    }

    func q(_ cx: Double, _ cy: Double, _ x: Double, _ y: Double) -> Path {
        var path = self
        path.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
        return path
    }

    func c(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ x: Double, _ y: Double) -> Path {
        var path = self
        path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a, y: b), control2: CGPoint(x: c, y: d))
        return path
    }

    var closed: Path {
        var path = self
        path.closeSubpath()
        return path
    }
}

// Proportions are local to the portrait, never part of the saved pet or its energy.
// Scale around the paws and jaw so different silhouettes still settle into the same nap.
private struct Silhouette {
    enum Face {
        case classic, wedge, jowls, toy, hound, shaggy, bear
        case catClassic, catOriental, catPixie, catFlat, catCob, catWild, catCurly
    }
    let face: Face
    let width: Double
    let height: Double
    let head: Double
    let eyes: Double
    let spacing: Double
    let tilt: Double
    let smile: Bool

    init(_ face: Face = .classic, _ width: Double = 1, _ height: Double = 1, _ head: Double = 1,
         _ eyes: Double = 1, _ spacing: Double = 34, _ tilt: Double = -4, smile: Bool = false) {
        self.face = face; self.width = width; self.height = height; self.head = head
        self.eyes = eyes; self.spacing = spacing; self.tilt = tilt; self.smile = smile
    }

    static func forPet(_ pet: Pet) -> Self {
        if pet.species == .cat {
            // Face, body width and height, head scale, eye scale and offset, resting tilt.
            switch pet.breed {
            case "Tabby": return Self(.catClassic, 0.96, 1, 1, 1.04, 34, -4)
            case "Siamese": return Self(.catOriental, 0.8, 1.18, 0.92, 1, 31, 4)
            case "Tuxedo": return Self(.catClassic, 0.98, 1.02, 1, 1.08, 34, 5)
            case "Maine Coon": return Self(.catWild, 1.16, 1.12, 1.06, 0.98, 35, -3)
            case "Persian": return Self(.catFlat, 1.14, 0.88, 1.08, 1.24, 38, -2)
            case "Bengal": return Self(.catWild, 0.92, 1.16, 0.95, 1.04, 33, -6)
            case "Ragdoll": return Self(.catClassic, 1.12, 1.04, 1.04, 1.14, 35, 6)
            case "British Shorthair": return Self(.catCob, 1.16, 0.94, 1.08, 1.2, 37, 2)
            case "Scottish Fold": return Self(.catCob, 1.04, 0.92, 1.04, 1.26, 36, -7)
            case "Russian Blue": return Self(.catClassic, 0.86, 1.12, 0.95, 1.04, 33, 3)
            case "Calico": return Self(.catClassic, 0.96, 0.98, 1, 1.08, 34, -5)
            case "Norwegian Forest": return Self(.catWild, 1.12, 1.1, 1.03, 1.02, 34, 4)
            case "Sphynx": return Self(.catPixie, 0.78, 1.12, 0.94, 1.24, 33, 6)
            case "Abyssinian": return Self(.catOriental, 0.82, 1.16, 0.93, 1.06, 32, -6)
            case "Devon Rex": return Self(.catPixie, 0.76, 1.06, 0.96, 1.26, 34, -8)
            case "Exotic Shorthair": return Self(.catFlat, 1.15, 0.86, 1.08, 1.26, 38, 3)
            case "American Shorthair": return Self(.catCob, 1.06, 1, 1.02, 1.1, 35, -3)
            case "Birman": return Self(.catClassic, 1.06, 1.02, 1.02, 1.14, 35, -5)
            case "Siberian": return Self(.catWild, 1.18, 1.06, 1.06, 1.04, 35, 2)
            case "Burmese": return Self(.catCob, 1.02, 0.98, 1, 1.18, 35, 4)
            case "Oriental Shorthair": return Self(.catOriental, 0.74, 1.22, 0.88, 0.96, 30, -5)
            case "Bombay": return Self(.catCob, 0.96, 1.04, 0.98, 1.22, 35, 0)
            case "Savannah": return Self(.catOriental, 0.84, 1.24, 0.89, 1, 31, 5)
            case "Egyptian Mau": return Self(.catWild, 0.88, 1.14, 0.94, 1.08, 32, -4)
            case "Munchkin": return Self(.catCob, 1.12, 0.72, 1.02, 1.18, 35, 7)
            case "Himalayan": return Self(.catFlat, 1.14, 0.88, 1.08, 1.24, 38, 4)
            case "Chartreux": return Self(.catCob, 1.12, 0.98, 1.05, 1.16, 36, -2, smile: true)
            case "Cornish Rex": return Self(.catOriental, 0.74, 1.18, 0.9, 1.14, 31, 8)
            case "Turkish Angora": return Self(.catOriental, 0.84, 1.12, 0.95, 1.1, 32, -6)
            case "Turkish Van": return Self(.catClassic, 1.04, 1.08, 1, 1.08, 34, 5)
            case "American Curl": return Self(.catClassic, 0.94, 1.04, 0.98, 1.12, 34, -7)
            case "Japanese Bobtail": return Self(.catClassic, 0.88, 1.08, 0.96, 1.12, 33, 6)
            case "Manx": return Self(.catCob, 1.1, 0.92, 1.03, 1.16, 36, -4)
            case "Tonkinese": return Self(.catClassic, 0.9, 1.08, 0.96, 1.08, 33, 4)
            case "Balinese": return Self(.catOriental, 0.82, 1.16, 0.92, 1.02, 31, -5)
            case "Somali": return Self(.catOriental, 0.88, 1.1, 0.96, 1.08, 32, 6)
            case "Snowshoe": return Self(.catClassic, 0.98, 1.04, 1, 1.12, 34, -3)
            case "Ocicat": return Self(.catWild, 0.94, 1.14, 0.95, 1.06, 33, 5)
            case "Selkirk Rex": return Self(.catCurly, 1.1, 0.94, 1.05, 1.18, 36, -5)
            case "Singapura": return Self(.catPixie, 0.74, 0.88, 0.92, 1.28, 33, 7)
            case "Nebelung": return Self(.catClassic, 0.92, 1.1, 0.98, 1.08, 33, -4)
            case "Ragamuffin": return Self(.catCob, 1.16, 0.96, 1.06, 1.2, 36, 5)
            case "Toyger": return Self(.catWild, 1.06, 1.04, 1.02, 1, 34, 0)
            case "Korat": return Self(.catClassic, 0.9, 1.06, 1, 1.18, 33, -5)
            case "Khao Manee": return Self(.catOriental, 0.87, 1.11, 0.95, 1.07, 32, 3)
            case "British Longhair": return Self(.catCob, 1.19, 0.88, 1.09, 1.15, 37, 1)
            case "LaPerm": return Self(.catCurly, 0.94, 1.08, 1.03, 1.08, 33, 6)
            case "Burmilla": return Self(.catClassic, 1.03, 0.96, 1.04, 1.18, 36, -4)
            case "Thai": return Self(.catClassic, 0.98, 1.09, 1.02, 1.12, 35, 4)
            case "Chausie": return Self(.catWild, 0.88, 1.24, 0.91, 1, 32, -6)
            default: return Self(.catClassic)
            }
        }
        // Face, body width and height, head scale, eye scale and offset, resting tilt.
        switch pet.breed {
        case "Corgi": return Self(.classic, 1.07, 0.88, 1.03)
        case "Labrador": return Self(.bear, 1.09, 1.14, 1, 0.96, 36, 5)
        case "Shiba": return Self(.wedge, 0.91, 0.98, 1, 0.91, 35, 0, smile: true)
        case "Golden Retriever": return Self(.classic, 1.06, 1.14, 1.04, 1.05, 35, 7)
        case "German Shepherd": return Self(.wedge, 1, 1.23, 0.95, 0.94, 31, 0)
        case "Husky": return Self(.wedge, 1.08, 1.1, 1.02, 1, 34, 3)
        case "Border Collie": return Self(.classic, 0.9, 1.18, 0.95, 1.05, 34, -9)
        case "Australian Shepherd": return Self(.classic, 1.04, 1.09, 1, 1, 33, 6)
        case "Poodle": return Self(.classic, 0.77, 1.25, 0.91, 1.06, 31, 6, smile: true)
        case "Dachshund": return Self(.hound, 1.12, 0.68, 0.89, 1.13, 30, -10)
        case "Beagle": return Self(.hound, 0.97, 0.99, 1, 1.13, 32, 8)
        case "French Bulldog": return Self(.jowls, 1.1, 0.87, 1, 1.13, 39, 3, smile: true)
        case "Pug": return Self(.jowls, 0.98, 0.82, 1.01, 1.28, 38, -7)
        case "Chihuahua": return Self(.toy, 0.68, 0.9, 0.93, 1.32, 35, 6, smile: true)
        case "Dalmatian": return Self(.hound, 0.9, 1.3, 0.92, 0.97, 33, -3)
        case "Cocker Spaniel": return Self(.hound, 0.94, 0.9, 0.96, 1.18, 33, 5)
        case "Pomeranian": return Self(.shaggy, 0.93, 0.85, 1.08, 1.08, 31, -5)
        case "Jack Russell": return Self(.wedge, 0.86, 0.93, 0.91, 1.13, 32, 10)
        case "Rottweiler": return Self(.bear, 1.22, 1.12, 1.07, 0.91, 36, 0)
        case "German Shorthaired Pointer": return Self(.hound, 0.83, 1.35, 0.89, 1, 32, 8, smile: true)
        case "Bulldog": return Self(.jowls, 1.28, 0.84, 1.12, 0.98, 40, 0, smile: true)
        case "Cane Corso": return Self(.jowls, 1.22, 1.22, 1.01, 0.89, 36, -3)
        case "Cavalier King Charles Spaniel": return Self(.toy, 0.88, 0.96, 1, 1.23, 34, -9, smile: true)
        case "Yorkshire Terrier": return Self(.shaggy, 0.75, 0.89, 0.97, 1.1, 31, 5)
        case "Doberman Pinscher": return Self(.wedge, 0.85, 1.36, 0.86, 0.95, 31, 1, smile: true)
        case "Miniature Schnauzer": return Self(.shaggy, 0.9, 1.05, 1, 0.96, 32, -6, smile: true)
        case "Boxer": return Self(.jowls, 1.1, 1.24, 0.95, 1.07, 37, 8)
        case "Bernese Mountain Dog": return Self(.shaggy, 1.22, 1.08, 1.05, 0.96, 35, 0)
        case "Shih Tzu": return Self(.shaggy, 0.88, 0.83, 1, 1.26, 34, -4, smile: true)
        case "Great Dane": return Self(.hound, 0.92, 1.46, 0.88, 0.94, 31, 4)
        case "Boston Terrier": return Self(.toy, 0.8, 1.06, 0.95, 1.26, 37, -5)
        case "Havanese": return Self(.shaggy, 0.86, 0.92, 0.96, 1.1, 32, 6)
        case "English Springer Spaniel": return Self(.hound, 0.95, 1.18, 0.94, 1.07, 32, -6)
        case "Miniature American Shepherd": return Self(.classic, 0.79, 0.94, 0.94, 1.15, 33, -5)
        case "Shetland Sheepdog": return Self(.wedge, 0.87, 1.04, 0.97, 1.08, 32, 4)
        case "Brittany": return Self(.classic, 0.92, 1.12, 0.94, 1.07, 34, -9, smile: true)
        case "Belgian Malinois": return Self(.wedge, 0.82, 1.31, 0.88, 0.9, 30, -4)
        case "Basset Hound": return Self(.hound, 1.17, 0.75, 1.03, 1.15, 33, 4, smile: true)
        case "English Cocker Spaniel": return Self(.classic, 0.87, 1, 0.96, 1.12, 33, -7, smile: true)
        case "Vizsla": return Self(.hound, 0.81, 1.29, 0.92, 1.03, 31, -7)
        case "Maltese": return Self(.shaggy, 0.8, 0.87, 0.94, 1.18, 32, 7, smile: true)
        case "Collie": return Self(.wedge, 0.94, 1.28, 0.94, 0.93, 30, 0, smile: true)
        case "Mastiff": return Self(.jowls, 1.32, 1.12, 1.09, 0.91, 37, 2, smile: true)
        case "Samoyed": return Self(.bear, 1.12, 1.05, 1.04, 1, 36, 1, smile: true)
        case "Whippet": return Self(.hound, 0.73, 1.31, 0.88, 1.05, 30, -6)
        case "Goldendoodle": return Self(.shaggy, 0.98, 1.11, 1.04, 1.04, 34, 6)
        case "Akita": return Self(.wedge, 1.11, 1.08, 1.05, 0.89, 36, -4)
        case "Newfoundland": return Self(.jowls, 1.23, 1.17, 1.06, 0.95, 39, -2)
        case "West Highland White Terrier": return Self(.shaggy, 0.91, 0.82, 1.09, 1.11, 35, -7)
        case "Australian Cattle Dog": return Self(.wedge, 1.02, 1.07, 0.99, 1.05, 34, 5)
        default: return Self()
        }
    }
}

private struct Portrait {
    let pet: Pet
    let mood: PipMood
    let time: Double
    private let form: Silhouette

    init(pet: Pet, mood: PipMood, time: Double) {
        self.pet = pet; self.mood = mood; self.time = time
        form = Silhouette.forPet(pet)
    }

    private let ink = 0x432A30
    private let milk = 0xFFFAE9
    private let shade = 0xF4C994
    private var fur: (light: Int, middle: Int, dark: Int) { pet.coat.fur }
    private var cat: Bool { pet.species == .cat }
    private var awake: Bool { mood == .happy }
    private var asleep: Bool { mood == .empty }

    private var shortSnout: Bool {
        switch pet.breed {
        case "Pug", "French Bulldog", "Persian", "Exotic Shorthair", "Himalayan",
             "Bulldog", "Boxer", "Boston Terrier", "Shih Tzu", "Mastiff", "Cane Corso": true
        default: false
        }
    }

    // The animation clock also drives the blink and ear twitch. At rest (time == 0)
    // the tired face has relaxed lids, never a frozen open mouth.
    private var yawn: Double {
        guard mood == .tired else { return 0 }
        let t = time.truncatingRemainder(dividingBy: 7.2)
        guard t < 1.5 else { return 0 }
        return pow(sin(.pi * t / 1.5), 2)
    }

    func companion(_ p: Paper) {
        moodMarks(p)
        let breath = sin(time * (awake ? 2.7 : 1.8))
        let lift = (awake ? 2.2 : 1.4) * breath
        let tilt = (awake ? form.tilt : asleep ? 4 : 9) + 2.4 * sin(time * 1.5)
        p.fill(oval(0, 236, 90, 14), 0x392239, alpha: 0.18)
        p.fill(oval(0, 236, 69, 10), 0x392239, alpha: 0.24)
        let tailAngle = (asleep ? 24 : 0) + (awake ? 14 : 4) * sin(time * (awake ? 6.4 : 2.8))
        let long = pet.breed == "Dachshund" || pet.breed == "Basset Hound"
        let offset = pet.breed == "Basset Hound" ? -10.0 : long ? -24 : 0
        tail(p.at(long ? 62 : min(49, 45 * form.width), 221, scale: long ? 0.76 : 1, angle: tailAngle))
        if long {
            p.fill(oval(25, 204, 66, 32), fur.middle, fur.dark, outline: ink)
            p.fill(oval(72, 231, 19, 10), pet.accentCoat.fur.light, fur.middle, outline: ink)
        }
        var body = p.at(offset, 237)
        body.context.scaleBy(x: form.width, y: asleep ? 1 : form.height)
        let torso = Path(-54, -3).c(-77, -16, -45, -86, -34, -95)
            .line(34, -95).c(45, -86, 77, -16, 54, -3).q(0, 4, -54, -3).closed
        body.fill(torso, fur.dark, fur.middle, outline: ink)
        let bib = pet.bibCoat.fur
        let pointedPaws = cat && pet.design == .mask && pet.breed != "Birman"
        let socks = pet.design == .socks || pet.design == .points || pointedPaws
        let feet = socks ? pet.accentCoat.fur : bib
        body.fill(oval(0, -30, 35, 29), bib.dark, bib.light)
        for flip in [false, true] {
            let side = body.at(0, 0, flip: flip)
            side.fill(oval(49, -7, 16, 10), feet.light, feet.dark, outline: ink, width: 2.5)
            side.fill(oval(30, -30, 17, 26), fur.dark, fur.middle)
            if socks {
                side.fill(Path(13, -22).q(28, -35, 47, -23).q(44, -3, 30, -4).q(17, -4, 13, -22), feet.light, feet.middle)
            }
            side.stroke(Path(41, -38).q(49, -26, 43, -14), ink, 2.4)
        }
        if pet.breed == "Dalmatian" || pet.breed == "Great Dane" {
            body.fill(oval(-32, -33, 7, 6), pet.accentCoat.fur.middle)
            body.fill(oval(44, -28, 5, 6), pet.accentCoat.fur.middle)
        } else if cat {
            let coatLayer = body.clipped(torso)
            if pet.breed == "Sphynx" {
                coatLayer.stroke(Path(-22, -62).q(0, -52, 22, -62), fur.dark, 2.2, alpha: 0.38)
                coatLayer.stroke(Path(-18, -51).q(0, -43, 18, -51), fur.dark, 1.8, alpha: 0.3)
            } else if pet.design == .spots || pet.design == .speckles {
                for (x, y, r) in [(-34.0, -48.0, 7.0), (-26, -28, 5.5), (36, -44, 6.5), (42, -24, 5.0)] {
                    coatLayer.fill(oval(x, y, r, r * 0.85), pet.accentCoat.fur.middle, alpha: 0.88)
                }
            } else if pet.design == .stripes {
                let w = pet.breed == "Toyger" ? 5.2 : 3.6
                for flip in [false, true] {
                    let side = coatLayer.at(0, 0, flip: flip)
                    side.stroke(Path(24, -52).q(38, -48, 50, -54), pet.accentCoat.fur.middle, w, alpha: 0.82)
                    side.stroke(Path(27, -36).q(41, -33, 55, -39), pet.accentCoat.fur.middle, w, alpha: 0.82)
                }
            }
        }
        let neck = 237 - (asleep ? 57 : 57 * form.height) - lift
        if pet.style.fluffy && !asleep {
            if cat {
                let solidMane = ["Persian", "Himalayan", "Turkish Angora", "Selkirk Rex", "Nebelung"].contains(pet.breed)
                let mane = solidMane ? fur : bib
                let ruff = Path(-50, -10).q(-54, 15, -28, 28).line(-26, 20).q(-13, 35, 0, 41)
                    .q(13, 35, 26, 20).line(28, 28).q(54, 15, 50, -10).closed
                p.at(offset, neck, scale: min(1.05, form.width)).fill(ruff, mane.dark, mane.light, outline: ink, width: 2)
            } else {
                let ruff = Path(-54,-13).q(-59,16,-32,29).line(-32,21).q(-18,37,0,42)
                    .q(18,37,32,21).line(32,29).q(59,16,54,-13).closed
                p.at(offset, neck, scale: min(1.05, form.width)).fill(ruff, bib.dark, bib.light, outline: ink, width: 2)
            }
        }
        scarf(p.at(offset, neck, scale: min(1.13, form.width)))
        let headY = (awake ? 120.0 : asleep ? 164 : 136) - lift - 5 * yawn
        let jaw = asleep ? headY : headY + 57 * (2 - form.height - form.head)
        head(p.at(offset, jaw, scale: form.head, angle: tilt))
        for flip in [false, true] {
            let paw = body.at(0, 0, flip: flip).at(asleep ? 40 : 30, -6)
            let mitten = Path(-20, 1).c(-20, -23, 18, -22, 19, 0).c(21, 12, 8, 10, 0, 10).q(-22, 12, -20, 1).closed
            paw.fill(mitten, feet.light, feet.middle, outline: ink, width: 2.8)
            paw.stroke(Path(-6, 9).q(-7, 5, -5, 2), ink, 1.8, alpha: 0.55)
            paw.stroke(Path(5, 9).q(4, 5, 6, 2), ink, 1.8, alpha: 0.55)
        }
    }

    private func tail(_ p: Paper) {
        let tip = pet.accentCoat.fur
        if cat {
            if pet.breed == "Manx" { return }
            if pet.breed == "Japanese Bobtail" {
                let pom = Path(2, -4).q(8, -28, 26, -24).q(45, -27, 42, -8)
                    .q(52, 8, 32, 13).q(16, 22, 2, -4).closed
                p.fill(pom, tip.light, fur.middle, outline: ink, width: 3)
                return
            }
            let sleek = ["Siamese", "Oriental Shorthair", "Sphynx", "Abyssinian", "Devon Rex", "Cornish Rex",
                         "Russian Blue", "Savannah", "Singapura", "Egyptian Mau", "Burmese", "Tonkinese",
                         "Bombay", "Ocicat"].contains(pet.breed)
            let plush = ["British Shorthair", "Exotic Shorthair", "Chartreux"].contains(pet.breed)
            let width = pet.style.fluffy ? 29.0 : sleek ? 13.0 : plush ? 23.0 : 18.0
            let curl = sleek
                ? Path(0, 0).c(66, 12, 34, -48, 60, -70)
                : Path(0, 0).c(77, 14, 27, -53, 55, -62)
            let bodyColor = pet.breed == "Turkish Van" ? pet.earCoat.fur.middle : fur.middle
            p.stroke(curl, ink, width + 6)
            p.stroke(curl, bodyColor, width)
            let ringed = pet.design == .stripes || pet.design == .speckles || pet.design == .spots || pet.breed == "Turkish Van"
            if ringed {
                let band = p.clipped(curl.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round)))
                let stripe = pet.breed == "Turkish Van" ? pet.earCoat.fur.dark : tip.middle
                band.stroke(Path(26, -12).q(44, -6, 62, -12), stripe, 6.5)
                band.stroke(Path(24, -31).q(44, -25, 62, -30), stripe, 7.5)
                band.stroke(Path(28, -48).q(46, -42, 64, -47), stripe, 6.5)
            }
            if pet.breed != "Sphynx" {
                let darkTip = ["Siamese", "Himalayan", "Birman", "Balinese", "Tonkinese", "Abyssinian",
                               "Somali", "Singapura", "Snowshoe", "Burmese", "Turkish Van", "Toyger",
                               "Oriental Shorthair"].contains(pet.breed)
                let endTip = sleek
                    ? Path(51, -56).q(55, -65, 60, -70)
                    : Path(46, -50).q(49, -59, 55, -62)
                p.stroke(endTip, darkTip ? tip.middle : tip.light, width)
            }
        } else if ["Pug", "Shiba", "Pomeranian", "Husky"].contains(pet.breed) {
            let curl = Path(0, 0).c(70, 7, 61, -67, 33, -56).c(11, -47, 29, -23, 38, -36)
            p.stroke(curl, ink, 26)
            p.stroke(curl, fur.middle, 20)
            p.stroke(Path(25, -49).c(17, -35, 32, -25, 38, -36), tip.light, 20)
        } else if form.face == .hound || form.height > 1.22 {
            let whip = Path(0, 0).q(41, 5, 56, -50)
            p.stroke(whip, ink, 17)
            p.stroke(whip, fur.middle, 11)
            p.stroke(Path(50, -33).line(56, -50), tip.light, 10)
        } else if form.face == .jowls || pet.breed == "Corgi" {
            p.fill(oval(16, -15, 19, 16), tip.light, fur.middle, outline: ink)
        } else {
            let plume = Path(0, 6).c(-9, -18, 30, -19, 26, -55).q(25, -68, 34, -62)
                .c(81, -30, 48, 14, 0, 6).closed
            p.fill(plume, fur.light, fur.middle)
            p.clipped(plume).fill(Path(17, -38).q(31, -43, 42, -33).line(42, -38)
                .q(49, -37, 61, -29).line(61, -70).line(17, -70).closed, tip.light, tip.middle)
            p.stroke(plume, ink, 3)
        }
    }

    func scarf(_ p: Paper) {
        p.fill(Path(-43, -18).q(0, -7, 43, -18).line(42, 0).q(36, 15, 5, 28)
            .q(0, 31, -5, 28).q(-36, 15, -42, 0).closed, 0xAE2B41, 0xFF6352, outline: ink)
        p.stroke(Path(-28, 8).q(-15, 18, 0, 23).q(18, 16, 28, 8), 0xFFAF79, 1.8)
        p.fill(oval(0, 13, 9, 9), 0xFFF596, 0xFFB32D, outline: ink, width: 2.3)
        p.fill(oval(-2, 10, 2.6, 2.1), milk)
    }

    private func ear(_ side: Paper, style: Pet.Breed, twitch: Double) {
        let color = pet.earCoat.fur
        let droops = style.ears == .floppy || style.ears == .long || style.ears == .curly
        let opening = (droops ? -5.0 : awake ? 0 : asleep ? 27 : 14) + twitch
        let upright = pet.breed == "Doberman Pinscher" || pet.breed == "German Shepherd" || pet.breed == "Belgian Malinois"
        let catFlare: Double = switch pet.breed {
        case "Devon Rex": 22
        case "Oriental Shorthair": 19
        case "Sphynx": 16
        case "Siamese", "Balinese", "Abyssinian", "Singapura": 10
        case "Cornish Rex": 6
        case "Savannah": -6
        default: 0
        }
        let angle = opening + (upright ? -13 : pet.breed == "Chihuahua" ? 16 : catFlare)
        let earX: Double = switch pet.breed {
        case "Persian", "Exotic Shorthair", "Himalayan": 53
        case "Devon Rex": 52
        case "Sphynx": 51
        default: 49
        }
        let earY: Double = switch pet.breed {
        case "Devon Rex": -26
        case "Persian", "Exotic Shorthair", "Himalayan": -27
        case "Sphynx": -28
        default: -32
        }
        var e = side.at(earX, earY, scale: style.size, angle: angle)
        if upright { e.context.scaleBy(x: 0.82, y: 1.13) }
        if pet.breed == "Basset Hound" { e.context.scaleBy(x: 0.94, y: asleep ? 0.95 : 1.15) }
        if pet.breed == "Oriental Shorthair" { e.context.scaleBy(x: 1.08, y: 1.04) }
        if pet.breed == "Savannah" { e.context.scaleBy(x: 0.88, y: 1.12) }
        if pet.breed == "Cornish Rex" { e.context.scaleBy(x: 0.94, y: 1.08) }
        let weight = 3.5 / style.size
        if pet.breed == "American Curl" {
            let curled = Path(-26, 2).c(-26, -28, -4, -56, 26, -54)
                .c(44, -52, 46, -28, 30, -24).q(36, -6, 17, 23).closed
            let inner = Path(-13, -4).c(-11, -24, 5, -42, 24, -40)
                .q(28, -28, 15, 9).closed
            e.fill(curled, color.light, color.middle, outline: ink, width: weight)
            e.fill(inner, 0xD96B58, 0xFFB48A, outline: color.dark, width: 2)
            e.fill(Path(2, 0).q(-4, -16, 5, -22).line(6, -15).q(12, -21, 17, -20)
                .q(12, -9, 12, 7), pet.bibCoat.fur.middle)
            e.stroke(Path(6, -52).q(32, -54, 34, -32).q(34, -24, 24, -24), color.dark, 2.6)
            return
        }
        switch style.ears {
        case .pointed, .tufted, .round:
            let ear: Path
            let inner: Path
            if style.ears == .round {
                ear = Path(-27, -2).c(-25, -69, 34, -84, 34, -31).q(34, 3, 14, 21).closed
                inner = Path(-15, -6).c(-10, -53, 26, -62, 24, -25).q(23, -8, 12, 8).closed
            } else {
                ear = Path(-30, -1).c(-26, -26, 13, -67, 25, -58)
                    .c(34, -50, 37, -2, 17, 25).closed
                inner = Path(-16, -8).c(-11, -21, 12, -51, 19, -46).q(27, -34, 15, 9).closed
            }
            if style.ears == .tufted {
                e.fill(Path(8, -49).q(24, -58, 25, -72).q(31, -65, 29, -59)
                    .line(36, -65).q(35, -51, 24, -40).closed, color.dark, outline: ink, width: 2.4)
            }
            e.fill(ear, color.light, color.middle, outline: ink, width: weight)
            e.fill(inner, 0xD96B58, 0xFFB48A, outline: color.dark, width: 2)
            if pet.breed == "Sphynx" {
                e.stroke(Path(-4, -10).q(6, -24, 15, -24), color.dark, 1.8, alpha: 0.45)
                e.stroke(Path(3, -3).q(10, -14, 17, -14), color.dark, 1.6, alpha: 0.35)
            } else {
                e.fill(Path(2, 0).q(-4, -16, 5, -22).line(6, -15).q(12, -21, 17, -20)
                    .q(12, -9, 12, 7), pet.bibCoat.fur.middle)
            }
        case .folded:
            // Folding over the brow (rather than behind it) keeps the tiny ears visible.
            let fold = Path(-21, -19).q(-5, -38, 21, -22).q(37, -12, 25, 16)
                .q(21, 24, 14, 15).q(0, -6, -21, -19).closed
            e.fill(fold, color.light, color.middle, outline: ink, width: weight)
            e.stroke(Path(-10, -20).q(6, -26, 18, -17), milk, 3, alpha: 0.32)
        case .floppy:
            e.fill(Path(-25, -13).c(9, -42, 62, 16, 42, 49).q(31, 69, 2, 36).closed,
                   color.middle, color.dark, outline: ink, width: weight)
        case .long:
            let lobe = Path(-24, -15).c(9, -45, 37, -8, 45, 27)
                .c(58, 92, 20, 108, 6, 74).q(-3, 50, -24, -15).closed
            e.fill(lobe, color.light, color.dark, outline: ink, width: weight)
            e.stroke(Path(26, 1).q(41, 28, 37, 56), milk, 3.5, alpha: 0.25)
        case .curly:
            let curls = Path(-26, -15).q(-13, -36, 10, -24).q(33, -29, 34, -6)
                .q(53, 1, 45, 20).q(59, 34, 48, 49).q(53, 68, 34, 72)
                .q(12, 89, -4, 66).closed
            e.fill(curls, color.light, color.dark, outline: ink, width: weight)
            e.stroke(Path(30, 13).q(38, 14, 37, 25).q(36, 31, 30, 28), milk, 3, alpha: 0.36)
            e.stroke(Path(39, 43).q(28, 37, 25, 49), color.dark, 3, alpha: 0.66)
        }
    }

    private var faceShape: Path {
        switch form.face {
        case .jowls:
            return Path(0,-60).c(-77,-62,-65,-41,-81,14).q(-93,57,-48,59)
                .q(0,74,48,59).q(93,57,81,14).c(65,-41,77,-62,0,-60).closed
        case .toy:
            return Path(0,-67).c(-80,-67,-96,30,-40,48).q(0,74,40,48).c(96,30,80,-67,0,-67).closed
        case .wedge:
            return Path(0,-62).q(-55,-62,-64,-11).line(-75,14).line(-65,12).q(-48,39,-24,52)
                .q(0,73,24,52).q(48,39,65,12).line(75,14).line(64,-11).q(55,-62,0,-62).closed
        case .hound:
            return Path(0,-62).c(-64,-62,-59,-21,-64,10).q(-70,44,-34,51)
                .q(0,81,34,51).q(70,44,64,10).c(59,-21,64,-62,0,-62).closed
        case .bear: return oval(0, 0, 79, 65)
        case .catOriental:
            return Path(0, -61).c(-42, -61, -60, -40, -66, -12)
                .c(-72, 12, -58, 38, -32, 52).q(0, 71, 32, 52)
                .c(58, 38, 72, 12, 66, -12).c(60, -40, 42, -61, 0, -61).closed
        case .catPixie:
            return Path(0, -60).c(-44, -60, -63, -41, -72, -10)
                .c(-78, 12, -66, 33, -42, 46).q(-22, 56, 0, 64).q(22, 56, 42, 46)
                .c(66, 33, 78, 12, 72, -10).c(63, -41, 44, -60, 0, -60).closed
        case .catFlat:
            if pet.style.fluffy {
                return Path(-16, -61).q(-6, -71, 8, -69).line(6, -63).q(18, -70, 30, -63)
                    .q(62, -57, 73, -22).q(84, -4, 90, 8).q(86, 17, 79, 20)
                    .q(88, 32, 75, 44).q(55, 68, 0, 66).q(-55, 68, -75, 44)
                    .q(-88, 32, -79, 20).q(-86, 17, -90, 8).q(-84, -4, -73, -22)
                    .q(-62, -57, -30, -63).q(-22, -65, -16, -61).closed
            }
            return Path(0, -60).c(-56, -60, -83, -34, -83, 12)
                .q(-83, 66, 0, 64).q(83, 66, 83, 12).c(83, -34, 56, -60, 0, -60).closed
        case .catCob where !pet.style.fluffy:
            return Path(0, -61).c(-48, -61, -74, -40, -79, 2)
                .c(-84, 34, -64, 64, 0, 65).c(64, 64, 84, 34, 79, 2)
                .c(74, -40, 48, -61, 0, -61).closed
        case .catWild where !pet.style.fluffy:
            return Path(0, -61).c(-40, -61, -61, -43, -69, -14)
                .c(-79, 14, -71, 44, -44, 55).q(-24, 67, 0, 66).q(24, 67, 44, 55)
                .c(71, 44, 79, 14, 69, -14).c(61, -43, 40, -61, 0, -61).closed
        case .catCurly:
            return Path(-18, -65).q(0, -79, 18, -65).q(42, -73, 52, -52)
                .q(75, -49, 73, -24).q(90, -10, 77, 10).q(90, 30, 70, 44)
                .q(56, 65, 28, 61).q(0, 74, -28, 61).q(-56, 65, -70, 44)
                .q(-90, 30, -77, 10).q(-90, -10, -73, -24).q(-75, -49, -52, -52)
                .q(-42, -73, -18, -65).closed
        default: break
        }
        if pet.style.fluffy {
            if pet.style.ears == .curly {
                return Path(-15, -70).q(1, -87, 19, -70).q(43, -76, 51, -54)
                    .q(73, -52, 70, -28).q(88, -15, 74, 3).q(88, 23, 68, 37)
                    .q(61, 58, 35, 57).q(0, 76, -35, 57).q(-61, 58, -68, 37)
                    .q(-88, 23, -74, 3).q(-88, -15, -70, -28).q(-73, -52, -51, -54)
                    .q(-43, -76, -15, -70).closed
            }
            return Path(-12, -60).q(-5, -68, 8, -68).line(5, -62).q(15, -67, 24, -64)
                .line(21, -59).q(56, -52, 66, -17).q(73, 1, 84, 6).line(76, 9)
                .q(79, 19, 86, 24).q(80, 31, 69, 32).line(76, 39).q(54, 64, 0, 66)
                .q(-54, 64, -76, 39).line(-69, 32).q(-80, 31, -86, 24).q(-79, 19, -76, 9)
                .line(-84, 6).q(-73, 1, -66, -17).q(-56, -54, -12, -60).closed
        }
        if shortSnout || (cat && pet.style.ears == .round) {
            return Path(0, -61).c(-51, -61, -77, -37, -77, 9)
                .q(-77, 64, 0, 64).q(77, 64, 77, 9).c(77, -37, 51, -61, 0, -61).closed
        }
        return Path(0, -61).c(-36, -61, -58, -45, -67, -16)
            .c(-84, 18, -80, 63, 0, 64).c(80, 63, 84, 18, 67, -16)
            .c(58, -45, 36, -61, 0, -61).closed
    }

    private func head(_ p: Paper) {
        let style = pet.style
        let twitch = pow(max(0, sin(time * 2.5)), 20) * 7
        if style.ears != .folded {
            for flip in [true, false] {
                ear(p.at(0, 0, flip: flip), style: style, twitch: flip ? twitch : 0)
            }
        }
        let face = faceShape
        p.fill(face, fur.light, fur.middle)
        let layer = p.clipped(face)
        markings(layer)
        let bib = pet.bibCoat.fur
        let chin = Path(-89, 11).c(-56, 35, -29, 29, -16, 14).q(0, -4, 16, 14)
            .c(29, 29, 56, 35, 89, 11).line(89, 70).line(-89, 70).closed
        layer.fill(chin, bib.light, bib.middle)
        layer.fill(Path(-85, 16).q(0, 99, 85, 16).line(85, 70).line(-85, 70), bib.dark, alpha: 0.48)
        layer.stroke(Path(-61, -20).c(-42, -66, 26, -68, 51, -34), milk, 3.1, alpha: 0.35)
        p.stroke(face, ink, 3.7)
        if cat { catDetails(p.clipped(face)) } else { dogDetails(p.clipped(face)) }
        if pet.breed == "Poodle" {
            let puff = Path(-54,-44).q(-64,-60,-46,-64).q(-40,-83,-20,-76)
                .q(-4,-94,13,-77).q(37,-86,43,-65).q(64,-61,55,-43)
                .q(47,-28,28,-34).q(18,-21,0,-31).q(-19,-20,-28,-33).q(-50,-29,-54,-44).closed
            p.fill(puff, fur.light, fur.middle, outline: ink, width: 3.2)
            p.stroke(Path(-32,-58).q(-34,-70,-21,-66).q(-13,-63,-19,-57), milk, 4, alpha: 0.75)
        }
        let blushX = form.face == .catOriental || form.face == .catPixie ? 44.0 : 51.0
        for flip in [true, false] {
            let side = p.at(0, 0, flip: flip)
            if style.ears == .folded { ear(side, style: style, twitch: flip ? twitch : 0) }
            if !cat && pet.breed != "Labrador" {
                let brows = pet.breed == "Bernese Mountain Dog" ? Pet.Coat.caramel.fur.middle
                    : pet.design == .points || pet.design == .socks ? pet.accentCoat.fur.light : bib.light
                side.at(34, -20, angle: awake ? 10 : 0).fill(oval(0, 0, 9, 4.8), brows)
            }
            side.fill(oval(blushX, 23, 12, 6.6), 0xFF8777, alpha: 0.93)
            side.stroke(Path(blushX - 4, 21).line(blushX - 6, 24), 0xFFD4B1, 1.9)
            side.stroke(Path(blushX + 2, 21).line(blushX, 24), 0xFFD4B1, 1.9)
            if cat {
                if pet.breed == "Sphynx" {
                    side.stroke(Path(56, 20).line(64, 18), ink, 1.8, alpha: 0.45)
                    side.stroke(Path(57, 25).line(64, 26), ink, 1.8, alpha: 0.45)
                } else if ["Devon Rex", "Cornish Rex", "Selkirk Rex"].contains(pet.breed) {
                    side.stroke(Path(58, 19).q(66, 11, 72, 17).q(78, 21, 83, 12), ink, 2.2)
                    side.stroke(Path(60, 25).q(67, 32, 73, 25).q(79, 22, 83, 29), ink, 2.2)
                } else if ["Maine Coon", "Norwegian Forest", "Siberian", "Toyger", "Savannah"].contains(pet.breed) {
                    side.stroke(Path(58, 19).line(88, 12), ink, 2.4)
                    side.stroke(Path(60, 25).line(86, 29), ink, 2.4)
                } else {
                    side.stroke(Path(60, 19).line(82, 13), ink, 2.4)
                    side.stroke(Path(62, 25).line(80, 28), ink, 2.4)
                }
            }
            let eyeY: Double = cat ? (form.face == .catFlat ? 8 : 5) : form.face == .toy ? 8 : 3
            eye(side.at(form.spacing, eyeY, scale: form.eyes), flipped: flip)
        }
        if pet.breed == "Miniature Schnauzer" || pet.breed == "Yorkshire Terrier" {
            for flip in [false, true] {
                let side = p.at(0, 0, flip: flip)
                let tuft = Path(0, 13).q(20, 6, 43, 35).line(34, 33).line(36, 44)
                    .line(23, 38).line(20, 48).q(3, 42, 0, 22).closed
                side.fill(tuft, bib.light, bib.middle, outline: bib.dark, width: 1.6)
            }
        }
        muzzle(p)
    }

    // Draw the pattern in the head's clipped coordinate space. Keep the muzzle,
    // expression and blush on top regardless of the chosen colors.
    private func markings(_ p: Paper) {
        let accent = pet.accentCoat.fur
        let bib = pet.bibCoat.fur
        switch pet.design {
        case .solid, .socks:
            break
        case .blaze:
            let blaze = Path(-25, 23).c(-2, 1, -12, -40, 0, -40).c(12, -40, 2, 1, 25, 23).closed
            p.fill(blaze, accent.light, accent.middle)
        case .mask:
            let mask = Path(0, -37).c(-14, -37, -17, -23, -38, -24)
                .c(-68, -26, -69, 10, -48, 25).q(0, 57, 48, 25)
                .c(69, 10, 68, -26, 38, -24).c(17, -23, 14, -37, 0, -37).closed
            p.fill(mask, accent.light, accent.middle)
        case .patch:
            p.fill(Path(8, -8).c(16, -43, 41, -48, 59, -35).q(87, -7, 67, 24)
                .c(44, 44, -3, 26, 8, -8).closed, accent.light, accent.middle)
        case .stripes:
            for i in -1...1 {
                let stripe = p.at(Double(i) * 18, -62, angle: Double(i) * 9)
                stripe.fill(oval(0, 0, 6, i == 0 ? 31 : 24), accent.middle, alpha: 0.88)
            }
            for flip in [true, false] {
                let edge = p.at(0, 0, flip: flip)
                edge.fill(oval(71, -9, 14, 4), accent.middle)
                edge.fill(oval(73, 3, 12, 3), accent.middle)
            }
        case .spots:
            for (x, y, r) in [(-50.0, -37.0, 13.0), (-22, -43, 6), (7, -55, 11), (28, -34, 5),
                              (59, -32, 16), (-63, -8, 8), (2, -15, 7), (69, 3, 11), (-69, 15, 6)] {
                p.fill(oval(x, y, r, r * 0.92), accent.middle)
            }
        case .points:
            for flip in [true, false] {
                let edge = p.at(0, 0, flip: flip)
                edge.fill(Path(9, 24).q(26, 15, 46, 11).q(68, 6, 82, -4)
                    .line(89, 39).line(9, 39).closed, accent.light, accent.middle)
                if cat { edge.fill(oval(32, -20, 10, 5), accent.light) }
            }
        case .tricolor:
            let cap = Path(-82, -80).line(82, -80).line(82, -1)
                .q(52, 4, 41, -10).q(16, -28, 0, 4).q(-16, -28, -41, -10).q(-52, 4, -82, -1).closed
            p.fill(cap, accent.light, accent.middle)
            p.fill(Path(-33, 25).q(-10, -1, 0, -44).q(10, -1, 33, 25).closed, bib.light)
        case .speckles:
            for flip in [true, false] {
                let edge = p.at(0, 0, flip: flip)
                edge.fill(Path(5, -63).q(15, -45, 7, -26).q(6, -52, -1, -63).closed, accent.middle)
                for (x, y, r) in [(25.0, -41.0, 7.0), (47, -32, 5), (59, -12, 6), (66, 6, 4)] {
                    let spot = edge.at(x, y, scale: r / 7, angle: x * 3)
                    spot.stroke(Path(4, -4).c(-7, -11, -11, 8, 3, 5), accent.middle, 4)
                    spot.fill(oval(6, 0, 2, 2), accent.dark)
                }
            }
        case .marbled:
            let splash = Path(-90, -76).line(-8, -76).q(1, -55, -15, -42)
                .c(-4, -25, -31, -30, -27, -16).q(-25, 5, -53, 6).q(-64, 21, -90, 14).closed
            p.fill(splash, accent.light, accent.middle)
            let second = pet.earCoat.fur
            p.fill(Path(22, -60).q(13, -39, 39, -27).q(57, -25, 51, -5)
                .q(52, 18, 87, 21).line(87, -61).closed, second.light, second.middle)
            p.fill(oval(8, -29, 8, 10), accent.middle)
            p.fill(oval(-47, -34, 8, 7), second.middle)
            p.fill(oval(-59, -21, 4, 4), second.middle)
            p.fill(oval(12, -10, 4, 4), accent.middle)
        }
    }

    private func iris(flipped: Bool) -> Int {
        switch pet.breed {
        case "Khao Manee", "Turkish Angora", "Turkish Van": return flipped ? 0x85DFFF : 0xFFBB55
        case "Husky", "Siamese", "Ragdoll", "Birman", "Himalayan", "Balinese", "Snowshoe": return 0x85DFFF
        case "Korat", "Burmilla", "LaPerm": return 0x9DE2A3
        case "Thai": return 0x85DFFF
        case "British Longhair", "Chausie": return 0xFFBB55
        case "Tonkinese": return 0x6BE4D8
        case "Bengal", "Russian Blue", "Norwegian Forest", "Egyptian Mau", "Oriental Shorthair",
             "Nebelung", "American Shorthair", "Singapura", "Sphynx", "Devon Rex": return 0x9DE2A3
        case "British Shorthair", "Bombay", "Chartreux", "Persian", "Exotic Shorthair": return 0xF0933B
        case "Maine Coon", "Calico", "Tabby", "Tuxedo", "Scottish Fold", "Siberian", "Burmese",
             "Savannah", "Abyssinian", "Somali", "Ocicat", "Toyger", "Cornish Rex",
             "American Curl", "Japanese Bobtail", "Manx", "Munchkin", "Selkirk Rex", "Ragamuffin": return 0xFFBB55
        default: return 0x704445
        }
    }

    private var almondEyes: Bool {
        switch pet.breed {
        case "Siamese", "Oriental Shorthair", "Balinese", "Abyssinian", "Somali",
             "Cornish Rex", "Russian Blue", "Egyptian Mau", "Bengal", "Savannah", "Tonkinese": true
        default: false
        }
    }

    private var eyeRings: Bool {
        switch pet.breed {
        case "Abyssinian", "Somali", "Egyptian Mau", "Singapura", "Bengal": true
        default: false
        }
    }

    private func eye(_ p: Paper, flipped: Bool) {
        let blink = time.truncatingRemainder(dividingBy: 4.6)
        if asleep || yawn > 0.05 || (blink > 3.9 && blink < 4.07) {
            let lid = Path(-11, 1).q(0, 11, 11, 0)
            p.stroke(lid, milk, 7, alpha: 0.35)
            p.stroke(lid, ink, 4.4)
            return
        }
        let base = almondEyes ? p.at(0, 0, angle: -8) : p
        let roundCat = cat && (form.face == .catFlat || form.face == .catCob || form.face == .catPixie || form.face == .catCurly)
        let eye = oval(0, 0, roundCat ? 11.2 : 10.4, roundCat ? 12.6 : 13.2)
        let layer = awake ? base : base.clipped(Path(-14, -3).q(0, 0, 14, -3).line(14, 15).line(-14, 15).closed)
        if eyeRings { layer.stroke(eye, pet.bibCoat.fur.light, 4.6, alpha: 0.62) }
        layer.stroke(eye, milk, 4, alpha: 0.28)
        layer.fill(eye, 0x251C29, iris(flipped: flipped), outline: ink, width: 1.8)
        layer.fill(oval(0, -1, 8, 9.5), 0x211926)
        let shine = layer.at(0, 0, flip: flipped)
        shine.fill(oval(-3.3, awake ? -5.3 : 3.2, 3.6, 3.6), 0xFFFFFF)
        shine.fill(oval(4.5, 5, 1.8, 1.8), milk)
        if almondEyes && awake {
            base.stroke(Path(8, -5).q(12, -8, 14, -9), ink, 2.2)
        }
        if !awake { base.stroke(Path(-11, -3).q(0, 0, 11, -3), ink, 3.8) }
    }

    private func catDetails(_ p: Paper) {
        let accent = pet.accentCoat.fur
        let bib = pet.bibCoat.fur
        switch pet.breed {
        case "Sphynx":
            p.stroke(Path(-22, -41).q(0, -47, 22, -41), fur.dark, 2.2, alpha: 0.46)
            p.stroke(Path(-17, -33).q(0, -39, 17, -33), fur.dark, 2, alpha: 0.42)
            p.stroke(Path(-11, -25).q(0, -30, 11, -25), fur.dark, 1.8, alpha: 0.36)
        case "Bombay":
            p.stroke(Path(-46, -33).c(-24, -58, 22, -59, 44, -36), milk, 5, alpha: 0.22)
            p.stroke(Path(-56, -8).q(-50, -24, -36, -34), milk, 3, alpha: 0.16)
        case "Savannah":
            for flip in [false, true] {
                let side = p.at(0, 0, flip: flip)
                side.stroke(Path(21, 10).q(14, 17, 11, 27), accent.dark, 3.2, alpha: 0.8)
                side.stroke(Path(27, -23).q(19, -36, 13, -50), accent.middle, 3, alpha: 0.72)
            }
        case "Egyptian Mau":
            if pet.design != .solid {
                p.stroke(Path(-17, -33).line(-10, -45).line(0, -36).line(10, -45).line(17, -33), accent.dark, 2.8, alpha: 0.85)
                for flip in [false, true] {
                    let side = p.at(0, 0, flip: flip)
                    side.stroke(Path(45, 7).q(55, 11, 64, 9), accent.dark, 2.4, alpha: 0.78)
                    side.stroke(Path(47, 14).q(56, 19, 64, 18), accent.dark, 2, alpha: 0.65)
                }
            }
        case "Toyger":
            if pet.design != .solid {
                for x in [-26.0, -9, 9, 26] {
                    p.stroke(Path(x, -62).q(x * 0.78, -42, x * 0.65, -24), accent.dark, 4.4, alpha: 0.9)
                }
                for flip in [false, true] {
                    let side = p.at(0, 0, flip: flip)
                    side.stroke(Path(52, -22).q(66, -18, 76, -24), accent.dark, 4, alpha: 0.88)
                    side.stroke(Path(53, -8).q(67, -6, 77, -10), accent.dark, 3.8, alpha: 0.85)
                    side.stroke(Path(51, 6).q(65, 8, 74, 5), accent.dark, 3.4, alpha: 0.8)
                }
            }
        case "Tabby", "American Shorthair", "Bengal", "Siberian":
            if pet.design != .solid {
                p.stroke(Path(-16, -32).line(-9, -43).line(0, -35).line(9, -43).line(16, -32), accent.dark, 2.6, alpha: 0.78)
            }
        case "Abyssinian", "Somali":
            p.stroke(Path(-13, -34).line(-7, -43).line(0, -37).line(7, -43).line(13, -34), accent.middle, 2.2, alpha: 0.55)
        case "Selkirk Rex":
            p.stroke(Path(-34, -44).q(-25, -55, -15, -45).q(-6, -54, 4, -44), milk, 3.2, alpha: 0.52)
            p.stroke(Path(14, -46).q(24, -55, 34, -44), milk, 3, alpha: 0.45)
            for flip in [false, true] {
                let side = p.at(0, 0, flip: flip)
                side.stroke(Path(56, -10).q(66, -15, 65, -4).q(64, 3, 56, 1), fur.dark, 2.4, alpha: 0.36)
            }
        default: break
        }
        if form.face == .catFlat {
            p.stroke(Path(-20, -12).q(0, -18, 20, -12), fur.dark, 2.4, alpha: 0.32)
            for flip in [false, true] {
                let side = p.at(0, 0, flip: flip)
                side.fill(oval(15, 24, 16, 12), bib.light, bib.middle)
                side.stroke(Path(27, 17).q(32, 26, 20, 34), fur.dark, 1.8, alpha: 0.32)
            }
        } else if pet.breed == "Maine Coon" || pet.breed == "Toyger" || pet.breed == "Siberian" {
            for flip in [false, true] {
                let side = p.at(0, 0, flip: flip)
                side.fill(oval(16, 26, 17, 12), bib.light, bib.middle)
                for (x, y) in [(14.0, 22.0), (21, 25), (17, 29)] {
                    side.fill(oval(x, y, 1.5, 1.5), ink, alpha: 0.45)
                }
            }
        }
    }

    private func dogDetails(_ p: Paper) {
        let bib = pet.bibCoat.fur
        switch form.face {
        case .jowls:
            // Flat noses sit on two rounded flews. Keep the smile and yawns in front.
            let mask = pet.design == .mask ? pet.accentCoat.fur : bib
            for flip in [false, true] {
                let side = p.at(0, 0, flip: flip)
                let jowl = Path(-2, 8).q(26, 3, 34, 24).c(43, 51, 14, 53, -2, 32).closed
                side.fill(jowl, mask.light, mask.middle)
                side.stroke(Path(21, 12).c(42, 18, 42, 51, 17, 44), ink, 2.4, alpha: 0.6)
                side.fill(oval(20, 23, 1.8, 1.8), mask.dark)
                side.fill(oval(25, 28, 1.5, 1.5), mask.dark)
            }
            if pet.breed == "Bulldog" || pet.breed == "Pug" || pet.breed == "Mastiff" {
                p.stroke(Path(-23,-31).q(0,-43,23,-31), ink, 3, alpha: 0.34)
                p.stroke(Path(-13,-23).q(0,-31,13,-23), ink, 2.6, alpha: 0.28)
            }
        case .hound, .bear:
            let muzzle = Path(-31, 32).q(-22, 5, 0, 9).q(22, 5, 31, 32)
                .q(37, 51, 0, 57).q(-37, 51, -31, 32).closed
            p.fill(muzzle, bib.light, bib.middle)
            for flip in [false, true] {
                let side = p.at(0, 0, flip: flip)
                for (x,y) in [(16.0,23.0),(24,26),(20,30)] {
                    side.fill(oval(x, y, 1.8, 1.8), ink, alpha: 0.5)
                }
            }
        case .shaggy:
            let fringe = Path(-51,-42).q(0,-87,51,-42).q(37,-34,24,-37)
                .line(31,-29).q(9,-29,1,-38).q(-5,-28,-23,-24).line(-18,-35).q(-34,-29,-51,-42)
            p.fill(fringe, fur.light, fur.middle)
            p.stroke(fringe, fur.dark, 2.2, alpha: 0.52)
            if pet.breed == "Miniature Schnauzer" {
                for flip in [false, true] {
                    p.at(0, 0, flip: flip).fill(Path(13,-11).q(30,-36,58,-16).line(46,-16)
                        .line(53,-10).q(32,-16,13,-11), bib.light, bib.middle)
                }
            }
        default: break
        }
    }

    private var catNose: (top: Int, bottom: Int) {
        switch pet.breed {
        case "Bombay", "Siamese", "Burmese", "Oriental Shorthair", "Savannah", "Toyger",
             "Tonkinese", "Balinese", "Himalayan", "Chartreux", "Russian Blue",
             "British Shorthair", "Nebelung", "Snowshoe": (0x5D4A52, 0x322530)
        case "Abyssinian", "Somali", "Bengal", "Ocicat", "Maine Coon", "Siberian",
             "Manx", "American Shorthair", "Egyptian Mau": (0xCC6B58, 0x8F3C3C)
        default: (0xFF977E, 0xB14C55)
        }
    }

    private func muzzle(_ p: Paper) {
        let size = cat ? 0.72 : form.face == .jowls ? 1.49 : form.face == .bear ? 1.35 : form.face == .toy ? 0.75 : 1.0
        let nose = p.at(0, shortSnout ? 12 : 15, scale: size)
        let snout = Path(-10, -1).c(-10, -8, 10, -8, 10, -1).q(10, 4, 0, 8).q(-10, 4, -10, -1).closed
        nose.stroke(snout, milk, 4.5, alpha: 0.38)
        let noseColor = cat ? catNose : (top: 0x543F43, bottom: 0x251B27)
        nose.fill(snout, noseColor.top, noseColor.bottom, outline: ink, width: 2)
        nose.fill(oval(-3, -2.4, 3.4, 1.4), milk, alpha: 0.72)
        if awake && !cat && !form.smile {
            p.fill(Path(-12, 31).q(-10, 50, 0, 50).q(11, 50, 12, 31).line(0, 25).closed, 0x972F40, 0x661A30, outline: ink, width: 2.4)
            p.fill(Path(-8, 40).q(0, 35, 8, 40).c(11, 55, -11, 55, -8, 40).closed, 0xFF8A89, 0xFA6475, outline: ink, width: 2.1)
            p.stroke(Path(0, 39).line(0, 43), 0xBD3855, 1.7)
        }
        let mouth = p.at(0, 26, scale: cat ? 0.82 : asleep ? 0.7 : 1)
        mouth.stroke(Path(0, shortSnout ? -10 : -7).line(0, 0), ink, 3.2)
        if yawn > 0.05 {
            let opening = oval(0, yawn * 13, 6 + yawn * 4, yawn * 13)
            mouth.fill(opening, 0x63253A, 0x9D3A50, outline: ink, width: 2.5)
            mouth.clipped(opening).fill(oval(0, yawn * 26, 9, yawn * 8), 0xFF9A89, 0xFF6570)
        }
        let smile = cat && form.smile
            ? Path(-20, -1).q(-11, 13, 0, 0).q(11, 13, 20, -1)
            : Path(-18, 2).q(-11, 12, 0, 0).q(11, 12, 18, 2)
        mouth.stroke(smile, milk, 5.5, alpha: 0.32)
        mouth.stroke(smile, ink, 3.2)
    }
}

// The scene is 280 units tall; the hills extend beyond the illustration for wide views.
private extension Portrait {
    func landscape(_ p: Paper) {
        let sky = awake ? 0x7CD4F2 : asleep ? 0x363466 : 0xA08CDB
        let horizon = awake ? 0xFFF4CD : asleep ? 0xE397AE : 0xFFD293
        let field = awake ? 0xCDED78 : asleep ? 0x728F97 : 0xEEBA6D
        let grass = awake ? 0x58BB80 : asleep ? 0x214C65 : 0x579D82
        let tree = awake ? 0x33987D : asleep ? 0x2F4869 : 0x596882
        p.fill(Path(-2000, -2000).line(2000, -2000).line(2000, 2000).line(-2000, 2000).closed, sky)
        p.fill(Path(-2000, 0).line(2000, 0).line(2000, 160).line(-2000, 160).closed, sky, horizon)
        skyDetails(p)

        p.fill(Path(-2000, 95).line(-360, 95).q(-290, 40, -195, 106).q(-120, 71, -15, 137)
            .q(87, 67, 144, 105).q(245, 34, 355, 93).line(2000, 93).line(2000, 170).line(-2000, 170),
               awake ? 0x79C6BC : asleep ? 0x615981 : 0xBF7C91, horizon)
        p.fill(Path(-2000, 128).line(-360, 128).q(-238, 70, -75, 141).q(38, 170, 147, 127)
            .q(275, 60, 390, 128).line(2000, 128).line(2000, 180).line(-2000, 180),
               awake ? 0x60B695 : asleep ? 0x494A78 : 0x906486, field)
        for flip in [true, false] {
            let side = p.at(0, 0, flip: flip)
            for i in 0..<18 {
                let x = Double(i) * 19 + 92
                let h = 15 + 13 * sin(x)
                side.fill(oval(x, 152, 15, 13 + h), tree, grass)
            }
            for x in [166.0, 184, 225, 251, 288] {
                let t = side.at(x, 153, scale: 1 + 0.3 * sin(x))
                t.fill(oval(0, -30, 12, 31), tree, grass)
                t.stroke(Path(0, -37).line(0, 1), tree, 3)
                t.stroke(Path(6, -29).line(0, -23).line(-6, -31), tree, 2)
            }
        }
        cottage(p.at(-130, 131))
        p.fill(Path(-2000, 270).line(-2000, 146).line(-340, 146).q(-197, 121, -57, 153)
            .q(58, 174, 133, 146).q(235, 113, 350, 146).line(2000, 146).line(2000, 270),
               field, grass)
        p.fill(Path(-2000, 183).line(-360, 183).q(-258, 136, -108, 167).q(0, 190, 100, 163)
            .q(239, 131, 360, 183).line(2000, 183).line(2000, 290).line(-2000, 290), grass, tree)
        p.fill(Path(-2000, 214).line(-340, 214).c(-197, 187, -110, 178, 0, 178)
            .q(130, 182, 340, 214).line(2000, 214).line(2000, 286).line(-2000, 286), field, grass)
        p.fill(Path(-2000, 285).line(2000, 285).line(2000, 2000).line(-2000, 2000), grass)
        flowers(p, leaf: tree)
    }

    var star: Path {
        Path(0, -9).q(1, -1, 7, 0).q(1, 1, 0, 9).q(-1, 1, -7, 0).q(-1, -1, 0, -9)
    }

    func skyDetails(_ p: Paper) {
        let sun = p.at(124, 49)
        sun.fill(oval(0, 0, 47, 47), 0xFFF2AA, alpha: 0.12)
        sun.fill(oval(0, 0, 37, 37), 0xFFF2AA, alpha: 0.25)
        if asleep {
            sun.fill(Path(-2, -24).c(-17, 5, 6, 18, 22, 8).c(12, 34, -26, 28, -25, -2).q(-22, -21, -2, -24), milk)
            for i in 0..<50 {
                let x = Double(i) * 14 - 350
                let y = 55 + 48 * sin(x * 3)
                p.at(x, y, scale: 0.29 + 0.15 * sin(x)).fill(star, milk)
            }
        } else {
            sun.fill(oval(0, 0, 26, 26), 0xFFFFDB, 0xFFE58D)
        }
        let cloud = Path(-52, 0).c(-53, -7, -42, -12, -32, -11).q(-32, -27, -14, -23)
            .c(-5, -43, 29, -38, 28, -13).q(43, -18, 46, -6).q(57, -6, 55, 0).q(9, 6, -52, 0)
        for (x, y, scale) in [(-143.0, 65.0, 0.86), (-186, 79, 0.32), (163, 81, 0.64), (242, 48, 0.74), (-303, 52, 1.1)] {
            p.at(x, y, scale: scale).fill(cloud, milk, alpha: asleep ? 0.16 : 0.8)
        }
        if !asleep {
            for (x, y) in [(-109.0, 33.0), (-93, 24), (-135, 19)] {
                p.stroke(Path(x - 5, y - 2).q(x, y - 2, x, y + 2).q(x, y - 2, x + 5, y - 2), 0x44466C, 1.65, alpha: 0.64)
            }
        }
    }

    func moodMarks(_ p: Paper) {
        if awake {
            for (x, y, s) in [(-90.0, 84.0, 0.9), (95, 106, 1.15), (103, 91, 0.58)] {
                p.at(x, y, scale: s + 0.2 * sin(time * 3 + x)).fill(star, 0xFFFECD)
            }
        } else {
            for i in 0..<(asleep ? 3 : 1) {
                let t = Double(i)
                let z = p.at((asleep ? 49 : 26) + t * 13, (asleep ? 72 : 47) - t * 19 + 3 * sin(time * 2 + t), scale: 0.7 + t * 0.16, angle: -14)
                z.stroke(Path(-5, -6).line(5, -6).line(-5, 6).line(5, 6), asleep ? 0xFFF9E5 : 0x524369, 3.6)
            }
        }
    }

    func cottage(_ p: Paper) {
        p.fill(Path(-18, 8).line(-18, -11).line(-5, -24).line(19, -10).line(19, 8), 0xD88258)
        p.fill(Path(-3, 8).line(-3, -10).line(9, -23).line(20, -10).line(20, 8), milk, shade)
        p.stroke(Path(-12, -24).line(-12, -16), 0xA96352, 4)
        p.fill(Path(-23, -10).line(-11, -23).line(9, -23).line(-3, -10), 0xFF9974, 0xD7524E)
        p.stroke(Path(-5, -10).line(9, -24).line(22, -10), 0xAF4842, 3.2)
        p.fill(oval(9, -10, 3, 3), 0xFFF59F, outline: 0xAF4842, width: 1.5)
        p.stroke(Path(9, 0).line(9, 8), 0x8B5044, 7)
        for x in [-13.0, -7.0] { p.stroke(Path(x, -4).line(x, -2), 0xFFF59F, 3) }
    }

    func flowers(_ p: Paper, leaf: Int) {
        for flip in [true, false] {
            let side = p.at(0, 0, flip: flip)
            for i in 0..<34 {
                let x = 70 + Double(i) * 8
                let y = 196 + 46 * cos(x * (flip ? 0.33 : 0.63))
                side.fill(oval(x, y, 3, 1.6), i.isMultiple(of: 3) ? milk : 0xFFFF95, alpha: 0.74)
            }
            for (x, y) in [(12.0, 262.0), (65, 252), (98, 254), (122, 220), (172, 180), (245, 216), (220, 261)] {
                let tuft = side.at(x, y)
                tuft.stroke(Path(-3, -3).line(0, 0).line(3, -5), leaf, 2.7, alpha: 0.6)
                tuft.stroke(Path(8, -2).line(9, -3), leaf, 2.7, alpha: 0.6)
            }
            let spray = side.at(flip ? -4 : 7, flip ? -3 : -7)
            for i in 0..<13 {
                let x = Double(i) * 24 + 133
                let y = 286 + 23 * sin(x)
                spray.fill(oval(x, y, 24, 28), leaf, 0x245B57)
            }
            for (x, y, size) in [(86.0, 264.0, 0.74), (127, 239, 0.8), (160, 215, 1.0), (207, 220, 0.67), (263, 205, 0.93), (292, 251, 1.3)] {
                let swing = 18 * sin(x * (flip ? 0.24 : 0.14))
                let stem = spray.at(x, y + size * 25, scale: size, angle: swing)
                stem.stroke(Path(0, 0).q(3, -14, 0, -25), leaf, 3)
                stem.fill(Path(0, -3).q(-15, -3, -16, -16).q(0, -15, 0, -3), leaf)
                stem.fill(Path(0, -7).q(15, -7, 16, -20).q(0, -19, 0, -7), leaf)
                let flower = stem.at(0, -25)
                let pink = (x == 127 || x == 207) != flip
                for n in 0..<5 {
                    flower.at(0, 0, angle: Double(n) * 72).fill(oval(0, -6, 4.1, 5.3), pink ? 0xFF8C86 : milk)
                }
                flower.fill(oval(0, 0, 4.6, 4.6), 0xFFDA45, 0xFF9E31)
            }
        }
    }
}
