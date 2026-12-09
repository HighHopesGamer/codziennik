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
                          liveClock: false)
            }
            .contentShape(.rect)
            .onTapGesture { withAnimation { showChrome.toggle() } }

            if showChrome {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(style.paper.opacity(0.9), in: .circle)
                        .overlay(Circle().strokeBorder(style.ink.opacity(0.4), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .padding(12)
                .accessibilityLabel(L10n.tr("fullscreen.close"))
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
}
