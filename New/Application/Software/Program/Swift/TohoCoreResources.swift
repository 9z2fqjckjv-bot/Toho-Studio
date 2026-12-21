import Foundation

/// Safe resource bundle resolver for `TohoCore` that never calls SwiftPM's
/// auto-generated `Bundle.module` (which invokes `fatalError` when `.bundle`
/// is placed under `Contents/Resources/` instead of the `.app` root).
public enum TohoCoreResources {
    private final class BundleFinder {}

    public static let bundleName = "TohoStudio_TohoCore.bundle"

    /// Resolves `TohoStudio_TohoCore.bundle` without requiring symlinks inside `.app`.
    /// Search order:
    /// 1. `Bundle.main.resourceURL?.appendingPathComponent("TohoStudio_TohoCore.bundle")` (standard macOS `.app/Contents/Resources/`)
    /// 2. `Bundle.main.bundleURL.appendingPathComponent("TohoStudio_TohoCore.bundle")` (dev / root-adjacent fallback)
    /// 3. Executable directory & class bundle directory (`swift run` / `swift test`)
    /// 4. Fallback to `Bundle.main` with a diagnostic log instead of crashing via `fatalError`.
    public static let bundle: Bundle = {
        var candidates: [URL] = []

        if let resourceURL = Bundle.main.resourceURL {
            candidates.append(resourceURL.appendingPathComponent(bundleName))
        }
        candidates.append(Bundle.main.bundleURL.appendingPathComponent(bundleName))

        if let executableDir = Bundle.main.executableURL?.deletingLastPathComponent() {
            candidates.append(executableDir.appendingPathComponent(bundleName))
        }

        let finderBundle = Bundle(for: BundleFinder.self)
        if let finderResourceURL = finderBundle.resourceURL {
            candidates.append(finderResourceURL.appendingPathComponent(bundleName))
        }
        candidates.append(finderBundle.bundleURL.appendingPathComponent(bundleName))
        candidates.append(finderBundle.bundleURL.deletingLastPathComponent().appendingPathComponent(bundleName))

        for candidate in candidates {
            if let resolved = Bundle(url: candidate) {
                return resolved
            }
        }

        let searched = candidates.map(\.path).joined(separator: ", ")
        fputs("[TohoCoreResources] Warning: Could not locate \(bundleName) in [\(searched)]. Falling back to Bundle.main.\n", stderr)
        return Bundle.main
    }()

    /// Safely resolves a resource path from `TohoCoreResources.bundle` (with fallback to `Bundle.main`).
    public static func path(forResource name: String, ofType ext: String?, inDirectory subpath: String? = "Resources") -> String? {
        if let subpath, let p = bundle.path(forResource: name, ofType: ext, inDirectory: subpath) {
            return p
        }
        if let p = bundle.path(forResource: name, ofType: ext) {
            return p
        }
        if bundle != Bundle.main {
            if let subpath, let p = Bundle.main.path(forResource: name, ofType: ext, inDirectory: subpath) {
                return p
            }
            if let p = Bundle.main.path(forResource: name, ofType: ext) {
                return p
            }
        }
        return nil
    }

    /// Safely resolves a resource URL from `TohoCoreResources.bundle` (with fallback to `Bundle.main`).
    public static func url(forResource name: String, withExtension ext: String?, subdirectory subpath: String? = "Resources") -> URL? {
        guard let p = path(forResource: name, ofType: ext, inDirectory: subpath) else {
            return nil
        }
        return URL(fileURLWithPath: p)
    }
}
