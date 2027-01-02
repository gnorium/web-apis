import DOMBuilder
import Foundation
import Testing
import WebTypes

@testable import WebAPIs

@Suite(.serialized)
struct BridgeDateWalkerNodeAndEventTests {
  private static var workspaceRoot: URL {
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()  // WebAPIsTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // web-apis
      .deletingLastPathComponent()  // Gnorium
  }

  private static func readRepoFile(_ relativePath: String) throws -> String {
    try String(contentsOf: workspaceRoot.appendingPathComponent(relativePath), encoding: .utf8)
  }

  /// Foundation reference offset in whole floored minutes, matching `ViewerZone.offsetMinutes`.
  private static func foundationOffsetMinutes(zone: String, utcDate: Date) -> Int {
    let tz = TimeZone(identifier: zone) ?? TimeZone(secondsFromGMT: 0)!
    let seconds = tz.secondsFromGMT(for: utcDate)
    return seconds / 60 - (seconds % 60 < 0 ? 1 : 0)
  }

  /// Replays the exact `intl_zoneOffset` algorithm (explicit proleptic Gregorian
  /// calendar, era -> `1 - yearOfEra`, hour-24 normalization, floored minutes)
  /// using Foundation's ICU Gregorian calendar to verify cross-platform parity.
  private static func simulatedIntlOffsetMinutes(zone: String, utcDate: Date) -> Int {
    let tz = TimeZone(identifier: zone) ?? TimeZone(secondsFromGMT: 0)!
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = tz
    let comps = calendar.dateComponents([.era, .year, .month, .day, .hour, .minute, .second], from: utcDate)
    let isBCE = (comps.era ?? 1) == 0
    let astroYear = JSDateBridge.astronomicalYear(yearOfEra: comps.year ?? 1, isBCE: isBCE)
    let hour = JSDateBridge.normalizedHour(comps.hour ?? 0)

    var utcCal = Calendar(identifier: .gregorian)
    utcCal.timeZone = TimeZone(secondsFromGMT: 0)!
    let wallComps = DateComponents(
      timeZone: TimeZone(secondsFromGMT: 0),
      era: astroYear <= 0 ? 0 : 1,
      year: astroYear <= 0 ? 1 - astroYear : astroYear,
      month: comps.month,
      day: comps.day,
      hour: hour,
      minute: comps.minute,
      second: comps.second
    )
    let wallDate = utcCal.date(from: wallComps)!
    return JSDateBridge.offsetMinutes(
      wallMilliseconds: wallDate.timeIntervalSince1970 * 1_000.0,
      utcMilliseconds: utcDate.timeIntervalSince1970 * 1_000.0
    )
  }

  /// Builds a UTC `Date` from an astronomical Gregorian year (`0` = 1 BCE, `-43` = 44 BCE).
  private static func utcDate(
    astroYear: Int, month: Int, day: Int, hour: Int = 0, minute: Int = 0, second: Int = 0
  ) -> Date {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    let comps = DateComponents(
      timeZone: TimeZone(secondsFromGMT: 0),
      era: astroYear <= 0 ? 0 : 1,
      year: astroYear <= 0 ? 1 - astroYear : astroYear,
      month: month,
      day: day,
      hour: hour,
      minute: minute,
      second: second
    )
    return cal.date(from: comps)!
  }

  // MARK: - BCE Astronomical Year Conversion & Offset Parity

  @Test func astronomicalYearAndHour24ConversionCoverBCEYearZeroAndCE() {
    #expect(JSDateBridge.astronomicalYear(yearOfEra: 1, isBCE: true) == 0)
    #expect(JSDateBridge.astronomicalYear(yearOfEra: 44, isBCE: true) == -43)
    #expect(JSDateBridge.astronomicalYear(yearOfEra: 500, isBCE: true) == -499)
    #expect(JSDateBridge.astronomicalYear(yearOfEra: 1, isBCE: false) == 1)
    #expect(JSDateBridge.astronomicalYear(yearOfEra: 99, isBCE: false) == 99)
    #expect(JSDateBridge.astronomicalYear(yearOfEra: 2026, isBCE: false) == 2026)

    #expect(JSDateBridge.normalizedHour(24) == 0)
    #expect(JSDateBridge.normalizedHour(0) == 0)
    #expect(JSDateBridge.normalizedHour(23) == 23)

    #expect(JSDateBridge.offsetMinutes(wallMilliseconds: .nan, utcMilliseconds: 0) == 0)
    #expect(JSDateBridge.offsetMinutes(wallMilliseconds: 0, utcMilliseconds: .infinity) == 0)
  }

