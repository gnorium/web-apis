import Testing

@testable import WebAPIs

@Suite
struct Wave21WebAPIsBridgeTests {
  // MARK: - Finding #1: Three.js buffer capacity & traversal bounds validation

  @Test func transformBufferCapacityRequiresAtLeastThreeDoubles() {
    #expect(!ThreeJSBridgeValidation.hasTransformCapacity(-1))
    #expect(!ThreeJSBridgeValidation.hasTransformCapacity(0))
    #expect(!ThreeJSBridgeValidation.hasTransformCapacity(1))
    #expect(!ThreeJSBridgeValidation.hasTransformCapacity(2))
    #expect(ThreeJSBridgeValidation.hasTransformCapacity(3))
    #expect(ThreeJSBridgeValidation.hasTransformCapacity(4))
    #expect(ThreeJSBridgeValidation.hasTransformCapacity(16))
  }

  @Test func boundingBoxBufferCapacityRequiresAtLeastSixDoubles() {
    #expect(!ThreeJSBridgeValidation.hasBoundingBoxCapacity(-1))
    #expect(!ThreeJSBridgeValidation.hasBoundingBoxCapacity(0))
    #expect(!ThreeJSBridgeValidation.hasBoundingBoxCapacity(1))
    #expect(!ThreeJSBridgeValidation.hasBoundingBoxCapacity(2))
    #expect(!ThreeJSBridgeValidation.hasBoundingBoxCapacity(3))
    #expect(!ThreeJSBridgeValidation.hasBoundingBoxCapacity(4))
    #expect(!ThreeJSBridgeValidation.hasBoundingBoxCapacity(5))
    #expect(ThreeJSBridgeValidation.hasBoundingBoxCapacity(6))
    #expect(ThreeJSBridgeValidation.hasBoundingBoxCapacity(7))
    #expect(ThreeJSBridgeValidation.hasBoundingBoxCapacity(32))
  }

