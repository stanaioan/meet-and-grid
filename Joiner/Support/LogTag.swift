import CryptoKit
import Foundation

/// Logs never contain meeting titles or links. Where a line needs to say WHICH meeting, it carries this tag instead:
/// a short one-way hash of the title, so lines about the same meeting can be matched without revealing it.
enum LogTag {
    static func meeting(_ title: String) -> String {
        let digest = SHA256.hash(data: Data(title.utf8))
        return "meeting#" + digest.prefix(3).map { String(format: "%02x", $0) }.joined()
    }
}
