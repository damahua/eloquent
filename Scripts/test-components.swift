#!/usr/bin/env swift
// Standalone component tests for Eloquent.
// Run: swift Scripts/test-components.swift

import AppKit
import ScreenCaptureKit
import Vision

var allPassed = true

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
        ("Just a random webpage with text", "Conversation"),
    ]
    var pass = true
    for (input, expected) in cases {
        let t = input.lowercased()
        var result = "Conversation"
        if t.contains("slack") || (t.contains("#") && t.contains("channel")) { result = "Slack" }
        else if t.contains("subject:") || t.contains("inbox") { result = "Email" }
        else if t.contains("zoom") { result = "Zoom" }
        if result != expected {
            print("FAIL — '\(input.prefix(30))' → \(result), expected \(expected)")
            pass = false
            allPassed = false
        }
    }
    if pass { print("OK — all cases match") }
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
        contentRect: NSRect(x: 0, y: 0, width: 400, height: 520),
        styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView, .resizable],
        backing: .buffered, defer: false
    )
    panel.level = .floating
    panel.titleVisibility = .hidden
    panel.titlebarAppearsTransparent = true
    print("OK — \(Int(panel.frame.width))x\(Int(panel.frame.height))")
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

print()
if allPassed {
    print("  ✅ ALL TESTS PASSED")
} else {
    print("  ❌ SOME TESTS FAILED")
}
print("═══════════════════════════════════════")
