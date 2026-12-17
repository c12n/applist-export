import SwiftUI
import UIKit
import SafariServices

enum SortOrder: String, CaseIterable, Identifiable {
    case nameAZ = "Name A-Z"
    case nameZA = "Name Z-A"
    case bundleID = "Bundle ID"
    var id: String { rawValue }
}

struct ContentView: View {
    @State private var result = EnumerationResult()
    @State private var loaded = false
    @State private var probing = false
    @State private var probeDone = 0
    @State private var probeTotal = 0
    @State private var searchText = ""
    @State private var sortOrder: SortOrder = .nameAZ
    @State private var shareItem: ShareItem?
    @State private var copied = false
    @State private var exportError: String?
    @State private var showingDiagnostics = false
    @State private var testFlightOnly = false
    @State private var showSystemApps = false
    @State private var safariURL: SafariURL?

    private func filtered(_ apps: [InstalledApp]) -> [InstalledApp] {
        var matches = apps
        if testFlightOnly {
            matches = matches.filter { TestFlightLinks.entry(for: $0.bundleID) != nil }
        }
        if !searchText.isEmpty {
            matches = matches.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
                    || $0.bundleID.localizedCaseInsensitiveContains(searchText)
            }
        }
        switch sortOrder {
        case .nameAZ:
            return matches.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .nameZA:
            return matches.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedDescending }
        case .bundleID:
            return matches.sorted { $0.bundleID.localizedCaseInsensitiveCompare($1.bundleID) == .orderedAscending }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !loaded {
                    ProgressView("Loading apps")
                } else {
                    appList
                }
            }
            .navigationTitle("AppList Export")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Sort", selection: $sortOrder) {
                            ForEach(SortOrder.allCases) { order in
                                Text(order.rawValue).tag(order)
                            }
                        }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showingDiagnostics = true
                    } label: {
                        Label("Diagnostics", systemImage: "stethoscope")
                    }
                    Button {
                        reload(forceProbe: true)
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(probing)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if loaded && (!result.mainApps.isEmpty || !result.detectedApps.isEmpty) {
                    actionBar
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
            .sheet(isPresented: $showingDiagnostics) {
                DiagnosticsView(text: result.diagnosticsText)
            }
            .sheet(item: $safariURL) { item in
                SafariView(url: item.url)
                    .ignoresSafeArea()
            }
            .alert("Export failed", isPresented: Binding(
                get: { exportError != nil },
                set: { if !$0 { exportError = nil } }
            )) {
                Button("OK", role: .cancel) { exportError = nil }
            } message: {
                Text(exportError ?? "")
            }
            .task {
                reload(forceProbe: false)
            }
        }
    }

    private var appList: some View {
        List {
            Section {
                Toggle(isOn: $testFlightOnly) {
                    Label("Has TestFlight link | \(result.testFlightMatchCount)", systemImage: "airplane")
                }
                if !result.probedSystemApps.isEmpty {
                    Toggle(isOn: $showSystemApps) {
                        Label("Show system apps | \(result.probedSystemApps.count)", systemImage: "gearshape")
                    }
                }
            }

            if probing {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Probing bundle ID database", systemImage: "magnifyingglass")
                            .font(.headline)
                        ProgressView(value: Double(probeDone), total: Double(max(probeTotal, 1)))
                        Text("\(probeDone) of \(probeTotal) candidates checked")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            if !result.mainApps.isEmpty {
                Section {
                    ForEach(filtered(result.mainApps)) { app in
                        appRow(app)
                    }
                } header: {
                    Text("\(result.sourceLabel) | \(filtered(result.mainApps).count) of \(result.mainApps.count) apps")
                } footer: {
                    if result.apps.isEmpty {
                        Text("The full list is blocked because the signer stripped the private entitlements. These apps were found by probing a database of \(result.probeDatabaseSize) known bundle IDs, so obscure apps may be missing. Sign with Feather with entitlement preservation for the full list.")
                    }
                }
            } else if !probing {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("No apps detected", systemImage: "lock.shield")
                            .font(.headline)
                        Text("Neither the full list nor the bundle ID probe found anything. Check Diagnostics to see exactly where it stopped.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Open Diagnostics") { showingDiagnostics = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 4)
                }
            }

            let extraDetected = result.detectedApps.filter { app in
                !result.mainApps.contains { $0.bundleID == app.bundleID }
            }
            if !extraDetected.isEmpty {
                Section {
                    ForEach(filtered(extraDetected)) { app in
                        appRow(app)
                    }
                } header: {
                    Text("Detected via URL scheme | partial list | \(extraDetected.count) apps")
                }
            }

            if showSystemApps && !result.probedSystemApps.isEmpty {
                Section {
                    ForEach(filtered(result.probedSystemApps)) { app in
                        appRow(app)
                    }
                } header: {
                    Text("System apps | \(result.probedSystemApps.count) apps")
                }
            }
        }
        .searchable(text: $searchText, prompt: "Search name or bundle ID")
    }

    private func appRow(_ app: InstalledApp) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name)
                    .font(.body)
                Text(app.bundleID)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                if let entry = TestFlightLinks.entry(for: app.bundleID) {
                    Text("TestFlight | \(entry.statusLabel)")
                        .font(.caption2)
                        .foregroundStyle(entry.status == "Y" ? .green : .orange)
                }
            }
            Spacer()
            if let entry = TestFlightLinks.entry(for: app.bundleID), let url = entry.url {
                Link(destination: url) {
                    Label("TestFlight", systemImage: "airplane")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button {
                if let url = TestFlightLinks.searchURL(appName: app.name) {
                    safariURL = SafariURL(url: url)
                }
            } label: {
                Label("Find TestFlight", systemImage: "magnifyingglass")
            }
            Button {
                UIPasteboard.general.string = app.bundleID
            } label: {
                Label("Copy bundle ID", systemImage: "doc.on.doc")
            }
        }
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            Button {
                export()
            } label: {
                Label("Export .txt", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Button {
                UIPasteboard.general.string = InstalledApps.exportText(for: result, includeSystem: showSystemApps)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
            } label: {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func reload(forceProbe: Bool) {
        result = InstalledApps.load()
        loaded = true
        guard result.apps.isEmpty else {
            appendProbeDiagnostics(probed: 0)
            return
        }
        if !forceProbe, let cache = InstalledApps.loadProbeCache() {
            applyProbe(userApps: cache.userApps, systemApps: cache.systemApps,
                       databaseSize: cache.databaseSize, seconds: cache.seconds, fromCache: true)
            return
        }
        probing = true
        probeDone = 0
        probeTotal = 0
        BundleProbe.probe(progress: { done, total in
            probeDone = done
            probeTotal = total
        }, completion: { outcome in
            probing = false
            let userApps = outcome.userApps.map { InstalledApp(name: $0.name, bundleID: $0.bundleID) }
            let systemApps = outcome.systemApps.map { InstalledApp(name: $0.name, bundleID: $0.bundleID) }
            InstalledApps.saveProbeCache(.init(userApps: userApps, systemApps: systemApps,
                                               databaseSize: outcome.databaseSize,
                                               seconds: outcome.seconds, date: Date()))
            applyProbe(userApps: userApps, systemApps: systemApps,
                       databaseSize: outcome.databaseSize, seconds: outcome.seconds, fromCache: false)
        })
    }

    private func applyProbe(userApps: [InstalledApp], systemApps: [InstalledApp],
                            databaseSize: Int, seconds: Double, fromCache: Bool) {
        result.probedApps = userApps
        result.probedSystemApps = systemApps
        result.probeDatabaseSize = databaseSize
        result.probeSeconds = seconds
        result.probeFromCache = fromCache
        appendProbeDiagnostics(probed: databaseSize)
    }

    private func appendProbeDiagnostics(probed: Int) {
        var log = result.diagnostics
        log.append("Bundle ID probe database | \(result.probeDatabaseSize) candidates")
        log.append("Bundle ID probe | \(probed) probed | \(result.probedApps.count) user hits | \(result.probedSystemApps.count) system hits | \(String(format: "%.1f", result.probeSeconds)) seconds\(result.probeFromCache ? " | cached" : "")")
        log.append("TestFlight map | \(TestFlightLinks.map.count) links | database date \(TestFlightLinks.databaseDate) | \(result.testFlightMatchCount) matched installed apps")
        result.diagnostics = log
    }

    private func export() {
        do {
            let url = try InstalledApps.writeExportFile(for: result, includeSystem: showSystemApps)
            shareItem = ShareItem(url: url)
        } catch {
            exportError = error.localizedDescription
        }
    }
}

struct DiagnosticsView: View {
    let text: String
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .navigationTitle("Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        UIPasteboard.general.string = text
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                    } label: {
                        Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                }
            }
        }
    }
}

struct ShareItem: Identifiable {
    let url: URL
    var id: String { url.path }
}

struct SafariURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
