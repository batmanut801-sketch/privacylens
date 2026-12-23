import Foundation

// MARK: - Records stored in a report summary

struct SensorEvent: Codable, Hashable, Identifiable {
    var id: String
    var category: String
    var date: Date
}

struct ActivityEvent: Codable, Hashable {
    var date: Date
    var kind: String
}

struct DomainRecord: Codable, Hashable, Identifiable {
    var domain: String
    var hits: Int
    var isTracker: Bool
    var firstSeen: Date?
    var lastSeen: Date?
    var context: String?
    var urls: [String] = []
    var ipAddresses: [String] = []
    /// Hits from records with initiatedType "NonAppInitiated" (background or non-app contacts).
    var nonAppHits: Int? = nil
    /// True when the export marked this record with domainClassification 2 (IP address).
    var classifiedAsIP: Bool? = nil

    var id: String { domain }

    /// True for a bare IPv6 or IPv4 address, or when the export classified the record as an IP address.
    var isIPAddress: Bool {
        if let classifiedAsIP { return classifiedAsIP }
        if domain.contains(":") { return true }
        let parts = domain.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { Int($0) != nil }
    }

    var nonAppHitCount: Int { nonAppHits ?? 0 }
}

struct AppRecord: Codable, Hashable, Identifiable {
    var bundleId: String
    var sensorEvents: [SensorEvent] = []
    var activities: [ActivityEvent] = []
    var domains: [DomainRecord] = []

    var id: String { bundleId }
    var displayName: String { BundleNames.name(for: bundleId) }
    var isKnownApp: Bool { BundleNames.isKnown(bundleId) }

    var categories: [String] {
        Array(Set(sensorEvents.map { $0.category })).sorted()
    }

    var sensorTotals: [String: Int] {
        var out: [String: Int] = [:]
        for event in sensorEvents { out[event.category, default: 0] += 1 }
        return out
    }

    var totalHits: Int {
        domains.reduce(0) { $0 + $1.hits }
    }

    var trackerDomains: [DomainRecord] {
        domains.filter { $0.isTracker }
    }

    var activityScore: Int {
        totalHits + sensorEvents.count * 10 + activities.count * 2
    }
}

struct PrivacyReport: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var importedAt: Date
    var startDate: Date?
    var endDate: Date?
    var totalLines: Int
    var parsedLines: Int
    var skippedLines: Int
    var ignoredLines: Int
    var apps: [AppRecord]
    var version: Int = 1

    var sensorsUsed: Int {
        Set(apps.flatMap { $0.categories }).count
    }

    var uniqueDomains: [String] {
        Array(Set(apps.flatMap { $0.domains.map { $0.domain } }))
    }

    var trackingDomains: [String] {
        Array(Set(apps.flatMap { $0.domains.filter { $0.isTracker }.map { $0.domain } })).sorted()
    }

    var dateRangeText: String {
        Fmt.dayRangeText(startDate, endDate)
    }
}

// MARK: - Access categories

enum AccessCatalog {
    private static let names: [String: String] = [
        "camera": "Camera",
        "cameraaccess": "Camera",
        "microphone": "Microphone",
        "microphoneaccess": "Microphone",
        "mic": "Microphone",
        "location": "Location",
        "locationalways": "Location",
        "locationwheninuse": "Location",
        "ktccservicelocation": "Location",
        "contacts": "Contacts",
        "contact": "Contacts",
        "addressbook": "Contacts",
        "ktccserviceaddressbook": "Contacts",
        "photos": "Photos",
        "photolibrary": "Photos",
        "photoslibrary": "Photos",
        "photolibraryadd": "Photos",
        "photolibraryaddonly": "Photos",
        "ktccservicephotos": "Photos",
        "medialibrary": "Media Library",
        "media": "Media Library",
        "ktccservicemedialibrary": "Media Library",
        "screenrecording": "Screen Recording",
        "screensharing": "Screen Recording",
        "bluetooth": "Bluetooth",
        "bluetoothalways": "Bluetooth",
        "bluetoothperipheral": "Bluetooth",
        "localnetwork": "Local Network",
        "calendars": "Calendars",
        "calendar": "Calendars",
        "ktccservicecalendar": "Calendars",
        "reminders": "Reminders",
        "ktccservicereminders": "Reminders",
        "motion": "Motion & Fitness",
        "motionfitness": "Motion & Fitness",
        "fitness": "Motion & Fitness",
        "health": "Health",
        "healthdata": "Health",
        "healthupdate": "Health",
        "healthshare": "Health",
        "homekit": "HomeKit",
        "home": "HomeKit",
        "files": "Files",
        "filesandfolders": "Files",
        "documentpicker": "Files",
        "tracking": "Tracking",
        "apptrackingtransparency": "Tracking",
        "speechrecognition": "Speech Recognition",
        "siri": "Siri",
        "pasteboard": "Pasteboard",
        "clipboard": "Pasteboard",
        "cameraandmicrophone": "Camera & Microphone"
    ]

