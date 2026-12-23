import Foundation

// MARK: - Snapshots

struct AppSnapshot {
    var bundleId: String
    var categories: Set<String>
    var domains: [String: DomainRecord]
    var hits: Int
    var trackerDomains: Set<String>
}

struct AppDiff: Identifiable, Hashable {
    var bundleId: String
    var newCategories: [String]
    var newDomains: [String]
    var newTrackerDomains: [String]
    var previousHits: Int
    var currentHits: Int
    var spike: Bool
    var isNewApp: Bool

    var id: String { bundleId }
    var displayName: String { BundleNames.name(for: bundleId) }
    var isKnownApp: Bool { BundleNames.isKnown(bundleId) }

    var isFlagged: Bool {
        !newCategories.isEmpty || !newDomains.isEmpty || !newTrackerDomains.isEmpty || spike
    }
}

struct ComparisonResult {
    var diffs: [AppDiff] = []
    var flagged: [AppDiff] = []
    var note: String = ""

    var newCategoryCount: Int { flagged.reduce(0) { $0 + $1.newCategories.count } }
    var newDomainCount: Int { flagged.reduce(0) { $0 + $1.newDomains.count } }
    var newTrackerCount: Int { flagged.reduce(0) { $0 + $1.newTrackerDomains.count } }
    var spikeCount: Int { flagged.filter { $0.spike }.count }
}

struct WindowApp: Identifiable {
    var bundleId: String
    var categoryCounts: [String: Int]
    var domains: [DomainRecord]
    var sensorEvents: Int
    var activityEvents: Int

    var id: String { bundleId }
    var displayName: String { BundleNames.name(for: bundleId) }
    var totalHits: Int { domains.reduce(0) { $0 + $1.hits } }
}

struct SiteGroup: Identifiable, Hashable {
    var site: String
    var domains: [DomainRecord]
    var hits: Int
    var trackerCount: Int
    var isIP: Bool = false

    var id: String { site }
}

struct DayActivity: Identifiable {
    var day: Date
    var sensorEvents: Int
    var activityEvents: Int
    var networkHits: Int

    var id: Date { day }
    var weight: Int { networkHits + sensorEvents * 10 + activityEvents * 2 }
}

struct SearchHit: Identifiable, Hashable {
    var bundleId: String
    var domain: DomainRecord?
    var matches: [String]

    var id: String { bundleId + "|" + (domain?.domain ?? "") }
    var displayName: String { BundleNames.name(for: bundleId) }
}

struct OverviewTotals {
    var apps: Int = 0
    var accessTypes: Int = 0
    var domains: Int = 0
    var trackingDomains: Int = 0
    var topTrackingDomains: [(domain: String, apps: Int, hits: Int)] = []
    var topApps: [(bundleId: String, hits: Int, accesses: Int)] = []

    static func make(reports: [PrivacyReport]) -> OverviewTotals {
        var totals = OverviewTotals()
        var appIds = Set<String>()
        var categories = Set<String>()
        var domains = Set<String>()
        var trackers = Set<String>()
        var trackerApps: [String: Set<String>] = [:]
        var trackerHits: [String: Int] = [:]
        var appHits: [String: Int] = [:]
        var appAccesses: [String: Int] = [:]

        for report in reports {
            for app in report.apps {
                appIds.insert(app.bundleId)
                appHits[app.bundleId, default: 0] += app.totalHits
                appAccesses[app.bundleId, default: 0] += app.sensorEvents.count
                for category in app.categories { categories.insert(category) }
                for record in app.domains {
                    domains.insert(record.domain)
                    if record.isTracker {
                        trackers.insert(record.domain)
                        trackerApps[record.domain, default: []].insert(app.bundleId)
                        trackerHits[record.domain, default: 0] += record.hits
                    }
                }
            }
        }

        totals.apps = appIds.count
        totals.accessTypes = categories.count
        totals.domains = domains.count
        totals.trackingDomains = trackers.count
        totals.topTrackingDomains = trackers.map { domain in
            (domain: domain, apps: trackerApps[domain]?.count ?? 0, hits: trackerHits[domain] ?? 0)
        }.sorted { a, b in
            a.apps != b.apps ? a.apps > b.apps : a.hits > b.hits
        }
        totals.topApps = appIds.map { bundleId in
            (bundleId: bundleId, hits: appHits[bundleId] ?? 0, accesses: appAccesses[bundleId] ?? 0)
        }.sorted { a, b in
            let scoreA = a.hits + a.accesses * 10
            let scoreB = b.hits + b.accesses * 10
            return scoreA != scoreB ? scoreA > scoreB : a.bundleId < b.bundleId
        }
        return totals
    }
}

