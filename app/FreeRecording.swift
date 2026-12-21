import Cocoa
import Carbon

// Only the active Free typing window calls these methods. No system monitor.
final class FreeRecording {
    private let start = ProcessInfo.processInfo.systemUptime
    private let handle: FileHandle
    private let queue = DispatchQueue(label: "studio.redducks.zerkalo.practice-recording")
    private var count = 0
    let url: URL
    var failed: (() -> Void)?
    private var closed = false

    init(folder: URL) throws {
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        url = folder.appending(path: "Free-" + UUID().uuidString + ".jsonl")
        guard
            FileManager.default.createFile(
                atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
        else { throw CocoaError(.fileWriteUnknown) }
        handle = try FileHandle(forWritingTo: url)
    }
    private func emit(_ action: String, _ fields: [String: Any]) {
        guard !closed else { return }
        var row = fields
        count += 1
        row["sequence"] = count
        row["action"] = action
        row["ms"] = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
        let snapshot = row
        queue.async { [weak self, handle] in
            do {
                var data = try JSONSerialization.data(withJSONObject: snapshot, options: [.sortedKeys])
                data.append(10)
                try handle.write(contentsOf: data)
            } catch {
                DispatchQueue.main.async { self?.failed?() }
            }
        }
    }
    func begin(_ m: LabModel) {
        emit(
            "start",
            [
                "version": 1, "started": ISO8601DateFormatter().string(from: Date()),
                "hand": m.settings.typingHand.rawValue, "wordIndex": m.position,
                "assistance": m.settings.useLearnedCorrections,
            ])
    }
    func physical(_ e: NSEvent) {
        guard e.type == .keyDown || e.type == .keyUp || e.type == .flagsChanged else { return }
        let kind = e.type == .flagsChanged ? "modifier" : e.type == .keyDown ? "keyDown" : "keyUp"
        var fields: [String: Any] = [
            "keyCode": Int(e.keyCode), "eventMS": Int((e.timestamp - start) * 1000),
            "modifiers": e.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue,
        ]
        if e.type != .flagsChanged {
            fields["key"] = e.characters ?? ""
            fields["repeat"] = e.isARepeat
        }
        emit(kind, fields)
    }
    func choice(_ m: LabModel, key: String, source: String, before: Int) {
        var fields: [String: Any] = [
            "key": key, "source": source, "wordIndex": m.position,
            "raw": m.draftKeys, "preview": m.visibleDraft,
            "suggestion": m.composer.final, "candidates": m.composer.suggestions?.words ?? [],
            "selectedRank": (m.composer.choice ?? 2) - 1,
        ]
        if m.position > before, let trial = m.currentTrials.last {
            fields["accepted"] = trial.chosen
            fields["firstGuess"] = trial.guess
            fields["durationMS"] = Int(trial.duration * 1000)
        }
        let action: String
        if before < m.position {
            action = "accept"
        } else if before > m.position {
            action = "reopen"
        } else if key == "⌫" {
            action = "delete"
        } else if key == "⌘" || key == "⌥↓" {
            action = m.composer.choice == nil ? "reveal" : "cycle"
        } else if source == "panel" {
            action = "pick"
        } else {
            action = "input"
        }
        emit(action, fields)
    }
    func stop() {
        guard !closed else { return }
        emit("stop", [:])
        closed = true
        queue.sync { try? handle.close() }
    }
}

extension LabModel {
    func startRecording() {
        guard page == .practice, exercise.isEmpty, recording == nil, !IsSecureEventInputEnabled() else {
            return
        }
        focusPractice()
        guard running else { return }
        do {
            let folder = reportsFolder.appending(path: "Free recordings", directoryHint: .isDirectory)
            let capture = try FreeRecording(folder: folder)
            capture.failed = { [weak self, weak capture] in
                guard let self, let capture, self.recording === capture else { return }
                self.stopRecording()
                self.issue = "Recording stopped. Couldn’t write to the Free recordings folder."
            }
            capture.begin(self)
            lastRecording = capture.url
            recording = capture
        } catch { issue = error.localizedDescription }
    }
    func stopRecording() {
        guard let capture = recording else { return }
        recording = nil
        capture.stop()
    }
}
