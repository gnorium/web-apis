/// Checked grow-and-retry readers for browser event string properties (`event_key`,
/// `event_getKey`, `event_pointerType`, `event_propertyName`), sharing the same
/// negative-required-capacity protocol as `ThreeJSBridgeValidation`.
internal enum EventBridgeStringReader {
  static let initialKeyCapacity = 64
  static let initialPointerTypeCapacity = 32
  static let initialPropertyNameCapacity = 64

  static func readUTF8Key(
    initialCapacity: Int = initialKeyCapacity,
    read: (UnsafeMutablePointer<UInt8>, Int32) -> Int32
  ) -> String {
    ThreeJSBridgeValidation.readGrowableUTF8String(
      initialCapacity: initialCapacity, read: read)
  }

  static func readCCharKey(
    initialCapacity: Int = initialKeyCapacity,
    read: (UnsafeMutablePointer<CChar>, Int32) -> Int32
  ) -> String {
    ThreeJSBridgeValidation.readGrowableString(
      initialCapacity: initialCapacity, read: read)
  }

  static func readPointerType(
    initialCapacity: Int = initialPointerTypeCapacity,
    read: (UnsafeMutablePointer<UInt8>, Int32) -> Int32
  ) -> String {
    ThreeJSBridgeValidation.readGrowableUTF8String(
      initialCapacity: initialCapacity, read: read)
  }

  static func readPropertyName(
    initialCapacity: Int = initialPropertyNameCapacity,
    read: (UnsafeMutablePointer<UInt8>, Int32) -> Int32
  ) -> String {
    ThreeJSBridgeValidation.readGrowableUTF8String(
      initialCapacity: initialCapacity, read: read)
  }
}

