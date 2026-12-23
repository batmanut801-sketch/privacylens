import Foundation

/// Parses a sample .ndjson file with the app's own parser and prints the counts.
/// Run: swiftc Models.swift NDJSONParser.swift ParserCheck.swift -o parsercheck && ./parsercheck samples/real-v4.ndjson
@main
enum ParserCheck {
    static func main() {
        let args = CommandLine.arguments
        guard args.count > 1 else {
            print("usage: ParserCheck <file.ndjson> [more files...]")
            exit(2)
        }

        var failures = 0
        let iso = ISO8601DateFormatter()

        for path in args.dropFirst() {
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
                print("FAIL: cannot read \(path)")
                failures += 1
                continue
            }

            let report = NDJSONParser.parse(data: data)
            let apps = report.apps
            let allDomains = apps.flatMap { $0.domains }
            let uniqueDomains = Set(allDomains.map { $0.domain })
            let trackers = Set(allDomains.filter { $0.isTracker }.map { $0.domain })
            let ipDomains = uniqueDomains.filter { domain in
                if domain.contains(":") { return true }
                let parts = domain.split(separator: ".", omittingEmptySubsequences: false)
                return parts.count == 4 && parts.allSatisfy { Int($0) != nil }
            }
            let sensorAccesses = apps.reduce(0) { $0 + $1.sensorEvents.count }
            let sensorTypes = Set(apps.flatMap { $0.categories })
            let nonAppHits = allDomains.compactMap { $0.nonAppHits }.reduce(0, +)

            print("File: \(path) (\(data.count) bytes)")
            print("  lines read: \(report.totalLines), parsed: \(report.parsedLines), skipped: \(report.skippedLines), ignored: \(report.ignoredLines)")
            print("  first problem: \(report.firstLineError ?? "none")")
            print("  apps: \(apps.count)")
            print("  sensor accesses: \(sensorAccesses), sensor types: \(sensorTypes.count) (\(sensorTypes.sorted().joined(separator: ", ")))")
            print("  unique domains: \(uniqueDomains.count), tracking domains: \(trackers.count), IP domains: \(ipDomains.count)")
            print("  non-app initiated hits: \(nonAppHits)")
            print("  date range: \(report.startDate.map { iso.string(from: $0) } ?? "nil") .. \(report.endDate.map { iso.string(from: $0) } ?? "nil")")

            if apps.isEmpty {
                print("FAIL: no apps parsed")
                failures += 1
            }
            if path.contains("real-v4") {
                if apps.count < 30 {
                    print("FAIL: expected 30+ apps")
                    failures += 1
                }
                if uniqueDomains.count < 100 {
                    print("FAIL: expected 100+ domains")
                    failures += 1
                }
                if trackers.isEmpty {
                    print("FAIL: expected tracking domains (domainType 1)")
                    failures += 1
                }
                if ipDomains.isEmpty {
                    print("FAIL: expected IP domains (domainClassification 2 / IPv6)")
                    failures += 1
                }
                if nonAppHits == 0 {
                    print("FAIL: expected non-app initiated hits")
                    failures += 1
                }
                if sensorAccesses == 0 {
                    print("FAIL: expected sensor accesses")
                    failures += 1
                }
            }
        }

        // Import helpers used by the importer: the alert must keep the real error text and code.
        let sampleError = NSError(
            domain: "NSCocoaErrorDomain",
            code: 257,
            userInfo: [NSLocalizedDescriptionKey: "You don’t have permission to view it."]
        )
        let detail = ImportSupport.errorDetail(sampleError)
        print("File: import helpers")
        print("  errorDetail: \(detail)")
        if !detail.contains("257") || !detail.contains("NSCocoaErrorDomain") || !detail.contains("permission") {
            print("FAIL: errorDetail dropped the real error text or code")
            failures += 1
        }
        if ImportSupport.byteText(690_805).isEmpty {
            print("FAIL: byteText returned an empty string")
            failures += 1
        }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ParserCheckDir-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        if !ImportSupport.isDirectory(tempDir) {
            print("FAIL: isDirectory did not detect a folder")
            failures += 1
        }
        if ImportSupport.isDirectory(URL(fileURLWithPath: args[1])) {
            print("FAIL: isDirectory called a file a folder")
            failures += 1
        }

        // Copy helpers: long press and copy buttons copy the exact full domain shown.
        let copiedList = CopySupport.listText(["sub.example.com", "example.com", "sub.example.com", "  "])
        print("File: copy helpers")
        print("  listText: \(copiedList.replacingOccurrences(of: "\n", with: " | "))")
        if copiedList != "sub.example.com\nexample.com" {
            print("FAIL: listText did not join full domains with newlines without duplicates")
            failures += 1
        }
        if !CopySupport.listText([]).isEmpty {
            print("FAIL: listText of an empty list is not empty")
            failures += 1
        }

        // Launch log helper: Settings shows only the last few lines.
        let logTail = LaunchLog.lastLines("a\nb\nc\nd\n", count: 2)
        print("File: launch log")
        print("  lastLines: \(logTail.replacingOccurrences(of: "\n", with: " | "))")
        if logTail != "c\nd" {
            print("FAIL: lastLines did not return the last lines of the log")
            failures += 1
        }
        if LaunchLog.lastLines("", count: 3) != "" || LaunchLog.lastLines("a\nb", count: 0) != "" {
            print("FAIL: lastLines of an empty log or zero count is not empty")
            failures += 1
        }

        if failures > 0 {
            print("ParserCheck FAILED (\(failures) problem(s))")
            exit(1)
        }
        print("ParserCheck OK")
    }
}
