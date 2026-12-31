// Checks a Sparkle release the way an installed app would see it, with the public key only.
// It never needs the private key, and it changes nothing: downloads go to a temporary folder it deletes.

import CryptoKit
import Foundation

let usage = """
    Usage: xcrun swift verify-release.swift APPCAST (--app APP | --public-key KEY) [options]

      APPCAST             the appcast's URL, or a file to check it before publishing
      --app APP           a build your users already have: gives the public key, the version to update from,
                          the bundle identifier, the Team ID, and whether the feed must be signed
      --public-key KEY    the app's SUPublicEDKey, when there is no earlier build. Together with --app,
                          the new key of a release that changes it
      --version N         the sparkle:version to check (default: the newest in the feed)
      --files DIR         take the files from DIR by name and download nothing (before publishing)
      --skip-gatekeeper   leave out notarization and Gatekeeper (a build that is not notarized)

    Exits with 0 if every check passed, 1 if one failed, 2 if it was called wrongly.
    """

func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n\n\(usage)\n".utf8))
    exit(2)
}

// MARK: - Arguments

var options: [String: String] = [:]
var skipsGatekeeper = false
var positional: [String] = []
var arguments = Array(CommandLine.arguments.dropFirst())
while !arguments.isEmpty {
    let argument = arguments.removeFirst()
    switch argument {
    case "--app", "--public-key", "--version", "--files":
        guard !arguments.isEmpty else { stop("\(argument) needs a value") }
        options[argument] = arguments.removeFirst()
    case "--skip-gatekeeper": skipsGatekeeper = true
    case "-h", "--help": print(usage); exit(0)
    default:
        guard !argument.hasPrefix("-") else { stop("unknown option \(argument)") }
        positional.append(argument)
    }
}
guard positional.count == 1 else { stop("give one appcast") }

func infoPlist(of app: URL) -> [String: Any] {
    let data = try? Data(contentsOf: app.appending(path: "Contents/Info.plist"))
    let plist = data.flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) }
    return plist as? [String: Any] ?? [:]
}
let files = options["--files"].map { URL(filePath: $0) }
let app = options["--app"].map { URL(filePath: $0) }
let appInfo = app.map(infoPlist(of:)) ?? [:]
if let app, appInfo.isEmpty { stop("\(app.path) is not an app") }
let appKey = appInfo["SUPublicEDKey"] as? String
guard let keyText = options["--public-key"] ?? appKey else { stop("give --app or --public-key") }
guard let keyData = Data(base64Encoded: keyText), let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData) else {
    stop("the public key is not a valid EdDSA key")
}
let changesKey = app != nil && appKey != keyText
let feedAddress = positional[0].contains("://") ? URL(string: positional[0]) : URL(filePath: positional[0])
guard let feedAddress else { stop("not a URL: \(positional[0])") }

// MARK: - Results

/// Text from a feed, or from a tool, on one line: it cannot pass for a result of this script.
func line(_ text: String) -> String {
    String(text.unicodeScalars.map { CharacterSet.controlCharacters.union(.newlines).contains($0) ? " " : Character($0) }.prefix(400))
}
var failures = 0
@MainActor @discardableResult
func check(_ passed: Bool, _ name: String, _ detail: String = "") -> Bool {
    if !passed { failures += 1 }
    print("  \(passed ? "PASS" : "FAIL")  \(line(name))\(passed || detail.isEmpty ? "" : ": \(line(detail))")")
    return passed
}
func note(_ text: String) { print("  note  \(line(text))") }

let temporary = FileManager.default.temporaryDirectory.appending(path: "verify-release-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
@MainActor func finish() -> Never {
    try? FileManager.default.removeItem(at: temporary)
    print(failures == 0 ? "\nAll checks passed." : "\n\(failures) check\(failures == 1 ? "" : "s") failed: do not announce this release.")
    exit(failures == 0 ? 0 : 1)
}

// MARK: - Files and commands

@discardableResult
func run(_ tool: String, _ arguments: String...) -> (status: Int32, output: String) {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(filePath: tool)
    process.arguments = arguments
    process.standardOutput = pipe
    process.standardError = pipe
    guard (try? process.run()) != nil else { return (-1, "cannot run \(tool)") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: data, as: UTF8.self))
}

func teamID(of app: URL) -> String? {
    run("/usr/bin/codesign", "-dv", app.path).output.split(separator: "\n")
        .first { $0.hasPrefix("TeamIdentifier=") }.map { String($0.dropFirst("TeamIdentifier=".count)) }
        .flatMap { $0 == "not set" ? nil : $0 }
}

