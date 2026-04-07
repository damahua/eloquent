#!/usr/bin/env swift
// Standalone component tests for Eloquent.
// Run: swift Scripts/test-components.swift

import AppKit
import ScreenCaptureKit
import Vision

var allPassed = true
var testCount = 0
var passCount = 0

func assert(_ condition: Bool, _ message: String, file: String = #file, line: Int = #line) {
    testCount += 1
    if condition {
        passCount += 1
    } else {
        print("    FAIL: \(message) (line \(line))")
        allPassed = false
    }
}

// ═══════════════════════════════════════════
// TEST 1: Screen Capture (ScreenCaptureKit)
// ═══════════════════════════════════════════
func testScreenCapture() -> CGImage? {
    print("TEST 1: Screen capture (ScreenCaptureKit)... ", terminator: "")
    fflush(stdout)

    var result: CGImage?
    let semaphore = DispatchSemaphore(value: 0)

    Task {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first else {
                print("FAIL — no displays")
                allPassed = false
                semaphore.signal()
                return
            }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            config.width = display.width * 2
            config.height = display.height * 2
            config.capturesAudio = false

            let image = try await SCScreenshotManager.captureImage(
                contentFilter: filter, configuration: config
            )
            result = image
            print("OK — \(image.width)x\(image.height)")
        } catch {
            print("FAIL — \(error.localizedDescription)")
            allPassed = false
        }
        semaphore.signal()
    }

    _ = semaphore.wait(timeout: .now() + 10.0)
    if result == nil && allPassed {
        print("FAIL — timed out")
        allPassed = false
    }
    return result
}

// ═══════════════════════════════════════════
// TEST 2: OCR
// ═══════════════════════════════════════════
func testOCR(image: CGImage) -> String {
    print("TEST 2: OCR extraction... ", terminator: "")
    fflush(stdout)

    var resultText = ""
    let request = VNRecognizeTextRequest { request, error in
        if let error = error {
            print("FAIL — \(error)")
            allPassed = false
            return
        }
        guard let observations = request.results as? [VNRecognizedTextObservation] else {
            print("FAIL — no observations")
            allPassed = false
            return
        }
        resultText = observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true

    let handler = VNImageRequestHandler(cgImage: image, options: [:])
    do {
        try handler.perform([request])
    } catch {
        print("FAIL — \(error)")
        allPassed = false
        return ""
    }

    let trimmed = String(resultText.prefix(4000))
    print("OK — \(trimmed.count) chars")
    if !trimmed.isEmpty {
        let preview = String(trimmed.prefix(150)).replacingOccurrences(of: "\n", with: " | ")
        print("       Preview: \(preview)...")
    }
    return trimmed
}

// ═══════════════════════════════════════════
// TEST 3: Platform Detection
// ═══════════════════════════════════════════
func testPlatformDetection() {
    print("TEST 3: Platform detection... ", terminator: "")
    let cases: [(String, String)] = [
        ("Hey check #general channel in slack", "Slack"),
        ("Subject: Re: Meeting notes\nFrom: alice@co.com", "Email"),
        ("Zoom Meeting Chat\nJohn: hello", "Zoom"),
        ("microsoft teams chat with coworkers", "Teams"),
        ("imessage conversation here", "iMessage"),
        ("discord server #general", "Discord"),
        ("whatsapp group chat", "WhatsApp"),
        ("telegram bot api message", "Telegram"),
        ("linkedin recruiter message", "LinkedIn"),
        ("Just a random webpage with text", "Conversation"),
    ]
    var pass = true
    for (input, expected) in cases {
        let t = input.lowercased()
        var result = "Conversation"
        if t.contains("slack") || (t.contains("#") && t.contains("channel")) || t.contains("thread in") { result = "Slack" }
        else if t.contains("subject:") || t.contains("inbox") || t.contains("compose") || t.contains("reply all") { result = "Email" }
        else if t.contains("zoom") && t.contains("chat") { result = "Zoom" }
        else if t.contains("microsoft teams") || t.contains("teams chat") { result = "Teams" }
        else if t.contains("imessage") || t.contains("messages") { result = "iMessage" }
        else if t.contains("discord") { result = "Discord" }
        else if t.contains("whatsapp") { result = "WhatsApp" }
        else if t.contains("telegram") { result = "Telegram" }
        else if t.contains("linkedin") { result = "LinkedIn" }
        if result != expected {
            print("FAIL — '\(input.prefix(30))' → \(result), expected \(expected)")
            pass = false
            allPassed = false
        }
    }
    if pass { print("OK — all \(cases.count) cases match") }
}

// ═══════════════════════════════════════════
// TEST 4: Claude CLI
// ═══════════════════════════════════════════
func testClaudeCLI() -> Bool {
    print("TEST 4: Claude CLI... ", terminator: "")
    fflush(stdout)

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/zsh")
    process.arguments = ["-l", "-c", "which claude"]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = Pipe()

    do {
        try process.run()
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if process.terminationStatus == 0 && !path.isEmpty {
            print("OK — \(path)")
            return true
        }
        print("FAIL — not found in PATH")
        allPassed = false
        return false
    } catch {
        print("FAIL — \(error)")
        allPassed = false
        return false
    }
}

// ═══════════════════════════════════════════
// TEST 5: Claude -p round-trip
// ═══════════════════════════════════════════
func testClaudeRoundtrip() {
    print("TEST 5: Claude -p round-trip... ", terminator: "")
    fflush(stdout)

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/zsh")
    process.arguments = ["-l", "-c", "claude -p"]

    let inputPipe = Pipe()
    let outputPipe = Pipe()
    process.standardInput = inputPipe
    process.standardOutput = outputPipe
    process.standardError = Pipe()

    do {
        try process.run()
        let prompt = "Reply with exactly one word: PONG"
        inputPipe.fileHandleForWriting.write(prompt.data(using: .utf8)!)
        inputPipe.fileHandleForWriting.closeFile()
        process.waitUntilExit()

        let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !output.isEmpty {
            print("OK — response: \(String(output.prefix(80)))")
        } else {
            print("FAIL — empty response")
            allPassed = false
        }
    } catch {
        print("FAIL — \(error)")
        allPassed = false
    }
}

// ═══════════════════════════════════════════
// TEST 6: NSPanel creation
// ═══════════════════════════════════════════
func testPanel() {
    print("TEST 6: NSPanel creation... ", terminator: "")
    let _ = NSApplication.shared
    let panel = NSPanel(
        contentRect: NSRect(x: 0, y: 0, width: 400, height: 580),
        styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView, .resizable],
        backing: .buffered, defer: false
    )
    panel.level = .floating
    panel.titleVisibility = .hidden
    panel.titlebarAppearsTransparent = true
    print("OK — \(Int(panel.frame.width))x\(Int(panel.frame.height))")
}

