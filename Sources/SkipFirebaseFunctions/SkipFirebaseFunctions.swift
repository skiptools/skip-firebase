// Copyright 2025–2026 Skip
#if !SKIP_BRIDGE
#if canImport(FirebaseFunctions)
@_exported import FirebaseFunctions
#elseif SKIP
import Foundation
import SkipFirebaseCore
import kotlinx.coroutines.flow.buffer
import kotlinx.coroutines.launch
import kotlinx.coroutines.reactive.asFlow
import kotlinx.coroutines.tasks.await

public typealias Timestamp = SkipFirebaseCore.Timestamp

// https://firebase.google.com/docs/reference/swift/firebasefunctions/api/reference/Classes/Functions
// https://firebase.google.com/docs/reference/android/com/google/firebase/functions/FirebaseFunctions

public final class HTTPSCallableOptions {
    public let requireLimitedUseAppCheckTokens: Bool

    public init(requireLimitedUseAppCheckTokens: Bool) {
        self.requireLimitedUseAppCheckTokens = requireLimitedUseAppCheckTokens
    }

    var androidOptions: com.google.firebase.functions.HttpsCallableOptions {
        let builder = com.google.firebase.functions.HttpsCallableOptions.Builder()
        builder.limitedUseAppCheckTokens = requireLimitedUseAppCheckTokens
        return builder.build()
    }
}

public final class Functions {
    public let functions: com.google.firebase.functions.FirebaseFunctions

    public init(functions: com.google.firebase.functions.FirebaseFunctions) {
        self.functions = functions
    }

    public static func functions() -> Functions {
        Functions(functions: com.google.firebase.functions.FirebaseFunctions.getInstance())
    }

    public static func functions(app: FirebaseApp) -> Functions {
        Functions(functions: com.google.firebase.functions.FirebaseFunctions.getInstance(app.app))
    }

    public static func functions(region: String) -> Functions {
        Functions(functions: com.google.firebase.functions.FirebaseFunctions.getInstance(region))
    }

    public static func functions(app: FirebaseApp, region: String) -> Functions {
        Functions(functions: com.google.firebase.functions.FirebaseFunctions.getInstance(app.app, region))
    }

    public func useEmulator(withHost host: String, port: Int) {
        functions.useEmulator(host, port)
    }

    public func httpsCallable(_ name: String) -> HTTPSCallable {
        HTTPSCallable(functions.getHttpsCallable(name))
    }

    public func httpsCallable(_ name: String, options: HTTPSCallableOptions) -> HTTPSCallable {
        HTTPSCallable(functions.getHttpsCallable(name, options.androidOptions))
    }

    public func httpsCallable(_ url: URL) -> HTTPSCallable {
        HTTPSCallable(functions.getHttpsCallableFromUrl(java.net.URL(url.absoluteString)))
    }

    public func httpsCallable(_ url: URL, options: HTTPSCallableOptions) -> HTTPSCallable {
        HTTPSCallable(functions.getHttpsCallableFromUrl(java.net.URL(url.absoluteString), options.androidOptions))
    }
}

public class HTTPSCallable: KotlinConverting<com.google.firebase.functions.HttpsCallableReference> {
    public let platformValue: com.google.firebase.functions.HttpsCallableReference

    public init(_ platformValue: com.google.firebase.functions.HttpsCallableReference) {
        self.platformValue = platformValue
    }

    // SKIP @nooverride
    public override func kotlin(nocopy: Bool = false) -> com.google.firebase.functions.HttpsCallableReference {
        platformValue
    }

    public var description: String {
        platformValue.toString()
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.platformValue == rhs.platformValue
    }

    public var timeoutInterval: TimeInterval {
        get { Double(platformValue.timeout) / 1000.0 }
        set { platformValue.setTimeout(Int64(newValue * 1000), java.util.concurrent.TimeUnit.MILLISECONDS) }
    }

    public func call(_ data: Any? = nil) async throws -> HTTPSCallableResult {
        do {
            let task = data == nil ? platformValue.call() : platformValue.call(data!.kotlin())
            return HTTPSCallableResult(try await task.await())
        } catch is com.google.firebase.functions.FirebaseFunctionsException {
            throw asNSError(functionsException: error)
        }
    }

    public func call(_ data: Any? = nil,
               completion: @escaping (HTTPSCallableResult?,
                                      Error?) -> Void) {
        (data == nil ? platformValue.call() : platformValue.call(data!.kotlin()))
        .addOnSuccessListener { httpsCallableResult in
            completion(HTTPSCallableResult(httpsCallableResult), nil)
        }
        .addOnFailureListener { exception in
            if let functionsException = exception as? com.google.firebase.functions.FirebaseFunctionsException {
                completion(nil, asNSError(functionsException: functionsException))
            } else {
                completion(nil, ErrorException(exception))
            }
        }
    }

