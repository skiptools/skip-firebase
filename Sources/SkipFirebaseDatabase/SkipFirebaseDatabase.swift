// Copyright 2025–2026 Skip
#if !SKIP_BRIDGE
#if canImport(FirebaseDatabase)
@_exported import FirebaseDatabase
#elseif SKIP
import Foundation
import SkipFirebaseCore

// https://firebase.google.com/docs/reference/swift/firebasedatabase/api/reference/Classes/Database
// https://firebase.google.com/docs/reference/android/com/google/firebase/database/FirebaseDatabase

/// A handle that identifies an observer attached with `observe(_:with:)`, to be passed to `removeObserver(withHandle:)`.
///
/// This is a `UInt` on iOS. Skip recommends avoiding unsigned types (Kotlin does not convert integer
/// literals to them), so it is an `Int` here; code should treat the handle as opaque.
public typealias DatabaseHandle = Int

/// The kind of event an observer is interested in.
///
/// The raw values match the iOS `DataEventType`.
public enum DataEventType: Int {
    /// A new child node is added to a location.
    case childAdded = 0
    /// A child node is removed from a location.
    case childRemoved = 1
    /// A child node at a location changes.
    case childChanged = 2
    /// A child node moves relative to the other child nodes at a location.
    case childMoved = 3
    /// Any data changes at a location or, recursively, at any child node.
    case value = 4
}

// MARK: - Database

public final class Database {
    public let database: com.google.firebase.database.FirebaseDatabase

    public init(database: com.google.firebase.database.FirebaseDatabase) {
        self.database = database
    }

    public static func database() -> Database {
        Database(database: com.google.firebase.database.FirebaseDatabase.getInstance())
    }

    public static func database(app: FirebaseApp) -> Database {
        Database(database: com.google.firebase.database.FirebaseDatabase.getInstance(app.app))
    }

    public static func database(url: String) -> Database {
        Database(database: com.google.firebase.database.FirebaseDatabase.getInstance(url))
    }

    public static func database(app: FirebaseApp, url: String) -> Database {
        Database(database: com.google.firebase.database.FirebaseDatabase.getInstance(app.app, url))
    }

    /// The version of the underlying Firebase Database SDK.
    public static func sdkVersion() -> String {
        com.google.firebase.database.FirebaseDatabase.getSdkVersion()
    }

    /// Enables verbose logging in the default database instance.
    ///
    /// On Android logging is configured per database instance, so this applies to `Database.database()`.
    public static func setLoggingEnabled(_ enabled: Bool) {
        let instance = com.google.firebase.database.FirebaseDatabase.getInstance()
        instance.setLogLevel(enabled ? com.google.firebase.database.Logger.Level.DEBUG : com.google.firebase.database.Logger.Level.NONE)
    }

    /// The `FirebaseApp` this database belongs to.
    public var app: FirebaseApp? {
        FirebaseApp(app: database.getApp())
    }

    /// Returns a `DatabaseReference` to the root of the database.
    public func reference() -> DatabaseReference {
        DatabaseReference(ref: database.getReference())
    }

    /// Returns a `DatabaseReference` to the given path.
    public func reference(withPath path: String) -> DatabaseReference {
        DatabaseReference(ref: database.getReference(path))
    }

    /// Returns a `DatabaseReference` for the given URL, which must belong to this database.
    public func reference(fromURL databaseUrl: String) -> DatabaseReference {
        DatabaseReference(ref: database.getReferenceFromUrl(databaseUrl))
    }

    /// Shuts down our connection to the Firebase Database backend until `goOnline()` is called.
    public func goOffline() {
        database.goOffline()
    }

    /// Resumes our connection to the Firebase Database backend after a previous `goOffline()` call.
    public func goOnline() {
        database.goOnline()
    }

    /// Purges all pending writes that have not yet been acknowledged by the server.
    public func purgeOutstandingWrites() {
        database.purgeOutstandingWrites()
    }

    /// Whether disk persistence is enabled.
    ///
    /// This must be set before any other use of the database instance. The Android SDK
    /// does not allow reading the value back, so the getter reports what was last set through this API.
    public var isPersistenceEnabled: Bool {
        get { databaseSettingsStore.persistenceEnabled(database) }
        set {
            database.setPersistenceEnabled(newValue)
            databaseSettingsStore.setPersistenceEnabled(database, newValue)
        }
    }

    /// The approximate maximum size in bytes of the disk persistence cache (default 10MB).
    ///
    /// This must be set before any other use of the database instance. The Android SDK
    /// does not allow reading the value back, so the getter reports what was last set through this API.
    public var persistenceCacheSizeBytes: Int {
        get { databaseSettingsStore.cacheSize(database) }
        set {
            database.setPersistenceCacheSizeBytes(Int64(newValue))
            databaseSettingsStore.setCacheSize(database, newValue)
        }
    }

    /// Connects this database instance to the Realtime Database emulator.
    public func useEmulator(withHost host: String, port: Int) {
        database.useEmulator(host, port)
    }
}

/// The Android SDK only exposes setters for persistence settings. Keep the last values set so the Swift getters can answer.
private final class DatabaseSettingsStore {
    private let lock = NSLock()
    private var persistence: [Int: Bool] = [:]
    private var cacheSizes: [Int: Int] = [:]

