#if !CLIENT
  import Foundation
#endif

public final class CallbackRegistry: @unchecked Sendable {
  private struct Entry: Sendable {
    let closure: @Sendable (CallbackString) -> Void
    let once: Bool
  }

  private static let shared = CallbackRegistry()
  #if !CLIENT
    private let lock = NSLock()
  #endif
  private var entries: [Int32: Entry] = [:]
  private var nextID: Int32 = 0

  private init() {}

  internal init(initialNextID: Int32) {
    self.nextID = initialNextID >= 0 ? initialNextID : 0
  }

  #if !CLIENT
    private func withLock<T>(_ body: () -> T) -> T {
      lock.lock()
      defer { lock.unlock() }
      return body()
    }
  #else
    @inline(__always)
    private func withLock<T>(_ body: () -> T) -> T {
      body()
    }
  #endif

  /// Allocates the next available non-negative callback ID (`0...Int32.max`),
  /// wrapping from `Int32.max` to `0` and skipping occupied keys so wrap-around
  /// cannot overwrite a live callback. Caller must hold the lock.
  private func allocateIDLocked() -> Int32 {
    let start = nextID >= 0 ? nextID : 0
    var candidate = start
    while true {
      let next: Int32 = candidate == Int32.max ? 0 : candidate + 1
      if case .none = entries[candidate] {
        nextID = next
        return candidate
      }
      candidate = next
      if candidate == start {
        preconditionFailure("CallbackRegistry exhausted all callback IDs")
      }
    }
  }

  internal func registerEntry(
    _ closure: @escaping @Sendable (CallbackString) -> Void, once: Bool
  ) -> Int32 {
    withLock {
      let id = allocateIDLocked()
      entries[id] = Entry(closure: closure, once: once)
      return id
    }
  }

  internal func invokeEntry(_ id: Int32, _ eventKey: CallbackString) {
    let closure: (@Sendable (CallbackString) -> Void)? = withLock {
      guard let entry = entries[id] else { return nil }
      if entry.once {
        entries.removeValue(forKey: id)
      }
      return entry.closure
    }
    closure?(eventKey)
  }

  internal func unregisterEntry(_ id: Int32) {
    let removed = withLock {
      entries.removeValue(forKey: id)
    }
    withExtendedLifetime(removed) {}
  }

  internal func containsEntry(_ id: Int32) -> Bool {
    withLock {
      if case .some = entries[id] { return true }
      return false
    }
  }

  internal var entryCount: Int {
    withLock {
      entries.count
    }
  }

  internal func setNextID(_ id: Int32) {
    withLock {
      nextID = id >= 0 ? id : 0
    }
  }

  public static func register(_ closure: @escaping @Sendable (CallbackString) -> Void) -> Int32 {
    shared.registerEntry(closure, once: false)
  }

  /// A callback the browser calls once (a frame, a timeout, a fetch's
  /// reply): it leaves the registry as it runs. Without this every
  /// `requestAnimationFrame` kept its closure forever—a loop at 60 frames
  /// a second grew the registry by 216,000 closures an hour.
  public static func registerOnce(_ closure: @escaping @Sendable (CallbackString) -> Void) -> Int32 {
    shared.registerEntry(closure, once: true)
  }

  public static func invoke(_ id: Int32, _ eventKey: CallbackString) {
    shared.invokeEntry(id, eventKey)
  }

  public static func unregister(_ id: Int32) {
    shared.unregisterEntry(id)
  }

  internal static func contains(_ id: Int32) -> Bool {
    shared.containsEntry(id)
  }

  internal static var registeredCount: Int {
    shared.entryCount
  }
}

public func dispatchCallback(
  _ id: Int32, _ eventKeyPointer: UnsafePointer<CChar>, _ eventKeyLen: Int32
) {
  let eventKey = CallbackString(copying: eventKeyPointer, len: Int(eventKeyLen))
  CallbackRegistry.invoke(id, eventKey)
}
