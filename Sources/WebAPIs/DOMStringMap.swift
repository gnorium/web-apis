import EmbeddedSwiftUtilities
import WebTypes
#if CLIENT
  import DOMBuilder
#endif

@dynamicMemberLookup
public final class DOMStringMap: Sendable {
  let elementID: Int32

  public init(elementID: Int32) {
    self.elementID = elementID
  }

  /// Converts a dataset property name to its attribute suffix following the
  /// HTML Living Standard `dataset` algorithm: every ASCII uppercase letter
  /// (`A`–`Z`), including at index 0, is replaced by `"-"` followed by its
  /// ASCII lowercase letter (e.g. `"Foo"` -> `"-foo"`, `"fooBar"` -> `"foo-bar"`).
  public static func camelToKebab(_ str: String) -> String {
    var result: [UInt8] = []
    result.reserveCapacity(str.utf8.count)
    let usedContiguous: Bool = str.utf8.withContiguousStorageIfAvailable { ptr in
      for i in 0..<ptr.count {
        let char = ptr[i]
        if char >= 65 && char <= 90 {  // A-Z
          result.append(45)  // '-'
          result.append(char + 32)  // to lowercase
        } else {
          result.append(char)
        }
      }
      return true
    } ?? false

    if !usedContiguous {
      for char in str.utf8 {
        if char >= 65 && char <= 90 {  // A-Z
          result.append(45)  // '-'
          result.append(char + 32)
        } else {
          result.append(char)
        }
      }
    }

    return String(decoding: result, as: UTF8.self)
  }

  /// Converts a dataset key to its full HTML `data-*` attribute name
  /// (e.g. `"Foo"` -> `"data--foo"`, `"fooBar"` -> `"data-foo-bar"`).
  public static func attributeName(for key: String) -> String {
    stringJoin(["data-", camelToKebab(key)], separator: "")
  }

  #if CLIENT
    public subscript(key: String) -> String? {
      get {
        let attributeName = Self.attributeName(for: key)
        return DOM.Element(id: elementID).getAttribute(attributeName)
      }
      set {
        let attributeName = Self.attributeName(for: key)
        guard let value = newValue else {
          DOM.Element(id: elementID).removeAttribute(attributeName)
          return
        }
        var nameBuffer = Array(attributeName.utf8)
        nameBuffer.append(0)
        var valueBuffer = Array(value.utf8)
        valueBuffer.append(0)

        nameBuffer.withUnsafeBufferPointer { namePtr in
          namePtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: nameBuffer.count) {
            namePointer in
            valueBuffer.withUnsafeBufferPointer { valPtr in
              valPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: valueBuffer.count) {
                valuePointer in
                element_setAttribute(
                  elementID, namePointer, Int32(nameBuffer.count - 1), valuePointer,
                  Int32(valueBuffer.count - 1))
              }
            }
          }
        }
      }
    }

    public subscript(dynamicMember key: String) -> DatasetPropertySetter {
      return DatasetPropertySetter(elementID: elementID, attribute: Self.attributeName(for: key))
    }

    public func getAttribute(_ key: String) -> String? {
      return self[key]
    }
  #else
    public subscript(dynamicMember key: String) -> String {
      Self.attributeName(for: key)
    }
  #endif
}
