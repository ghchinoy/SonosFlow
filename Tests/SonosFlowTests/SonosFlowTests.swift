import XCTest
@testable import SonosFlowKit

final class SonosFlowTests: XCTestCase {

    // MARK: - Topology Models & Group Resolution

    func testTopologyDecoding() throws {
        let json = """
        {
            "count": 2,
            "groups": [
                {
                    "id": "RINCON_MOVE:1",
                    "coordinator_uuid": "RINCON_MOVE",
                    "is_pair": false,
                    "members": [
                        {
                            "uuid": "RINCON_MOVE",
                            "room_name": "Move 2",
                            "ip": "192.168.4.120",
                            "is_coordinator": true
                        }
                    ]
                },
                {
                    "id": "RINCON_OFFICE:2",
                    "coordinator_uuid": "RINCON_OFFICE_L",
                    "is_pair": true,
                    "members": [
                        {
                            "uuid": "RINCON_OFFICE_L",
                            "room_name": "Office",
                            "ip": "192.168.4.99",
                            "is_coordinator": true
                        },
                        {
                            "uuid": "RINCON_OFFICE_R",
                            "room_name": "Office",
                            "ip": "192.168.4.98",
                            "is_coordinator": false,
                            "invisible": true
                        }
                    ]
                }
            ]
        }
        """

        let data = json.data(using: .utf8)!
        let topology = try JSONDecoder().decode(TopologyResult.self, from: data)

        XCTAssertEqual(topology.count, 2)
        XCTAssertEqual(topology.groups.count, 2)

        let moveGroup = topology.groups[0]
        XCTAssertEqual(moveGroup.displayName, "Move 2")
        XCTAssertEqual(moveGroup.coordinatorIP, "192.168.4.120")
        XCTAssertFalse(moveGroup.isPair)
        XCTAssertEqual(moveGroup.subtitle, "Standalone")

        let officeGroup = topology.groups[1]
        XCTAssertEqual(officeGroup.displayName, "Office")
        XCTAssertEqual(officeGroup.coordinatorIP, "192.168.4.99")
        XCTAssertTrue(officeGroup.isPair)
        XCTAssertEqual(officeGroup.subtitle, "Stereo Pair (2 speakers)")
    }

    // MARK: - Queue Result Decoding

    func testQueueResultDecoding() throws {
        let json = """
        {
            "items": [
                {
                    "position": 1,
                    "track_id": "Q:0/1",
                    "title": "Poison",
                    "artist": "Alice Cooper",
                    "album": "Trash",
                    "uri": "x-sonos-http:track1.mp3",
                    "album_art_uri": "/getaa?s=1&u=track1",
                    "duration": "0:04:29"
                },
                {
                    "position": 2,
                    "track_id": "Q:0/2",
                    "title": "Bed of Nails",
                    "artist": "Alice Cooper",
                    "album": "Trash",
                    "uri": "x-sonos-http:track2.mp3",
                    "album_art_uri": "https://images.example.com/art2.jpg",
                    "duration": "0:04:20"
                }
            ],
            "returned": 2,
            "total_matches": 2,
            "start_index": 0
        }
        """

        let data = json.data(using: .utf8)!
        let result = try JSONDecoder().decode(QueueResult.self, from: data)

        XCTAssertEqual(result.returned, 2)
        XCTAssertEqual(result.totalMatches, 2)
        XCTAssertEqual(result.items.count, 2)

        let track1 = result.items[0]
        XCTAssertEqual(track1.position, 1)
        XCTAssertEqual(track1.title, "Poison")
        XCTAssertEqual(track1.artist, "Alice Cooper")
        XCTAssertEqual(track1.album, "Trash")

        let resolvedURL1 = track1.resolvedAlbumArtURL(coordinatorIP: "192.168.4.120")
        XCTAssertEqual(resolvedURL1?.absoluteString, "http://192.168.4.120:1400/getaa?s=1&u=track1")

        let track2 = result.items[1]
        let resolvedURL2 = track2.resolvedAlbumArtURL(coordinatorIP: "192.168.4.120")
        XCTAssertEqual(resolvedURL2?.absoluteString, "https://images.example.com/art2.jpg")
    }

    // MARK: - Now Playing & Time Parsing

    func testNowPlayingCalculations() throws {
        let json = """
        {
            "ip": "192.168.4.120",
            "state": "PLAYING",
            "volume": 25,
            "title": "Poison",
            "artist": "Alice Cooper",
            "album": "Trash",
            "duration": "0:04:00",
            "progress": "0:01:00",
            "queue_length": 10
        }
        """

        let data = json.data(using: .utf8)!
        let np = try JSONDecoder().decode(NowPlayingResult.self, from: data)

        XCTAssertTrue(np.isPlaying)
        XCTAssertFalse(np.isPaused)
        XCTAssertFalse(np.isStopped)
        XCTAssertEqual(np.displayTitle, "Poison")
        XCTAssertEqual(np.displaySubtitle, "Alice Cooper — Trash")
        XCTAssertEqual(np.durationSeconds, 240.0)
        XCTAssertEqual(np.progressSeconds, 60.0)
        XCTAssertEqual(np.progressFraction, 0.25, accuracy: 0.001)
    }

    func testDurationParsing() {
        XCTAssertEqual(parseDurationSeconds("0:04:29"), 269.0)
        XCTAssertEqual(parseDurationSeconds("1:02:15"), 3735.0)
        XCTAssertEqual(parseDurationSeconds("02:30"), 150.0)
        XCTAssertEqual(parseDurationSeconds("45"), 45.0)
        XCTAssertEqual(parseDurationSeconds(nil), 0.0)
        XCTAssertEqual(parseDurationSeconds(""), 0.0)
    }

    // MARK: - Favorites Resolution

    func testFavoritesDecoding() throws {
        let json = """
        {
            "count": 1,
            "favorites": [
                {
                    "id": "FV:2/4",
                    "title": "Heather's holiday music",
                    "type": "object.itemobject.item.sonos-favorite",
                    "album_art_uri": "https://yt3.googleusercontent.com/art.png",
                    "description": "YouTube Music"
                }
            ]
        }
        """

        let data = json.data(using: .utf8)!
        let res = try JSONDecoder().decode(ListFavoritesResult.self, from: data)

        XCTAssertEqual(res.count, 1)
        let fav = res.favorites[0]
        XCTAssertEqual(fav.title, "Heather's holiday music")
        XCTAssertEqual(fav.description, "YouTube Music")
        XCTAssertEqual(fav.resolvedAlbumArtURL(coordinatorIP: "192.168.4.120")?.absoluteString, "https://yt3.googleusercontent.com/art.png")
    }

    // MARK: - MCP Decoding Resilience

    func testMCPDecodingFallback() throws {
        // Test decoding from structuredContent
        let structuredPayload: [String: Any] = [
            "structuredContent": [
                "count": 1,
                "groups": [
                    [
                        "id": "GRP1",
                        "coordinator_uuid": "U1",
                        "is_pair": false,
                        "members": [
                            [
                                "uuid": "U1",
                                "room_name": "Living Room",
                                "ip": "192.168.1.50",
                                "is_coordinator": true
                            ]
                        ]
                    ]
                ]
            ]
        ]

        let decoded1 = try MCPClient.decodeResult(structuredPayload, as: TopologyResult.self)
        XCTAssertEqual(decoded1.count, 1)
        XCTAssertEqual(decoded1.groups.first?.displayName, "Living Room")

        // Test decoding from content array text
        let contentPayload: [String: Any] = [
            "content": [
                ["type": "text", "text": "Found 1 Sonos zone group(s)"],
                ["type": "text", "text": "{\"count\":1,\"groups\":[{\"id\":\"GRP2\",\"coordinator_uuid\":\"U2\",\"is_pair\":false,\"members\":[{\"uuid\":\"U2\",\"room_name\":\"Bedroom\",\"ip\":\"192.168.1.51\",\"is_coordinator\":true}]}]}"]
            ]
        ]

        let decoded2 = try MCPClient.decodeResult(contentPayload, as: TopologyResult.self)
        XCTAssertEqual(decoded2.count, 1)
        XCTAssertEqual(decoded2.groups.first?.displayName, "Bedroom")
    }

