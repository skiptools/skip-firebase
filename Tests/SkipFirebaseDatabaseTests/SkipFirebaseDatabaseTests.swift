// Copyright 2024–2026 Skip
import XCTest
import OSLog
import Foundation
#if !SKIP
import FirebaseCore
import FirebaseDatabase
#else
import SkipFirebaseCore
import SkipFirebaseDatabase
#endif

let logger: Logger = Logger(subsystem: "SkipFirebaseDatabaseTests", category: "Tests")

struct Player: Codable, Equatable {
    var name: String
    var score: Double
    var tags: [String]
}

@MainActor final class SkipFirebaseDatabaseTests: XCTestCase {
    nonisolated(unsafe) fileprivate static var database: Database?

    /// A database instance that stays offline: writes are applied to the local cache and raise local events,
    /// which is all these tests need, so they never touch the network.
    var database: Database {
        if let database = Self.database {
            return database
        }
        let options = FirebaseOptions(googleAppID: "1:599015466373:ios:918f07f9e07f56b03890ec", gcmSenderID: "599015466373")
        options.projectID = "skip-firebase-demo"
        options.apiKey = "AIzaSyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
        options.databaseURL = "https://skip-firebase-demo-default-rtdb.firebaseio.com"
        FirebaseApp.configure(name: "SkipFirebaseDatabaseTests", options: options)
        let app = FirebaseApp.app(name: "SkipFirebaseDatabaseTests")!
        let database = Database.database(app: app)
        database.goOffline()
        Self.database = database
        return database
    }

    /// Fire-and-forget write. On Android the write APIs without a completion block are `async` only
    /// (an `await` would not return while offline), so use the completion-block variant.
    private func write(_ ref: DatabaseReference, _ value: Any?) {
        ref.setValue(value, withCompletionBlock: { _, _ in })
    }

    /// The first value event of the given query.
    private func firstSnapshot(of query: DatabaseQuery) async -> DataSnapshot {
        let box = SnapshotBox()
        query.observeSingleEvent(of: .value) { snapshot in
            box.snapshot = snapshot
        }
        await waitUntil { box.snapshot != nil }
        return box.snapshot!
    }

    /// The value of the first value event of the given reference.
    private func firstValue(of ref: DatabaseReference) async -> Any? {
        return await firstSnapshot(of: ref).value
    }

    func testDataEventTypeRawValues() throws {
        XCTAssertEqual(DataEventType.childAdded.rawValue, 0)
        XCTAssertEqual(DataEventType.childRemoved.rawValue, 1)
        XCTAssertEqual(DataEventType.childChanged.rawValue, 2)
        XCTAssertEqual(DataEventType.childMoved.rawValue, 3)
        XCTAssertEqual(DataEventType.value.rawValue, 4)
    }

    func testServerValuePlaceholders() throws {
        let timestamp = ServerValue.timestamp()
        XCTAssertEqual(timestamp.count, 1)
        XCTAssertEqual(timestamp[".sv"] as? String, "timestamp")

        let increment = ServerValue.increment(5)
        XCTAssertEqual(increment.count, 1)
        let inner = increment[".sv"] as? [String: Any]
        XCTAssertNotNil(inner)
        XCTAssertNotNil(inner?["increment"])
    }

    func testReferencePaths() throws {
        let ref = database.reference(withPath: "players/alice")
        XCTAssertEqual(ref.key, "alice")
        XCTAssertEqual(ref.parent?.key, "players")
        XCTAssertNil(ref.root.key)
        XCTAssertNil(ref.root.parent)
        XCTAssertEqual(ref.child("scores/round1").key, "round1")
        XCTAssertTrue(ref.url.hasSuffix("/players/alice"))
        XCTAssertEqual(ref.ref.key, "alice")
        XCTAssertEqual(database.reference().root.url, database.reference().url)

        let autoID = ref.childByAutoId()
        XCTAssertEqual(autoID.parent?.key, "alice")
        XCTAssertFalse((autoID.key ?? "").isEmpty)
        XCTAssertNotEqual(autoID.key, ref.childByAutoId().key)
    }