    func persistenceEnabled(_ database: com.google.firebase.database.FirebaseDatabase) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return persistence[database.hashCode()] ?? false
    }

    func setPersistenceEnabled(_ database: com.google.firebase.database.FirebaseDatabase, _ enabled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        persistence[database.hashCode()] = enabled
    }

    func cacheSize(_ database: com.google.firebase.database.FirebaseDatabase) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return cacheSizes[database.hashCode()] ?? 10 * 1024 * 1024
    }

    func setCacheSize(_ database: com.google.firebase.database.FirebaseDatabase, _ size: Int) {
        lock.lock()
        defer { lock.unlock() }
        cacheSizes[database.hashCode()] = size
    }
}

private let databaseSettingsStore = DatabaseSettingsStore()

// MARK: - DatabaseQuery

// https://firebase.google.com/docs/reference/swift/firebasedatabase/api/reference/Classes/DatabaseQuery
// https://firebase.google.com/docs/reference/android/com/google/firebase/database/Query

/// A `DatabaseQuery` instance represents a query over the data at a particular location.
///
/// You create one by calling one of the query methods (such as `queryLimited(toFirst:)`) on a `DatabaseReference`.
public class DatabaseQuery: Hashable, KotlinConverting<com.google.firebase.database.Query> {
    public let query: com.google.firebase.database.Query

    public init(query: com.google.firebase.database.Query) {
        self.query = query
    }

    // SKIP @nooverride
    public override func kotlin(nocopy: Bool = false) -> com.google.firebase.database.Query {
        query
    }

    public var description: String {
        query.toString()
    }

    public static func == (lhs: DatabaseQuery, rhs: DatabaseQuery) -> Bool {
        lhs.query == rhs.query
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(query.hashCode())
    }

    /// The `DatabaseReference` to the location of this query.
    public var ref: DatabaseReference {
        DatabaseReference(ref: query.getRef())
    }

    // MARK: Observers

    /// Attaches a listener for the given event type. The block is invoked with the current data and again whenever it changes.
    @discardableResult
    public func observe(_ eventType: DataEventType, with block: @escaping (DataSnapshot) -> Void) -> DatabaseHandle {
        return attachDatabaseObserver(self, eventType, false, { snapshot, _ in block(snapshot) }, nil)
    }

    @discardableResult
    public func observe(_ eventType: DataEventType, andPreviousSiblingKeyWith block: @escaping (DataSnapshot, String?) -> Void) -> DatabaseHandle {
        return attachDatabaseObserver(self, eventType, false, block, nil)
    }

    @discardableResult
    public func observe(_ eventType: DataEventType, with block: @escaping (DataSnapshot) -> Void, withCancel cancelBlock: ((Error) -> Void)?) -> DatabaseHandle {
        return attachDatabaseObserver(self, eventType, false, { snapshot, _ in block(snapshot) }, cancelBlock)
    }

    @discardableResult
    public func observe(_ eventType: DataEventType, andPreviousSiblingKeyWith block: @escaping (DataSnapshot, String?) -> Void, withCancel cancelBlock: ((Error) -> Void)?) -> DatabaseHandle {
        return attachDatabaseObserver(self, eventType, false, block, cancelBlock)
    }

    /// Attaches a listener for the given event type that is removed after it has fired once.
    public func observeSingleEvent(of eventType: DataEventType, with block: @escaping (DataSnapshot) -> Void) {
        _ = attachDatabaseObserver(self, eventType, true, { snapshot, _ in block(snapshot) }, nil)
    }

    public func observeSingleEvent(of eventType: DataEventType, andPreviousSiblingKeyWith block: @escaping (DataSnapshot, String?) -> Void) {
        _ = attachDatabaseObserver(self, eventType, true, block, nil)
    }

    public func observeSingleEvent(of eventType: DataEventType, with block: @escaping (DataSnapshot) -> Void, withCancel cancelBlock: ((Error) -> Void)?) {
        _ = attachDatabaseObserver(self, eventType, true, { snapshot, _ in block(snapshot) }, cancelBlock)
    }

    public func observeSingleEvent(of eventType: DataEventType, andPreviousSiblingKeyWith block: @escaping (DataSnapshot, String?) -> Void, withCancel cancelBlock: ((Error) -> Void)?) {
        _ = attachDatabaseObserver(self, eventType, true, block, cancelBlock)
    }

    /// Gets the value of the query, preferring the server and falling back to the local cache when offline.
    public func getData(completion: @escaping (Error?, DataSnapshot?) -> Void) {
        query.get()
            .addOnSuccessListener { snapshot in completion(nil, DataSnapshot(snapshot: snapshot)) }
            .addOnFailureListener { exception in completion(asNSError(databaseException: exception), nil) }
    }

