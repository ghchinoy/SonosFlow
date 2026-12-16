import SwiftUI
import AppKit

public struct MainSplitView: View {
    public let coordinator: SonosCoordinator
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @State private var showingSettings: Bool = false
    @State private var currentWindow: NSWindow? = nil

    public init(coordinator: SonosCoordinator) {
        self.coordinator = coordinator
    }

    private var trackTitleKey: String {
        let title = coordinator.nowPlaying?.title ?? ""
        let artist = coordinator.nowPlaying?.artist ?? ""
        return "\(title)|\(artist)"
    }

    public var body: some View {
        @Bindable var bindableCoordinator = coordinator

        NavigationSplitView {
            SpeakerSidebarView(
                coordinator: coordinator,
                showingFavorites: $bindableCoordinator.showingFavorites,
                showingStreamPlayer: $bindableCoordinator.showingStreamPlayer,
                showingSettings: $showingSettings
            )
        } detail: {
            VStack(spacing: 0) {
                // Header Bar with Group Info and Volume Control
                topHeaderBar
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial)

                Divider()

                // Error Banner if any
                if let error = coordinator.errorMessage {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                            .font(.subheadline)
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.primary)
                            .lineLimit(3)
                        Spacer()
                        if coordinator.isLocalNetworkBlocked && coordinator.backend.engine == .local {
                            Button("Open Local Network Settings") {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)

                            Button("Use Cloud") {
                                Task { await coordinator.switchEngine(to: .cloud) }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        } else if coordinator.backend.engine == .cloud {
                            Button("Sign In") {
                                openSettings()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)

                            Button("Use Local") {
                                Task { await coordinator.switchEngine(to: .local) }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        Button(action: { coordinator.errorMessage = nil }) {
                            Image(systemName: "xmark")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .frame(minWidth: 24, minHeight: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Dismiss error")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.orange.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                }

                // Center Stage Canvas
                VStack(spacing: 16) {
                    // Now Playing Hero Card
                    NowPlayingCardView(coordinator: coordinator)

                    // Playback Queue Section
                    QueueListView(
                        coordinator: coordinator,
                        showingFavorites: $bindableCoordinator.showingFavorites
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                    )
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 860, minHeight: 620)
        .background(
            WindowAccessor { win in
                if currentWindow == nil {
                    currentWindow = win
                    updateWindowTitle()
                }
            }
        )
        .onChange(of: trackTitleKey) { _, _ in
            updateWindowTitle()
        }
        .onChange(of: showingSettings) { _, shouldOpen in
            if shouldOpen {
                showingSettings = false
                openSettings()
            }
        }
        .sheet(isPresented: $bindableCoordinator.showingFavorites) {
            FavoritesPopoverView(coordinator: coordinator)
        }
        .sheet(isPresented: $bindableCoordinator.showingStreamPlayer) {
            StreamPlayerSheetView(coordinator: coordinator)
        }
        .task {
            if case .disconnected = coordinator.serverStatus {
                await coordinator.connectAndInitialize()
            }
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(coordinator.selectedGroup?.displayName ?? "Select a Speaker")
                        .font(.title3.weight(.bold))

                    if let group = coordinator.selectedGroup, group.isPair {
                        Text("PAIR")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.15))
                            .foregroundColor(.accentColor)
                            .clipShape(Capsule())
                    }
                }

                if let group = coordinator.selectedGroup {
                    let coordDesc = group.coordinatorIP ?? (coordinator.backend.engine == .cloud ? "Sonos Cloud" : "Unknown IP")
                    Text("Coordinator: \(coordDesc) • \(group.members.count) speaker\(group.members.count == 1 ? "" : "s")")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            // MiniPlayer Button
            Button(action: { openWindow(id: "miniplayer") }) {
                Image(systemName: "pip.enter")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .frame(minWidth: 24, minHeight: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open MiniPlayer Window (⌘⇧M)")
            .accessibilityLabel("Open MiniPlayer window")

            // Master Volume Control Bar
            TransportBarView(coordinator: coordinator)
        }
    }

    private func updateWindowTitle() {
        guard let window = currentWindow else { return }
        window.representedURL = nil
        if let track = coordinator.nowPlaying, let title = track.title, !title.isEmpty {
            if let artist = track.artist, !artist.isEmpty {
                window.title = "\(title) — \(artist)"
            } else {
                window.title = title
            }
        } else {
            window.title = "SonosFlow"
        }
    }
}
