import SwiftUI

struct HeaderView: View {
    @Bindable var model: AppModel

    private var hasConversation: Bool {
        !model.entries.isEmpty || model.livePartial != nil
    }

    var body: some View {
        HStack(spacing: 11) {
            BrandMark(size: 36)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 7) {
                    Text("köprü")
                        .font(.kopruRounded(22, .bold))
                        .foregroundStyle(.white)
                        .kerning(-0.4)

                    if model.isRunning {
                        HStack(spacing: 3) {
                            PulsingDot(color: Theme.live, size: 4.5, animated: true)
                            Text("LIVE")
                                .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                                .kerning(0.8)
                                .foregroundStyle(Theme.live)
                        }
                        .padding(.leading, 2)
                        .padding(.trailing, 6)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.live.opacity(0.12)))
                        .overlay(Capsule().strokeBorder(Theme.live.opacity(0.3), lineWidth: 1))
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                    }
                }
                Text(
                    model.autoDetectLanguage
                    ? "Auto English ⇄ Türkçe / Bahasa Indonesia"
                    : "\(model.languagePairSummary) call translator"
                )
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(1)
                .truncationMode(.tail)
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                IconButton(
                    systemName: model.alwaysOnTop ? "pin.fill" : "pin",
                    active: model.alwaysOnTop,
                    help: model.alwaysOnTop ? "Stop keeping window on top (⇧⌘T)" : "Keep window on top (⇧⌘T)"
                ) {
                    model.alwaysOnTop.toggle()
                }

                IconButton(systemName: "trash", help: "Clear conversation (⇧⌘⌫)") {
                    withAnimation(.easeOut(duration: 0.2)) {
                        model.clearConversation()
                    }
                }
                .disabled(!hasConversation)
                .opacity(hasConversation ? 1 : 0.4)

                IconButton(
                    systemName: "gearshape.fill",
                    active: model.showSettings,
                    help: "Settings"
                ) {
                    model.refreshDevices()
                    model.showSettings.toggle()
                }
                .popover(isPresented: $model.showSettings, arrowEdge: .bottom) {
                    SettingsPopoverView(model: model)
                        .preferredColorScheme(.dark)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .animation(.easeOut(duration: 0.2), value: model.isRunning)
    }
}
