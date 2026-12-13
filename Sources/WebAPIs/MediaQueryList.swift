#if CLIENT
  import EmbeddedSwiftUtilities

  public struct MediaQueryList: @unchecked Sendable {
    private enum Storage: @unchecked Sendable {
      case staticBytes(UnsafeRawPointer, Int)
      case ownedBytes([UInt8])
    }

    private let storage: Storage

    public init(_ rawValue: String) {
      self.storage = .ownedBytes(Array(rawValue.utf8))
    }

    public init(_ rawValue: StaticString) {
      self.storage = .staticBytes(UnsafeRawPointer(rawValue.utf8Start), rawValue.utf8CodeUnitCount)
    }

    public func withCString<R>(_ body: (UnsafePointer<CChar>, Int32) -> R) -> R {
      switch storage {
      case .staticBytes(let ptr, let count):
        return ptr.assumingMemoryBound(to: CChar.self).withMemoryRebound(
          to: CChar.self, capacity: count
        ) { cPtr in
          body(cPtr, Int32(count))
        }
      case .ownedBytes(let bytes):
        var nullTerminated = bytes
        nullTerminated.append(0)
        return nullTerminated.withUnsafeBufferPointer { buffer in
          buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: nullTerminated.count) { cPtr in
            body(cPtr, Int32(bytes.count))
          }
        }
      }
    }
  }
#endif
