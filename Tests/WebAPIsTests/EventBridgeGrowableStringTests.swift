import Testing

@testable import WebAPIs

@Suite("Event bridge growable string marshaling")
struct EventBridgeGrowableStringTests {
  /// Simulates `loader.js`'s `writeStringGrowable` protocol against a `UInt8` buffer.
  private func simulateWriteStringGrowableUTF8(
    _ value: String, into buffer: UnsafeMutablePointer<UInt8>, capacity: Int32
  ) -> Int32 {
    let bytes = Array(value.utf8)
    if capacity <= 0 {
      return -Int32(max(bytes.count, 1) + 1)
    }
    if bytes.count >= Int(capacity) {
      return -Int32(bytes.count + 1)
    }
    for (index, byte) in bytes.enumerated() {
      buffer[index] = byte
    }
    buffer[bytes.count] = 0
    return Int32(bytes.count)
  }

  /// Simulates `loader.js`'s `writeStringGrowable` protocol against a `CChar` buffer.
  private func simulateWriteStringGrowableCChar(
    _ value: String, into buffer: UnsafeMutablePointer<CChar>, capacity: Int32
  ) -> Int32 {
    let bytes = Array(value.utf8)
    if capacity <= 0 {
      return -Int32(max(bytes.count, 1) + 1)
    }
    if bytes.count >= Int(capacity) {
      return -Int32(bytes.count + 1)
    }
    for (index, byte) in bytes.enumerated() {
      buffer[index] = CChar(bitPattern: byte)
    }
    buffer[bytes.count] = 0
    return Int32(bytes.count)
  }

  @Test func transitionPropertyNameExceeding64BytesPreservesTrailingMultiByteUTF8() {
    // `--` (2) + 61 ASCII `a` (61) + `é` (2 UTF-8 bytes) = 65 UTF-8 bytes.
    let propertyName = "--" + String(repeating: "a", count: 61) + "é"
    #expect(propertyName.utf8.count == 65)

    var capacities: [Int32] = []
    let result = EventBridgeStringReader.readPropertyName { buffer, capacity in
      capacities.append(capacity)
      return simulateWriteStringGrowableUTF8(propertyName, into: buffer, capacity: capacity)
    }
    #expect(result == propertyName)
    #expect(capacities == [64, 66])
  }

  @Test func eventKeyAccessorsGrowConsistentlyPast64And256Bytes() {
    let longKey = String(repeating: "Key_लंगर_", count: 24) + "é"
    #expect(longKey.utf8.count > 256)

    var utf8Caps: [Int32] = []
    let utf8Result = EventBridgeStringReader.readUTF8Key { buffer, capacity in
      utf8Caps.append(capacity)
      return simulateWriteStringGrowableUTF8(longKey, into: buffer, capacity: capacity)
    }

    var ccharCaps: [Int32] = []
    let ccharResult = EventBridgeStringReader.readCCharKey { buffer, capacity in
      ccharCaps.append(capacity)
      return simulateWriteStringGrowableCChar(longKey, into: buffer, capacity: capacity)
    }

    #expect(utf8Result == longKey)
    #expect(ccharResult == longKey)
    #expect(utf8Caps == [64, Int32(longKey.utf8.count + 1)])
    #expect(ccharCaps == [64, Int32(longKey.utf8.count + 1)])
  }

  @Test func pointerTypeAndMalformedEventBridgeReturnsFailClosedOrGrowCleanly() {
    let customPointerType = "stylus-" + String(repeating: "custom-", count: 6) + "é"
    #expect(customPointerType.utf8.count > 32)

    var pointerCaps: [Int32] = []
    let pointerResult = EventBridgeStringReader.readPointerType { buffer, capacity in
      pointerCaps.append(capacity)
      return simulateWriteStringGrowableUTF8(customPointerType, into: buffer, capacity: capacity)
    }
    #expect(pointerResult == customPointerType)
    #expect(pointerCaps == [32, Int32(customPointerType.utf8.count + 1)])

    // Empty string returns immediately without retries.
    var emptyCalls = 0
    let empty = EventBridgeStringReader.readPropertyName { buffer, capacity in
      emptyCalls += 1
      return simulateWriteStringGrowableUTF8("", into: buffer, capacity: capacity)
    }
    #expect(empty == "")
    #expect(emptyCalls == 1)

    // Malformed returns (-1, Int32.min, non-monotonic negative, oversized, corrupt positive) fail closed.
    #expect(EventBridgeStringReader.readPropertyName { _, _ in -1 } == "")
    #expect(EventBridgeStringReader.readPropertyName { _, _ in Int32.min } == "")
    #expect(EventBridgeStringReader.readPropertyName { _, cap in -cap } == "")
    #expect(
      EventBridgeStringReader.readPropertyName { _, _ in
        -Int32(ThreeJSBridgeValidation.maxGrowableCapacity + 1)
      } == ""
    )
    #expect(EventBridgeStringReader.readPropertyName { _, cap in cap + 4 } == "")
  }
}
