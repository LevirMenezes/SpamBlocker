import Foundation

/// Finds the folder shared by the app and the extension.
///
/// Sideloading tools may rename the App Group when they re-sign the app, so the identifier
/// from Info.plist is only the first candidate. The provisioning profile has the real one.
public enum AppGroup {
    public static let infoKey = "AppGroupIdentifier"

    public static func candidates(info: [String: Any], profile: Data?) -> [String] {
        var all: [String] = []
        if let configured = info[infoKey] as? String { all.append(configured) }
        if let renamed = info["ALTAppGroups"] as? [String] { all += renamed.sorted() }
        if let profile { all += groups(inProfile: profile).sorted() }
        var seen = Set<String>()
        return all.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// A .mobileprovision is a signed envelope with an XML property list inside.
    static func groups(inProfile data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                from: Data(data[start.lowerBound..<end.upperBound]), options: [], format: nil),
              let root = plist as? [String: Any],
              let entitlements = root["Entitlements"] as? [String: Any] else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }

    #if canImport(Darwin)
    public static func containerURL(bundle: Bundle = .main) -> URL? {
        let profile = bundle.url(forResource: "embedded", withExtension: "mobileprovision")
            .flatMap { try? Data(contentsOf: $0) }
        for group in candidates(info: bundle.infoDictionary ?? [:], profile: profile) {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) { return url }
        }
        return nil
    }
    #endif
}
