import SwiftUI
import Combine

// MARK: - Response Style

enum ResponseStyle: String, CaseIterable, Identifiable {
    case witty, smart, professional, challenge, lawyer, picky, diplomatic, direct, grateful, short

    var id: String { rawValue }

    var label: String { rawValue.capitalized }

    var icon: String {
        switch self {
        case .witty:        return "face.smiling"
        case .smart:        return "brain.head.profile"
        case .professional: return "briefcase"
        case .challenge:    return "flame"
        case .lawyer:       return "scalemass"
        case .picky:        return "magnifyingglass"
        case .diplomatic:   return "hand.raised"
        case .direct:       return "bolt"
        case .grateful:     return "heart"
        case .short:        return "text.alignleft"
        }
    }

    var color: Color {
        switch self {
        case .witty:        return .orange
        case .smart:        return .cyan
        case .professional: return .gray
        case .challenge:    return .red
        case .lawyer:       return .purple
        case .picky:        return .yellow
        case .diplomatic:   return .green
        case .direct:       return .pink
        case .grateful:     return .mint
        case .short:        return .indigo
        }
    }
}

// MARK: - Conversation State

class ConversationState: ObservableObject {
    @Published var isAnalyzing = false
    @Published var isGenerating = false
    @Published var ocrText = ""
    @Published var platform = ""
    @Published var selectedStyle: ResponseStyle?
    @Published var generatedResponse = ""
    @Published var isVisible = false
    @Published var showCopied = false
    @Published var autoScanEnabled = false
    @Published var customRequirement = ""

    private var history: [(style: String, response: String)] = []
    private var autoScanTimer: Timer?

    /// Set by AppDelegate to trigger re-scan from timer
    var onRescanRequested: (() -> Void)?

    // MARK: Actions

    func generate(style: ResponseStyle, requirement: String? = nil) {
        selectedStyle = style
        isGenerating = true
        generatedResponse = ""

        let currentOCR = ocrText
        let currentHistory = history
        let req = requirement ?? (customRequirement.isEmpty ? nil : customRequirement)

        Task {
            let response = await ClaudeService.shared.generateResponse(
                ocrText: currentOCR,
                style: style.rawValue,
                history: currentHistory,
                requirement: req
            )
            await MainActor.run {
                self.generatedResponse = response
                self.isGenerating = false
                self.history.append((style: style.rawValue, response: response))
            }
        }
    }

    func refresh() {
        guard let style = selectedStyle else { return }
        generate(style: style)
    }

    func copyResponse() -> Bool {
        guard !generatedResponse.isEmpty else { return false }
        NSPasteboard.general.clearContents()
        let success = NSPasteboard.general.setString(generatedResponse, forType: .string)
        if success {
            showCopied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.showCopied = false
            }
        }
        return success
    }

    func resetSession() {
        ocrText = ""
        platform = ""
        selectedStyle = nil
        generatedResponse = ""
        isGenerating = false
        isAnalyzing = false
        customRequirement = ""
        history = []
        setAutoScan(false)
        Task { await ClaudeService.shared.resetSession() }
    }

    func setAutoScan(_ enabled: Bool) {
        autoScanEnabled = enabled
        autoScanTimer?.invalidate()
        autoScanTimer = nil
        if enabled {
            autoScanTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.onRescanRequested?()
                }
            }
        }
    }

    // MARK: Platform Detection (fast, local heuristics)

    static func detectPlatform(from text: String) -> String {
        let t = text.lowercased()
        if t.contains("slack") || (t.contains("#") && t.contains("channel"))
            || t.contains("thread in") { return "Slack" }
        if t.contains("subject:") || t.contains("inbox") || t.contains("compose")
            || t.contains("reply all") { return "Email" }
        if t.contains("zoom") && t.contains("chat") { return "Zoom" }
        if t.contains("microsoft teams") || t.contains("teams chat") { return "Teams" }
        if t.contains("imessage") || t.contains("messages") { return "iMessage" }
        if t.contains("discord") { return "Discord" }
        if t.contains("whatsapp") { return "WhatsApp" }
        if t.contains("telegram") { return "Telegram" }
        if t.contains("linkedin") { return "LinkedIn" }
        return "Conversation"
    }
}
