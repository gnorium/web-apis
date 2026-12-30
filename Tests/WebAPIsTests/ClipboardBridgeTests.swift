import Foundation
import Testing

@testable import WebAPIs

private final class OutcomeRecorder: @unchecked Sendable {
  private let lock = NSLock()
  private var outcomes: [Bool] = []

  func record(_ value: Bool) {
    lock.lock()
    defer { lock.unlock() }
    outcomes.append(value)
  }

  var values: [Bool] {
    lock.lock()
    defer { lock.unlock() }
    return outcomes
  }
}

@Suite(.serialized)
struct ClipboardBridgeTests {
  private static var workspaceRoot: URL {
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()  // WebAPIsTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // web-apis
      .deletingLastPathComponent()  // Gnorium
  }

  private static var loaderJSURL: URL {
    workspaceRoot.appendingPathComponent("gnorium-web/Public/loader.js")
  }

  private static var windowSwiftURL: URL {
    workspaceRoot.appendingPathComponent("web-apis/Sources/WebAPIs/Window.swift")
  }

  // MARK: - Outcome payload decoding

  @Test func parseOutcomeAcceptsOnlyExactOnePayload() {
    #expect(ClipboardBridge.parseOutcome(CallbackString("1")))
    #expect(!ClipboardBridge.parseOutcome(CallbackString("0")))
    #expect(!ClipboardBridge.parseOutcome(CallbackString("")))
    #expect(!ClipboardBridge.parseOutcome(.empty))
    #expect(!ClipboardBridge.parseOutcome(CallbackString("true")))
    #expect(!ClipboardBridge.parseOutcome(CallbackString("10")))
    #expect(!ClipboardBridge.parseOutcome(CallbackString(" 1")))
    #expect(!ClipboardBridge.parseOutcome(CallbackString("1 ")))
    #expect(!ClipboardBridge.parseOutcome(CallbackString(bytes: [0x31, 0x00])))
  }

  // MARK: - One-shot completion callback lifecycle

  @Test func registerCompletionDeliversOutcomeOnceAndRemovesCallback() {
    let successRecorder = OutcomeRecorder()
    let successID = ClipboardBridge.registerCompletion { ok in
      successRecorder.record(ok)
    }
    #expect(CallbackRegistry.contains(successID))
    CallbackRegistry.invoke(successID, CallbackString("1"))
    #expect(!CallbackRegistry.contains(successID))
    // One-shot guarantee: a second invocation must not fire again.
    CallbackRegistry.invoke(successID, CallbackString("0"))
    #expect(successRecorder.values == [true])

    let failureRecorder = OutcomeRecorder()
    let failureID = ClipboardBridge.registerCompletion { ok in
      failureRecorder.record(ok)
    }
    #expect(CallbackRegistry.contains(failureID))
    CallbackRegistry.invoke(failureID, CallbackString("0"))
    #expect(!CallbackRegistry.contains(failureID))
    CallbackRegistry.invoke(failureID, CallbackString("1"))
    #expect(failureRecorder.values == [false])

    let emptyRecorder = OutcomeRecorder()
    let emptyID = ClipboardBridge.registerCompletion { ok in
      emptyRecorder.record(ok)
    }
    #expect(CallbackRegistry.contains(emptyID))
    CallbackRegistry.invoke(emptyID, .empty)
    #expect(!CallbackRegistry.contains(emptyID))
    #expect(emptyRecorder.values == [false])
  }

  @Test func dispatchCallbackBridgeBufferDeliversOutcomeAndCleansUp() {
    for (rawPayload, expected) in [("1", true), ("0", false), ("", false)] {
      let recorder = OutcomeRecorder()
      let callbackID = ClipboardBridge.registerCompletion { ok in
        recorder.record(ok)
      }
      #expect(CallbackRegistry.contains(callbackID))

      let bytes = Array(rawPayload.utf8)
      let temp = UnsafeMutablePointer<CChar>.allocate(capacity: bytes.count + 1)
      for (index, byte) in bytes.enumerated() {
        temp[index] = CChar(bitPattern: byte)
      }
      temp[bytes.count] = 0

      dispatchCallback(callbackID, temp, Int32(bytes.count))

      for index in 0...bytes.count {
        temp[index] = 0
      }
      temp.deallocate()

      #expect(!CallbackRegistry.contains(callbackID))
      #expect(recorder.values == [expected])
    }
  }

  // MARK: - loader.js & Window.swift clipboard bridge contract verification

  @Test func loaderJSImplementsClipboardCompletionAndSelectionContract() throws {
    let source = try String(contentsOf: Self.loaderJSURL, encoding: .utf8)

    #expect(source.contains("function copyTextWithOutcome(text, callbackId)"))
    #expect(source.contains("navigator_clipboard_writeText(textPointer, textLen, callbackId)"))
    #expect(source.contains("navigator_clipboard_writeTextFromElement(elementId, callbackId)"))
    #expect(source.contains("dom_selectElementContents(elementId)"))
    #expect(source.contains("Boolean(document.execCommand('copy'))"))
    #expect(source.contains("ta.remove()"))
    #expect(source.contains("invokeWasmCallback(callbackId, \"1\")"))
    #expect(source.contains("invokeWasmCallback(callbackId, \"0\")"))
    #expect(source.contains("document.createRange()"))
    #expect(source.contains("range.selectNodeContents(elem)"))
    #expect(source.contains("selection.removeAllRanges()"))
    #expect(source.contains("selection.addRange(range)"))

    // Fire-and-forget void signatures must be completely removed.
    #expect(!source.contains("navigator_clipboard_writeText(textPointer, textLen) {"))
    #expect(!source.contains("navigator_clipboard_writeTextFromElement(elementId) {"))
    #expect(!source.contains(".catch(fallbackCopy)"))
  }

  @Test func windowSwiftDeclaresCallbackClipboardAndSelectionContract() throws {
    let source = try String(contentsOf: Self.windowSwiftURL, encoding: .utf8)

    #expect(source.contains("public func writeText(_ text: String, completion: @escaping @Sendable (Bool) -> Void)"))
    #expect(source.contains("public func writeText(from element: DOM.Element, completion: @escaping @Sendable (Bool) -> Void)"))
    #expect(source.contains("public func selectText(in element: DOM.Element) -> Bool"))
    #expect(source.contains("@_extern(wasm, module: \"env\", name: \"navigator_clipboard_writeText\")"))
    #expect(source.contains("@_extern(wasm, module: \"env\", name: \"navigator_clipboard_writeTextFromElement\")"))
    #expect(source.contains("@_extern(wasm, module: \"env\", name: \"dom_selectElementContents\")"))

    // Legacy void overloads must not remain.
    #expect(!source.contains("public func writeText(_ text: String) {"))
    #expect(!source.contains("public func writeText(from element: DOM.Element) {"))
  }
}
