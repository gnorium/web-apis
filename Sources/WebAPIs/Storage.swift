#if CLIENT
  import EmbeddedSwiftUtilities

  /// The Web Storage API: `localStorage` (kept across sessions) and
  /// `sessionStorage` (kept for the browser session, per tab). Where the
  /// browser refuses storage (a private window, blocked site data), a read
  /// finds nothing and a write does nothing.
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

    private func set(_ key: UnsafePointer<CChar>, _ keyLen: Int32, _ value: UnsafePointer<CChar>, _ valueLen: Int32) {
      if session {
        sessionStorage_setItem(key, keyLen, value, valueLen)
      } else {
        localStorage_setItem(key, keyLen, value, valueLen)
      }
    }

    private func remove(_ key: UnsafePointer<CChar>, _ keyLen: Int32) {
      if session {
        sessionStorage_removeItem(key, keyLen)
      } else {
        localStorage_removeItem(key, keyLen)
      }
    }

    /// The value kept under `key`, growing the buffer automatically when
    /// longer than the initial `capacity`.
    public func getItem(_ key: String, capacity: Int = 1024) -> String? {
      var keyBuffer = Array(key.utf8)
      keyBuffer.append(0)
      return keyBuffer.withUnsafeBufferPointer { keyPtr in
        keyPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: keyBuffer.count) {
          keyPointer in
          readValue(keyPointer, Int32(keyBuffer.count - 1), initialCapacity: capacity)
        }
      }
    }

    public func getItem(_ key: StaticString) -> String? {
      return key.withUTF8Buffer { keyBuffer in
        keyBuffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: keyBuffer.count) {
          keyPointer in
          readValue(keyPointer, Int32(keyBuffer.count), initialCapacity: 1024)
        }
      }
    }

    private func readValue(
      _ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32, initialCapacity: Int
    ) -> String? {
      var capacity = initialCapacity > 1 ? initialCapacity : 2
      while true {
        var buffer = [UInt8](repeating: 0, count: capacity)
        let len = get(keyPointer, keyLen, &buffer, Int32(capacity))
        if len == -1 { return nil }
        if len < -1 {
          capacity = Int(-len)
          continue
        }
        return String(decoding: buffer[0..<Int(len)], as: UTF8.self)
      }
    }

    public func setItem(_ key: String, _ value: String) {
      var keyBuffer = Array(key.utf8)
      keyBuffer.append(0)
      var valueBuffer = Array(value.utf8)
      valueBuffer.append(0)

      keyBuffer.withUnsafeBufferPointer { keyPtr in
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

    public func setItem(_ key: StaticString, _ value: String) {
      var valueBuffer = Array(value.utf8)
      valueBuffer.append(0)

      key.withUTF8Buffer { keyBuf in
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

    public func setItem(_ key: StaticString, _ value: StaticString) {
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
      var keyBuffer = Array(key.utf8)
      keyBuffer.append(0)

      keyBuffer.withUnsafeBufferPointer { keyPtr in
        keyPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: keyBuffer.count) {
          keyPointer in
          remove(keyPointer, Int32(keyBuffer.count - 1))
        }
      }
    }

    public func removeItem(_ key: StaticString) {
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
    _ valueLen: Int32)

  @_extern(wasm, module: "env", name: "localStorage_removeItem")
  func localStorage_removeItem(_ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32)

  @_extern(wasm, module: "env", name: "sessionStorage_getItem")
  func sessionStorage_getItem(
    _ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32, _ buffer: UnsafeMutablePointer<UInt8>,
    _ bufferLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "sessionStorage_setItem")
  func sessionStorage_setItem(
    _ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32, _ valuePointer: UnsafePointer<CChar>,
    _ valueLen: Int32)

  @_extern(wasm, module: "env", name: "sessionStorage_removeItem")
  func sessionStorage_removeItem(_ keyPointer: UnsafePointer<CChar>, _ keyLen: Int32)
#endif