    // MARK: - Disk Artwork Cache Tests

    func testArtworkCacheDiskStorage() async throws {
        let testURL = URL(string: "http://192.168.4.120:1400/getaa?s=1&u=test-track")!
        let fileURL = await ArtworkCache.shared.diskFileURL(for: testURL)

        XCTAssertTrue(fileURL.path.hasSuffix(".jpg"))
        XCTAssertTrue(fileURL.path.contains("com.sonosflow.app/Artwork"))

        let stats = await ArtworkCache.shared.calculateDiskUsage()
        XCTAssertGreaterThanOrEqual(stats.bytes, 0)
        XCTAssertGreaterThanOrEqual(stats.count, 0)
    }

    // MARK: - Queue Mutation Logic Tests

    func testQueueReorderingLogic() {
        var queue = [
            QueueItem(position: 1, trackID: "Q:0/1", title: "Track A", artist: "Artist A"),
            QueueItem(position: 2, trackID: "Q:0/2", title: "Track B", artist: "Artist B"),
            QueueItem(position: 3, trackID: "Q:0/3", title: "Track C", artist: "Artist C")
        ]

        // Move first item (Track A) to after Track C (index 3)
        queue.move(fromOffsets: IndexSet(integer: 0), toOffset: 3)

        XCTAssertEqual(queue[0].title, "Track B")
        XCTAssertEqual(queue[1].title, "Track C")
        XCTAssertEqual(queue[2].title, "Track A")
    }

    func testQueueRemovalLogic() {
        var queue = [
            QueueItem(position: 1, trackID: "Q:0/1", title: "Track A", artist: "Artist A"),
            QueueItem(position: 2, trackID: "Q:0/2", title: "Track B", artist: "Artist B"),
            QueueItem(position: 3, trackID: "Q:0/3", title: "Track C", artist: "Artist C")
        ]

        // Remove Track B
        queue.removeAll(where: { $0.trackID == "Q:0/2" })

        XCTAssertEqual(queue.count, 2)
        XCTAssertEqual(queue[0].title, "Track A")
        XCTAssertEqual(queue[1].title, "Track C")
    }

    func testMCPToolCheck() async {
        let client = MCPClient()
        let hasNonExistent = await client.hasTool("non_existent_tool")
        XCTAssertFalse(hasNonExistent)
    }

    func testQueueEditPayloads() {
        let removeArgs: [String: Any] = [
            "ip": "192.168.4.120",
            "action": "remove",
            "track": 2,
            "count": 1
        ]
        XCTAssertEqual(removeArgs["action"] as? String, "remove")
        XCTAssertEqual(removeArgs["track"] as? Int, 2)

        let reorderArgs: [String: Any] = [
            "ip": "192.168.4.120",
            "action": "reorder",
            "track": 3,
            "count": 1,
            "insert_before": 1
        ]
        XCTAssertEqual(reorderArgs["action"] as? String, "reorder")
        XCTAssertEqual(reorderArgs["insert_before"] as? Int, 1)

        let playNextArgs: [String: Any] = [
            "ip": "192.168.4.120",
            "action": "reorder",
            "track": 4,
            "count": 1,
            "as_next": true
        ]
        XCTAssertEqual(playNextArgs["as_next"] as? Bool, true)

        let clearArgs: [String: Any] = [
            "ip": "192.168.4.120",
            "action": "clear"
        ]
        XCTAssertEqual(clearArgs["action"] as? String, "clear")
    }

    func testPrioritizeSeedSpeakers() {
        let speakers = [
            SonosDevice(name: "Move 2", ip: "192.168.4.120", rinconID: "R1", modelName: "Sonos Move 2"),
            SonosDevice(name: "Office", ip: "192.168.4.99", rinconID: "R2", modelName: "Sonos Play:1"),
            SonosDevice(name: "TV Room", ip: "192.168.4.100", rinconID: "R3", modelName: "Sonos Arc"),
            SonosDevice(name: "Roam", ip: "192.168.4.150", rinconID: "R4", modelName: "Sonos Roam"),
            SonosDevice(name: "Whole House", ip: "192.168.4.101", rinconID: "R5", modelName: "Sonos Port")
        ]

        // 1. Without active coordinator
        let sorted = SonosCoordinator.prioritizeSeedSpeakers(speakers: speakers, activeCoordinatorIP: nil)
        // Stationary speakers should come before Move and Roam
        XCTAssertEqual(sorted.prefix(3), ["192.168.4.99", "192.168.4.100", "192.168.4.101"])
        XCTAssertEqual(sorted.suffix(2), ["192.168.4.120", "192.168.4.150"])

        // 2. With active coordinator specified (even if Move), it should be first
        let sortedWithActive = SonosCoordinator.prioritizeSeedSpeakers(speakers: speakers, activeCoordinatorIP: "192.168.4.100")
        XCTAssertEqual(sortedWithActive.first, "192.168.4.100")
    }

    func testQueueFilteringPreservesPositions() {
        let items = [
            QueueItem(position: 1, trackID: "Q:0/1", title: "Poison", artist: "Alice Cooper"),
            QueueItem(position: 16, trackID: "Q:0/16", title: "White Horses", artist: "Wolf Alice"),
            QueueItem(position: 33, trackID: "Q:0/33", title: "Sound of da Police", artist: "KRS-One"),
            QueueItem(position: 50, trackID: "Q:0/50", title: "Shake It Off", artist: "Taylor Swift")
        ]

        // Filter for "ce"
        let filtered = items.filter { item in
            item.title.localizedCaseInsensitiveContains("ce") || item.artist.localizedCaseInsensitiveContains("ce")
        }

        XCTAssertEqual(filtered.count, 3)
        // Verify positions remain their true queue position
        XCTAssertEqual(filtered.map(\.position), [1, 16, 33])
    }

    func testSavedStreamPresets() {
        XCTAssertFalse(SavedStream.curatedPresets.isEmpty)
        for preset in SavedStream.curatedPresets {
            XCTAssertFalse(preset.title.isEmpty)
            XCTAssertTrue(preset.url.hasPrefix("http://") || preset.url.hasPrefix("https://"))
        }
    }

    @MainActor
    func testRecentStreamsPersistence() {
        let settings = AppSettings(defaults: UserDefaults(suiteName: "TestDefaults")!)
        let s1 = SavedStream(title: "Stream 1", url: "https://example.com/1.mp3")
        let s2 = SavedStream(title: "Stream 2", url: "https://example.com/2.mp3")

        settings.addRecentStream(s1)
        settings.addRecentStream(s2)
        settings.addRecentStream(s1) // duplicate should move to top

        XCTAssertEqual(settings.recentStreams.first?.url, s1.url)
        XCTAssertEqual(settings.recentStreams.count, 2)
    }

    @MainActor
    func testCustomPresetsPersistence() {
        let defaults = UserDefaults(suiteName: "CustomPresetTestDefaults")!
        defaults.removePersistentDomain(forName: "CustomPresetTestDefaults")
        let settings = AppSettings(defaults: defaults)

        let custom = SavedStream(title: "My Station", url: "https://radio.example.com/stream", genre: "Custom Radio")
        settings.addCustomPreset(custom)

        XCTAssertEqual(settings.customPresets.count, 1)
        XCTAssertEqual(settings.customPresets.first?.title, "My Station")
        XCTAssertTrue(settings.allPresets.contains(where: { $0.url == custom.url }))

        settings.removeCustomPreset(id: custom.id)
        XCTAssertEqual(settings.customPresets.count, 0)
        XCTAssertFalse(settings.allPresets.contains(where: { $0.url == custom.url }))
    }

    // MARK: - Mock Service & Coordinator Tests