    /// Calls a streaming function, passing each chunk to `onMessage` and then the final result (or the
    /// error) to `completion`. Neither is called once the returned task has been cancelled.
    ///
    /// `stream(_:)` offers the same as an `AsyncThrowingStream`.
    public func stream(_ data: Any? = nil,
                       onMessage: @escaping (HTTPSCallableResult) -> Void,
                       completion: @escaping (HTTPSCallableResult?,
                                              Error?) -> Void) -> HTTPSCallableStreamTask {
        let publisher = data == nil ? platformValue.stream() : platformValue.stream(data!.kotlin())
        let timeout = platformValue.timeout
        // A coroutine rather than a `Task`: cancelling a Skip `Task` does not stop a suspended
        // Flow collection, which is what ends the Android subscription.
        let scope = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.Main)
        return HTTPSCallableStreamTask(scope.launch {
            var isComplete = false
            do {
                // The Android SDK never completes a stream that closes without a result, so
                // `timeoutInterval` is enforced here too.
                kotlinx.coroutines.withTimeoutOrNull(timeout) {
                    // The unlimited buffer requests all chunks up front: the Android SDK drops any
                    // that have not been requested yet when the final result arrives.
                    publisher.asFlow()
                        .buffer(kotlinx.coroutines.channels.Channel.UNLIMITED)
                        .collect { response in
                            if let message = response as? com.google.firebase.functions.StreamResponse.Message {
                                onMessage(HTTPSCallableResult(message.message))
                            } else if let final = response as? com.google.firebase.functions.StreamResponse.Result {
                                isComplete = true
                                completion(HTTPSCallableResult(final.result), nil)
                            }
                        }
                }
                if !isComplete {
                    completion(nil, functionsError(code: com.google.firebase.functions.FirebaseFunctionsException.Code.DEADLINE_EXCEEDED, message: "The stream timed out or ended without a result"))
                }
            } catch is kotlin.coroutines.cancellation.CancellationException {
                // Cancelled by the caller, who is not called back.
            } catch is com.google.firebase.functions.FirebaseFunctionsException {
                completion(nil, asNSError(streamException: error))
            } catch {
                completion(nil, error)
            }
        })
    }
}

/// A running `HTTPSCallable.stream(_:onMessage:completion:)` call.
public final class HTTPSCallableStreamTask: @unchecked Sendable {
    private let job: kotlinx.coroutines.Job

    init(_ job: kotlinx.coroutines.Job) {
        self.job = job
    }

    /// Ends the subscription, which closes the connection to the function.
    public func cancel() {
        job.cancel()
    }
}

/// The elements of `HTTPSCallable.stream(_:)`, the counterpart of the iOS `StreamResponse`.
public enum HTTPSCallableStreamResponse {
    /// A chunk sent by the function while it is running.
    case message(HTTPSCallableResult)
    /// The return value of the function, which ends the stream.
    case result(HTTPSCallableResult)
}

public class HTTPSCallableResult: KotlinConverting<com.google.firebase.functions.HttpsCallableResult> {
    public let platformValue: com.google.firebase.functions.HttpsCallableResult

    public init(_ platformValue: com.google.firebase.functions.HttpsCallableResult) {
        self.platformValue = platformValue
    }

    // SKIP @nooverride
    public override func kotlin(nocopy: Bool = false) -> com.google.firebase.functions.HttpsCallableResult {
        platformValue
    }

    public var description: String {
        platformValue.toString()
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.platformValue == rhs.platformValue
    }

    public var data: Any {
        // Convert Kotlin/Java types (HashMap, ArrayList) to Swift types (Dictionary, Array)
        // This prevents JNI crashes when Skip's bridge tries to call .kotlin() on raw Java types
        guard let rawData = platformValue.getData() else {
            return [String: Any]()
        }
        // Convert Kotlin collections to Swift types (same approach as Firestore)
        return deepSwift(value: rawData) ?? [String: Any]()
    }
}

