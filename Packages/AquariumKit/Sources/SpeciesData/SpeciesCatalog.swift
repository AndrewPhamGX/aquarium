import Foundation

public struct SpeciesCatalog: Sendable {
    public static let placeholderFishID = "placeholder-fish"

    public let speciesList: [Species]

    public init(speciesList: [Species]) {
        self.speciesList = speciesList
    }

    public func species(id: String) -> Species? {
        speciesList.first { $0.id == id }
    }

    public static func loadBundled() throws -> SpeciesCatalog {
        guard let url = Bundle.module.url(forResource: "species", withExtension: "json") else {
            throw SpeciesCatalogError.missingResource
        }
        let data = try Data(contentsOf: url)
        let speciesList = try JSONDecoder().decode([Species].self, from: data)
        return SpeciesCatalog(speciesList: speciesList)
    }
}

public enum SpeciesCatalogError: Error, Equatable, Sendable {
    case missingResource
}
