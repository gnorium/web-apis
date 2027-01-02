import EmbeddedSwiftUtilities
import WebTypes
#if CLIENT
  import DOMBuilder
#endif

/// Owned, UTF-8 callback payload copied immediately out of any transient WASM
/// bridge buffer before JavaScript releases the temporary allocation.
///
/// Storing owned bytes guarantees that escaping closures or retained `Event`
/// values can never dereference freed WASM linear memory, and makes
/// `CallbackString` genuinely `Sendable`.
public struct CallbackString: Sendable {
  private let nullTerminatedBytes: [UInt8]
  public let len: Int

  public static let empty = CallbackString(bytes: [])

  /// Copies `len` bytes from `ptr` into owned storage with a trailing NUL byte.
  public init(copying ptr: UnsafePointer<CChar>, len: Int) {
    let safeLen = len > 0 ? len : 0
    var storage: [UInt8] = []
    storage.reserveCapacity(safeLen + 1)
    if safeLen > 0 {
      for i in 0..<safeLen {
        storage.append(UInt8(bitPattern: ptr[i]))
      }
    }
    storage.append(0)
    self.nullTerminatedBytes = storage
    self.len = safeLen
  }

  /// Copies `len` bytes from `ptr` into owned storage immediately.
  public init(ptr: UnsafePointer<CChar>, len: Int) {
    self.init(copying: ptr, len: len)
  }

  /// Creates an owned callback payload from raw UTF-8 bytes (preserving
  /// interior NUL bytes and leading BOM scalars).
  public init(bytes: [UInt8]) {
    var storage: [UInt8] = []
    storage.reserveCapacity(bytes.count + 1)
    storage.append(contentsOf: bytes)
    storage.append(0)
    self.nullTerminatedBytes = storage
    self.len = bytes.count
  }

  /// Creates an owned callback payload from a Swift `String`.
  public init(_ string: String) {
    self.init(bytes: Array(string.utf8))
  }

  public var isEmpty: Bool {
    len == 0
  }

  public var utf8Bytes: ArraySlice<UInt8> {
    nullTerminatedBytes[0..<len]
  }

  public func equals(_ literal: StaticString) -> Bool {
    guard len == literal.utf8CodeUnitCount else { return false }
    return literal.withUTF8Buffer { litBuffer in
      for i in 0..<len {
        if nullTerminatedBytes[i] != litBuffer[i] {
          return false
        }
      }
      return true
    }
  }

  public func withCString<R>(_ body: (UnsafePointer<CChar>) -> R) -> R {
    nullTerminatedBytes.withUnsafeBufferPointer { buffer in
      buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { ptr in
        body(ptr)
      }
    }
  }

  public func withUTF8CString<R>(_ body: (UnsafePointer<CChar>, Int32) -> R) -> R {
    let byteCount = Int32(len)
    return nullTerminatedBytes.withUnsafeBufferPointer { buffer in
      buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { ptr in
        body(ptr, byteCount)
      }
    }
  }

  public func withUTF8Bytes<R>(_ body: (UnsafeBufferPointer<UInt8>) -> R) -> R {
    let byteCount = len
    return nullTerminatedBytes.withUnsafeBufferPointer { buffer in
      body(UnsafeBufferPointer(start: buffer.baseAddress, count: byteCount))
    }
  }

  public func toString() -> String {
    guard len > 0 else { return "" }
    return String(decoding: nullTerminatedBytes[0..<len], as: UTF8.self)
  }
}

#if CLIENT
  extension CallbackString {
    // Event properties (matching JavaScript event API)
    public var key: String {
      guard !isEmpty else { return "" }
      return withUTF8CString { ptr, count in
        EventBridgeStringReader.readCCharKey { buffer, capacity in
          event_key(ptr, count, buffer, capacity)
        }
      }
    }

    public func preventDefault() {
      guard !isEmpty else { return }
      withUTF8CString { ptr, count in
        event_preventDefault(ptr, count)
      }
    }

    public func stopPropagation() {
      guard !isEmpty else { return }
      withUTF8CString { ptr, count in
        event_stopPropagation(ptr, count)
      }
    }

    public var target: DOM.Element? {
      guard !isEmpty else { return nil }
      let targetID = withUTF8CString { ptr, count in
        event_target(ptr, count)
      }
      return targetID >= 0 ? ElementFactory.create(id: targetID) : nil
    }

    /// Returns the string `detail` of the CustomEvent stored in the JS events map,
    /// or `nil` when no string detail exists (distinct from `Optional("")` for an
    /// empty `CustomEvent(detail: "")`). Grows the buffer automatically when truncated.
    public var optionalDetail: String? {
      guard len > 0 else { return nil }
      var capacity = 4096
      var attempts = 0
      while attempts < 8 {
        attempts += 1
        var buffer = [CChar](repeating: 0, count: capacity)
        let written = withUTF8CString { ptr, count in
          event_detail(ptr, count, &buffer, Int32(capacity))
        }
        if written == -1 { return nil }
        if written < -1 {
          guard written > Int32.min else { return nil }
          let needed = Int(-written)
          guard needed > capacity, needed <= 16 * 1024 * 1024 else { return nil }
          capacity = needed
          continue
        }
        let count = Int(written)
        guard count >= 0, count <= capacity else { return nil }
        let bytes = buffer.prefix(count).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
      }
      return nil
    }

    public var detail: String {
      optionalDetail ?? ""
    }

    public var clientX: Double {
      guard !isEmpty else { return 0 }
      return withUTF8CString { ptr, count in
        event_clientX(ptr, count)
      }
    }

    public var clientY: Double {
      guard !isEmpty else { return 0 }
      return withUTF8CString { ptr, count in
        event_clientY(ptr, count)
      }
    }

    public var deltaY: Double {
      guard !isEmpty else { return 0 }
      return withUTF8CString { ptr, count in
        event_deltaY(ptr, count)
      }
    }

    public var deltaMode: Int {
      guard !isEmpty else { return 0 }
      return Int(withUTF8CString { ptr, count in
        event_deltaMode(ptr, count)
      })
    }

    public var relatedTarget: DOM.Element? {
      guard !isEmpty else { return nil }
      let targetID = withUTF8CString { ptr, count in
        event_relatedTarget(ptr, count)
      }
      return targetID >= 0 ? ElementFactory.create(id: targetID) : nil
    }
  }
#endif
