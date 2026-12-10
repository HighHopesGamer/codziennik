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
    @Binding var visual: VisualStyle
    @Binding var language: AppLanguage
    @Binding var palette: InkPalette
    @Binding var type: TypeStyle

    var body: some View {
        // Przewijanie tylko gdy treść się nie mieści (np. mały iPhone w poziomie).
        ScrollView {
        VStack(alignment: .leading, spacing: 4) {
            sectionHeader(L10n.tr("appearance"))
            ForEach(AppearanceMode.allCases) { option in
                optionRow(symbol: option.symbol, title: option.title, selected: option == mode) { mode = option }
            }

            sectionHeader(L10n.tr("style")).padding(.top, 6)
            ForEach(VisualStyle.allCases) { option in
                optionRow(symbol: option.symbol, title: option.title, selected: option == visual) { visual = option }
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

            if visual == .paper {
                sectionHeader(L10n.tr("type")).padding(.top, 6)
                menuRow(symbol: "textformat") {
                    Picker(selection: $type) {
                        ForEach(TypeStyle.paperCases) { Text($0.title).tag($0) }
                    } label: { Text(L10n.tr("type")) }
                }
            }

            sectionHeader(L10n.tr("widget.clear")).padding(.top, 6)
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "square.on.square.dashed")
                    .frame(width: 24)
                Text(L10n.tr("widget.clear.hint"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)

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
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 300)
    }

    private func optionRow(symbol: String, title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.25)) { action() }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 22)
                Text(title)
                Spacer(minLength: 16)
                if selected {
                    Image(systemName: "checkmark").font(.footnote.weight(.bold))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(.rect)
            .background(selected ? Color.primary.opacity(0.08) : .clear, in: .rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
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