    func testSetValueRaisesLocalValueEvent() async throws {
        let ref = database.reference(withPath: "tests/\(UUID().uuidString)")
        write(ref, ["name": "Alice", "level": 7, "ratio": 0.5, "active": true])

        let value = await firstValue(of: ref)
        let dict = value as? [String: Any]
        XCTAssertNotNil(dict)
        XCTAssertEqual(dict?["name"] as? String, "Alice")
        XCTAssertEqual(dict?["active"] as? Bool, true)
        XCTAssertEqual(dict?["ratio"] as? Double, 0.5)
        XCTAssertEqual((dict?["level"] as? NSNumber)?.intValue, 7)
    }

    func testChildAddedAndSnapshotNavigation() async throws {
        let ref = database.reference(withPath: "tests/\(UUID().uuidString)")
        // an update only produces a complete local value when the location is already known, so write it first
        write(ref, ["a": 1])
        ref.updateChildValues(["b/c": 2], withCompletionBlock: { _, _ in })

        let snapshot: DataSnapshot = await firstSnapshot(of: ref)
        XCTAssertTrue(snapshot.exists())
        XCTAssertTrue(snapshot.hasChildren())
        XCTAssertTrue(snapshot.hasChild("a"))
        XCTAssertTrue(snapshot.hasChild("b/c"))
        XCTAssertFalse(snapshot.hasChild("missing"))
        XCTAssertEqual(snapshot.childrenCount, 2)
        XCTAssertEqual(snapshot.childSnapshot(forPath: "b/c").key, "c")
        XCTAssertEqual(snapshot.key, ref.key)

        XCTAssertEqual(childKeys(snapshot), ["a", "b"])

        let firstBox = SnapshotBox()
        ref.observeSingleEvent(of: .childAdded) { snapshot in
            firstBox.snapshot = snapshot
        }
        await waitUntil { firstBox.snapshot != nil }
        let first: DataSnapshot = firstBox.snapshot!
        XCTAssertEqual(first.key, "a")
    }

    func testRemoveValueClearsLocalData() async throws {
        let ref = database.reference(withPath: "tests/\(UUID().uuidString)")
        write(ref, "hello")
        let hello = await firstValue(of: ref)
        XCTAssertEqual(hello as? String, "hello")

        ref.removeValue(completionBlock: { _, _ in })
        let removed: DataSnapshot = await firstSnapshot(of: ref)
        XCTAssertFalse(removed.exists())
    }

    func testObserverHandlesAreRemovable() async throws {
        let ref = database.reference(withPath: "tests/\(UUID().uuidString)")
        let counter = CounterBox()

        let handle = ref.observe(.value) { _ in counter.count += 1 }
        let second = ref.observe(.value) { _ in counter.count += 1 }
        XCTAssertNotEqual(handle, second)
        write(ref, 1)
        let afterFirstWrite = await settle(counter, expected: 2)
        XCTAssertEqual(afterFirstWrite, 2)

        ref.removeObserver(withHandle: handle)
        write(ref, 2)
        let afterSecondWrite = await settle(counter, expected: 3)
        XCTAssertEqual(afterSecondWrite, 3)

        ref.removeAllObservers()
        write(ref, 3)
        let afterThirdWrite = await settle(counter, expected: 4, wait: 0.3)
        XCTAssertEqual(afterThirdWrite, 3)
    }

