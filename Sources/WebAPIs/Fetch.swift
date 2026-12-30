import EmbeddedSwiftUtilities
import WebTypes

/// Response wrapper for `window.fetch(_:method:body:_:)`, carrying raw
/// response text (without JS JSON re-parsing/re-serialization) and HTTP status.
public struct FetchResponse: Sendable {
  public let status: Int
  public let jsonString: String

  public var ok: Bool { status >= 200 && status < 300 }

  public init(jsonString: String, status: Int = 200) {
    self.status = status
    self.jsonString = jsonString
  }

  public func text() -> String {
    jsonString
  }
}

/// Wire parser for the `"<status>\t<redirected>\t<contentType>\n<body>"` payload
/// returned by `window_fetchRequest`. Preserves exact raw UTF-8 response bytes
/// (including 64-bit JSON integers, empty 204 bodies, and non-JSON text).
internal enum FetchWireFormat {
  static func parse(
    _ payload: CallbackString
  ) -> (status: Int, redirected: Bool, contentType: String?, text: String) {
    let bytes = payload.utf8Bytes
    var headerEnd = bytes.startIndex
    while headerEnd < bytes.endIndex && bytes[headerEnd] != 10 {  // '\n'
      headerEnd += 1
    }

    var firstTab = bytes.startIndex
    while firstTab < headerEnd && bytes[firstTab] != 9 {  // '\t'
      firstTab += 1
    }
    var status = 0
    var statusIndex = bytes.startIndex
    while statusIndex < firstTab {
      let byte = bytes[statusIndex]
      if byte >= 48 && byte <= 57 {
        status = status * 10 + Int(byte - 48)
      }
      statusIndex += 1
    }

    var redirected = false
    var contentType: String? = nil
    if firstTab < headerEnd {
      let redirectedStart = firstTab + 1
      var secondTab = redirectedStart
      while secondTab < headerEnd && bytes[secondTab] != 9 {  // '\t'
        secondTab += 1
      }
      if secondTab == redirectedStart + 1 && bytes[redirectedStart] == 49 {  // '1'
        redirected = true
      }
      if secondTab < headerEnd {
        let ctStart = secondTab + 1
        if ctStart < headerEnd {
          contentType = String(decoding: bytes[ctStart..<headerEnd], as: UTF8.self)
        }
      }
    }

    let bodyStart = headerEnd < bytes.endIndex ? headerEnd + 1 : bytes.endIndex
    let bodyText =
      bodyStart < bytes.endIndex
      ? String(decoding: bytes[bodyStart..<bytes.endIndex], as: UTF8.self)
      : ""
    return (status: status, redirected: redirected, contentType: contentType, text: bodyText)
  }
}

#if CLIENT
  /// The Fetch standard's `RequestInit`, as far as the page uses it: the
  /// method, the headers, and a body of text or a `FormData` (sent as
  /// `multipart/form-data`, its boundary chosen by the browser, so no
  /// Content-Type is given for it). `credentials` is the standard's default,
  /// `same-origin`: a request to another origin carries no cookies.
  public struct RequestInit: Sendable {
    public enum Body: Sendable {
      case text(String)
      case formData(FormData)
    }

    public var method: String
    public var headers: [(String, String)]
    public var body: Body?

    public init(method: String = "GET", headers: [(String, String)] = [], body: Body? = nil) {
      self.method = method
      self.headers = headers
      self.body = body
    }
  }

  /// The Fetch standard's `Response`, read whole: its status (0 when the
  /// request never got one: a network error, or a refusal by CORS), whether
  /// it is `ok` (2xx), whether it followed a redirect (`redirected`), its
  /// `Content-Type` header if any, and its body as text.
  public struct Response: Sendable {
    public let status: Int
    public let text: String
    public let redirected: Bool
    public let contentType: String?

    public init(
      status: Int,
      text: String,
      redirected: Bool = false,
      contentType: String? = nil
    ) {
      self.status = status
      self.text = text
      self.redirected = redirected
      self.contentType = contentType
    }

    public var ok: Bool { status >= 200 && status < 300 }
  }

  extension Window {
    /// `fetch(url, init)`, then `response.text()`: the callback has the
    /// status, redirect flag, Content-Type header, and exact raw response body text.
    public func fetch(_ url: String, _ options: RequestInit, _ callback: @escaping @Sendable (Response) -> Void) {
      let callbackID = CallbackRegistry.registerOnce { result in
        let parsed = FetchWireFormat.parse(result)
        callback(
          Response(
            status: parsed.status,
            text: parsed.text,
            redirected: parsed.redirected,
            contentType: parsed.contentType
          )
        )
      }
      // Headers encoded as a JSON array of [name, value, ...] strings so CR/LF cannot split pairs.
      var headerText: [UInt8] = []
      if !options.headers.isEmpty {
        var encoded: [String] = []
        encoded.reserveCapacity(options.headers.count * 2)
        for (name, value) in options.headers {
          encoded.append(stringJoin(["\"", jsonEscapeString(name), "\""], separator: ""))
          encoded.append(stringJoin(["\"", jsonEscapeString(value), "\""], separator: ""))
        }
        headerText = Array(stringJoin(["[", stringJoin(encoded, separator: ","), "]"], separator: "").utf8)
      }
      var bodyText: [UInt8] = []
      var formDataHandle: Int32 = -1
      switch options.body {
      case .text(let text)?: bodyText = Array(text.utf8)
      case .formData(let formData)?: formDataHandle = formData.handle
      case nil: break
      }
      let hasTextBody: Int32 = {
        if case .text? = options.body { return 1 }
        return 0
      }()
      var urlBuffer = Array(url.utf8)
      var methodBuffer = Array(options.method.utf8)
      withExtendedLifetime(options) {
        urlBuffer.withUnsafeMutableBufferPointer { urlPointer in
          methodBuffer.withUnsafeMutableBufferPointer { methodPointer in
            headerText.withUnsafeMutableBufferPointer { headerPointer in
              bodyText.withUnsafeMutableBufferPointer { bodyPointer in
                window_fetchRequest(
                  urlPointer.baseAddress, Int32(urlPointer.count), methodPointer.baseAddress,
                  Int32(methodPointer.count), headerPointer.baseAddress, Int32(headerPointer.count),
                  hasTextBody, bodyPointer.baseAddress, Int32(bodyPointer.count), formDataHandle, Int32(callbackID))
              }
            }
          }
        }
      }
    }
  }

  @_extern(wasm, module: "env", name: "window_fetchRequest")
  func window_fetchRequest(
    _ url: UnsafeMutablePointer<UInt8>?, _ urlLen: Int32, _ method: UnsafeMutablePointer<UInt8>?, _ methodLen: Int32,
    _ headers: UnsafeMutablePointer<UInt8>?, _ headersLen: Int32, _ hasTextBody: Int32,
    _ body: UnsafeMutablePointer<UInt8>?, _ bodyLen: Int32, _ formDataHandle: Int32, _ callbackID: Int32)
#endif
