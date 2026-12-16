import Foundation

/// Single source of truth for SonosFlow version metadata.
/// Reads `CFBundleShortVersionString` and `CFBundleVersion` from `Bundle.main` when running as an
/// `.app` bundle, falling back to `fallback` (kept in sync with the root `VERSION` file and
/// enforced by unit tests) when running headless via `swift run` or `swift test`.
public enum AppVersion {
    public static let bundleIdentifier = "com.sonosflow.app"
    public static let fallback = "1.1.0"

    private static var isAppBundle: Bool {
        Bundle.main.bundleIdentifier == bundleIdentifier
    }

    public static var current: String {
        if isAppBundle,
           let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           !short.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return short
        }
        return fallback
    }

    public static var build: String? {
        if isAppBundle,
           let raw = Bundle.main.infoDictionary?["CFBundleVersion"] as? String,
           !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return raw
        }
        return nil
    }

    public static var displayString: String {
        if let build {
            return "v\(current) (build \(build))"
        }
        return "v\(current)"
    }
}