    /// Gets the value of the query, preferring the server and falling back to the local cache when offline.
    public func getData() async throws -> DataSnapshot {
        return try await withCheckedThrowingContinuation { continuation in
            getData { error, snapshot in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: snapshot!)
                }
            }
        }
    }

    /// Detaches the observer with the given handle (as returned from `observe`).
    public func removeObserver(withHandle handle: DatabaseHandle) {
        databaseObserverRegistry.remove(handle)
    }

    /// Detaches every observer that was attached to this exact location and query.
    public func removeAllObservers() {
        databaseObserverRegistry.removeAll(query)
    }

    /// Keeps the data at this location synchronized with the server, even when no observers are attached.
    public func keepSynced(_ keepSynced: Bool) {
        query.keepSynced(keepSynced)
    }

    // MARK: Ordering and limiting

    public func queryLimited(toFirst limit: Int) -> DatabaseQuery {
        DatabaseQuery(query: query.limitToFirst(limit))
    }

    public func queryLimited(toLast limit: Int) -> DatabaseQuery {
        DatabaseQuery(query: query.limitToLast(limit))
    }

    public func queryOrdered(byChild key: String) -> DatabaseQuery {
        DatabaseQuery(query: query.orderByChild(key))
    }

    public func queryOrderedByKey() -> DatabaseQuery {
        DatabaseQuery(query: query.orderByKey())
    }

    public func queryOrderedByValue() -> DatabaseQuery {
        DatabaseQuery(query: query.orderByValue())
    }

    public func queryOrderedByPriority() -> DatabaseQuery {
        DatabaseQuery(query: query.orderByPriority())
    }

    // MARK: Ranges

    public func queryStarting(atValue startValue: Any?) -> DatabaseQuery {
        switch databaseRangeValue(startValue) {
        case .string(let s): return DatabaseQuery(query: query.startAt(s))
        case .bool(let b): return DatabaseQuery(query: query.startAt(b))
        case .number(let d): return DatabaseQuery(query: query.startAt(d))
        }
    }

    public func queryStarting(atValue startValue: Any?, childKey: String?) -> DatabaseQuery {
        switch databaseRangeValue(startValue) {
        case .string(let s): return DatabaseQuery(query: query.startAt(s, childKey))
        case .bool(let b): return DatabaseQuery(query: query.startAt(b, childKey))
        case .number(let d): return DatabaseQuery(query: query.startAt(d, childKey))
        }
    }

    public func queryStarting(afterValue startAfterValue: Any?) -> DatabaseQuery {
        switch databaseRangeValue(startAfterValue) {
        case .string(let s): return DatabaseQuery(query: query.startAfter(s))
        case .bool(let b): return DatabaseQuery(query: query.startAfter(b))
        case .number(let d): return DatabaseQuery(query: query.startAfter(d))
        }
    }

    public func queryStarting(afterValue startAfterValue: Any?, childKey: String?) -> DatabaseQuery {
        switch databaseRangeValue(startAfterValue) {
        case .string(let s): return DatabaseQuery(query: query.startAfter(s, childKey))
        case .bool(let b): return DatabaseQuery(query: query.startAfter(b, childKey))
        case .number(let d): return DatabaseQuery(query: query.startAfter(d, childKey))
        }
    }

    public func queryEnding(atValue endValue: Any?) -> DatabaseQuery {
        switch databaseRangeValue(endValue) {
        case .string(let s): return DatabaseQuery(query: query.endAt(s))
        case .bool(let b): return DatabaseQuery(query: query.endAt(b))
        case .number(let d): return DatabaseQuery(query: query.endAt(d))
        }
    }

    public func queryEnding(atValue endValue: Any?, childKey: String?) -> DatabaseQuery {
        switch databaseRangeValue(endValue) {
        case .string(let s): return DatabaseQuery(query: query.endAt(s, childKey))
        case .bool(let b): return DatabaseQuery(query: query.endAt(b, childKey))
        case .number(let d): return DatabaseQuery(query: query.endAt(d, childKey))
        }
    }

    public func queryEnding(beforeValue endValue: Any?) -> DatabaseQuery {
        switch databaseRangeValue(endValue) {
        case .string(let s): return DatabaseQuery(query: query.endBefore(s))
        case .bool(let b): return DatabaseQuery(query: query.endBefore(b))
        case .number(let d): return DatabaseQuery(query: query.endBefore(d))
        }
    }

    public func queryEnding(beforeValue endValue: Any?, childKey: String?) -> DatabaseQuery {
        switch databaseRangeValue(endValue) {
        case .string(let s): return DatabaseQuery(query: query.endBefore(s, childKey))
        case .bool(let b): return DatabaseQuery(query: query.endBefore(b, childKey))
        case .number(let d): return DatabaseQuery(query: query.endBefore(d, childKey))
        }
    }

    public func queryEqual(toValue value: Any?) -> DatabaseQuery {
        switch databaseRangeValue(value) {
        case .string(let s): return DatabaseQuery(query: query.equalTo(s))
        case .bool(let b): return DatabaseQuery(query: query.equalTo(b))
        case .number(let d): return DatabaseQuery(query: query.equalTo(d))
        }
    }

    public func queryEqual(toValue value: Any?, childKey: String?) -> DatabaseQuery {
        switch databaseRangeValue(value) {
        case .string(let s): return DatabaseQuery(query: query.equalTo(s, childKey))
        case .bool(let b): return DatabaseQuery(query: query.equalTo(b, childKey))
        case .number(let d): return DatabaseQuery(query: query.equalTo(d, childKey))
        }
    }
}

/// Range bounds can be a string, a boolean or a number (or null, which the Android SDK treats as a null string).
private enum DatabaseRangeValue {
    case string(String?)
    case bool(Bool)
    case number(Double)
}

private func databaseRangeValue(_ value: Any?) -> DatabaseRangeValue {
    guard let value = value else {
        return DatabaseRangeValue.string(nil)
    }
    if let s = value as? String {
        return DatabaseRangeValue.string(s)
    } else if let b = value as? Bool {
        return DatabaseRangeValue.bool(b)
    } else if let n = value as? NSNumber {
        return DatabaseRangeValue.number(n.doubleValue)
    } else if value is NSNull {
        return DatabaseRangeValue.string(nil)
    } else {
        return DatabaseRangeValue.string(String(describing: value))
    }
}

// MARK: - DatabaseReference

// https://firebase.google.com/docs/reference/swift/firebasedatabase/api/reference/Classes/DatabaseReference
// https://firebase.google.com/docs/reference/android/com/google/firebase/database/DatabaseReference

/// A `DatabaseReference` represents a particular location in your database and can be used for reading or writing data to that location.
public class DatabaseReference: DatabaseQuery {
    /// The underlying Android reference.
    public var databaseReference: com.google.firebase.database.DatabaseReference {
        self.query as! com.google.firebase.database.DatabaseReference
    }

