import SwiftUI

@main struct MyApp: App {
    @Environment(\.openURL) private var openURL

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    // Stuknięcie w wiadomość na widgecie: otwieramy artykuł w Safari.
                    if let article = DeepLink.articleURL(from: url) { openURL(article) }
                }
        }
    }
}
