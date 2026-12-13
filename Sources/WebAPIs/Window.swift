#if CLIENT
  import DOMBuilder
  import EmbeddedSwiftUtilities
  import WebTypes

  public struct Window: Sendable {
    public func matchMedia(_ query: MediaQueryList) -> Bool {
      return query.withCString { pointer, len in
        let result = window_matchMedia(pointer, len)
        return result != 0
      }
    }

    public func matchMedia(_ query: StaticString) -> Bool {
      return matchMedia(MediaQueryList(query))
    }

    @discardableResult
    public func onMediaQueryChange(
      _ query: MediaQueryList, _ handler: @escaping @Sendable (Bool) -> Void
    ) -> Int32 {
      let callbackID = CallbackRegistry.register { matches in
        handler(matches.equals("true"))
      }
      let handle = query.withCString { pointer, len in
        window_matchMediaAddListener(pointer, len, Int32(callbackID))
      }
      if handle < 0 {
        CallbackRegistry.unregister(callbackID)
      }
      return handle
    }

    @discardableResult
    public func onMediaQueryChange(
      _ query: StaticString, _ handler: @escaping @Sendable (Bool) -> Void
    ) -> Int32 {
      onMediaQueryChange(MediaQueryList(query), handler)
    }

    public func removeMediaQueryListener(_ handle: Int32) {
      let callbackID = window_matchMediaRemoveListener(handle)
      if callbackID >= 0 {
        CallbackRegistry.unregister(callbackID)
      }
    }

    public struct URL {
      public static func createObjectURL(_ blobID: Int32) -> String {
        let bufferSize = 1024
        let buffer = UnsafeMutablePointer<Int8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        let len = window_createObjectURL(blobID, buffer, Int32(bufferSize))
        if len > 0 {
          let bytes = UnsafeBufferPointer(start: buffer, count: Int(len)).map {
            UInt8(bitPattern: $0)
          }
          return String(decoding: bytes, as: UTF8.self)
        }
        return ""
      }

      /// A `blob:` URL for a blob or a file, valid until revoked.
      public static func createObjectURL(_ blob: Blob) -> String {
        withExtendedLifetime(blob) {
          createObjectURL(blob.id)
        }
      }

      public static func revokeObjectURL(_ url: String) {
        var buffer = Array(url.utf8)
        buffer.append(0)

        buffer.withUnsafeBufferPointer { ptr in
          ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
            window_revokeObjectURL(pointer, Int32(buffer.count - 1))
          }
        }
      }
    }

    public struct Performance: Sendable {
      public func now() -> Double {
        window_performanceNow()
      }
    }

    public struct Navigator: Sendable {
      public struct Clipboard: Sendable {
        public init() {}
        public func writeText(_ text: String) {
          var buffer = Array(text.utf8)
          buffer.append(0)
          buffer.withUnsafeBufferPointer { ptr in
            ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
              navigator_clipboard_writeText(pointer, Int32(buffer.count - 1))
            }
          }
        }
        public func writeText(from element: DOM.Element) {
          navigator_clipboard_writeTextFromElement(element.id)
        }
      }
      public let clipboard = Clipboard()
      public init() {}
    }

    public let performance = Performance()
    public let navigator = Navigator()
    public var scrollX: Double {
      window_scrollX()
    }
    public var scrollY: Double {
      window_scrollY()
    }
    public var devicePixelRatio: Double {
      window_devicePixelRatio()
    }
    public var innerWidth: Double {
      window_innerWidth()
    }
    public var innerHeight: Double {
      window_innerHeight()
    }
  }

  extension Window: EventTargeting {
    @discardableResult
    public func addEventListener(
      _ event: StaticString,
      _ handler: @escaping @Sendable (Event) -> Void,
      capture: Bool,
      passive: Bool?
    ) -> Int32 {
      let callbackID = CallbackRegistry.register { payload in
        handler(Event(payload: payload))
      }
      event.withUTF8Buffer { buffer in
        buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
          window_addEventListener(
            pointer, Int32(buffer.count), Int32(callbackID),
            capture ? 1 : 0,
            passive.map { $0 ? 1 : 0 } ?? -1
          )
        }
      }
      return Int32(callbackID)
    }

    public func removeEventListener(_ event: StaticString, _ callbackID: Int32) {
      event.withUTF8Buffer { buffer in
        buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
          window_removeEventListener(pointer, Int32(buffer.count), callbackID)
        }
      }
      CallbackRegistry.unregister(callbackID)
    }

    public func removeEventListener(_ event: Event.`Type`, _ callbackID: Int32) {
      removeEventListener(event.staticString, callbackID)
    }

    @discardableResult
    public func dispatchEvent(_ event: StaticString) -> Bool {
      event.withUTF8Buffer { buffer in
        buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
          window_dispatchEvent_by_name(pointer, Int32(buffer.count)) != 0
        }
      }
    }

    public func dispatchEvent(_ event: CustomEvent) {
      withExtendedLifetime(event) {
        window_dispatchCustomEvent(event.pointer)
      }
    }
    public var location: Location {
      Location()
    }

    public func alert(_ message: String) {
      var buffer = Array(message.utf8)
      buffer.append(0)

      buffer.withUnsafeBufferPointer { ptr in
        ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
          window_alert(pointer, Int32(buffer.count - 1))
        }
      }
    }

    public func confirm(_ message: String) -> Bool {
      var buffer = Array(message.utf8)
      buffer.append(0)

      return buffer.withUnsafeBufferPointer { ptr in
        ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
          let result = window_confirm(pointer, Int32(buffer.count - 1))
          return result != 0
        }
      }
    }

    public func fetch(
      _ url: String, method: String = "GET", body: String? = nil,
      _ callback: @escaping @Sendable (FetchResponse) -> Void
    ) {
      let callbackID = CallbackRegistry.registerOnce { result in
        callback(FetchResponse(jsonString: result.toString()))
      }

      var urlBuffer = Array(url.utf8)
      urlBuffer.append(0)
      var methodBuffer = Array(method.utf8)
      methodBuffer.append(0)

      urlBuffer.withUnsafeBufferPointer { urlPtr in
        urlPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: urlBuffer.count) {
          urlPointer in
          methodBuffer.withUnsafeBufferPointer { methodPtr in
            methodPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: methodBuffer.count) {
              methodPointer in
              if let body = body {
                var bodyBuffer = Array(body.utf8)
                bodyBuffer.append(0)
                bodyBuffer.withUnsafeBufferPointer { bodyPtr in
                  bodyPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: bodyBuffer.count)
                  { bodyPointer in
                    window_fetch(
                      urlPointer, Int32(urlBuffer.count - 1), methodPointer,
                      Int32(methodBuffer.count - 1), bodyPointer, Int32(bodyBuffer.count - 1),
                      Int32(callbackID))
                  }
                }
              } else {
                window_fetch(
                  urlPointer, Int32(urlBuffer.count - 1), methodPointer,
                  Int32(methodBuffer.count - 1), nil, 0, Int32(callbackID))
              }
            }
          }
        }
      }
    }

    @discardableResult
    public func requestAnimationFrame(_ callback: @escaping @Sendable () -> Void) -> Int32 {
      let callbackID = CallbackRegistry.registerOnce { _ in
        callback()
      }
      return window_requestAnimationFrame(Int32(callbackID))
    }

    /// `requestAnimationFrame(callback)` with the frame's timestamp, as the
    /// standard hands it (`DOMHighResTimeStamp`, ms on `performance.now()`'s
    /// clock): the same for every callback of one frame, so work shared
    /// by a frame's callbacks can tell its frame from the next.
    @discardableResult
    public func requestAnimationFrame(timed callback: @escaping @Sendable (Double) -> Void) -> Int32 {
      let callbackID = CallbackRegistry.registerOnce { payload in
        callback(parseDouble(payload.toString()) ?? 0)
      }
      return window_requestAnimationFrame(Int32(callbackID))
    }

    /// Cancels the frame and lets go of its callback (see `clearTimeout`).
    public func cancelAnimationFrame(_ id: Int32) {
      let callbackID = window_cancelAnimationFrame(id)
      if callbackID >= 0 { CallbackRegistry.unregister(callbackID) }
    }

    @discardableResult
    public func setTimeout(_ ms: Double, _ callback: @escaping @Sendable () -> Void) -> Int32 {
      let callbackID = CallbackRegistry.registerOnce { _ in
        callback()
      }
      return window_setTimeout(ms, Int32(callbackID))
    }

    /// Clears the timer and lets go of its callback, which would otherwise
    /// stay registered for good (it is let go only as it runs).
    public func clearTimeout(_ timerID: Int32) {
      let callbackID = window_clearTimeout(timerID)
      if callbackID >= 0 { CallbackRegistry.unregister(callbackID) }
    }

    /// `requestIdleCallback(callback, { timeout })`: `callback` when the
    /// browser is idle—after a frame's work, while nothing waits on the
    /// main thread—or, with a `timeout` above 0, no later than that many
    /// ms. It is handed the `IdleDeadline`, whose `timeRemaining()` says
    /// how long it may run. Where the browser has none (WebKit), a task
    /// after the next frame with a 50 ms period, the standard's longest.
    @discardableResult
    public func requestIdleCallback(timeout: Double = 0, _ callback: @escaping @Sendable (IdleDeadline) -> Void) -> Int32 {
      let callbackID = CallbackRegistry.registerOnce { payload in
        callback(IdleDeadline(didTimeout: stringEquals(payload.toString(), "1")))
      }
      return window_requestIdleCallback(timeout, Int32(callbackID))
    }

    /// `cancelIdleCallback(id)`, its callback let go (see `clearTimeout`).
    public func cancelIdleCallback(_ id: Int32) {
      let callbackID = window_cancelIdleCallback(id)
      if callbackID >= 0 { CallbackRegistry.unregister(callbackID) }
    }

    /// The `IdleDeadline` an idle callback is handed: valid while it runs.
    public struct IdleDeadline: Sendable {
      /// `didTimeout`: called because its timeout passed, not because the
      /// browser was idle (`timeRemaining()` is then 0).
      public let didTimeout: Bool

      /// `timeRemaining()`: the ms left of this idle period, now.
      public func timeRemaining() -> Double {
        idleDeadline_timeRemaining()
      }
    }

    /// Standard scrollTo API - scrolls to specified coordinates
    /// - Parameters:
    ///   - x: X coordinate to scroll to
    ///   - y: Y coordinate to scroll to
    ///   - behavior: 0 for auto (default), 1 for smooth
    public func scrollTo(_ x: Double, _ y: Double, behavior: CSSOM.ScrollBehavior = .auto) {
      window_scrollTo(x, y, Int32(behavior.rawValue))
    }

    /// `window.open(url, target, "noopener")`: the URL in a new browsing
    /// context named `target` ("_blank", a new tab), never given a handle on
    /// this page.
    public func open(_ url: String, target: String = "_blank") {
      var urlBuffer = Array(url.utf8)
      urlBuffer.append(0)
      var targetBuffer = Array(target.utf8)
      targetBuffer.append(0)
      urlBuffer.withUnsafeBufferPointer { urlPtr in
        urlPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: urlBuffer.count) { urlPointer in
          targetBuffer.withUnsafeBufferPointer { targetPtr in
            targetPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: targetBuffer.count) { targetPointer in
              window_open(urlPointer, Int32(urlBuffer.count - 1), targetPointer, Int32(targetBuffer.count - 1))
            }
          }
        }
      }
    }

    /// `history.scrollRestoration`: `manual`, a reload leaves the page's
    /// scroll to the page (one that lands on its fragment's target
    /// itself); else the browser puts it back where it was.
    public func setScrollRestoration(manual: Bool) {
      history_setScrollRestoration(manual ? 1 : 0)
    }

    public func replaceURL(_ url: String) {
      var buffer = Array(url.utf8)
      buffer.append(0)
      buffer.withUnsafeBufferPointer { ptr in
        ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
          history_replaceURL(pointer, Int32(buffer.count - 1))
        }
      }
    }
  }

  public struct FetchResponse: Sendable {
    public let jsonString: String

    public func text() -> String {
      jsonString
    }
  }

  public let window = Window()

  @_extern(wasm, module: "env", name: "window_alert")
  func window_alert(_ messagePointer: UnsafePointer<CChar>, _ messageLen: Int32)

  @_extern(wasm, module: "env", name: "window_open")
  func window_open(
    _ urlPointer: UnsafePointer<CChar>, _ urlLen: Int32, _ targetPointer: UnsafePointer<CChar>, _ targetLen: Int32)

  @_extern(wasm, module: "env", name: "window_confirm")
  func window_confirm(_ messagePointer: UnsafePointer<CChar>, _ messageLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "window_fetch")
  func window_fetch(
    _ urlPointer: UnsafePointer<CChar>, _ urlLen: Int32, _ methodPointer: UnsafePointer<CChar>,
    _ methodLen: Int32, _ bodyPointer: UnsafePointer<CChar>?, _ bodyLen: Int32, _ callbackID: Int32)

  @_extern(wasm, module: "env", name: "window_matchMedia")
  func window_matchMedia(_ queryPointer: UnsafePointer<CChar>, _ queryLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "window_matchMediaAddListener")
  func window_matchMediaAddListener(
    _ queryPointer: UnsafePointer<CChar>, _ queryLen: Int32, _ callbackID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "window_matchMediaRemoveListener")
  func window_matchMediaRemoveListener(_ handle: Int32) -> Int32

  @_extern(wasm, module: "env", name: "window_addEventListener")
  func window_addEventListener(
    _ eventPointer: UnsafePointer<CChar>, _ eventLen: Int32, _ callbackID: Int32, _ capture: Int32, _ passive: Int32)

  @_extern(wasm, module: "env", name: "window_requestAnimationFrame")
  func window_requestAnimationFrame(_ callbackID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "window_cancelAnimationFrame")
  func window_cancelAnimationFrame(_ id: Int32) -> Int32

  @_extern(wasm, module: "env", name: "window_setTimeout")
  func window_setTimeout(_ ms: Double, _ callbackID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "window_clearTimeout")
  func window_clearTimeout(_ timerID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "window_requestIdleCallback")
  func window_requestIdleCallback(_ timeout: Double, _ callbackID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "window_cancelIdleCallback")
  func window_cancelIdleCallback(_ id: Int32) -> Int32

  @_extern(wasm, module: "env", name: "idleDeadline_timeRemaining")
  func idleDeadline_timeRemaining() -> Double

  @_extern(wasm, module: "env", name: "window_scrollTo")
  func window_scrollTo(_ x: Double, _ y: Double, _ behavior: Int32)

  @_extern(wasm, module: "env", name: "window_getLocationHref")
  func window_getLocationHref(_ buffer: UnsafeMutablePointer<Int8>, _ bufferLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "getLocationPathname")
  func window_getLocationPathname(_ buffer: UnsafeMutablePointer<Int8>, _ bufferLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "getLocationSearch")
  func window_getLocationSearch(_ buffer: UnsafeMutablePointer<Int8>, _ bufferLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "getLocationHash")
  func window_getLocationHash(_ buffer: UnsafeMutablePointer<Int8>, _ bufferLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "window_setLocationHash")
  func window_setLocationHash(_ hashPointer: UnsafePointer<CChar>, _ hashLen: Int32)

  @_extern(wasm, module: "env", name: "window_setLocationHref")
  func window_setLocationHref(_ hrefPointer: UnsafePointer<CChar>, _ hrefLen: Int32)

  @_extern(wasm, module: "env", name: "window_locationReload")
  func window_locationReload()

  @_extern(wasm, module: "env", name: "history_setScrollRestoration")
  func history_setScrollRestoration(_ manual: Int32)

  @_extern(wasm, module: "env", name: "history_replaceURL")
  func history_replaceURL(_ urlPointer: UnsafePointer<CChar>, _ urlLen: Int32)

  @_extern(wasm, module: "env", name: "window_performanceNow")
  func window_performanceNow() -> Double

  public func getPerformanceNow() -> Double {
    window_performanceNow()
  }

  @_extern(wasm, module: "env", name: "window_createObjectURL")
  func window_createObjectURL(
    _ blobID: Int32, _ buffer: UnsafeMutablePointer<Int8>, _ bufferLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "window_revokeObjectURL")
  func window_revokeObjectURL(_ urlPointer: UnsafePointer<CChar>, _ urlLen: Int32)

  @_extern(wasm, module: "env", name: "navigator_clipboard_writeText")
  func navigator_clipboard_writeText(_ textPointer: UnsafePointer<CChar>, _ textLen: Int32)

  @_extern(wasm, module: "env", name: "navigator_clipboard_writeTextFromElement")
  func navigator_clipboard_writeTextFromElement(_ elementID: Int32)

  @_extern(wasm, module: "env", name: "canvas_toBlob")
  public func canvas_toBlob(_ canvasID: Int32, _ callbackID: Int32)

  @_extern(wasm, module: "env", name: "window_scrollX")
  func window_scrollX() -> Double
  @_extern(wasm, module: "env", name: "window_scrollY")
  func window_scrollY() -> Double

  @_extern(wasm, module: "env", name: "window_devicePixelRatio")
  func window_devicePixelRatio() -> Double

  @_extern(wasm, module: "env", name: "window_innerWidth")
  func window_innerWidth() -> Double

  @_extern(wasm, module: "env", name: "window_innerHeight")
  func window_innerHeight() -> Double

  @_extern(wasm, module: "env", name: "window_removeEventListener")
  func window_removeEventListener(_ eventPointer: UnsafePointer<CChar>, _ eventLen: Int32, _ callbackID: Int32)

  @_extern(wasm, module: "env", name: "window_dispatchEvent_by_name")
  func window_dispatchEvent_by_name(_ eventPointer: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "window_dispatchCustomEvent")
  func window_dispatchCustomEvent(_ eventPointer: Int32)
#endif
