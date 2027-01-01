#if CLIENT
  import CSSBuilder
  import DOMBuilder
  import EmbeddedSwiftUtilities
  import HTMLBuilder
  import WebTypes

  extension DOM.Node {
    /// Live browser `Node.textContent` for any bridged DOM node (`DOM.Element`,
    /// `DOM.Text`, `DOM.DocumentFragment`, etc.). Single unambiguous non-optional
    /// `String` property (HTML serialization lives on `HTMLContent.serializedTextContent`).
    public var textContent: String {
      get {
        // Grows to fit. The bridge answers a too-small buffer with
        // `-(bytes.length + 1)`, a truncation signal that also carries the size
        // needed—the old fixed 1024-byte buffer mapped that straight to "",
        // so any value over 1KB read as empty. Tool transcripts are routinely
        // several KB, which made real content indistinguishable from none.
        var capacity = 1024
        while true {
          var buffer = [UInt8](repeating: 0, count: capacity + 1)
          let len = element_getTextContent(id, &buffer, Int32(capacity))
          if len >= 0 {
            return String(decoding: buffer[0..<Int(len)], as: UTF8.self)
          }
          // The bridge truncates whenever the value is not STRICTLY shorter
          // than the buffer—it needs the last byte for its terminator. Asking
          // again for exactly `needed` is refused for the same reason, and the
          // loop below then gave up and answered "". That is how every value of
          // 1KB or more read as empty, and why a streamed reasoning block lost
          // everything written before its latest chunk: the appender read the
          // text so far, got nothing, and wrote the chunk alone.
          let needed = Int(-len) - 1 + 16
          if needed <= capacity { return "" }
          capacity = needed
        }
      }
      set {
        var buffer = Array(newValue.utf8)
        buffer.append(0)
        buffer.withUnsafeBufferPointer { ptr in
          ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
            element_setTextContent(id, pointer, Int32(buffer.count - 1))
          }
        }
      }
    }
  }

  // Compile-time regression guard: verifies every expression form
  // resolves unambiguously to the live `DOM.Node.textContent: String` bridge property
  // rather than an optional HTML serialization default.
  @inline(never)
  internal func _verifyUnambiguousNodeTextContent(
    _ element: DOM.Element,
    _ optionalElement: DOM.Element?,
    _ node: DOM.Node,
    _ text: DOM.Text
  ) -> (String, String?, String, String, String) {
    let direct: String = element.textContent
    let promotedOptional: String? = element.textContent
    let chainedCoalesced: String = optionalElement?.textContent ?? ""
    let baseNode: String = node.textContent
    let textNode: String = text.textContent
    return (direct, promotedOptional, chainedCoalesced, baseNode, textNode)
  }

  extension DOM.Element: EventTargeting {
    public var style: CSSStyleProperties {
      return CSSStyleProperties(elementID: id)
    }

    public var dataset: DOMStringMap {
      return DOMStringMap(elementID: id)
    }

    public var classList: DOMTokenList {
      return DOMTokenList(elementID: id)
    }

    /// Number of direct element children—the DOM's own `childElementCount`.
    /// Text nodes are not counted, which is what makes it useful for "did
    /// anything actually get built into this container".
    public var childElementCount: Int {
      Int(element_childElementCount(id))
    }

    public func querySelector(_ selector: String) -> DOM.Element? {
      ensureElementFactoryRegistered()
      var buffer = Array(selector.utf8)
      buffer.append(0)
      return buffer.withUnsafeBufferPointer { bufferPtr in
        bufferPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) {
          pointer in
          let resultID = element_querySelector(id, pointer, Int32(buffer.count - 1))
          return resultID >= 0 ? ElementFactory.create(id: resultID) : nil
        }
      }
    }

    public func querySelectorAll(_ selector: String) -> [DOM.Element] {
      ensureElementFactoryRegistered()
      var buffer = Array(selector.utf8)
      buffer.append(0)
      return buffer.withUnsafeBufferPointer { bufferPtr in
        bufferPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) {
          pointer in
          var capacity: Int32 = 4096
          while true {
            let resultBuffer = UnsafeMutablePointer<Int32>.allocate(capacity: Int(capacity))
            defer { resultBuffer.deallocate() }
            let count = element_querySelectorAll(
              id, pointer, Int32(buffer.count - 1), resultBuffer, capacity)
            if count > capacity {
              capacity = count
              continue
            }
            guard count > 0 else { return [] }
            return (0..<count).map { ElementFactory.create(id: resultBuffer[Int($0)]) }
          }
        }
      }
    }

    @discardableResult
    public func addEventListener(
      _ event: StaticString,
      _ handler: @escaping @Sendable (Event) -> Void,
      capture: Bool,
      passive: Bool?
    ) -> Int32 {
      ensureElementFactoryRegistered()
      let callbackID = CallbackRegistry.register { payload in
        handler(Event(bridgedPayload: payload))
      }
      let registered = event.withUTF8Buffer { buffer in
        buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
          element_addEventListener(
            id, pointer, Int32(buffer.count), Int32(callbackID),
            capture ? 1 : 0,
            passive.map { $0 ? 1 : 0 } ?? -1
          )
        }
      }
      if registered == 0 {
        CallbackRegistry.unregister(callbackID)
        return -1
      }
      return Int32(callbackID)
    }

    public func removeEventListener(_ event: StaticString, _ callbackID: Int32) {
      guard callbackID >= 0 else { return }
      event.withUTF8Buffer { buffer in
        buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
          element_removeEventListener(id, pointer, Int32(buffer.count), callbackID)
        }
      }
      CallbackRegistry.unregister(callbackID)
    }

    public func removeEventListener(_ type: Event.`Type`, _ callbackID: Int32) {
      self.removeEventListener(type.staticString, callbackID)
    }

    @discardableResult
    public func dispatchEvent(_ event: StaticString) -> Bool {
      event.withUTF8Buffer { buffer in
        buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
          element_dispatchEvent(id, pointer, Int32(buffer.count)) != 0
        }
      }
    }

    @discardableResult
    public func dispatchEvent(_ type: Event.`Type`) -> Bool {
      self.dispatchEvent(type.staticString)
    }

    public func dispatchEvent(_ event: CustomEvent) {
      withExtendedLifetime(event) {
        element_dispatchCustomEvent(id, event.pointer)
      }
    }

    public func focus() {
      element_focus(id)
    }

    /// `focus(options)`: `preventScroll` keeps the page where it is, and
    /// `focusVisible` overrides the browser's focus-ring heuristic when set
    /// (`nil` omits the option so keyboard focus rings remain visible).
    public func focus(_ options: DOM.FocusOptions) {
      let focusVisibleCode: Int32
      if let focusVisible = options.focusVisible {
        focusVisibleCode = focusVisible ? 1 : 0
      } else {
        focusVisibleCode = -1
      }
      element_focusWithOptions(id, options.preventScroll ? 1 : 0, focusVisibleCode)
    }

    public func click() {
      element_click(id)
    }

    /// `setPointerCapture(pointerId)`: the pointer's later events (moves, its
    /// release, its cancel) are this element's wherever the pointer goes,
    /// until it is let go or `releasePointerCapture`.
    public func setPointerCapture(_ pointerId: Int) {
      element_setPointerCapture(id, Int32(pointerId))
    }

    /// `releasePointerCapture(pointerId)`.
    public func releasePointerCapture(_ pointerId: Int) {
      element_releasePointerCapture(id, Int32(pointerId))
    }

    /// `hasPointerCapture(pointerId)`.
    public func hasPointerCapture(_ pointerId: Int) -> Bool {
      element_hasPointerCapture(id, Int32(pointerId)) != 0
    }

    public func blur() {
      element_blur(id)
    }

    public func scrollIntoView(_ options: CSSOM.ScrollIntoViewOptions? = nil) {
      if let options = options {
        var behaviorBuffer = Array(options.behavior.utf8)
        behaviorBuffer.append(0)
        var blockBuffer = Array(options.block.utf8)
        blockBuffer.append(0)
        var inlineBuffer = Array(options.inline.utf8)
        inlineBuffer.append(0)

        behaviorBuffer.withUnsafeBufferPointer { bPtr in
          bPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: behaviorBuffer.count) {
            behaviorPointer in
            blockBuffer.withUnsafeBufferPointer { blPtr in
              blPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: blockBuffer.count) {
                blockPointer in
                inlineBuffer.withUnsafeBufferPointer { iPtr in
                  iPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: inlineBuffer.count)
                  { inlinePointer in
                    element_scrollIntoView(id, behaviorPointer, blockPointer, inlinePointer)
                  }
                }
              }
            }
          }
        }
      } else {
        element_scrollIntoView(id, nil, nil, nil)
      }
    }

    public func getBoundingClientRect() -> DOM.Rect? {
      let buffer = UnsafeMutablePointer<Double>.allocate(capacity: 8)
      defer { buffer.deallocate() }
      let success = element_getBoundingClientRect(id, buffer)
      if success != 0 {
        return DOM.Rect(
          x: buffer[0], y: buffer[1], width: buffer[2], height: buffer[3],
          top: buffer[4], right: buffer[5], bottom: buffer[6], left: buffer[7]
        )
      }
      return nil
    }

    /// `SVGGraphicsElement.getBBox()`: the box of its content in its own
    /// user space (an `<svg>`'s, in its viewBox's units); nil for an element
    /// that is no SVG graphic, or one not rendered.
    public func getBBox() -> DOM.Rect? {
      let buffer = UnsafeMutablePointer<Double>.allocate(capacity: 8)
      defer { buffer.deallocate() }
      guard element_getBBox(id, buffer) != 0 else { return nil }
      return DOM.Rect(
        x: buffer[0], y: buffer[1], width: buffer[2], height: buffer[3],
        top: buffer[4], right: buffer[5], bottom: buffer[6], left: buffer[7]
      )
    }

    public func closest(_ selector: String) -> DOM.Element? {
      ensureElementFactoryRegistered()
      var buffer = Array(selector.utf8)
      buffer.append(0)
      return buffer.withUnsafeBufferPointer { bufferPtr in
        bufferPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) {
          pointer in
          let newID = element_closest(id, pointer, Int32(buffer.count - 1))
          return newID >= 0 ? ElementFactory.create(id: newID) : nil
        }
      }
    }

    public func cloneNode(deep: Bool) -> DOM.Element {
      ensureElementFactoryRegistered()
      let newID = element_cloneNode(id, deep ? 1 : 0)
      return ElementFactory.create(id: newID)
    }

    public var className: String {
      get { return getAttribute("class") ?? "" }
      set { setAttribute("class", newValue) }
    }

    @discardableResult
    public func setAttribute(_ name: HTMLAttributeName, _ value: ARIA.Live) -> Self {
      return setAttribute(name.rawValue, value.rawValue)
    }

    @discardableResult
    public func setAttribute(_ name: HTMLAttributeName, _ value: ARIA.Role) -> Self {
      return setAttribute(name.rawValue, value.rawValue)
    }

    @discardableResult
    public func setAttribute(_ name: HTMLAttributeName, _ value: HTML.Button.`Type`) -> Self {
      return setAttribute(name.rawValue, value.rawValue)
    }

    @discardableResult
    public func setAttribute(_ name: HTMLAttributeName, _ value: HTML.Input.`Type`) -> Self {
      return setAttribute(name.rawValue, value.rawValue)
    }

    @discardableResult
    public func setAttribute(_ name: HTMLAttributeName, _ value: HTML.Input.Autocomplete) -> Self {
      return setAttribute(name.rawValue, value.rawValue)
    }

    @discardableResult
    public func setAttribute(_ name: HTMLAttributeName, _ value: CSS.Keyword.Global) -> Self {
      return setAttribute(name.rawValue, toString(value.staticRawValue))
    }

    @discardableResult
    public func setAttribute(_ name: HTMLAttributeName, _ value: CSS.Keyword.None) -> Self {
      return setAttribute(name.rawValue, toString(value.staticRawValue))
    }

    @discardableResult
    public func setAttribute(_ name: HTMLAttributeName, _ value: Int) -> Self {
      return setAttribute(name.rawValue, intToString(value))
    }

    public func setDisabled(_ disabled: Bool) {
      element_setDisabled(Int32(id), disabled ? 1 : 0)
    }

    public var isImageLoaded: Bool {
      element_isImageLoaded(Int32(id)) != 0
    }

    /// `HTMLImageElement.naturalWidth` and `naturalHeight`: the image's own
    /// pixels, 0 until it is read (and for any element that is no image).
    public var naturalWidth: Double {
      element_naturalWidth(Int32(id))
    }

    public var naturalHeight: Double {
      element_naturalHeight(Int32(id))
    }

    public var inputValue: String {
      ThreeJSBridgeValidation.readGrowableUTF8String(initialCapacity: 256) { buffer, capacity in
        element_getInputValue(Int32(id), buffer, capacity)
      }
    }

    public var href: String {
      get { getAttribute(.href) ?? "" }
      set { setAttribute(.href, newValue) }
    }

    public func fetch(_ url: String, _ callback: @escaping @Sendable (String?) -> Void) {
      window.fetch(url) { response in
        callback(response.ok ? response.jsonString : nil)
      }
    }

    /// Fetch a fragment of HTML straight into this element.
    ///
    /// The document never enters wasm memory. `invokeWasmCallback` marshals its
    /// string through one fixed temp pointer sized for event keys, so a large
    /// fragment passed back that way lands on the Swift heap and the next call
    /// dies with "memory access out of bounds". HTML destined for the DOM has
    /// no business in wasm memory anyway—the callback carries only whether it
    /// arrived.
    public func loadFragment(_ url: String, _ callback: @escaping @Sendable (Bool) -> Void) {
      let callbackID = CallbackRegistry.registerOnce { result in
        callback(stringEquals(result.toString(), "ok"))
      }

      var urlBuffer = Array(url.utf8)
      urlBuffer.append(0)
      urlBuffer.withUnsafeBufferPointer { urlPtr in
        urlPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: urlBuffer.count) {
          urlPointer in
          element_loadFragment(id, urlPointer, Int32(url.utf8.count), Int32(callbackID))
        }
      }
    }

    /// `loadFragment` for a fragment too long to parse in one task: its
    /// markup cut where it holds `<!--part-->` comments, each part parsed
    /// in a task of its own (`requestIdleCallback`, as many parts a task as
    /// its `timeRemaining()` allows, one at least), into a detached copy of
    /// the element the first part opens, then set as this element's
    /// children once whole. A part's markup closes what it opens, so a
    /// part is parsed alone as it would be in place; the comments are not
    /// kept.
    public func loadFragmentInParts(_ url: String, _ callback: @escaping @Sendable (Bool) -> Void) {
      let callbackID = CallbackRegistry.registerOnce { result in
        callback(stringEquals(result.toString(), "ok"))
      }
      var urlBuffer = Array(url.utf8)
      urlBuffer.append(0)
      urlBuffer.withUnsafeBufferPointer { urlPtr in
        urlPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: urlBuffer.count) { urlPointer in
          element_loadFragmentInParts(id, urlPointer, Int32(url.utf8.count), Int32(callbackID))
        }
      }
    }

    /// The same, in a named group a later `Fragments.abort(group)` cancels:
    /// an aborted load calls back `false`.
    public func loadFragment(_ url: String, group: String, _ callback: @escaping @Sendable (Bool) -> Void) {
      let callbackID = CallbackRegistry.registerOnce { result in
        callback(stringEquals(result.toString(), "ok"))
      }
      var urlBuffer = Array(url.utf8)
      urlBuffer.append(0)
      var groupBuffer = Array(group.utf8)
      groupBuffer.append(0)
      urlBuffer.withUnsafeBufferPointer { urlPtr in
        groupBuffer.withUnsafeBufferPointer { groupPtr in
          urlPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: urlBuffer.count) { urlPointer in
            groupPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: groupBuffer.count) { groupPointer in
              element_loadFragmentInGroup(
                id, urlPointer, Int32(url.utf8.count), groupPointer, Int32(group.utf8.count), Int32(callbackID))
            }
          }
        }
      }
    }

    /// The same, posting a URL-encoded form body in a named group a later
    /// `Fragments.abort(group)` cancels: an aborted load calls back `false`.
    public func loadFragment(
      _ url: String, postingBody body: String, group: String,
      _ callback: @escaping @Sendable (Bool) -> Void
    ) {
      let callbackID = CallbackRegistry.registerOnce { result in
        callback(stringEquals(result.toString(), "ok"))
      }
      var urlBuffer = Array(url.utf8)
      urlBuffer.append(0)
      var bodyBuffer = Array(body.utf8)
      bodyBuffer.append(0)
      var groupBuffer = Array(group.utf8)
      groupBuffer.append(0)
      urlBuffer.withUnsafeBufferPointer { urlPtr in
        bodyBuffer.withUnsafeBufferPointer { bodyPtr in
          groupBuffer.withUnsafeBufferPointer { groupPtr in
            urlPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: urlBuffer.count) { urlPointer in
              bodyPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: bodyBuffer.count) { bodyPointer in
                groupPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: groupBuffer.count) { groupPointer in
                  element_loadFragmentPostingBodyInGroup(
                    id,
                    urlPointer, Int32(url.utf8.count),
                    bodyPointer, Int32(body.utf8.count),
                    groupPointer, Int32(group.utf8.count),
                    Int32(callbackID))
                }
              }
            }
          }
        }
      }
    }

    /// The same, posting a form's fields as the fetch's body—what `fetch`
    /// sends given `new FormData(form)`—so a text being edited is sent from
    /// the page itself and never passes through wasm memory either.
    public func loadFragment(
      _ url: String, posting form: DOM.Element, _ callback: @escaping @Sendable (Bool) -> Void
    ) {
      let callbackID = CallbackRegistry.registerOnce { result in
        callback(stringEquals(result.toString(), "ok"))
      }

      var urlBuffer = Array(url.utf8)
      urlBuffer.append(0)
      urlBuffer.withUnsafeBufferPointer { urlPtr in
        urlPtr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: urlBuffer.count) {
          urlPointer in
          element_loadFragmentPosting(
            id, urlPointer, Int32(url.utf8.count), Int32(form.id), Int32(callbackID))
        }
      }
    }

    public var indeterminate: Bool {
      get { element_getIndeterminate(id) != 0 }
      set { element_setIndeterminate(id, newValue ? 1 : 0) }
    }

    public var idString: String {
      get { getAttribute(.id) ?? "" }
      set { setAttribute(.id, newValue) }
    }

    public func getComputedTextLength() -> Double {
      element_getComputedTextLength(id)
    }

    public func appendChild(_ child: DOM.Element) {
      (self as DOM.Node).appendChild(child as DOM.Node)
    }

    /// `Node.removeChild(child)`: detaches `child` from this element without
    /// invalidating its bridge handle, so a retained Swift wrapper can be
    /// reinserted later. Call `child.forgetIfDetached()` when permanently
    /// discarding a detached node to release its handle and listeners.
    public func removeChild(_ child: DOM.Element) {
      element_removeChild(id, child.id)
    }

    public func insertBefore(_ newChild: DOM.Element, _ reference: DOM.Element) {
      (self as DOM.Node).insertBefore(newChild as DOM.Node, reference as DOM.Node)
    }

    /// `Element.replaceChildren(...nodes)`: every child node goes (text too)
    /// and `nodes` take their place, in order, moved from wherever they were.
    public func replaceChildren(_ nodes: [DOM.Element]) {
      setInnerHTML("")
      for node in nodes { appendChild(node) }
    }

    // Observe size changes via ResizeObserver. Callback receives (width, height) in CSS pixels.
    // JS encodes payload as "width,height" (e.g. "800.0,600.0").
    //
    // The handle stops it (`unobserveResize`), which also lets go of the
    // callback: a view that leaves the page does so, or its callback and the
    // element it watches stay for the page's life.
    @discardableResult
    public func observeResize(_ callback: @escaping @Sendable (Double, Double) -> Void) -> Int32 {
      let callbackID = CallbackRegistry.register { payload in
        let str = payload.toString()
        let parts = stringSplit(str, separator: ",")
        guard parts.count == 2 else { return }
        let w = parseDouble(parts[0]) ?? 0
        let h = parseDouble(parts[1]) ?? 0
        callback(w, h)
      }
      let handle = element_observeResize(Int32(id), Int32(callbackID))
      if handle < 0 {
        CallbackRegistry.unregister(callbackID)
      }
      return handle
    }

    /// Stops an `observeResize`.
    public func unobserveResize(_ handle: Int32) {
      let callbackID = element_unobserveResize(handle)
      if callbackID >= 0 { CallbackRegistry.unregister(callbackID) }
    }

    /// `IntersectionObserver` on this element: `callback` says, whenever it
    /// changes, whether any of the element is in view, the viewport grown by
    /// `rootMargin` (CSS margin syntax, "200px 0px"). An element in view with
    /// no area there (clipped by a closed ancestor) is not. The handle stops
    /// it (`unobserveIntersection`).
    @discardableResult
    public func observeIntersection(
      rootMargin: String = "0px", _ callback: @escaping @Sendable (Bool) -> Void
    ) -> Int32 {
      let callbackID = CallbackRegistry.register { payload in
        callback(stringEquals(payload.toString(), "1"))
      }
      var buffer = Array(rootMargin.utf8)
      buffer.append(0)
      let handle = buffer.withUnsafeBufferPointer { ptr in
        ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
          element_observeIntersection(id, pointer, Int32(buffer.count - 1), Int32(callbackID))
        }
      }
      if handle < 0 {
        CallbackRegistry.unregister(callbackID)
      }
      return handle
    }

    /// Stops an `observeIntersection`.
    public func unobserveIntersection(_ handle: Int32) {
      let callbackID = element_unobserveIntersection(handle)
      if callbackID >= 0 { CallbackRegistry.unregister(callbackID) }
    }

    public func setInnerHTML(_ html: String) {
      var buffer = Array(html.utf8)
      buffer.append(0)
      buffer.withUnsafeBufferPointer { ptr in
        ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
          element_setInnerHTML(id, pointer, Int32(buffer.count - 1))
        }
      }
    }

    public func setStyleProperty(_ property: String, _ value: String) {
      var propBuf = Array(property.utf8)
      propBuf.append(0)
      var valBuf = Array(value.utf8)
      valBuf.append(0)
      propBuf.withUnsafeBufferPointer { pptr in
        valBuf.withUnsafeBufferPointer { vptr in
          pptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: propBuf.count) { propPtr in
            vptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: valBuf.count) { valPtr in
              element_setStyleProperty(id, propPtr, Int32(propBuf.count - 1), valPtr, Int32(valBuf.count - 1), nil, 0)
            }
          }
        }
      }
    }

    /// `requestFullscreen()`, its promise as a callback: `true` once the
    /// element is fullscreen, `false` when the request is rejected
    /// (fullscreen not enabled, a permission refused, no user activation)
    /// or the browser has no Fullscreen API.
    public func requestFullscreen(_ completion: @escaping @Sendable (Bool) -> Void) {
      let callbackID = CallbackRegistry.registerOnce { result in
        completion(stringEquals(result.toString(), "ok"))
      }
      element_requestFullscreen(Int32(id), Int32(callbackID))
    }

    /// `showPopover()`: moves the element into the top layer—over everything on
    /// the page whatever its z-index or stacking context—with its `::backdrop`
    /// right under it; the page behind stays live, and a `manual` popover stays
    /// until `hidePopover`. It needs a `popover` attribute. Returns `true` only
    /// when the element actually matches `:popover-open` after the call (so a
    /// canceled opening `beforetoggle` returns `false`, as do refused calls or
    /// browsers without the Popover API).
    @discardableResult
    public func showPopover() -> Bool {
      element_showPopover(Int32(id)) != 0
    }

    /// `hidePopover()`: out of the top layer, back to where it stands.
    /// One not shown is left as it is.
    public func hidePopover() {
      element_hidePopover(Int32(id))
    }
  }

  @_extern(wasm, module: "env", name: "element_getTextContent")
  func element_getTextContent(
    _ elementID: Int32, _ resultBuffer: UnsafeMutablePointer<UInt8>, _ maxLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "element_childElementCount")
  func element_childElementCount(_ elementID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "element_setTextContent")
  func element_setTextContent(_ elementID: Int32, _ pointer: UnsafePointer<CChar>, _ len: Int32)

  @_extern(wasm, module: "env", name: "element_querySelector")
  func element_querySelector(
    _ elementID: Int32, _ selectorPointer: UnsafePointer<CChar>, _ selectorLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "element_querySelectorAll")
  func element_querySelectorAll(
    _ elementID: Int32, _ selectorPointer: UnsafePointer<CChar>, _ selectorLen: Int32,
    _ buffer: UnsafeMutablePointer<Int32>, _ maxElements: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "element_addEventListener")
  func element_addEventListener(
    _ elementID: Int32, _ eventPointer: UnsafePointer<CChar>, _ eventLen: Int32, _ callbackID: Int32, _ capture: Int32, _ passive: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "element_removeEventListener")
  func element_removeEventListener(
    _ elementID: Int32, _ eventPointer: UnsafePointer<CChar>, _ eventLen: Int32, _ callbackID: Int32)

  @_extern(wasm, module: "env", name: "element_dispatchEvent")
  func element_dispatchEvent(
    _ elementID: Int32, _ eventPointer: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "element_dispatchCustomEvent")
  func element_dispatchCustomEvent(_ elementID: Int32, _ eventPointer: Int32)

  @_extern(wasm, module: "env", name: "element_getIndeterminate")
  func element_getIndeterminate(_ elementID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "element_setIndeterminate")
  func element_setIndeterminate(_ elementID: Int32, _ value: Int32)

  @_extern(wasm, module: "env", name: "element_setPointerCapture")
  func element_setPointerCapture(_ elementID: Int32, _ pointerId: Int32)

  @_extern(wasm, module: "env", name: "element_releasePointerCapture")
  func element_releasePointerCapture(_ elementID: Int32, _ pointerId: Int32)

  @_extern(wasm, module: "env", name: "element_hasPointerCapture")
  func element_hasPointerCapture(_ elementID: Int32, _ pointerId: Int32) -> Int32

  @_extern(wasm, module: "env", name: "element_focus")
  func element_focus(_ elementID: Int32)

  @_extern(wasm, module: "env", name: "element_focusWithOptions")
  func element_focusWithOptions(_ elementID: Int32, _ preventScroll: Int32, _ focusVisible: Int32)

  @_extern(wasm, module: "env", name: "element_scrollIntoView")
  func element_scrollIntoView(
    _ elementID: Int32, _ behavior: UnsafePointer<CChar>?, _ block: UnsafePointer<CChar>?,
    _ inline: UnsafePointer<CChar>?)

  @_extern(wasm, module: "env", name: "element_click")
  func element_click(_ elementID: Int32)

  @_extern(wasm, module: "env", name: "element_blur")
  func element_blur(_ elementID: Int32)

  @_extern(wasm, module: "env", name: "element_getBoundingClientRect")
  func element_getBoundingClientRect(_ elementID: Int32, _ buffer: UnsafeMutablePointer<Double>)
    -> Int32

  @_extern(wasm, module: "env", name: "element_getBBox")
  func element_getBBox(_ elementID: Int32, _ buffer: UnsafeMutablePointer<Double>) -> Int32

  @_extern(wasm, module: "env", name: "element_closest")
  func element_closest(
    _ elementID: Int32, _ selectorPointer: UnsafePointer<CChar>, _ selectorLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "element_cloneNode")
  func element_cloneNode(_ elementID: Int32, _ deep: Int32) -> Int32

  @_extern(wasm, module: "env", name: "element_getTagName")
  func element_getTagName(
    _ elementID: Int32, _ buffer: UnsafeMutablePointer<UInt8>, _ bufferLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "element_setAttribute")
  func element_setAttribute(
    _ elementID: Int32, _ namePointer: UnsafePointer<CChar>, _ nameLen: Int32,
    _ valuePointer: UnsafePointer<CChar>, _ valueLen: Int32)

  @_extern(wasm, module: "env", name: "element_loadFragmentInGroup")
  func element_loadFragmentInGroup(
    _ elementID: Int32, _ urlPointer: UnsafePointer<CChar>, _ urlLen: Int32, _ groupPointer: UnsafePointer<CChar>,
    _ groupLen: Int32, _ callbackID: Int32)

  @_extern(wasm, module: "env", name: "element_loadFragmentPostingBodyInGroup")
  func element_loadFragmentPostingBodyInGroup(
    _ elementID: Int32, _ urlPointer: UnsafePointer<CChar>, _ urlLen: Int32,
    _ bodyPointer: UnsafePointer<CChar>, _ bodyLen: Int32,
    _ groupPointer: UnsafePointer<CChar>, _ groupLen: Int32, _ callbackID: Int32)

  @_extern(wasm, module: "env", name: "fragments_abort")
  func fragments_abort(_ groupPointer: UnsafePointer<CChar>, _ groupLen: Int32)

  /// Fragment loads in flight, by the group they were started in.
  public enum Fragments {
    /// Every load of `group` still in flight cancelled (`AbortController`).
    public static func abort(_ group: String) {
      var buffer = Array(group.utf8)
      buffer.append(0)
      buffer.withUnsafeBufferPointer { pointer in
        pointer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) {
          fragments_abort($0, Int32(group.utf8.count))
        }
      }
    }
  }

  @_extern(wasm, module: "env", name: "element_loadFragmentInParts")
  func element_loadFragmentInParts(
    _ elementID: Int32, _ urlPointer: UnsafePointer<CChar>, _ urlLen: Int32, _ callbackID: Int32)

  @_extern(wasm, module: "env", name: "element_loadFragment")
  func element_loadFragment(
    _ elementID: Int32, _ urlPointer: UnsafePointer<CChar>, _ urlLen: Int32, _ callbackID: Int32)

  @_extern(wasm, module: "env", name: "element_loadFragmentPosting")
  func element_loadFragmentPosting(
    _ elementID: Int32, _ urlPointer: UnsafePointer<CChar>, _ urlLen: Int32, _ formID: Int32,
    _ callbackID: Int32)

  @_extern(wasm, module: "env", name: "element_setInnerHTML")
  func element_setInnerHTML(_ elementID: Int32, _ pointer: UnsafePointer<CChar>, _ len: Int32)

  @_extern(wasm, module: "env", name: "element_setStyleProperty")
  func element_setStyleProperty(
    _ elementID: Int32, _ propPointer: UnsafePointer<CChar>, _ propLen: Int32,
    _ valPointer: UnsafePointer<CChar>, _ valLen: Int32, _ priorityPointer: UnsafePointer<CChar>?,
    _ priorityLen: Int32)

  @_extern(wasm, module: "env", name: "element_removeStyleProperty")
  func element_removeStyleProperty(
    _ elementID: Int32, _ propPointer: UnsafePointer<CChar>, _ propLen: Int32)

  @_extern(wasm, module: "env", name: "element_getStyleProperty")
  func element_getStyleProperty(
    _ elementID: Int32, _ propPointer: UnsafePointer<CChar>, _ propLen: Int32,
    _ buffer: UnsafeMutablePointer<UInt8>, _ bufferLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "element_addClass")
  func element_addClass(_ elementID: Int32, _ classPointer: UnsafePointer<CChar>, _ classLen: Int32)

  @_extern(wasm, module: "env", name: "element_removeClass")
  func element_removeClass(
    _ elementID: Int32, _ classPointer: UnsafePointer<CChar>, _ classLen: Int32)

  @_extern(wasm, module: "env", name: "element_toggleClass")
  func element_toggleClass(
    _ elementID: Int32, _ classPointer: UnsafePointer<CChar>, _ classLen: Int32)

  @_extern(wasm, module: "env", name: "element_getComputedTextLength")
  func element_getComputedTextLength(_ elementID: Int32) -> Double

  @_extern(wasm, module: "env", name: "element_appendChild")
  func element_appendChild(_ parentID: Int32, _ childID: Int32)

  @_extern(wasm, module: "env", name: "element_removeChild")
  func element_removeChild(_ parentID: Int32, _ childID: Int32)

  @_extern(wasm, module: "env", name: "element_insertBefore")
  func element_insertBefore(_ parentID: Int32, _ newChildID: Int32, _ referenceID: Int32)

  @_extern(wasm, module: "env", name: "element_setDisabled")
  func element_setDisabled(_ elementID: Int32, _ disabled: Int32)

  @_extern(wasm, module: "env", name: "element_isImageLoaded")
  func element_isImageLoaded(_ elementID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "element_naturalWidth")
  func element_naturalWidth(_ elementID: Int32) -> Double

  @_extern(wasm, module: "env", name: "element_naturalHeight")
  func element_naturalHeight(_ elementID: Int32) -> Double

  @_extern(wasm, module: "env", name: "element_observeResize")
  func element_observeResize(_ elementID: Int32, _ callbackID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "element_unobserveResize")
  func element_unobserveResize(_ handle: Int32) -> Int32

  @_extern(wasm, module: "env", name: "element_observeIntersection")
  func element_observeIntersection(
    _ elementID: Int32, _ marginPointer: UnsafePointer<CChar>, _ marginLen: Int32, _ callbackID: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "element_unobserveIntersection")
  func element_unobserveIntersection(_ handle: Int32) -> Int32

  @_extern(wasm, module: "env", name: "element_getInputValue")
  func element_getInputValue(_ elementID: Int32, _ buffer: UnsafeMutablePointer<UInt8>, _ maxLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "element_requestFullscreen")
  func element_requestFullscreen(_ elementID: Int32, _ callbackID: Int32)

  @_extern(wasm, module: "env", name: "element_showPopover")
  func element_showPopover(_ elementID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "element_hidePopover")
  func element_hidePopover(_ elementID: Int32)

  @_extern(wasm, module: "env", name: "artifact_preloadImages")
  func artifact_preloadImages(_ urlsPointer: UnsafePointer<CChar>, _ urlsLen: Int32, _ timeout: Double)

  /// Fetches `urls` ahead, at low priority, as many at once as a browser
  /// sends to one host over HTTP/1.1; each let go after `timeout`
  /// milliseconds (0: the browser's own limit). A new batch stops the last
  /// one's loads it does not ask for again.
  public func preloadImages(urls: [String], timeout: Double) {
    let joined = stringJoin(urls, separator: "\n")
    var buffer = Array(joined.utf8)
    buffer.append(0)
    buffer.withUnsafeBufferPointer { ptr in
      ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { cPtr in
        artifact_preloadImages(cPtr, Int32(buffer.count - 1), timeout)
      }
    }
  }
#endif
