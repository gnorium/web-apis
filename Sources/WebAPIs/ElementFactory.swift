import WebTypes

internal enum ElementFactoryTagReader {
  static let initialTagBufferCapacity = 64

  static func readTagName(
    initialCapacity: Int = initialTagBufferCapacity,
    read: (UnsafeMutablePointer<UInt8>, Int32) -> Int32
  ) -> String {
    ThreeJSBridgeValidation.readGrowableUTF8String(
      initialCapacity: initialCapacity, read: read)
  }
}

#if CLIENT
  import EmbeddedSwiftUtilities
  import HTMLBuilder
  import DOMBuilder

  internal struct ElementFactory {
    /// Creates the appropriate DOM.Element subclass based on the DOM tag name
    internal static func create(id: Int32) -> DOM.Element {
      guard id >= 0 else {
        return HTML.HTMLElement(id: -1)
      }
      let tagName = ElementFactoryTagReader.readTagName { buffer, capacity in
        element_getTagName(id, buffer, capacity)
      }
      if !stringIsEmpty(tagName) {
        if stringEquals(tagName, "INPUT") {
          return HTML.HTMLInputElement(id: id)
        } else if stringEquals(tagName, "TEXTAREA") {
          return HTML.HTMLTextAreaElement(id: id)
        } else if stringEquals(tagName, "SELECT") {
          return HTML.HTMLSelectElement(id: id)
        } else if stringEquals(tagName, "BUTTON") {
          return HTML.HTMLButtonElement(id: id)
        } else if stringEquals(tagName, "OPTION") {
          return HTML.HTMLOptionElement(id: id)
        } else if stringEquals(tagName, "FORM") {
          return HTML.HTMLFormElement(id: id)
        } else if stringEquals(tagName, "DIALOG") {
          return HTML.HTMLDialogElement(id: id)
        } else {
          return HTML.HTMLElement(id: id)
        }
      }

      // Fallback if tag name query fails
      return HTML.HTMLElement(id: id)
    }
  }
#endif
