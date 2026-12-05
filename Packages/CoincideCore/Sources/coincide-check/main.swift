import CoincideCore
import Foundation

// Judges raw email files with Apple Intelligence on this Mac and prints the verdicts.
// Usage: swift run coincide-check message.eml [more.eml ...]
let paths = CommandLine.arguments.dropFirst()
guard !paths.isEmpty else {
    FileHandle.standardError.write(Data("usage: coincide-check <file.eml> [...]\n".utf8))
    exit(2)
}
if let reason = AppleIntelligenceClassifier.unavailableReason {
    FileHandle.standardError.write(Data("Apple Intelligence: \(reason)\n".utf8))
    exit(1)
}
let engine = FilterEngine(settings: Settings(), classifier: AppleIntelligenceClassifier())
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
