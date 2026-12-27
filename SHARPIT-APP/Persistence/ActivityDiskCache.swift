import Foundation

/// An activity's detail and streams, kept on disk as the server sent them.
///
/// An activity is read far more often than it changes, and its streams — GPS track, heart rate,
/// splits — are the heaviest read in the app. Opening one repainted a loader every time because
/// the only cache lived in a client rebuilt with each screen. The raw JSON is stored, not a
/// re-encoding: the wire types are decode-only, and the bytes the server answered are the
/// truest copy (`docs/adr/0007`: the cache is never the truth, it is the last answer).
///
/// Application Support rather than Caches: iOS may purge Caches under pressure, and the point
/// is that a session opened last week opens instantly today, offline included.
nonisolated struct ActivityDiskCache: Sendable {
    nonisolated enum Kind: String, Sendable {
        case detail
        case stream
        /// A planned session's breakdown, which Today's payload does not carry: shown at once
        /// from here while the plan is asked again.
        case plannedBreakdown
        /// A day's read (`DayReadCache`), so it opens at once after a relaunch too.
        case dayRead
        /// A list as last answered — a week of the plan, the newest page of the history — painted
        /// on a relaunch while the server is asked again.
        case listRead
        /// One planned session as the plan last answered it, steps and forecast included: opened
        /// from anywhere, offline too, whatever window it was read in.
        case plannedSession
        /// The foods the athlete already uses (`FoodShelf`), to log a meal offline.
        case foodShelf
        /// The streets under a session's course, drawn once.
        case map
        /// The server's last answer to a read, whichever page asked (`SharpitLastAnswer`).
        case lastAnswer
    }

    let directory: URL

    static let shared = ActivityDiskCache(
        directory: (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory)
            .appending(path: "ActivityCache", directoryHint: .isDirectory)
    )

    func has(_ kind: Kind, id: String) -> Bool { FileManager.default.fileExists(atPath: fileURL(kind, id: id).path) }

    func read(_ kind: Kind, id: String) -> (data: Data, savedAt: Date)? {
        let url = fileURL(kind, id: id)
        guard let data = try? Data(contentsOf: url) else { return nil }
        let savedAt = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
        return (data, savedAt)
    }

    func write(_ data: Data, _ kind: Kind, id: String) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // On the directory, so atomic writes inside it stay excluded.
        BackupExclusion.exclude(directory)
        // UntilFirstUserAuthentication — Complete would blank locked-screen widgets.
        try? data.write(
            to: fileURL(kind, id: id),
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    func remove(_ kind: Kind, id: String) {
        try? FileManager.default.removeItem(at: fileURL(kind, id: id))
    }

    func removeAll(_ kind: Kind, savedBefore date: Date) {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files where file.lastPathComponent.hasSuffix("-\(kind.rawValue).json") {
            guard let saved = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, saved < date else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Everything, at sign-out — one athlete's sessions are not the next one's.
    func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func fileURL(_ kind: Kind, id: String) -> URL {
        let safe = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id
        return directory.appending(path: "\(safe)-\(kind.rawValue).json")
    }
}

/// When a cached copy can be shown without asking the server.
nonisolated enum ActivityCachePolicy {
    /// A session's detail changes when it is linked, analysed or rated — the app's own edits
    /// rewrite the copy at once; this covers edits made on the web.
    static let detailLifetime: TimeInterval = 12 * 3600

    static func isFresh(_ kind: ActivityDiskCache.Kind, savedAt: Date, now: Date = Date()) -> Bool {
        switch kind {
        // Only streams the server said were available are ever written, and a recorded
        // session's samples do not change.
        case .stream, .map: true
        case .detail: now.timeIntervalSince(savedAt) < detailLifetime
        // A plan is edited — by the athlete, the coach, an adaptation — so its copy is shown
        // but always asked again.
        case .plannedBreakdown: false
        // `DayReadCache` decides: fresh until the app writes something new.
        case .dayRead: false
        // Painted, then always asked again.
        case .listRead: false
        // The server's copy wins as soon as it answers.
        case .plannedSession, .foodShelf, .lastAnswer: false
        }
    }

    /// A kept detail still says what the list says: a session renamed, retyped or re-timed
    /// elsewhere (on the web, or by a merge on the server) makes the copy stale whatever its age.
    static func detail(_ detail: V1ActivityDetail, agreesWith item: V1ActivityListItem) -> Bool {
        detail.title == item.title && detail.type == item.type && detail.duration == item.duration
    }
}