    @MainActor
    func testCoordinatorMultiPageQueuePagination() async {
        let mock = MockSonosService()
        let settings = AppSettings(defaults: UserDefaults(suiteName: "PaginationTest")!)
        let coordinator = SonosCoordinator(sonosService: mock, settings: settings)

        let group = TopologyGroup(
            id: "G1",
            coordinatorUUID: "C1",
            isPair: false,
            members: [TopologyMember(uuid: "C1", roomName: "Office", ip: "192.168.1.50", isCoordinator: true)]
        )
        coordinator.selectedGroup = group

        // Prepare 2 batches (100 items + 88 items = 188 items)
        let batch1Items = (1...100).map { QueueItem(position: $0, trackID: "Q:0/\($0)", title: "Track \($0)", artist: "Artist \($0)") }
        let batch2Items = (101...188).map { QueueItem(position: $0, trackID: "Q:0/\($0)", title: "Track \($0)", artist: "Artist \($0)") }

        mock.queueBatches[0] = QueueResult(items: batch1Items, returned: 100, totalMatches: 188, startIndex: 0)
        mock.queueBatches[100] = QueueResult(items: batch2Items, returned: 88, totalMatches: 188, startIndex: 100)

        await coordinator.refreshQueue(ip: "192.168.1.50")

        XCTAssertEqual(coordinator.queueItems.count, 188)
        XCTAssertEqual(coordinator.queueTotalMatches, 188)
        XCTAssertEqual(coordinator.queueItems.first?.title, "Track 1")
        XCTAssertEqual(coordinator.queueItems.last?.title, "Track 188")
    }

    @MainActor
    func testCoordinatorTopologyFailover() async {
        let mock = MockSonosService()
        let settings = AppSettings(defaults: UserDefaults(suiteName: "FailoverTest")!)
        let coordinator = SonosCoordinator(sonosService: mock, settings: settings)

        // Speakers: Move 2 (portable) and Play:1 (stationary)
        mock.speakersToReturn = [
            SonosDevice(name: "Move 2", ip: "192.168.1.120", rinconID: "R1", modelName: "Sonos Move 2"),
            SonosDevice(name: "Office", ip: "192.168.1.99", rinconID: "R2", modelName: "Sonos Play:1")
        ]

        // Candidate 1 (Office Play:1) will succeed, even if Move 2 is down
        mock.topologyFailIPs = ["192.168.1.120"]
        mock.topologyToReturn = TopologyResult(count: 1, groups: [
            TopologyGroup(id: "G1", coordinatorUUID: "C1", isPair: false, members: [
                TopologyMember(uuid: "C1", roomName: "Office", ip: "192.168.1.99", isCoordinator: true)
            ])
        ])

        // Connect server status so refreshAll doesn't short-circuit
        coordinator.serverStatus = .connected(serverInfo: MCPServerInfo(name: "test"), tools: [])

        await coordinator.refreshAll()

        XCTAssertEqual(coordinator.groups.count, 1)
        XCTAssertEqual(coordinator.selectedGroup?.displayName, "Office")
        XCTAssertNil(coordinator.errorMessage)
    }

    @MainActor
    func testCoordinatorOptimisticRemoveAndRollback() async {
        let mock = MockSonosService()
        let settings = AppSettings(defaults: UserDefaults(suiteName: "RollbackTest")!)
        let coordinator = SonosCoordinator(sonosService: mock, settings: settings)

        let group = TopologyGroup(
            id: "G1",
            coordinatorUUID: "C1",
            isPair: false,
            members: [TopologyMember(uuid: "C1", roomName: "Office", ip: "192.168.1.50", isCoordinator: true)]
        )
        coordinator.selectedGroup = group

        let item1 = QueueItem(position: 1, trackID: "Q:0/1", title: "Track A", artist: "Artist A")
        let item2 = QueueItem(position: 2, trackID: "Q:0/2", title: "Track B", artist: "Artist B")
        coordinator.queueItems = [item1, item2]
        coordinator.queueTotalMatches = 2

        // Simulate server failure
        mock.shouldFailRemove = true
        await coordinator.removeQueueItem(item1)

        // Should have rolled back
        XCTAssertEqual(coordinator.queueItems.count, 2)
        XCTAssertNotNil(coordinator.errorMessage)
    }

    @MainActor
    func testCoordinatorVolumeJitterProtection() async {
        let mock = MockSonosService()
        let settings = AppSettings(defaults: UserDefaults(suiteName: "JitterTest")!)
        let coordinator = SonosCoordinator(sonosService: mock, settings: settings)

        let group = TopologyGroup(
            id: "G1",
            coordinatorUUID: "C1",
            isPair: false,
            members: [TopologyMember(uuid: "C1", roomName: "Office", ip: "192.168.1.50", isCoordinator: true)]
        )
        coordinator.selectedGroup = group

        // User sets volume to 75
        coordinator.setVolume(75.0)
        XCTAssertEqual(coordinator.volume, 75.0)

        // Immediate background poll returns stale volume (e.g. 20)
        mock.nowPlayingToReturn = NowPlayingResult(ip: "192.168.1.50", state: "PLAYING", volume: 20)
        await coordinator.refreshNowPlaying(ip: "192.168.1.50")

        // Volume should NOT be overwritten because user adjusted it within 1.2s!
        XCTAssertEqual(coordinator.volume, 75.0)
    }

    @MainActor
    func testCoordinatorMuteToggle() {
        let mock = MockSonosService()
        let settings = AppSettings(defaults: UserDefaults(suiteName: "MuteTest")!)
        let coordinator = SonosCoordinator(sonosService: mock, settings: settings)

        let group = TopologyGroup(
            id: "G1",
            coordinatorUUID: "C1",
            isPair: false,
            members: [TopologyMember(uuid: "C1", roomName: "Office", ip: "192.168.1.50", isCoordinator: true)]
        )
        coordinator.selectedGroup = group

        coordinator.setVolume(45.0)
        XCTAssertFalse(coordinator.isMuted)

        // Toggle mute: should set volume to 0
        coordinator.toggleMute()
        XCTAssertTrue(coordinator.isMuted)
        XCTAssertEqual(coordinator.volume, 0.0)

        // Toggle unmute: should restore 45.0
        coordinator.toggleMute()
        XCTAssertFalse(coordinator.isMuted)
        XCTAssertEqual(coordinator.volume, 45.0)
    }

    // MARK: - Dual-Engine & Capability Gating Tests

    func testServerCapabilitiesLocal() {
        let tools: Set<String> = [
            "sonos_list_speakers",
            "sonos_get_topology",
            "sonos_get_now_playing",
            "sonos_get_queue",
            "sonos_control",
            "sonos_set_volume",
            "sonos_list_favorites",
            "sonos_play_favorite",
            "sonos_play_stream",
            "sonos_queue_edit"
        ]
        let caps = ServerCapabilities(engine: .local, rawToolNames: tools)
        XCTAssertEqual(caps.engine, .local)
        XCTAssertTrue(caps.supportsQueue)
        XCTAssertTrue(caps.supportsQueueEdit)
        XCTAssertTrue(caps.supportsAudioStreams)
        XCTAssertTrue(caps.supportsFavorites)
        XCTAssertTrue(caps.supportsVolumeControl)
        XCTAssertFalse(caps.supportsHomeTheaterEQ)
        XCTAssertFalse(caps.supportsShuffleRepeat)
        XCTAssertFalse(caps.supportsCrossfade)
    }

