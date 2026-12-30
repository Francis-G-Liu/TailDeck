import SwiftUI

// MARK: - Ambient Liquid Glass Backdrop

struct LiquidBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            if colorScheme == .dark {
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.06, blue: 0.12),
                        Color(red: 0.05, green: 0.07, blue: 0.15),
                        Color(red: 0.03, green: 0.05, blue: 0.10)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(Color(red: 0.20, green: 0.42, blue: 0.96).opacity(0.26))
                    .frame(width: 360, height: 360)
                    .blur(radius: 90)
                    .offset(x: -130, y: -260)
                Circle()
                    .fill(Color(red: 0.36, green: 0.25, blue: 0.92).opacity(0.20))
                    .frame(width: 320, height: 320)
                    .blur(radius: 95)
                    .offset(x: 150, y: -40)
                Circle()
                    .fill(Color(red: 0.08, green: 0.65, blue: 0.72).opacity(0.16))
                    .frame(width: 340, height: 340)
                    .blur(radius: 100)
                    .offset(x: -70, y: 280)
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.94, green: 0.96, blue: 0.99),
                        Color(red: 0.91, green: 0.94, blue: 0.99),
                        Color(red: 0.95, green: 0.96, blue: 0.99)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(Color(red: 0.32, green: 0.56, blue: 1.0).opacity(0.22))
                    .frame(width: 360, height: 360)
                    .blur(radius: 85)
                    .offset(x: -120, y: -260)
                Circle()
                    .fill(Color(red: 0.52, green: 0.38, blue: 0.98).opacity(0.16))
                    .frame(width: 300, height: 300)
                    .blur(radius: 90)
                    .offset(x: 160, y: -20)
                Circle()
                    .fill(Color(red: 0.16, green: 0.74, blue: 0.80).opacity(0.16))
                    .frame(width: 320, height: 320)
                    .blur(radius: 95)
                    .offset(x: -60, y: 280)
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Glass Card

struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 22
    var padding: CGFloat = 16
    var tint: Color? = nil
    var interactive: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        let baseGlass: Glass = {
            var g: Glass = .regular
            if let tint { g = g.tint(tint) }
            if interactive { g = g.interactive() }
            return g
        }()

        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(baseGlass, in: .rect(cornerRadius: cornerRadius))
    }
}

// MARK: - Status Pill & Badges

struct StatusDot: View {
    let color: Color
    var pulse: Bool = false

    var body: some View {
        ZStack {
            if pulse {
                Circle()
                    .fill(color.opacity(0.28))
                    .frame(width: 14, height: 14)
            }
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
        }
    }
}

struct StatusBadge: View {
    let text: String
    let color: Color
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(color.opacity(0.14), in: Capsule())
    }
}

struct TagChip: View {
    let tag: String
    var onRemove: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 4) {
            Text(tag)
                .font(.caption.monospaced().weight(.medium))
                .foregroundStyle(.primary)
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color.accentColor.opacity(0.13), in: Capsule())
    }
}

// MARK: - Metric Card

struct GlassMetricTile: View {
    let title: String
    let value: String
    let subtitle: String
    let systemImage: String
    let tint: Color

    var body: some View {
        GlassCard(cornerRadius: 20, padding: 14, tint: tint.opacity(0.08), interactive: true) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: systemImage)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(tint)
                        .frame(width: 30, height: 30)
                        .background(tint.opacity(0.15), in: Circle())
                    Spacer()
                }
                Text(value)
                    .font(.title.bold().monospacedDigit())
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

// MARK: - Copyable Monospace Row

struct CopyableValueRow: View {
    let label: String
    let value: String
    @Environment(AppState.self) private var appState

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                appState.copyToClipboard(value, label: label)
            } label: {
                HStack(spacing: 6) {
                    Text(value)
                        .font(.subheadline.monospaced())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                }
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: value)
        }
    }
}

// MARK: - Floating Toast & Lock Overlay

struct FloatingToastView: View {
    let toast: ToastMessage

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: toast.systemImage)
                .foregroundStyle(toast.isError ? .red : .green)
            Text(toast.text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .glassEffect(.regular.tint(toast.isError ? .red.opacity(0.15) : .green.opacity(0.12)), in: .capsule)
        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
    }
}

struct BiometricLockOverlay: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        ZStack {
            LiquidBackdrop()
            VStack(spacing: 22) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(Color.accentColor)
                    .padding(24)
                    .glassEffect(.regular.tint(.accentColor.opacity(0.12)), in: .circle)

                VStack(spacing: 6) {
                    Text("TailDeck 已锁定")
                        .font(.title2.bold())
                    Text("验证身份以访问 Tailscale 控制台")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Button {
                    Task { await appState.unlockIfNeeded() }
                } label: {
                    Label("使用 \(BiometricService.biometryLabel) 解锁", systemImage: "faceid")
                        .font(.headline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
            }
            .padding(32)
        }
    }
}

// MARK: - Reusable Empty / Error States

struct GlassEmptyState: View {
    let systemImage: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        GlassCard(cornerRadius: 24, padding: 24) {
            VStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.headline)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .buttonStyle(.glassProminent)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Demo Mode Banner

struct DemoModePill: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "sparkles")
                .font(.caption2)
            Text("演示模式")
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(.purple)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .glassEffect(.regular.tint(.purple.opacity(0.18)), in: .capsule)
    }
}

// MARK: - Wrapping Flow Layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            currentX += size.width + spacing
            totalWidth = max(totalWidth, currentX - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: proposal.width ?? totalWidth, height: currentY + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