#if SERVER
  import DOMBuilder
  import EmbeddedSwiftUtilities
  import WebTypes

  public struct Event: Sendable {
    /// Event type enum matching the Event.type DOM API
    public enum `Type`: String, Sendable {
      case click = "click"
      case change = "change"
      case input = "input"
      case submit = "submit"
      case focus = "focus"
      case blur = "blur"
      case focusin = "focusin"
      case focusout = "focusout"
      case keydown = "keydown"
      case keyup = "keyup"
      case keypress = "keypress"
      case mousedown = "mousedown"
      case mouseup = "mouseup"
      case mouseover = "mouseover"
      case mouseout = "mouseout"
      case mouseenter = "mouseenter"
      case mouseleave = "mouseleave"
      case mousemove = "mousemove"
      case scroll = "scroll"
      case resize = "resize"
      case load = "load"
      case unload = "unload"
      case wheel = "wheel"
      case transitionend = "transitionend"
      case pointerdown = "pointerdown"
      case pointerup = "pointerup"
      case pointermove = "pointermove"
      case pointercancel = "pointercancel"
      case transitioncancel = "transitioncancel"
      case transitionrun = "transitionrun"
      case transitionstart = "transitionstart"
      case toggle = "toggle"
      case touchstart = "touchstart"
      case touchend = "touchend"
      case touchmove = "touchmove"
      case touchcancel = "touchcancel"
      case dblclick = "dblclick"
      case dragstart = "dragstart"
      case drag = "drag"
      case dragend = "dragend"
      case dragenter = "dragenter"
      case dragleave = "dragleave"
      case dragover = "dragover"
      case drop = "drop"
      case fullscreenchange = "fullscreenchange"
      case close = "close"
      case cancel = "cancel"

      public var staticString: StaticString {
        switch self {
        case .click: return "click"
        case .change: return "change"
        case .input: return "input"
        case .submit: return "submit"
        case .focus: return "focus"
        case .blur: return "blur"
        case .focusin: return "focusin"
        case .focusout: return "focusout"
        case .keydown: return "keydown"
        case .keyup: return "keyup"
        case .keypress: return "keypress"
        case .mousedown: return "mousedown"
        case .mouseup: return "mouseup"
        case .mouseover: return "mouseover"
        case .mouseout: return "mouseout"
        case .mouseenter: return "mouseenter"
        case .mouseleave: return "mouseleave"
        case .mousemove: return "mousemove"
        case .scroll: return "scroll"
        case .resize: return "resize"
        case .load: return "load"
        case .unload: return "unload"
        case .wheel: return "wheel"
        case .transitionend: return "transitionend"
        case .pointerdown: return "pointerdown"
        case .pointerup: return "pointerup"
        case .pointermove: return "pointermove"
        case .pointercancel: return "pointercancel"
        case .transitioncancel: return "transitioncancel"
        case .transitionrun: return "transitionrun"
        case .transitionstart: return "transitionstart"
        case .toggle: return "toggle"
        case .touchstart: return "touchstart"
        case .touchend: return "touchend"
        case .touchmove: return "touchmove"
        case .touchcancel: return "touchcancel"
        case .dblclick: return "dblclick"
        case .dragstart: return "dragstart"
        case .drag: return "drag"
        case .dragend: return "dragend"
        case .dragenter: return "dragenter"
        case .dragleave: return "dragleave"
        case .dragover: return "dragover"
        case .drop: return "drop"
        case .fullscreenchange: return "fullscreenchange"
        case .close: return "close"
        case .cancel: return "cancel"
        }
      }
    }

    // Static members for shorthand access
    public static let click: StaticString = "click"
    public static let change: StaticString = "change"
    public static let input: StaticString = "input"
    public static let submit: StaticString = "submit"
    public static let focus: StaticString = "focus"
    public static let blur: StaticString = "blur"
    public static let focusin: StaticString = "focusin"
    public static let focusout: StaticString = "focusout"
    public static let keydown: StaticString = "keydown"
    public static let keyup: StaticString = "keyup"
    public static let keypress: StaticString = "keypress"
    public static let mousedown: StaticString = "mousedown"
    public static let mouseup: StaticString = "mouseup"
    public static let mouseover: StaticString = "mouseover"
    public static let mouseout: StaticString = "mouseout"
    public static let mouseenter: StaticString = "mouseenter"
    public static let mouseleave: StaticString = "mouseleave"
    public static let mousemove: StaticString = "mousemove"
    public static let scroll: StaticString = "scroll"
    public static let resize: StaticString = "resize"
    public static let load: StaticString = "load"
    public static let unload: StaticString = "unload"
    public static let transitionend: StaticString = "transitionend"
    public static let pointerdown: StaticString = "pointerdown"
    public static let pointerup: StaticString = "pointerup"
    public static let pointermove: StaticString = "pointermove"
    public static let pointercancel: StaticString = "pointercancel"
    public static let transitioncancel: StaticString = "transitioncancel"
    public static let transitionrun: StaticString = "transitionrun"
    public static let transitionstart: StaticString = "transitionstart"
    public static let toggle: StaticString = "toggle"
    public static let touchstart: StaticString = "touchstart"
    public static let touchend: StaticString = "touchend"
    public static let touchmove: StaticString = "touchmove"
    public static let touchcancel: StaticString = "touchcancel"
    public static let dblclick: StaticString = "dblclick"
    public static let dragstart: StaticString = "dragstart"
    public static let drag: StaticString = "drag"
    public static let dragend: StaticString = "dragend"
    public static let dragenter: StaticString = "dragenter"
    public static let dragleave: StaticString = "dragleave"
    public static let dragover: StaticString = "dragover"
    public static let drop: StaticString = "drop"
    public static let fullscreenchange: StaticString = "fullscreenchange"
    public static let close: StaticString = "close"
    public static let cancel: StaticString = "cancel"

    // Event instance properties
    private let isBridged: Bool
    private let parsedDetail: String?
    private let snapshottedDetail: String?
    public let targetID: Int32
    public let payload: CallbackString

    /// Returns the event's string detail, distinguishing an absent detail
    /// (`nil`, e.g. on an ordinary browser `Event`) from an explicitly empty
    /// string (`Optional("")`). Bridged events never interpret their numeric
    /// dispatch handle as detail.
    public var optionalDetail: String? {
      isBridged ? snapshottedDetail : parsedDetail
    }

    /// Returns the event's string detail, or `""` when none was supplied.
    public var detail: String {
      optionalDetail ?? ""
    }

    public var target: DOM.Element? {
      targetID >= 0 ? DOM.Element(id: targetID) : nil
    }

    public init(detail: String = "", targetID: Int32 = -1) {
      self.isBridged = false
      self.parsedDetail = detail
      self.snapshottedDetail = nil
      self.targetID = targetID
      self.payload = .empty
    }

    /// Constructs an `Event` from a JS bridge dispatch handle. Never
    /// interprets the handle bytes as `targetID` or `detail`.
    public init(bridgedPayload: CallbackString) {
      self.isBridged = true
      self.payload = bridgedPayload
      self.snapshottedDetail = nil
      self.parsedDetail = nil
      self.targetID = -1
    }

    internal init(bridgedPayload: CallbackString, snapshottedDetail: String?) {
      self.isBridged = true
      self.payload = bridgedPayload
      self.snapshottedDetail = snapshottedDetail
      self.parsedDetail = nil
      self.targetID = -1
    }

    /// Constructs an `Event` from a synthetic `"targetID:detail"` payload for
    /// unit tests and in-process synthetic dispatch.
    public init(syntheticPayload: CallbackString) {
      self.isBridged = false
      self.payload = syntheticPayload
      self.snapshottedDetail = nil
      let stringValue = syntheticPayload.toString()
      if let colonIndex = stringIndexOfChar(stringValue, 58), colonIndex > 0 {  // 58 is ':'
        let idStr = stringSubstring(stringValue, from: 0, to: colonIndex)
        self.targetID = Int32(parseInt(idStr) ?? -1)
        self.parsedDetail = stringSubstring(stringValue, from: colonIndex + 1)
      } else {
        self.targetID = -1
        self.parsedDetail = stringValue
      }
    }
  }