    func testServerCapabilitiesLocalWithControlBJV() {
        // Real schema captured from homectl commit a064cd9 (control-bjv):
        // Note: action is type: string with description, and repeat_mode/enabled properties exist
        let queueEditSchema = """
        {
            "type": "object",
            "properties": {
                "ip": { "type": "string" },
                "action": {
                    "type": "string",
                    "description": "Queue edit action: 'remove', 'clear', 'reorder', 'shuffle', 'repeat', 'crossfade' (required)"
                },
                "track": { "type": "integer" },
                "count": { "type": "integer" },
                "insert_before": { "type": "integer" },
                "as_next": { "type": "boolean" },
                "enabled": { "type": ["null", "boolean"] },
                "repeat_mode": {
                    "type": "string",
                    "description": "Repeat mode for 'repeat' action: 'off', 'all', or 'one'"
                }
            },
            "required": ["ip", "action"]
        }
        """
        let tools: [MCPTool] = [
            MCPTool(name: "sonos_list_speakers"),
            MCPTool(name: "sonos_get_topology"),
            MCPTool(name: "sonos_get_now_playing"),
            MCPTool(name: "sonos_get_queue"),
            MCPTool(name: "sonos_control"),
            MCPTool(name: "sonos_set_volume"),
            MCPTool(name: "sonos_list_favorites"),
            MCPTool(name: "sonos_play_favorite"),
            MCPTool(name: "sonos_play_stream"),
            MCPTool(name: "sonos_queue_edit", inputSchemaJSON: queueEditSchema)
        ]

        let caps = ServerCapabilities(engine: .local, tools: tools)
        XCTAssertEqual(caps.engine, .local)
        XCTAssertTrue(caps.supportsQueue)
        XCTAssertTrue(caps.supportsQueueEdit)
        XCTAssertTrue(caps.supportsShuffleRepeat, "Should dynamically discover shuffle/repeat from homectl sonos_queue_edit schema")
        XCTAssertTrue(caps.supportsCrossfade, "Should dynamically discover crossfade from homectl sonos_queue_edit schema")
    }

    func testServerCapabilitiesLocalWithoutControlBJV() {
        // Legacy homectl schema without control-bjv
        let legacyQueueEditSchema = """
        {
            "type": "object",
            "properties": {
                "ip": { "type": "string" },
                "action": {
                    "type": "string",
                    "description": "Queue edit action: 'remove', 'clear', 'reorder' (required)"
                },
                "track": { "type": "integer" },
                "count": { "type": "integer" },
                "insert_before": { "type": "integer" },
                "as_next": { "type": "boolean" }
            },
            "required": ["ip", "action"]
        }
        """
        let tools: [MCPTool] = [
            MCPTool(name: "sonos_list_speakers"),
            MCPTool(name: "sonos_get_topology"),
            MCPTool(name: "sonos_get_now_playing"),
            MCPTool(name: "sonos_get_queue"),
            MCPTool(name: "sonos_control"),
            MCPTool(name: "sonos_set_volume"),
            MCPTool(name: "sonos_list_favorites"),
            MCPTool(name: "sonos_play_favorite"),
            MCPTool(name: "sonos_play_stream"),
            MCPTool(name: "sonos_queue_edit", inputSchemaJSON: legacyQueueEditSchema)
        ]

        let caps = ServerCapabilities(engine: .local, tools: tools)
        XCTAssertEqual(caps.engine, .local)
        XCTAssertTrue(caps.supportsQueue)
        XCTAssertTrue(caps.supportsQueueEdit)
        XCTAssertFalse(caps.supportsShuffleRepeat, "Should NOT detect shuffle/repeat on legacy schema")
        XCTAssertFalse(caps.supportsCrossfade, "Should NOT detect crossfade on legacy schema")
    }

    func testMCPToolEnumExtraction() {
        let schema = """
        {
            "properties": {
                "action": {
                    "enum": ["play", "pause", "next", "previous"]
                }
            }
        }
        """
        let tool = MCPTool(name: "sonos_control", inputSchemaJSON: schema)
        let actions = tool.enumValues(forProperty: "action")
        XCTAssertEqual(actions, ["play", "pause", "next", "previous"])
    }

    func testServerCapabilitiesCloud() {
        let cloudTools: Set<String> = [
            "get_households_and_groups_and_players",
            "get_now_playing",
            "resume",
            "pause",
            "skip_to_next_track",
            "skip_to_previous_track",
            "seek",
            "get_group_volume",
            "set_group_volume",
            "set_group_mute",
            "get_sonos_favorites",
            "play_sonos_favorite",
            "get_shuffle_repeat_crossfade",
            "set_shuffle_repeat_crossfade",
            "get_night_sound_and_speech_enhancement",
            "set_night_sound_and_speech_enhancement"
        ]
        let caps = ServerCapabilities(engine: .cloud, rawToolNames: cloudTools)
        XCTAssertEqual(caps.engine, .cloud)
        XCTAssertFalse(caps.supportsQueue, "Official cloud must have zero queue support")
        XCTAssertFalse(caps.supportsQueueEdit)
        XCTAssertFalse(caps.supportsAudioStreams)
        XCTAssertTrue(caps.supportsFavorites)
        XCTAssertTrue(caps.supportsVolumeControl)
        XCTAssertTrue(caps.supportsShuffleRepeat)
        XCTAssertTrue(caps.supportsHomeTheaterEQ)
    }

    func testSonosTargetMapping() {
        let localGroup = TopologyGroup(
            id: "G1",
            coordinatorUUID: "C1",
            isPair: false,
            members: [TopologyMember(uuid: "C1", roomName: "Office", ip: "192.168.4.99", isCoordinator: true)]
        )
        XCTAssertEqual(localGroup.target.localIP, "192.168.4.99")

        let cloudGroup = TopologyGroup(
            id: "G_CLOUD_1",
            coordinatorUUID: "P1",
            isPair: false,
            members: [TopologyMember(uuid: "P1", roomName: "Kitchen", ip: nil, isCoordinator: true)],
            householdId: "HH_123"
        )
        XCTAssertNil(cloudGroup.target.localIP)
        XCTAssertEqual(cloudGroup.target.householdId, "HH_123")
        XCTAssertEqual(cloudGroup.target.groupId, "G_CLOUD_1")
    }

    func testUpNextTrackDecoding() throws {
        let json = """
        {
            "ip": "G1",
            "state": "PLAYING",
            "volume": 25,
            "title": "Song 1",
            "artist": "Artist 1",
            "up_next": {
                "title": "Upcoming Hit",
                "artist": "Future Artist",
                "album": "Next Album",
                "album_art_uri": "https://example.com/next.jpg",
                "duration": "3:45"
            }
        }
        """
        let data = json.data(using: .utf8)!
        let np = try JSONDecoder().decode(NowPlayingResult.self, from: data)
        XCTAssertEqual(np.title, "Song 1")
        XCTAssertNotNil(np.upNext)
        XCTAssertEqual(np.upNext?.title, "Upcoming Hit")
        XCTAssertEqual(np.upNext?.artist, "Future Artist")
        XCTAssertEqual(np.upNext?.albumArtURI, "https://example.com/next.jpg")
    }

    @MainActor
    func testCoordinatorEngineSwitching() async {
        let settings = AppSettings(defaults: UserDefaults(suiteName: "EngineSwitchTest")!)
        let localMock = MockSonosBackend(engine: .local)
        let cloudMock = MockSonosBackend(engine: .cloud)

        let coordinator = SonosCoordinator(backend: localMock, settings: settings)
        XCTAssertEqual(coordinator.backend.engine, .local)
        XCTAssertTrue(coordinator.capabilities.supportsQueue)

        await coordinator.switchEngine(to: .cloud, customBackend: cloudMock)
        XCTAssertEqual(coordinator.backend.engine, .cloud)
        XCTAssertFalse(coordinator.capabilities.supportsQueue)
        XCTAssertFalse(coordinator.capabilities.supportsAudioStreams)
        XCTAssertTrue(coordinator.queueItems.isEmpty)

        await coordinator.switchEngine(to: .local, customBackend: localMock)
        XCTAssertEqual(coordinator.backend.engine, .local)
        XCTAssertTrue(coordinator.capabilities.supportsQueue)
    }

    @MainActor
    func testCoordinatorShuffleAndRepeatToggles() async {
        let mock = MockSonosBackend(engine: .local)
        let coordinator = SonosCoordinator(backend: mock)
        let group = TopologyGroup(
            id: "G1",
            coordinatorUUID: "C1",
            isPair: false,
            members: [TopologyMember(uuid: "C1", roomName: "Office", ip: "192.168.4.99", isCoordinator: true)]
        )
        coordinator.selectedGroup = group

        // Test toggle shuffle
        XCTAssertFalse(coordinator.shuffleEnabled)
        await coordinator.toggleShuffle()
        XCTAssertTrue(coordinator.shuffleEnabled)
        XCTAssertEqual(mock.lastShuffle, true)

        await coordinator.toggleShuffle()
        XCTAssertFalse(coordinator.shuffleEnabled)
        XCTAssertEqual(mock.lastShuffle, false)

        // Test cycle repeat
        XCTAssertEqual(coordinator.repeatMode, "off")
        await coordinator.cycleRepeatMode()
        XCTAssertEqual(coordinator.repeatMode, "all")
        XCTAssertEqual(mock.lastRepeat, "all")

        await coordinator.cycleRepeatMode()
        XCTAssertEqual(coordinator.repeatMode, "one")
        XCTAssertEqual(mock.lastRepeat, "one")

        await coordinator.cycleRepeatMode()
        XCTAssertEqual(coordinator.repeatMode, "off")
        XCTAssertEqual(mock.lastRepeat, "off")
    }

