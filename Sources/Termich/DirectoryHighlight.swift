import Foundation

// Recognize ordinary BSD/GNU long-listing metadata. No commands are sent to
// the server; explicit ANSI colors and full-screen applications take priority.
enum DirectoryHighlight {
    private static let listing = try! NSRegularExpression(pattern:
        #"^d[rwxstST-]{9}[+@.]?\s+\d+\s+\S+\s+\S+\s+\d+\s+(?:\S+\s+\d{1,2}\s+[\d:]+|\d{4}-\d{2}-\d{2}\s+[\d:]+(?:\s+[+-]\d{4})?)\s+(.+?)\s*$"#)
    static func nameRange(in text: String) -> NSRange? {
        let whole = NSRange(text.startIndex..., in: text)
        guard let match = listing.firstMatch(in: text, range: whole) else { return nil }
        return match.range(at: 1)
    }
}
