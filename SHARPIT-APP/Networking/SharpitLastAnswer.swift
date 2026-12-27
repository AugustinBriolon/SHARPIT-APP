import Foundation
import os

/// The server's last answer to each read, kept on the iPhone, so a page seen once never waits again (`docs/adr/0102`).
///
/// A store's own `load` is run twice the first time it is asked: once over what the iPhone kept, which takes
/// milliseconds and never reaches the server, then for real. The store and its client know nothing of it: the
/// transport every read goes through answers. A read never kept throws `CancellationError`, which stores read as
/// nothing.
nonisolated enum SharpitLastAnswer {
    enum Pass { case recall, keep }

    @TaskLocal static var pass: Pass?
    /// Another one for a test.
    @TaskLocal static var disk = ActivityDiskCache.shared

    static var isRecalling: Bool { pass == .recall }

    /// Reads for `store`, painting first what the iPhone kept. Recalled once: later, what the store holds is as new.
    @MainActor
    static func load(_ store: AnyObject, _ read: () async -> Void) async {
        await recall(store, read)
        await $pass.withValue(.keep) { await read() }
    }

    /// Only what the iPhone kept, without a word to the server: a page not opened yet stands ready.
    @MainActor
    static func recall(_ store: AnyObject, _ read: () async -> Void) async {
        guard !known.contains(store) else { return }
        known.add(store)
        await $pass.withValue(.recall) { await read() }
    }

    /// One value a page reads by itself: as the iPhone kept it, nil when it did not.
    static func recalled<Value>(isolation: isolated (any Actor)? = #isolation, _ read: () async throws -> Value) async -> Value? {
        try? await $pass.withValue(.recall) { try await read() }
    }

    /// The same value asked of the server, and kept for the next opening.
    static func keeping<Value>(isolation: isolated (any Actor)? = #isolation, _ read: () async throws -> Value) async rethrows -> Value {
        try await $pass.withValue(.keep) { try await read() }
    }

    @MainActor private static let known = NSHashTable<AnyObject>.weakObjects()

    // MARK: - On the disk

    /// Counts the wipes: an answer asked for by one athlete is never kept for the next.
    private static let wipes = OSAllocatedUnfairLock(initialState: 0)
    static var generation: Int { wipes.withLock { $0 } }

    /// The files go with `ActivityDiskCache.removeAll()`.
    static func forget() { wipes.withLock { $0 += 1 } }

    /// An answer nobody read again for this long is about a day gone by.
    static let lifetime: TimeInterval = 30 * 86_400

    static func kept(for url: URL) -> Data? { disk.read(.lastAnswer, id: key(url))?.data }

    /// Kept when a page asked for it, and from then on whoever reads it: the copy is always the latest.
    static func keep(_ data: Data, for url: URL, generation asked: Int) {
        let id = key(url)
        guard asked == generation, pass == .keep || disk.has(.lastAnswer, id: id) else { return }
        disk.write(data, .lastAnswer, id: id)
    }

    /// The address without its host. Long ones would not make a file name.
    static func key(_ url: URL) -> String {
        let address = url.path() + (url.query().map { "?" + $0 } ?? "")
        return address.count < 120 ? address : String(address.utf8.reduce(into: UInt64(14_695_981_039_346_656_037)) { $0 = ($0 ^ UInt64($1)) &* 1_099_511_628_211 }, radix: 36)
    }

    @concurrent
    static func prune(now: Date = .now) async { disk.removeAll(.lastAnswer, savedBefore: now.addingTimeInterval(-lifetime)) }
}