    // MARK: - Official Sonos 27mcp Server Fixture Parsing Tests

    func testSonosCloudBackendTopologyParsing() throws {
        // Real JSON fixture captured from get_households_and_groups_and_players
        let rawJson = """
        [
          {
            "name": "Mountain House",
            "householdId": "Sonos_tVb6BKkcSkYTKZzAZKVPpllYKk",
            "groups": [
              {
                "groupId": "RINCON_TVROOM:1",
                "playbackState": "PLAYBACK_STATE_IDLE",
                "players": [
                  {
                    "name": "TV Room",
                    "playerId": "RINCON_TVROOM",
                    "capabilities": ["HT_PLAYBACK"]
                  }
                ]
              },
              {
                "groupId": "RINCON_MOVE:2",
                "playbackState": "PLAYBACK_STATE_PLAYING",
                "players": [
                  {
                    "name": "Move 2",
                    "playerId": "RINCON_MOVE",
                    "capabilities": ["LINE_IN"]
                  }
                ]
              }
            ]
          }
        ]
        """
        let mcpWrapper: [String: Any] = [
            "content": [
                [
                    "type": "text",
                    "text": rawJson
                ]
            ]
        ]

        let backend = SonosCloudBackend()
        let result = try backend.parseTopologyResponse(mcpWrapper)

        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result.groups.count, 2)

        let tvGroup = result.groups[0]
        XCTAssertEqual(tvGroup.displayName, "TV Room")
        XCTAssertEqual(tvGroup.householdId, "Sonos_tVb6BKkcSkYTKZzAZKVPpllYKk")
        XCTAssertEqual(tvGroup.target.groupId, "RINCON_TVROOM:1")
        XCTAssertNil(tvGroup.target.localIP)

