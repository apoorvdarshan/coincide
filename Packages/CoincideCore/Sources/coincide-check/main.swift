import CoincideCore
import Foundation

// Judges raw email files and prints the verdicts. Nothing is moved and nothing is written.
//
//   swift run coincide-check message.eml [more.eml ...]
//       Apple Intelligence on this Mac, with the default settings.
//   swift run coincide-check --settings <folder> message.eml [...]
//       The model saved in that Coincide folder (settings.json and keys.json), as the Mail extension would use it.
//       Add --fallback to use the saved fallback model instead.
var folder: URL?
var useFallback = false
var paths: [String] = []
var rest = Array(CommandLine.arguments.dropFirst())[...]
while let argument = rest.popFirst() {
    switch argument {
    case "--settings":
        guard let value = rest.popFirst() else { break }
        folder = URL(fileURLWithPath: (value as NSString).expandingTildeInPath, isDirectory: true)
    case "--fallback":
        useFallback = true
    default:
        paths.append(argument)
    }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard !paths.isEmpty else { fail("usage: coincide-check [--settings <folder> [--fallback]] <file.eml> [...]") }

var settings = Settings()
var classifier: any SpamClassifier = AppleIntelligenceClassifier()
if let folder {
    let saved = SettingsStore(directory: folder).load()
    if useFallback {
        guard let fallback = saved.fallbackSettings else { fail("No fallback model is set in \(folder.path).") }
        settings = fallback
    } else {
        settings = saved
    }
    // Every message is judged, whatever the saved on/off switch says.
    settings.enabled = true
    classifier = ClassifierFactory.make(for: settings, keys: FileKeyStore(directory: folder), bridgeDirectory: folder)
}
if settings.provider == .appleIntelligence, let reason = AppleIntelligenceClassifier.unavailableReason {
    fail("Apple Intelligence: \(reason)")
}
FileHandle.standardError.write(Data("Model: \(ClassifierFactory.sourceName(for: settings))\n".utf8))

let engine = FilterEngine(settings: settings, classifier: classifier)
for path in paths {
    guard let data = FileManager.default.contents(atPath: path) else {
        print("\(path): cannot read")
        continue
    }
    let decision = await engine.evaluate(MIMEParser.message(fromRaw: data))
    let entry = decision.entry
    let verdict = entry.verdict?.rawValue ?? "error"
    print("\(path): \(verdict) (\(String(format: "%.1f", entry.seconds))s) \(entry.reason)")
}
