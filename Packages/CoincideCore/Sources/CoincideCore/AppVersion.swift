import Foundation

/// Version numbers such as `1.2.3`, as used in release tags.
public enum AppVersion {
    /// `v1.2.3` or `1.2.3` becomes `1.2.3`. Anything else is rejected.
    public static func parse(tag: String) -> String? {
        let value = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        guard value.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression) != nil else { return nil }
        return value
    }

    /// Compares number by number, so 0.10.0 is newer than 0.9.0.
    public static func isNewer(_ remote: String, than local: String) -> Bool {
        func parts(_ value: String) -> [Int] { value.split(separator: ".").map { Int($0) ?? 0 } }
        let a = parts(remote), b = parts(local)
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0
            let y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }
}
