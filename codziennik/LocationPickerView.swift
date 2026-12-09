import SwiftUI

/// Miejsce pogody: bieżąca lokalizacja albo wyszukane miasto (Open-Meteo Geocoding).
struct LocationPickerView: View {
    let model: AppModel
    let style: BoardStyle

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var query = ""
    @State private var results: [WeatherClient.GeoResult] = []
    @State private var searching = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        model.useCurrent()
                        dismiss()
                    } label: {
                        HStack {
                            Image(systemName: "location")
                            Text(L10n.tr("location.useCurrent"))
                            Spacer()
                            if model.useCurrentLocation { Image(systemName: "checkmark") }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if model.locationStatus == .denied || model.locationStatus == .restricted {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L10n.tr("location.denied"))
                                .font(style.type.font(size: 13))
                            Button(L10n.tr("location.openSettings")) {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            }
                            .font(style.type.font(size: 13, weight: .semibold))
                        }
                    }
                } footer: {
                    Text(L10n.tr("location.privacy"))
                        .font(style.type.font(size: 12))
                }
                .listRowBackground(style.ink.opacity(0.05))

                Section {
                    if let manual = model.manualPlace {
                        Button {
                            model.useManual(manual)
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: "building.2")
                                Text(manual.name)
                                Spacer()
                                if !model.useCurrentLocation { Image(systemName: "checkmark") }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    ForEach(results) { result in
                        Button {
                            model.useManual(result.place)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.name)
                                Text(result.subtitle).font(style.type.font(size: 12)).opacity(0.7)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    if searching { ProgressView() }
                } header: {
                    Text(L10n.tr("location.city"))
                }
                .listRowBackground(style.ink.opacity(0.05))
            }
            .font(style.type.font(size: 16))
            .scrollContentBackground(.hidden)
            .background(style.paper)
            .searchable(text: $query, prompt: Text(L10n.tr("location.search")))
            .task(id: query) {
                let q = query.trimmingCharacters(in: .whitespaces)
                guard q.count >= 2 else { results = []; return }
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                searching = true
                results = (try? await WeatherClient.searchCities(q, language: L10n.code)) ?? []
                searching = false
            }
            .navigationTitle(L10n.tr("config.weather"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("done")) { dismiss() }
                }
            }
        }
        .foregroundStyle(style.ink)
        .tint(style.ink)
    }
}
