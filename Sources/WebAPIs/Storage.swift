import EmbeddedSwiftUtilities

/// Result of a Web Storage read distinguishing a present value, an absent key,
/// and a refused/unavailable storage backend (e.g. blocked site data or quota/security error).
public enum StorageReadResult: Sendable, Equatable {
  case value(String)
  case missing
  case unavailable

  public static func == (lhs: StorageReadResult, rhs: StorageReadResult) -> Bool {
    switch (lhs, rhs) {
    case (.value(let a), .value(let b)):
      return stringEquals(a, b)
    case (.missing, .missing), (.unavailable, .unavailable):
      return true
    default:
      return false
    }
  }
}

/// Bounds and monotonic-growth guards for Web Storage read buffers.
internal enum StorageLimits {
  static let minReadCapacity = 2
  static let maxInitialReadCapacity = 65_536
  static let maxReadCapacity = 16 * 1024 * 1024
  static let maxReadAttempts = 8

  static func clampedInitialCapacity(_ requested: Int) -> Int {
    if requested < minReadCapacity { return minReadCapacity }
    if requested > maxInitialReadCapacity { return maxInitialReadCapacity }
    return requested
  }

  static func nextReadCapacity(current: Int, required: Int) -> Int? {
    guard required > current, required <= maxReadCapacity else { return nil }
    return required
  }
}

