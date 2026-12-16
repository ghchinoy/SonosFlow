import SwiftUI
import AppKit

public struct SettingsView: View {
    public let settings: AppSettings
    public let coordinator: SonosCoordinator

    public init(settings: AppSettings, coordinator: SonosCoordinator) {
        self.settings = settings
        self.coordinator = coordinator
    }

    public var body: some View {
        TabView {
            EngineSettingsTab(settings: settings, coordinator: coordinator)
                .tabItem {
                    Label("Engine", systemImage: "cpu")
                }

            GeneralSettingsTab(settings: settings)
                .tabItem {
                    Label("General", systemImage: "slider.horizontal.3")
                }

            CacheAndLogsSettingsTab()
                .tabItem {
                    Label("Cache & Logs", systemImage: "internaldrive")
                }
        }
        .frame(width: 560, height: 470)
    }
}

private struct EngineSettingsTab: View {
    let settings: AppSettings
    let coordinator: SonosCoordinator

    @State private var pingMessage: String? = nil
    @State private var isPinging: Bool = false
    @State private var cloudPingMessage: String? = nil
    @State private var isCloudPinging: Bool = false
    @State private var isSigningIn: Bool = false
    @State private var cloudToken: CloudToken? = nil
    @State private var isBinaryUpdatedOnDisk: Bool = false
    @State private var resolvedBinaryPath: String = ""

    var body: some View {
        @Bindable var bindableSettings = settings

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Control Engine Picker
                VStack(alignment: .leading, spacing: 8) {
                    Text("Sonos Control Engine")
                        .font(.subheadline.weight(.semibold))

                    Picker("Control Engine", selection: Binding(
                        get: { settings.controlEngine },
                        set: { newEngine in
                            Task {
                                await coordinator.switchEngine(to: newEngine)
                                cloudToken = await Task.detached(priority: .utility) {
                                    CloudTokenStorage.shared.loadToken()
                                }.value
                            }
                        }
                    )) {
                        ForEach(ControlEngine.allCases) { engine in
                            Text(engine.title).tag(engine)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(settings.controlEngine.subtitle)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                Divider()

                if settings.controlEngine == .local {
                    localEngineSection(binaryPath: $bindableSettings.mcpBinaryPath)
                } else {
                    cloudEngineSection
                }

                Divider()

                capabilitiesSection
            }
            .padding(20)
        }
        .task {
            cloudToken = await Task.detached(priority: .utility) {
                CloudTokenStorage.shared.loadToken()
            }.value
            if let local = coordinator.backend as? LocalHomectlBackend {
                isBinaryUpdatedOnDisk = await local.service.client.isBinaryNewerOnDisk()
            }
        }
        .task(id: settings.mcpBinaryPath) {
            let configured = settings.mcpBinaryPath
            resolvedBinaryPath = await Task.detached(priority: .utility) {
                AppSettings.resolveMcpBinaryPath(configuredPath: configured)
            }.value
        }
    }

    private func localEngineSection(binaryPath: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Local homectl MCP Server")
                .font(.subheadline.weight(.semibold))

            HStack {
                TextField("/path/to/homectl/bin/mcp-sonos", text: binaryPath)
                    .textFieldStyle(.roundedBorder)

                Button("Browse...") {
                    browseForBinary()
                }

                Button(action: testConnection) {
                    if isPinging {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text("Test")
                    }
                }
                .disabled(isPinging)

                Button("Restart") {
                    Task {
                        await coordinator.reloadServer()
                    }
                }
                .help("Restart Sonos MCP Server (⌘⇧R)")
            }

            Text("Effective Path: \(resolvedBinaryPath.isEmpty ? settings.mcpBinaryPath : resolvedBinaryPath)")
                .font(.caption2)
                .foregroundColor(.secondary)

            if isBinaryUpdatedOnDisk {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .foregroundColor(.orange)
                        .font(.caption)
                    Text("New binary build detected on disk. Restart to apply.")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }

            if let ping = pingMessage {
                Text(ping)
                    .font(.caption)
                    .foregroundColor(ping.starts(with: "✅") ? .green : .red)
            }
        }
    }

