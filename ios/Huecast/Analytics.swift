import Foundation
import UIKit

/// Usage analytics, the same as the Mac app's: Google Analytics 4 through
/// the Measurement Protocol, tagged `platform` = ios.
///
/// Off unless the build has GA_MEASUREMENT_ID and GA_API_SECRET (build
/// settings, written to Info.plist), so they are never in the source.
/// Events never include coordinates or place names.
@MainActor
enum Analytics {
    private static let info = Bundle.main.infoDictionary ?? [:]
    private static let measurementID = (info["GAMeasurementID"] as? String) ?? ""
    private static let apiSecret = (info["GAAPISecret"] as? String) ?? ""

    static let enabled = !measurementID.isEmpty && !apiSecret.isEmpty && !CommandLine.arguments.contains("-query")

    /// a random id for this install (GA's client id)
    private static let clientID: String = {
        let key = "analyticsClientID"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = "\(UInt32.random(in: 1...UInt32.max)).\(Int(Date().timeIntervalSince1970))"
        UserDefaults.standard.set(id, forKey: key)
        return id
    }()

    private static let sessionID = String(Int(Date().timeIntervalSince1970)) // one per launch
    private static var once = Set<String>()

    static func track(_ name: String, _ params: [String: Any] = [:]) {
        guard enabled else { return }
        var p = params
        p["session_id"] = sessionID
        p["engagement_time_msec"] = 100
        p["platform"] = "ios"
        p["app_version"] = (info["CFBundleShortVersionString"] as? String) ?? "dev"
        let body: [String: Any] = [
            "client_id": clientID,
            "events": [["name": name, "params": p]],
            "device": [
                "category": UIDevice.current.userInterfaceIdiom == .pad ? "tablet" : "mobile",
                "operating_system": UIDevice.current.systemName,
                "operating_system_version": UIDevice.current.systemVersion,
                "language": Locale.preferredLanguages.first ?? "",
            ],
        ]
        var c = URLComponents(string: "https://www.google-analytics.com/mp/collect")!
        c.queryItems = [URLQueryItem(name: "measurement_id", value: measurementID),
                        URLQueryItem(name: "api_secret", value: apiSecret)]
        guard let url = c.url, let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        URLSession.shared.dataTask(with: request).resume() // fire and forget
    }

    /// At most once per launch (e.g. the first timeline scrub)
    static func trackOnce(_ name: String, _ params: [String: Any] = [:]) {
        guard once.insert(name).inserted else { return }
        track(name, params)
    }
}