    public init(ref: com.google.firebase.database.DatabaseReference) {
        super.init(query: ref)
    }

    /// Gets a `DatabaseReference` for the location at the specified relative path.
    public func child(_ pathString: String) -> DatabaseReference {
        DatabaseReference(ref: databaseReference.child(pathString))
    }

    /// Generates a new child location using a unique key and returns a `DatabaseReference` to it.
    public func childByAutoId() -> DatabaseReference {
        DatabaseReference(ref: databaseReference.push())
    }

    /// The parent of this location, or `nil` for the root.
    public var parent: DatabaseReference? {
        guard let parent = databaseReference.getParent() else { return nil }
        return DatabaseReference(ref: parent)
    }

    /// The root of the database.
    public var root: DatabaseReference {
        DatabaseReference(ref: databaseReference.getRoot())
    }

    /// The last path component of this location, or `nil` for the root.
    public var key: String? {
        databaseReference.getKey()
    }

    /// The full URL of this location.
    public var url: String {
        databaseReference.toString()
    }

    /// The `Database` this reference belongs to.
    public var database: Database {
        Database(database: databaseReference.getDatabase())
    }

    /// Shuts down the connection of the default database until `goOnline()` is called.
    public static func goOffline() {
        com.google.firebase.database.FirebaseDatabase.getInstance().goOffline()
    }

    /// Resumes the connection of the default database after a previous `goOffline()`.
    public static func goOnline() {
        com.google.firebase.database.FirebaseDatabase.getInstance().goOnline()
    }

    // MARK: Writing

    public func setValue(_ value: Any?, withCompletionBlock block: @escaping (Error?, DatabaseReference) -> Void) {
        databaseReference.setValue(databaseKotlinValue(value), databaseCompletionListener(block))
    }

    public func setValue(_ value: Any?, andPriority priority: Any?, withCompletionBlock block: @escaping (Error?, DatabaseReference) -> Void) {
        databaseReference.setValue(databaseKotlinValue(value), databaseKotlinValue(priority), databaseCompletionListener(block))
    }

    public func removeValue(completionBlock block: @escaping (Error?, DatabaseReference) -> Void) {
        databaseReference.removeValue(databaseCompletionListener(block))
    }

    public func setPriority(_ priority: Any?, withCompletionBlock block: @escaping (Error?, DatabaseReference) -> Void) {
        databaseReference.setPriority(databaseKotlinValue(priority), databaseCompletionListener(block))
    }

    public func updateChildValues(_ values: [AnyHashable: Any], withCompletionBlock block: @escaping (Error?, DatabaseReference) -> Void) {
        databaseReference.updateChildren(databaseKotlinMap(values), databaseCompletionListener(block))
    }

    /// Encodes an `Encodable` value and writes it to this location.
    ///
    /// The value is encoded to JSON first, so it should encode to a keyed container (or a primitive).
    public func setValue<T: Encodable>(from value: T, completion: ((Error?) -> Void)? = nil) throws {
        let encoded = try DatabaseEncoder().encode(value)
        if let completion = completion {
            setValue(encoded, withCompletionBlock: { error, _ in completion(error) })
        } else {
            setValue(encoded, withCompletionBlock: { _, _ in })
        }
    }

    // MARK: Async writes

