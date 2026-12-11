import SwiftUI

/// Tablica na cały ekran (np. iPad na biurku): ekran nie wygasa, stuknięcie pokazuje przycisk zamknięcia.
struct FullScreenBoard: View {
    let model: AppModel
    let style: BoardStyle

    @Environment(\.dismiss) private var dismiss
    @State private var showChrome = true

    var body: some View {
        ZStack(alignment: .topTrailing) {
            style.paper.ignoresSafeArea()
            TimelineView(.everyMinute) { context in
                BoardView(snapshot: model.snapshot, date: context.date, topics: model.topics, style: style,
                          layout: model.layout, liveClock: false, offset: model.storyOffset)
            }
            .contentShape(.rect)
            .onTapGesture { withAnimation { showChrome.toggle() } }

            if showChrome {
                HStack(spacing: 12) {
                    chromeButton("arrow.clockwise", label: L10n.tr("refresh.next")) { model.showOtherStories() }
                    chromeButton("xmark", label: L10n.tr("fullscreen.close")) { dismiss() }
                }
                .padding(12)
                .transition(.opacity)
            }
        }
        .foregroundStyle(style.ink)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            Task {
                try? await Task.sleep(for: .seconds(3))
                withAnimation { showChrome = false }
            }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .task {
            // Odświeżanie danych co 10 minut, dopóki tablica jest otwarta.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(600))
                await model.refresh()
            }
        }
    }

    private func chromeButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(style.paper.opacity(0.9), in: .circle)
                .overlay(Circle().strokeBorder(style.ink.opacity(0.4), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
