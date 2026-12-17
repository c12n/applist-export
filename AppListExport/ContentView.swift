import SwiftUI
import UIKit

enum SortOrder: String, CaseIterable, Identifiable {
    case nameAZ = "Name A-Z"
    case nameZA = "Name Z-A"
    case bundleID = "Bundle ID"
    var id: String { rawValue }
}

struct ContentView: View {
    @State private var apps: [InstalledApp] = []
    @State private var loaded = false
    @State private var searchText = ""
    @State private var sortOrder: SortOrder = .nameAZ
    @State private var shareItem: ShareItem?
    @State private var copied = false
    @State private var exportError: String?

    private var visibleApps: [InstalledApp] {
        let filtered: [InstalledApp]
        if searchText.isEmpty {
            filtered = apps
        } else {
            filtered = apps.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
                    || $0.bundleID.localizedCaseInsensitiveContains(searchText)
            }
        }
        switch sortOrder {
        case .nameAZ:
            return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .nameZA:
            return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedDescending }
        case .bundleID:
            return filtered.sorted { $0.bundleID.localizedCaseInsensitiveCompare($1.bundleID) == .orderedAscending }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !loaded {
                    ProgressView("Loading apps")
                } else if apps.isEmpty {
                    emptyState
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        reload()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if loaded && !apps.isEmpty {
                    actionBar
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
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
            Section {
                ForEach(visibleApps) { app in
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
            } header: {
                Text("\(visibleApps.count) of \(apps.count) apps")
            }
        }
        .searchable(text: $searchText, prompt: "Search name or bundle ID")
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No apps found", systemImage: "square.grid.2x2")
        } description: {
            Text("AppList Export reads the installed app list through a private system API that only works in sideloaded builds. If this build cannot reach it, or you are running in the Simulator, the list stays empty. Install the sideloaded build on a real iPhone or iPad and tap Refresh.")
        } actions: {
            Button("Refresh") { reload() }
                .buttonStyle(.borderedProminent)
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
                UIPasteboard.general.string = InstalledApps.exportText(for: apps)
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
        let result = InstalledApps.load()
        apps = result
        loaded = true
    }

    private func export() {
        do {
            let url = try InstalledApps.writeExportFile(for: apps)
            shareItem = ShareItem(url: url)
        } catch {
            exportError = error.localizedDescription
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