/// HTTPS, or the local test's own server when the feed is there too.
func isLocal(_ url: URL) -> Bool { url.scheme == "http" && url.host() == "localhost" }
let feedIsLocal = isLocal(feedAddress)
func isSecure(_ url: URL) -> Bool { url.scheme == "https" || (feedIsLocal && isLocal(url)) }

let session = URLSession(configuration: .ephemeral)
struct Download { var data: Data?; var file: URL?; var address: URL; var problem = "" }

@MainActor func download(_ url: URL) async -> Download {
    guard isSecure(url) else { return Download(address: url, problem: "not HTTPS: \(url.absoluteString)") }
    do {
        let (file, response) = try await session.download(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let address = response.url ?? url
        guard status == 200 else { return Download(address: address, problem: "HTTP \(status) for \(url.absoluteString)") }
        guard isSecure(address) else { return Download(address: address, problem: "redirected to \(address.absoluteString)") }
        let copy = temporary.appending(path: "\(UUID().uuidString)-\(url.lastPathComponent)")
        try FileManager.default.moveItem(at: file, to: copy)
        return Download(data: try Data(contentsOf: copy, options: .mappedIfSafe), file: copy, address: address)
    } catch {
        return Download(address: url, problem: "\(url.absoluteString): \(error.localizedDescription)")
    }
}
func read(_ file: URL) -> Download {
    let data = try? Data(contentsOf: file, options: .mappedIfSafe)
    return Download(data: data, file: file, address: file, problem: data == nil ? "there is no file \(file.path)" : "")
}

/// Whether the server has the file, with the size the appcast gives. Nil if it does.
@MainActor func problemServing(_ url: URL, length: Int?) async -> String? {
    guard isSecure(url) else { return "not HTTPS: \(url.absoluteString)" }
    var request = URLRequest(url: url)
    request.httpMethod = "HEAD"
    guard let (_, response) = try? await session.data(for: request), let http = response as? HTTPURLResponse else {
        return "no answer from \(url.absoluteString)"
    }
    guard http.statusCode == 200 else { return "HTTP \(http.statusCode) for \(url.absoluteString)" }
    guard isSecure(http.url ?? url) else { return "redirected to \(http.url!.absoluteString)" }
    if let length, http.expectedContentLength > 0, http.expectedContentLength != Int64(length) {
        return "\(http.expectedContentLength) bytes served, the appcast says \(length)"
    }
    return nil
}

/// Sparkle's order (SUStandardVersionComparator.m): 1.0.0 is 1.0, 1.0b5 comes before it, and nothing after a dash counts.
func isNewer(_ version: String, than other: String) -> Bool {
    func split(_ version: String) -> [Substring] {
        version.prefix { $0 != "-" }.matches(of: #/\d+|[^\d\s\p{P}]+|[\s\p{P}]/#).map(\.output)
    }
    func rank(_ part: Substring) -> Int { part.first!.isWholeNumber ? 2 : part.wholeMatch(of: #/[\s\p{P}]/#) != nil ? 1 : 0 }
    func start(_ parts: [Substring]) -> Int { parts.prefix { rank($0) == 2 || $0 == "." }.count }
    func balance(_ parts: inout [Substring], with longer: [Substring]) {
        for index in start(parts)..<max(start(parts), start(longer)) { parts.insert(longer[index] == "." ? "." : "0", at: index) }
    }
    var a = split(version), b = split(other)
    balance(&a, with: b)
    balance(&b, with: a)
    for (x, y) in zip(a, b) {
        if rank(x) != rank(y) { return rank(x) > rank(y) }
        if rank(x) == 2, let x = Int(x), let y = Int(y), x != y { return x > y }
        if rank(x) == 0, x != y { return x > y }
    }
    if a.count == b.count { return false }
    let firstExtra = a.count > b.count ? a[b.count] : b[a.count]
    return (a.count > b.count) == (rank(firstExtra) != 0)  // Letters after a version come before it.
}

// MARK: - The feed

print("Appcast \(positional[0])")
let feed = feedAddress.isFileURL ? read(feedAddress) : await download(feedAddress)
guard check(feed.data != nil, "the feed can be read\(feedAddress.isFileURL ? "" : " over HTTPS")", feed.problem), let feedData = feed.data
else { finish() }

func isSigned(_ data: Data, by signature: String?) -> Bool {
    guard let signature, let raw = Data(base64Encoded: signature) else { return false }
    return key.isValidSignature(raw, for: data)
}
func requires(_ key: String, _ info: [String: Any]) -> Bool { info[key] as? Bool ?? false }

// Sparkle's signature block: everything before it is what was signed (SPUExtractSignedFeed.m).
var feedIsSigned = false
if let block = feedData.range(of: Data("<!-- sparkle-signatures:\n".utf8), options: .backwards) {
    let signature = String(decoding: feedData[block.upperBound...], as: UTF8.self).split(separator: "\n")
        .first { $0.hasPrefix("edSignature:") }?.dropFirst("edSignature:".count).trimmingCharacters(in: .whitespaces)
    feedIsSigned = isSigned(Data(feedData[..<block.lowerBound]), by: signature)
    check(feedIsSigned, "the feed's signature matches the public key")
} else if requires("SURequireSignedFeed", appInfo) {
    check(false, "the feed is signed", "the app sets SURequireSignedFeed and refuses this feed")
} else {
    note("the feed is not signed, and \(app == nil ? "no --app says whether it must be" : "the app does not ask for it")")
}

guard let document = try? XMLDocument(data: feedData, options: .nodeLoadExternalEntitiesNever),
      let channel = document.rootElement()?.elements(forName: "channel").first else {
    check(false, "the feed is a valid appcast"); finish()
}
extension XMLElement {
    func text(_ name: String) -> String? {
        elements(forName: name).first?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    func value(_ name: String) -> String? { attribute(forName: name)?.stringValue }
    func has(_ name: String) -> Bool { !elements(forName: name).isEmpty }
}
let feedIdentifiers = channel.elements(forName: "sparkle:bundleIdentifier").compactMap(\.stringValue)
@MainActor func checkFeedIdentifier(of info: [String: Any]) {
    check(feedIdentifiers.contains(info["CFBundleIdentifier"] as? String ?? ""), "the feed names the app's bundle identifier",
          "found \(feedIdentifiers)")
}
if requires("SURequireFeedBundleIdentifier", appInfo) { checkFeedIdentifier(of: appInfo) }

struct Item {
    let element: XMLElement
    let version: String
    let enclosure: XMLElement?
    var name: String { "\(element.text("sparkle:shortVersionString") ?? enclosure?.value("sparkle:shortVersionString") ?? "?") (\(version))" }
}
var items: [Item] = []
var unreadable: [String] = []
for element in channel.elements(forName: "item") {
    let enclosure = element.elements(forName: "enclosure").first
    let title = element.text("title") ?? "an item"
    let hasLink = element.text("link").flatMap { URL(string: $0) }.map { ["http", "https"].contains($0.scheme) } ?? false
    if enclosure?.value("url") == nil, !hasLink { unreadable.append("\(title) has no \(enclosure == nil ? "enclosure and no link" : "enclosure URL")") }
    if let version = enclosure?.value("sparkle:version") ?? element.text("sparkle:version") {
        items.append(Item(element: element, version: version, enclosure: enclosure))
    } else {
        unreadable.append("\(title) has no sparkle:version")
    }
}
check(unreadable.isEmpty, "Sparkle can read every item", "\(unreadable.joined(separator: ", ")), so it refuses the whole feed")

let candidates = items.filter { ["macos", nil].contains($0.enclosure?.value("sparkle:os")) }
let newest = candidates.max { isNewer($1.version, than: $0.version) }
guard let item = options["--version"].map({ wanted in candidates.first { $0.version == wanted } }) ?? newest else {
    check(false, "the feed has the release", "\(items.count) items, versions \(items.map(\.version))"); finish()
}

/// The address of a file in the feed, and where to look for it now.
@MainActor func locate(_ address: String?, _ name: String) async -> Download? {
    guard let address = address?.trimmingCharacters(in: .whitespacesAndNewlines), !address.isEmpty,
          let url = URL(string: address, relativeTo: feed.address)?.absoluteURL else {
        check(false, "\(name) has a URL"); return nil
    }
    if feedAddress.isFileURL, URL(string: address)?.scheme == nil {
        note("\(name): its address is relative, so it must be next to the published appcast")
        return read((files ?? feedAddress.deletingLastPathComponent()).appending(path: url.lastPathComponent))
    }
    guard check(isSecure(url), "\(name): HTTPS", url.absoluteString) else { return nil }
    if let files { return read(files.appending(path: url.lastPathComponent)) }
    return await download(url)
}

/// Checks the address, the size, and the EdDSA signature of a file. Nil if the file is not to be trusted.
@MainActor func verify(_ element: XMLElement, address: String?, _ name: String, mustBeSigned: Bool = true) async -> URL? {
    guard let found = await locate(address, name) else { return nil }
    guard let data = found.data else { check(false, "\(name): can be downloaded", found.problem); return nil }
    let signature = element.value("sparkle:edSignature")
    guard mustBeSigned || signature != nil else { check(!data.isEmpty, "\(name): can be downloaded"); return found.file }
    let length = element.value("length") ?? element.value("sparkle:length")
    let hasLength = check(length == String(data.count), "\(name): size", "\(data.count) bytes, the appcast says \(length ?? "nothing")")
    let hasSignature = check(isSigned(data, by: signature), "\(name): EdDSA signature",
                             signature == nil ? "not signed: generate_appcast had no key, or another one" : "wrong file or wrong key")
    return hasLength && hasSignature ? found.file : nil
}

// MARK: - The app inside the archive

/// A ZIP or tar cannot carry a ticket: its app does. A disk image and a package carry their own.
@MainActor func checkGatekeeper(_ product: URL, ticketIn stapled: URL, type: String) {
    if skipsGatekeeper { return }
    let ticket = run("/usr/bin/xcrun", "stapler", "validate", stapled.path)
    check(ticket.status == 0, "notarization ticket stapled", ticket.output)
    let gatekeeper = run("/usr/sbin/spctl", "--assess", "--type", type, "-vv", product.path)
    check(gatekeeper.status == 0, "Gatekeeper accepts it", gatekeeper.output)
}

@MainActor func checkPackage(_ package: URL) {
    let signature = run("/usr/sbin/pkgutil", "--check-signature", package.path)
    check(signature.status == 0, "the package is signed", signature.output)
    checkGatekeeper(package, ticketIn: package, type: "install")
    note("the app inside the package is not checked")
}

@MainActor func checkApp(_ update: URL, ticketIn stapled: URL?) {
    let info = infoPlist(of: update)
    check(info["CFBundleVersion"] as? String == item.version, "the app's CFBundleVersion is sparkle:version",
          "the app has \(info["CFBundleVersion"] ?? "none"), so it would be offered again after installing")
    if let identifier = appInfo["CFBundleIdentifier"] as? String {
        check(info["CFBundleIdentifier"] as? String == identifier, "same bundle identifier as the installed app")
    }
    check(info["SUPublicEDKey"] as? String == keyText, "the new version carries the key that signs this release",
          "it has \(info["SUPublicEDKey"] ?? "none"). If the release changes the key on purpose, pass the new one with --public-key")
    // What this version will ask of the same feed once installed.
    if requires("SURequireSignedFeed", info), !requires("SURequireSignedFeed", appInfo) {
        check(feedIsSigned, "the feed is signed, as the new version requires", "it would refuse this feed")
    }
    if requires("SURequireFeedBundleIdentifier", info), !requires("SURequireFeedBundleIdentifier", appInfo) { checkFeedIdentifier(of: info) }
    if !feedAddress.isFileURL, let next = info["SUFeedURL"] as? String, next != feedAddress.absoluteString {
        note("from this version on, the app reads \(next)")
    }
    let signature = run("/usr/bin/codesign", "--verify", "--deep", "--strict", update.path)
    check(signature.status == 0, "Apple code signature", signature.output)
    if let app {
        let team = teamID(of: update)
        check(team == teamID(of: app) && !(changesKey && team == nil), "same Team ID as the installed app",
              changesKey ? "a release that changes the EdDSA key is accepted only with the same Developer ID team" : "found \(team ?? "none")")
    }
    checkGatekeeper(update, ticketIn: stapled ?? update, type: "exec")
}

@MainActor func open(_ archive: URL) {
    let folder = temporary.appending(path: "contents")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let name = archive.lastPathComponent.lowercased()
    func isOne(of suffixes: String...) -> Bool { suffixes.contains(where: name.hasSuffix) }
    if isOne(of: ".pkg", ".mpkg") { checkPackage(archive); return }
    let isDiskImage = isOne(of: ".dmg")
    let opened = if isOne(of: ".zip") { run("/usr/bin/ditto", "-x", "-k", archive.path, folder.path) }
        else if isDiskImage {
            run("/usr/sbin/diskutil", "image", "attach", "--readOnly", "--mountOptions", "nobrowse", "--mountPoint", folder.path, archive.path)
        } else if isOne(of: ".tar", ".tgz", ".tbz", ".tbz2", ".txz", ".tar.gz", ".tar.bz2", ".tar.xz", ".tar.zst") {
            run("/usr/bin/tar", "-xf", archive.path, "-C", folder.path)
        } else if isOne(of: ".aar", ".yaa") { run("/usr/bin/aa", "extract", "-d", folder.path, "-i", archive.path) }
        else { (status: Int32(-1), output: "this script does not open \(archive.pathExtension) files") }
    guard check(opened.status == 0, "the archive opens", opened.output) else { return }
    defer { if isDiskImage { run("/usr/sbin/diskutil", "eject", folder.path) } }

    let contents = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil, options: [.skipsPackageDescendants, .skipsHiddenFiles])?
        .compactMap { $0 as? URL } ?? []
    let apps = contents.filter { $0.pathExtension == "app" }
    if let update = apps.first(where: { $0.lastPathComponent == app?.lastPathComponent }) ?? apps.first {
        checkApp(update, ticketIn: isDiskImage ? archive : nil)
    } else if let package = contents.first(where: { ["pkg", "mpkg"].contains($0.pathExtension) }) {
        checkPackage(package)
    } else {
        check(false, "the archive has an app", "\(contents.map(\.lastPathComponent))")
    }
}

// MARK: - The release

print("\nRelease \(line(item.name))")
if let name = item.element.text("sparkle:channel") {
    note("channel \"\(name)\": only apps that allow it see this release")
} else {
    note("no channel: every app sees this release")
}
for (name, meaning) in [("sparkle:criticalUpdate", "critical"), ("sparkle:informationalUpdate", "informational"),
                        ("sparkle:minimumAutoupdateVersion", "major upgrade"), ("sparkle:phasedRolloutInterval", "phased rollout")]
where item.element.has(name) { note(meaning) }
if let minimum = item.element.text("sparkle:minimumSystemVersion") { note("for macOS \(minimum) or later") }
if changesKey { note("this release changes the EdDSA key") }
if let installed = appInfo["CFBundleVersion"] as? String {
    check(isNewer(item.version, than: installed), "newer than the app to update (\(installed))", "\(item.version) is never offered to it")
    if let minimum = item.element.text("sparkle:minimumUpdateVersion") {
        check(!isNewer(minimum, than: installed), "offered to the app to update", "only from \(minimum), and it is \(installed)")
    }
}

for notes in item.element.elements(forName: "sparkle:releaseNotesLink") {
    let language = notes.value("xml:lang").map { " (\($0))" } ?? ""
    _ = await verify(notes, address: notes.stringValue, "release notes\(language)", mustBeSigned: requires("SURequireSignedFeed", appInfo))
}
for delta in item.element.elements(forName: "sparkle:deltas").flatMap({ $0.elements(forName: "enclosure") }) {
    _ = await verify(delta, address: delta.value("url"), "delta from \(delta.value("sparkle:deltaFrom") ?? "?")")
}
if let enclosure = item.enclosure {
    // Only an archive whose signature is right is opened.
    if let archive = await verify(enclosure, address: enclosure.value("url"), "archive") { open(archive) }
} else {
    note("no archive: Sparkle only shows it, with a link to \(item.element.text("link") ?? "nothing")")
}

// MARK: - The rest of the feed: older systems, channels, and versions still depend on it

let others = candidates.filter { $0.element !== item.element }
if !others.isEmpty { print("\nOther releases in the feed") }
for other in others {
    guard let enclosure = other.enclosure, let address = enclosure.value("url"),
          let url = URL(string: address, relativeTo: feed.address)?.absoluteURL else { continue }
    guard enclosure.value("sparkle:edSignature") != nil else { check(false, other.name, "not signed"); continue }
    if !feedAddress.isFileURL, files == nil {
        let problem = await problemServing(url, length: enclosure.value("length").flatMap { Int($0) })
        check(problem == nil, "\(other.name): signed and still served", problem ?? "")
    } else if url.host() == "github.com", let new = item.enclosure?.value("url").flatMap({ URL(string: $0) }),
              url.deletingLastPathComponent() == new.deletingLastPathComponent() {
        // On GitHub each release has its own files: an older version with this address needs its own here too.
        let file = (files ?? feedAddress.deletingLastPathComponent()).appending(path: url.lastPathComponent)
        check(FileManager.default.fileExists(atPath: file.path), "\(other.name): its file goes in this GitHub release too: \(file.lastPathComponent)",
              "there is no such file, and its address now points to this release")
    } else {
        note("\(other.name): \(url.absoluteString) is checked only after publishing")
    }
}
finish()
