import Foundation

public struct SpeciesCatalog: Sendable {
    public static let cherryShrimpID = ShrimpLookCatalog.cherryID

    public let creatures: [Creature]

    public init(creatures: [Creature]) {
        self.creatures = creatures
    }

    public func creature(id: String) -> Creature? {
        creatures.first { $0.id == id }
    }

    public static func loadBundled() throws -> SpeciesCatalog {
        guard let url = Bundle.module.url(forResource: "species", withExtension: "json") else {
            throw SpeciesCatalogError.missingResource
        }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let creatures = try decoder.decode([Creature].self, from: data)
        return SpeciesCatalog(creatures: creatures)
    }

    public static let bundled: SpeciesCatalog = {
        do {
            return try loadBundled()
        } catch {
            preconditionFailure("Bundled species.json must decode: \(error)")
        }
    }()
}

public enum SpeciesCatalogError: Error, Equatable, Sendable {
    case missingResource
}
