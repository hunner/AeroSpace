@MainActor private var lastKnownNativeFocusedWindowId: UInt32? = nil

/// The data should flow (from nativeFocused to focused) and
///                      (from nativeFocused to lastKnownNativeFocusedWindowId)
/// Alternative names: takeFocusFromMacOs, syncFocusFromMacOs
@MainActor func updateFocusCache(_ nativeFocused: Window?) {
    if nativeFocused?.parent is MacosPopupWindowsContainer {
        return
    }
    if nativeFocused?.windowId != lastKnownNativeFocusedWindowId {
        // Only adopt focus for a window that is actually on screen. A window on
        // a workspace that is not visible is parked off screen, so the user
        // cannot have clicked it: macOS focusing it means an app was activated
        // and restored its own key window, which may live on a workspace nobody
        // asked for.
        //
        // Adopting it is not harmless. setFocus() calls setActiveWorkspace(),
        // so following macOS here pulls that workspace onto its monitor and
        // silently switches a monitor the user never touched. Focus then
        // settles back where it belongs and the workspace change stays.
        if nativeFocused?.visualWorkspace?.isVisible != false {
            _ = nativeFocused?.focusWindow()
        }
        lastKnownNativeFocusedWindowId = nativeFocused?.windowId
    }
    nativeFocused?.macAppUnsafe.lastNativeFocusedWindowId = nativeFocused?.windowId
}
