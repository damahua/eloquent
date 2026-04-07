import AppKit

/// A borderless, always-on-top panel for the Eloquent overlay.
final class FloatingPanel: NSPanel {

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .titled, .closable, .miniaturizable, .fullSizeContentView, .resizable],
            backing: .buffered,
            defer: false
        )

        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false

        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true

        backgroundColor = .clear
        isOpaque = false
        hasShadow = true

        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        animationBehavior = .utilityWindow

        // Keep a reasonable minimum size
        minSize = NSSize(width: 340, height: 280)
    }

    // Allow the panel to accept key events (for text selection, etc.)
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