    private var cloudEngineSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Official Sonos 27mcp Cloud Account")
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 12) {
                if let token = cloudToken, token.isValid {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Signed In with Sonos Account")
                            .font(.subheadline.weight(.medium))
                        Text("Client ID: \(token.clientID.prefix(20))...")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button(action: testCloudConnection) {
                        if isCloudPinging {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("Test Connection")
                        }
                    }
                    .disabled(isCloudPinging)

                    Button("Sign Out") {
                        cloudToken = nil
                        Task {
                            await Task.detached(priority: .utility) {
                                CloudTokenStorage.shared.clearToken()
                            }.value
                            await coordinator.reloadServer()
                        }
                    }
                    .buttonStyle(.bordered)
                } else {
                    Image(systemName: "person.crop.circle.badge.exclamationmark")
                        .foregroundColor(.orange)
                        .font(.title3)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Authentication Required")
                            .font(.subheadline.weight(.medium))
                        Text("Sign in with your Sonos credentials in the browser.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button(action: signInWithSonos) {
                        if isSigningIn {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("Sign In with Sonos...")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSigningIn)
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            if let ping = cloudPingMessage {
                Text(ping)
                    .font(.caption)
                    .foregroundColor(ping.starts(with: "✅") ? .green : .red)
            }
        }
    }

    private var capabilitiesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Active Server Capabilities")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(coordinator.capabilities.rawToolNames.count) Tools Registered")
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.12))
                    .clipShape(Capsule())
            }

            VStack(spacing: 6) {
                capabilityRow(title: "Transport & Playback", supported: true, detail: "Play, Pause, Skip, Seek")
                capabilityRow(title: "Volume & Mute Control", supported: coordinator.capabilities.supportsVolumeControl, detail: "Master & Member Slider")
                capabilityRow(title: "Sonos Favorites", supported: coordinator.capabilities.supportsFavorites, detail: "Pinned Household Favorites")
                capabilityRow(title: "Full Playback Queue Management", supported: coordinator.capabilities.supportsQueue, detail: coordinator.capabilities.supportsQueue ? "Direct Q:0 reordering & deletions" : "Unsupported (Single Up Next card)")
                capabilityRow(title: "Direct Audio Stream Player (⌘U)", supported: coordinator.capabilities.supportsAudioStreams, detail: coordinator.capabilities.supportsAudioStreams ? "Local UPnP stream playback" : "Unsupported on official cloud")
            }
            .padding(10)
            .background(Color.primary.opacity(0.03))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func capabilityRow(title: String, supported: Bool, detail: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: supported ? "checkmark.circle.fill" : "xmark.circle")
                .foregroundColor(supported ? .green : .secondary.opacity(0.6))
                .font(.caption)

            Text(title)
                .font(.caption.weight(.medium))
                .foregroundColor(supported ? .primary : .secondary)

            Spacer()

            Text(detail)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private func browseForBinary() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            settings.mcpBinaryPath = url.path
        }
    }

    private func testConnection() {
        isPinging = true
        pingMessage = nil
        Task {
            let configured = settings.mcpBinaryPath
            let path = await Task.detached(priority: .utility) {
                AppSettings.resolveMcpBinaryPath(configuredPath: configured)
            }.value
            resolvedBinaryPath = path
            let client = MCPClient()
            do {
                let (info, tools) = try await client.initializeAndVerify(binaryPath: path)
                await client.stop()
                pingMessage = "✅ Connected to \(info.name) (\(tools.count) tools)"
            } catch {
                pingMessage = "❌ Error: \(error.localizedDescription)"
            }
            isPinging = false
        }
    }

    private func signInWithSonos() {
        isSigningIn = true
        cloudPingMessage = nil
        Task {
            let client = CloudMCPClient()
            do {
                let token = try await client.authenticate()
                self.cloudToken = token
                cloudPingMessage = "✅ Successfully authorized with Sonos!"
                await coordinator.reloadServer()
            } catch {
                cloudPingMessage = "❌ Authorization failed: \(error.localizedDescription)"
            }
            isSigningIn = false
        }
    }

    private func testCloudConnection() {
        isCloudPinging = true
        cloudPingMessage = nil
        Task {
            let client = CloudMCPClient()
            do {
                let (info, tools) = try await client.initialize()
                cloudPingMessage = "✅ Connected to \(info.name) (\(tools.count) tools)"
            } catch {
                cloudPingMessage = "❌ Error: \(error.localizedDescription)"
            }
            isCloudPinging = false
        }
    }
}

private struct GeneralSettingsTab: View {
    let settings: AppSettings

    var body: some View {
        @Bindable var bindableSettings = settings

        Form {
            Section("Playback & Polling") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Polling Interval")
                        Spacer()
                        Text("\(Int(settings.pollingInterval)) seconds")
                            .foregroundColor(.secondary)
                    }
                    Slider(value: $bindableSettings.pollingInterval, in: 2.0...10.0, step: 1.0)
                        .controlSize(.small)
                }

                Stepper(
                    "Volume Step Delta: \(settings.volumeDelta)%",
                    value: $bindableSettings.volumeDelta,
                    in: 1...15
                )
            }

            Section("About") {
                LabeledContent("Version", value: AppVersion.displayString)
            }
        }
        .formStyle(.grouped)
        .padding(10)
    }
}

private struct CacheAndLogsSettingsTab: View {
    @State private var recentLogs: String = ""
    @State private var cacheBytes: Int64 = 0
    @State private var cacheCount: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Album Artwork Disk Cache
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Album Artwork Disk Cache")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Reveal in Finder") {
                        Task { await ArtworkCache.shared.revealInFinder() }
                    }
                    .font(.caption)

                    Button("Clear Cache") {
                        Task {
                            await ArtworkCache.shared.clearAllCache()
                            await refreshCacheStats()
                        }
                    }
                    .font(.caption)
                }

                HStack {
                    Text("Storage Used:")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(cacheBytes.formatted(.byteCount(style: .file))) (\(cacheCount) cover\(cacheCount == 1 ? "" : "s"))")
                        .font(.subheadline.weight(.medium))
                }

                Text("Cached images are stored in ~/Library/Caches/com.sonosflow.app/Artwork/ for instant offline cover art rendering.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Divider()

            // Diagnostics & Logs
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Diagnostics & Logs")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Reveal Log") {
                        AppLogger.shared.revealLogInFinder()
                    }
                    .font(.caption)

                    Button("Refresh Logs") {
                        Task {
                            recentLogs = await AppLogger.shared.getRecentLogsAsync(maxLines: 80)
                        }
                    }
                    .font(.caption)
                }

                ScrollView {
                    Text(recentLogs.isEmpty ? "No recent logs." : recentLogs)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .frame(maxHeight: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(20)
        .task {
            recentLogs = await AppLogger.shared.getRecentLogsAsync(maxLines: 80)
            await refreshCacheStats()
        }
    }

    private func refreshCacheStats() async {
        let stats = await ArtworkCache.shared.calculateDiskUsage()
        self.cacheBytes = stats.bytes
        self.cacheCount = stats.count
    }
}