    private static let icons: [String: String] = [
        "Camera": "camera.fill",
        "Microphone": "mic.fill",
        "Location": "location.fill",
        "Contacts": "person.crop.circle.fill",
        "Photos": "photo.fill",
        "Media Library": "music.note.list",
        "Screen Recording": "record.circle",
        "Bluetooth": "antenna.radiowaves.left.and.right",
        "Local Network": "network",
        "Calendars": "calendar",
        "Reminders": "checklist",
        "Motion & Fitness": "figure.walk",
        "Health": "heart.fill",
        "HomeKit": "house.fill",
        "Files": "folder.fill",
        "Tracking": "scope",
        "Speech Recognition": "waveform",
        "Siri": "mic.circle",
        "Pasteboard": "doc.on.clipboard",
        "Camera & Microphone": "camera.fill"
    ]

    /// Maps a raw category from the export to a clean display name.
    static func canonical(_ raw: String) -> String {
        let key = raw.lowercased().filter { $0.isLetter || $0.isNumber }
        if let known = names[key] { return known }
        let cleaned = raw
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return "Unknown" }
        return cleaned.split(separator: " ").map { word in
            String(word.prefix(1)).uppercased() + String(word.dropFirst())
        }.joined(separator: " ")
    }

    static func icon(for category: String) -> String {
        icons[category] ?? "lock.shield"
    }
}

// MARK: - Bundle id names

enum BundleNames {
    private static let known: [String: String] = [
        "com.apple.mobilesafari": "Safari",
        "com.apple.mobilemail": "Mail",
        "com.apple.mobilesms": "Messages",
        "com.apple.mobilecal": "Calendar",
        "com.apple.photos": "Photos",
        "com.apple.mobileslideshow": "Photos",
        "com.apple.camera": "Camera",
        "com.apple.maps": "Maps",
        "com.apple.music": "Music",
        "com.apple.appstore": "App Store",
        "com.apple.springboard": "Home & Lock Screen",
        "com.apple.mobilephone": "Phone",
        "com.apple.mobileaddressbook": "Contacts",
        "com.apple.reminders": "Reminders",
        "com.apple.health": "Health",
        "com.apple.home": "Home",
        "com.apple.weather": "Weather",
        "com.apple.news": "News",
        "com.apple.podcasts": "Podcasts",
        "com.apple.tv": "TV",
        "com.apple.notes": "Notes",
        "com.apple.documentsapp": "Files",
        "com.apple.preferences": "Settings",
        "com.apple.facetime": "FaceTime",
        "com.apple.mobilestore": "iTunes Store",
        "com.apple.bookstore": "Books",
        "com.apple.freeform": "Freeform",
        "com.apple.shortcuts": "Shortcuts",
        "com.apple.files": "Files",
        "com.apple.findmy": "Find My",
        "com.apple.voicememos": "Voice Memos",
        "com.apple.compass": "Compass",
        "com.apple.measure": "Measure",
        "com.apple.tips": "Tips",
        "com.apple.translate": "Translate",
        "com.apple.passbook": "Wallet",
        "com.apple.watch": "Watch",
        "com.apple.clock": "Clock",
        "com.apple.calculator": "Calculator",
        "com.apple.stocks": "Stocks",
        "com.apple.magnifier": "Magnifier",
        "com.apple.journey": "Journal",
        "com.apple.mobiletimer": "Clock",
        "com.apple.accessibility": "Accessibility",
        "com.apple.sharebear": "Shared with You",
        "com.apple.mobileme": "iCloud",
        "com.apple.books": "Books"
    ]

    static func name(for bundleId: String) -> String {
        known[bundleId.lowercased()] ?? bundleId
    }

    static func isKnown(_ bundleId: String) -> Bool {
        known[bundleId.lowercased()] != nil
    }
}