// MARK: - Analysis

enum Analysis {

    // MARK: Merging reports

    static func mergeReports(_ reports: [PrivacyReport]) -> [AppRecord] {
        if reports.count == 1 { return reports[0].apps }
        var merged: [String: AppRecord] = [:]
        for report in reports {
            for app in report.apps {
                if let existing = merged[app.bundleId] {
                    merged[app.bundleId] = mergeApp(existing, app)
                } else {
                    merged[app.bundleId] = app
                }
            }
        }
        return merged.values.sorted { a, b in
            a.activityScore != b.activityScore ? a.activityScore > b.activityScore : a.bundleId < b.bundleId
        }
    }

    private static func mergeApp(_ first: AppRecord, _ second: AppRecord) -> AppRecord {
        var domains: [String: DomainRecord] = [:]
        for record in first.domains { domains[record.domain] = record }
        for record in second.domains {
            if var existing = domains[record.domain] {
                existing.hits += record.hits
                existing.isTracker = existing.isTracker || record.isTracker
                existing.nonAppHits = (existing.nonAppHits ?? 0) + (record.nonAppHits ?? 0)
                existing.firstSeen = NDJSONParser.earliest(existing.firstSeen, record.firstSeen)
                existing.lastSeen = NDJSONParser.latest(existing.lastSeen, record.lastSeen)
                if existing.context == nil { existing.context = record.context }
                for url in record.urls where !existing.urls.contains(url) && existing.urls.count < 8 { existing.urls.append(url) }
                for ip in record.ipAddresses where !existing.ipAddresses.contains(ip) && existing.ipAddresses.count < 8 { existing.ipAddresses.append(ip) }
                domains[record.domain] = existing
            } else {
                domains[record.domain] = record
            }
        }
        return AppRecord(
            bundleId: first.bundleId,
            sensorEvents: (first.sensorEvents + second.sensorEvents).sorted { $0.date < $1.date },
            activities: (first.activities + second.activities).sorted { $0.date < $1.date },
            domains: domains.values.sorted { a, b in a.hits != b.hits ? a.hits > b.hits : a.domain < b.domain }
        )
    }

    // MARK: Snapshots for comparison

    static func snapshot(of app: AppRecord) -> AppSnapshot {
        var domains: [String: DomainRecord] = [:]
        for record in app.domains {
            if let existing = domains[record.domain] {
                domains[record.domain] = existing.hits >= record.hits ? existing : record
            } else {
                domains[record.domain] = record
            }
        }
        let categories = Set(app.sensorEvents.map { $0.category })
        let trackers = Set(domains.values.filter { $0.isTracker }.map { $0.domain })
        let hits = domains.values.reduce(0) { $0 + $1.hits }
        return AppSnapshot(bundleId: app.bundleId, categories: categories, domains: domains, hits: hits, trackerDomains: trackers)
    }

    static func filteredApp(_ app: AppRecord, from: Date?, to: Date?) -> AppRecord? {
        if from == nil && to == nil { return app }
        let low = from ?? Date.distantPast
        let high = to ?? Date.distantFuture

        let sensors = app.sensorEvents.filter { $0.date >= low && $0.date <= high }
        let activities = app.activities.filter { $0.date >= low && $0.date <= high }
        let domains = app.domains.filter { record in
            let first = record.firstSeen ?? record.lastSeen
            let last = record.lastSeen ?? record.firstSeen
            guard let start = first, let end = last else { return false }
            return end >= low && start <= high
        }
        if sensors.isEmpty && activities.isEmpty && domains.isEmpty { return nil }
        return AppRecord(bundleId: app.bundleId, sensorEvents: sensors, activities: activities, domains: domains)
    }

    static func snapshots(report: PrivacyReport, from: Date? = nil, to: Date? = nil) -> [String: AppSnapshot] {
        var out: [String: AppSnapshot] = [:]
        for app in report.apps {
            guard let filtered = filteredApp(app, from: from, to: to) else { continue }
            out[app.bundleId] = snapshot(of: filtered)
        }
        return out
    }

    // MARK: Comparison

