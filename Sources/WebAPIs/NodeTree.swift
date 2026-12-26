import DOMBuilder
import WebTypes

extension DOM.Node {
  /// `Node.isSameNode(other)`: whether both Swift wrappers refer to the same
  /// bridge-registered browser DOM node. Separate DOM queries return fresh
  /// Swift wrappers, so compare positive registered IDs rather than Swift
  /// reference identity (`===`).
  public func isSameNode(_ other: DOM.Node) -> Bool {
    self.id == other.id && self.id > 0
  }
}

extension DOM.Element {
  /// `Node.isSameNode(other)` for `DOM.Element`: compares bridge-registered
  /// positive numeric node IDs (`self.id == other.id && self.id > 0`).
  public func isSameNode(_ other: DOM.Element) -> Bool {
    self.id == other.id && self.id > 0
  }
}

#if CLIENT
  extension DOM.TreeWalker {
    /// `firstChild()`: the walker's current node's first child shown, the
    /// walker moved to it; nil where it has none (or on an invalid walker).
    public func firstChild() -> DOM.Node? {
      guard TreeWalkerBridge.isValidHandle(handle) else { return nil }
      return withExtendedLifetime(self) {
        bridgedNode(treeWalker_firstChild(handle))
      }
    }

    /// `nextSibling()`: the current node's next sibling shown, the walker
    /// moved to it; nil after the last (or on an invalid walker).
    public func nextSibling() -> DOM.Node? {
      guard TreeWalkerBridge.isValidHandle(handle) else { return nil }
      return withExtendedLifetime(self) {
        bridgedNode(treeWalker_nextSibling(handle))
      }
    }
  }

  extension DOM.Node {
    /// `Node.nodeName`: an element's tag name (uppercase for HTML), "#text"
    /// for a text node, "#comment" for a comment.
    public var nodeName: String {
      guard id >= 0 else { return "" }
      var capacity = 64
      while true {
        var buffer = [UInt8](repeating: 0, count: capacity + 1)
        let length = node_nodeName(id, &buffer, Int32(capacity + 1))
        if length >= 0 { return String(decoding: buffer[0..<Int(length)], as: UTF8.self) }
        let needed = Int(-length) + 16
        if needed <= capacity { return "" }
        capacity = needed
      }
    }

    /// `Node.isEqualNode(other)`: whether both are of one kind, with the
    /// same name, attributes and data, and children equal in order.
    public func isEqualNode(_ other: DOM.Node) -> Bool {
      guard id >= 0, other.id >= 0 else { return false }
      return node_isEqualNode(id, other.id) != 0
    }

    /// `ChildNode.replaceWith(node)`: this node replaced in its parent by
    /// `node` (moved, where it stood elsewhere).
    public func replaceWith(_ node: DOM.Node) {
      guard id >= 0, node.id >= 0 else { return }
      node_replaceWith(id, node.id)
    }

    /// `Node.isConnected`: whether it stands in the document.
    public var isConnected: Bool {
      guard id >= 0 else { return false }
      return node_isConnected(id) != 0
    }

    /// The node's first child of any DOM kind (element, text, comment, etc.),
    /// distinct from `DOM.Element.firstChild: DOM.Element?`. Returns `nil` for
    /// unbridged, released, or childless nodes.
    public var firstChildNode: DOM.Node? {
      guard id >= 0 else { return nil }
      return bridgedNode(node_firstChildNode(id))
    }

    /// The node's children in order, its text nodes and comments among them
    /// (`childNodes`, read with a `TreeWalker`'s `firstChild()` and
    /// `nextSibling()`). Returns `[]` for unbridged or released handles
    /// instead of falling back to `document`.
    public var childNodes: [DOM.Node] {
      guard id >= 0 else { return [] }
      let walker = document.createTreeWalker(self)
      guard walker.isValid else { return [] }
      var children: [DOM.Node] = []
      var child = walker.firstChild()
      while let node = child {
        children.append(node)
        child = walker.nextSibling()
      }
      return children
    }

    /// Explicitly disposes the bridge handle, listeners, and observers of a
    /// detached node subtree (including nodes detached via `removeChild` or
    /// never inserted after `createElement`/`cloneNode`). Connected nodes keep
    /// their handles untouched.
    public func forgetIfDetached() {
      guard id >= 0 else { return }
      node_forgetIfDetached(id)
    }
  }

  extension DOM.Element {
    /// `Element.getAttributeNames()`: its attributes' qualified names, in
    /// order.
    public func getAttributeNames() -> [String] {
      var capacity = 256
      while true {
        var buffer = [UInt8](repeating: 0, count: capacity + 1)
        let length = element_getAttributeNames(id, &buffer, Int32(capacity + 1))
        if length >= 0 {
          // The bridge separates names with a space: no attribute name holds one.
          var names: [String] = []
          var start = 0
          for index in 0...Int(length) where index == Int(length) || buffer[index] == 0x20 {
            if index > start { names.append(String(decoding: buffer[start..<index], as: UTF8.self)) }
            start = index + 1
          }
          return names
        }
        let needed = Int(-length) + 16
        if needed <= capacity { return [] }
        capacity = needed
      }
    }
  }

  @_extern(wasm, module: "env", name: "treeWalker_firstChild")
  func treeWalker_firstChild(_ handle: Int32) -> Int32

  @_extern(wasm, module: "env", name: "treeWalker_nextSibling")
  func treeWalker_nextSibling(_ handle: Int32) -> Int32

  @_extern(wasm, module: "env", name: "node_firstChildNode")
  func node_firstChildNode(_ nodeID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "node_nodeName")
  func node_nodeName(_ nodeID: Int32, _ buffer: UnsafeMutablePointer<UInt8>, _ capacity: Int32) -> Int32

  @_extern(wasm, module: "env", name: "node_isEqualNode")
  func node_isEqualNode(_ nodeID: Int32, _ otherID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "node_replaceWith")
  func node_replaceWith(_ nodeID: Int32, _ replacementID: Int32)

  @_extern(wasm, module: "env", name: "node_isConnected")
  func node_isConnected(_ nodeID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "node_forgetIfDetached")
  func node_forgetIfDetached(_ nodeID: Int32)

  @_extern(wasm, module: "env", name: "element_getAttributeNames")
  func element_getAttributeNames(_ elementID: Int32, _ buffer: UnsafeMutablePointer<UInt8>, _ capacity: Int32) -> Int32
#endif
