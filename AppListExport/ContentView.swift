import SwiftUI
import UIKit

enum SortOrder: String, CaseIterable, Identifiable {
    case nameAZ = "Name A-Z"
    case nameZA = "Name Z-A"
    case bundleID = "Bundle ID"
    var id: String { rawValue }
}

struct ContentView: View {
    @State private var result = EnumerationResult()
    @State private var loaded = false
    @State private var searchText = ""
    @State private var sortOrder: SortOrder = .nameAZ
    @State private var shareItem: ShareItem?
    @State private var copied = false
    @State private var exportError: String?
    @State private var showingDiagnostics = false

    private func filtered(_ apps: [InstalledApp]) -> [InstalledApp] {
        let matches: [InstalledApp]
        if searchText.isEmpty {
            matches = apps
        } else {
            matches = apps.filter {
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
                        reload()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if loaded && (!result.apps.isEmpty || !result.detectedApps.isEmpty) {
                    actionBar
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
            .sheet(isPresented: $showingDiagnostics) {
                DiagnosticsView(text: result.diagnosticsText)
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
                reload()
            }
        }
    }

    private var appList: some View {
        List {
            if result.apps.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Full list blocked", systemImage: "lock.shield")
                            .font(.headline)
                        Text("iOS blocked the full installed app list for this build. That usually means the signer stripped the private entitlements this app ships with. Sign it with a tool that preserves entitlements, or check Diagnostics to see exactly where it stopped. Apps detected by URL scheme are listed below.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Open Diagnostics") { showingDiagnostics = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 4)
                }
            } else {
                Section {
                    ForEach(filtered(result.apps)) { app in
                        appRow(app)
                    }
                } header: {
                    Text("\(filtered(result.apps).count) of \(result.apps.count) apps")
                }
            }

            if !result.detectedApps.isEmpty {
                Section {
                    ForEach(filtered(result.detectedApps)) { app in
                        appRow(app)
                    }
                } header: {
                    Text("Detected via URL scheme | partial list | \(result.detectedApps.count) apps")
                } footer: {
                    Text("These well known apps answered their URL scheme. This is a partial list, not every installed app.")
                }
            }
        }
        .searchable(text: $searchText, prompt: "Search name or bundle ID")
    }

    private func appRow(_ app: InstalledApp) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(app.name)
                .font(.body)
            Text(app.bundleID)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .padding(.vertical, 2)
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
                UIPasteboard.general.string = InstalledApps.exportText(for: result)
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

    private func reload() {
        result = InstalledApps.load()
        loaded = true
    }

    private func export() {
        do {
            let url = try InstalledApps.writeExportFile(for: result)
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

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