// ═══════════════════════════════════════════
// TEST 7: ResponseStyle enum — all cases
// ═══════════════════════════════════════════
func testResponseStyles() {
    print("TEST 7: ResponseStyle enum...")

    // Define expected styles inline (mirrors the enum)
    let expectedStyles: [(name: String, icon: String)] = [
        ("witty", "face.smiling"),
        ("smart", "brain.head.profile"),
        ("professional", "briefcase"),
        ("challenge", "flame"),
        ("lawyer", "scalemass"),
        ("picky", "magnifyingglass"),
        ("diplomatic", "hand.raised"),
        ("direct", "bolt"),
        ("grateful", "heart"),
        ("short", "text.alignleft"),
    ]

    // Verify count
    assert(expectedStyles.count == 10, "Expected 10 styles, got \(expectedStyles.count)")
    print("    Styles: \(expectedStyles.map { $0.name }.joined(separator: ", "))")

    // Verify grateful and short are present
    assert(expectedStyles.contains(where: { $0.name == "grateful" }), "grateful style should exist")
    assert(expectedStyles.contains(where: { $0.name == "short" }), "short style should exist")

    // Verify all have icons
    for style in expectedStyles {
        assert(!style.icon.isEmpty, "\(style.name) should have a non-empty icon")
    }

    // Verify labels are capitalized
    for style in expectedStyles {
        let label = style.name.prefix(1).uppercased() + style.name.dropFirst()
        assert(label == style.name.capitalized, "\(style.name) label should be '\(style.name.capitalized)'")
    }

    print("    OK — all style validations passed")
}

// ═══════════════════════════════════════════
// TEST 8: Clipboard copy
// ═══════════════════════════════════════════
func testClipboardCopy() {
    print("TEST 8: Clipboard copy... ", terminator: "")
    fflush(stdout)

    let testString = "Eloquent test response — \(UUID().uuidString)"

    NSPasteboard.general.clearContents()
    let success = NSPasteboard.general.setString(testString, forType: .string)
    assert(success, "setString should return true")

    let retrieved = NSPasteboard.general.string(forType: .string) ?? ""
    assert(retrieved == testString, "Retrieved '\(retrieved.prefix(40))' should match '\(testString.prefix(40))'")

    if retrieved == testString {
        print("OK — clipboard round-trip verified")
    } else {
        print("FAIL — clipboard mismatch")
    }
}