  @Test func historicalBCEYearZeroEarlyCEAndDSTOffsetsMatchFoundation() {
    let cases: [(astroYear: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int, zone: String, expected: Int?)] = [
      // Boundary cases: year 0, 44 BCE (-43), 1 CE, 99 CE in UTC.
      (0, 1, 3, 0, 0, 0, "UTC", 0),
      (-43, 3, 15, 0, 0, 0, "UTC", 0),
      (1, 1, 3, 0, 0, 0, "UTC", 0),
      (99, 1, 3, 0, 0, 0, "UTC", 0),
      // Historical LMT zones in BCE & year 0 (sub-minute offsets floored identically).
      (0, 1, 3, 0, 0, 0, "America/New_York", nil),
      (-43, 3, 15, 0, 0, 0, "America/New_York", nil),
      (0, 1, 3, 0, 0, 0, "Asia/Kolkata", nil),
      (0, 1, 3, 0, 0, 45, "Asia/Kolkata", nil),
      // Modern America/New_York spring-forward and fall-back DST transitions.
      (2026, 3, 8, 6, 59, 0, "America/New_York", -300),
      (2026, 3, 8, 7, 0, 0, "America/New_York", -240),
      (2026, 11, 1, 5, 59, 0, "America/New_York", -240),
      (2026, 11, 1, 6, 0, 0, "America/New_York", -300),
      // Half-hour DST zone and International Date Line skip.
      (2026, 6, 15, 0, 0, 0, "Australia/Lord_Howe", 630),
      (2026, 1, 15, 0, 0, 0, "Australia/Lord_Howe", 660),
      (2026, 6, 15, 0, 0, 0, "Asia/Kolkata", 330),
    ]

    for sample in cases {
      let instant = Self.utcDate(
        astroYear: sample.astroYear, month: sample.month, day: sample.day,
        hour: sample.hour, minute: sample.minute, second: sample.second)
      let foundationOffset = Self.foundationOffsetMinutes(zone: sample.zone, utcDate: instant)
      let bridgeOffset = Self.simulatedIntlOffsetMinutes(zone: sample.zone, utcDate: instant)
      #expect(bridgeOffset == foundationOffset)
      if let expected = sample.expected {
        #expect(bridgeOffset == expected)
      }
    }
  }

  @Test func loaderJSUsesExplicitGregorianCalendarAndBCEConversion() throws {
    let loader = try Self.readRepoFile("gnorium-web/Public/loader.js")
    #expect(loader.contains("calendar: 'gregory'"))
    #expect(loader.contains("era: 'short'"))
    #expect(loader.contains("const astroYear = era === 'BC' || era === 'BCE' ? 1 - rawYear : rawYear;"))
    #expect(loader.contains("const hour = rawHour === 24 ? 0 : rawHour;"))
  }

  // MARK: - Explicit Document TreeWalker, Invalid Handles & DOM Node Kinds

  @Test func treeWalkerHandleValidationRejectsNegativeAndAcceptsNonNegativeHandles() {
    #expect(!TreeWalkerBridge.isValidHandle(-1))
    #expect(!TreeWalkerBridge.isValidHandle(Int32.min))
    #expect(TreeWalkerBridge.isValidHandle(0))
    #expect(TreeWalkerBridge.isValidHandle(1))
    #expect(TreeWalkerBridge.isValidHandle(42))

    #expect(!TreeWalkerBridge.canCreateWalker(rootID: -1))
    #expect(!TreeWalkerBridge.canCreateWalker(rootID: Int32.min))
    #expect(TreeWalkerBridge.canCreateWalker(rootID: 0))
    #expect(TreeWalkerBridge.canCreateWalker(rootID: 17))
  }

