import Foundation
import FoundationModels

// Curated excerpts of final text. Only the text left of each | goes to the
// reviewer. The right side supplies a provisional answer for scoring.
private struct Sample {
    let input: [String]
    let target: [String]

    init(_ line: Substring, number: Int) throws {
        let pairs = line.split(separator: " ").map {
            $0.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        }
        guard (2...24).contains(pairs.count),
            pairs.allSatisfy({
                (1...2).contains($0.count) && !$0.contains("")
                    && ($0.count == 1 || $0[0].lowercased() != $0[1].lowercased())
            })
        else {
            throw NSError(
                domain: "MessageRegression", code: number,
                userInfo: [NSLocalizedDescriptionKey: "Invalid excerpt on line \(number)"])
        }
        input = pairs.map { $0[0] }
        target = pairs.map { $0.last! }
    }
}

@main struct MessageRegression {
    static func normalize(_ word: String) -> String {
        let text = word.lowercased().replacingOccurrences(of: "’", with: "'")
        return text.hasSuffix(",") ? String(text.dropLast()) : text
    }

    // Only simulate visible fragments made entirely of right-hand keys.
    // Original physical keys and choice history are unavailable here.
    private static func candidateRank(_ sample: Sample, index: Int, settings: Settings) -> Int? {
        let raw = sample.input[index].lowercased()
        guard raw.allSatisfy(TypingHand.right.handles) else { return nil }
        let prior = sample.input.prefix(index).map { $0.lowercased() + " " }.joined()
        var input = Composer(settings: settings, prefix: prior, oneHand: true)
        for key in raw { input.append(String(key)) }
        let word = normalize(sample.target[index])
        let options = input.readings.dropFirst(2).map(normalize)
        return options.firstIndex(of: word).map { $0 + 1 } ?? 0
    }

    @MainActor static func main() async {
        do {
            let file = "build/Private/Zerkalo-messages.txt"
            let lines = try String(contentsOfFile: file, encoding: .utf8).split(whereSeparator: \.isNewline)
            let cases = try lines.enumerated().map { try Sample($0.element, number: $0.offset + 1) }
            guard !cases.isEmpty, CommandLine.arguments.contains("--lab-test"), Engine.shared.hasBaseModel,
                case .available = SystemLanguageModel.default.availability
            else {
                print("Requires private cases, the base model and on-device review"); exit(2)
            }
            var settings = Settings()
            settings.hand = .right
            settings.caps = .strong
            settings.punctuation = .strong
            settings.typos = .strong
            settings.useLearnedCorrections = false
            var automatic = 0
            var errors = 0, fixes = 0, skipped = 0, absent = 0, missed = 0
            var clean = 0, damaged = 0, changed = 0, eligible = 0, cleanEligible = 0
            for (index, sample) in cases.enumerated() {
                let goal = sample.target.map(normalize)
                let first = sample.input.map(normalize)
                // Simulate a period. A rejected excerpt counts as unchanged.
                func review(_ words: [String]) async -> (SentencePlan?, [String], [String]) {
                    guard
                        let plan = SentencePlan(
                            words.joined(separator: " ") + ".", locked: [], settings: settings, engine: .shared)
                    else { return (nil, words.map(normalize), words.map(normalize)) }
                    let result = await plan.reviewed() ?? plan.rules
                    let safe = plan.automaticPart(of: result)
                    return (
                        plan, result.dropLast().components(separatedBy: " ").map(normalize),
                        safe.dropLast().components(separatedBy: " ").map(normalize)
                    )
                }
                let (plan, result, safe) = await review(sample.input)
                if plan != nil { eligible += 1 }
                let (control, output, safeOutput) =
                    first == goal ? (plan, result, safe) : await review(sample.target)
                if control != nil { cleanEligible += 1 }
                guard result.count == goal.count, output.count == goal.count else {
                    print("Token count changed"); exit(2)
                }
                for i in goal.indices {
                    clean += 1
                    if output[i] != goal[i] || safeOutput[i] != goal[i] {
                        damaged += 1; print("Control changed", index + 1, i + 1)
                    }
                    if first[i] == goal[i] {
                        if result[i] != goal[i] || safe[i] != goal[i] {
                            changed += 1; print("Other word changed", index + 1, i + 1)
                        }
                        continue
                    }
                    errors += 1
                    let status: String
                    if result[i] == goal[i] {
                        fixes += 1
                        if safe[i] == goal[i] {
                            automatic += 1; status = "automatic"
                        } else {
                            status = "requires approval"
                        }
                    } else if let t = plan?.tokens[i] {
                        if ([t.spelling] + t.alternatives + t.mirrors).map(normalize).contains(goal[i]) {
                            missed += 1; status = "offered but unresolved"
                        } else {
                            absent += 1; status = "missing candidate"
                        }
                    } else {
                        skipped += 1; status = "skipped excerpt"
                    }
                    let rank = candidateRank(sample, index: i, settings: settings)
                    print(
                        "Line", index + 1, "word", i + 1, status, "synthetic rank",
                        rank.map { $0 == 0 ? "absent" : String($0) } ?? "n/a")
                }
            }
            print("Excerpts", cases.count, "eligible", eligible, "eligible controls", cleanEligible)
            print(
                "Inferred errors", errors, "fixed", fixes, "skipped", skipped, "missing", absent, "unresolved",
                missed)
            print("Automatic", automatic, "require approval", fixes - automatic)
            print("Controls", clean, "changed", damaged, "other words changed in original excerpts", changed)
            if damaged + changed > 0 { exit(1) }
        } catch { print(error.localizedDescription); exit(2) }
    }
}
