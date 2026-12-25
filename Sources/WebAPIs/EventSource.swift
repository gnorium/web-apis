#if CLIENT
  import EmbeddedSwiftUtilities

  /// Application-specific Server-Sent Events stream wrapper over the browser's
  /// `EventSource` API for Gnorium's named event protocol (`start`, `chunk`,
  /// `lemma-error`, `done`, `error`).
  ///
  /// The JS bridge batches `chunk` frames on animation frames (falling back to
  /// timers in background tabs) in strict global FIFO arrival order, preserves
  /// all incoming metadata fields (including `image` and `lemma` together), and
  /// bounds queued frames/bytes by flushing the oldest frames synchronously when
  /// the queue reaches its cap so authoritative stream data is never dropped.
  public final class EventSource: @unchecked Sendable {
    private final class CallbackHandles: @unchecked Sendable {
      var ids: [Int32] = []
      var released = false

      func releaseAll() {
        guard !released else { return }
        released = true
        for id in ids {
          CallbackRegistry.unregister(id)
        }
        ids.removeAll()
      }
    }

    private let sseID: Int32
    private let handles: CallbackHandles
    private var isClosed = false

    /// Create an EventSource connection to the given URL.
    /// - Parameters:
    ///   - url: The SSE endpoint URL
    ///   - onStart: Called when the 'start' event is received
    ///   - onChunk: Called when a 'chunk' event is received (in global FIFO order)
    ///   - onDone: Called when the 'done' event is received after queued chunks drain
    ///   - onError: Called when a connection error occurs
    public init(
      url: String,
      onStart: @escaping @Sendable (String) -> Void,
      onChunk: @escaping @Sendable (String) -> Void,
      onDone: @escaping @Sendable (String) -> Void,
      onError: @escaping @Sendable (String) -> Void
    ) {
      let handles = CallbackHandles()
      self.handles = handles

      let startCallbackID = CallbackRegistry.register { data in
        onStart(data.toString())
      }
      let chunkCallbackID = CallbackRegistry.register { data in
        onChunk(data.toString())
      }
      let doneCallbackID = CallbackRegistry.register { data in
        let text = data.toString()
        handles.releaseAll()
        onDone(text)
      }
      let errorCallbackID = CallbackRegistry.register { data in
        let text = data.toString()
        handles.releaseAll()
        onError(text)
      }
      handles.ids = [startCallbackID, chunkCallbackID, doneCallbackID, errorCallbackID]

      var urlBuffer = Array(url.utf8)
      urlBuffer.append(0)

      self.sseID = urlBuffer.withUnsafeBufferPointer { ptr in
        ptr.baseAddress!.withMemoryRebound(to: CChar.self, capacity: urlBuffer.count) { pointer in
          sse_create(
            pointer, Int32(urlBuffer.count - 1),
            Int32(startCallbackID),
            Int32(chunkCallbackID),
            Int32(doneCallbackID),
            Int32(errorCallbackID)
          )
        }
      }
      if self.sseID < 0 {
        self.isClosed = true
        handles.releaseAll()
        _ = window.setTimeout(0) {
          onError("Failed to open event source")
        }
      }
    }

    /// Close the EventSource connection and unregister all Swift callbacks.
    public func close() {
      guard !isClosed else { return }
      isClosed = true
      if sseID >= 0 {
        sse_close(sseID)
      }
      handles.releaseAll()
    }

    deinit {
      close()
    }
  }

  @_extern(wasm, module: "env", name: "sse_create")
  func sse_create(
    _ urlPointer: UnsafePointer<CChar>, _ urlLen: Int32,
    _ startCallbackID: Int32,
    _ chunkCallbackID: Int32,
    _ doneCallbackID: Int32,
    _ errorCallbackID: Int32
  ) -> Int32

  @_extern(wasm, module: "env", name: "sse_close")
  func sse_close(_ sseID: Int32)
#endif