  @Test func loaderJSAndWebAPIsEnforceTreeWalkerAndNodeKindContracts() throws {
    let loader = try Self.readRepoFile("gnorium-web/Public/loader.js")
    let treeWalker = try Self.readRepoFile("web-apis/Sources/WebAPIs/TreeWalker.swift")
    let nodeTree = try Self.readRepoFile("web-apis/Sources/WebAPIs/NodeTree.swift")
    let documentSwift = try Self.readRepoFile("web-apis/Sources/WebAPIs/Document.swift")

    // Missing TreeWalker roots must return -1, never silently fall back to `document`.
    #expect(!loader.contains("const root = getElement(rootId) ?? document;"))
    #expect(loader.contains("document_createTreeWalker(rootId, whatToShow)"))
    #expect(loader.contains("if (!root) return -1;"))
    #expect(loader.contains("document_createDocumentTreeWalker(whatToShow)"))

    #expect(treeWalker.contains("public func createDocumentTreeWalker("))
    #expect(treeWalker.contains("@_extern(wasm, module: \"env\", name: \"document_createDocumentTreeWalker\")"))
    #expect(treeWalker.contains("DOM.Node.elementFactory = { ElementFactory.create(id: $0) }"))
    #expect(treeWalker.contains("return DOM.Node.bridged(id: id)"))

    #expect(nodeTree.contains("guard id >= 0 else { return [] }"))
    #expect(nodeTree.contains("guard walker.isValid else { return [] }"))

    // `node_parentNode`, `node_firstChildNode`, `DOM.Text` from `createTextNode`,
    // and alignment with `DOM+Node.swift` bridged subclasses.
    let domNode = try Self.readRepoFile("web-builders/Sources/DOMBuilder/DOM+Node.swift")
    #expect(loader.contains("node_parentNode(nodeId)"))
    #expect(loader.contains("return node && node.parentNode ? registerElement(node.parentNode) : -1;"))
    #expect(loader.contains("node_firstChildNode(nodeId)"))
    #expect(nodeTree.contains("public var firstChildNode: DOM.Node?"))
    #expect(documentSwift.contains("return DOM.Text(id: nodeID)"))
    #expect(domNode.contains("public nonisolated(unsafe) static var elementFactory"))
    #expect(domNode.contains("public static func bridged(id: Int32) -> DOM.Node?"))
    #expect(domNode.contains("open class Comment: Node"))
    #expect(domNode.contains("open class DocumentNode: Node"))
    #expect(domNode.contains("open class DocumentType: Node"))
    #expect(domNode.contains("open class ProcessingInstruction: Node"))
    #expect(domNode.contains("open class CDATASection: Node"))
  }

  // MARK: - Separate Bridged Event Dispatch Handles vs Snapshotted Detail

  @Test func ordinaryBridgedEventNeverExposesNumericDispatchHandleAsDetail() {
    let ordinary = Event(bridgedPayload: CallbackString("42"))
    #expect(ordinary.optionalDetail == nil)
    #expect(ordinary.detail == "")
    #expect(ordinary.targetID == -1)
    #expect(ordinary.target == nil)

    // Even a colon-containing bridged payload must never be parsed as "targetID:detail".
    let bridgedWithColon = Event(bridgedPayload: CallbackString("42:unexpected"))
    #expect(bridgedWithColon.optionalDetail == nil)
    #expect(bridgedWithColon.detail == "")
    #expect(bridgedWithColon.targetID == -1)
  }