    func testQueryBuilders() throws {
        let ref = database.reference(withPath: "players")
        let queries: [DatabaseQuery] = [
            ref.queryOrdered(byChild: "score"),
            ref.queryOrderedByKey(),
            ref.queryOrderedByValue(),
            ref.queryOrderedByPriority(),
            ref.queryOrdered(byChild: "score").queryLimited(toFirst: 3),
            ref.queryOrdered(byChild: "score").queryLimited(toLast: 3),
            ref.queryOrdered(byChild: "score").queryStarting(atValue: 10),
            ref.queryOrdered(byChild: "score").queryStarting(atValue: 10.5, childKey: "bob"),
            ref.queryOrdered(byChild: "score").queryStarting(afterValue: 10),
            ref.queryOrdered(byChild: "name").queryStarting(afterValue: "bob", childKey: "k"),
            ref.queryOrdered(byChild: "score").queryEnding(atValue: 99),
            ref.queryOrdered(byChild: "score").queryEnding(atValue: 99, childKey: "k"),
            ref.queryOrdered(byChild: "score").queryEnding(beforeValue: 99),
            ref.queryOrdered(byChild: "name").queryEnding(beforeValue: "z", childKey: "k"),
            ref.queryOrdered(byChild: "active").queryEqual(toValue: true),
            ref.queryOrdered(byChild: "name").queryEqual(toValue: "alice"),
            ref.queryOrdered(byChild: "score").queryEqual(toValue: 5, childKey: "k"),
        ]
        // each builder returns a distinct query
        for i in 0..<queries.count {
            for j in (i + 1)..<queries.count {
                XCTAssertNotEqual(queries[i].description, queries[j].description, "queries \(i) and \(j)")
            }
        }
        XCTAssertEqual(queries[4].ref.key, "players")
    }

    func testOrderedAndLimitedQueryResults() async throws {
        let ref = database.reference(withPath: "tests/\(UUID().uuidString)")
        write(ref, [
            "alice": ["score": 30],
            "bob": ["score": 10],
            "carol": ["score": 20],
            "dave": ["score": 40],
        ])

        let top: [String] = await keys(of: ref.queryOrdered(byChild: "score").queryLimited(toLast: 2))
        XCTAssertEqual(top, ["alice", "dave"])

        let range: [String] = await keys(of: ref.queryOrdered(byChild: "score").queryStarting(atValue: 20).queryEnding(atValue: 30))
        XCTAssertEqual(range, ["carol", "alice"])

        let equal: [String] = await keys(of: ref.queryOrdered(byChild: "score").queryEqual(toValue: 10))
        XCTAssertEqual(equal, ["bob"])

        let byKey: [String] = await keys(of: ref.queryOrderedByKey().queryLimited(toFirst: 2))
        XCTAssertEqual(byKey, ["alice", "bob"])
    }

    func testTransactionOnLocalData() async throws {
        let ref = database.reference(withPath: "tests/\(UUID().uuidString)")
        write(ref, ["count": 1])

        let transactionRan = CounterBox()
        ref.runTransactionBlock({ currentData in
            var value = (currentData.value as? [String: Any]) ?? [:]
            let count = (value["count"] as? NSNumber)?.intValue ?? 0
            value["count"] = count + 1
            currentData.value = value
            transactionRan.count += 1
            return TransactionResult.success(withValue: currentData)
        }, andCompletionBlock: { error, committed, snapshot in })
        await waitUntil { transactionRan.count > 0 }
        // offline, the transaction is applied locally but cannot be committed on the server yet
        let value = await firstValue(of: ref)
        XCTAssertEqual(((value as? [String: Any])?["count"] as? NSNumber)?.intValue, 2)
    }

    func testCodableRoundTrip() async throws {
        let ref = database.reference(withPath: "tests/\(UUID().uuidString)")
        let player = Player(name: "Alice", score: 12.5, tags: ["a", "b"])
        try ref.setValue(from: player)

        let snapshot: DataSnapshot = await firstSnapshot(of: ref)
        #if SKIP
        let decoded: Player = try snapshot.decoded()
        #else
        let decoded = try snapshot.data(as: Player.self)
        #endif
        XCTAssertEqual(decoded, player)
    }

