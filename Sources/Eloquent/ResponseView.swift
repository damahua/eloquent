import SwiftUI

struct ResponseView: View {
    @ObservedObject var state: ConversationState
    let onRescan: () -> Void
    var onClose: (() -> Void)?
    var onMinimize: (() -> Void)?
    var onNewSession: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().opacity(0.3)

            if state.isAnalyzing {
                analysingPlaceholder
            } else {
                contentArea
            }
        }
        .frame(width: 400, height: 580)
        .background(.ultraThinMaterial)
        .preferredColorScheme(.dark)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "text.bubble.fill")
                .foregroundStyle(.blue)
                .font(.system(size: 14))
            Text("Eloquent")
                .font(.system(size: 14, weight: .semibold))

            Spacer()

            if !state.platform.isEmpty {
                platformBadge
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var platformBadge: some View {
        Text(state.platform)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.blue)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.blue.opacity(0.15))
            .clipShape(Capsule())
    }

    // MARK: - Analysing State

    private var analysingPlaceholder: some View {
        VStack(spacing: 12) {
            Spacer()
            ProgressView()
                .controlSize(.regular)
            Text("Capturing screen...")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Main Content

    private var contentArea: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 16) {
                    styleSelector
                    responseDisplay
                    if !state.generatedResponse.isEmpty && !state.isGenerating {
                        requirementInput
                    }
                }
                .padding(20)
            }

            if !state.generatedResponse.isEmpty || state.isGenerating {
                Divider().opacity(0.3)
                actionBar
                Divider().opacity(0.3)
                newSessionBar
            }
        }
    }

    // MARK: - Style Grid

    private var styleSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("RESPONSE STYLE")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .tracking(1)

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5),
                spacing: 8
            ) {
                ForEach(ResponseStyle.allCases) { style in
                    styleButton(style)
                }
            }
        }
    }

    private func styleButton(_ style: ResponseStyle) -> some View {
        let isSelected = state.selectedStyle == style
        return Button {
            state.generate(style: style)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: style.icon)
                    .font(.system(size: 13))
                Text(style.label)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(isSelected ? style.color.opacity(0.2) : Color.white.opacity(0.05))
            .foregroundStyle(isSelected ? style.color : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? style.color.opacity(0.4) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Response Display

    @ViewBuilder
    private var responseDisplay: some View {
        if state.isGenerating {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Crafting your response...")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
        } else if !state.generatedResponse.isEmpty {
            responseCard
        }
    }

    private var responseCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(state.generatedResponse)
                .font(.system(size: 14))
                .lineSpacing(5)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack {
                Spacer()
                Button {
                    _ = state.copyResponse()
                } label: {
                    Label(
                        state.showCopied ? "Copied!" : "Copy",
                        systemImage: state.showCopied ? "checkmark.circle.fill" : "doc.on.doc"
                    )
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(state.showCopied ? .green : .secondary)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 5))
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
        )
    }

    // MARK: - Requirement Input

    private var requirementInput: some View {
        HStack(spacing: 8) {
            TextField("Add requirements for regeneration...", text: $state.customRequirement)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
                .onSubmit {
                    state.refresh()
                }
        }
    }

    // MARK: - Action Bar

    private var actionBar: some View {
        HStack(spacing: 10) {
            actionButton(
                label: "New",
                icon: "arrow.clockwise",
                action: { state.refresh() }
            )

            actionButton(
                label: state.showCopied ? "Copied!" : "Copy",
                icon: state.showCopied ? "checkmark" : "doc.on.doc",
                action: { _ = state.copyResponse() }
            )

            Toggle(isOn: Binding(
                get: { state.autoScanEnabled },
                set: { state.setAutoScan($0) }
            )) {
                Label("Auto", systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 11, weight: .medium))
            }
            .toggleStyle(.button)
            .controlSize(.small)
            .tint(.blue)

            Spacer()

            actionButton(
                label: "Re-scan",
                icon: "camera",
                tint: .blue,
                action: onRescan
            )
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    // MARK: - New Session Bar

    private var newSessionBar: some View {
        Button {
            onNewSession?()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11))
                Text("New Session")
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .background(Color.white.opacity(0.02))
    }

    private func actionButton(
        label: String,
        icon: String,
        tint: Color = .primary,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(tint == .blue ? Color.blue.opacity(0.12) : Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