  @Test func bridgedCustomEventPreservesEmptyStringDistinctFromAbsentDetail() {
    let emptyCustom = Event(bridgedPayload: CallbackString("7"), snapshottedDetail: "")
    #expect(emptyCustom.optionalDetail == "")
    #expect(emptyCustom.detail == "")
    #expect(emptyCustom.targetID == -1)

    let populatedCustom = Event(bridgedPayload: CallbackString("8"), snapshottedDetail: "CafÉ:ready")
    #expect(populatedCustom.optionalDetail == "CafÉ:ready")
    #expect(populatedCustom.detail == "CafÉ:ready")
    #expect(populatedCustom.targetID == -1)
  }

  @Test func syntheticAndDirectEventsKeepExplicitTargetAndDetailSemantics() {
    let synthetic = Event(syntheticPayload: CallbackString("19:updated:state"))
    #expect(synthetic.targetID == 19)
    #expect(synthetic.target?.id == 19)
    #expect(synthetic.optionalDetail == "updated:state")
    #expect(synthetic.detail == "updated:state")

    let syntheticNoColon = Event(syntheticPayload: CallbackString("plain-detail"))
    #expect(syntheticNoColon.targetID == -1)
    #expect(syntheticNoColon.target == nil)
    #expect(syntheticNoColon.optionalDetail == "plain-detail")
    #expect(syntheticNoColon.detail == "plain-detail")

    let direct = Event(detail: "selected", targetID: 5)
    #expect(direct.targetID == 5)
    #expect(direct.target?.id == 5)
    #expect(direct.optionalDetail == "selected")
    #expect(direct.detail == "selected")
  }

  @Test func allDOMEventListenersUseBridgedPayloadInitializer() throws {
    for relPath in [
      "web-apis/Sources/WebAPIs/Element.swift",
      "web-apis/Sources/WebAPIs/Document.swift",
      "web-apis/Sources/WebAPIs/Window.swift",
    ] {
      let source = try Self.readRepoFile(relPath)
      #expect(source.contains("Event(bridgedPayload: payload)"))
      #expect(!source.contains("Event(payload:"))
    }
  }

  // MARK: - Unicode Case-Folding Bridge

  private static func simulateStringCaseFold(
    _ inPtr: UnsafePointer<CChar>, _ inLen: Int32,
    _ outPtr: UnsafeMutablePointer<UInt8>, _ outCap: Int32
  ) -> Int32 {
    let rawBytes = UnsafeBufferPointer(start: inPtr, count: Int(inLen)).map { UInt8(bitPattern: $0) }
    let text = String(decoding: rawBytes, as: UTF8.self)
    let folded = text.precomposedStringWithCanonicalMapping.lowercased().precomposedStringWithCanonicalMapping
    let outBytes = Array(folded.utf8)
    if outCap <= 0 {
      return -Int32(max(outBytes.count, 1) + 1)
    }
    if outBytes.count >= Int(outCap) {
      return -Int32(outBytes.count + 1)
    }
    for (index, byte) in outBytes.enumerated() {
      outPtr[index] = byte
    }
    outPtr[outBytes.count] = 0
    return Int32(outBytes.count)
  }

  @Test func stringCaseFoldBridgeHandlesMultilingualScriptsAndBufferGrowth() {
    var emptyCalls = 0
    let empty = StringCaseFoldBridge.fold("") { _, _, _, _ in
      emptyCalls += 1
      return 0
    }
    #expect(empty == "")
    #expect(emptyCalls == 0)

    let cases: [(input: String, expected: String)] = [
      ("CafÉ", "café"),
      ("Cafe\u{0301}", "café"),
      ("Москва", "москва"),
      ("Ελλάδα", "ελλάδα"),
      ("ÄÖÜ", "äöü"),
    ]
    for sample in cases {
      let folded = StringCaseFoldBridge.fold(sample.input) { inPtr, inLen, outPtr, outCap in
        Self.simulateStringCaseFold(inPtr, inLen, outPtr, outCap)
      }
      #expect(folded == sample.expected)
    }

    // Force grow-and-retry with a tiny initial capacity.
    let longInput = String(repeating: "CafÉ_Москва_Ελλάδα_", count: 12)
    let expectedLong = longInput.precomposedStringWithCanonicalMapping.lowercased().precomposedStringWithCanonicalMapping
    var observedCaps: [Int32] = []
    let retried = StringCaseFoldBridge.fold(longInput, initialCapacity: 4) { inPtr, inLen, outPtr, outCap in
      observedCaps.append(outCap)
      return Self.simulateStringCaseFold(inPtr, inLen, outPtr, outCap)
    }
    #expect(retried == expectedLong)
    #expect(observedCaps == [4, Int32(expectedLong.utf8.count + 1)])
  }

