import Foundation

actor ClaudeService {
    static let shared = ClaudeService()

    private var hasActiveSession = false

    // MARK: - Public

    func generateResponse(
        ocrText: String,
        style: String,
        history: [(style: String, response: String)]
    ) async -> String {
        let prompt = buildPrompt(ocrText: ocrText, style: style, history: history)
        let shouldContinue = hasActiveSession

        let result = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let output = Self.runClaude(prompt: prompt, continueSession: shouldContinue)
                continuation.resume(returning: output)
            }
        }

        hasActiveSession = true
        return result
    }

    func resetSession() {
        hasActiveSession = false
    }

    // MARK: - Prompt Construction

    private func buildPrompt(
        ocrText: String,
        style: String,
        history: [(style: String, response: String)]
    ) -> String {
        var parts: [String] = []

        if !hasActiveSession {
            parts.append("""
            You are Eloquent — a razor-sharp conversation strategist.
            I will show you text captured from my screen. Your job:
            1. Figure out which platform I'm on (Slack, email, Zoom, etc.)
            2. Understand the conversation context and who's saying what
            3. Identify the latest message I need to respond to
            4. Generate a response that helps me WIN the conversation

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

        if !history.isEmpty {
            parts.append("Previous responses I considered (for variety):")
            for (i, entry) in history.suffix(3).enumerated() {
                let snippet = String(entry.response.prefix(120))
                parts.append("  \(i + 1). [\(entry.style)]: \(snippet)")
            }
        }

        parts.append("""
        Generate a \(style.uppercased()) response for me to send.

        Rules:
        - Fully commit to the \(style) tone
        - Be strategic — help me come out on top
        - Sound natural, not AI-generated
        - If there's history above, give me something DIFFERENT
        - Output ONLY the response text — no labels, no explanations, no quotation marks
        """)

        return parts.joined(separator: "\n\n")
    }

    // MARK: - Claude CLI Execution

    private static func runClaude(prompt: String, continueSession: Bool) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")

        var cmd = "claude -p"
        if continueSession {
            cmd += " --continue"
        }
        process.arguments = ["-l", "-c", cmd]

        let inputPipe = Pipe()
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardInput = inputPipe
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        do {
            try process.run()

            if let data = prompt.data(using: .utf8) {
                inputPipe.fileHandleForWriting.write(data)
            }
            inputPipe.fileHandleForWriting.closeFile()

            process.waitUntilExit()

            let outData = outputPipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: outData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            if output.isEmpty {
                let errData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                let errMsg = String(data: errData, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? "Unknown error"
                return "Error running claude: \(errMsg)"
            }

            return output
        } catch {
            return "Failed to launch claude: \(error.localizedDescription)"
        }
    }
}
