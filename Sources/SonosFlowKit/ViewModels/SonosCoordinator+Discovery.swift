import Foundation

extension SonosCoordinator {
    /// Orders discovered speakers prioritizing active coordinator first, stationary/mains speakers next, and battery portables (Move, Roam) last.
    /// Non-renderer bridge/boost devices (`isAudioRenderer == false`) are excluded.
    public nonisolated static func prioritizeSeedSpeakers(speakers: [SonosDevice], activeCoordinatorIP: String?) -> [String] {
        var orderedIPs: [String] = []
        let renderers = speakers.filter { $0.isAudioRenderer }

        // 1. If we have an active coordinator IP, try it first
        if let active = activeCoordinatorIP, !active.isEmpty {
            orderedIPs.append(active)
        }

        // 2. Stationary speakers (Arc, Play:1, Play:3, Port, Beam, One, Five, etc.)
        let stationary = renderers.filter { spk in
            let model = (spk.modelName ?? "").lowercased()
            let isPortable = model.contains("move") || model.contains("roam")
            return !isPortable && !orderedIPs.contains(spk.ip)
        }
        for spk in stationary {
            orderedIPs.append(spk.ip)
        }

        // 3. Portable/battery speakers (Move, Roam) as last-resort fallback
        let portables = renderers.filter { spk in
            let model = (spk.modelName ?? "").lowercased()
            let isPortable = model.contains("move") || model.contains("roam")
            return isPortable && !orderedIPs.contains(spk.ip)
        }
        for spk in portables {
            orderedIPs.append(spk.ip)
        }

        return orderedIPs.filter { !$0.isEmpty }
    }

    /// Returns true when an error indicates macOS Local Network privacy blocked LAN access (e.g. `EHOSTUNREACH` / `EPERM`).
    public nonisolated static func isLocalNetworkBlockedError(_ error: Error) -> Bool {
        let msg = error.localizedDescription.lowercased()
        return msg.contains("no route to host")
            || msg.contains("ehostunreach")
            || msg.contains("host is unreachable")
            || msg.contains("operation not permitted")
            || msg.contains("eperm")
    }

