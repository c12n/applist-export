import Foundation

/// Known public TestFlight invites, mapped by bundle ID.
///
/// TestFlight public join links are per app codes. They cannot be derived
/// from a bundle ID and Apple publishes no directory, so this database is
/// community sourced (pluwen/awesome-testflight-link, checked 2026-12-16)
/// and matched to bundle IDs through the iTunes Search API. Links may be
/// full or expired. A missing entry does not mean the app has no beta;
/// the per app Find TestFlight search covers that case.
enum TestFlightLinks {

    static let databaseDate = "2026-12-16"

    struct Entry {
        let code: String
        let status: String // Y accepting, F full, N closed, D removed
        var url: URL? { URL(string: "https://testflight.apple.com/join/\(code)") }
        var statusLabel: String {
            switch status {
            case "Y": return "Accepting testers"
            case "F": return "Beta full"
            case "N": return "Not accepting"
            default: return "Status unknown"
            }
        }
    }

    /// bundle ID to entry, loaded once from testflight_map.txt
    /// (tab separated: bundleID, code, status).
    static let map: [String: Entry] = {
        guard let url = Bundle.main.url(forResource: "testflight_map", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return [:]
        }
        var result: [String: Entry] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "\t")
            guard parts.count >= 3 else { continue }
            result[String(parts[0])] = Entry(code: String(parts[1]), status: String(parts[2]))
        }
        return result
    }()

    static func entry(for bundleID: String) -> Entry? {
        map[bundleID]
    }

    /// Web search URL for finding a public beta manually, opened in an
    /// in app Safari view from the per app Find TestFlight action.
    static func searchURL(appName: String) -> URL? {
        let query = "\(appName) TestFlight beta testflight.apple.com/join"
        var components = URLComponents(string: "https://duckduckgo.com/")
        components?.queryItems = [URLQueryItem(name: "q", value: query)]
        return components?.url
    }
}
