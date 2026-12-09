# codziennik

Spokojna tablica na iPhone'a i iPada w stylu e-ink / maszyny do pisania: zegar (25%), pogoda dla bieżącej lokalizacji (25%) i trzy tematy z polskich serwisów RSS (50%), wybierane spośród ponad 100 (m.in. okazje i promocje z Pepper). Strzałka odświeżania od razu pokazuje inne wiadomości. Widget (Duży, Bardzo duży, Średni) i tablica na cały ekran.

## Części

- `codziennik/` – aplikacja (wybór tematów, miejsca pogody, ustawienia, tablica pełnoekranowa)
- `codziennikWidget/` – widget WidgetKit
- `Shared/` – kod wspólny (widok tablicy, modele, klienci API, String Catalog pl/en/de)
- `codziennikTests/` – testy (Swift Testing)
- `server/` – API wiadomości (Python, FastAPI) + Caddy, działa na domowym serwerze w Dockerze
- `docs/` – GitHub Pages: polityka prywatności i wsparcie

## Uruchomienie

1. Skopiuj `Shared/Secrets.swift.example` do `Shared/Secrets.swift` i wpisz klucz API (ten sam co `API_KEY` w `server/.env`).
2. Otwórz `codziennik.xcodeproj` i uruchom schemat `codziennik`.

Testy:

```bash
xcodebuild -project codziennik.xcodeproj -scheme codziennik -destination 'platform=iOS Simulator,name=iPhone 17e' test
```

## Dane

- Wiadomości: publiczne kanały RSS polskich serwisów, zbierane przez `server/` co 15 minut.
- Pogoda: [Open-Meteo](https://open-meteo.com/) (CC BY 4.0), bez klucza.
