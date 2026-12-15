import Foundation
import Network

/// Triggers macOS's native Local Network privacy consent flow using `Network.framework` (`NWBrowser`).
///
/// Raw BSD sockets opened by a Go child subprocess (`mcp-sonos`) can silently fail with `EHOSTUNREACH`
/// on macOS 15+ without presenting the system permission dialog. Starting a short-lived Bonjour
/// browser for `_sonos._tcp` from the parent `.app` process ensures macOS registers the bundle and
/// prompts the user when Local Network consent has not yet been decided.
public final class LocalNetworkPermissionTrigger: @unchecked Sendable {
    public static let shared = LocalNetworkPermissionTrigger()

    private let lock = NSLock()
    private var hasTriggered = false
    private let queue = DispatchQueue(label: "com.sonosflow.local-network-probe", qos: .utility)

    private init() {}

    /// Runs a brief non-blocking `_sonos._tcp` Bonjour browse once per app launch.
    public func triggerIfNeeded() {
        lock.lock()
        guard !hasTriggered else {
            lock.unlock()
            return
        }
        hasTriggered = true
        lock.unlock()

        let params = NWParameters()
        params.includePeerToPeer = false
        let browser = NWBrowser(for: .bonjour(type: "_sonos._tcp", domain: nil), using: params)

        browser.stateUpdateHandler = { state in
            switch state {
            case .failed(let error):
                AppLogger.shared.warning("Local Network Bonjour probe failed: \(error)", category: "NETWORK")
                browser.cancel()
            case .waiting(let error):
                AppLogger.shared.warning("Local Network Bonjour probe waiting (permission may be denied): \(error)", category: "NETWORK")
            case .ready:
                AppLogger.shared.log("Local Network Bonjour probe ready", category: "NETWORK")
            default:
                break
            }
        }

        browser.browseResultsChangedHandler = { _, _ in }
        browser.start(queue: queue)

        // Cancel after a short window; we only need to register/trigger OS consent, not keep browsing.
        queue.asyncAfter(deadline: .now() + 2.5) {
            browser.cancel()
        }
    }
}
