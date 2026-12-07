import Foundation
import Sparkle

struct UpdateNotice: Codable, Equatable {
    let build: String
    let version: String
    let notes: String?
    func isNewer(than installed: String) -> Bool {
        SUStandardVersionComparator.default.compareVersion(build, toVersion: installed) == .orderedDescending
    }
}
/// Metadata only. Installation and archive-signature validation remain entirely with Sparkle.
final class UpdateNoticeParser: NSObject, XMLParserDelegate {
    private var item: [String: String]?
    private var enclosure: [String: String] = [:]
    private var element = ""
    private var text = ""
    private var notices: [UpdateNotice] = []
    private var systemVersion = ""
    private var arm64 = true
    static func latest(in data: Data, systemVersion: String, arm64: Bool) -> UpdateNotice? {
        guard data.count <= 1_000_000 else { return nil }
        let delegate = UpdateNoticeParser(); delegate.systemVersion = systemVersion; delegate.arm64 = arm64
        let parser = XMLParser(data: data); parser.delegate = delegate; parser.shouldResolveExternalEntities = false
        guard parser.parse() else { return nil }
        return delegate.notices.max { SUStandardVersionComparator.default.compareVersion($0.build, toVersion: $1.build) == .orderedAscending }
    }
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String]) {
        if elementName == "item" { item = [:]; enclosure = [:] }
        if elementName == "enclosure" { enclosure = attributeDict }
        element = elementName; text = ""
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { text += String(decoding: CDATABlock, as: UTF8.self) }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "item" {
            defer { item = nil }
            guard let item, let url = URL(string: enclosure["url"] ?? ""), url.scheme == "https",
                  url.host == "github.com", url.path.hasPrefix("/itcontrolcz/termich/releases/download/"),
                  let build = item["sparkle:version"] ?? enclosure["sparkle:version"], !build.isEmpty,
                  build.allSatisfy({ $0.isNumber || $0 == "." }),
                  let signature = enclosure["sparkle:edSignature"], Data(base64Encoded: signature)?.count == 64 else { return }
            if let minimum = item["sparkle:minimumSystemVersion"], SUStandardVersionComparator.default.compareVersion(minimum, toVersion: systemVersion) == .orderedDescending { return }
            if let maximum = item["sparkle:maximumSystemVersion"], SUStandardVersionComparator.default.compareVersion(maximum, toVersion: systemVersion) == .orderedAscending { return }
            if !arm64 && (item["sparkle:hardwareRequirements"] ?? "").contains("arm64") { return }
            notices.append(.init(build: build, version: item["sparkle:shortVersionString"] ?? enclosure["sparkle:shortVersionString"] ?? build, notes: item["description"]))
        } else if elementName == element { item?[elementName] = text.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
}
