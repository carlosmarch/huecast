import AppIntents
import HuecastCore

/// Hold the widget → Edit Widget: which place it shows
struct PlaceIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Place"
    static let description = IntentDescription("The place whose sky the widget shows.")

    @Parameter(title: "Place") var place: PlaceEntity?

    init() {}
}

struct PlaceEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Place"
    static let defaultQuery = PlaceQuery()

    /// nil: wherever you are
    var place: Place?
    var region = ""

    static let here = PlaceEntity(place: nil)

    /// Holds the whole place, so a saved widget needs no lookup
    var id: String {
        guard let place else { return "here" }
        return "\(place.lat)|\(place.lon)|\(place.label)"
    }

    init(place: Place?, region: String = "") {
        self.place = place
        self.region = region
    }

    init?(id: String) {
        if id == "here" { self = .here; return }
        let p = id.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
        guard p.count == 3, let lat = Double(p[0]), let lon = Double(p[1]) else { return nil }
        place = Place(lat: lat, lon: lon, label: String(p[2]))
    }

    var displayRepresentation: DisplayRepresentation {
        guard let place else { return DisplayRepresentation(title: "My Location") }
        return region.isEmpty
            ? DisplayRepresentation(title: "\(place.label)")
            : DisplayRepresentation(title: "\(place.label)", subtitle: "\(region)")
    }
}

/// My location and the app's pins, or any city by name
struct PlaceQuery: EntityStringQuery {
    func entities(for ids: [String]) async throws -> [PlaceEntity] { ids.compactMap(PlaceEntity.init(id:)) }

    func suggestedEntities() async throws -> [PlaceEntity] {
        [.here] + (WidgetSettings.saved?.pins ?? []).map { PlaceEntity(place: $0) }
    }

    func entities(matching string: String) async throws -> [PlaceEntity] {
        let query = string.trimmingCharacters(in: .whitespaces)
        guard query.count >= 2 else { return try await suggestedEntities() }
        return try await WeatherAPI.search(query).map { PlaceEntity(place: $0.place, region: $0.region) }
    }

    func defaultResult() async -> PlaceEntity? { .here }
}
