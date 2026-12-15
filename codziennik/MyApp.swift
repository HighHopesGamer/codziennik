import SwiftUI

@main struct MyApp: App {
    @Environment(\.openURL) private var openURL
    @State private var showClockHelp = false

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    // Stuknięcie na widgecie: wiadomość otwiera Safari, pogoda – Pogodę,
                    // a zegar bez wybranej aplikacji – instrukcję.
                    if let target = DeepLink.target(from: url) { openURL(target) }
                    else if url == DeepLink.clockHelp { showClockHelp = true }
                }
                .alert(L10n.tr("clock.help.title"), isPresented: $showClockHelp) {
                    Button("OK") {}
                } message: {
                    Text(L10n.tr("clock.help.message"))
                }
        }
    }
}
