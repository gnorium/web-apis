import DOMBuilder
import HTMLBuilder
import Testing
import WebTypes

@testable import WebAPIs

@Suite(.serialized)
struct CallbackStringAndDOMBridgeTests {
  // MARK: - CallbackString owned lifetime & Sendable safety

  @Test func callbackStringCopiesTransientBufferBeforeDeallocation() {
    let source = Array("event-payload-42".utf8)
    let raw = UnsafeMutablePointer<CChar>.allocate(capacity: source.count + 1)
    for (index, byte) in source.enumerated() {
      raw[index] = CChar(bitPattern: byte)
    }
    raw[source.count] = 0

    let copied = CallbackString(copying: raw, len: source.count)

    // Overwrite and free the original buffer just as loader.js's finally block does.
    for index in 0...source.count {
      raw[index] = CChar(bitPattern: UInt8(ascii: "X"))
    }
    raw.deallocate()

    #expect(copied.len == source.count)
    #expect(!copied.isEmpty)
    #expect(copied.toString() == "event-payload-42")
    #expect(copied.equals("event-payload-42"))
    #expect(!copied.equals("XXXXXXXXXXXXXXXX"))
    copied.withCString { cStr in
      #expect(cStr[0] == CChar(bitPattern: UInt8(ascii: "e")))
      #expect(cStr[source.count] == 0)
    }
  }

  @Test func dispatchCallbackEscapedPayloadSurvivesBufferReuseAndCleanup() {
    final class CaptureBox: @unchecked Sendable {
      var captured: CallbackString?
    }
    let box = CaptureBox()
    let callbackID = CallbackRegistry.registerOnce { payload in
      box.captured = payload
    }
    #expect(CallbackRegistry.contains(callbackID))

    let bytes = Array("{\"id\":9007199254740993}".utf8)
    let temp = UnsafeMutablePointer<CChar>.allocate(capacity: bytes.count + 1)
    for (index, byte) in bytes.enumerated() {
      temp[index] = CChar(bitPattern: byte)
    }
    temp[bytes.count] = 0

    dispatchCallback(callbackID, temp, Int32(bytes.count))

    // Simulate loader.js releasing and overwriting the temporary bridge buffer.
    for index in 0...bytes.count {
      temp[index] = 0
    }
    temp.deallocate()

    // registerOnce removes the closure upon invocation.
    #expect(!CallbackRegistry.contains(callbackID))
    #expect(box.captured?.toString() == "{\"id\":9007199254740993}")
  }

  @Test func callbackStringPreservesInteriorNullAndLeadingBOM() {
    let payloadWithNull: [UInt8] = [0x61, 0x00, 0x62]  // "a\0b"
    let fromNull = CallbackString(bytes: payloadWithNull)
    #expect(fromNull.len == 3)
    #expect(Array(fromNull.utf8Bytes) == payloadWithNull)
    #expect(fromNull.toString() == "a\u{0000}b")

    let withBOM = "\u{FEFF}A"
    let fromBOM = CallbackString(withBOM)
    #expect(fromBOM.len == 4)
    #expect(fromBOM.toString() == withBOM)
  }

  @Test func callbackStringAndEventAreCheckedSendable() {
    func requireSendable<T: Sendable>(_: T.Type) {}
    requireSendable(CallbackString.self)
    requireSendable(Event.self)
    requireSendable(FetchResponse.self)
    requireSendable(DOMStringMap.self)
    requireSendable(StorageReadResult.self)
  }

  // MARK: - Fetch wire parsing preserves exact JSON integers, redirect flag, Content-Type & statuses

  @Test func fetchWireFormatPreserves64BitIntegersAndStatuses() {
    let exactJSON = FetchWireFormat.parse(
      CallbackString("200\t0\tapplication/json; charset=utf-8\n{\"id\":9007199254740993}")
    )
    #expect(exactJSON.status == 200)
    #expect(!exactJSON.redirected)
    #expect(exactJSON.contentType == "application/json; charset=utf-8")
    #expect(exactJSON.text == "{\"id\":9007199254740993}")

    let redirectedHTML = FetchWireFormat.parse(
      CallbackString("200\t1\ttext/html; charset=utf-8\n<!DOCTYPE html>")
    )
    #expect(redirectedHTML.status == 200)
    #expect(redirectedHTML.redirected)
    #expect(redirectedHTML.contentType == "text/html; charset=utf-8")
    #expect(redirectedHTML.text == "<!DOCTYPE html>")

    let noContent = FetchWireFormat.parse(CallbackString("204\t0\t\n"))
    #expect(noContent.status == 204)
    #expect(!noContent.redirected)
    #expect(noContent.contentType == nil)
    #expect(noContent.text == "")

    let redirectedNoContent = FetchWireFormat.parse(CallbackString("204\t1\t\n"))
    #expect(redirectedNoContent.status == 204)
    #expect(redirectedNoContent.redirected)
    #expect(redirectedNoContent.contentType == nil)
    #expect(redirectedNoContent.text == "")

    let plainText = FetchWireFormat.parse(CallbackString("200\t0\ttext/plain\nhello\nworld"))
    #expect(plainText.status == 200)
    #expect(!plainText.redirected)
    #expect(plainText.contentType == "text/plain")
    #expect(plainText.text == "hello\nworld")

    let networkError = FetchWireFormat.parse(CallbackString("0\t0\t\n"))
    #expect(networkError.status == 0)
    #expect(!networkError.redirected)
    #expect(networkError.contentType == nil)
    #expect(networkError.text == "")

    let okResponse = FetchResponse(jsonString: exactJSON.text, status: exactJSON.status)
    #expect(okResponse.ok)
    #expect(okResponse.text() == "{\"id\":9007199254740993}")

    let errResponse = FetchResponse(jsonString: "", status: 0)
    #expect(!errResponse.ok)
  }

