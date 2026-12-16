import Foundation

public protocol SonosServiceProtocol: Sendable {
    var client: MCPClient { get }
    func listSpeakers(refresh: Bool) async throws -> [SonosDevice]
    func getTopology(ip: String) async throws -> TopologyResult
    func getNowPlaying(ip: String) async throws -> NowPlayingResult
    func getQueue(ip: String, start: Int, count: Int) async throws -> QueueResult
    func control(ip: String, action: String, track: Int?, target: String?) async throws
    func play(ip: String) async throws
    func pause(ip: String) async throws
    func next(ip: String) async throws
    func previous(ip: String) async throws
    func seekTrack(ip: String, track: Int) async throws
    func setVolume(ip: String, volume: Int) async throws
    func adjustVolume(ip: String, delta: Int) async throws
    func listFavorites(ip: String) async throws -> [SonosFavorite]
    func playFavorite(ip: String, favoriteId: String) async throws
    func playStream(ip: String, url: String, title: String?) async throws
    func removeTrackFromQueue(ip: String, track: Int, count: Int) async throws
    func reorderQueue(ip: String, startingIndex: Int, numberOfTracks: Int, insertBefore: Int) async throws
    func reorderToPlayNext(ip: String, track: Int, count: Int) async throws
    func clearQueue(ip: String) async throws
    func setShuffle(ip: String, enabled: Bool) async throws
    func setRepeat(ip: String, mode: String) async throws
    func setCrossfade(ip: String, enabled: Bool) async throws
}

public extension SonosServiceProtocol {
    func listSpeakers(refresh: Bool = false) async throws -> [SonosDevice] {
        try await listSpeakers(refresh: refresh)
    }

    func getQueue(ip: String, start: Int = 0, count: Int = 100) async throws -> QueueResult {
        try await getQueue(ip: ip, start: start, count: count)
    }

    func control(ip: String, action: String, track: Int? = nil, target: String? = nil) async throws {
        try await control(ip: ip, action: action, track: track, target: target)
    }

    func playStream(ip: String, url: String, title: String? = nil) async throws {
        try await playStream(ip: ip, url: url, title: title)
    }

    func removeTrackFromQueue(ip: String, track: Int, count: Int = 1) async throws {
        try await removeTrackFromQueue(ip: ip, track: track, count: count)
    }

    func reorderQueue(ip: String, startingIndex: Int, numberOfTracks: Int = 1, insertBefore: Int) async throws {
        try await reorderQueue(ip: ip, startingIndex: startingIndex, numberOfTracks: numberOfTracks, insertBefore: insertBefore)
    }

    func reorderToPlayNext(ip: String, track: Int, count: Int = 1) async throws {
        try await reorderToPlayNext(ip: ip, track: track, count: count)
    }
}

public final class SonosService: SonosServiceProtocol, Sendable {
    public let client: MCPClient

    public init(client: MCPClient = MCPClient()) {
        self.client = client
    }

    public func listSpeakers(refresh: Bool = false) async throws -> [SonosDevice] {
        let args: [String: Any] = ["refresh": refresh]
        let res = try await client.callToolDecoded(name: "sonos_list_speakers", arguments: args, as: ListSpeakersResult.self)
        return res.speakers
    }

    public func getTopology(ip: String) async throws -> TopologyResult {
        let args: [String: Any] = ["ip": ip]
        return try await client.callToolDecoded(name: "sonos_get_topology", arguments: args, as: TopologyResult.self)
    }

    public func getNowPlaying(ip: String) async throws -> NowPlayingResult {
        let args: [String: Any] = ["ip": ip]
        return try await client.callToolDecoded(name: "sonos_get_now_playing", arguments: args, as: NowPlayingResult.self)
    }

    public func getQueue(ip: String, start: Int = 0, count: Int = 100) async throws -> QueueResult {
        let args: [String: Any] = [
            "ip": ip,
            "start": start,
            "count": count
        ]
        return try await client.callToolDecoded(name: "sonos_get_queue", arguments: args, as: QueueResult.self)
    }

    public func control(ip: String, action: String, track: Int? = nil, target: String? = nil) async throws {
        var args: [String: Any] = [
            "ip": ip,
            "action": action
        ]
        if let track = track {
            args["track"] = track
        }
        if let target = target {
            args["target"] = target
        }
        try await client.callToolVoid(name: "sonos_control", arguments: args)
    }

