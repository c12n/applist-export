import Foundation
import UIKit

struct InstalledApp: Identifiable, Hashable {
    let name: String
    let bundleID: String
    var id: String { bundleID }
}

struct EnumerationResult {
    var apps: [InstalledApp] = []
    var detectedApps: [InstalledApp] = []
    var diagnostics: [String] = []

    var diagnosticsText: String {
        diagnostics.joined(separator: "\n")
    }
}

/// Enumerates installed user apps through the private LSApplicationWorkspace
/// API, loaded dynamically at runtime so no private headers are linked.
/// Since iOS 11 this enumeration is entitlement gated: without the private
/// CoreServices entitlement preserved by the signer it returns an empty list
/// inside the sandbox. A URL scheme probe against a bundled database of
/// well known apps runs as a fallback so the app still returns something
/// useful. This is not App Store safe. Sideloading only.
enum InstalledApps {

    static func load() -> EnumerationResult {
        var result = EnumerationResult()
        var log: [String] = []
        log.append("AppList Export diagnostics")
        log.append("iOS | \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
        log.append("Own bundle ID | \(Bundle.main.bundleIdentifier ?? "unknown")")
        log.append("Entitlement com.apple.private.coreservices.canuseprivateapplibrary | \(entitlementState("com.apple.private.coreservices.canuseprivateapplibrary"))")
        log.append("Entitlement com.apple.lsapplicationworkspace.rebuildappdatabases | \(entitlementState("com.apple.lsapplicationworkspace.rebuildappdatabases"))")
        log.append("Entitlement get-task-allow | \(entitlementState("get-task-allow"))")

        var bestProxies: [NSObject] = []
        var bestSource = "none"

        if let workspaceClass = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type {
            log.append("LSApplicationWorkspace class | found")
            let defaultSelector = NSSelectorFromString("defaultWorkspace")
            if workspaceClass.responds(to: defaultSelector),
               let workspace = workspaceClass.perform(defaultSelector)?.takeUnretainedValue() as? NSObject {
                log.append("defaultWorkspace | ok")

                for selectorName in ["allInstalledApplications", "allApplications", "installedApplications"] {
                    let sel = NSSelectorFromString(selectorName)
                    guard workspace.responds(to: sel) else {
                        log.append("\(selectorName) | selector missing")
                        continue
                    }
                    let proxies = (workspace.perform(sel)?.takeUnretainedValue() as? [NSObject]) ?? []
                    log.append("\(selectorName) | \(proxies.count) proxies")
                    if proxies.count > bestProxies.count {
                        bestProxies = proxies
                        bestSource = selectorName
                    }
                }

                let enumerated = enumerateApplications(workspace: workspace)
                log.append("enumerateApplicationsOfType | \(enumerated.count) proxies")
                if enumerated.count > bestProxies.count {
                    bestProxies = enumerated
                    bestSource = "enumerateApplicationsOfType"
                }

                // Per bundle ID lookup test. This path is gated separately
                // from full enumeration, so it tells us a lot on its own.
                for testID in [Bundle.main.bundleIdentifier ?? "", "com.apple.mobilesafari"] where !testID.isEmpty {
                    log.append("applicationProxyForIdentifier \(testID) | \(proxyDescription(for: testID))")
                }
            } else {
                log.append("defaultWorkspace | failed")
            }
        } else {
            log.append("LSApplicationWorkspace class | NOT found")
        }

        log.append("Best enumeration source | \(bestSource) with \(bestProxies.count) raw proxies")

        var typeCounts: [String: Int] = [:]
        var allApps: [InstalledApp] = []
        var userApps: [InstalledApp] = []
        var seen = Set<String>()
        for proxy in bestProxies {
            let type = stringValue(proxy, selector: "applicationType") ?? "nil"
            typeCounts[type, default: 0] += 1
            guard let bundleID = stringValue(proxy, selector: "bundleIdentifier"),
                  !bundleID.isEmpty,
                  !seen.contains(bundleID) else { continue }
            seen.insert(bundleID)
            let name = stringValue(proxy, selector: "localizedName")
                ?? stringValue(proxy, selector: "itemName")
                ?? bundleID
            let app = InstalledApp(name: name, bundleID: bundleID)
            allApps.append(app)
            if type.caseInsensitiveCompare("User") == .orderedSame {
                userApps.append(app)
            }
        }
        let typeSummary = typeCounts.sorted { $0.key < $1.key }
            .map { "\($0.key): \($0.value)" }
            .joined(separator: ", ")
        log.append("applicationType counts | \(typeSummary.isEmpty ? "none" : typeSummary)")
        log.append("Parsed apps | \(allApps.count) total, \(userApps.count) user")

        if let first = bestProxies.first {
            let fields = ["bundleIdentifier", "localizedName", "itemName", "applicationType", "shortVersionString"]
                .map { "\($0)=\(stringValue(first, selector: $0) ?? "nil")" }
                .joined(separator: " | ")
            log.append("First proxy | \(fields)")
        }

        result.apps = (userApps.isEmpty ? allApps : userApps)
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        result.detectedApps = probeKnownApps(excluding: Set(result.apps.map(\.bundleID)))
        log.append("URL scheme probe | \(result.detectedApps.count) detected of \(KnownApps.database.count) checked")

        result.diagnostics = log
        return result
    }

    // MARK: - Private API helpers

    private static func stringValue(_ object: NSObject, selector: String) -> String? {
        let sel = NSSelectorFromString(selector)
        guard object.responds(to: sel) else { return nil }
        return object.perform(sel)?.takeUnretainedValue() as? String
    }

    private static func proxyDescription(for bundleID: String) -> String {
        guard let proxyClass = NSClassFromString("LSApplicationProxy") as? NSObject.Type else {
            return "LSApplicationProxy class NOT found"
        }
        let sel = NSSelectorFromString("applicationProxyForIdentifier:")
        guard proxyClass.responds(to: sel),
              let proxy = proxyClass.perform(sel, with: bundleID)?.takeUnretainedValue() as? NSObject else {
            return "nil proxy"
        }
        let name = stringValue(proxy, selector: "localizedName") ?? stringValue(proxy, selector: "itemName") ?? "nil"
        let type = stringValue(proxy, selector: "applicationType") ?? "nil"
        let version = stringValue(proxy, selector: "shortVersionString") ?? "nil"
        return "name=\(name) | type=\(type) | version=\(version)"
    }

    private static func enumerateApplications(workspace: NSObject) -> [NSObject] {
        let sel = NSSelectorFromString("enumerateApplicationsOfType:block:")
        guard workspace.responds(to: sel),
              let method = class_getInstanceMethod(type(of: workspace), sel) else {
            return []
        }
        typealias EnumerateIMP = @convention(c) (AnyObject, Selector, UInt, @convention(block) (NSObject) -> Void) -> Void
        let imp = unsafeBitCast(method_getImplementation(method), to: EnumerateIMP.self)
        var collected: [NSObject] = []
        // Type 0 enumerates every application.
        imp(workspace, sel, 0) { proxy in
            collected.append(proxy)
        }
        return collected
    }

    /// Reads one of this process's own entitlements through the private
    /// SecTask API, loaded dynamically. Returns present, absent, or unknown.
    private static func entitlementState(_ entitlement: String) -> String {
        guard let handle = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_NOW) else {
            return "unknown"
        }
        defer { dlclose(handle) }
        typealias CreateFromSelf = @convention(c) (UnsafeRawPointer?) -> UnsafeMutableRawPointer?
        typealias CopyValue = @convention(c) (UnsafeMutableRawPointer, CFString, UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> UnsafeMutableRawPointer?
        guard let createSymbol = dlsym(handle, "SecTaskCreateFromSelf"),
              let copySymbol = dlsym(handle, "SecTaskCopyValueForEntitlement") else {
            return "unknown"
        }
        let create = unsafeBitCast(createSymbol, to: CreateFromSelf.self)
        let copy = unsafeBitCast(copySymbol, to: CopyValue.self)
        guard let task = create(nil) else { return "unknown" }
        defer { Unmanaged<AnyObject>.fromOpaque(task).release() }
        guard let value = copy(task, entitlement as CFString, nil) else {
            return "absent"
        }
        let object = Unmanaged<AnyObject>.fromOpaque(value).takeRetainedValue()
        if let number = object as? NSNumber {
            return number.boolValue ? "present (true)" : "present (false)"
        }
        return "present"
    }

    // MARK: - URL scheme fallback

    private static func probeKnownApps(excluding knownBundleIDs: Set<String>) -> [InstalledApp] {
        var detected: [InstalledApp] = []
        for entry in KnownApps.database where !knownBundleIDs.contains(entry.bundleID) {
            guard let url = URL(string: "\(entry.scheme)://") else { continue }
            if UIApplication.shared.canOpenURL(url) {
                detected.append(InstalledApp(name: entry.name, bundleID: entry.bundleID))
            }
        }
        return detected.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: - Export

    static func exportText(for result: EnumerationResult, date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        var lines: [String] = []
        lines.append("AppList Export | \(result.apps.count) apps | \(formatter.string(from: date))")
        lines.append("")
        for app in result.apps {
            lines.append("\(app.name) | \(app.bundleID)")
        }
        if !result.detectedApps.isEmpty {
            lines.append("")
            lines.append("Detected via URL scheme | partial list | \(result.detectedApps.count) apps")
            lines.append("")
            for app in result.detectedApps {
                lines.append("\(app.name) | \(app.bundleID)")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func writeExportFile(for result: EnumerationResult) throws -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        let fileName = "app-list-\(formatter.string(from: Date())).txt"
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = documents.appendingPathComponent(fileName)
        try exportText(for: result).write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
