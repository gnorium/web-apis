#if CLIENT
  import DOMBuilder
  import HTMLBuilder
  import WebTypes

  /// `HTMLDialogElement`'s own methods.
  extension HTML.HTMLDialogElement {
    /// `showModal()`: opens it as a modal, in the top layer—over everything
    /// on the page whatever its z-index or the stacking context it stands
    /// in—with its `::backdrop` under it and the rest of the page inert (no
    /// focus, click or selection). Guarded against browser exceptions; returns
    /// `true` only when the dialog actually opens (`dialog.open === true`).
    @discardableResult
    public func showModal() -> Bool {
      dialog_showModal(id) != 0
    }

    /// `show()`: opens it where it stands, not modal. Guarded against browser
    /// exceptions; returns `true` only when the dialog opens (`dialog.open === true`).
    @discardableResult
    public func show() -> Bool {
      dialog_show(id) != 0
    }

    /// `close()`: closes it, firing `close`. Guarded against browser
    /// exceptions; returns `true` only when the dialog is closed (`dialog.open === false`).
    @discardableResult
    public func close() -> Bool {
      dialog_close(id) != 0
    }
  }

  @_extern(wasm, module: "env", name: "dialog_showModal")
  func dialog_showModal(_ elementID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "dialog_show")
  func dialog_show(_ elementID: Int32) -> Int32

  @_extern(wasm, module: "env", name: "dialog_close")
  func dialog_close(_ elementID: Int32) -> Int32
#endif
