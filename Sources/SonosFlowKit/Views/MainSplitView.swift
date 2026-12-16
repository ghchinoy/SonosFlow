import SwiftUI
import AppKit

public struct MainSplitView: View {
    @ObservedObject public var coordinator: SonosCoordinator
    @Environment(\.openSettings) private var openSettings
    @State private var showingSettings: Bool = false
    @State private var currentWindow: NSWindow? = nil
    @State private var savedWindowFrame: NSRect = .zero
    @State private var savedCollectionBehavior: NSWindow.CollectionBehavior? = nil

    public init(coordinator: SonosCoordinator) {
        self.coordinator = coordinator
    }

    private var trackTitleKey: String {
        let title = coordinator.nowPlaying?.title ?? ""
        let artist = coordinator.nowPlaying?.artist ?? ""
        return "\(coordinator.isMiniPlayerMode)|\(title)|\(artist)"
    }

    public var body: some View {
        Group {
            if coordinator.isMiniPlayerMode {
                MiniPlayerView(coordinator: coordinator)
                    .frame(minWidth: 320, maxWidth: .infinity, minHeight: 132, maxHeight: 132)
            } else {
                fullSplitView
                    .frame(minWidth: 860, minHeight: 620)
            }
        }
        .background(
            WindowAccessor { win in
                if currentWindow == nil {
                    currentWindow = win
                    if coordinator.isMiniPlayerMode {
                        handleMiniPlayerModeChange(true)
                    } else {
                        updateWindowTitle()
                    }
                }
            }
        )
        .onChange(of: coordinator.isMiniPlayerMode) { _, isMini in
            handleMiniPlayerModeChange(isMini)
        }
        .onChange(of: trackTitleKey) { _, _ in
            updateWindowTitle()
        }
        .onChange(of: showingSettings) { _, shouldOpen in
            if shouldOpen {
                showingSettings = false
                openSettings()
            }
        }
        .sheet(isPresented: $coordinator.showingFavorites) {
            FavoritesPopoverView(coordinator: coordinator)
        }
        .sheet(isPresented: $coordinator.showingStreamPlayer) {
            StreamPlayerSheetView(coordinator: coordinator)
        }
        .task {
            if case .disconnected = coordinator.serverStatus {
                await coordinator.connectAndInitialize()
            }
        }
    }

    private var fullSplitView: some View {
        NavigationSplitView {
            SpeakerSidebarView(
                coordinator: coordinator,
                showingFavorites: $coordinator.showingFavorites,
                showingStreamPlayer: $coordinator.showingStreamPlayer,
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
                        showingFavorites: $coordinator.showingFavorites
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
            Button(action: { coordinator.toggleMiniPlayerMode() }) {
                Image(systemName: "pip.enter")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .frame(minWidth: 24, minHeight: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("MiniPlayer Mode (⌘⇧M)")
            .accessibilityLabel("Enter MiniPlayer mode")

            // Master Volume Control Bar
            TransportBarView(coordinator: coordinator)
        }
    }

    private func updateWindowTitle() {
        guard let window = currentWindow else { return }
        window.representedURL = nil
        if coordinator.isMiniPlayerMode {
            window.title = ""
            return
        }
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

    private func handleMiniPlayerModeChange(_ isMini: Bool) {
        guard let window = currentWindow else { return }
        if isMini {
            if window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
            }
            if savedWindowFrame == .zero {
                savedWindowFrame = window.frame
            }
            if savedCollectionBehavior == nil {
                savedCollectionBehavior = window.collectionBehavior
            }
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.minSize = NSSize(width: 320, height: 132)
            window.maxSize = NSSize(width: 480, height: 132)
            window.title = ""
            window.representedURL = nil
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask.insert(.fullSizeContentView)
            window.isMovableByWindowBackground = true

            let miniWidth: CGFloat = 340
            let miniHeight: CGFloat = 132
            let newX = savedWindowFrame.minX
            let newY = savedWindowFrame.maxY - miniHeight
            let newFrame = NSRect(x: newX, y: newY, width: miniWidth, height: miniHeight)
            window.setFrame(newFrame, display: true, animate: true)
        } else {
            window.level = .normal
            if let savedBehavior = savedCollectionBehavior {
                window.collectionBehavior = savedBehavior
                savedCollectionBehavior = nil
            } else {
                window.collectionBehavior = [.fullScreenPrimary]
            }
            window.styleMask.remove(.fullSizeContentView)
            window.minSize = NSSize(width: 860, height: 620)
            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            window.titleVisibility = .visible
            window.titlebarAppearsTransparent = false
            window.isMovableByWindowBackground = false

            if savedWindowFrame != .zero {
                window.setFrame(savedWindowFrame, display: true, animate: true)
                savedWindowFrame = .zero
            }
            updateWindowTitle()
        }
    }
}