    /// Writes data to this location and returns once the server has acknowledged the write.
    ///
    /// Like on iOS, the async call does not return while the client is offline.
    @discardableResult
    public func setValue(_ value: Any?) async throws -> DatabaseReference {
        return try await withCheckedThrowingContinuation { continuation in
            setValue(value, withCompletionBlock: { error, ref in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ref)
                }
            })
        }
    }

    @discardableResult
    public func setValue(_ value: Any?, andPriority priority: Any?) async throws -> DatabaseReference {
        return try await withCheckedThrowingContinuation { continuation in
            setValue(value, andPriority: priority, withCompletionBlock: { error, ref in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ref)
                }
            })
        }
    }

    @discardableResult
    public func removeValue() async throws -> DatabaseReference {
        return try await withCheckedThrowingContinuation { continuation in
            removeValue(completionBlock: { error, ref in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ref)
                }
            })
        }
    }

    @discardableResult
    public func setPriority(_ priority: Any?) async throws -> DatabaseReference {
        return try await withCheckedThrowingContinuation { continuation in
            setPriority(priority, withCompletionBlock: { error, ref in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ref)
                }
            })
        }
    }

    @discardableResult
    public func updateChildValues(_ values: [AnyHashable: Any]) async throws -> DatabaseReference {
        return try await withCheckedThrowingContinuation { continuation in
            updateChildValues(values, withCompletionBlock: { error, ref in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ref)
                }
            })
        }
    }

    // MARK: Disconnect operations

    public func onDisconnectSetValue(_ value: Any?, withCompletionBlock block: @escaping (Error?, DatabaseReference) -> Void) {
        databaseReference.onDisconnect().setValue(databaseKotlinValue(value), databaseCompletionListener(block))
    }

    public func onDisconnectSetValue(_ value: Any?, andPriority priority: Any?, withCompletionBlock block: @escaping (Error?, DatabaseReference) -> Void) {
        databaseOnDisconnectSetValue(self, value, priority, block)
    }

    public func onDisconnectRemoveValue(completionBlock block: @escaping (Error?, DatabaseReference) -> Void) {
        databaseReference.onDisconnect().removeValue(databaseCompletionListener(block))
    }

    public func onDisconnectUpdateChildValues(_ values: [AnyHashable: Any], withCompletionBlock block: @escaping (Error?, DatabaseReference) -> Void) {
        databaseReference.onDisconnect().updateChildren(databaseKotlinMap(values), databaseCompletionListener(block))
    }

    public func cancelDisconnectOperations(withCompletionBlock block: ((Error?, DatabaseReference) -> Void)?) {
        if let block = block {
            databaseReference.onDisconnect().cancel(databaseCompletionListener(block))
        } else {
            databaseReference.onDisconnect().cancel()
        }
    }

    // MARK: Async disconnect operations

    @discardableResult
    public func onDisconnectSetValue(_ value: Any?) async throws -> DatabaseReference {
        return try await withCheckedThrowingContinuation { continuation in
            onDisconnectSetValue(value, withCompletionBlock: { error, ref in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ref)
                }
            })
        }
    }

    @discardableResult
    public func onDisconnectSetValue(_ value: Any?, andPriority priority: Any?) async throws -> DatabaseReference {
        return try await withCheckedThrowingContinuation { continuation in
            onDisconnectSetValue(value, andPriority: priority, withCompletionBlock: { error, ref in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ref)
                }
            })
        }
    }

    @discardableResult
    public func onDisconnectRemoveValue() async throws -> DatabaseReference {
        return try await withCheckedThrowingContinuation { continuation in
            onDisconnectRemoveValue(completionBlock: { error, ref in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ref)
                }
            })
        }
    }

    @discardableResult
    public func onDisconnectUpdateChildValues(_ values: [AnyHashable: Any]) async throws -> DatabaseReference {
        return try await withCheckedThrowingContinuation { continuation in
            onDisconnectUpdateChildValues(values, withCompletionBlock: { error, ref in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ref)
                }
            })
        }
    }

    @discardableResult
    public func cancelDisconnectOperations() async throws -> DatabaseReference {
        return try await withCheckedThrowingContinuation { continuation in
            cancelDisconnectOperations(withCompletionBlock: { error, ref in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ref)
                }
            })
        }
    }

    // MARK: Transactions

    /// Atomically modifies the data at this location.
    ///
    /// The block is called with the current value and may be called multiple times if there is contention.
    /// Return `TransactionResult.success(withValue:)` with the modified data, or `TransactionResult.abort()`.
    public func runTransactionBlock(_ block: @escaping (MutableData) -> TransactionResult) {
        databaseReference.runTransaction(DatabaseTransactionHandler(block: block, completion: nil), true)
    }

    public func runTransactionBlock(_ block: @escaping (MutableData) -> TransactionResult, andCompletionBlock completionBlock: @escaping (Error?, Bool, DataSnapshot?) -> Void) {
        databaseReference.runTransaction(DatabaseTransactionHandler(block: block, completion: completionBlock), true)
    }

    public func runTransactionBlock(_ block: @escaping (MutableData) -> TransactionResult, andCompletionBlock completionBlock: ((Error?, Bool, DataSnapshot?) -> Void)?, withLocalEvents: Bool) {
        databaseReference.runTransaction(DatabaseTransactionHandler(block: block, completion: completionBlock), withLocalEvents)
    }
}

// MARK: - DataSnapshot

// https://firebase.google.com/docs/reference/swift/firebasedatabase/api/reference/Classes/DataSnapshot
// https://firebase.google.com/docs/reference/android/com/google/firebase/database/DataSnapshot

/// A `DataSnapshot` contains data from a database location. It is an immutable copy of the data at the time it was read.
public class DataSnapshot: KotlinConverting<com.google.firebase.database.DataSnapshot> {
    public let snapshot: com.google.firebase.database.DataSnapshot

    public init(snapshot: com.google.firebase.database.DataSnapshot) {
        self.snapshot = snapshot
    }

    // SKIP @nooverride
    public override func kotlin(nocopy: Bool = false) -> com.google.firebase.database.DataSnapshot {
        snapshot
    }

    public var description: String {
        snapshot.toString()
    }

    /// The data in this snapshot as native Swift types (`String`, `Bool`, numbers, `[String: Any]` and `[Any]`).
    ///
    /// Integers arrive as `Int64` and fractional numbers as `Double`. Like on iOS, an empty location yields `NSNull`.
    public var value: Any? {
        guard let value = snapshot.getValue() else {
            return NSNull.null
        }
        return deepSwift(value: value)
    }

    /// The data in this snapshot including priorities (`.value` / `.priority` keys), suitable for re-uploading.
    public func valueInExportFormat() -> Any? {
        guard let value = snapshot.getValue(true) else {
            return NSNull.null
        }
        return deepSwift(value: value)
    }

    /// Whether this snapshot contains a non-null value.
    public func exists() -> Bool {
        snapshot.exists()
    }

    /// Whether the given child path exists in this snapshot.
    public func hasChild(_ childPathString: String) -> Bool {
        snapshot.hasChild(childPathString)
    }

    /// Whether this snapshot has any children.
    public func hasChildren() -> Bool {
        snapshot.hasChildren()
    }

    /// A snapshot of the data at the given relative path.
    public func childSnapshot(forPath childPathString: String) -> DataSnapshot {
        DataSnapshot(snapshot: snapshot.child(childPathString))
    }

    /// The number of immediate children.
    public var childrenCount: Int {
        Int(snapshot.getChildrenCount())
    }

    /// The immediate children, in the order of the query that produced this snapshot.
    ///
    /// On iOS this is an `NSEnumerator`; on Android it is an array of `DataSnapshot`, which supports
    /// the same `for child in snapshot.children` iteration.
    public var children: [DataSnapshot] {
        var result: [DataSnapshot] = []
        for child in snapshot.getChildren() {
            result.append(DataSnapshot(snapshot: child))
        }
        return result
    }

