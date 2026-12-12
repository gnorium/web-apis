#if CLIENT
  public struct Console: Sendable {
    private func emit(
      _ message: LogMessage,
      using call: (UnsafePointer<CChar>, Int32) -> Void
    ) {
      if let staticMsg = message.staticMessage {
        staticMsg.withUTF8Buffer { buffer in
          if let base = buffer.baseAddress {
            base.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
              call(pointer, Int32(buffer.count))
            }
          } else {
            var empty: CChar = 0
            call(&empty, 0)
          }
        }
      } else if let runtimeMsg = message.runtimeMessage {
        var bytes: [UInt8] = Array(runtimeMsg.utf8)
        bytes.append(0)
        let len = Int32(bytes.count - 1)
        bytes.withUnsafeBufferPointer { buffer in
          buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) { pointer in
            call(pointer, len)
          }
        }
      }
    }

    public func log(_ message: LogMessage) {
      emit(message, using: console_log)
    }

    public func warn(_ message: LogMessage) {
      emit(message, using: console_warn)
    }

    public func error(_ message: LogMessage) {
      emit(message, using: console_error)
    }
  }

  public let console = Console()

  @_extern(wasm, module: "env", name: "console_log")
  func console_log(_ messagePointer: UnsafePointer<CChar>, _ messageLen: Int32)

  @_extern(wasm, module: "env", name: "console_warn")
  func console_warn(_ messagePointer: UnsafePointer<CChar>, _ messageLen: Int32)

  @_extern(wasm, module: "env", name: "console_error")
  func console_error(_ messagePointer: UnsafePointer<CChar>, _ messageLen: Int32)
#endif
