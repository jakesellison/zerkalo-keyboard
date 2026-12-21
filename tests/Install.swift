import Foundation

@main
struct InstallationCheck {
    static func main() throws {
        let source = URL(fileURLWithPath: CommandLine.arguments[1])
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appending(path: "Zerkalo-Test-" + UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: root) }
        let dest = root.appending(path: "Input Methods/Zerkalo.app")
        let build = KeyboardInstall.version(source)!
        try KeyboardInstall.copy(from: source, to: dest)
        precondition(KeyboardInstall.version(dest) == build)
        func mustRefuse(_ from: URL, _ to: URL) {
            do { try KeyboardInstall.copy(from: from, to: to); fatalError("Unexpected installation") } catch {}
        }
        mustRefuse(source, dest)
        let info = dest.appending(path: "Contents/Info.plist")
        let plist = NSMutableDictionary(contentsOf: info)!
        plist["CFBundleVersion"] = String(build - 1)
        precondition(plist.write(to: info, atomically: true))
        mustRefuse(dest, root.appending(path: "Untrusted.app"))
        let link = root.appending(path: "Link.app")
        try fm.createSymbolicLink(at: link, withDestinationURL: dest)
        mustRefuse(source, link)
        try KeyboardInstall.copy(from: source, to: dest)
        precondition(KeyboardInstall.version(dest) == build)
        print("Verified new install, upgrade, same-build refusal, invalid signature and symlink protection.")
    }
}
