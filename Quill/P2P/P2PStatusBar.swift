//
//  P2PStatusBar.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI
import SwiftData

// MARK: - P2P Status Bar

/// A persistent, non-navigational bar that overlays the campaign workspace
/// when the GM is hosting a P2P session. Provides one-tap push and connection status.

struct P2PStatusBar: View {
    @Bindable var campaign: Campaign
    let sessionManager: P2PSessionManager
    @Environment(\.modelContext) private var modelContext
    @State private var showingRevealSheet = false
    @State private var showPushConfirmation = false

    var body: some View {
        HStack(spacing: 12) {
            // Status indicator
            HStack(spacing: 8) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)
                    .overlay(
                        Circle()
                            .fill(statusColor.opacity(0.3))
                            .frame(width: 16, height: 16)
                            .opacity(isLive ? 1 : 0)
                            .animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: isLive)
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text(isLive ? "Live" : "Starting...")
                        .font(.caption.weight(.semibold))

                    Text(connectionSummary)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Last push time
            if let lastPush = sessionManager.lastPushDate {
                Text("Pushed \(lastPush.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            // Reveal button
            Button {
                showingRevealSheet = true
            } label: {
                Image(systemName: "eye.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 28)
                    .background(.fill.tertiary)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .disabled(!isLive || sessionManager.connectedPeers.isEmpty)
            .help("Reveal traits to players")

            // Push button — the main action
            Button {
                performPush()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: showPushConfirmation ? "checkmark" : "arrow.up.circle.fill")
                        .font(.caption.weight(.bold))
                    Text(showPushConfirmation ? "Sent!" : "Push to Table")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    showPushConfirmation
                        ? Color.green
                        : (sessionManager.connectedPeers.isEmpty ? Color.accentColor.opacity(0.4) : Color.accentColor)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .disabled(sessionManager.connectedPeers.isEmpty)
            .animation(.easeInOut(duration: 0.2), value: showPushConfirmation)

            // End session
            Button {
                sessionManager.stopSession()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(.fill.tertiary)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .help("End sharing session")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(QuillTheme.warmBorder, lineWidth: 0.5)
        )
        .quillCardShadow()
        .padding(.horizontal, QuillTheme.pageInset)
        .padding(.top, 8)
        .sheet(isPresented: $showingRevealSheet) {
            RevealSheet(campaign: campaign, sessionManager: sessionManager)
        }
    }

    // MARK: - Push Action

    private func performPush() {
        sessionManager.pushToPlayers()

        // Haptic feedback on iOS
        #if os(iOS)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        #endif

        // Show confirmation briefly
        showPushConfirmation = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            showPushConfirmation = false
        }
    }

    // MARK: - Computed

    private var isLive: Bool {
        switch sessionManager.state {
        case .advertising, .connected: true
        default: false
        }
    }

    private var statusColor: Color {
        switch sessionManager.state {
        case .connected: .green
        case .advertising: .orange
        default: .secondary
        }
    }

    private var connectionSummary: String {
        let count = sessionManager.connectedPeers.count
        switch count {
        case 0: return "No players connected"
        case 1: return "1 player connected"
        default: return "\(count) players connected"
        }
    }
}

// MARK: - Start Sharing Button

/// A button shown in the toolbar or settings to initiate a P2P hosting session.
/// Once hosting starts, the P2PStatusBar takes over.
struct StartSharingButton: View {
    @Bindable var campaign: Campaign
    let sessionManager: P2PSessionManager
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Button {
            sessionManager.startHosting(campaign: campaign, modelContext: modelContext)
        } label: {
            Label("Share to Table", systemImage: "antenna.radiowaves.left.and.right")
        }
    }
}