// MARK: - Formatting

enum Fmt {
    static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar.current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let mediumDate: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()

    static let shortDateTime: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f
    }()

    static let weekdayDay: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return f
    }()

    static let monthDay: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("d MMM")
        return f
    }()

    static func dayKey(_ date: Date) -> String {
        dayKeyFormatter.string(from: date)
    }

    static func dateFromDayKey(_ key: String) -> Date? {
        guard let date = dayKeyFormatter.date(from: key) else { return nil }
        return Calendar.current.startOfDay(for: date)
    }

    static func dayRangeText(_ start: Date?, _ end: Date?) -> String {
        switch (start, end) {
        case let (s?, e?):
            let sameYear = Calendar.current.component(.year, from: s) == Calendar.current.component(.year, from: e)
            if dayKey(s) == dayKey(e) { return mediumDate.string(from: s) }
            if sameYear {
                return "\(monthDay.string(from: s)) – \(mediumDate.string(from: e))"
            }
            return "\(mediumDate.string(from: s)) – \(mediumDate.string(from: e))"
        case let (s?, nil):
            return "From \(mediumDate.string(from: s))"
        case let (nil, e?):
            return "Until \(mediumDate.string(from: e))"
        default:
            return "No dated records"
        }
    }
}

// MARK: - Copy helpers

enum CopySupport {
    /// Newline separated text for "Copy all": the exact full domain names, in order, without duplicates.
    static func listText(_ domains: [String]) -> String {
        var seen = Set<String>()
        var out: [String] = []
        for domain in domains {
            let trimmed = domain.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || seen.contains(trimmed) { continue }
            seen.insert(trimmed)
            out.append(trimmed)
        }
        return out.joined(separator: "\n")
    }
}

// MARK: - Launch log

/// Tiny log in the app's Documents folder (visible in On My iPhone > PrivacyLens) that records the
/// last launch stages and any crash signal, so a crash on the iPhone can be diagnosed.
enum LaunchLog {
    static let fileName = "privacylens-log.txt"
    private static let maxBytes = 16_000

    static var fileURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent(fileName)
    }

    /// Last `count` lines of a log text, for the Settings screen.
    static func lastLines(_ text: String, count: Int) -> String {
        guard count > 0 else { return "" }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        return lines.suffix(count).joined(separator: "\n")
    }

    /// Appends one line. Never throws and never stops the app.
    static func write(_ message: String) {
        guard let url = fileURL else { return }
        let line = "\(Fmt.shortDateTime.string(from: Date())) \(message)\n"
        let fm = FileManager.default
        do {
            if !fm.fileExists(atPath: url.path) {
                try line.write(to: url, atomically: true, encoding: .utf8)
                return
            }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > maxBytes {
                try "PrivacyLens log\n".write(to: url, atomically: true, encoding: .utf8)
            }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            _ = try handle.seekToEnd()
            try handle.write(contentsOf: Data(line.utf8))
        } catch {
            // The log must never stop the app.
        }
    }

    static func readText() -> String {
        guard let url = fileURL else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    /// Logs uncaught exceptions and fatal signals (for example a Swift runtime trap).
    static func installCrashHandlers() {
        NSSetUncaughtExceptionHandler { exception in
            LaunchLog.write("CRASH exception \(exception.name.rawValue): \(exception.reason ?? "")")
        }
        for sig in [SIGABRT, SIGSEGV, SIGILL, SIGTRAP, SIGBUS, SIGFPE] {
            signal(sig) { signo in
                LaunchLog.writeSignal(signo)
                signal(signo, SIG_DFL)
                raise(signo)
            }
        }
    }

    /// Minimal write for a signal handler: a fixed line is appended with plain POSIX calls.
    static func writeSignal(_ signo: Int32) {
        guard let url = fileURL else { return }
        let fd = Darwin.open(url.path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        if fd < 0 { return }
        let line = "Signal \(signo): crash\n"
        _ = line.withCString { ptr in Darwin.write(fd, ptr, strlen(ptr)) }
        Darwin.close(fd)
    }
}

// MARK: - Import helpers

enum ImportSupport {
    /// Real error text and code, for an alert.
    static func errorDetail(_ error: Error) -> String {
        let ns = error as NSError
        return "\(ns.localizedDescription) (\(ns.domain) \(ns.code))"
    }

    static func byteText(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    static func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
        return exists && isDir.boolValue
    }
}