#endif

#if CLIENT
  import DOMBuilder
  import EmbeddedSwiftUtilities
  import WebTypes

  public struct Event: Sendable {
    /// Event type enum matching the Event.type DOM API
    public enum `Type`: Sendable, RawRepresentable {
      case click
      case change
      case input
      case submit
      case focus
      case blur
      case focusin
      case focusout
      case keydown
      case keyup
      case keypress
      case mousedown
      case mouseup
      case mouseover
      case mouseout
      case mouseenter
      case mouseleave
      case mousemove
      case scroll
      case resize
      case load
      case unload
      case wheel
      case transitionend
      case pointerdown
      case pointerup
      case pointermove
      case pointercancel
      case transitioncancel
      case transitionrun
      case transitionstart
      case toggle
      case touchstart
      case touchend
      case touchmove
      case touchcancel
      case dblclick
      case dragstart
      case drag
      case dragend
      case dragenter
      case dragleave
      case dragover
      case drop
      case fullscreenchange
      case error
      case contextmenu
      case close
      case cancel

      public var rawValue: String {
        switch self {
        case .click: return "click"
        case .change: return "change"
        case .input: return "input"
        case .submit: return "submit"
        case .focus: return "focus"
        case .blur: return "blur"
        case .focusin: return "focusin"
        case .focusout: return "focusout"
        case .keydown: return "keydown"
        case .keyup: return "keyup"
        case .keypress: return "keypress"
        case .mousedown: return "mousedown"
        case .mouseup: return "mouseup"
        case .mouseover: return "mouseover"
        case .mouseout: return "mouseout"
        case .mouseenter: return "mouseenter"
        case .mouseleave: return "mouseleave"
        case .mousemove: return "mousemove"
        case .scroll: return "scroll"
        case .resize: return "resize"
        case .load: return "load"
        case .unload: return "unload"
        case .wheel: return "wheel"
        case .transitionend: return "transitionend"
        case .pointerdown: return "pointerdown"
        case .pointerup: return "pointerup"
        case .pointermove: return "pointermove"
        case .pointercancel: return "pointercancel"
        case .transitioncancel: return "transitioncancel"
        case .transitionrun: return "transitionrun"
        case .transitionstart: return "transitionstart"
        case .toggle: return "toggle"
        case .touchstart: return "touchstart"
        case .touchend: return "touchend"
        case .touchmove: return "touchmove"
        case .touchcancel: return "touchcancel"
        case .dblclick: return "dblclick"
        case .dragstart: return "dragstart"
        case .drag: return "drag"
        case .dragend: return "dragend"
        case .dragenter: return "dragenter"
        case .dragleave: return "dragleave"
        case .dragover: return "dragover"
        case .drop: return "drop"
        case .fullscreenchange: return "fullscreenchange"
        case .error: return "error"
        case .contextmenu: return "contextmenu"
        case .close: return "close"
        case .cancel: return "cancel"
        }
      }

      public init?(rawValue: String) {
        if stringEquals(rawValue, "click") {
          self = .click
        } else if stringEquals(rawValue, "change") {
          self = .change
        } else if stringEquals(rawValue, "input") {
          self = .input
        } else if stringEquals(rawValue, "submit") {
          self = .submit
        } else if stringEquals(rawValue, "focus") {
          self = .focus
        } else if stringEquals(rawValue, "blur") {
          self = .blur
        } else if stringEquals(rawValue, "focusin") {
          self = .focusin
        } else if stringEquals(rawValue, "focusout") {
          self = .focusout
        } else if stringEquals(rawValue, "keydown") {
          self = .keydown
        } else if stringEquals(rawValue, "keyup") {
          self = .keyup
        } else if stringEquals(rawValue, "keypress") {
          self = .keypress
        } else if stringEquals(rawValue, "mousedown") {
          self = .mousedown
        } else if stringEquals(rawValue, "mouseup") {
          self = .mouseup
        } else if stringEquals(rawValue, "mouseover") {
          self = .mouseover
        } else if stringEquals(rawValue, "mouseout") {
          self = .mouseout
        } else if stringEquals(rawValue, "mouseenter") {
          self = .mouseenter
        } else if stringEquals(rawValue, "mouseleave") {
          self = .mouseleave
        } else if stringEquals(rawValue, "mousemove") {
          self = .mousemove
        } else if stringEquals(rawValue, "scroll") {
          self = .scroll
        } else if stringEquals(rawValue, "resize") {
          self = .resize
        } else if stringEquals(rawValue, "load") {
          self = .load
        } else if stringEquals(rawValue, "unload") {
          self = .unload
        } else if stringEquals(rawValue, "transitionend") {
          self = .transitionend
        } else if stringEquals(rawValue, "pointerdown") {
          self = .pointerdown
        } else if stringEquals(rawValue, "pointerup") {
          self = .pointerup
        } else if stringEquals(rawValue, "pointermove") {
          self = .pointermove
        } else if stringEquals(rawValue, "pointercancel") {
          self = .pointercancel
        } else if stringEquals(rawValue, "transitioncancel") {
          self = .transitioncancel
        } else if stringEquals(rawValue, "transitionrun") {
          self = .transitionrun
        } else if stringEquals(rawValue, "transitionstart") {
          self = .transitionstart
        } else if stringEquals(rawValue, "toggle") {
          self = .toggle
        } else if stringEquals(rawValue, "touchstart") {
          self = .touchstart
        } else if stringEquals(rawValue, "touchend") {
          self = .touchend
        } else if stringEquals(rawValue, "touchmove") {
          self = .touchmove
        } else if stringEquals(rawValue, "touchcancel") {
          self = .touchcancel
        } else if stringEquals(rawValue, "dragstart") {
          self = .dragstart
        } else if stringEquals(rawValue, "drag") {
          self = .drag
        } else if stringEquals(rawValue, "dragend") {
          self = .dragend
        } else if stringEquals(rawValue, "dragenter") {
          self = .dragenter
        } else if stringEquals(rawValue, "dragleave") {
          self = .dragleave
        } else if stringEquals(rawValue, "dragover") {
          self = .dragover
        } else if stringEquals(rawValue, "drop") {
          self = .drop
        } else if stringEquals(rawValue, "dblclick") {
          self = .dblclick
        } else if stringEquals(rawValue, "fullscreenchange") {
          self = .fullscreenchange
        } else if stringEquals(rawValue, "error") {
          self = .error
        } else if stringEquals(rawValue, "contextmenu") {
          self = .contextmenu
        } else if stringEquals(rawValue, "close") {
          self = .close
        } else if stringEquals(rawValue, "cancel") {
          self = .cancel
        } else if stringEquals(rawValue, "wheel") {
          self = .wheel
        } else {
          return nil
        }
      }

      public var staticString: StaticString {
        switch self {
        case .click: return "click"
        case .change: return "change"
        case .input: return "input"
        case .submit: return "submit"
        case .focus: return "focus"
        case .blur: return "blur"
        case .focusin: return "focusin"
        case .focusout: return "focusout"
        case .keydown: return "keydown"
        case .keyup: return "keyup"
        case .keypress: return "keypress"
        case .mousedown: return "mousedown"
        case .mouseup: return "mouseup"
        case .mouseover: return "mouseover"
        case .mouseout: return "mouseout"
        case .mouseenter: return "mouseenter"
        case .mouseleave: return "mouseleave"
        case .mousemove: return "mousemove"
        case .scroll: return "scroll"
        case .resize: return "resize"
        case .load: return "load"
        case .unload: return "unload"
        case .wheel: return "wheel"
        case .transitionend: return "transitionend"
        case .pointerdown: return "pointerdown"
        case .pointerup: return "pointerup"
        case .pointermove: return "pointermove"
        case .pointercancel: return "pointercancel"
        case .transitioncancel: return "transitioncancel"
        case .transitionrun: return "transitionrun"
        case .transitionstart: return "transitionstart"
        case .toggle: return "toggle"
        case .touchstart: return "touchstart"
        case .touchend: return "touchend"
        case .touchmove: return "touchmove"
        case .touchcancel: return "touchcancel"
        case .dblclick: return "dblclick"
        case .dragstart: return "dragstart"
        case .drag: return "drag"
        case .dragend: return "dragend"
        case .dragenter: return "dragenter"
        case .dragleave: return "dragleave"
        case .dragover: return "dragover"
        case .drop: return "drop"
        case .fullscreenchange: return "fullscreenchange"
        case .error: return "error"
        case .contextmenu: return "contextmenu"
        case .close: return "close"
        case .cancel: return "cancel"
        }
      }
    }

    // Static members for shorthand access
    public static let click: StaticString = "click"
    public static let change: StaticString = "change"
    public static let input: StaticString = "input"
    public static let submit: StaticString = "submit"
    public static let focus: StaticString = "focus"
    public static let blur: StaticString = "blur"
    public static let focusin: StaticString = "focusin"
    public static let focusout: StaticString = "focusout"
    public static let keydown: StaticString = "keydown"
    public static let keyup: StaticString = "keyup"
    public static let keypress: StaticString = "keypress"
    public static let mousedown: StaticString = "mousedown"
    public static let mouseup: StaticString = "mouseup"
    public static let mouseover: StaticString = "mouseover"
    public static let mouseout: StaticString = "mouseout"
    public static let mouseenter: StaticString = "mouseenter"
    public static let mouseleave: StaticString = "mouseleave"
    public static let mousemove: StaticString = "mousemove"
    public static let scroll: StaticString = "scroll"
    public static let resize: StaticString = "resize"
    public static let load: StaticString = "load"
    public static let unload: StaticString = "unload"
    public static let transitionend: StaticString = "transitionend"
    public static let pointerdown: StaticString = "pointerdown"
    public static let pointerup: StaticString = "pointerup"
    public static let pointermove: StaticString = "pointermove"
    public static let pointercancel: StaticString = "pointercancel"
    public static let transitioncancel: StaticString = "transitioncancel"
    public static let transitionrun: StaticString = "transitionrun"
    public static let transitionstart: StaticString = "transitionstart"
    public static let toggle: StaticString = "toggle"
    public static let touchstart: StaticString = "touchstart"
    public static let touchend: StaticString = "touchend"
    public static let touchmove: StaticString = "touchmove"
    public static let touchcancel: StaticString = "touchcancel"
    public static let dblclick: StaticString = "dblclick"
    public static let dragstart: StaticString = "dragstart"
    public static let drag: StaticString = "drag"
    public static let dragend: StaticString = "dragend"
    public static let dragenter: StaticString = "dragenter"
    public static let dragleave: StaticString = "dragleave"
    public static let dragover: StaticString = "dragover"
    public static let drop: StaticString = "drop"
    public static let fullscreenchange: StaticString = "fullscreenchange"
    public static let error: StaticString = "error"
    public static let close: StaticString = "close"
    public static let cancel: StaticString = "cancel"

    // Event instance properties
    private let isBridged: Bool
    private let parsedDetail: String?
    private let snapshottedDetail: String?
    public let targetID: Int32
    public let payload: CallbackString

    /// Returns the event's string detail, distinguishing an absent detail
    /// (`nil`, e.g. on an ordinary browser `Event` or `InputEvent`) from an
    /// explicitly empty `CustomEvent(detail: "")` (`Optional("")`). Bridged
    /// events never fall back to their numeric dispatch handle.
    public var optionalDetail: String? {
      if isBridged {
        if let bridgeDetail = payload.optionalDetail {
          return bridgeDetail
        }
        return snapshottedDetail
      }
      return parsedDetail
    }

    /// Returns the event detail. For CustomEvents dispatched via the JS bridge,
    /// this reads `.detail` from the live JS event (or its dispatch-time
    /// snapshot if the `Event` outlives dispatch), returning `""` when the
    /// event has no string detail and never exposing the numeric dispatch handle.
    public var detail: String {
      optionalDetail ?? ""
    }

    public init(detail: String = "", targetID: Int32 = -1) {
      self.isBridged = false
      self.parsedDetail = detail
      self.snapshottedDetail = nil
      self.targetID = targetID
      self.payload = .empty
    }

    /// Constructs an `Event` from a JS bridge dispatch handle, snapshotting
    /// any live `CustomEvent.detail` immediately at dispatch time. Never
    /// interprets the numeric registration handle as `targetID` or `detail`.
    public init(bridgedPayload: CallbackString) {
      self.isBridged = true
      self.payload = bridgedPayload
      self.snapshottedDetail = bridgedPayload.optionalDetail
      self.parsedDetail = nil
      self.targetID = -1
    }

    internal init(bridgedPayload: CallbackString, snapshottedDetail: String?) {
      self.isBridged = true
      self.payload = bridgedPayload
      self.snapshottedDetail = snapshottedDetail
      self.parsedDetail = nil
      self.targetID = -1
    }

    /// Constructs an `Event` from a synthetic `"targetID:detail"` test payload.
    public init(syntheticPayload: CallbackString) {
      self.isBridged = false
      self.payload = syntheticPayload
      self.snapshottedDetail = nil
      let stringValue = syntheticPayload.toString()
      if let colonIndex = stringIndexOfChar(stringValue, 58), colonIndex > 0 {  // 58 is ':'
        let idStr = stringSubstring(stringValue, from: 0, to: colonIndex)
        self.targetID = Int32(parseInt(idStr) ?? -1)
        self.parsedDetail = stringSubstring(stringValue, from: colonIndex + 1)
      } else {
        self.targetID = -1
        self.parsedDetail = stringValue
      }
    }

    public func preventDefault() {
      guard isBridged, !payload.isEmpty else { return }
      payload.withUTF8CString { ptr, len in
        event_preventDefault(ptr, len)
      }
    }

    public func stopPropagation() {
      guard isBridged, !payload.isEmpty else { return }
      payload.withUTF8CString { ptr, len in
        event_stopPropagation(ptr, len)
      }
    }

    /// `Event.isTrusted`: true for an event the browser raised from the
    /// reader's action, false for one the page dispatched itself.
    public var isTrusted: Bool {
      guard isBridged, !payload.isEmpty else { return false }
      return payload.withUTF8CString { ptr, len in
        event_isTrusted(ptr, len) != 0
      }
    }

    /// `Event.defaultPrevented`: true if any listener called `preventDefault()`.
    public var defaultPrevented: Bool {
      guard isBridged, !payload.isEmpty else { return false }
      return payload.withUTF8CString { ptr, len in
        event_defaultPrevented(ptr, len) != 0
      }
    }

    /// `PageTransitionEvent.persisted`: true for a `pageshow` that restored
    /// the page from the back-forward cache, false for its first load (and
    /// for any event that is not a page transition).
    public var persisted: Bool {
      guard isBridged, !payload.isEmpty else { return false }
      return payload.withUTF8CString { ptr, len in
        event_persisted(ptr, len) != 0
      }
    }

    public var key: String {
      guard isBridged, !payload.isEmpty else { return "" }
      return payload.withUTF8CString { ptr, count in
        EventBridgeStringReader.readUTF8Key { buffer, capacity in
          event_getKey(ptr, count, buffer, capacity)
        }
      }
    }

    /// `PointerEvent.pointerType`: "mouse", "pen" or "touch"; "" for any
    /// other event.
    public var pointerType: String {
      guard isBridged, !payload.isEmpty else { return "" }
      return payload.withUTF8CString { ptr, count in
        EventBridgeStringReader.readPointerType { buffer, capacity in
          event_pointerType(ptr, count, buffer, capacity)
        }
      }
    }

    /// `PointerEvent.pointerId`: the pointer that fired it, for
    /// `Element.setPointerCapture`; -1 for any other event.
    public var pointerId: Int {
      guard isBridged, !payload.isEmpty else { return -1 }
      return Int(payload.withUTF8CString { ptr, len in
        event_pointerId(ptr, len)
      })
    }

    /// `TransitionEvent.propertyName`: the CSS property whose transition
    /// ran, ended or was cancelled ("transform"); "" for any other event.
    public var propertyName: String {
      guard isBridged, !payload.isEmpty else { return "" }
      return payload.withUTF8CString { ptr, count in
        EventBridgeStringReader.readPropertyName { buffer, capacity in
          event_propertyName(ptr, count, buffer, capacity)
        }
      }
    }

    /// Returns the event target when it is a DOM `Element`, honoring synthetic
    /// `targetID` values when no live bridged DOM element target exists.
    public var target: DOM.Element? {
      ensureElementFactoryRegistered()
      if isBridged, !payload.isEmpty {
        let id = payload.withUTF8CString { ptr, len in
          event_target(ptr, len)
        }
        if id >= 0 {
          return ElementFactory.create(id: id)
        }
      }
      return targetID >= 0 ? ElementFactory.create(id: targetID) : nil
    }

    public var relatedTarget: DOM.Element? {
      guard isBridged else { return nil }
      ensureElementFactoryRegistered()
      return payload.relatedTarget
    }

    public var clientX: Double {
      guard isBridged, !payload.isEmpty else { return 0 }
      return payload.withUTF8CString { ptr, len in
        event_clientX(ptr, len)
      }
    }

    public var clientY: Double {
      guard isBridged, !payload.isEmpty else { return 0 }
      return payload.withUTF8CString { ptr, len in
        event_clientY(ptr, len)
      }
    }

    public var touchCount: Int {
      guard isBridged, !payload.isEmpty else { return 0 }
      return Int(payload.withUTF8CString { ptr, len in
        event_touchCount(ptr, len)
      })
    }

    public func touchClientX(_ index: Int) -> Double {
      guard isBridged, !payload.isEmpty else { return 0 }
      return payload.withUTF8CString { ptr, len in
        event_touchClientX(ptr, len, Int32(index))
      }
    }

    public func touchClientY(_ index: Int) -> Double {
      guard isBridged, !payload.isEmpty else { return 0 }
      return payload.withUTF8CString { ptr, len in
        event_touchClientY(ptr, len, Int32(index))
      }
    }

    public var deltaY: Double {
      guard isBridged, !payload.isEmpty else { return 0 }
      return payload.withUTF8CString { ptr, len in
        event_deltaY(ptr, len)
      }
    }

    public var deltaX: Double {
      guard isBridged, !payload.isEmpty else { return 0 }
      return payload.withUTF8CString { ptr, len in
        event_deltaX(ptr, len)
      }
    }

    /// `WheelEvent.deltaMode`: `0` = pixels (`DOM_DELTA_PIXEL`), `1` = lines
    /// (`DOM_DELTA_LINE`), `2` = pages (`DOM_DELTA_PAGE`); `0` for any other
    /// event.
    public var deltaMode: Int {
      guard isBridged, !payload.isEmpty else { return 0 }
      return Int(payload.withUTF8CString { ptr, len in
        event_deltaMode(ptr, len)
      })
    }

    /// WebKit's `GestureEvent.scale` (`gesturestart`, `gesturechange`,
    /// `gestureend`): a trackpad pinch's scale since it began, 1 at its
    /// start. Not a standard: Safari sends a pinch as these, not as the
    /// ctrl+wheel the other browsers send, so a pane that zooms on a pinch
    /// listens for both. 1 for any other event.
    public var webKitGestureScale: Double {
      guard isBridged, !payload.isEmpty else { return 1 }
      return payload.withUTF8CString { ptr, len in
        event_webKitGestureScale(ptr, len)
      }
    }

    public var button: Int {
      guard isBridged, !payload.isEmpty else { return 0 }
      return Int(payload.withUTF8CString { ptr, len in
        event_button(ptr, len)
      })
    }

    /// `UIEvent.detail` as a number: a click's count on a mouse event (1, 2
    /// for a double-click, 3 for a triple); 0 for any other event. (`detail`
    /// is a custom event's string.)
    public var clickCount: Int {
      guard isBridged, !payload.isEmpty else { return 0 }
      return Int(payload.withUTF8CString { ptr, len in
        event_clickCount(ptr, len)
      })
    }

    /// The modifier keys held when a keyboard or pointer event fired.
    public var shiftKey: Bool {
      guard isBridged, !payload.isEmpty else { return false }
      return payload.withUTF8CString { ptr, len in
        event_modifierKey(ptr, len, 0) != 0
      }
    }

    public var ctrlKey: Bool {
      guard isBridged, !payload.isEmpty else { return false }
      return payload.withUTF8CString { ptr, len in
        event_modifierKey(ptr, len, 1) != 0
      }
    }

    public var altKey: Bool {
      guard isBridged, !payload.isEmpty else { return false }
      return payload.withUTF8CString { ptr, len in
        event_modifierKey(ptr, len, 2) != 0
      }
    }

    public var metaKey: Bool {
      guard isBridged, !payload.isEmpty else { return false }
      return payload.withUTF8CString { ptr, len in
        event_modifierKey(ptr, len, 3) != 0
      }
    }

    /// A drag event's data store.
    public var dataTransfer: DataTransfer {
      DataTransfer(isBridged ? payload : .empty)
    }
  }

  // MARK: - Event Externs

  @_extern(wasm, module: "env", name: "event_key")
  func event_key(
    _ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32, _ buffer: UnsafeMutablePointer<CChar>,
    _ bufferLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "event_pointerId")
  func event_pointerId(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "event_pointerType")
  func event_pointerType(
    _ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32, _ buffer: UnsafeMutablePointer<UInt8>,
    _ bufferLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "event_propertyName")
  func event_propertyName(
    _ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32, _ buffer: UnsafeMutablePointer<UInt8>,
    _ bufferLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "event_getKey")
  func event_getKey(
    _ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32, _ buffer: UnsafeMutablePointer<UInt8>,
    _ bufferLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "event_preventDefault")
  func event_preventDefault(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32)

  @_extern(wasm, module: "env", name: "event_isTrusted")
  func event_isTrusted(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32
  @_extern(wasm, module: "env", name: "event_defaultPrevented")
  func event_defaultPrevented(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32
  @_extern(wasm, module: "env", name: "event_persisted")
  func event_persisted(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "event_stopPropagation")
  func event_stopPropagation(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32)

  @_extern(wasm, module: "env", name: "event_target")
  func event_target(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "event_relatedTarget")
  func event_relatedTarget(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "event_detail")
  func event_detail(
    _ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32, _ buffer: UnsafeMutablePointer<CChar>,
    _ bufferLen: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "event_clientX")
  func event_clientX(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Double

  @_extern(wasm, module: "env", name: "event_clientY")
  func event_clientY(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Double

  @_extern(wasm, module: "env", name: "event_touchCount")
  func event_touchCount(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "event_touchClientX")
  func event_touchClientX(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32, _ index: Int32)
    -> Double

  @_extern(wasm, module: "env", name: "event_touchClientY")
  func event_touchClientY(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32, _ index: Int32)
    -> Double

  @_extern(wasm, module: "env", name: "event_button")
  func event_button(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32

  @_extern(wasm, module: "env", name: "event_clickCount")
  func event_clickCount(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32

  /// 0 shift, 1 ctrl, 2 alt, 3 meta.
  @_extern(wasm, module: "env", name: "event_modifierKey")
  func event_modifierKey(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32, _ key: Int32) -> Int32

  @_extern(wasm, module: "env", name: "event_webKitGestureScale")
  func event_webKitGestureScale(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Double

  @_extern(wasm, module: "env", name: "event_deltaY")
  func event_deltaY(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Double

  @_extern(wasm, module: "env", name: "event_deltaX")
  func event_deltaX(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Double

  @_extern(wasm, module: "env", name: "event_deltaMode")
  func event_deltaMode(_ eventPtr: UnsafePointer<CChar>, _ eventLen: Int32) -> Int32
#endif
