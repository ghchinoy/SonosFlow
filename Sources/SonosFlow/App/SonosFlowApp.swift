import SwiftUI
import AppKit
import SonosFlowKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var coordinatorReference: SonosCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        DispatchQueue.main.async {
            NSApp.activate()
            for window in NSApp.windows where !window.className.contains("NSStatusBarWindow") {
                window.makeKeyAndOrderFront(nil)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep MenuBarExtra alive when the main window is closed
        return false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            NSApp.activate()
            for window in NSApp.windows where !window.className.contains("NSStatusBarWindow") && window.canBecomeKey {
                window.makeKeyAndOrderFront(nil)
            }
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinatorReference?.terminateBackendSynchronously()
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        guard let coord = coordinatorReference else { return menu }

        // 1. Now Playing item (read-only header)
        if let np = coord.nowPlaying, !np.isStopped {
            let artistSuffix = (np.artist?.isEmpty == false) ? " — \(np.artist!)" : ""
            let trackItem = NSMenuItem(title: "\(np.displayTitle)\(artistSuffix)", action: nil, keyEquivalent: "")
            trackItem.isEnabled = false
            menu.addItem(trackItem)
            menu.addItem(NSMenuItem.separator())
        }

        // 2. Playback actions
        let isPlaying = coord.nowPlaying?.isPlaying == true
        let playPauseItem = NSMenuItem(
            title: isPlaying ? "Pause" : "Play",
            action: #selector(dockPlayPause),
            keyEquivalent: ""
        )
        playPauseItem.target = self
        menu.addItem(playPauseItem)

        let nextItem = NSMenuItem(
            title: "Next Track",
            action: #selector(dockNext),
            keyEquivalent: ""
        )
        nextItem.target = self
        menu.addItem(nextItem)

        let prevItem = NSMenuItem(
            title: "Previous Track",
            action: #selector(dockPrev),
            keyEquivalent: ""
        )
        prevItem.target = self
        menu.addItem(prevItem)

        // 3. Rooms submenu
        if !coord.groups.isEmpty {
            menu.addItem(NSMenuItem.separator())
            let roomsItem = NSMenuItem(title: "Rooms", action: nil, keyEquivalent: "")
            let roomsSubmenu = NSMenu()
            for group in coord.groups {
                let item = NSMenuItem(
                    title: group.displayName,
                    action: #selector(dockSelectRoom(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = group
                if group.id == coord.selectedGroup?.id {
                    item.state = .on
                }
                roomsSubmenu.addItem(item)
            }
            roomsItem.submenu = roomsSubmenu
            menu.addItem(roomsItem)
        }

        return menu
    }

    @objc private func dockPlayPause() {
        Task { @MainActor in await coordinatorReference?.togglePlayPause() }
    }

    @objc private func dockNext() {
        Task { @MainActor in await coordinatorReference?.next() }
    }

    @objc private func dockPrev() {
        Task { @MainActor in await coordinatorReference?.previous() }
    }

    @objc private func dockSelectRoom(_ sender: NSMenuItem) {
        guard let group = sender.representedObject as? TopologyGroup else { return }
        Task { @MainActor in await coordinatorReference?.selectGroup(group) }
    }
}

@main
struct SonosFlowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var coordinator = SonosCoordinator()
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some Scene {
        Window("SonosFlow", id: "main") {
            MainSplitView(coordinator: coordinator)
                .onAppear {
                    appDelegate.coordinatorReference = coordinator
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()

            // Playback Menu
            CommandMenu("Playback") {
                let hasGroup = coordinator.selectedGroup != nil

                Button(coordinator.nowPlaying?.isPlaying == true ? "Pause" : "Play") {
                    Task { await coordinator.togglePlayPause() }
                }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(!hasGroup)

                Button("Next Track") {
                    Task { await coordinator.next() }
                }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .disabled(!hasGroup)

                Button("Previous Track") {
                    Task { await coordinator.previous() }
                }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .disabled(!hasGroup)

                Divider()

                Button("Volume Up") {
                    coordinator.stepVolume(delta: coordinator.settings.volumeDelta)
                }
                .keyboardShortcut(.upArrow, modifiers: .command)
                .disabled(!hasGroup)

                Button("Volume Down") {
                    coordinator.stepVolume(delta: -coordinator.settings.volumeDelta)
                }
                .keyboardShortcut(.downArrow, modifiers: .command)
                .disabled(!hasGroup)

                Button(coordinator.isMuted ? "Unmute" : "Mute") {
                    coordinator.toggleMute()
                }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
                .disabled(!hasGroup)

                Divider()

                Button(coordinator.isMiniPlayerMode ? "Close MiniPlayer" : "MiniPlayer Window") {
                    if coordinator.isMiniPlayerMode {
                        dismissWindow(id: "miniplayer")
                        openWindow(id: "main")
                    } else {
                        openWindow(id: "miniplayer")
                    }
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])

                if coordinator.capabilities.supportsFavorites {
                    Button("Browse Favorites...") {
                        coordinator.showingFavorites = true
                    }
                    .keyboardShortcut("f", modifiers: [.command, .shift])
                }

                if coordinator.capabilities.supportsAudioStreams {
                    Button("Play Audio Stream...") {
                        coordinator.showingStreamPlayer = true
                    }
                    .keyboardShortcut("u", modifiers: .command)
                }
            }

            // Queue Menu
            CommandMenu("Queue") {
                Button("Refresh Queue") {
                    Task { await coordinator.refreshQueue() }
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(!coordinator.capabilities.supportsQueue)

                Button("Rescan Network") {
                    Task { await coordinator.refreshAll(forceNetworkScan: true) }
                }
                .keyboardShortcut("r", modifiers: [.command, .option])

                Button("Reload MCP Server") {
                    Task { await coordinator.reloadServer() }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                if coordinator.capabilities.supportsQueueEdit {
                    Divider()

                    Button("Clear Queue...") {
                        coordinator.showingClearQueueConfirmation = true
                    }
                    .keyboardShortcut(.delete, modifiers: .command)
                    .disabled(coordinator.queueItems.isEmpty)
                }
            }

            // Rooms Menu
            CommandMenu("Rooms") {
                ForEach(Array(coordinator.groups.prefix(9).enumerated()), id: \.element.id) { index, group in
                    Button(action: {
                        Task { await coordinator.selectGroup(group) }
                    }) {
                        HStack {
                            Text(group.displayName)
                            if group.id == coordinator.selectedGroup?.id {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }

                if coordinator.groups.isEmpty {
                    Text("No rooms discovered")
                }
            }
        }

        #if os(macOS)
        Window("MiniPlayer", id: "miniplayer") {
            MiniPlayerView(coordinator: coordinator)
                .frame(minWidth: 320, maxWidth: 480, minHeight: 132, maxHeight: 132)
                .background(
                    WindowAccessor { window in
                        window.level = .floating
                        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                        window.isMovableByWindowBackground = true
                        window.titleVisibility = .hidden
                        window.titlebarAppearsTransparent = true
                        window.styleMask.insert(.fullSizeContentView)
                    }
                )
                .onAppear {
                    coordinator.isMiniPlayerMode = true
                }
                .onDisappear {
                    coordinator.isMiniPlayerMode = false
                }
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 360, height: 132)

        Settings {
            SettingsView(settings: coordinator.settings, coordinator: coordinator)
        }

        MenuBarExtra {
            MenuBarView(coordinator: coordinator)
        } label: {
            Image(systemName: coordinator.nowPlaying?.isPlaying == true ? "speaker.wave.3.fill" : "hifispeaker")
                .accessibilityLabel("SonosFlow")
        }
        .menuBarExtraStyle(.window)
        #endif
    }
}