// The gRPC canonical status codes, matching iOS `FunctionsErrorCode`
// (FIRFunctionsErrorCode) and Firestore's `FirestoreErrorCode` 1:1. The Android
// `FirebaseFunctionsException.Code` enum is declared in this exact order, so its
// `ordinal` equals the canonical code value (OK=0 … UNAUTHENTICATED=16).
public enum FunctionsErrorCode: Int {
    case OK = 0
    case cancelled = 1
    case unknown = 2
    case invalidArgument = 3
    case deadlineExceeded = 4
    case notFound = 5
    case alreadyExists = 6
    case permissionDenied = 7
    case resourceExhausted = 8
    case failedPrecondition = 9
    case aborted = 10
    case outOfRange = 11
    case unimplemented = 12
    case `internal` = 13
    case unavailable = 14
    case dataLoss = 15
    case unauthenticated = 16
}

// Matches iOS `FunctionsErrorDomain` (FIRFunctionsErrorDomain) so callers can
// classify Functions failures by domain + code identically on both platforms.
public let FunctionsErrorDomain = "com.firebase.functions"

// Bridge an Android `FirebaseFunctionsException` to an iOS-shaped `NSError`,
// mirroring `asNSError(firestoreException:)`. Firestore's `Code` exposes a
// public `value()`; the Functions `Code` does not, but the enum's declaration
// order is the canonical gRPC order, so `ordinal` is the code value.
fileprivate func asNSError(functionsException: com.google.firebase.functions.FirebaseFunctionsException) -> Error {
    functionsError(code: functionsException.code, message: functionsException.message)
}

// Unlike `call`, the Android SDK reports the errors of a stream as INTERNAL, leaving the
// server's error object or the exception that broke the connection in `details`.
fileprivate func asNSError(streamException: com.google.firebase.functions.FirebaseFunctionsException) -> Error {
    let details = streamException.details
    if details is java.io.InterruptedIOException {
        return functionsError(code: com.google.firebase.functions.FirebaseFunctionsException.Code.DEADLINE_EXCEEDED, message: streamException.message)
    }
    if let serverError = details as? kotlin.collections.Map<Any?, Any?>,
       let status = serverError["status"] as? String,
       let code = try? com.google.firebase.functions.FirebaseFunctionsException.Code.valueOf(status) {
        return functionsError(code: code, message: serverError["message"] as? String)
    }
    return asNSError(functionsException: streamException)
}

fileprivate func functionsError(code: com.google.firebase.functions.FirebaseFunctionsException.Code, message: String?) -> Error {
    let userInfo: [String: Any] = [:]
    if let message {
        userInfo[NSLocalizedFailureReasonErrorKey] = message
    }
    return NSError(domain: FunctionsErrorDomain, code: code.ordinal, userInfo: userInfo)
}

#endif
#endif

// Compiled into Kotlin for Skip Lite, and natively over the bridge for Skip Fuse: a bridged
// `AsyncThrowingStream` would not pass cancellation on to Android.
#if os(Android)
extension HTTPSCallable {
    /// Calls a streaming function. Cancel the consuming task to end the subscription.
    // SKIP @nobridge
    public func stream(_ data: Any? = nil) -> AsyncThrowingStream<HTTPSCallableStreamResponse, Error> {
        #if SKIP
        // Not a continuation: Skip's `finish(throwing:)` closes the stream before it records the
        // error, so a consumer that is already waiting can miss it.
        let channel = kotlinx.coroutines.channels.Channel<HTTPSCallableStreamResponse>(kotlinx.coroutines.channels.Channel.UNLIMITED)
        let streamTask = stream(data, onMessage: { message in
            channel.trySend(HTTPSCallableStreamResponse.message(message))
        }, completion: { result, error in
            if let result {
                channel.trySend(HTTPSCallableStreamResponse.result(result))
            }
            channel.close(error as? Throwable)
        })
        return AsyncThrowingStream<HTTPSCallableStreamResponse, Error>(unfolding: {
            let next = channel.receiveCatching()
            if let failure = next.exceptionOrNull() {
                throw failure as! Error
            }
            return next.getOrNull()
        }, onCancel: {
            streamTask.cancel()
            channel.close()
        })
        #else
        AsyncThrowingStream<HTTPSCallableStreamResponse, Error> { continuation in
            // The bridged results are handed to the consumer and not touched here again.
            let streamTask = stream(data, onMessage: { message in
                nonisolated(unsafe) let element = HTTPSCallableStreamResponse.message(message)
                continuation.yield(element)
            }, completion: { result, error in
                if let result {
                    nonisolated(unsafe) let element = HTTPSCallableStreamResponse.result(result)
                    continuation.yield(element)
                }
                continuation.finish(throwing: error)
            })
            continuation.onTermination = { _ in
                streamTask.cancel()
            }
        }
        #endif
    }
}
#endif
