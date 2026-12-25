#if CLIENT
  import DOMBuilder
  import WebTypes

  public struct TouchEvent: Sendable {
    public let event: CallbackString

    public init(_ event: CallbackString) {
      self.event = event
    }

    public init(_ event: Event) {
      self.event = event.payload
    }

    public var target: DOM.Element? {
      event.target
    }

    // Coordinates of the first touch point (touches[0] / changedTouches[0]).
    // The JS bridge already resolves these from the touch list—see loader.js event_clientX.
    public var clientX: Double {
      event.clientX
    }

    public var clientY: Double {
      event.clientY
    }

    /// Active touch points on the target (`touches.length`).
    public var touchCount: Int {
      guard !event.isEmpty else { return 0 }
      return Int(event.withUTF8CString { ptr, len in
        event_touchCount(ptr, len)
      })
    }

    public func touchClientX(_ index: Int) -> Double {
      guard !event.isEmpty else { return 0 }
      return event.withUTF8CString { ptr, len in
        event_touchClientX(ptr, len, Int32(index))
      }
    }

    public func touchClientY(_ index: Int) -> Double {
      guard !event.isEmpty else { return 0 }
      return event.withUTF8CString { ptr, len in
        event_touchClientY(ptr, len, Int32(index))
      }
    }

    public func preventDefault() {
      event.preventDefault()
    }

    public func stopPropagation() {
      event.stopPropagation()
    }
  }
#endif