        let moveGroup = result.groups[1]
        XCTAssertEqual(moveGroup.displayName, "Move 2")
        XCTAssertEqual(moveGroup.target.groupId, "RINCON_MOVE:2")
    }

    func testSonosCloudBackendNowPlayingParsing() throws {
        // Real JSON fixture captured from get_now_playing
        let rawJson = """
        {
          "currentTrack": {
            "name": "Poison",
            "artist": "Alice Cooper",
            "album": "Trash",
            "durationMillis": 269000,
            "service": "YouTube Music",
            "imageUrl": "https://example.com/art.jpg"
          },
          "nextTrack": {
            "name": "Bed of Nails",
            "artist": "Alice Cooper",
            "album": "Trash",
            "imageUrl": "https://example.com/next.jpg"
          }
        }
        """
        let mcpWrapper: [String: Any] = [
            "content": [
                [
                    "type": "text",
                    "text": rawJson
                ]
            ]
        ]

        let backend = SonosCloudBackend()
        let np = try backend.parseNowPlayingResponse(
            mcpWrapper,
            groupId: "RINCON_MOVE:2",
            volume: 22,
            isMuted: false,
            shuffle: true,
            repeatMode: "all",
            crossfade: false
        )

        XCTAssertEqual(np.title, "Poison")
        XCTAssertEqual(np.artist, "Alice Cooper")
        XCTAssertEqual(np.album, "Trash")
        XCTAssertEqual(np.duration, "4:29")
        XCTAssertEqual(np.volume, 22)
        XCTAssertEqual(np.trackURI, "https://example.com/art.jpg")
        XCTAssertEqual(np.shuffle, true)
        XCTAssertEqual(np.repeatMode, "all")
        XCTAssertEqual(np.crossfade, false)

        XCTAssertNotNil(np.upNext)
        XCTAssertEqual(np.upNext?.title, "Bed of Nails")
        XCTAssertEqual(np.upNext?.artist, "Alice Cooper")
    }

    func testSonosCloudBackendFavoritesParsing() {
        // Real JSON fixture captured from get_sonos_favorites
        let rawJson = """
        [
          {
            "name": "Heather's holiday music",
            "id": "4",
            "imageUrl": "https://example.com/fav4.jpg"
          },
          {
            "name": "Liked Music",
            "id": "3"
          }
        ]
        """
        let mcpWrapper: [String: Any] = [
            "content": [
                [
                    "type": "text",
                    "text": rawJson
                ]
            ]
        ]

        let backend = SonosCloudBackend()
        let favs = backend.parseFavoritesResponse(mcpWrapper)

        XCTAssertEqual(favs.count, 2)
        XCTAssertEqual(favs[0].id, "4")
        XCTAssertEqual(favs[0].title, "Heather's holiday music")
        XCTAssertEqual(favs[0].albumArtURI, "https://example.com/fav4.jpg")
        XCTAssertEqual(favs[1].id, "3")
        XCTAssertEqual(favs[1].title, "Liked Music")
    }

    // MARK: - Security, Storage & Upstream Sync Tests

    func testInMemoryCloudTokenStoreIsolation() {
        let store = InMemoryCloudTokenStore()
        XCTAssertNil(store.loadToken())

        let validToken = CloudToken(
            accessToken: "secret-access",
            refreshToken: "secret-refresh",
            expiresAt: Date().addingTimeInterval(3600),
            clientID: "client-123"
        )
        store.saveToken(validToken)
        XCTAssertEqual(store.loadToken(), validToken)
        XCTAssertTrue(validToken.isValid)
        XCTAssertNil(UserDefaults.standard.data(forKey: "sonosflow_cloud_token_fallback"))

        store.clearToken()
        XCTAssertNil(store.loadToken())

        let expired = CloudToken(
            accessToken: "old",
            refreshToken: nil,
            expiresAt: Date().addingTimeInterval(30), // within 60s buffer
            clientID: "client-123"
        )
        XCTAssertFalse(expired.isValid)
    }

    func testCloudTokenStoragePurgesLegacyUserDefaults() {
        UserDefaults.standard.set(Data("legacy".utf8), forKey: "sonosflow_cloud_token_fallback")
        _ = CloudTokenStorage()
        XCTAssertNil(UserDefaults.standard.data(forKey: "sonosflow_cloud_token_fallback"))
    }

    func testOAuthCallbackValidation() throws {
        let expectedState = "state-abc-123"

        let validReq = "GET /callback?code=authcode999&state=state-abc-123 HTTP/1.1\r\nHost: localhost:8080\r\n\r\n"
        let code = try CloudMCPClient.parseOAuthCallback(request: validReq, expectedState: expectedState)
        XCTAssertEqual(code, "authcode999")

        let csrfReq = "GET /callback?code=authcode999&state=wrong-state HTTP/1.1\r\nHost: localhost:8080\r\n\r\n"
        XCTAssertThrowsError(try CloudMCPClient.parseOAuthCallback(request: csrfReq, expectedState: expectedState))

        let deniedReq = "GET /callback?error=access_denied&error_description=User%20cancelled HTTP/1.1\r\n\r\n"
        XCTAssertThrowsError(try CloudMCPClient.parseOAuthCallback(request: deniedReq, expectedState: expectedState))

        XCTAssertTrue(CloudMCPClient.isSecureHTTPSURL("https://mcp.ws.sonos.com/mcp-oauth/token"))
        XCTAssertFalse(CloudMCPClient.isSecureHTTPSURL("http://mcp.ws.sonos.com/mcp-oauth/token"))
        XCTAssertFalse(CloudMCPClient.isSecureHTTPSURL("file:///etc/passwd"))
    }

    func testArtworkCacheURLSchemeValidation() {
        XCTAssertTrue(ArtworkCache.isAllowedArtworkURL(URL(string: "https://example.com/art.jpg")!))
        XCTAssertTrue(ArtworkCache.isAllowedArtworkURL(URL(string: "http://192.168.4.99:1400/getaa?s=1")!))
        XCTAssertFalse(ArtworkCache.isAllowedArtworkURL(URL(string: "file:///etc/passwd")!))
        XCTAssertFalse(ArtworkCache.isAllowedArtworkURL(URL(string: "javascript:alert(1)")!))
        XCTAssertFalse(ArtworkCache.isAllowedArtworkURL(URL(string: "ftp://example.com/art.jpg")!))
    }

    func testSonosDeviceGenerationAndRendererDecoding() throws {
        let json = """
        {
            "count": 3,
            "speakers": [
                {
                    "Name": "Sonos Bridge",
                    "IP": "192.168.4.10",
                    "RinconID": "RINCON_BRIDGE",
                    "ModelName": "Sonos Bridge",
                    "ModelNumber": "ZB100",
                    "Generation": "S1",
                    "IsRenderer": false
                },
                {
                    "Name": "Move 2",
                    "IP": "192.168.4.120",
                    "RinconID": "RINCON_MOVE2",
                    "ModelName": "Sonos Move 2",
                    "ModelNumber": "S44",
                    "Generation": "S2",
                    "IsRenderer": true
                },
                {
                    "Name": "Office",
                    "IP": "192.168.4.99",
                    "RinconID": "RINCON_OFFICE",
                    "ModelName": "Sonos Play:1",
                    "ModelNumber": "S1",
                    "Generation": "S2",
                    "IsRenderer": true
                }
            ]
        }
        """
        let res = try JSONDecoder().decode(ListSpeakersResult.self, from: Data(json.utf8))
        XCTAssertEqual(res.speakers.count, 3)
        XCTAssertEqual(res.speakers[0].isRenderer, false)
        XCTAssertEqual(res.speakers[0].generation, "S1")
        XCTAssertEqual(res.speakers[1].isRenderer, true)

        let seeds = SonosCoordinator.prioritizeSeedSpeakers(speakers: res.speakers, activeCoordinatorIP: nil)
        XCTAssertEqual(seeds, ["192.168.4.99", "192.168.4.120"], "Non-renderer Bridge must be excluded and stationary prioritized")
    }

    func testLegacyCacheZeroValueIsRendererFallback() throws {
        // Real payload captured from homectl v0.3.0 when sonos_cache.json predates IsRenderer/Generation:
        // All speakers have Generation omitted (nil) and IsRenderer: false.
        let legacyJson = """
        {
            "count": 4,
            "speakers": [
                {"Name": "Move 2", "IP": "192.168.4.120", "RinconID": "RINCON_M", "ModelName": "Sonos Move 2", "ModelNumber": "S44", "IsRenderer": false},
                {"Name": "Office", "IP": "192.168.4.99", "RinconID": "RINCON_O", "ModelName": "Sonos Play:1", "ModelNumber": "S1", "IsRenderer": false},
                {"Name": "TV Room", "IP": "192.168.4.100", "RinconID": "RINCON_T", "ModelName": "Sonos Arc", "ModelNumber": "S19", "IsRenderer": false},
                {"Name": "Bridge", "IP": "192.168.4.10", "RinconID": "RINCON_B", "ModelName": "Sonos Bridge", "ModelNumber": "ZB100", "IsRenderer": false}
            ]
        }
        """
        let res = try JSONDecoder().decode(ListSpeakersResult.self, from: Data(legacyJson.utf8))
        let seeds = SonosCoordinator.prioritizeSeedSpeakers(speakers: res.speakers, activeCoordinatorIP: nil)
        XCTAssertEqual(seeds, ["192.168.4.99", "192.168.4.100", "192.168.4.120"], "Legacy speakers must remain valid seeds while ZB100 Bridge is still excluded")
    }

    func testServerCapabilitiesLocalDynamicGrouping() {
        let controlSchema = """
        {
            "type": "object",
            "properties": {
                "ip": { "type": "string" },
                "action": {
                    "type": "string",
                    "description": "Playback or grouping action: 'play', 'pause', 'stop', 'next', 'previous', 'seek_track', 'seek_time', 'join', 'leave', 'unjoin' (required)"
                }
            }
        }
        """
        let caps = ServerCapabilities(engine: .local, tools: [
            MCPTool(name: "sonos_control", inputSchemaJSON: controlSchema)
        ])
        XCTAssertTrue(caps.supportsDynamicGrouping)
    }

    func testSonosCloudBackendPlayerVolumeParsing() {
        let backend = SonosCloudBackend()
        let activeVol: [String: Any] = [
            "content": [["type": "text", "text": "{\n  \"volume\": 22,\n  \"muted\": false\n}"]]
        ]
        XCTAssertEqual(backend.parsePlayerVolumeResponse(activeVol), 22)

        let mutedVol: [String: Any] = [
            "content": [["type": "text", "text": "{\n  \"volume\": 22,\n  \"muted\": true\n}"]]
        ]
        XCTAssertEqual(backend.parsePlayerVolumeResponse(mutedVol), 0)
    }

    func testSonosCloudBackendBondedDevicesTopologyParsing() throws {
        let rawJson = """
        [
          {
            "name": "Mountain House",
            "householdId": "HH_1",
            "groups": [
              {
                "groupId": "RINCON_OFFICE:1",
                "playbackState": "PLAYBACK_STATE_IDLE",
                "players": [
                  {
                    "name": "Office",
                    "playerId": "RINCON_OFFICE_L",
                    "capabilities": ["PLAYBACK"],
                    "devices": [
                      { "modelDisplayName": "Play:1" },
                      { "modelDisplayName": "Play:1" }
                    ]
                  }
                ]
              }
            ]
          }
        ]
        """
        let mcpWrapper: [String: Any] = ["content": [["type": "text", "text": rawJson]]]
        let backend = SonosCloudBackend()
        let result = try backend.parseTopologyResponse(mcpWrapper)
        XCTAssertEqual(result.groups.count, 1)
        XCTAssertTrue(result.groups[0].isPair)
    }

    @MainActor
    func testCoordinatorCloudMemberVolumeRouting() async {
        let mock = MockSonosBackend(engine: .cloud)
        mock.playerVolumesByID["P_LIVING"] = 35
        mock.playerVolumesByID["P_KITCHEN"] = 18

        let defaults = UserDefaults(suiteName: "CloudMemberVolTest")!
        defaults.removePersistentDomain(forName: "CloudMemberVolTest")
        let settings = AppSettings(defaults: defaults)
        let coordinator = SonosCoordinator(backend: mock, settings: settings)

        let group = TopologyGroup(
            id: "G_MULTI",
            coordinatorUUID: "P_LIVING",
            isPair: false,
            members: [
                TopologyMember(uuid: "P_LIVING", roomName: "Living Room", ip: nil, isCoordinator: true),
                TopologyMember(uuid: "P_KITCHEN", roomName: "Kitchen", ip: nil, isCoordinator: false)
            ],
            householdId: "HH_1"
        )
        coordinator.selectedGroup = group

        await coordinator.refreshMemberVolumes(for: group)
        XCTAssertEqual(coordinator.memberVolumes["P_LIVING"], 35.0)
        XCTAssertEqual(coordinator.memberVolumes["P_KITCHEN"], 18.0)

        coordinator.setMemberVolume(member: group.members[1], in: group, volume: 42.0)
        XCTAssertEqual(coordinator.memberVolumes["P_KITCHEN"], 42.0)
        try? await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(mock.lastSetPlayerVolume?["P_KITCHEN"], 42)
    }

    // MARK: - Null-Safe Collection Decoding & Local Network Diagnostics

    func testNullCollectionDecoding() throws {
        let decoder = JSONDecoder()

        let speakers = try decoder.decode(
            ListSpeakersResult.self,
            from: #"{"count":0,"speakers":null}"#.data(using: .utf8)!
        )
        XCTAssertEqual(speakers.count, 0)
        XCTAssertTrue(speakers.speakers.isEmpty)

        let topology = try decoder.decode(
            TopologyResult.self,
            from: #"{"count":0,"groups":null}"#.data(using: .utf8)!
        )
        XCTAssertEqual(topology.count, 0)
        XCTAssertTrue(topology.groups.isEmpty)

        let queue = try decoder.decode(
            QueueResult.self,
            from: #"{"items":null,"returned":0,"total_matches":0,"start_index":0}"#.data(using: .utf8)!
        )
        XCTAssertTrue(queue.items.isEmpty)
        XCTAssertEqual(queue.totalMatches, 0)

        let favorites = try decoder.decode(
            ListFavoritesResult.self,
            from: #"{"count":0,"favorites":null}"#.data(using: .utf8)!
        )
        XCTAssertEqual(favorites.count, 0)
        XCTAssertTrue(favorites.favorites.isEmpty)
    }

    @MainActor
    func testLocalNetworkBlockedDetection() async {
        let mock = MockSonosService()
        mock.speakersToReturn = [
            SonosDevice(name: "Office", ip: "192.168.4.99", rinconID: "RINCON_1", modelName: "Sonos Play:1", generation: "S2", isRenderer: true),
            SonosDevice(name: "Move 2", ip: "192.168.4.120", rinconID: "RINCON_2", modelName: "Sonos Move 2", generation: "S2", isRenderer: true)
        ]
        mock.topologyFailIPs = ["192.168.4.99", "192.168.4.120"]
        mock.topologyErrorMessage = #"failed to read zone group state from 192.168.4.99 (and cached fallbacks): Post "http://192.168.4.99:1400/ZoneGroupTopology/Control": dial tcp 192.168.4.99:1400: connect: no route to host"#

        let defaults = UserDefaults(suiteName: "LocalNetworkBlockedTest")!
        defaults.removePersistentDomain(forName: "LocalNetworkBlockedTest")
        let coordinator = SonosCoordinator(sonosService: mock, settings: AppSettings(defaults: defaults))
        coordinator.serverStatus = .connected(serverInfo: MCPServerInfo(name: "homectl-sonos"), tools: [])

        await coordinator.refreshAll(forceNetworkScan: false)

        XCTAssertTrue(coordinator.isLocalNetworkBlocked)
        XCTAssertEqual(mock.listSpeakersRefreshCount, 0, "Should not run mDNS rescan when macOS Local Network privacy blocks LAN sockets")
        XCTAssertTrue(coordinator.errorMessage?.contains("Local Network") == true)
        XCTAssertEqual(coordinator.consecutiveDiscoveryFailures, 1)
    }

    @MainActor
    func testStaleCachedIPsTriggerAutoRescan() async {
        let mock = MockSonosService()
        mock.speakersToReturn = [
            SonosDevice(name: "Move 2", ip: "192.168.4.120", rinconID: "RINCON_MOVE", modelName: "Sonos Move 2", generation: "S2", isRenderer: true)
        ]
        mock.refreshedSpeakersToReturn = [
            SonosDevice(name: "Move 2", ip: "192.168.4.44", rinconID: "RINCON_MOVE", modelName: "Sonos Move 2", generation: "S2", isRenderer: true)
        ]
        mock.topologyFailIPs = ["192.168.4.120"]
        mock.topologyErrorMessage = "dial tcp 192.168.4.120:1400: i/o timeout"
        mock.topologyToReturn = TopologyResult(count: 1, groups: [
            TopologyGroup(
                id: "RINCON_MOVE:1",
                coordinatorUUID: "RINCON_MOVE",
                isPair: false,
                members: [
                    TopologyMember(uuid: "RINCON_MOVE", roomName: "Move 2", ip: "192.168.4.44", isCoordinator: true)
                ]
            )
        ])

        let defaults = UserDefaults(suiteName: "StaleIPRescanTest")!
        defaults.removePersistentDomain(forName: "StaleIPRescanTest")
        let coordinator = SonosCoordinator(sonosService: mock, settings: AppSettings(defaults: defaults))
        coordinator.serverStatus = .connected(serverInfo: MCPServerInfo(name: "homectl-sonos"), tools: [])

        await coordinator.refreshAll(forceNetworkScan: false)

        XCTAssertEqual(mock.listSpeakersRefreshCount, 1)
        XCTAssertFalse(coordinator.isLocalNetworkBlocked)
        XCTAssertEqual(coordinator.groups.count, 1)
        XCTAssertEqual(coordinator.groups.first?.coordinatorIP, "192.168.4.44")
        XCTAssertNil(coordinator.errorMessage)
        XCTAssertEqual(coordinator.consecutiveDiscoveryFailures, 0)
    }

    func testDiscoveryPollIntervalBackoff() {
        XCTAssertEqual(SonosCoordinator.discoveryPollInterval(baseInterval: 4.0, isCloud: false, consecutiveFailures: 0), 4.0)
        XCTAssertEqual(SonosCoordinator.discoveryPollInterval(baseInterval: 4.0, isCloud: false, consecutiveFailures: 1), 8.0)
        XCTAssertEqual(SonosCoordinator.discoveryPollInterval(baseInterval: 4.0, isCloud: false, consecutiveFailures: 2), 16.0)
        XCTAssertEqual(SonosCoordinator.discoveryPollInterval(baseInterval: 4.0, isCloud: false, consecutiveFailures: 3), 30.0)
        XCTAssertEqual(SonosCoordinator.discoveryPollInterval(baseInterval: 4.0, isCloud: false, consecutiveFailures: 10), 30.0)
        XCTAssertEqual(SonosCoordinator.discoveryPollInterval(baseInterval: 4.0, isCloud: true, consecutiveFailures: 0), 6.0)
    }

    func testHomectlControlWqoEnumSchemaIntrospection() {
        // Derived from live homectl-sonos v0.4.0-11-gbd84b61-dirty tools/list payload (control-wqo)
        let controlSchema = """
        {
            "type": "object",
            "properties": {
                "action": {
                    "type": "string",
                    "enum": ["play", "pause", "stop", "next", "previous", "prev", "seek_track", "seek_time", "join", "leave", "unjoin"]
                }
            }
        }
        """
        let queueEditSchema = """
        {
            "type": "object",
            "properties": {
                "action": {
                    "type": "string",
                    "enum": ["remove", "clear", "reorder", "shuffle", "repeat", "crossfade"]
                },
                "repeat_mode": {
                    "type": "string",
                    "enum": ["off", "all", "one"]
                }
            }
        }
        """

        let controlTool = MCPTool(name: "sonos_control", inputSchemaJSON: controlSchema)
        let queueEditTool = MCPTool(name: "sonos_queue_edit", inputSchemaJSON: queueEditSchema)

        XCTAssertEqual(
            controlTool.enumValues(forProperty: "action"),
            ["play", "pause", "stop", "next", "previous", "prev", "seek_track", "seek_time", "join", "leave", "unjoin"]
        )
        XCTAssertEqual(
            queueEditTool.enumValues(forProperty: "action"),
            ["remove", "clear", "reorder", "shuffle", "repeat", "crossfade"]
        )
        XCTAssertEqual(
            queueEditTool.enumValues(forProperty: "repeat_mode"),
            ["off", "all", "one"]
        )

        let caps = ServerCapabilities(engine: .local, tools: [
            controlTool,
            queueEditTool,
            MCPTool(name: "sonos_get_queue"),
            MCPTool(name: "sonos_play_stream"),
            MCPTool(name: "sonos_list_favorites"),
            MCPTool(name: "sonos_play_favorite"),
            MCPTool(name: "sonos_set_volume")
        ])

        XCTAssertTrue(caps.supportsDynamicGrouping)
        XCTAssertTrue(caps.supportsShuffleRepeat)
        XCTAssertTrue(caps.supportsCrossfade)
        XCTAssertTrue(caps.supportsQueue)
        XCTAssertTrue(caps.supportsQueueEdit)
    }

    func testNowPlayingArtworkRequestHandlerSafeOffMainThread() async {
        // Regression test for Swift 6 SIGTRAP: MPMediaItemArtwork.requestHandler is invoked
        // on MediaPlayer's internal background accessQueue and must not assert @MainActor.
        struct UncheckedBox<T>: @unchecked Sendable { let value: T }
        let size = NSSize(width: 64, height: 64)
        let img = NSImage(size: size)
        let artworkBox = UncheckedBox(value: NowPlayingMediaManager.makeArtwork(for: img))

        let returnedSize = await withCheckedContinuation { (continuation: CheckedContinuation<CGSize?, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let resolved = artworkBox.value.image(at: size)
                continuation.resume(returning: resolved?.size)
            }
        }

        XCTAssertEqual(returnedSize, size)
    }

    func testAppVersionMatchesRootVersionFile() throws {
        // Ensures root VERSION file and AppVersion.fallback stay in lockstep.
        let testFileURL = URL(fileURLWithPath: #filePath)
        let repoRootURL = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let versionFileURL = repoRootURL.appendingPathComponent("VERSION")
        let versionOnDisk = try String(contentsOf: versionFileURL, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        XCTAssertFalse(versionOnDisk.isEmpty)
        XCTAssertEqual(AppVersion.fallback, versionOnDisk)
        XCTAssertEqual(AppVersion.current, versionOnDisk)
    }
}

// MARK: - Mock Backend Definition

class MockSonosBackend: SonosBackend, @unchecked Sendable {
    let engine: ControlEngine
    var capabilities: ServerCapabilities
    var topologyToReturn: TopologyResult = TopologyResult(count: 0, groups: [])
    var nowPlayingToReturn: NowPlayingResult?
    var favoritesToReturn: [SonosFavorite] = []
    var isConnectedValue: Bool = true

    init(engine: ControlEngine, capabilities: ServerCapabilities? = nil) {
        self.engine = engine
        self.capabilities = capabilities ?? (engine == .local ? .localDefault : .cloudDefault)
    }

    func connect() async throws -> (serverInfo: MCPServerInfo, tools: [MCPTool]) {
        return (MCPServerInfo(name: engine == .local ? "homectl-sonos" : "sonos-mcp"), [])
    }
    func disconnect() async {}
    func isConnected() async -> Bool { isConnectedValue }
    func getTopology(target: SonosTarget?) async throws -> TopologyResult { topologyToReturn }
    func getNowPlaying(target: SonosTarget) async throws -> NowPlayingResult {
        nowPlayingToReturn ?? NowPlayingResult(ip: "mock", state: "PLAYING", volume: 20)
    }
    func play(target: SonosTarget) async throws {}
    func pause(target: SonosTarget) async throws {}
    func next(target: SonosTarget) async throws {}
    func previous(target: SonosTarget) async throws {}
    func seekTrack(target: SonosTarget, track: Int) async throws {}
    func seekTime(target: SonosTarget, seconds: Int) async throws {}
    var playerVolumesByID: [String: Int] = [:]
    var lastSetPlayerVolume: [String: Int]?

    func setVolume(target: SonosTarget, volume: Int) async throws {}
    func adjustVolume(target: SonosTarget, delta: Int) async throws {}
    func setMute(target: SonosTarget, muted: Bool) async throws {}
    func getPlayerVolume(target: SonosTarget) async throws -> Int {
        if let pid = target.playerId, let v = playerVolumesByID[pid] {
            return v
        }
        return 20
    }
    func setPlayerVolume(target: SonosTarget, volume: Int) async throws {
        if let pid = target.playerId {
            lastSetPlayerVolume = [pid: volume]
        } else if let ip = target.localIP {
            lastSetPlayerVolume = [ip: volume]
        }
    }
    func listFavorites(target: SonosTarget?) async throws -> [SonosFavorite] { favoritesToReturn }
    func playFavorite(target: SonosTarget, favoriteId: String) async throws {}
    func playStream(target: SonosTarget, url: String, title: String?) async throws {}
    func getQueue(target: SonosTarget, start: Int, count: Int) async throws -> QueueResult {
        QueueResult(items: [], returned: 0, totalMatches: 0, startIndex: start)
    }
    func removeTrackFromQueue(target: SonosTarget, track: Int, count: Int) async throws {}
    func reorderQueue(target: SonosTarget, startingIndex: Int, numberOfTracks: Int, insertBefore: Int) async throws {}
    func reorderToPlayNext(target: SonosTarget, track: Int, count: Int) async throws {}
    func clearQueue(target: SonosTarget) async throws {}

    var lastShuffle: Bool?
    var lastRepeat: String?
    var lastCrossfade: Bool?

    func setShuffle(target: SonosTarget, enabled: Bool) async throws { lastShuffle = enabled }
    func setRepeat(target: SonosTarget, mode: String) async throws { lastRepeat = mode }
    func setCrossfade(target: SonosTarget, enabled: Bool) async throws { lastCrossfade = enabled }
}

// MARK: - Mock Service Definition

final class MockSonosService: SonosServiceProtocol, @unchecked Sendable {
    let client: MCPClient = MCPClient()
    var speakersToReturn: [SonosDevice] = []
    var refreshedSpeakersToReturn: [SonosDevice]? = nil
    var listSpeakersRefreshCount: Int = 0
    var topologyFailIPs: Set<String> = []
    var topologyErrorMessage: String? = nil
    var topologyToReturn: TopologyResult?
    var nowPlayingToReturn: NowPlayingResult?
    var queueBatches: [Int: QueueResult] = [:]
    var shouldFailRemove: Bool = false
    var shouldFailClear: Bool = false
    var lastSetVolume: Int?
    var lastRemovedTrack: Int?

    func listSpeakers(refresh: Bool) async throws -> [SonosDevice] {
        if refresh {
            listSpeakersRefreshCount += 1
            if let refreshed = refreshedSpeakersToReturn {
                return refreshed
            }
        }
        return speakersToReturn
    }

    func getTopology(ip: String) async throws -> TopologyResult {
        if topologyFailIPs.contains(ip) {
            let msg = topologyErrorMessage ?? "Simulated failure for \(ip)"
            throw NSError(domain: "Mock", code: 500, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        if let top = topologyToReturn {
            return top
        }
        throw NSError(domain: "Mock", code: 404, userInfo: nil)
    }

    func getNowPlaying(ip: String) async throws -> NowPlayingResult {
        return nowPlayingToReturn ?? NowPlayingResult(ip: ip, state: "PLAYING", volume: 20)
    }

    func getQueue(ip: String, start: Int, count: Int) async throws -> QueueResult {
        if let batch = queueBatches[start] {
            return batch
        }
        return QueueResult(items: [], returned: 0, totalMatches: 0, startIndex: start)
    }

    func control(ip: String, action: String, track: Int?, target: String?) async throws {}
    func play(ip: String) async throws {}
    func pause(ip: String) async throws {}
    func next(ip: String) async throws {}
    func previous(ip: String) async throws {}
    func seekTrack(ip: String, track: Int) async throws {}

    func setVolume(ip: String, volume: Int) async throws {
        lastSetVolume = volume
    }

    func adjustVolume(ip: String, delta: Int) async throws {}
    func listFavorites(ip: String) async throws -> [SonosFavorite] { [] }
    func playFavorite(ip: String, favoriteId: String) async throws {}
    func playStream(ip: String, url: String, title: String?) async throws {}

    func removeTrackFromQueue(ip: String, track: Int, count: Int) async throws {
        if shouldFailRemove {
            throw NSError(domain: "Mock", code: 500, userInfo: [NSLocalizedDescriptionKey: "Simulated removal failure"])
        }
        lastRemovedTrack = track
    }

    func reorderQueue(ip: String, startingIndex: Int, numberOfTracks: Int, insertBefore: Int) async throws {}
    func reorderToPlayNext(ip: String, track: Int, count: Int) async throws {}

    func clearQueue(ip: String) async throws {
        if shouldFailClear {
            throw NSError(domain: "Mock", code: 500, userInfo: [NSLocalizedDescriptionKey: "Simulated clear failure"])
        }
    }

    func setShuffle(ip: String, enabled: Bool) async throws {}
    func setRepeat(ip: String, mode: String) async throws {}
    func setCrossfade(ip: String, enabled: Bool) async throws {}
}