    func testPersistenceSettings() throws {
        // these must be configured before first use of a database instance, so use a separate URL
        let options = FirebaseOptions(googleAppID: "1:599015466373:ios:918f07f9e07f56b03890ec", gcmSenderID: "599015466373")
        options.projectID = "skip-firebase-persistence"
        options.apiKey = "AIzaSyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
        options.databaseURL = "https://skip-firebase-persistence-default-rtdb.firebaseio.com"
        FirebaseApp.configure(name: "SkipFirebaseDatabasePersistenceTests", options: options)
        let app = FirebaseApp.app(name: "SkipFirebaseDatabasePersistenceTests")!
        let database = Database.database(app: app)
        database.isPersistenceEnabled = false
        XCTAssertFalse(database.isPersistenceEnabled)
        database.persistenceCacheSizeBytes = 20 * 1024 * 1024
        XCTAssertEqual(database.persistenceCacheSizeBytes, 20 * 1024 * 1024)
        XCTAssertFalse(Database.sdkVersion().isEmpty)
    }

    /// Compile-time check that the wrapper API matches the iOS API; never executed.
    private func validateFirebaseWrapperAPI() async throws {
        if false {
            let db: Database = Database.database()
            let _: Database = Database.database(app: FirebaseApp.app()!)
            let _: Database = Database.database(url: "https://example.firebaseio.com")
            let _: Database = Database.database(app: FirebaseApp.app()!, url: "https://example.firebaseio.com")
            let _: FirebaseApp? = db.app
            db.goOnline()
            db.goOffline()
            db.purgeOutstandingWrites()
            db.isPersistenceEnabled = true
            db.persistenceCacheSizeBytes = 1024
            db.useEmulator(withHost: "localhost", port: 9000)
            Database.setLoggingEnabled(true)

            let ref: DatabaseReference = db.reference()
            let _: DatabaseReference = db.reference(withPath: "a/b")
            let _: DatabaseReference = db.reference(fromURL: "https://example.firebaseio.com/a")
            let _: DatabaseReference = ref.child("a")
            let _: DatabaseReference = ref.childByAutoId()
            let _: DatabaseReference? = ref.parent
            let _: DatabaseReference = ref.root
            let _: String? = ref.key
            let _: String = ref.url
            let _: Database = ref.database
            DatabaseReference.goOffline()
            DatabaseReference.goOnline()

            ref.setValue("x", withCompletionBlock: { error, ref in let _: Error? = error; let _: DatabaseReference = ref })
            ref.setValue("x", andPriority: "p", withCompletionBlock: { error, ref in })
            ref.removeValue(completionBlock: { error, ref in })
            ref.setPriority("p", withCompletionBlock: { error, ref in })
            ref.updateChildValues(["a": 1], withCompletionBlock: { error, ref in })
            try await ref.setValue("x")
            try await ref.setValue("x", andPriority: 1)
            try await ref.removeValue()
            try await ref.setPriority(1)
            try await ref.updateChildValues(["a": 1])
            try ref.setValue(from: Player(name: "a", score: 1, tags: []))

            ref.onDisconnectSetValue("x", withCompletionBlock: { error, ref in })
            ref.onDisconnectSetValue("x", andPriority: "p", withCompletionBlock: { error, ref in })
            ref.onDisconnectRemoveValue(completionBlock: { error, ref in })
            ref.onDisconnectUpdateChildValues(["a": 1], withCompletionBlock: { error, ref in })
            ref.cancelDisconnectOperations(completionBlock: { error, ref in })
            try await ref.onDisconnectSetValue("x")
            try await ref.onDisconnectRemoveValue()
            try await ref.cancelDisconnectOperations()

            ref.runTransactionBlock({ data in TransactionResult.abort() }, andCompletionBlock: { error, committed, snapshot in })
            ref.runTransactionBlock({ data in TransactionResult.abort() }, andCompletionBlock: { error, committed, snapshot in }, withLocalEvents: false)

            let handle: DatabaseHandle = ref.observe(.value) { snapshot in }
            let _: DatabaseHandle = ref.observe(.childAdded, andPreviousSiblingKeyWith: { snapshot, key in })
            let _: DatabaseHandle = ref.observe(.childChanged, with: { snapshot in }, withCancel: { error in })
            let _: DatabaseHandle = ref.observe(.childMoved, andPreviousSiblingKeyWith: { snapshot, key in }, withCancel: { error in })
            ref.observeSingleEvent(of: .value) { snapshot in }
            ref.observeSingleEvent(of: .childRemoved, andPreviousSiblingKeyWith: { snapshot, key in })
            ref.observeSingleEvent(of: .value, with: { snapshot in }, withCancel: { error in })
            ref.observeSingleEvent(of: .value, andPreviousSiblingKeyWith: { snapshot, key in }, withCancel: { error in })
            ref.getData { error, snapshot in }
            let _: DataSnapshot = try await ref.getData()
            ref.removeObserver(withHandle: handle)
            ref.removeAllObservers()
            ref.keepSynced(true)

            let query: DatabaseQuery = ref.queryOrderedByKey()
            let _: DatabaseReference = query.ref
            let _: DatabaseQuery = query.queryLimited(toFirst: 1).queryLimited(toLast: 1)
            let _: DatabaseQuery = query.queryStarting(atValue: nil)
            query.keepSynced(false)

            let snapshot: DataSnapshot = try await ref.getData()
            let _: Any? = snapshot.value
            let _: Any? = snapshot.valueInExportFormat()
            let _: Bool = snapshot.exists()
            let _: Bool = snapshot.hasChild("a")
            let _: Bool = snapshot.hasChildren()
            let _: DataSnapshot = snapshot.childSnapshot(forPath: "a")
            let _ = snapshot.childrenCount
            let _: DatabaseReference = snapshot.ref
            let _: String = snapshot.key
            let _: Any? = snapshot.priority

            let _: [AnyHashable: Any] = ServerValue.timestamp()
            let _: [AnyHashable: Any] = ServerValue.increment(1)
        }
    }

