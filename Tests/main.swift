import Foundation

precondition(Pet.starterNames.count == 50 && Set(Pet.starterNames).count == 50)
for name in Pet.starterNames {
    var pet = Pet(name: name)
    for species in [Pet.Species.dog, .cat, .cat, .dog] {
        let choice = pet.randomBreed(for: species)!
        precondition(choice.species == species && choice.name != pet.breed)
        pet.choose(choice)
        precondition(pet.name == name)
    }
}
let original = Data(#"{"name":"Bean","species":"dog","breed":"Corgi","coat":"caramel"}"#.utf8)
var avatar = try JSONDecoder().decode(Pet.self, from: original)
precondition(avatar == Pet(name: "Bean") && avatar.design == .blaze && avatar.earCoat == .caramel)
precondition(Pet.breeds(for: .cat).count == 50 && Pet.breeds(for: .dog).count == 50)
precondition(Pet.breeds(for: .dog, matching: "  fRENchie ").map(\.name) == ["French Bulldog"])
precondition(Pet.breeds(for: .cat, matching: "Frenchie").isEmpty)
precondition(Pet.breeds(for: .cat, matching: "forest").map(\.name).contains("Norwegian Forest"))
precondition(Set(Pet.catalog.map(\.name)).count == Pet.catalog.count)
for breed in Pet.catalog {
    avatar.choose(breed)
    precondition(avatar.style.id == breed.id && avatar.design == breed.pattern && avatar.coat == breed.coat)
    precondition(avatar.ears == nil && avatar.bib == nil && avatar.markings == nil)
    avatar.ears = .black
    avatar.bib = .silver
    avatar.markings = .chocolate
    avatar.pattern = .patch
    avatar.coat = .snow
    let encoded = try JSONEncoder().encode(avatar)
    let decoded = try JSONDecoder().decode(Pet.self, from: encoded)
    precondition(decoded == avatar)
    avatar.randomize(detailed: true)
    precondition(avatar.name == "Bean" && avatar.species == breed.species && avatar.breed != breed.name)
}
precondition(PipMood(energy: 100) == .happy && PipMood(energy: 60) == .happy)
precondition(PipMood(energy: 59) == .tired && PipMood(energy: 25) == .tired)
precondition(PipMood(energy: 24) == .empty && PipMood(energy: 0) == .empty)
print("PASS: original pet, search, color zones, randomize, mood transitions and persistence")

for breed in Pet.catalog {
    var natural = Pet(name: "Bean")
    natural.choose(breed)
    var shuffled = natural
    shuffled.randomize(detailed: false)
    precondition(shuffled.breed != natural.breed && shuffled.species == natural.species && shuffled.name == natural.name)
    precondition(shuffled == shuffled.colored(shuffled.coat))
    for base in Pet.Coat.allCases {
        let preset = natural.colored(base)
        precondition(preset.name == natural.name && preset.breed == breed.name && preset.design == breed.pattern)
        let swatch = Pet().colored(base)
        precondition(preset.coat == base && preset.earCoat == swatch.earCoat && preset.bibCoat == swatch.bibCoat)
        var reset = preset
        reset.choose(reset.style)
        precondition(reset == natural)
        precondition(preset.matchesColors(of: preset.colored(base)))
        var edited = preset
        edited.pattern = .patch
        edited.ears = .black
        edited.bib = .charcoal
        edited.markings = .cream
        var expected = natural
        expected.pattern = .patch
        precondition(edited.colored(base) == expected.colored(base))
    }
}
print("PASS: \(Pet.catalog.count) breeds × 12 presets, natural colors and custom pattern preservation")


let app = UUID(), group = UUID()
let reset = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 3))!
let late = reset.addingTimeInterval(-1)
let midnight = reset.addingTimeInterval(-3 * 3600)
var ledger = Pasture()
ledger.record(group: group, minutes: 30, at: midnight.addingTimeInterval(-60))
ledger.record(app: app, minutes: 5, at: midnight)
ledger.record(group: group, minutes: 12, at: midnight) // out-of-order callback
let originalDay = ledger.today(at: midnight)
precondition(originalDay.total == 30 && originalDay.minutes(for: app) == 5)
precondition(ledger.buy(minutes: 5, rate: 3, for: app, group: group, at: midnight))
let beforeReset = ledger.today(at: late)
precondition(beforeReset.total == 30 && beforeReset.energy == 85 && beforeReset.extra == [group: 5, app: 5])
let reloaded = try JSONDecoder().decode(Pasture.self, from: JSONEncoder().encode(ledger))
precondition(reloaded.today(at: late).extra == beforeReset.extra)
precondition(ledger.week(at: reset).dropLast().last?.total == 30)
let afterReset = ledger.today(at: reset)
precondition(afterReset.energy == 100 && afterReset.extra.isEmpty && afterReset.total == 0)
ledger.refundPurchase(since: originalDay)
precondition(ledger.today(at: late).energy == 100 && ledger.today(at: late).extra.isEmpty)
precondition(!ledger.buy(minutes: 10, rate: 0, for: app, at: late))
precondition(!ledger.buy(minutes: 20, rate: 10, for: app, at: late))
precondition(ledger.buy(minutes: 1, rate: 3, for: app, at: late))
precondition(ledger.today(at: late).energy == 97)
print("PASS: one energy charge for both limits, rollback, persistence and 03:00 reset")

let pass = EmergencyBreak(start: midnight)
precondition(pass.active(at: midnight.addingTimeInterval(599)))
precondition(!pass.active(at: midnight.addingTimeInterval(600)))
ledger.emergency = pass
ledger.session = Session(end: midnight.addingTimeInterval(900), minutes: 15)
// Upgrading with an active session preserves its timer and drops the former reward balance.
var oldSave = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ledger)) as! [String: Any]
oldSave["hay"] = 7
ledger = try JSONDecoder().decode(Pasture.self, from: JSONSerialization.data(withJSONObject: oldSave))
let saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ledger)) as! [String: Any]
precondition(saved["hay"] == nil)
ledger.settle(at: midnight)
precondition(ledger.session != nil && ledger.today(at: midnight).focus == 0)
ledger.settle(at: late)
ledger.settle(at: late)
precondition(ledger.emergency == nil && ledger.session == nil)
precondition(ledger.today(at: late).focus == 15 && ledger.today(at: late).energy == 97)
precondition(withinSchedule(late, start: 22 * 60, end: 7 * 60))
precondition(!withinSchedule(late, start: 8 * 60, end: 14 * 60))
print("PASS: Quiet Pass expiry, Focus timer migration and history and quiet hours")

var stockholm = Calendar(identifier: .gregorian)
stockholm.timeZone = TimeZone(identifier: "Europe/Stockholm")!
for (month, day) in [(3, 29), (10, 25)] {
    let boundary = stockholm.date(from: DateComponents(year: 2026, month: month, day: day, hour: 3))!
    let label = stockholm.startOfDay(for: boundary)
    precondition(AllowanceDay.key(at: boundary.addingTimeInterval(-1), calendar: stockholm) < label)
    precondition(AllowanceDay.key(at: boundary, calendar: stockholm) == label)
}
print("PASS: local 03:00 on both daylight saving transitions")
