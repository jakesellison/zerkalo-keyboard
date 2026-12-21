import Foundation
import Security

enum KeyboardInstall {
    static func version(_ url: URL) -> Int? {
        guard let data = try? Data(contentsOf: url.appending(path: "Contents/Info.plist")),
            let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            info["CFBundleIdentifier"] as? String == "studio.redducks.inputmethod.Zerkalo",
            let build = info["CFBundleVersion"] as? String
        else { return nil }
        return Int(build)
    }

    // Stage next to the destination so a failed copy never replaces a working keyboard.
    static func copy(from source: URL, to destination: URL) throws {
        let fm = FileManager.default, folder = destination.deletingLastPathComponent()
        let conflict = NSError(
            domain: "Zerkalo", code: 1,
            userInfo: [
                NSLocalizedDescriptionKey:
                    "An existing item in your Input Methods folder can’t be replaced. Check Zerkalo.app in Finder."
            ])
        guard let build = version(source) else { throw conflict }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let temp = folder.appending(path: ".zerkalo-" + UUID().uuidString)
        try fm.createDirectory(at: temp, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: temp) }
        let staged = temp.appending(path: "Zerkalo.app")
        try fm.copyItem(at: source, to: staged)
        var code: SecStaticCode?, requirement: SecRequirement?
        let rule =
            "anchor apple generic and certificate leaf[subject.OU] = \"2PQ2SZ2X59\" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and identifier \"studio.redducks.inputmethod.Zerkalo\""
        let flags = SecCSFlags()
        guard SecStaticCodeCreateWithPath(staged as CFURL, flags, &code) == errSecSuccess, let code,
            SecRequirementCreateWithString(rule as CFString, flags, &requirement) == errSecSuccess,
            let requirement,
            SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
        else {
            throw NSError(
                domain: "Zerkalo", code: 2,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "The keyboard signature couldn’t be verified. Download Zerkalo again from zerkalo.ai."
                ])
        }
        if fm.fileExists(atPath: destination.path) {
            guard try destination.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true,
                let previous = version(destination), previous < build
            else { throw conflict }
            _ = try fm.replaceItemAt(destination, withItemAt: staged, options: .usingNewMetadataOnly)
        } else {
            try fm.moveItem(at: staged, to: destination)
        }
    }
}