    // NOTE: use return-type inference on Android:
    //   let model: MyModel = try snapshot.decoded()
    // On iOS use `data(as: MyModel.self)` instead. This mirrors `DocumentSnapshot.decoded()`
    // in SkipFirebaseFirestore: the transpiler cannot forward a `T.Type` parameter, so the
    // generic type is inferred from the return type instead.
    @inline(__always)
    public func decoded<T: Decodable>() throws -> T {
        return try DatabaseDecoder().decode(from: value)
    }

    /// The `DatabaseReference` for the location of this snapshot.
    public var ref: DatabaseReference {
        DatabaseReference(ref: snapshot.getRef())
    }

    /// The key (last path component) of this snapshot's location. Empty for the root.
    public var key: String {
        snapshot.getKey() ?? ""
    }

    /// The priority of the data in this snapshot.
    public var priority: Any? {
        guard let priority = snapshot.getPriority() else {
            return nil
        }
        return deepSwift(value: priority)
    }
}

// MARK: - MutableData

// https://firebase.google.com/docs/reference/swift/firebasedatabase/api/reference/Classes/MutableData
// https://firebase.google.com/docs/reference/android/com/google/firebase/database/MutableData

/// Mutable data handed to a transaction block, representing the current value at the transaction's location.
public class MutableData: KotlinConverting<com.google.firebase.database.MutableData> {
    public let mutableData: com.google.firebase.database.MutableData

    public init(mutableData: com.google.firebase.database.MutableData) {
        self.mutableData = mutableData
    }

    // SKIP @nooverride
    public override func kotlin(nocopy: Bool = false) -> com.google.firebase.database.MutableData {
        mutableData
    }

    public var description: String {
        mutableData.toString()
    }

    /// The data at this location. Assign a new value (or `nil` to delete) to modify it.
    public var value: Any? {
        get {
            guard let value = mutableData.getValue() else {
                return NSNull.null
            }
            return deepSwift(value: value)
        }
        set {
            mutableData.setValue(databaseKotlinValue(newValue))
        }
    }

    public var priority: Any? {
        get {
            guard let priority = mutableData.getPriority() else {
                return nil
            }
            return deepSwift(value: priority)
        }
        set {
            mutableData.setPriority(databaseKotlinValue(newValue))
        }
    }

    public func hasChildren() -> Bool {
        mutableData.hasChildren()
    }

    public func hasChild(atPath path: String) -> Bool {
        mutableData.hasChild(path)
    }

    public func childData(byAppendingPath path: String) -> MutableData {
        MutableData(mutableData: mutableData.child(path))
    }

    public var childrenCount: Int {
        Int(mutableData.getChildrenCount())
    }

    public var children: [MutableData] {
        var result: [MutableData] = []
        for child in mutableData.getChildren() {
            result.append(MutableData(mutableData: child))
        }
        return result
    }

    public var key: String? {
        mutableData.getKey()
    }
}

/// The outcome of a transaction block: commit the (modified) data or abort the transaction.
public class TransactionResult {
    public let result: com.google.firebase.database.Transaction.Result

    public init(result: com.google.firebase.database.Transaction.Result) {
        self.result = result
    }

    /// Commits the given data as the new value at the transaction's location.
    public static func success(withValue value: MutableData) -> TransactionResult {
        TransactionResult(result: com.google.firebase.database.Transaction.success(value.mutableData))
    }

    /// Aborts the transaction, leaving the data untouched.
    public static func abort() -> TransactionResult {
        TransactionResult(result: com.google.firebase.database.Transaction.abort())
    }
}

// MARK: - ServerValue

// https://firebase.google.com/docs/reference/swift/firebasedatabase/api/reference/Classes/ServerValue
// https://firebase.google.com/docs/reference/android/com/google/firebase/database/ServerValue

/// Placeholder values that the server replaces when a write is applied.
public class ServerValue {
    /// A placeholder for the server's timestamp, in milliseconds since the Unix epoch.
    public static func timestamp() -> [AnyHashable: Any] {
        return [".sv": "timestamp"]
    }

    /// A placeholder that atomically increments the number stored at the location by `delta`.
    public static func increment(_ delta: NSNumber) -> [AnyHashable: Any] {
        if delta is Double || delta is Float {
            return [".sv": ["increment": delta.doubleValue]]
        }
        return [".sv": ["increment": delta.int64Value]]
    }

    // On iOS the parameter is an `NSNumber`, which Swift literals convert to implicitly.
    // Kotlin cannot do that, so Android also accepts the native number types.

    public static func increment(_ delta: Int) -> [AnyHashable: Any] {
        return [".sv": ["increment": Int64(delta)]]
    }

    public static func increment(_ delta: Int64) -> [AnyHashable: Any] {
        return [".sv": ["increment": delta]]
    }

    public static func increment(_ delta: Double) -> [AnyHashable: Any] {
        return [".sv": ["increment": delta]]
    }
}

// MARK: - Codable support

/// Encodes a `Codable` value to the JSON-like value written to the database.
public class DatabaseEncoder {
    public init() {}

    public func encode<T: Encodable>(_ value: T) throws -> Any {
        let data = try JSONEncoder().encode(value)
        return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }
}

/// Decodes the value of a `DataSnapshot` into a `Decodable` type.
public class DatabaseDecoder {
    public init() {}

