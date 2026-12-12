#if CLIENT
  import EmbeddedSwiftUtilities

  public final class Location: @unchecked Sendable {
    private func readString(
      initialCapacity: Int,
      _ fetch: (UnsafeMutablePointer<Int8>, Int32) -> Int32
    ) -> String {
      var capacity = initialCapacity > 1 ? initialCapacity : 2
      while true {
        let buffer = UnsafeMutablePointer<Int8>.allocate(capacity: capacity)
        defer { buffer.deallocate() }
        let len = fetch(buffer, Int32(capacity))
        if len < 0 {
          capacity = Int(-len)
          continue
        }
        if len > 0 {
          let bytes = UnsafeBufferPointer(start: buffer, count: Int(len)).map {
            UInt8(bitPattern: $0)
          }
          return String(decoding: bytes, as: UTF8.self)
        }
        return ""
      }
    }

    public var href: String {
      get {
        readString(initialCapacity: 1024 * 4, window_getLocationHref)
      }
      set {
        var buffer = Array(newValue.utf8)
        buffer.append(0)

        buffer.withUnsafeBufferPointer { ptr in
          ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
            window_setLocationHref(pointer, Int32(buffer.count - 1))
          }
        }
      }
    }

    public var pathname: String {
      readString(initialCapacity: 1024, window_getLocationPathname)
    }

    public var search: String {
      readString(initialCapacity: 1024 * 4, window_getLocationSearch)
    }

    /// `location.hash`: the fragment, with its "#", or "" when there is
    /// none. Setting it moves to the element it names, as a link to it does,
    /// and puts it in the history.
    public var hash: String {
      get {
        readString(initialCapacity: 1024, window_getLocationHash)
      }
      set {
        var buffer = Array(newValue.utf8)
        buffer.append(0)
        buffer.withUnsafeBufferPointer { ptr in
          ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
            window_setLocationHash(pointer, Int32(buffer.count - 1))
          }
        }
      }
    }

    /// `location.reload()`. Standard, and missing from the bridge until a page
    /// needed to read itself again after work it had started finished.
    public func reload() {
      window_locationReload()
    }

    public init() {}
  }

  public let location = Location()
#endif
