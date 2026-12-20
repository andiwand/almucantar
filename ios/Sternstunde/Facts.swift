import Foundation

/// The facts that the app calculates for a star. The rules are the ones of `star_facts` in
/// `scripts/stars/build_stars.py`, and `assets/stars/facts-cases.json` tests them on each platform.
enum StarFacts {
    /// The absolute magnitude of the sun.
    private static let sunMagnitude = 4.83
    private static let lightYearsPerParsec = 3.26156

    /// The distance, when the light of today left the star, and its true brightness. `ly` is 0 if the distance is not
    /// known well.
    static func of(ly: Double, mag: Double, year: Int) -> [Fact] {
        guard ly > 0 else { return [Fact("Distance", "not measured well")] }
        let distance = ly < 100 ? String(format: "%.1f", ly) : "about " + grouped(ly, places: 0)
        var facts = [Fact("Distance", distance + " light years")]
        let left = Double(year) - ly
        if ly < 30 {
            facts.append(Fact("Its light left", "in \(Int((left + 0.5).rounded(.down)))"))
        } else if ly <= 1000 {
            let step = ly < 300 ? 10.0 : 50.0
            facts.append(Fact("Its light left", "around \(Int((left / step + 0.5).rounded(.down) * step))"))
        }
        let absolute = mag - 5 * log10(ly / lightYearsPerParsec / 10)
        let power = pow(10, (sunMagnitude - absolute) / 2.5)
        let brightness =
            power >= 1.5
            ? "about \(significant(power, power >= 1000 ? 1 : 2)) times the Sun"
            : power >= 0.67 ? "about the same as the Sun" : "about \(significant(power * 100, 1))% of the Sun"
        facts.append(Fact("True brightness", brightness))
        return facts
    }

    /// A number with some significant digits. "%e" rounds the exact value, and a tie to the even digit, as Python does.
    static func significant(_ value: Double, _ digits: Int) -> String {
        let places = digits - 1 - Int(log10(value).rounded(.down))
        return grouped(Double(String(format: "%.*e", digits - 1, value)) ?? value, places: max(0, places))
    }

    /// A number with a comma every three digits, in each locale.
    private static func grouped(_ value: Double, places: Int) -> String {
        let parts = String(format: "%.*f", places, value).split(separator: ".")
        var whole = ""
        for (i, digit) in parts[0].enumerated() {
            if i > 0, (parts[0].count - i) % 3 == 0 { whole += "," }
            whole.append(digit)
        }
        return ([whole] + parts.dropFirst().map(String.init)).joined(separator: ".")
    }
}

extension Target {
    /// What the app knows about the thing. A constellation has no facts. `year` is the one of the shown time.
    func facts(_ data: StarData, year: Int) -> [Fact] {
        switch self {
        case .star(let i): StarFacts.of(ly: data.ly[i], mag: data.mag[i], year: year) + (data.names[i].flatMap { data.facts[$0] } ?? [])
        case .object(let i): data.objects[i].facts
        case .constellation: []
        case .planet, .moon, .sun, .galacticCenter: data.facts[name(data)] ?? []
        }
    }
}

extension StarWords {
    /// The title of the facts, for example "About Sirius".
    static func about(_ target: Target, _ data: StarData) -> String {
        if case .star(let i) = target, data.names[i] == nil { return "About this star" }
        return "About " + target.name(data)
    }

    /// The short text of the facts: the distance.
    static func distance(_ facts: [Fact]) -> String {
        guard let first = facts.first else { return "" }
        let text =
            switch first.label {
            case "From the Sun": first.text + " from the Sun"
            case _ where first.text.hasPrefix("not "): "distance " + first.text
            default: first.text
            }
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