    /// Compares a baseline with a later state. Flags only meaningful changes:
    /// a new sensor or permission, a new domain, a new tracking domain, or a big activity spike.
    static func compare(baseline: [String: AppSnapshot], current: [String: AppSnapshot]) -> ComparisonResult {
        var diffs: [AppDiff] = []

        for (bundleId, now) in current {
            let before = baseline[bundleId]
            let beforeCategories = before?.categories ?? []
            let beforeDomains = before?.domains ?? [:]
            let beforeTrackers = before?.trackerDomains ?? []
            let beforeHits = before?.hits ?? 0

            let newCategories = now.categories.subtracting(beforeCategories).sorted()
            let newDomains = now.domains.keys.filter { beforeDomains[$0] == nil }.sorted()
            let newTrackers = now.trackerDomains.subtracting(beforeTrackers).sorted()

            let spike: Bool
            if before == nil {
                spike = false
            } else {
                spike = beforeHits >= 25 && now.hits >= beforeHits * 2 + 25
            }

            diffs.append(AppDiff(
                bundleId: bundleId,
                newCategories: newCategories,
                newDomains: newDomains,
                newTrackerDomains: newTrackers,
                previousHits: beforeHits,
                currentHits: now.hits,
                spike: spike,
                isNewApp: before == nil
            ))
        }

        let flagged = diffs.filter { $0.isFlagged }.sorted { a, b in
            if a.newTrackerDomains.count != b.newTrackerDomains.count { return a.newTrackerDomains.count > b.newTrackerDomains.count }
            if a.newCategories.count != b.newCategories.count { return a.newCategories.count > b.newCategories.count }
            if a.spike != b.spike { return a.spike }
            if a.newDomains.count != b.newDomains.count { return a.newDomains.count > b.newDomains.count }
            return a.bundleId < b.bundleId
        }
        return ComparisonResult(diffs: diffs, flagged: flagged)
    }

    // MARK: Domain grouping

    private static let twoPartSuffixes: Set<String> = [
        "co.uk", "org.uk", "ac.uk", "gov.uk", "me.uk",
        "com.au", "net.au", "org.au", "edu.au",
        "co.jp", "ne.jp", "or.jp", "ac.jp",
        "com.br", "com.cn", "com.mx", "com.ar", "com.co", "com.tr", "com.sg", "com.hk", "com.tw",
        "com.my", "com.ph", "com.vn", "com.pk", "com.eg", "com.sa", "com.ng", "com.ua", "com.ru", "com.pl",
        "co.in", "co.nz", "co.za", "co.kr", "co.id", "co.th", "co.ke", "co.il",
        "org.in", "net.in", "ac.in", "gov.in", "org.au", "org.nz", "org.za", "org.br", "net.br"
    ]

    static func site(of domain: String) -> String {
        let lowered = domain.lowercased()
        if lowered.contains(":") { return lowered }
        let parts = lowered.split(separator: ".").map(String.init)
        if parts.count <= 2 { return lowered }
        if parts.allSatisfy({ Int($0) != nil }) { return lowered }
        let lastTwo = parts.suffix(2).joined(separator: ".")
        if parts.count >= 3 && twoPartSuffixes.contains(lastTwo) {
            return parts.suffix(3).joined(separator: ".")
        }
        return lastTwo
    }

    static func siteGroups(for app: AppRecord) -> [SiteGroup] {
        var groups: [String: [DomainRecord]] = [:]
        for record in app.domains {
            // IP addresses are not sites: keep them together in their own group.
            let key = record.isIPAddress ? "IP addresses" : site(of: record.domain)
            groups[key, default: []].append(record)
        }
        return groups.map { key, records in
            let sorted = records.sorted { a, b in a.hits != b.hits ? a.hits > b.hits : a.domain < b.domain }
            return SiteGroup(
                site: key,
                domains: sorted,
                hits: sorted.reduce(0) { $0 + $1.hits },
                trackerCount: sorted.filter { $0.isTracker }.count,
                isIP: records.allSatisfy { $0.isIPAddress }
            )
        }.sorted { a, b in a.hits != b.hits ? a.hits > b.hits : a.site < b.site }
    }

    // MARK: Time

    static func days(in report: PrivacyReport) -> [Date] {
        var keys = Set<String>()
        for app in report.apps {
            for event in app.sensorEvents { keys.insert(Fmt.dayKey(event.date)) }
            for event in app.activities { keys.insert(Fmt.dayKey(event.date)) }
            for record in app.domains {
                if let first = record.firstSeen { keys.insert(Fmt.dayKey(first)) }
                if let last = record.lastSeen { keys.insert(Fmt.dayKey(last)) }
            }
        }
        return keys.compactMap { Fmt.dateFromDayKey($0) }.sorted()
    }