  // MARK: - DOM handle identity via isSameNode

  @Test func isSameNodeComparesPositiveRegisteredNodeIDs() {
    let first = DOM.Element(id: 7)
    let second = DOM.Element(id: 7)
    let other = DOM.Element(id: 8)
    let zeroA = DOM.Element(id: 0)
    let zeroB = DOM.Element(id: 0)
    let invalidA = DOM.Element(id: -1)
    let invalidB = DOM.Element(id: -1)

    #expect(first !== second)
    #expect(first.isSameNode(second))
    #expect(!first.isSameNode(other))
    #expect(!zeroA.isSameNode(zeroB))
    #expect(!invalidA.isSameNode(invalidB))

    let nodeA: DOM.Node = first
    let nodeB: DOM.Node = second
    #expect(nodeA.isSameNode(nodeB))
  }

  // MARK: - Synthetic Event targetID consistency

  @Test func syntheticEventHonorsTargetID() {
    let withTarget = Event(detail: "selected", targetID: 19)
    #expect(withTarget.detail == "selected")
    #expect(withTarget.targetID == 19)
    #expect(withTarget.target?.id == 19)

    let withoutTarget = Event(detail: "plain")
    #expect(withoutTarget.targetID == -1)
    #expect(withoutTarget.target == nil)

    let fromPayload = Event(syntheticPayload: CallbackString("42:updated:state"))
    #expect(fromPayload.targetID == 42)
    #expect(fromPayload.target?.id == 42)
    #expect(fromPayload.detail == "updated:state")
  }

  // MARK: - Storage read capacity bounds and monotonic growth

  @Test func storageReadCapacityBoundsAndMonotonicGrowth() {
    #expect(StorageLimits.clampedInitialCapacity(-5) == 2)
    #expect(StorageLimits.clampedInitialCapacity(0) == 2)
    #expect(StorageLimits.clampedInitialCapacity(1) == 2)
    #expect(StorageLimits.clampedInitialCapacity(1024) == 1024)
    #expect(StorageLimits.clampedInitialCapacity(Int.max) == StorageLimits.maxInitialReadCapacity)

    #expect(StorageLimits.nextReadCapacity(current: 1024, required: 2048) == 2048)
    #expect(StorageLimits.nextReadCapacity(current: 1024, required: 1024) == nil)
    #expect(StorageLimits.nextReadCapacity(current: 1024, required: 512) == nil)
    #expect(StorageLimits.nextReadCapacity(current: 1024, required: StorageLimits.maxReadCapacity + 1) == nil)

    #expect(StorageReadResult.value("abc") == .value("abc"))
    #expect(StorageReadResult.value("abc") != .value("xyz"))
    #expect(StorageReadResult.missing != .unavailable)
  }

  // MARK: - DOMStringMap leading uppercase follows HTML dataset spec

  @Test func domStringMapLeadingUppercaseProducesDoubleDash() {
    #expect(DOMStringMap.camelToKebab("Foo") == "-foo")
    #expect(DOMStringMap.attributeName(for: "Foo") == "data--foo")
    #expect(DOMStringMap.attributeName(for: "FooBar") == "data--foo-bar")
    #expect(DOMStringMap.attributeName(for: "ABC") == "data--a-b-c")
    #expect(DOMStringMap.attributeName(for: "fooBar") == "data-foo-bar")
    #expect(DOMStringMap.attributeName(for: "service-id") == "data-service-id")
    #expect(DOMStringMap.attributeName(for: "") == "data-")
  }

  // MARK: - Unambiguous HTMLContent.serializedTextContent separation

  @Test func htmlContentUsesSerializedTextContentWithoutShadowingDOMTextContent() {
    let textNode = DOM.Text("ok")
    let element = DOM.Element(id: 1)
    let optionalElement: DOM.Element? = element
    let baseNode: DOM.Node = textNode

    #expect(textNode.serializedTextContent == "ok")
    #expect(baseNode.serializedTextContent == "ok")
    #expect(element.serializedTextContent == nil)
    #expect(optionalElement?.serializedTextContent == nil)
  }
}