  @Test func stringCaseFoldBridgeFailsClosedOnMalformedBridgeReturns() {
    #expect(StringCaseFoldBridge.fold("CafÉ") { _, _, _, _ in -1 } == "CafÉ")
    #expect(StringCaseFoldBridge.fold("CafÉ") { _, _, _, _ in Int32.min } == "CafÉ")
    #expect(StringCaseFoldBridge.fold("CafÉ", initialCapacity: 16) { _, _, _, cap in -cap } == "CafÉ")
    #expect(
      StringCaseFoldBridge.fold("CafÉ", initialCapacity: 16) { _, _, _, _ in
        -Int32(StringCaseFoldBridge.maxCapacity + 1)
      } == "CafÉ"
    )
    #expect(StringCaseFoldBridge.fold("CafÉ", initialCapacity: 16) { _, _, _, cap in cap + 5 } == "CafÉ")

    var runawayCalls = 0
    let runaway = StringCaseFoldBridge.fold("CafÉ", initialCapacity: 8) { _, _, _, cap in
      runawayCalls += 1
      return -(cap + 16)
    }
    #expect(runaway == "CafÉ")
    #expect(runawayCalls == StringCaseFoldBridge.maxAttempts)
  }

  @Test func loaderJSAndWindowSwiftImplementContract5CaseFoldBridge() throws {
    let loader = try Self.readRepoFile("gnorium-web/Public/loader.js")
    let windowSwift = try Self.readRepoFile("web-apis/Sources/WebAPIs/Window.swift")

    #expect(loader.contains("string_caseFold(textPointer, textLen, buffer, bufferLen)"))
    #expect(loader.contains("text.normalize('NFC').toLowerCase().normalize('NFC')"))
    #expect(windowSwift.contains("public func stringCaseFold(_ text: String) -> String"))
    #expect(windowSwift.contains("@_extern(wasm, module: \"env\", name: \"string_caseFold\")"))
  }

  @Test func loaderJSWebAPIsAndArtifactCoreWireWheelDeltaMode() throws {
    let loader = try Self.readRepoFile("gnorium-web/Public/loader.js")
    let eventSwift = try Self.readRepoFile("web-apis/Sources/WebAPIs/Event.swift")
    let callbackSwift = try Self.readRepoFile("web-apis/Sources/WebAPIs/CallbackString.swift")
    let viewerZoomSwift = try Self.readRepoFile("artifact-core/Sources/ArtifactCore/Views/Components/ViewerZoom.swift")
    let artifactViewSwift = try Self.readRepoFile("artifact-core/Sources/ArtifactCore/Views/Components/ArtifactView.swift")

    #expect(loader.contains("event_deltaMode(evtPtr, evtLen)"))
    #expect(loader.contains("evt && typeof evt.deltaMode === \"number\" ? (evt.deltaMode | 0) : 0"))

    #expect(eventSwift.contains("public var deltaMode: Int"))
    #expect(eventSwift.contains("@_extern(wasm, module: \"env\", name: \"event_deltaMode\")"))
    #expect(callbackSwift.contains("public var deltaMode: Int"))
    #expect(callbackSwift.contains("event_deltaMode(ptr, count)"))

    #expect(viewerZoomSwift.contains("ViewerZoom.normalizedWheelDelta("))
    #expect(viewerZoomSwift.contains("deltaMode: e.deltaMode"))
    #expect(artifactViewSwift.contains("event.deltaY, deltaMode: event.deltaMode, viewportHeight: box.height"))
  }
}
