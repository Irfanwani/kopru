import SwiftUI
import AppKit
import Translation

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        ZStack {
            BackgroundView()

            VStack(spacing: 0) {
                HeaderView(model: model)

                if let message = model.errorMessage {
                    ErrorBanner(model: model, message: message)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 6)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                feed

                BottomDockView(model: model)
            }
        }
        // 748 pt of content + the ~32 pt transparent title bar = the 480×780 window.
        .frame(width: 480, height: 748)
        .background(TranslationHost(model: model))
        .background(WindowConfigurator(alwaysOnTop: model.alwaysOnTop))
        .animation(.easeOut(duration: 0.2), value: model.errorMessage)
        .preferredColorScheme(.dark)
    }

    private var feed: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        if model.entries.isEmpty && model.livePartial == nil {
                            Group {
                                if model.isRunning || model.isStarting {
                                    ListeningPlaceholderView(model: model)
                                } else {
                                    EmptyStateView(model: model)
                                }
                            }
                            .frame(minHeight: max(geometry.size.height - 24, 320))
                        } else {
                            ForEach(model.entries) { entry in
                                EntryCardView(
                                    entry: entry,
                                    isPlaying: model.speaker.speakingEntryID == entry.id,
                                    onRetry: { model.retryTranslation(entryID: entry.id) },
                                    onPlayTranslation: { model.playTranslation(for: entry) }
                                )
                                .id(entry.id)
                                .transition(.asymmetric(
                                    insertion: .move(edge: .bottom).combined(with: .opacity),
                                    removal: .opacity
                                ))
                            }

                            if let partial = model.livePartial {
                                LivePartialCardView(partial: partial)
                                    .id("live-\(partial.id.uuidString)")
                                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                            }

                            Color.clear
                                .frame(height: 1)
                                .id("feed-bottom")
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 6)
                    .padding(.bottom, 12)
                    .animation(.easeOut(duration: 0.24), value: model.entries.count)
                    .animation(.easeOut(duration: 0.2), value: model.livePartial?.id)
                }
                .onChange(of: model.feedScrollToken) { _, _ in
                    if model.feedScrollAnimated {
                        withAnimation(.easeOut(duration: 0.28)) {
                            proxy.scrollTo("feed-bottom", anchor: .bottom)
                        }
                    } else {
                        proxy.scrollTo("feed-bottom", anchor: .bottom)
                    }
                }
                .onChange(of: model.livePartial?.language) { _, _ in
                    proxy.scrollTo("feed-bottom", anchor: .bottom)
                }
            }
        }
    }
}

// MARK: - Background

struct BackgroundView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x0A1628), Color(hex: 0x08111E), Color(hex: 0x060C16)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Color(hex: 0x2CC9C4).opacity(0.20), .clear],
                center: UnitPoint(x: 0.08, y: 0.02),
                startRadius: 10,
                endRadius: 370
            )
            RadialGradient(
                colors: [Color(hex: 0xF2555D).opacity(0.13), .clear],
                center: UnitPoint(x: 0.96, y: 0.9),
                startRadius: 10,
                endRadius: 380
            )
            RadialGradient(
                colors: [Color(hex: 0x3B82F6).opacity(0.10), .clear],
                center: UnitPoint(x: 0.9, y: 0.22),
                startRadius: 10,
                endRadius: 300
            )
            LinearGradient(
                colors: [Color.white.opacity(0.055), .clear],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.14)
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Error banner

struct ErrorBanner: View {
    @Bindable var model: AppModel
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.warning)
                .padding(.top, 1)

            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.86))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 6)

            if model.permissionDenied {
                Button("Open Settings") {
                    model.openMicrophoneSettings()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.englishAccent)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Theme.englishAccent.opacity(0.14)))
                .overlay(Capsule().strokeBorder(Theme.englishAccent.opacity(0.35), lineWidth: 1))
            }

            Button {
                model.dismissError()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Dismiss")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color(hex: 0x3A1D24).opacity(0.88))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Theme.danger.opacity(0.32), lineWidth: 1)
        )
    }
}

