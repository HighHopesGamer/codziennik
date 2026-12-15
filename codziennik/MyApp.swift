import SwiftUI

@main struct MyApp: App {
    @Environment(\.openURL) private var openURL

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    // Stuknięcie na widgecie: wiadomość otwiera Safari, zegar – Zegar, pogoda – Pogodę.
                    if let target = DeepLink.target(from: url) { openURL(target) }
                }
        }
    }
}
