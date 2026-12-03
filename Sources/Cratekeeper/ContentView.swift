import CratekeeperCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(Feedback.self) private var feedback

    var body: some View {
        @Bindable var model = model
        @Bindable var feedback = feedback
        Group {
            if library.root == nil {
                WelcomeView()
            } else {
                NavigationSplitView {
                    List(SidebarItem.allCases, selection: $model.selection) { item in
                        Label(item.title, systemImage: item.icon).tag(item)
                    }
                    .navigationSplitViewColumnWidth(min: 170, ideal: 190)
                } detail: {
                    detail
                        .navigationTitle(model.selection.title)
                        .navigationSubtitle(library.root?.lastPathComponent ?? "")
                }
            }
        }
        .toolbar {
            if library.readOnly {
                ToolbarItem {
                    Label("Read-only", systemImage: "lock").labelStyle(.titleAndIcon).foregroundStyle(.orange)
                }
            }
            ToolbarItem {
                Button { library.reload() } label: { Label("Rescan", systemImage: "arrow.clockwise") }
                    .help("Rescan the library (⌘R)")
            }
            ToolbarItem {
                Button { model.showLegend = true } label: { Label("Controls", systemImage: "questionmark.circle") }
                    .help("Show every shortcut (?)")
            }
        }
        .overlay(alignment: .bottom) {
            if let banner = feedback.banner {
                Text(banner.text)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(banner.isError ? AnyShapeStyle(Color.red.opacity(0.9)) : AnyShapeStyle(.regularMaterial), in: Capsule())
                    .foregroundStyle(banner.isError ? .white : .primary)
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: feedback.banner)
        .sheet(isPresented: $model.showLegend) { LegendView() }
        .sheet(isPresented: $model.showFolderSearch) { FolderSearchView() }
        .sheet(item: $feedback.confirmation) { ConfirmationSheet(confirmation: $0) }
        .frame(minWidth: 860, minHeight: 600)
    }

    @ViewBuilder
    private var detail: some View {
        switch model.selection {
        case .deck: DeckView()
        case .duplicates: DuplicatesView()
        case .history: HistoryView()
        case .settings: SettingsView()
        }
    }
}

struct ConfirmationSheet: View {
    @Environment(\.dismiss) private var dismiss
    let confirmation: Confirmation

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(confirmation.title).font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(confirmation.lines.enumerated()), id: \.offset) { _, line in
                        Text(line).textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 260)
            Text(confirmation.footer).font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(confirmation.actionLabel, role: .destructive) {
                    dismiss()
                    confirmation.action()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "shippingbox").font(.system(size: 54)).foregroundStyle(.secondary)
            Text("Cratekeeper").font(.largeTitle.weight(.semibold))
            Text("Cratekeeper could not open \(AppModel.musicFolder.path). Check that the folder exists, then try again. Cratekeeper ranks old, big tracks first so you can trash, keep or favourite them one at a time. Nothing is deleted: trashed files go to the macOS Trash and every action can be undone.")
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
                .foregroundStyle(.secondary)
            Toggle("Open read-only (preview, changes nothing)", isOn: Binding(get: { library.readOnly }, set: { model.setReadOnly($0) }))
            Button("Try Again") { model.open(AppModel.musicFolder) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