#if CLIENT
  /// The Web Storage API: `localStorage` (kept across sessions) and
  /// `sessionStorage` (kept for the browser session, per tab). Where the
  /// browser refuses storage (a private window, blocked site data), `getItem`
  /// returns `nil` and `setItem`/`removeItem` ignore the error; use
  /// `tryGetItem`, `trySetItem`, and `tryRemoveItem` when callers require
  /// explicit durability/failure acknowledgement.
  public struct Storage: Sendable {
    /// Whether this is `sessionStorage` rather than `localStorage`.
    let session: Bool

    init(session: Bool) {
      self.session = session
    }

    private func get(_ key: UnsafePointer<CChar>, _ keyLen: Int32, _ buffer: UnsafeMutablePointer<UInt8>, _ bufferLen: Int32)
      -> Int32
    {
      session
        ? sessionStorage_getItem(key, keyLen, buffer, bufferLen) : localStorage_getItem(key, keyLen, buffer, bufferLen)
    }

    private func set(_ key: UnsafePointer<CChar>, _ keyLen: Int32, _ value: UnsafePointer<CChar>, _ valueLen: Int32) -> Bool {
      if session {
        return sessionStorage_setItem(key, keyLen, value, valueLen) != 0
      } else {
        return localStorage_setItem(key, keyLen, value, valueLen) != 0
      }
    }

    private func remove(_ key: UnsafePointer<CChar>, _ keyLen: Int32) -> Bool {
      if session {
        return sessionStorage_removeItem(key, keyLen) != 0
      } else {
        return localStorage_removeItem(key, keyLen) != 0
      }
    }

    /// The value kept under `key`, growing the buffer automatically when
    /// longer than the bounded initial `capacity`. Returns `nil` when missing
    /// or when storage is unavailable.
    public func getItem(_ key: String, capacity: Int = 1024) -> String? {
      switch tryGetItem(key, capacity: capacity) {
      case .value(let text): return text
      case .missing, .unavailable: return nil
      }
    }

    public func getItem(_ key: StaticString) -> String? {
      switch tryGetItem(key) {
      case .value(let text): return text
      case .missing, .unavailable: return nil
      }
    }

    /// Result-bearing variant of `getItem` that distinguishes a missing key
    /// from an unavailable/throwing storage backend.
    public func tryGetItem(_ key: String, capacity: Int = 1024) -> StorageReadResult {
      var keyBuffer = Array(key.utf8)
      keyBuffer.append(0)
      return keyBuffer.withUnsafeBufferPointer { keyPtr in
        keyPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: keyBuffer.count) {
          keyPointer in
          readValue(keyPointer, Int32(keyBuffer.count - 1), initialCapacity: capacity)
        }
      }
    }

    public func tryGetItem(_ key: StaticString) -> StorageReadResult {
      key.withUTF8Buffer { keyBuffer in
        keyBuffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: keyBuffer.count) {
          keyPointer in
          readValue(keyPointer, Int32(keyBuffer.count), initialCapacity: 1024)
        }
      }
    }

    private func readValue(
      _ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32, initialCapacity: Int
    ) -> StorageReadResult {
      var capacity = StorageLimits.clampedInitialCapacity(initialCapacity)
      var attempts = 0
      while attempts < StorageLimits.maxReadAttempts {
        attempts += 1
        var buffer = [UInt8](repeating: 0, count: capacity)
        let len = get(keyPointer, keyLen, &buffer, Int32(capacity))
        if len == Int32.min { return .unavailable }
        if len == -1 { return .missing }
        if len < -1 {
          guard let next = StorageLimits.nextReadCapacity(current: capacity, required: Int(-len)) else {
            return .unavailable
          }
          capacity = next
          continue
        }
        guard Int(len) <= capacity else { return .unavailable }
        return .value(String(decoding: buffer[0..<Int(len)], as: UTF8.self))
      }
      return .unavailable
    }

    public func setItem(_ key: String, _ value: String) {
      _ = trySetItem(key, value)
    }

    public func setItem(_ key: StaticString, _ value: String) {
      _ = trySetItem(key, value)
    }

    public func setItem(_ key: StaticString, _ value: StaticString) {
      _ = trySetItem(key, value)
    }

    /// Result-bearing variant of `setItem`: returns `true` when the browser
    /// persisted the value and `false` if storage refused it (e.g. quota or privacy mode).
    @discardableResult
    public func trySetItem(_ key: String, _ value: String) -> Bool {
      var keyBuffer = Array(key.utf8)
      keyBuffer.append(0)
      var valueBuffer = Array(value.utf8)
      valueBuffer.append(0)

      return keyBuffer.withUnsafeBufferPointer { keyPtr in
        keyPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: keyBuffer.count) {
          keyPointer in
          valueBuffer.withUnsafeBufferPointer { valPtr in
            valPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: valueBuffer.count) {
              valuePointer in
              set(
                keyPointer, Int32(keyBuffer.count - 1), valuePointer, Int32(valueBuffer.count - 1))
            }
          }
        }
      }
    }

    @discardableResult
    public func trySetItem(_ key: StaticString, _ value: String) -> Bool {
      var valueBuffer = Array(value.utf8)
      valueBuffer.append(0)

      return key.withUTF8Buffer { keyBuf in
        keyBuf.baseAddress!.withMemoryRebound(to: CChar.self, capacity: keyBuf.count) {
          keyPointer in
          valueBuffer.withUnsafeBufferPointer { valPtr in
            valPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: valueBuffer.count) {
              valuePointer in
              set(
                keyPointer, Int32(keyBuf.count), valuePointer, Int32(valueBuffer.count - 1))
            }
          }
        }
      }
    }

    @discardableResult
    public func trySetItem(_ key: StaticString, _ value: StaticString) -> Bool {
      key.withUTF8Buffer { keyBuffer in
        value.withUTF8Buffer { valueBuffer in
          keyBuffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: keyBuffer.count) {
            keyPointer in
            valueBuffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: valueBuffer.count)
            { valuePointer in
              set(
                keyPointer, Int32(keyBuffer.count), valuePointer, Int32(valueBuffer.count))
            }
          }
        }
      }
    }

    public func removeItem(_ key: String) {
      _ = tryRemoveItem(key)
    }

    public func removeItem(_ key: StaticString) {
      _ = tryRemoveItem(key)
    }

    @discardableResult
    public func tryRemoveItem(_ key: String) -> Bool {
      var keyBuffer = Array(key.utf8)
      keyBuffer.append(0)

      return keyBuffer.withUnsafeBufferPointer { keyPtr in
        keyPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: keyBuffer.count) {
          keyPointer in
          remove(keyPointer, Int32(keyBuffer.count - 1))
        }
      }
    }

    @discardableResult
    public func tryRemoveItem(_ key: StaticString) -> Bool {
      key.withUTF8Buffer { keyBuffer in
        keyBuffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: keyBuffer.count) {
          keyPointer in
          remove(keyPointer, Int32(keyBuffer.count))
        }
      }
    }
  }

  public let localStorage = Storage(session: false)
  public let sessionStorage = Storage(session: true)

  @_extern(wasm, module: "env", name: "localStorage_getItem")
  func localStorage_getItem(
    _ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32, _ buffer: UnsafeMutablePointer<UInt8>,
    _ bufferLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "localStorage_setItem")
  func localStorage_setItem(
    _ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32, _ valuePointer: UnsafePointer<CChar>,
    _ valueLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "localStorage_removeItem")
  func localStorage_removeItem(_ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "sessionStorage_getItem")
  func sessionStorage_getItem(
    _ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32, _ buffer: UnsafeMutablePointer<UInt8>,
    _ bufferLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "sessionStorage_setItem")
  func sessionStorage_setItem(
    _ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32, _ valuePointer: UnsafePointer<CChar>,
    _ valueLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "sessionStorage_removeItem")
  func sessionStorage_removeItem(_ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32) -> Int32
#endif