    public func seekTrack(ip: String, track: Int) async throws {
        try await control(ip: ip, action: "seek_track", track: track)
    }

    public func play(ip: String) async throws {
        try await control(ip: ip, action: "play")
    }

    public func pause(ip: String) async throws {
        try await control(ip: ip, action: "pause")
    }

    public func next(ip: String) async throws {
        try await control(ip: ip, action: "next")
    }

    public func previous(ip: String) async throws {
        try await control(ip: ip, action: "previous")
    }

    public func setVolume(ip: String, volume: Int) async throws {
        let args: [String: Any] = [
            "ip": ip,
            "volume": max(0, min(100, volume))
        ]
        try await client.callToolVoid(name: "sonos_set_volume", arguments: args)
    }

    public func adjustVolume(ip: String, delta: Int) async throws {
        let args: [String: Any] = [
            "ip": ip,
            "delta": delta
        ]
        try await client.callToolVoid(name: "sonos_set_volume", arguments: args)
    }

    public func listFavorites(ip: String) async throws -> [SonosFavorite] {
        let args: [String: Any] = ["ip": ip]
        let res = try await client.callToolDecoded(name: "sonos_list_favorites", arguments: args, as: ListFavoritesResult.self)
        return res.favorites
    }

    public func playFavorite(ip: String, favoriteId: String) async throws {
        let args: [String: Any] = [
            "ip": ip,
            "favorite_id": favoriteId
        ]
        try await client.callToolVoid(name: "sonos_play_favorite", arguments: args)
    }

    public func playStream(ip: String, url: String, title: String? = nil) async throws {
        var args: [String: Any] = [
            "ip": ip,
            "url": url
        ]
        if let t = title, !t.isEmpty {
            args["title"] = t
        }
        try await client.callToolVoid(name: "sonos_play_stream", arguments: args)
    }

    // MARK: - Queue Mutations (Pure MCP: sonos_queue_edit)

    public func removeTrackFromQueue(ip: String, track: Int, count: Int = 1) async throws {
        let args: [String: Any] = [
            "ip": ip,
            "action": "remove",
            "track": track,
            "count": count
        ]
        try await client.callToolVoid(name: "sonos_queue_edit", arguments: args)
    }

    public func reorderQueue(
        ip: String,
        startingIndex: Int,
        numberOfTracks: Int = 1,
        insertBefore: Int
    ) async throws {
        let args: [String: Any] = [
            "ip": ip,
            "action": "reorder",
            "track": startingIndex,
            "count": numberOfTracks,
            "insert_before": insertBefore
        ]
        try await client.callToolVoid(name: "sonos_queue_edit", arguments: args)
    }

    public func reorderToPlayNext(
        ip: String,
        track: Int,
        count: Int = 1
    ) async throws {
        let args: [String: Any] = [
            "ip": ip,
            "action": "reorder",
            "track": track,
            "count": count,
            "as_next": true
        ]
        try await client.callToolVoid(name: "sonos_queue_edit", arguments: args)
    }

    public func clearQueue(ip: String) async throws {
        let args: [String: Any] = [
            "ip": ip,
            "action": "clear"
        ]
        try await client.callToolVoid(name: "sonos_queue_edit", arguments: args)
    }

    // MARK: - Queue Playback Modes (control-bjv via sonos_queue_edit)

    public func setShuffle(ip: String, enabled: Bool) async throws {
        let args: [String: Any] = [
            "ip": ip,
            "action": "shuffle",
            "enabled": enabled
        ]
        try await client.callToolVoid(name: "sonos_queue_edit", arguments: args)
    }

    public func setRepeat(ip: String, mode: String) async throws {
        let args: [String: Any] = [
            "ip": ip,
            "action": "repeat",
            "repeat_mode": mode
        ]
        try await client.callToolVoid(name: "sonos_queue_edit", arguments: args)
    }

    public func setCrossfade(ip: String, enabled: Bool) async throws {
        let args: [String: Any] = [
            "ip": ip,
            "action": "crossfade",
            "enabled": enabled
        ]
        try await client.callToolVoid(name: "sonos_queue_edit", arguments: args)
    }
}
