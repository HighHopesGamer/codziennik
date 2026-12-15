# codziennik – notatki dla Claude

Ogólne zasady (wygląd, języki, wydania, ASC) są w `~/.claude/CLAUDE.md`. Tu tylko to, co specyficzne dla tej aplikacji.

## Architektura
- Xcode 27, format `project.xcproj` z folderami synchronizowanymi. Targety: `codziennik`, `codziennikWidgetExtension`, `codziennikTests`. iOS 26+.
- `Shared/` należy do aplikacji i widgetu. Typy wspólne są `nonisolated` (aplikacja ma `SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`).
- App Group `group.com.bartoszholecko.codziennik`: ustawienia (`BoardSettings`) i cache `board-snapshot.json` (`SnapshotStore`).
- Wiadomości: aplikacja i widget pobierają RSS same (`Shared/NewsEngine.swift`, `NewsText.swift`, `FeedParser.swift` – port `server/app/news.py` i `text.py`), tylko kanały trzech wybranych tematów. Bez serwera i bez klucza API.
- Katalog tematów + kanałów: `Shared/Topics.json` (w aplikacji) i `docs/catalog.json` (GitHub Pages, aplikacja sprawdza raz na dobę i bierze nowszy `version`). Repo jest publiczne – żadnych sekretów.
- Widok tablicy: `Shared/BoardView.swift` (układ 25/25/50, w poziomie kolumny). Bez linii między segmentami – życzenie użytkownika.
- Wybór tematów tylko w aplikacji; widget pokazuje tylko tablicę (zegar, pogoda, 3 tematy).
- Stuknięcie w zegar: adresów `clock-…` iOS nie otwiera obcym aplikacjom (sprawdzone na iPhonie), więc od iOS 27 użytkownik wybiera aplikację w „Edytuj widżet” (`SystemShortcut` + `RunSystemShortcutIntent`). Stuknięcie w pogodę: `codziennik://weather` → `weather://`.
- Archiwum osi czasu widgetu ma limit ok. 10 MB (sumują się style ekranu); po zmianach w widgecie zmierz je w symulatorze. Przy świeżych danych widget rysuje się z pamięci (`SnapshotStore.widgetMaxAge`).
- Pogoda domyślnie dla bieżącej lokalizacji; współrzędne zaokrąglane do 0,01°.

## Katalog kanałów (dawniej serwer)
- Źródło prawdy: `server/app/catalog.py` (kanały, tematy, słowa kluczowe). Po zmianie w `server/`:
  `python3 -m app.app_catalog SNAPSHOT.json ../Shared/Topics.json ../docs/catalog.json`
  (SNAPSHOT = zrzut wpisów do wyboru kanałów słów kluczowych; `-` zostawia poprzednie). Zmiana w `docs/catalog.json` dociera do aplikacji bez aktualizacji w App Store.
- Kanały muszą być https bez przekierowań na http (ATS) – sprawdź `curl -sIL`.
- Serwer usunięty 2026-12-10 (kontener i trasa w Caddy). `server/` zawiera już tylko katalog (`app/catalog.py`, `app/app_catalog.py`) i wzorcowy kod Pythona (`news.py`, `text.py`). `server/caddy/` → `ubuntuserver:~/apps/caddy` (obecnie wszystko 404).

## Strony
- `docs/privacy.html` i `docs/support.html` – adresy wpisane w ASC, nie zmieniaj nazw.
