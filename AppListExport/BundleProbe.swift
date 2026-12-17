import Foundation

/// Bundle ID probing fallback for AppList Export v1.0.2.
///
/// Device diagnostics proved full LSApplicationWorkspace enumeration is
/// blocked when the signer strips the private entitlements, while
/// LSApplicationProxy.applicationProxyForIdentifier still answers for
/// arbitrary bundle IDs. So the app ships a large candidate database
/// (bundle_ids.txt, one bundle ID per line, built from Apple top charts
/// across many countries and genres plus curated lists) and probes each
/// candidate. A hit requires a proxy whose applicationType and display
/// name are present, which distinguishes installed apps from placeholders
/// for apps that are not installed.
enum BundleProbe {

    struct Hit {
        let name: String
        let bundleID: String
        let type: String
    }

    struct Outcome {
        var userApps: [Hit] = []
        var systemApps: [Hit] = []
        var databaseSize = 0
        var probed = 0
        var seconds: Double = 0
    }

    /// Loads the bundled candidate list. Plain text, one bundle ID per
    /// line, roughly 20k to 60k lines and under 2 MB, so a single read
    /// and split is fast and keeps the format inspectable.
    static func candidateBundleIDs() -> [String] {
        guard let url = Bundle.main.url(forResource: "bundle_ids", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return []
        }
        var seen = Set<String>()
        var ids: [String] = []
        ids.reserveCapacity(40000)
        for line in text.split(separator: "\n") {
            let id = line.trimmingCharacters(in: .whitespaces)
            if !id.isEmpty, seen.insert(id).inserted {
                ids.append(id)
            }
        }
        return ids
    }

    /// Probes every candidate on a background queue. Progress is reported
    /// as (probed, total) at most every 500 candidates. Completion runs
    /// on the main queue.
    static func probe(progress: @escaping (Int, Int) -> Void,
                      completion: @escaping (Outcome) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let start = Date()
            let ids = candidateBundleIDs()
            var outcome = Outcome()
            outcome.databaseSize = ids.count

            guard let proxyClass = NSClassFromString("LSApplicationProxy") as? NSObject.Type else {
                outcome.seconds = Date().timeIntervalSince(start)
                DispatchQueue.main.async { completion(outcome) }
                return
            }
            let proxySelector = NSSelectorFromString("applicationProxyForIdentifier:")
            guard proxyClass.responds(to: proxySelector),
                  let method = class_getClassMethod(proxyClass, proxySelector) else {
                outcome.seconds = Date().timeIntervalSince(start)
                DispatchQueue.main.async { completion(outcome) }
                return
            }
            // Direct IMP call avoids performSelector overhead per probe.
            typealias ProxyIMP = @convention(c) (AnyObject, Selector, NSString) -> NSObject?
            let makeProxy = unsafeBitCast(method_getImplementation(method), to: ProxyIMP.self)

            func stringValue(_ object: NSObject, _ selectorName: String) -> String? {
                let sel = NSSelectorFromString(selectorName)
                guard object.responds(to: sel) else { return nil }
                return object.perform(sel)?.takeUnretainedValue() as? String
            }

            for (index, bundleID) in ids.enumerated() {
                outcome.probed += 1
                if index % 500 == 0 {
                    let done = index
                    let total = ids.count
                    DispatchQueue.main.async { progress(done, total) }
                }
                guard let proxy = makeProxy(proxyClass, proxySelector, bundleID as NSString) else {
                    continue
                }
                // Not installed apps can still vend a placeholder proxy.
                // A real install reports a type and a display name.
                guard let type = stringValue(proxy, "applicationType"), !type.isEmpty,
                      let name = stringValue(proxy, "localizedName") ?? stringValue(proxy, "itemName"),
                      !name.isEmpty else {
                    continue
                }
                let hit = Hit(name: name, bundleID: bundleID, type: type)
                if type.caseInsensitiveCompare("User") == .orderedSame {
                    outcome.userApps.append(hit)
                } else if type.caseInsensitiveCompare("System") == .orderedSame {
                    outcome.systemApps.append(hit)
                }
            }

            outcome.userApps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            outcome.systemApps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            outcome.seconds = Date().timeIntervalSince(start)
            DispatchQueue.main.async { completion(outcome) }
        }
    }
}