    static func window(in report: PrivacyReport, from: Date, to: Date) -> [WindowApp] {
        var out: [WindowApp] = []
        for app in report.apps {
            let sensors = app.sensorEvents.filter { $0.date >= from && $0.date <= to }
            let activities = app.activities.filter { $0.date >= from && $0.date <= to }
            let domains = app.domains.filter { record in
                let first = record.firstSeen ?? record.lastSeen
                let last = record.lastSeen ?? record.firstSeen
                guard let start = first, let end = last else { return false }
                return end >= from && start <= to
            }
            if sensors.isEmpty && activities.isEmpty && domains.isEmpty { continue }

            var counts: [String: Int] = [:]
            for event in sensors { counts[event.category, default: 0] += 1 }

            out.append(WindowApp(
                bundleId: app.bundleId,
                categoryCounts: counts,
                domains: domains.sorted { a, b in a.hits != b.hits ? a.hits > b.hits : a.domain < b.domain },
                sensorEvents: sensors.count,
                activityEvents: activities.count
            ))
        }
        return out.sorted { a, b in
            let scoreA = a.totalHits + a.sensorEvents * 10
            let scoreB = b.totalHits + b.sensorEvents * 10
            return scoreA != scoreB ? scoreA > scoreB : a.bundleId < b.bundleId
        }
    }

    static func dailyCounts(_ dates: [Date]) -> [(day: Date, count: Int)] {
        var counts: [String: Int] = [:]
        for date in dates { counts[Fmt.dayKey(date), default: 0] += 1 }
        return counts.compactMap { key, value in
            Fmt.dateFromDayKey(key).map { (day: $0, count: value) }
        }.sorted { $0.day < $1.day }
    }

    static func timeline(for app: AppRecord) -> [DayActivity] {
        var map: [String: (sensor: Int, activity: Int, hits: Int)] = [:]
        for event in app.sensorEvents { map[Fmt.dayKey(event.date), default: (0, 0, 0)].sensor += 1 }
        for event in app.activities { map[Fmt.dayKey(event.date), default: (0, 0, 0)].activity += 1 }
        for record in app.domains {
            if let day = record.lastSeen ?? record.firstSeen {
                map[Fmt.dayKey(day), default: (0, 0, 0)].hits += record.hits
            }
        }
        return map.compactMap { key, value in
            Fmt.dateFromDayKey(key).map {
                DayActivity(day: $0, sensorEvents: value.sensor, activityEvents: value.activity, networkHits: value.hits)
            }
        }.sorted { $0.day > $1.day }
    }

    // MARK: Search

    static func search(query: String, in reports: [PrivacyReport]) -> [SearchHit] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return [] }

        var hits: [String: SearchHit] = [:]
        for report in reports {
            for app in report.apps {
                let appKey = app.bundleId + "|"
                if hits[appKey] == nil,
                   app.displayName.lowercased().contains(needle) || app.bundleId.lowercased().contains(needle) {
                    hits[appKey] = SearchHit(bundleId: app.bundleId, domain: nil, matches: [])
                }
                for record in app.domains {
                    var matched: [String] = []
                    if record.domain.lowercased().contains(needle) { matched.append(record.domain) }
                    for url in record.urls where url.lowercased().contains(needle) && !matched.contains(url) {
                        matched.append(url)
                    }
                    for ip in record.ipAddresses where ip.lowercased().contains(needle) && !matched.contains(ip) {
                        matched.append(ip)
                    }
                    if let context = record.context, context.lowercased().contains(needle), !matched.contains(context) {
                        matched.append(context)
                    }
                    if matched.isEmpty { continue }

                    let key = app.bundleId + "|" + record.domain
                    if var existing = hits[key] {
                        var updated = existing.domain ?? record
                        updated.hits += record.hits
                        updated.isTracker = updated.isTracker || record.isTracker
                        updated.nonAppHits = (updated.nonAppHits ?? 0) + (record.nonAppHits ?? 0)
                        existing.domain = updated
                        for item in matched where !existing.matches.contains(item) && existing.matches.count < 6 {
                            existing.matches.append(item)
                        }
                        hits[key] = existing
                    } else {
                        var copy = record
                        copy.urls = []
                        copy.ipAddresses = []
                        hits[key] = SearchHit(bundleId: app.bundleId, domain: copy, matches: Array(matched.prefix(4)))
                    }
                }
            }
        }

        return hits.values.sorted { a, b in
            let nameA = a.displayName.lowercased()
            let nameB = b.displayName.lowercased()
            if nameA != nameB { return nameA < nameB }
            let hitsA = a.domain?.hits ?? Int.max
            let hitsB = b.domain?.hits ?? Int.max
            return hitsA > hitsB
        }
    }
}
