import XCTest

@testable import SternstundeApp

final class FactsTests: XCTestCase {
    private static let stars: StarData = {
        let url = Bundle(for: FactsTests.self).url(forResource: "stars", withExtension: "json")!
        return try! StarData.decode(Data(contentsOf: url))
    }()

    /// The same cases as in the tests of Android and the web.
    func testTheFactsOfAStarAreTheSameOnEachPlatform() throws {
        struct Case: Decodable {
            let ly, mag: Double
            let year: Int
            let facts: [Fact]
        }
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "facts-cases", withExtension: "json"))
        let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: url))
        XCTAssertGreaterThan(cases.count, 50)
        for c in cases { XCTAssertEqual(StarFacts.of(ly: c.ly, mag: c.mag, year: c.year), c.facts, "\(c.ly) \(c.mag) \(c.year)") }
    }

    /// The answers are the ones of `grouped` in Python: a tie goes to the even digit.
    func testTheRoundingIsTheOneOfPython() {
        for (value, digits, text) in [
            (2500.0, 1, "2,000"), (3500, 1, "4,000"), (2500.0000000000005, 1, "3,000"), (12.5, 2, "12"), (13.5, 2, "14"),
            (9.96, 2, "10.0"), (0.25, 1, "0.2"), (99.6, 2, "100"), (1_234_567, 2, "1,200,000"), (2.675, 2, "2.7"), (0.034, 1, "0.03"),
        ] {
            XCTAssertEqual(StarFacts.significant(value, digits), text, "\(value)")
        }
    }

    func testTheFactsOfEachThing() throws {
        let data = Self.stars
        func labels(_ t: Target) -> [String] { t.facts(data, year: 2026).map(\.label) }
        let sirius = Target.star(try XCTUnwrap(data.index(of: "Sirius")))
        XCTAssertEqual(labels(sirius), ["Distance", "Its light left", "True brightness", "Age"])
        XCTAssertEqual(StarWords.about(sirius, data), "About Sirius")
        XCTAssertEqual(StarWords.distance(sirius.facts(data, year: 2026)), "8.6 light years")
        XCTAssertTrue(labels(.constellation(0)).isEmpty)
        XCTAssertEqual(StarWords.distance([]), "")
        XCTAssertEqual(StarWords.distance(StarFacts.of(ly: 0, mag: 5, year: 2026)), "Distance not measured well")
        XCTAssertEqual(StarWords.distance(Target.planet(.jupiter).facts(data, year: 2026)), "778 million km from the Sun")
        // Each body and each object has facts.
        let bodies = planetStyles.map { Target.planet($0.planet) } + [.sun, .moon, .galacticCenter]
        for t in bodies + data.objects.indices.map(Target.object) { XCTAssertFalse(labels(t).isEmpty, t.name(data)) }
        // The hand-written facts of the stars belong to a star with a name.
        let names = Set(data.names.values).union(bodies.map { $0.name(data) })
        XCTAssertTrue(data.facts.keys.allSatisfy(names.contains))
    }

    func testTheSizeOfAGlow() {
        XCTAssertEqual(DeepLook.radius(sizeDeg: 0.3, focal: 280), 7)
        XCTAssertEqual(DeepLook.radius(sizeDeg: 10.75, focal: 2000), 60)
        XCTAssertEqual(DeepLook.radius(sizeDeg: 4, focal: 400), 13.97, accuracy: 0.01)
    }
}
