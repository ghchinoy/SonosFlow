import Foundation
import MediaPlayer
import AppKit

/// Sendable wrapper for handing an immutable NSImage to MediaPlayer's background artwork request queue.
private struct SendableArtworkImage: @unchecked Sendable {
    let image: NSImage
}

/// Bridges SonosFlow playback state to macOS Control Center and hardware media keys (F7, F8, F9).
@MainActor
public final class NowPlayingMediaManager {
    public static let shared = NowPlayingMediaManager()

    public var onPlay: (() async -> Void)?
    public var onPause: (() async -> Void)?
    public var onTogglePlayPause: (() async -> Void)?
    public var onNext: (() async -> Void)?
    public var onPrevious: (() async -> Void)?
    public var onSeekTime: ((Double) async -> Void)?

    private var isConfigured = false

    private init() {}

    /// Builds an `MPMediaItemArtwork` outside `@MainActor` isolation.
    ///
    /// `MPNowPlayingInfoCenter` invokes the `requestHandler` closure on an internal background queue
    /// (`*/accessQueue`). Creating the closure inside a `@MainActor` context in Swift 6 injects a
    /// `dispatch_assert_queue(main)` check that crashes with `SIGTRAP` when MediaPlayer serializes artwork.
    public nonisolated static func makeArtwork(for image: NSImage) -> MPMediaItemArtwork {
        let box = SendableArtworkImage(image: image)
        return MPMediaItemArtwork(boundsSize: image.size) { _ in
            box.image
        }
    }

    /// Registers a `MPRemoteCommand` target outside `@MainActor` isolation so MediaRemote may invoke
    /// the handler on any queue without tripping Swift 6's main-actor executor assertion.
    private nonisolated static func addNonIsolatedTarget(
        to command: MPRemoteCommand,
        action: @escaping @Sendable (MPRemoteCommandEvent) -> Void
    ) {
        command.isEnabled = true
        command.addTarget { event in
            action(event)
            return .success
        }
    }

    /// Registers remote commands for macOS Control Center and keyboard media keys.
    public func configureRemoteCommands() {
        guard !isConfigured else { return }
        isConfigured = true

        let center = MPRemoteCommandCenter.shared()

        // 1. Play
        Self.addNonIsolatedTarget(to: center.playCommand) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.onPlay?()
            }
        }

        // 2. Pause
        Self.addNonIsolatedTarget(to: center.pauseCommand) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.onPause?()
            }
        }

        // 3. Toggle Play/Pause (F8 key, headphone buttons)
        Self.addNonIsolatedTarget(to: center.togglePlayPauseCommand) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.onTogglePlayPause?()
            }
        }

        // 4. Next Track (F9 key)
        Self.addNonIsolatedTarget(to: center.nextTrackCommand) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.onNext?()
            }
        }

        // 5. Previous Track (F7 key)
        Self.addNonIsolatedTarget(to: center.previousTrackCommand) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.onPrevious?()
            }
        }

        // 6. Scrubbing / Position Change
        Self.addNonIsolatedTarget(to: center.changePlaybackPositionCommand) { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else { return }
            let targetTime = posEvent.positionTime
            Task { @MainActor [weak self] in
                await self?.onSeekTime?(targetTime)
            }
        }

        AppLogger.shared.log("MPRemoteCommandCenter hardware media keys configured", category: "MEDIA")
    }

    /// Updates macOS Control Center Now Playing widget and lock screen information.
    public func updateNowPlaying(
        title: String,
        artist: String?,
        album: String?,
        duration: Double,
        elapsed: Double,
        isPlaying: Bool,
        artwork: NSImage? = nil
    ) {
        var info: [String: Any] = [:]

        info[MPMediaItemPropertyTitle] = title
        if let artist = artist, !artist.isEmpty {
            info[MPMediaItemPropertyArtist] = artist
        }
        if let album = album, !album.isEmpty {
            info[MPMediaItemPropertyAlbumTitle] = album
        }

        if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
        }

        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0

        if let img = artwork {
            info[MPMediaItemPropertyArtwork] = Self.makeArtwork(for: img)
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : (duration > 0 ? .paused : .stopped)
    }

    /// Clears the Control Center Now Playing widget.
    public func clearNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }
}
