import Foundation

struct ParsedReport {
    var apps: [AppRecord]
    var totalLines: Int
    var parsedLines: Int
    var skippedLines: Int
    var ignoredLines: Int
    var startDate: Date?
    var endDate: Date?
    var byteCount: Int = 0
    var firstLineError: String? = nil
    var firstLinePreview: String? = nil
}

/// Tolerant parser for Apple's App Privacy Report export (.ndjson).
/// Each line is one JSON object. Malformed lines and unknown record types are skipped.
/// Nothing rejects the whole file: the parser reads any text it can decode and reports real counts.
enum NDJSONParser {

    static func parse(fileURL: URL, progress: ((Double) -> Void)? = nil) -> ParsedReport? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return parse(data: data, progress: progress)
    }

    /// Decodes file bytes to text. Handles UTF-8 (with or without BOM), UTF-16 and Latin-1.
    static func decodeText(_ data: Data) -> String? {
        if data.isEmpty { return "" }
        let head = [UInt8](data.prefix(4))
        var text: String?
        if head.count >= 3 && head[0] == 0xEF && head[1] == 0xBB && head[2] == 0xBF {
            text = String(data: data.dropFirst(3), encoding: .utf8)
        } else if head.count >= 2 && head[0] == 0xFF && head[1] == 0xFE {
            text = String(data: data, encoding: .utf16LittleEndian) ?? String(data: data, encoding: .utf16)
        } else if head.count >= 2 && head[0] == 0xFE && head[1] == 0xFF {
            text = String(data: data, encoding: .utf16BigEndian) ?? String(data: data, encoding: .utf16)
        }
        if text == nil { text = String(data: data, encoding: .utf8) }
        if text == nil { text = String(data: data, encoding: .utf16) }
        if text == nil { text = String(data: data, encoding: .isoLatin1) }
        guard var result = text else { return nil }
        while result.hasPrefix("\u{FEFF}") { result.removeFirst() }
        return result
    }

    static func parse(data: Data, progress: ((Double) -> Void)? = nil) -> ParsedReport {
        let text = decodeText(data) ?? ""
        let lines = text.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
        let total = lines.count
        let step = max(1, total / 200)

        let state = ParseState()
        var index = 0

        for rawLine in lines {
            index += 1
            if progress != nil && (index % step == 0 || index == total) {
                progress?(Double(index) / Double(max(total, 1)))
            }
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            state.totalLines += 1
            if state.firstLinePreview == nil {
                state.firstLinePreview = String(line.prefix(140))
            }
            guard let lineData = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: lineData, options: []),
                  let record = object as? [String: Any] else {
                state.skippedLines += 1
                if state.firstLineError == nil {
                    state.firstLineError = "line \(index) is not a valid JSON object"
                }
                continue
            }
            state.consume(record)
        }

        var report = state.result()
        report.byteCount = data.count
        return report
    }

    // MARK: - Key and value helpers

    static func normKey(_ key: String) -> String {
        key.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func normalized(_ record: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        out.reserveCapacity(record.count * 2)
        for (key, value) in record {
            out[normKey(key)] = value
        }
        return out
    }

    static func string(_ value: Any?) -> String? {
        if let text = value as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let number = value as? NSNumber {
            return number.stringValue
        }
        return nil
    }

    static func int(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String { return Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    static func bool(_ value: Any?) -> Bool? {
        guard let value = value, !(value is [String: Any]), !(value is [Any]) else { return nil }
        if let number = value as? NSNumber { return number.intValue != 0 }
        if let text = value as? String {
            switch text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "yes", "1", "tracker", "tracking": return true
            case "false", "no", "0", "": return false
            default: return nil
            }
        }
        return nil
    }

    static func earliest(_ a: Date?, _ b: Date?) -> Date? {
        switch (a, b) {
        case let (x?, y?): return min(x, y)
        case let (x?, nil): return x
        case let (nil, y?): return y
        default: return nil
        }
    }

    static func latest(_ a: Date?, _ b: Date?) -> Date? {
        switch (a, b) {
        case let (x?, y?): return max(x, y)
        case let (x?, nil): return x
        case let (nil, y?): return y
        default: return nil
        }
    }

    // MARK: - Dates

    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let fallbackFormatters: [DateFormatter] = {
        let formats = [
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy-MM-dd HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd"
        ]
        return formats.map { format in
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = format
            f.isLenient = true
            return f
        }
    }()

    static func parseDateString(_ text: String) -> Date? {
        if let date = isoFractional.date(from: text) { return date }
        if let date = isoPlain.date(from: text) { return date }
        for formatter in fallbackFormatters {
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    static func date(_ value: Any?) -> Date? {
        if let text = value as? String {
            return parseDateString(text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        if let number = value as? NSNumber {
            let raw = number.doubleValue
            if raw > 1_000_000_000_000 { return Date(timeIntervalSince1970: raw / 1000) }
            if raw > 1_000_000_000 { return Date(timeIntervalSince1970: raw) }
        }
        return nil
    }

    private static let timestampKeys = ["timestamp", "time", "date", "datetime", "occurredat", "recordedat", "createdat", "starttime", "startdate", "firsttimestamp"]

    static func anyDate(in nrec: [String: Any]) -> Date? {
        for key in timestampKeys {
            if let date = date(nrec[key]) { return date }
        }
        return nil
    }

    // MARK: - Bundle id

    private static let directBundleKeys = [
        "bundleid", "bundleidentifier", "appbundleid", "appbundleidentifier",
        "appid", "applicationid", "applicationidentifier", "appidentifier", "bundle"
    ]

    private static let containerKeys = ["appinfo", "app", "application", "accessor", "process", "client", "subject"]
    private static let nestedBundleKeys = ["bundleid", "bundleidentifier", "identifier", "appid", "id", "name", "appname"]

    static func bundleId(_ nrec: [String: Any]) -> String? {
        for key in directBundleKeys {
            if let value = nrec[key], !(value is [String: Any]), let text = string(value) {
                return text
            }
        }
        for container in containerKeys {
            if let dict = nrec[container] as? [String: Any] {
                let nested = normalized(dict)
                for key in nestedBundleKeys {
                    if let text = string(nested[key]) { return text }
                }
            }
        }
        return nil
    }

    // MARK: - Domain

    /// True for a bare IPv6 address (contains colons) or a dotted IPv4 address.
    static func isIPLiteral(_ text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.contains(":") { return true }
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { Int($0) != nil }
    }

    static func normalizeDomain(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        if text.isEmpty { return nil }
        if text.contains("://"), let host = URLComponents(string: text)?.host {
            text = host.lowercased()
        }
        while text.hasSuffix(".") { text.removeLast() }
        if text.isEmpty || text.contains(" ") || text.contains("/") { return nil }
        return text
    }
}

// MARK: - Parse state

private final class AppAccumulator {
    let bundleId: String
    var sensorEvents: [SensorEvent] = []
    var activities: [ActivityEvent] = []
    var domains: [String: DomainRecord] = [:]
    var seenAccessIds = Set<String>()

    init(bundleId: String) {
        self.bundleId = bundleId
    }
}

private final class ParseState {
    var totalLines = 0
    var parsedLines = 0
    var skippedLines = 0
    var ignoredLines = 0
    var startDate: Date?
    var endDate: Date?
    var firstLineError: String?
    var firstLinePreview: String?
    private var apps: [String: AppAccumulator] = [:]

    private func app(_ bundleId: String) -> AppAccumulator {
        if let existing = apps[bundleId] { return existing }
        let created = AppAccumulator(bundleId: bundleId)
        apps[bundleId] = created
        return created
    }

    private func noteDate(_ date: Date) {
        if startDate == nil || date < startDate! { startDate = date }
        if endDate == nil || date > endDate! { endDate = date }
    }

    func consume(_ record: [String: Any]) {
        let nrec = NDJSONParser.normalized(record)
        let typeRaw = NDJSONParser.string(nrec["type"])
            ?? NDJSONParser.string(nrec["recordtype"])
            ?? NDJSONParser.string(nrec["eventtype"])
            ?? ""
        let typeLower = typeRaw.lowercased().filter { $0.isLetter }

        let hasDomain = nrec["domain"] != nil || nrec["host"] != nil || nrec["hostname"] != nil || nrec["domainname"] != nil
        let hasCategory = nrec["category"] != nil || nrec["accesstype"] != nil || nrec["sensor"] != nil || nrec["sensortype"] != nil || nrec["permission"] != nil
        let resourceText = (nrec["resource"] as? [String: Any]) == nil && nrec["resource"] != nil && NDJSONParser.string(nrec["resource"]) != nil
        let hasEvent = nrec["event"] != nil || nrec["action"] != nil || nrec["activity"] != nil

        if typeLower.contains("network") || typeLower.contains("domain") || typeLower.contains("track")
            || typeLower == "connection" || (typeLower.isEmpty && hasDomain) {
            consumeNetwork(nrec, typeLower: typeLower, forcedTracker: typeLower.contains("track"))
        } else if typeLower == "access" || typeLower.contains("sensor") || typeLower.contains("permission")
            || typeLower.contains("access") || typeLower.contains("resource")
            || (typeLower.isEmpty && (hasCategory || resourceText)) {
            consumeAccess(nrec, typeRaw: typeRaw)
        } else if typeLower.contains("activity") || typeLower.contains("foreground") || typeLower.contains("active")
            || typeLower.contains("appevent") || typeLower.contains("appenter") || typeLower.contains("appexit")
            || typeLower == "app" || (typeLower.isEmpty && hasEvent && !hasCategory) {
            consumeActivity(nrec, typeRaw: typeRaw)
        } else {
            ignoredLines += 1
        }
    }

    // MARK: Network activity

    private func consumeNetwork(_ nrec: [String: Any], typeLower: String, forcedTracker: Bool) {
        guard let bundleId = NDJSONParser.bundleId(nrec),
              let rawDomain = NDJSONParser.string(nrec["domain"])
                ?? NDJSONParser.string(nrec["host"])
                ?? NDJSONParser.string(nrec["hostname"])
                ?? NDJSONParser.string(nrec["domainname"]),
              let domain = NDJSONParser.normalizeDomain(rawDomain) else {
            skippedLines += 1
            return
        }

        let rawHits = NDJSONParser.int(nrec["hits"])
            ?? NDJSONParser.int(nrec["hitcount"])
            ?? NDJSONParser.int(nrec["count"])
            ?? NDJSONParser.int(nrec["connections"])
            ?? 1
        let hits = max(1, rawHits)

        // domainType 1 = tracking domain in Apple's export.
        var tracker = forcedTracker
        if let domainType = nrec["domaintype"] {
            if let number = domainType as? NSNumber {
                tracker = tracker || number.intValue == 1
            } else if let text = domainType as? String {
                let lowered = text.lowercased()
                tracker = tracker || lowered == "1" || lowered.contains("track") || lowered.contains("collect")
            }
        }
        for key in ["istracker", "tracker", "istracking", "tracking", "trackingdomain", "istrackingdomain", "collectsacrossapps"] {
            if let flag = NDJSONParser.bool(nrec[key]) { tracker = tracker || flag }
        }

        // domainClassification 2 = IP address, not a site.
        let classification = NDJSONParser.int(nrec["domainclassification"])

        // initiatedType "NonAppInitiated" = background or non-app contact.
        let initiated = NDJSONParser.string(nrec["initiatedtype"])?.lowercased() ?? ""
        let isNonApp = initiated.contains("nonapp") || initiated.contains("non-app") || initiated.contains("background")

        let last = NDJSONParser.anyDate(in: nrec) ?? NDJSONParser.date(nrec["lastseen"])
        let first = NDJSONParser.date(nrec["firsttimestamp"]) ?? NDJSONParser.date(nrec["firstseen"]) ?? last

        var urls: [String] = []
        if let url = NDJSONParser.string(nrec["url"]) { urls.append(url) }
        if let list = nrec["urls"] as? [Any] {
            for item in list {
                if let url = NDJSONParser.string(item), !urls.contains(url) { urls.append(url) }
            }
        }
        var ips: [String] = []
        for key in ["ipaddress", "ip", "ipv4", "ipv6"] {
            if let ip = NDJSONParser.string(nrec[key]), !ips.contains(ip) { ips.append(ip) }
        }
        if let list = nrec["ips"] as? [Any] {
            for item in list {
                if let ip = NDJSONParser.string(item), !ips.contains(ip) { ips.append(ip) }
            }
        }
        let context = NDJSONParser.string(nrec["context"]) ?? NDJSONParser.string(nrec["website"])

        let accumulator = app(bundleId)
        var entry = accumulator.domains[domain] ?? DomainRecord(
            domain: domain, hits: 0, isTracker: false, firstSeen: nil, lastSeen: nil, context: nil, urls: [], ipAddresses: []
        )
        entry.hits += hits
        entry.isTracker = entry.isTracker || tracker
        if classification == 2 || NDJSONParser.isIPLiteral(domain) {
            entry.classifiedAsIP = true
        }
        if isNonApp {
            entry.nonAppHits = (entry.nonAppHits ?? 0) + hits
        }
        entry.firstSeen = NDJSONParser.earliest(entry.firstSeen, first)
        entry.lastSeen = NDJSONParser.latest(entry.lastSeen, last ?? first)
        if entry.context == nil { entry.context = context }
        for url in urls where !entry.urls.contains(url) && entry.urls.count < 8 { entry.urls.append(url) }
        for ip in ips where !entry.ipAddresses.contains(ip) && entry.ipAddresses.count < 8 { entry.ipAddresses.append(ip) }
        accumulator.domains[domain] = entry

        if let date = entry.firstSeen { noteDate(date) }
        if let date = entry.lastSeen { noteDate(date) }
        parsedLines += 1
    }

    // MARK: Sensor and permission access

    private func consumeAccess(_ nrec: [String: Any], typeRaw: String) {
        guard let bundleId = NDJSONParser.bundleId(nrec) else {
            skippedLines += 1
            return
        }

        var rawCategory = NDJSONParser.string(nrec["category"])
            ?? NDJSONParser.string(nrec["accesstype"])
            ?? NDJSONParser.string(nrec["sensor"])
            ?? NDJSONParser.string(nrec["sensortype"])
            ?? NDJSONParser.string(nrec["permission"])
            ?? NDJSONParser.string(nrec["permissiontype"])
            ?? NDJSONParser.string(nrec["tccservice"])
        if rawCategory == nil, let resource = nrec["resource"], !(resource is [String: Any]) {
            rawCategory = NDJSONParser.string(resource)
        }
        if rawCategory == nil, !typeRaw.isEmpty, typeRaw.lowercased() != "access" {
            rawCategory = typeRaw
        }
        guard let categoryRaw = rawCategory else {
            skippedLines += 1
            return
        }

        guard let timestamp = NDJSONParser.anyDate(in: nrec) ?? NDJSONParser.date(nrec["firsttimestamp"]) else {
            skippedLines += 1
            return
        }

        let category = AccessCatalog.canonical(categoryRaw)
        let kind = (NDJSONParser.string(nrec["kind"])
            ?? NDJSONParser.string(nrec["event"])
            ?? NDJSONParser.string(nrec["action"])
            ?? "event").lowercased().filter { $0.isLetter }
        let accessId = NDJSONParser.string(nrec["identifier"]) ?? NDJSONParser.string(nrec["id"])

        let accumulator = app(bundleId)
        if let identifier = accessId, !identifier.isEmpty {
            // Apple writes two records per access (intervalBegin and intervalEnd) with the same identifier.
            // Count the access once, at its start.
            if accumulator.seenAccessIds.contains(identifier) { return }
            if kind == "intervalend" || kind == "end" { return }
            accumulator.seenAccessIds.insert(identifier)
        }

        accumulator.sensorEvents.append(SensorEvent(id: accessId ?? UUID().uuidString, category: category, date: timestamp))
        noteDate(timestamp)
        parsedLines += 1
    }

    // MARK: App activity

    private func consumeActivity(_ nrec: [String: Any], typeRaw: String) {
        guard let bundleId = NDJSONParser.bundleId(nrec),
              let timestamp = NDJSONParser.anyDate(in: nrec) else {
            skippedLines += 1
            return
        }
        let rawKind = NDJSONParser.string(nrec["event"])
            ?? NDJSONParser.string(nrec["action"])
            ?? NDJSONParser.string(nrec["kind"])
            ?? NDJSONParser.string(nrec["activity"])
            ?? NDJSONParser.string(nrec["state"])
            ?? (typeRaw.isEmpty ? "Activity" : typeRaw)
        let lowered = rawKind.lowercased()
        let kind: String
        if lowered.contains("exit") || lowered.contains("leave") || lowered.contains("background") {
            kind = "Exited foreground"
        } else if lowered.contains("enter") || lowered.contains("foreground") {
            kind = "Entered foreground"
        } else if lowered.contains("active") {
            kind = "Became active"
        } else {
            kind = rawKind
        }

        let accumulator = app(bundleId)
        accumulator.activities.append(ActivityEvent(date: timestamp, kind: kind))
        noteDate(timestamp)
        parsedLines += 1
    }

    // MARK: Result

    func result() -> ParsedReport {
        let records: [AppRecord] = apps.values.map { accumulator in
            AppRecord(
                bundleId: accumulator.bundleId,
                sensorEvents: accumulator.sensorEvents.sorted { $0.date < $1.date },
                activities: accumulator.activities.sorted { $0.date < $1.date },
                domains: accumulator.domains.values.sorted { a, b in
                    a.hits != b.hits ? a.hits > b.hits : a.domain < b.domain
                }
            )
        }.sorted { a, b in
            a.activityScore != b.activityScore ? a.activityScore > b.activityScore : a.bundleId < b.bundleId
        }

        return ParsedReport(
            apps: records,
            totalLines: totalLines,
            parsedLines: parsedLines,
            skippedLines: skippedLines,
            ignoredLines: ignoredLines,
            startDate: startDate,
            endDate: endDate,
            byteCount: 0,
            firstLineError: firstLineError,
            firstLinePreview: firstLinePreview
        )
    }
}
