import SwiftUI

/// Wybór układu tablicy: trzy karty z małym, schematycznym podglądem.
struct LayoutPicker: View {
    let selected: BoardLayout
    let style: BoardStyle
    let onSelect: (BoardLayout) -> Void

    var body: some View {
        HStack(spacing: 10) {
            ForEach(BoardLayout.allCases) { layout in
                let isOn = layout == selected
                Button { onSelect(layout) } label: {
                    VStack(spacing: 8) {
                        LayoutThumbnail(layout: layout, ink: style.ink)
                            .frame(width: 54, height: 66)
                        Text(layout.title)
                            .font(style.type.font(size: 12, weight: isOn ? .semibold : .regular))
                            .multilineTextAlignment(.center)
                            .lineLimit(2, reservesSpace: true)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity)
                    .background(style.ink.opacity(isOn ? 0.12 : 0.05), in: .rect(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(style.ink.opacity(isOn ? 0.7 : 0), lineWidth: 1.5)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(layout.title)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

/// Miniatura układu: zegar (duża kreska), pogoda (kółko + kreska), wiadomości (krótkie linie).
struct LayoutThumbnail: View {
    let layout: BoardLayout
    let ink: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if layout.showsClock {
                Capsule().fill(ink.opacity(0.85))
                    .frame(width: 30, height: 7)
                    .frame(maxWidth: .infinity)
            }
            if layout.showsWeather {
                HStack(spacing: 3) {
                    Circle().fill(ink.opacity(0.6)).frame(width: 7, height: 7)
                    Capsule().fill(ink.opacity(0.45)).frame(width: 20, height: 4)
                }
                .frame(maxWidth: .infinity)
            }
            ForEach(0..<layout.newsCount, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 2) {
                    Capsule().fill(ink.opacity(0.7)).frame(height: 3)
                    Capsule().fill(ink.opacity(0.35)).frame(width: 28, height: 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay {
            RoundedRectangle(cornerRadius: 7).strokeBorder(ink.opacity(0.35), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}
