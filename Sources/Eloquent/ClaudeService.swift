import Foundation

actor ClaudeService {
    static let shared = ClaudeService()

    // MARK: - Public

    func generateResponse(
        ocrText: String,
        style: String,
        history: [(style: String, response: String)],
        requirement: String? = nil
    ) async -> String {
        let prompt = buildPrompt(ocrText: ocrText, style: style, history: history, requirement: requirement)

        let result = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let output = Self.runClaude(prompt: prompt)
                continuation.resume(returning: output)
            }
        }

        return result
    }

    func resetSession() {
        // No-op now — each call is self-contained
    }

    // MARK: - Prompt Construction

    private func buildPrompt(
        ocrText: String,
        style: String,
        history: [(style: String, response: String)],
        requirement: String? = nil
    ) -> String {
        var parts: [String] = []

        // Always include full system context — no --continue, no session leakage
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

        if !history.isEmpty {
            parts.append("Previous responses I considered (for variety):")
            for (i, entry) in history.suffix(3).enumerated() {
                let snippet = String(entry.response.prefix(120))
                parts.append("  \(i + 1). [\(entry.style)]: \(snippet)")
            }
        }

        var rules = """
        Generate a \(style.uppercased()) response for me to send.

        Rules:
        - Fully commit to the \(style) tone
        - Be strategic — help me come out on top
        - Sound natural, not AI-generated
        - If there's history above, give me something DIFFERENT
        - Output ONLY the response text — no labels, no explanations, no quotation marks
        """

        if let requirement = requirement, !requirement.isEmpty {
            rules += "\n\nAdditional requirement from user: \(requirement)"
        }

        parts.append(rules)

        return parts.joined(separator: "\n\n")
    }

    // MARK: - Claude CLI Execution

    private static func runClaude(prompt: String) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        // Always fresh session — never use --continue to avoid session pollution
        process.arguments = ["-l", "-c", "claude -p"]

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