    /// Waits until the condition holds (or the timeout elapses), letting queued Firebase callbacks run.
    private func waitUntil(timeout: Double = 10.0, _ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            #if SKIP
            // the Realtime Database delivers callbacks on the (paused) Robolectric main looper
            pumpRobolectricMainLooper()
            #endif
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    /// Collects the child keys of the first value event of the query, in order.
    private func keys(of query: DatabaseQuery) async -> [String] {
        let snapshot: DataSnapshot = await firstSnapshot(of: query)
        return childKeys(snapshot)
    }

    /// The child keys of a snapshot. Synchronous because `NSEnumerator` iteration is unavailable in async contexts on iOS.
    private func childKeys(_ snapshot: DataSnapshot) -> [String] {
        var keys: [String] = []
        for child in snapshot.children {
            if let child = child as? DataSnapshot {
                keys.append(child.key)
            }
        }
        return keys
    }

    /// Waits until the counter reaches the expected value, or the wait time elapses; returns the counter value.
    private func settle(_ counter: CounterBox, expected: Int, wait: Double = 5.0) async -> Int {
        await waitUntil(timeout: wait) { counter.count >= expected }
        // allow any extra (unexpected) events to arrive
        await waitUntil(timeout: 0.15) { false }
        return counter.count
    }
}

#if SKIP
// These tests are compiled both as Robolectric unit tests and as instrumented (androidTest) tests,
// and only the former has Robolectric on its classpath, so it is looked up by reflection.
// On a device the main looper runs by itself and nothing needs to be pumped.
/* SKIP INSERT:
private fun pumpRobolectricMainLooper() {
    try {
        Class.forName("org.robolectric.shadows.ShadowLooper").getMethod("idleMainLooper").invoke(null)
    } catch (e: Throwable) {
    }
}
*/
#endif

private final class SnapshotBox: @unchecked Sendable {
    var snapshot: DataSnapshot? = nil
}

private final class CounterBox: @unchecked Sendable {
    var count = 0
}