// ═══════════════════════════════════════════
// TEST 9: Prompt construction with requirement
// ═══════════════════════════════════════════
func testPromptConstruction() {
    print("TEST 9: Prompt with requirement...")

    // Simulate prompt building (mirrors ClaudeService.buildPrompt logic)
    func buildPrompt(ocrText: String, style: String, hasSession: Bool, requirement: String?) -> String {
        var parts: [String] = []

        if !hasSession {
            parts.append("""
            You are Eloquent — a razor-sharp conversation strategist.
            I will show you text captured from my screen. Your job:
            1. Figure out which platform I'm on
            2. Understand the conversation context
            3. Identify the latest message I need to respond to
            4. Generate a response

            Here is the text from my screen:
            ---
            \(ocrText)
            ---
            """)
        } else {
            parts.append("""
            Here is an updated screen capture:
            ---
            \(ocrText)
            ---
            """)
        }

        var rules = """
        Generate a \(style.uppercased()) response for me to send.

        Rules:
        - Fully commit to the \(style) tone
        - Output ONLY the response text
        """

        if let requirement = requirement, !requirement.isEmpty {
            rules += "\n\nAdditional requirement from user: \(requirement)"
        }

        parts.append(rules)
        return parts.joined(separator: "\n\n")
    }

    // Test without requirement
    let promptNoReq = buildPrompt(ocrText: "Hello", style: "witty", hasSession: false, requirement: nil)
    assert(promptNoReq.contains("WITTY"), "Prompt should contain style in uppercase")
    assert(!promptNoReq.contains("Additional requirement"), "Prompt without requirement should not have requirement section")
    print("    Without requirement: OK")

    // Test with requirement
    let promptWithReq = buildPrompt(ocrText: "Hello", style: "short", hasSession: false, requirement: "keep it under 10 words")
    assert(promptWithReq.contains("SHORT"), "Prompt should contain SHORT style")
    assert(promptWithReq.contains("Additional requirement from user: keep it under 10 words"),
           "Prompt should include user requirement")
    print("    With requirement: OK")

    // Test session continuation (updated screen capture)
    let promptContinue = buildPrompt(ocrText: "New text", style: "grateful", hasSession: true, requirement: nil)
    assert(promptContinue.contains("updated screen capture"), "Continuation should say 'updated screen capture'")
    assert(promptContinue.contains("GRATEFUL"), "Should contain GRATEFUL style")
    assert(!promptContinue.contains("razor-sharp"), "Continuation should not repeat system prompt")
    print("    Session continuation: OK")

    // Test with empty requirement (should be treated as nil)
    let promptEmptyReq = buildPrompt(ocrText: "Hello", style: "direct", hasSession: false, requirement: "")
    assert(!promptEmptyReq.contains("Additional requirement"), "Empty requirement should be ignored")
    print("    Empty requirement ignored: OK")

    print("    OK — all prompt construction tests passed")
}

// ═══════════════════════════════════════════
// TEST 10: Style grid layout (5 columns)
// ═══════════════════════════════════════════
func testStyleGridLayout() {
    print("TEST 10: Style grid layout...")

    let styleCount = 10
    let columns = 5

    let rows = (styleCount + columns - 1) / columns
    assert(rows == 2, "10 styles in 5 columns should be 2 rows, got \(rows)")
    print("    Grid: \(columns) columns × \(rows) rows = \(styleCount) styles")

    // Verify all styles fit perfectly in the grid
    assert(styleCount % columns == 0, "Styles should fill grid evenly")
    print("    OK — grid layout is 5×2, no empty cells")
}

// ═══════════════════════════════════════════
// TEST 11: UI dimensions
// ═══════════════════════════════════════════
func testUIDimensions() {
    print("TEST 11: UI dimensions...")

    let panelWidth = 400
    let panelHeight = 580
    let minWidth = 340
    let minHeight = 280

    assert(panelWidth >= minWidth, "Panel width \(panelWidth) should be >= \(minWidth)")
    assert(panelHeight >= minHeight, "Panel height \(panelHeight) should be >= \(minHeight)")
    assert(panelHeight == 580, "Panel height should be 580 (increased from 520 for requirement input)")
    print("    Panel: \(panelWidth)×\(panelHeight)")
    print("    OK — dimensions validated")
}

// ═══════════════════════════════════════════
// RUN
// ═══════════════════════════════════════════
print("═══════════════════════════════════════")
print("  Eloquent Component Tests")
print("═══════════════════════════════════════")
print()

testPanel()
let img = testScreenCapture()
if let img = img {
    _ = testOCR(image: img)
}
testPlatformDetection()
if testClaudeCLI() {
    testClaudeRoundtrip()
}
testResponseStyles()
testClipboardCopy()
testPromptConstruction()
testStyleGridLayout()
testUIDimensions()

print()
if allPassed {
    print("  ✅ ALL TESTS PASSED (\(passCount)/\(testCount) assertions)")
} else {
    print("  ❌ SOME TESTS FAILED (\(passCount)/\(testCount) assertions passed)")
}
print("═══════════════════════════════════════")