    // SKIP DECLARE: public inline fun <reified T : Decodable> decode(from: Any?): T
    public func decode<T: Decodable>(from value: Any?) throws -> T {
        let jsonData = try JSONSerialization.data(withJSONObject: value ?? NSNull.null, options: [.fragmentsAllowed])
        let decoder = JSONDecoder()
        /* SKIP INSERT:
        return decoder.decode(T::class, from = jsonData)
        */
        // SKIP REPLACE:
        return try decoder.decode(T.self, from: jsonData)
    }
}

// MARK: - Errors

/// The domain of errors reported by the Realtime Database (the same value iOS uses).
public let DatabaseErrorDomain = "com.firebase"

/// The error codes the iOS SDK reports. Any other Android error is reported as `unknown`.
public enum DatabaseErrorCode: Int {
    case permissionDenied = 1
    case unavailable = 2
    case writeCanceled = 3
    case unknown = 9999
}

fileprivate func asNSError(databaseError: com.google.firebase.database.DatabaseError) -> Error {
    var userInfo: [String: Any] = [:]
    userInfo[NSLocalizedDescriptionKey] = databaseError.message
    if let details = databaseError.details {
        userInfo[NSLocalizedFailureReasonErrorKey] = details
    }
    let code: Int
    switch databaseError.code {
    case com.google.firebase.database.DatabaseError.PERMISSION_DENIED:
        code = DatabaseErrorCode.permissionDenied.rawValue
    case com.google.firebase.database.DatabaseError.UNAVAILABLE,
        com.google.firebase.database.DatabaseError.NETWORK_ERROR,
        com.google.firebase.database.DatabaseError.DISCONNECTED:
        code = DatabaseErrorCode.unavailable.rawValue
    case com.google.firebase.database.DatabaseError.WRITE_CANCELED:
        code = DatabaseErrorCode.writeCanceled.rawValue
    default:
        code = DatabaseErrorCode.unknown.rawValue
    }
    return NSError(domain: DatabaseErrorDomain, code: code, userInfo: userInfo)
}

/// Errors surfaced through a `Task` carry no code, only a message ("Firebase Database error: Permission denied").
fileprivate func asNSError(databaseException exception: Exception) -> Error {
    let message = exception.message ?? "Firebase Database error"
    var userInfo: [String: Any] = [:]
    userInfo[NSLocalizedDescriptionKey] = message
    let code: Int
    if message.contains("Permission denied") {
        code = DatabaseErrorCode.permissionDenied.rawValue
    } else if message.contains("unavailable") || message.contains("network") || message.contains("disconnected") {
        code = DatabaseErrorCode.unavailable.rawValue
    } else {
        code = DatabaseErrorCode.unknown.rawValue
    }
    return NSError(domain: DatabaseErrorDomain, code: code, userInfo: userInfo)
}

// MARK: - Value conversion

/// Converts a Swift value to the Kotlin representation the Android SDK accepts.
fileprivate func databaseKotlinValue(_ value: Any?) -> Any? {
    guard let value = value else {
        return nil
    }
    if value is NSNull {
        return nil
    }
    return value.kotlin()
}

fileprivate func databaseKotlinMap(_ values: [AnyHashable: Any]) -> Map<String, Any> {
    return values.kotlin() as! Map<String, Any>
}

fileprivate func databaseCompletionListener(_ block: @escaping (Error?, DatabaseReference) -> Void) -> com.google.firebase.database.DatabaseReference.CompletionListener {
    return com.google.firebase.database.DatabaseReference.CompletionListener { error, ref in
        block(error == nil ? nil : asNSError(databaseError: error!), DatabaseReference(ref: ref))
    }
}

fileprivate func databaseOnDisconnectSetValue(_ reference: DatabaseReference, _ value: Any?, _ priority: Any?, _ block: ((Error?, DatabaseReference) -> Void)?) {
    let onDisconnect = reference.databaseReference.onDisconnect()
    let kotlinValue = databaseKotlinValue(value)
    // OnDisconnect.setValue(value, priority) accepts a String or a double priority
    if let priority = priority as? String {
        if let block = block {
            onDisconnect.setValue(kotlinValue, priority, databaseCompletionListener(block))
        } else {
            onDisconnect.setValue(kotlinValue, priority)
        }
    } else if let priority = priority as? NSNumber {
        if let block = block {
            onDisconnect.setValue(kotlinValue, priority.doubleValue, databaseCompletionListener(block))
        } else {
            onDisconnect.setValue(kotlinValue, priority.doubleValue)
        }
    } else {
        if let block = block {
            onDisconnect.setValue(kotlinValue, databaseCompletionListener(block))
        } else {
            onDisconnect.setValue(kotlinValue)
        }
    }
}

// MARK: - Observers

/// Tracks the listeners attached through `observe`, so they can be detached by handle.
private final class DatabaseObserverRegistry {
    private let lock = NSLock()
    private var lastID = 0
    private var records: [Int: DatabaseObserverRecord] = [:]

    func register(_ query: com.google.firebase.database.Query, valueListener: com.google.firebase.database.ValueEventListener?, childListener: com.google.firebase.database.ChildEventListener?) -> Int {
        lock.lock()
        defer { lock.unlock() }
        lastID += 1
        records[lastID] = DatabaseObserverRecord(query: query, valueListener: valueListener, childListener: childListener)
        return lastID
    }

    func remove(_ id: Int) {
        lock.lock()
        let record = records.removeValue(forKey: id)
        lock.unlock()
        record?.detach()
    }

    func removeAll(_ query: com.google.firebase.database.Query) {
        var matching: [DatabaseObserverRecord] = []
        lock.lock()
        for (id, record) in records {
            if record.query == query {
                matching.append(record)
                records.removeValue(forKey: id)
            }
        }
        lock.unlock()
        for record in matching {
            record.detach()
        }
    }
}

