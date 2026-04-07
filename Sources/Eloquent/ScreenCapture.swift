import AppKit
import ScreenCaptureKit
import Vision

enum ScreenCapture {

    /// Capture the main display using ScreenCaptureKit.
    /// Calls completion on the main thread with the captured image (or nil on failure).
    static func captureMainDisplay(completion: @escaping (CGImage?) -> Void) {
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
            if let error = error {
                NSLog("[Eloquent] SCShareableContent error: %@", error.localizedDescription)
                DispatchQueue.main.async { completion(nil) }
                return
            }

            guard let content = content, let display = content.displays.first else {
                NSLog("[Eloquent] No displays found")
                DispatchQueue.main.async { completion(nil) }
                return
            }

            // Exclude our own windows so the panel doesn't appear in capture
            // Match by bundle ID or by process ID (for non-bundled executables)
            let myPID = ProcessInfo.processInfo.processIdentifier
            let excludeWindows = content.windows.filter {
                $0.owningApplication?.bundleIdentifier == "com.eloquent.app"
                || $0.owningApplication?.processID == myPID
            }

            let filter = SCContentFilter(display: display, excludingWindows: excludeWindows)

            let config = SCStreamConfiguration()
            config.width = display.width * 2   // Retina
            config.height = display.height * 2
            config.capturesAudio = false
            config.showsCursor = false

            SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { image, error in
                if let error = error {
                    NSLog("[Eloquent] captureImage error: %@", error.localizedDescription)
                    DispatchQueue.main.async { completion(nil) }
                    return
                }

                guard let image = image else {
                    NSLog("[Eloquent] captureImage returned nil")
                    DispatchQueue.main.async { completion(nil) }
                    return
                }

                NSLog("[Eloquent] Screenshot OK: %dx%d", image.width, image.height)

                // Debug: save screenshot so we can verify
                #if DEBUG
                saveDebugScreenshot(image)
                #endif

                DispatchQueue.main.async { completion(image) }
            }
        }
    }

    /// Synchronous OCR — call from a background thread.
    static func extractTextSync(from image: CGImage) -> String {
        var resultText = ""

        let request = VNRecognizeTextRequest { request, _ in
            guard let observations = request.results as? [VNRecognizedTextObservation] else { return }

            let sorted = observations.sorted { a, b in
                let dy = a.boundingBox.origin.y - b.boundingBox.origin.y
                if abs(dy) > 0.005 {
                    return dy > 0
                }
                return a.boundingBox.origin.x < b.boundingBox.origin.x
            }

            resultText = sorted
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n")
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])

        NSLog("[Eloquent] OCR result: %d chars", resultText.count)
        return String(resultText.prefix(4000))
    }

    // Save screenshot to /tmp for debugging
    private static func saveDebugScreenshot(_ image: CGImage) {
        let url = URL(fileURLWithPath: "/tmp/eloquent-debug-screenshot.png")
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
        NSLog("[Eloquent] Debug screenshot saved to %@", url.path)
    }
}
