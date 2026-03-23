import AppKit
import ScreenCaptureKit
import Vision

enum ScreenCapture {

    /// Capture the main display using ScreenCaptureKit (macOS 14+).
    static func captureMainDisplay() -> CGImage? {
        var result: CGImage?
        let semaphore = DispatchSemaphore(value: 0)

        Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)

                guard let display = content.displays.first else {
                    NSLog("[Eloquent] No displays found")
                    semaphore.signal()
                    return
                }

                // Exclude our own app's windows
                let eloquentWindows = content.windows.filter {
                    $0.owningApplication?.bundleIdentifier == "com.eloquent.app"
                }

                let filter = SCContentFilter(
                    display: display,
                    excludingWindows: eloquentWindows
                )

                let config = SCStreamConfiguration()
                config.width = display.width * 2   // Retina
                config.height = display.height * 2
                config.capturesAudio = false
                config.showsCursor = false

                let image = try await SCScreenshotManager.captureImage(
                    contentFilter: filter,
                    configuration: config
                )
                result = image
                NSLog("[Eloquent] Screenshot captured: %dx%d", image.width, image.height)
            } catch {
                NSLog("[Eloquent] ScreenCaptureKit error: %@", error.localizedDescription)
            }
            semaphore.signal()
        }

        // Wait up to 5 seconds for the capture
        let timeout = semaphore.wait(timeout: .now() + 5.0)
        if timeout == .timedOut {
            NSLog("[Eloquent] Screenshot timed out")
        }
        return result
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

        return String(resultText.prefix(4000))
    }
}
