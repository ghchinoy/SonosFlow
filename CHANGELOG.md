# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and [Common Changelog](https://common-changelog.org/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.0] - 2026-12-15

### Added
- Single-source app versioning (`VERSION`, `AppVersion`, `CFBundleShortVersionString`, `CFBundleVersion`, MCP `clientInfo.version`, and Settings About display).
- Dedicated native macOS `MiniPlayer` `Window` scene (`⌘⇧M`) and declarative menu bar shortcuts (`⌘⇧M`, `⌘⇧F`, `⌘⌥R`) that no longer hijack system `⌘M`/`⌘F`/`⌘R` shortcuts.
- macOS Local Network privacy integration (`NSLocalNetworkUsageDescription`, `_sonos._tcp` Bonjour entry, `LocalNetworkPermissionTrigger`, and automatic `Apple Development` / `Developer ID` code signing in `scripts/build_app.sh` so privacy grants persist across rebuilds).
- Actionable Local Network block detection with a direct System Settings link, stale-IP auto-rescan, and exponential discovery polling backoff when speakers are unreachable.
- Per-player volume controls for official Sonos 27mcp cloud groups and persistent `MenuBarExtra` visibility when closing the main window.
- Explicit JSON Schema `enum` capability introspection aligned with `homectl` v0.3.0 / v0.4.0 (`control-59l`, `control-wqo`) and macOS Swift CI workflow on GitHub Actions.
- Expanded offline unit test suite to 50 isolated tests covering discovery failover, null-safe decoding, schema introspection, security invariants, off-main MediaPlayer artwork serialization, and version lockstep.

### Changed
- **Performance:** Migrated `SonosCoordinator` and `AppSettings` to Swift `@Observable`, memoized `QueueListView` search filtering, and parallelized speaker discovery and member-volume polling with `withTaskGroup`.
- Upgraded package manifest to Swift 6 language mode (`swift-tools-version: 6.0`) and converted `SonosService` to a `Sendable` reference type.
- Redesigned `SettingsView` into a native macOS tabbed preferences window (`Engine`, `General`, `Cache & Logs`).
- Moved `AppLogger` file writes, `ArtworkCache` disk initialization, Keychain lookups, and binary path checks off `@MainActor` to improve launch responsiveness and UI smoothness.

### Fixed
- **Crash:** Isolated `MPMediaItemArtwork` request handlers and `MPRemoteCommand.addTarget` callbacks off `@MainActor` to prevent Swift 6 `SIGTRAP` crashes when `MPNowPlayingInfoCenter` serializes artwork on its background `accessQueue`.
- Handled null JSON arrays in topology/queue responses and legacy `sonos_cache.json` `IsRenderer` zero-values with automatic metadata rescan.
- Cancelled pending `MCPClient` timeout tasks and member-volume debounce tasks on shutdown and reconnect to prevent leaked tasks.

### Security
- Hardened Sonos 27mcp OAuth loopback flow with CSRF `state` verification, Keychain-only token storage (purging legacy `UserDefaults` entries), strict App Transport Security (`NSAllowsArbitraryLoads = false`, `NSAllowsLocalNetworking = true`), and hardened build scripts.
- Upgraded Starlight/Astro documentation dependencies (`astro` 7.5.2, `@astrojs/starlight` 0.43.3, `sharp` 0.35.6) and pinned `css-what >= 8.1.0` via `docs/pnpm-workspace.yaml` to clear all reported npm advisories.

## [1.0.0] - 2026-09-26

_Initial release._

### Added
- Native macOS SwiftUI Sonos controller supporting dual backends: local `homectl` `mcp-sonos` (STDIO) and official hosted Sonos `27mcp` cloud (Streamable HTTP + OAuth 2.1 PKCE) with dynamic capability gating via `tools/list`.
- Speaker room sidebar, multi-page queue browser with pagination and optimistic queue editing, favorites picker, shuffle/repeat controls, audio stream player, and saved radio presets.
- macOS system integration including `MenuBarExtra`, Dock menu controls, hardware media key / Now Playing center integration, and offline disk-cached album artwork.
- Standalone `.app` bundle builder (`make app`, `make install`) and Astro Starlight documentation site deployed to GitHub Pages.

[Unreleased]: https://github.com/ghchinoy/SonosFlow/compare/v1.1.0...HEAD
[1.1.0]: https://github.com/ghchinoy/SonosFlow/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/ghchinoy/SonosFlow/releases/tag/v1.0.0
