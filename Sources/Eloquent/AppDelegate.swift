import AppKit
import Carbon
import SwiftUI

// Global C-callable function for Carbon hotkey events
private func carbonHotkeyHandler(
    _: EventHandlerCallRef?,
    event: EventRef?,
    userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event = event else { return OSStatus(eventNotHandledErr) }

    var hotKeyID = EventHotKeyID()
    GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )

    switch hotKeyID.id {
    case 1:
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .eloquentToggle, object: nil)
        }
    case 2:
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .eloquentHide, object: nil)
        }
    default:
        break
    }

    return noErr
}

extension Notification.Name {
    static let eloquentToggle = Notification.Name("eloquentToggle")
    static let eloquentHide = Notification.Name("eloquentHide")
}

final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: NSStatusItem!
    private var panel: FloatingPanel!
    private let state = ConversationState()
    private var hotKeyRef1: EventHotKeyRef?
    private var hotKeyRef2: EventHotKeyRef?

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSLog("[Eloquent] applicationDidFinishLaunching")
        setupStatusBar()
        setupPanel()
        setupCarbonHotkeys()
        state.onRescanRequested = { [weak self] in self?.rescan() }
        NSLog("[Eloquent] Ready. Press ⌘⇧E to activate.")
    }

    // MARK: - Status Bar

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let img = NSImage(
                systemSymbolName: "text.bubble.fill",
                accessibilityDescription: "Eloquent"
            )
            img?.isTemplate = true
            button.image = img
        }

        let menu = NSMenu()
        menu.addItem(withTitle: "Activate  ⌘⇧E", action: #selector(togglePanel), keyEquivalent: "")
        menu.addItem(withTitle: "New Session", action: #selector(newSession), keyEquivalent: "n")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Eloquent", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        NSLog("[Eloquent] Status bar configured")
    }

    // MARK: - Floating Panel

    private func setupPanel() {
        let view = ResponseView(
            state: state,
            onRescan: { [weak self] in self?.rescan() },
            onClose: { [weak self] in self?.hidePanel() },
            onMinimize: { [weak self] in self?.panel.miniaturize(nil) },
            onNewSession: { [weak self] in self?.newSession() }
        )
        panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 580))
        panel.contentView = NSHostingView(rootView: view)
        NSLog("[Eloquent] Panel created")
    }

    // MARK: - Carbon Global Hotkeys

    private func setupCarbonHotkeys() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(handleToggle),
            name: .eloquentToggle, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(handleHide),
            name: .eloquentHide, object: nil
        )

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            carbonHotkeyHandler,
            1,
            &eventType,
            nil,
            nil
        )
        NSLog("[Eloquent] InstallEventHandler status: %d", status)

        // Cmd+Shift+E — toggle
        var toggleID = EventHotKeyID(signature: 0x454C4F51, id: 1)
        let s1 = RegisterEventHotKey(
            UInt32(kVK_ANSI_E),
            UInt32(cmdKey | shiftKey),
            toggleID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef1
        )
        NSLog("[Eloquent] RegisterHotKey(⌘⇧E) status: %d, ref: %@", s1, String(describing: hotKeyRef1))

        // Esc — hide
        var escID = EventHotKeyID(signature: 0x454C4F51, id: 2)
        let s2 = RegisterEventHotKey(
            UInt32(kVK_Escape),
            0,
            escID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef2
        )
        NSLog("[Eloquent] RegisterHotKey(Esc) status: %d", s2)
    }

    @objc private func handleToggle() {
        NSLog("[Eloquent] ⌘⇧E pressed — toggling")
        togglePanel()
    }

    @objc private func handleHide() {
        if panel.isVisible {
            hidePanel()
        }
    }

    // MARK: - Panel Visibility

    @objc private func togglePanel() {
        if panel.isVisible {
            hidePanel()
        } else {
            captureAndShow()
        }
    }

    private func captureAndShow() {
        NSLog("[Eloquent] captureAndShow")
        state.isAnalyzing = true
        state.generatedResponse = ""

        // Hide panel during capture so it doesn't appear in screenshot
        panel.orderOut(nil)

        // Brief delay to ensure panel is fully hidden before capture
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self = self else { return }

            ScreenCapture.captureMainDisplay { [weak self] image in
                guard let self = self else { return }

                // Show the panel now that capture is done
                self.showPanel()

                guard let image = image else {
                    NSLog("[Eloquent] Screen capture returned nil")
                    self.state.isAnalyzing = false
                    self.state.platform = "Screen capture failed — check Screen Recording permission"
                    return
                }

                // OCR on background thread, UI update on main
                DispatchQueue.global(qos: .userInitiated).async {
                    let text = ScreenCapture.extractTextSync(from: image)
                    DispatchQueue.main.async {
                        self.state.ocrText = text
                        self.state.platform = ConversationState.detectPlatform(from: text)
                        self.state.isAnalyzing = false
                        if text.isEmpty {
                            self.state.platform = "Screen captured but OCR found no text"
                        }
                    }
                }
            }
        }
    }

    private func rescan() {
        state.isAnalyzing = true
        panel.orderOut(nil)

        // Brief delay so the panel is gone before capture
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }

            ScreenCapture.captureMainDisplay { [weak self] image in
                guard let self = self else { return }

                guard let image = image else {
                    self.state.isAnalyzing = false
                    self.showPanel()
                    return
                }

                DispatchQueue.global(qos: .userInitiated).async {
                    let text = ScreenCapture.extractTextSync(from: image)
                    DispatchQueue.main.async {
                        self.state.ocrText = text
                        self.state.platform = ConversationState.detectPlatform(from: text)
                        self.state.isAnalyzing = false
                        self.showPanel()

                        if let style = self.state.selectedStyle {
                            self.state.generate(style: style)
                        }
                    }
                }
            }
        }
    }

    private func showPanel() {
        guard let screen = NSScreen.main else {
            NSLog("[Eloquent] ERROR: no main screen")
            return
        }
        let frame = screen.visibleFrame
        let x = frame.maxX - 420
        let y = frame.midY - 290
        NSLog("[Eloquent] showPanel at (%.0f, %.0f)", x, y)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        panel.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        state.isVisible = true
    }

    private func hidePanel() {
        panel.orderOut(nil)
        state.isVisible = false
        NSLog("[Eloquent] Panel hidden")
    }

    @objc private func newSession() {
        state.resetSession()
    }
}
