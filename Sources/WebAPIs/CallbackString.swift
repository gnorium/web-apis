import WebTypes
#if CLIENT
  import DOMBuilder

  public struct CallbackString: @unchecked Sendable {
    let ptr: UnsafePointer<CChar>
    public let len: Int

    public var isEmpty: Bool {
      return len == 0
    }

    public func equals(_ literal: StaticString) -> Bool {
      guard len == literal.utf8CodeUnitCount else { return false }
      return literal.withUTF8Buffer { litBuffer in
        for i in 0..<len {
          if ptr[i] != CChar(bitPattern: litBuffer[i]) {
            return false
          }
        }
        return true
      }
    }

    public func withCString<R>(_ body: (UnsafePointer<CChar>) -> R) -> R {
      return body(ptr)
    }

    public func toString() -> String {
      let buffer = UnsafeBufferPointer(start: ptr, count: len)
      let bytes = Array(buffer).map { UInt8(bitPattern: $0) }
      return String(decoding: bytes, as: UTF8.self)
    }

    // Event properties (matching JavaScript event API)
    public var key: String {
      var buffer = [CChar](repeating: 0, count: 256)
      let written = event_key(ptr, Int32(len), &buffer, 256)
      if written > 0 {
        let bytes = buffer.prefix(Int(written)).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
      }
      return ""
    }

    public func preventDefault() {
      event_preventDefault(ptr, Int32(len))
    }

    public func stopPropagation() {
      event_stopPropagation(ptr, Int32(len))
    }

    public var target: DOM.Element? {
      let targetID = event_target(ptr, Int32(len))
      return targetID >= 0 ? DOM.Element(id: targetID) : nil
    }

    /// Returns the string `detail` of the CustomEvent stored in the JS events map,
    /// or `nil` when no string detail exists (distinct from `Optional("")` for an
    /// empty `CustomEvent(detail: "")`). Grows the buffer automatically when truncated.
    public var optionalDetail: String? {
      guard len > 0 else { return nil }
      var capacity = 4096
      while true {
        var buffer = [CChar](repeating: 0, count: capacity)
        let written = event_detail(ptr, Int32(len), &buffer, Int32(capacity))
        if written == -1 { return nil }
        if written < -1 {
          capacity = Int(-written)
          continue
        }
        let bytes = buffer.prefix(Int(written)).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
      }
    }

    public var detail: String {
      optionalDetail ?? ""
    }

    public var clientX: Double {
      event_clientX(ptr, Int32(len))
    }

    public var clientY: Double {
      event_clientY(ptr, Int32(len))
    }

    public var deltaY: Double {
      event_deltaY(ptr, Int32(len))
    }

    public var relatedTarget: DOM.Element? {
      let targetID = event_relatedTarget(ptr, Int32(len))
      return targetID >= 0 ? DOM.Element(id: targetID) : nil
    }
  }
#endif