private final class DatabaseObserverRecord {
    let query: com.google.firebase.database.Query
    let valueListener: com.google.firebase.database.ValueEventListener?
    let childListener: com.google.firebase.database.ChildEventListener?

    init(query: com.google.firebase.database.Query, valueListener: com.google.firebase.database.ValueEventListener?, childListener: com.google.firebase.database.ChildEventListener?) {
        self.query = query
        self.valueListener = valueListener
        self.childListener = childListener
    }

    func detach() {
        if let valueListener = valueListener {
            query.removeEventListener(valueListener)
        }
        if let childListener = childListener {
            query.removeEventListener(childListener)
        }
    }
}

private let databaseObserverRegistry = DatabaseObserverRegistry()

fileprivate func attachDatabaseObserver(_ databaseQuery: DatabaseQuery, _ eventType: DataEventType, _ single: Bool, _ block: @escaping (DataSnapshot, String?) -> Void, _ cancel: ((Error) -> Void)?) -> DatabaseHandle {
    let query = databaseQuery.query
    if eventType == DataEventType.value {
        let listener = DatabaseValueListener(block: block, cancel: cancel)
        if single {
            query.addListenerForSingleValueEvent(listener)
            return 0
        }
        let id = databaseObserverRegistry.register(query, valueListener: listener, childListener: nil)
        query.addValueEventListener(listener)
        return id
    }

    let listener = DatabaseChildListener(eventType: eventType, block: block, cancel: cancel)
    let id = databaseObserverRegistry.register(query, valueListener: nil, childListener: listener)
    if single {
        listener.removeAfterFirstEventID = id
    }
    query.addChildEventListener(listener)
    return id
}

// SKIP @nobridge
private final class DatabaseValueListener: com.google.firebase.database.ValueEventListener {
    private let block: (DataSnapshot, String?) -> Void
    private let cancel: ((Error) -> Void)?

    init(block: @escaping (DataSnapshot, String?) -> Void, cancel: ((Error) -> Void)?) {
        self.block = block
        self.cancel = cancel
    }

    public override func onDataChange(_ snapshot: com.google.firebase.database.DataSnapshot) {
        block(DataSnapshot(snapshot: snapshot), nil)
    }

    public override func onCancelled(_ error: com.google.firebase.database.DatabaseError) {
        if let cancel = cancel {
            cancel(asNSError(databaseError: error))
        }
    }
}

// SKIP @nobridge
private final class DatabaseChildListener: com.google.firebase.database.ChildEventListener {
    private let eventType: DataEventType
    private let block: (DataSnapshot, String?) -> Void
    private let cancel: ((Error) -> Void)?
    /// When set, the observer is detached after the first matching event (for `observeSingleEvent`).
    var removeAfterFirstEventID: Int? = nil
    private var fired = false

    init(eventType: DataEventType, block: @escaping (DataSnapshot, String?) -> Void, cancel: ((Error) -> Void)?) {
        self.eventType = eventType
        self.block = block
        self.cancel = cancel
    }

    private func deliver(_ type: DataEventType, _ snapshot: com.google.firebase.database.DataSnapshot, _ previousChildName: String?) {
        if type != eventType {
            return
        }
        if let id = removeAfterFirstEventID {
            if fired {
                return
            }
            fired = true
            databaseObserverRegistry.remove(id)
        }
        block(DataSnapshot(snapshot: snapshot), previousChildName)
    }

    public override func onChildAdded(_ snapshot: com.google.firebase.database.DataSnapshot, _ previousChildName: String?) {
        deliver(DataEventType.childAdded, snapshot, previousChildName)
    }

    public override func onChildChanged(_ snapshot: com.google.firebase.database.DataSnapshot, _ previousChildName: String?) {
        deliver(DataEventType.childChanged, snapshot, previousChildName)
    }

    public override func onChildRemoved(_ snapshot: com.google.firebase.database.DataSnapshot) {
        deliver(DataEventType.childRemoved, snapshot, nil)
    }

    public override func onChildMoved(_ snapshot: com.google.firebase.database.DataSnapshot, _ previousChildName: String?) {
        deliver(DataEventType.childMoved, snapshot, previousChildName)
    }

    public override func onCancelled(_ error: com.google.firebase.database.DatabaseError) {
        if let cancel = cancel {
            cancel(asNSError(databaseError: error))
        }
    }
}

// SKIP @nobridge
private final class DatabaseTransactionHandler: com.google.firebase.database.Transaction.Handler {
    private let block: (MutableData) -> TransactionResult
    private let completion: ((Error?, Bool, DataSnapshot?) -> Void)?

    init(block: @escaping (MutableData) -> TransactionResult, completion: ((Error?, Bool, DataSnapshot?) -> Void)?) {
        self.block = block
        self.completion = completion
    }

    public override func doTransaction(_ currentData: com.google.firebase.database.MutableData) -> com.google.firebase.database.Transaction.Result {
        return block(MutableData(mutableData: currentData)).result
    }

    public override func onComplete(_ error: com.google.firebase.database.DatabaseError?, _ committed: Bool, _ currentData: com.google.firebase.database.DataSnapshot?) {
        guard let completion = completion else {
            return
        }
        let swiftError: Error? = error == nil ? nil : asNSError(databaseError: error!)
        let snapshot: DataSnapshot? = currentData == nil ? nil : DataSnapshot(snapshot: currentData!)
        completion(swiftError, committed, snapshot)
    }
}

#endif
#endif