// MARK: - Translation sessions

/// Invisible views that host the `.translationTask` fallback sessions — one per direction and
/// role (finals and previews) for the four language directions. They stay inert while the direct
/// (installed-pair) sessions are running and are armed by the watchdog only if a lane needs
/// SwiftUI-managed preparation (for example to download a missing language pack).
struct TranslationHost: View {
    let model: AppModel

    var body: some View {
        ZStack {
            Color.clear
                .frame(width: 1, height: 1)
                .translationTask(model.enToTrConfig) { session in
                    await model.translation.attach(.englishToTurkish, role: .finals, session: session)
                }

            Color.clear
                .frame(width: 1, height: 1)
                .translationTask(model.trToEnConfig) { session in
                    await model.translation.attach(.turkishToEnglish, role: .finals, session: session)
                }

            Color.clear
                .frame(width: 1, height: 1)
                .translationTask(model.enToIdConfig) { session in
                    await model.translation.attach(.englishToIndonesian, role: .finals, session: session)
                }

            Color.clear
                .frame(width: 1, height: 1)
                .translationTask(model.idToEnConfig) { session in
                    await model.translation.attach(.indonesianToEnglish, role: .finals, session: session)
                }

            Color.clear
                .frame(width: 1, height: 1)
                .translationTask(model.enToTrPreviewConfig) { session in
                    await model.translation.attach(.englishToTurkish, role: .previews, session: session)
                }

            Color.clear
                .frame(width: 1, height: 1)
                .translationTask(model.trToEnPreviewConfig) { session in
                    await model.translation.attach(.turkishToEnglish, role: .previews, session: session)
                }

            Color.clear
                .frame(width: 1, height: 1)
                .translationTask(model.enToIdPreviewConfig) { session in
                    await model.translation.attach(.englishToIndonesian, role: .previews, session: session)
                }

            Color.clear
                .frame(width: 1, height: 1)
                .translationTask(model.idToEnPreviewConfig) { session in
                    await model.translation.attach(.indonesianToEnglish, role: .previews, session: session)
                }
        }
        .frame(width: 1, height: 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Window styling

struct WindowConfigurator: NSViewRepresentable {
    var alwaysOnTop: Bool

    func makeNSView(context: Context) -> WindowProbeView {
        let view = WindowProbeView()
        view.onWindowChange = { window in
            guard let window else { return }
            WindowStyler.configure(window)
            WindowStyler.setAlwaysOnTop(alwaysOnTop, window: window)
        }
        return view
    }

    func updateNSView(_ nsView: WindowProbeView, context: Context) {
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }
            WindowStyler.setAlwaysOnTop(alwaysOnTop, window: window)
        }
    }
}

final class WindowProbeView: NSView {
    var onWindowChange: ((NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?(window)
    }
}

enum WindowStyler {
    private static let autosaveName = "KopruMainWindow"

    static func configure(_ window: NSWindow) {
        window.title = "Köprü"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.isOpaque = true
        window.backgroundColor = Theme.windowBackground
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.fullScreenAuxiliary)
        if !window.setFrameUsingName(autosaveName) {
            window.center()
        }
        window.setFrameAutosaveName(autosaveName)

        // The hidden title bar can leave the window 32 pt taller than the SwiftUI content;
        // pin it to the design size while keeping the restored top-left position.
        let targetSize = NSSize(width: 480, height: 780)
        if window.frame.size != targetSize {
            var frame = window.frame
            let top = frame.maxY
            frame.size = targetSize
            frame.origin.y = top - targetSize.height
            window.setFrame(frame, display: true)
        }
    }

    static func setAlwaysOnTop(_ onTop: Bool, window: NSWindow) {
        let target: NSWindow.Level = onTop ? .floating : .normal
        if window.level != target {
            window.level = target
        }
    }
}
