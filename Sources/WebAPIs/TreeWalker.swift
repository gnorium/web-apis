/// Handle validation helpers for `DOM.TreeWalker`. Kept outside `#if CLIENT`
/// so they compile for both `wasm32` (Embedded Swift) and host unit tests.
internal enum TreeWalkerBridge {
  static func isValidHandle(_ handle: Int32) -> Bool {
    handle >= 0
  }

  static func canCreateWalker(rootID: Int32) -> Bool {
    rootID >= 0
  }
}

#if CLIENT
  import DOMBuilder
  import WebTypes

  private nonisolated(unsafe) var elementFactoryRegistered = false

  /// Wires `DOM.Node.elementFactory` to `ElementFactory.create(id:)` once so
  /// bridged DOM traversals (`DOM.Node.bridged`, `parentNode`, `parentElement`,
  /// `firstElementChild`, `TreeWalker`, etc.) return concrete HTML element
  /// subclasses.
  @inline(__always)
  internal func ensureElementFactoryRegistered() {
    if !elementFactoryRegistered {
      elementFactoryRegistered = true
      DOM.Node.elementFactory = { ElementFactory.create(id: $0) }
    }
  }

  extension DOM {
    /// The DOM's own `NodeFilter` constants: which kinds of node a
    /// `TreeWalker` shows (`whatToShow`, a bit mask).
    public enum NodeFilter {
      public static let SHOW_ALL: UInt32 = 0xFFFF_FFFF
      public static let SHOW_ELEMENT: UInt32 = 0x1
      public static let SHOW_TEXT: UInt32 = 0x4
      public static let SHOW_COMMENT: UInt32 = 0x80
    }

    /// The DOM's own `TreeWalker`, as `document.createTreeWalker(root,
    /// whatToShow)` makes it: the nodes under `root` of the kinds shown, in
    /// document order. A text node comes back as a `DOM.Text`, an element as
    /// the element it is, comments as `DOM.Comment`, and so on. When created
    /// from an unresolved or released node handle, produces an invalid empty
    /// walker (`isValid == false`) rather than falling back to `document`.
    public final class TreeWalker: @unchecked Sendable {
      let handle: Int32

      /// Whether this walker is backed by a live browser `TreeWalker` handle.
      public var isValid: Bool { TreeWalkerBridge.isValidHandle(handle) }

      init(root: DOM.Node, whatToShow: UInt32) {
        ensureElementFactoryRegistered()
        guard TreeWalkerBridge.canCreateWalker(rootID: root.id) else {
          handle = -1
          return
        }
        handle = document_createTreeWalker(root.id, whatToShow)
      }

      init(documentWhatToShow whatToShow: UInt32) {
        ensureElementFactoryRegistered()
        handle = document_createDocumentTreeWalker(whatToShow)
      }

      deinit {
        if TreeWalkerBridge.isValidHandle(handle) {
          domObject_release(handle)
        }
      }

      /// `nextNode()`: the next node shown, nil after the last (or on an invalid walker).
      public func nextNode() -> DOM.Node? {
        guard TreeWalkerBridge.isValidHandle(handle) else { return nil }
        return withExtendedLifetime(self) {
          bridgedNode(treeWalker_nextNode(handle))
        }
      }

      /// `currentNode`: where the walker stands (the root before the first
      /// `nextNode()`), or nil on an invalid walker. Set, the walk goes on
      /// from there: `nextNode()` answers the node after it.
      public var currentNode: DOM.Node? {
        get {
          guard TreeWalkerBridge.isValidHandle(handle) else { return nil }
          return withExtendedLifetime(self) {
            bridgedNode(treeWalker_currentNode(handle))
          }
        }
        set {
          guard TreeWalkerBridge.isValidHandle(handle), let node = newValue, node.id >= 0 else { return }
          withExtendedLifetime(self) {
            treeWalker_setCurrentNode(handle, node.id)
          }
        }
      }
    }
  }

  /// A node the bridge handed back by id (-1: none), constructed via
  /// `DOM.Node.bridged(id:)` with `ElementFactory` wired so elements, text
  /// nodes, comments, documents, fragments, and other node kinds keep their
  /// exact DOM types.
  func bridgedNode(_ id: Int32) -> DOM.Node? {
    ensureElementFactoryRegistered()
    return DOM.Node.bridged(id: id)
  }

  extension DOM.Text {
    /// `CharacterData.data`: the text node's text, whole.
    public var data: String {
      guard id >= 0 else { return "" }
      var capacity = 1024
      while true {
        var buffer = [UInt8](repeating: 0, count: capacity + 1)
        let length = element_getTextContent(id, &buffer, Int32(capacity))
        if length >= 0 { return String(decoding: buffer[0..<Int(length)], as: UTF8.self) }
        // Too small: the bridge answers -(bytes + 1); ask again with room for
        // its terminator.
        let needed = Int(-length) - 1 + 16
        if needed <= capacity { return "" }
        capacity = needed
      }
    }
  }

  extension Document {
    /// `document.createTreeWalker(root, whatToShow)`, with no filter.
    /// Returns an invalid empty walker when `root` is unresolved or released,
    /// never falling back to `document`.
    public func createTreeWalker(_ root: DOM.Node, _ whatToShow: UInt32 = DOM.NodeFilter.SHOW_ALL)
      -> DOM.TreeWalker
    {
      DOM.TreeWalker(root: root, whatToShow: whatToShow)
    }

    /// `document.createTreeWalker(document, whatToShow)`: explicitly rooted at
    /// the document itself.
    public func createDocumentTreeWalker(_ whatToShow: UInt32 = DOM.NodeFilter.SHOW_ALL)
      -> DOM.TreeWalker
    {
      DOM.TreeWalker(documentWhatToShow: whatToShow)
    }
  }

  @_extern(wasm, module: "env", name: "document_createTreeWalker")
  func document_createTreeWalker(_ rootID: Int32, _ whatToShow: UInt32) -> Int32

  @_extern(wasm, module: "env", name: "document_createDocumentTreeWalker")
  func document_createDocumentTreeWalker(_ whatToShow: UInt32) -> Int32

  @_extern(wasm, module: "env", name: "treeWalker_nextNode")
  func treeWalker_nextNode(_ handle: Int32) -> Int32

  @_extern(wasm, module: "env", name: "treeWalker_currentNode")
  func treeWalker_currentNode(_ handle: Int32) -> Int32

  @_extern(wasm, module: "env", name: "treeWalker_setCurrentNode")
  func treeWalker_setCurrentNode(_ handle: Int32, _ nodeID: Int32)
#endif
