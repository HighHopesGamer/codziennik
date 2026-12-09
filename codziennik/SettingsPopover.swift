import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

extension AppearanceMode {
    /// Ustawia tryb dla całych okien aplikacji (także pasek statusu i pop-upy).
    func apply() {
        #if canImport(UIKit)
        let style: UIUserInterfaceStyle = switch self {
        case .automatic: .unspecified
        case .light: .light
        case .dark: .dark
        }
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows { window.overrideUserInterfaceStyle = style }
        }
        #endif
    }
}

/// Mały, półprzezroczysty pop-up pod zębatką: wygląd, język, paleta, krój pisma, polityka prywatności.
struct SettingsPopover: View {
    @Binding var mode: AppearanceMode
    @Binding var language: AppLanguage
    @Binding var palette: InkPalette
    @Binding var type: TypeStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionHeader(L10n.tr("appearance"))
            ForEach(AppearanceMode.allCases) { option in
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { mode = option }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: option.symbol).frame(width: 22)
                        Text(option.title)
                        Spacer(minLength: 16)
                        if option == mode {
                            Image(systemName: "checkmark").font(.footnote.weight(.bold))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .contentShape(.rect)
                    .background(option == mode ? Color.primary.opacity(0.08) : .clear, in: .rect(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == mode ? .isSelected : [])
            }

            sectionHeader(L10n.tr("language")).padding(.top, 6)
            menuRow(symbol: "globe") {
                Picker(selection: $language) {
                    ForEach(AppLanguage.allCases) { Text($0.displayName).tag($0) }
                } label: { Text(L10n.tr("language")) }
            }

            sectionHeader(L10n.tr("palette")).padding(.top, 6)
            menuRow(symbol: "paintpalette") {
                Picker(selection: $palette) {
                    ForEach(InkPalette.allCases) { Text($0.title).tag($0) }
                } label: { Text(L10n.tr("palette")) }
            }

            sectionHeader(L10n.tr("type")).padding(.top, 6)
            menuRow(symbol: "textformat") {
                Picker(selection: $type) {
                    ForEach(TypeStyle.allCases) { Text($0.title).tag($0) }
                } label: { Text(L10n.tr("type")) }
            }

            Divider().padding(.vertical, 6)

            Link(destination: AppLinks.privacyPolicy) {
                HStack(spacing: 12) {
                    Image(systemName: "hand.raised").frame(width: 22)
                    Text(L10n.tr("privacy"))
                    Spacer(minLength: 8)
                    Image(systemName: "arrow.up.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .frame(width: 300)
    }

    private func menuRow<P: View>(symbol: String, @ViewBuilder picker: () -> P) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .frame(width: 22)
                .padding(.leading, 12)
                .accessibilityHidden(true)
            picker()
                .pickerStyle(.menu)
                .tint(.primary)
                .labelsHidden()
            Spacer(minLength: 0)
        }
        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 10))
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 2)
    }
}
