import Foundation

struct InstalledApp: Identifiable, Hashable {
    let name: String
    let bundleID: String
    var id: String { bundleID }
}

/// Enumerates installed user apps through the private LSApplicationWorkspace
/// API, loaded dynamically at runtime so no private headers are linked.
/// This only works in sideloaded builds. It is not App Store safe.
enum InstalledApps {
    static func load() -> [InstalledApp] {
        guard let workspaceClass = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type else {
            return []
        }
        let workspaceSelector = NSSelectorFromString("defaultWorkspace")
        guard workspaceClass.responds(to: workspaceSelector),
              let workspace = workspaceClass.perform(workspaceSelector)?.takeUnretainedValue() as? NSObject else {
            return []
        }
        let allAppsSelector = NSSelectorFromString("allInstalledApplications")
        guard workspace.responds(to: allAppsSelector),
              let proxies = workspace.perform(allAppsSelector)?.takeUnretainedValue() as? [NSObject] else {
            return []
        }

        var apps: [InstalledApp] = []
        var seen = Set<String>()
        for proxy in proxies {
            let type = stringValue(proxy, selector: "applicationType")
            guard type == "User" else { continue }
            guard let bundleID = stringValue(proxy, selector: "bundleIdentifier"),
                  !bundleID.isEmpty,
                  !seen.contains(bundleID) else { continue }
            let name = stringValue(proxy, selector: "localizedName")
                ?? stringValue(proxy, selector: "itemName")
                ?? bundleID
            seen.insert(bundleID)
            apps.append(InstalledApp(name: name, bundleID: bundleID))
        }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func stringValue(_ object: NSObject, selector: String) -> String? {
        let sel = NSSelectorFromString(selector)
        guard object.responds(to: sel) else { return nil }
        return object.perform(sel)?.takeUnretainedValue() as? String
    }

    static func exportText(for apps: [InstalledApp], date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        var lines: [String] = []
        lines.append("AppList Export | \(apps.count) apps | \(formatter.string(from: date))")
        lines.append("")
        for app in apps {
            lines.append("\(app.name) | \(app.bundleID)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func writeExportFile(for apps: [InstalledApp]) throws -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        let fileName = "app-list-\(formatter.string(from: Date())).txt"
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = documents.appendingPathComponent(fileName)
        try exportText(for: apps).write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