    public func refreshAll(forceNetworkScan: Bool = false) async {
        guard serverStatus.isConnected else { return }

        // Check if local binary on disk was updated/recompiled
        if let local = backend as? LocalHomectlBackend, await local.service.client.isBinaryNewerOnDisk() {
            AppLogger.shared.log("Detected updated mcp-sonos binary on disk. Hot-reloading server...", category: "COORDINATOR")
            await reloadServer()
            return
        }

        isRefreshing = true
        defer { isRefreshing = false }

        // MARK: - Cloud Discovery Route
        if backend.engine == .cloud {
            do {
                let topology = try await backend.getTopology(target: nil)
                self.groups = topology.groups
                AppLogger.shared.log("Discovered \(topology.groups.count) Sonos cloud groups", category: "COORDINATOR")

                let activeBackend = self.backend
                let cloudStates = await withTaskGroup(of: (String, String?).self) { groupTask in
                    for group in topology.groups {
                        let gid = group.id
                        let target = group.target
                        groupTask.addTask {
                            let state = try? await activeBackend.getNowPlaying(target: target).state
                            return (gid, state)
                        }
                    }
                    var results: [String: String] = [:]
                    for await (gid, state) in groupTask {
                        if let state = state {
                            results[gid] = state
                        }
                    }
                    return results
                }
                for (gid, state) in cloudStates {
                    self.groupPlaybackStates[gid] = state
                }

                if let savedId = settings.selectedGroupId, let matched = topology.groups.first(where: { $0.id == savedId }) {
                    self.selectedGroup = matched
                } else if selectedGroup == nil || !topology.groups.contains(where: { $0.id == selectedGroup?.id }) {
                    if let playingGroup = topology.groups.first(where: { groupPlaybackStates[$0.id]?.uppercased() == "PLAYING" }) {
                        self.selectedGroup = playingGroup
                    } else {
                        self.selectedGroup = topology.groups.first
                    }
                    if let sel = self.selectedGroup {
                        settings.selectedGroupId = sel.id
                    }
                }

                if let active = self.selectedGroup {
                    await refreshActiveGroupData(group: active)
                }
                errorMessage = nil
                isLocalNetworkBlocked = false
                consecutiveDiscoveryFailures = 0
            } catch {
                consecutiveDiscoveryFailures += 1
                if groups.isEmpty {
                    errorMessage = "Failed to discover Sonos cloud groups: \(error.localizedDescription)"
                }
                AppLogger.shared.error("Cloud discovery failed: \(error)", category: "COORDINATOR")
            }
            return
        }

        // MARK: - Local UPnP Discovery Route
        do {
            var speakers = try await sonosService.listSpeakers(refresh: forceNetworkScan)
            if !forceNetworkScan,
               !speakers.isEmpty,
               speakers.allSatisfy({ ($0.generation ?? "").isEmpty && $0.isRenderer == false }) {
                AppLogger.shared.log("Detected legacy sonos_cache.json entries; running rescan to populate S1/S2 & renderer metadata...", category: "COORDINATOR")
                if let refreshed = try? await sonosService.listSpeakers(refresh: true), !refreshed.isEmpty {
                    speakers = refreshed
                }
            }
            guard !speakers.isEmpty else {
                consecutiveDiscoveryFailures += 1
                if groups.isEmpty {
                    if isLocalNetworkBlocked {
                        errorMessage = "macOS Local Network access is blocked for SonosFlow. Enable Local Network in System Settings → Privacy & Security → Local Network, then relaunch."
                    } else {
                        errorMessage = "No Sonos speakers discovered on the local network. Verify Local Network permission in System Settings if speakers are online."
                    }
                }
                return
            }

            func probeTopology(for devices: [SonosDevice]) async -> (topology: TopologyResult?, lastError: Error?, allBlocked: Bool, candidateCount: Int) {
                let candidateIPs = Self.prioritizeSeedSpeakers(
                    speakers: devices,
                    activeCoordinatorIP: selectedGroup?.coordinatorIP
                )
                var lastErr: Error? = nil
                var allBlocked = !candidateIPs.isEmpty

                for ip in candidateIPs {
                    do {
                        let result = try await sonosService.getTopology(ip: ip)
                        return (result, nil, false, candidateIPs.count)
                    } catch {
                        lastErr = error
                        if !Self.isLocalNetworkBlockedError(error) {
                            allBlocked = false
                        }
                        AppLogger.shared.warning("Topology query failed on \(ip), failing over to next speaker: \(error)", category: "COORDINATOR")
                    }
                }
                return (nil, lastErr, allBlocked, candidateIPs.count)
            }

            var probe = await probeTopology(for: speakers)

            // If cached speaker IPs all failed for non-permission reasons (e.g. DHCP reassignment),
            // attempt one active mDNS rescan before surfacing the failure.
            if probe.topology == nil, !probe.allBlocked, !forceNetworkScan {
                AppLogger.shared.log("All \(probe.candidateCount) cached speakers unreachable; running active network rescan...", category: "COORDINATOR")
                if let refreshedSpeakers = try? await sonosService.listSpeakers(refresh: true), !refreshedSpeakers.isEmpty {
                    let retryProbe = await probeTopology(for: refreshedSpeakers)
                    if retryProbe.topology != nil || retryProbe.lastError != nil {
                        probe = retryProbe
                    }
                }
            }

            guard let topology = probe.topology else {
                consecutiveDiscoveryFailures += 1
                if probe.allBlocked {
                    isLocalNetworkBlocked = true
                    if groups.isEmpty {
                        errorMessage = "macOS Local Network access is blocked for SonosFlow. Enable Local Network in System Settings → Privacy & Security → Local Network, then relaunch."
                    }
                    AppLogger.shared.error("All \(probe.candidateCount) candidate speakers failed with Local Network block (no route to host). Check System Settings → Privacy & Security → Local Network.", category: "COORDINATOR")
                } else if let err = probe.lastError {
                    isLocalNetworkBlocked = false
                    if groups.isEmpty {
                        errorMessage = "Failed to connect to Sonos speakers: \(err.localizedDescription)"
                    }
                    AppLogger.shared.error("All \(probe.candidateCount) candidate speakers failed for topology: \(err)", category: "COORDINATOR")
                }
                return
            }

            self.groups = topology.groups
            self.isLocalNetworkBlocked = false
            self.consecutiveDiscoveryFailures = 0
            AppLogger.shared.log("Discovered \(topology.groups.count) Sonos groups", category: "COORDINATOR")

            let svc = self.sonosService
            let localStates = await withTaskGroup(of: (String, String?).self) { groupTask in
                for group in topology.groups {
                    guard let coordIP = group.coordinatorIP else { continue }
                    let gid = group.id
                    groupTask.addTask {
                        let state = try? await svc.getNowPlaying(ip: coordIP).state
                        return (gid, state)
                    }
                }
                var results: [String: String] = [:]
                for await (gid, state) in groupTask {
                    if let state = state {
                        results[gid] = state
                    }
                }
                return results
            }
            for (gid, state) in localStates {
                self.groupPlaybackStates[gid] = state
            }

            if let savedId = settings.selectedGroupId, let matched = topology.groups.first(where: { $0.id == savedId }) {
                self.selectedGroup = matched
            } else if selectedGroup == nil || !topology.groups.contains(where: { $0.id == selectedGroup?.id }) {
                if let playingGroup = topology.groups.first(where: { groupPlaybackStates[$0.id]?.uppercased() == "PLAYING" }) {
                    self.selectedGroup = playingGroup
                } else {
                    self.selectedGroup = topology.groups.first
                }
                if let sel = self.selectedGroup {
                    settings.selectedGroupId = sel.id
                }
            }

            if let active = self.selectedGroup {
                await refreshActiveGroupData(group: active)
            }
            errorMessage = nil
        } catch {
            consecutiveDiscoveryFailures += 1
            if groups.isEmpty {
                errorMessage = "Failed to refresh Sonos topology: \(error.localizedDescription)"
            }
            AppLogger.shared.error("refreshAll failed: \(error)", category: "COORDINATOR")
        }
    }

    public func selectGroup(_ group: TopologyGroup) async {
        self.selectedGroup = group
        self.settings.selectedGroupId = group.id
        await refreshActiveGroupData(group: group)
    }

    public func refreshActiveGroupData(group: TopologyGroup) async {
        await refreshNowPlaying()
        if capabilities.supportsQueue {
            await refreshQueue()
        } else {
            self.queueItems = []
            self.queueTotalMatches = 0
        }
        if capabilities.supportsFavorites {
            await refreshFavorites()
        }
        await refreshMemberVolumes(for: group)
    }
}