  @Test func traverseSceneCapacityRejectsOutOfBoundsAndNonPositiveRequests() {
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 0, requested: 0) == nil)
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 0, requested: 1) == nil)
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 4, requested: 0) == nil)
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 4, requested: -1) == nil)
    #expect(
      ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 4, requested: Int32.min) == nil
    )
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: -4, requested: 1) == nil)
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 3, requested: 4) == nil)

    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 1, requested: 1) == 1)
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 4, requested: 4) == 4)
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 16, requested: 5) == 5)
  }

  @Test func traverseSceneDerivedCapacityClampsSafelyToInt32Max() {
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: -5) == nil)
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 0) == nil)
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 1) == 1)
    #expect(ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: 256) == 256)
    #expect(
      ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: Int(Int32.max)) == Int32.max
    )
    if Int.max > Int(Int32.max) {
      #expect(
        ThreeJSBridgeValidation.validatedTraversalCapacity(bufferCount: Int(Int32.max) + 10)
          == Int32.max
      )
    }
  }

  // MARK: - Finding #24: Growable string protocol for Three.js names & ElementFactory tag names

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

  @Test func readGrowableStringHandlesEmptyShortAndExactFitStrings() {
    var emptyCalls = 0
    let emptyResult = ThreeJSBridgeValidation.readGrowableString(initialCapacity: 256) { ptr, cap in
      emptyCalls += 1
      return simulateWriteStringGrowableCChar("", into: ptr, capacity: cap)
    }
    #expect(emptyResult == "")
    #expect(emptyCalls == 1)

    var shortCalls = 0
    let shortResult = ThreeJSBridgeValidation.readGrowableString(initialCapacity: 256) { ptr, cap in
      shortCalls += 1
      return simulateWriteStringGrowableCChar("Armature_Root", into: ptr, capacity: cap)
    }
    #expect(shortResult == "Armature_Root")
    #expect(shortCalls == 1)

    // Exact-fit with trailing NUL: 255 bytes fit into a 256-byte buffer in one attempt.
    let exact255 = String(repeating: "a", count: 255)
    var exactCalls = 0
    let exactResult = ThreeJSBridgeValidation.readGrowableString(initialCapacity: 256) { ptr, cap in
      exactCalls += 1
      return simulateWriteStringGrowableCChar(exact255, into: ptr, capacity: cap)
    }
    #expect(exactResult == exact255)
    #expect(exactCalls == 1)

    // 256 bytes need 257 bytes (including NUL), so attempt 1 returns -257 and attempt 2 succeeds.
    let boundary256 = String(repeating: "b", count: 256)
    var boundaryCaps: [Int32] = []
    let boundaryResult = ThreeJSBridgeValidation.readGrowableString(initialCapacity: 256) {
      ptr, cap in
      boundaryCaps.append(cap)
      return simulateWriteStringGrowableCChar(boundary256, into: ptr, capacity: cap)
    }
    #expect(boundaryResult == boundary256)
    #expect(boundaryCaps == [256, 257])
  }

  @Test func readGrowableStringHandlesLongUTF8ThreeJSNamesWithoutTruncation() {
    // 500+ UTF-8 bytes combining multi-byte Devanagari, CJK, and ASCII characters.
    let longMeshName = String(repeating: "लंगर_漢字_Mesh_", count: 28) + "end"
    #expect(longMeshName.utf8.count > 500)

    var capacities: [Int32] = []
    let result = ThreeJSBridgeValidation.readGrowableString(initialCapacity: 256) { ptr, cap in
      capacities.append(cap)
      return simulateWriteStringGrowableCChar(longMeshName, into: ptr, capacity: cap)
    }
    #expect(result == longMeshName)
    #expect(capacities == [256, Int32(longMeshName.utf8.count + 1)])
  }

  @Test func elementFactoryTagReaderHandlesStandardAndLongCustomElementTags() {
    var standardCalls = 0
    let inputTag = ElementFactoryTagReader.readTagName { ptr, cap in
      standardCalls += 1
      return simulateWriteStringGrowableUTF8("INPUT", into: ptr, capacity: cap)
    }
    #expect(inputTag == "INPUT")
    #expect(standardCalls == 1)

    let longCustomTag = "GNORIUM-" + String(repeating: "CUSTOM-LEXICO-", count: 8) + "ELEMENT"
    #expect(longCustomTag.utf8.count > 100)

    var capacities: [Int32] = []
    let customResult = ElementFactoryTagReader.readTagName { ptr, cap in
      capacities.append(cap)
      return simulateWriteStringGrowableUTF8(longCustomTag, into: ptr, capacity: cap)
    }
    #expect(customResult == longCustomTag)
    #expect(capacities == [64, Int32(longCustomTag.utf8.count + 1)])
  }

  @Test func readGrowableStringDefendsAgainstMalformedBridgeReturns() {
    // Missing / null sentinel (-1) stops immediately.
    var missingCalls = 0
    let missing = ThreeJSBridgeValidation.readGrowableString(initialCapacity: 64) { _, _ in
      missingCalls += 1
      return -1
    }
    #expect(missing == "")
    #expect(missingCalls == 1)

    // Int32.min would overflow `-len` if unguarded; must fail closed immediately.
    var minCalls = 0
    let minResult = ThreeJSBridgeValidation.readGrowableString(initialCapacity: 64) { _, _ in
      minCalls += 1
      return Int32.min
    }
    #expect(minResult == "")
    #expect(minCalls == 1)

    // Non-monotonic negative return (<= current capacity) must not loop.
    var nonGrowingCalls = 0
    let nonGrowing = ThreeJSBridgeValidation.readGrowableString(initialCapacity: 64) { _, cap in
      nonGrowingCalls += 1
      return -cap
    }
    #expect(nonGrowing == "")
    #expect(nonGrowingCalls == 1)

    // Oversized required capacity above cap must fail closed immediately.
    var oversizedCalls = 0
    let oversized = ThreeJSBridgeValidation.readGrowableString(initialCapacity: 64) { _, _ in
      oversizedCalls += 1
      return -Int32(ThreeJSBridgeValidation.maxGrowableCapacity + 1)
    }
    #expect(oversized == "")
    #expect(oversizedCalls == 1)

    // Corrupt positive length exceeding provided buffer capacity must not trap.
    var corruptPosCalls = 0
    let corruptPos = ThreeJSBridgeValidation.readGrowableString(initialCapacity: 64) { _, cap in
      corruptPosCalls += 1
      return cap + 10
    }
    #expect(corruptPos == "")
    #expect(corruptPosCalls == 1)

    // Continuously growing responses must terminate after maxGrowableAttempts.
    var runawayCalls = 0
    let runaway = ThreeJSBridgeValidation.readGrowableString(initialCapacity: 16) { _, cap in
      runawayCalls += 1
      return -(cap + 32)
    }
    #expect(runaway == "")
    #expect(runawayCalls == ThreeJSBridgeValidation.maxGrowableAttempts)

    // Non-positive initial capacity is clamped safely to minGrowableCapacity and retries cleanly.
    var clampedCaps: [Int32] = []
    let clamped = ThreeJSBridgeValidation.readGrowableString(initialCapacity: -10) { ptr, cap in
      clampedCaps.append(cap)
      return simulateWriteStringGrowableCChar("DIALOG", into: ptr, capacity: cap)
    }
    #expect(clamped == "DIALOG")
    #expect(clampedCaps == [Int32(ThreeJSBridgeValidation.minGrowableCapacity), 7])
  }
}
