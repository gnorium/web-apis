#if CLIENT
  /// CustomEvent wrapper for WASM - creates JavaScript CustomEvent objects.
  /// Held in `domObjects` and released automatically on `deinit`.
  public final class CustomEvent: Sendable {
    private let eventPointer: Int32

    /// An event of `type` carrying `detail`. Explicit UTF-8 byte lengths are
    /// passed across the bridge so interior U+0000 bytes and leading U+FEFF
    /// code points are preserved verbatim. As the standard's `CustomEventInit`,
    /// it does not bubble unless `bubbles` is asked for.
    public init(type: String, detail: String, bubbles: Bool = false) {
      let typeBuffer = Array(type.utf8)
      let detailBuffer = Array(detail.utf8)

      let ptr: Int32 = typeBuffer.withUnsafeBufferPointer { typeBufferPtr in
        detailBuffer.withUnsafeBufferPointer { detailBufferPtr in
          let typePtr: UnsafePointer<CChar>? = typeBufferPtr.baseAddress.map {
            UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self)
          }
          let detailPtr: UnsafePointer<CChar>? = detailBufferPtr.baseAddress.map {
            UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self)
          }
          return _createCustomEvent(
            typePtr, Int32(typeBuffer.count),
            detailPtr, Int32(detailBuffer.count),
            bubbles ? 1 : 0
          )
        }
      }
      eventPointer = ptr
    }

    deinit {
      if eventPointer > 0 {
        domObject_release(eventPointer)
      }
    }

    public var pointer: Int32 {
      eventPointer
    }

    public var detail: String {
      withExtendedLifetime(self) {
        var capacity = 4096
        var attempts = 0
        while attempts < 8 {
          attempts += 1
          let buffer = UnsafeMutablePointer<CChar>.allocate(capacity: capacity)
          defer { buffer.deallocate() }
          let len = _customEventGetDetail(eventPointer, buffer, Int32(capacity))
          if len == -1 { return "" }
          if len < -1 {
            guard len > Int32.min else { return "" }
            let needed = Int(-len)
            guard needed > capacity, needed <= 16 * 1024 * 1024 else { return "" }
            capacity = needed
            continue
          }
          if len > 0 {
            let clamped = min(Int(len), capacity)
            let bytes = UnsafeBufferPointer(start: buffer, count: clamped).map {
              UInt8(bitPattern: $0)
            }
            return String(decoding: bytes, as: UTF8.self)
          }
          return ""
        }
        return ""
      }
    }
  }

  @_extern(wasm, module: "env", name: "createCustomEvent")
  private func _createCustomEvent(
    _ type: UnsafePointer<CChar>?, _ typeLen: Int32,
    _ detail: UnsafePointer<CChar>?, _ detailLen: Int32,
    _ bubbles: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "customEvent_getDetail")
  private func _customEventGetDetail(
    _ eventPointer: Int32, _ buffer: UnsafeMutablePointer<CChar>, _ bufferSize: Int32
  ) -> Int32
#endif
