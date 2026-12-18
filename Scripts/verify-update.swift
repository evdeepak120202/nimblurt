import CryptoKit
import Foundation

#if canImport(FoundationXML)
    import FoundationXML
#endif

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("verify-update: \(message)\n".utf8))
    exit(1)
}

func verifyUpdate() throws {
    let args = CommandLine.arguments
    guard args.count == 4 else {
        fail("Usage: swift Scripts/verify-update.swift appcast.xml Nimblurt-macOS.zip Resources/Info.plist")
    }
    let plist = try Data(contentsOf: URL(fileURLWithPath: args[3]))
    guard let info = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any],
        let bundle = info["CFBundleIdentifier"] as? String,
        let version = info["CFBundleShortVersionString"] as? String,
        let build = info["CFBundleVersion"] as? String, Int(build) != nil,
        let beta = info["NimblurtBeta"] as? Int, beta > 0,
        let minimum = info["LSMinimumSystemVersion"] as? String,
        let encoded = info["SUPublicEDKey"] as? String, let bytes = Data(base64Encoded: encoded)
    else { fail("Missing or invalid release metadata in Info.plist.") }
    let key = try Curve25519.Signing.PublicKey(rawRepresentation: bytes)
    let tag = "v\(version)-beta.\(beta)"
    let release = "https://github.com/evdeepak120202/nimblurt/releases/download/\(tag)"

    func verify(_ data: Data, signature: String, length: String, label: String) {
        guard String(data.count) == length else { fail("\(label) length mismatch.") }
        guard let signature = Data(base64Encoded: signature), key.isValidSignature(signature, for: data)
        else { fail("Invalid \(label) signature.") }
    }

    // Sparkle signs the original bytes before its trailing comment, including whitespace.
    let feed = try Data(contentsOf: URL(fileURLWithPath: args[1]))
    let marker = Data("<!-- sparkle-signatures:\n".utf8)
    guard let range = feed.range(of: marker, options: .backwards),
        let block = String(data: feed[range.upperBound...], encoding: .utf8),
        let match = block.wholeMatch(of: #/edSignature: ([A-Za-z0-9+/=]+)\nlength: ([0-9]+)\n-->\n?/#)
    else { fail("Missing or malformed appcast signature block.") }
    let content = feed[..<range.lowerBound]
    verify(content, signature: String(match.1), length: String(match.2), label: "appcast")

    let xml = try XMLDocument(data: content, options: .nodeLoadExternalEntitiesNever)
    func one(_ parent: XMLNode, _ path: String) throws -> XMLNode {
        let nodes = try parent.nodes(forXPath: path)
        guard nodes.count == 1 else { fail("Expected one \(path) in the appcast.") }
        return nodes[0]
    }
    let channel = try one(xml, "/rss/channel")
    let item = try one(channel, "item[sparkle:version='\(build)']")
    guard try one(channel, "sparkle:bundleIdentifier").stringValue == bundle,
        try one(item, "sparkle:version").stringValue == build,
        try one(item, "sparkle:shortVersionString").stringValue == "\(version) Beta \(beta)",
        try one(item, "sparkle:channel").stringValue == "beta",
        try one(item, "sparkle:minimumSystemVersion").stringValue == minimum
    else { fail("Appcast metadata does not match \(tag) in Info.plist.") }

    let file = try one(item, "enclosure")
    guard try one(file, "@url").stringValue == "\(release)/Nimblurt-macOS.zip",
        let signature = try one(file, "@sparkle:edSignature").stringValue,
        let length = try one(file, "@length").stringValue
    else { fail("Invalid enclosure for \(tag).") }
    let zip = try Data(contentsOf: URL(fileURLWithPath: args[2]), options: .mappedIfSafe)
    verify(zip, signature: signature, length: length, label: "archive")
    print("Verified \(tag) (build \(build)), appcast and archive signatures.")
}

do {
    try verifyUpdate()
} catch {
    fail(error.localizedDescription)
}
