# codziennik – notatki dla Claude

Ogólne zasady (wygląd, języki, wydania, ASC) są w `~/.claude/CLAUDE.md`. Tu tylko to, co specyficzne dla tej aplikacji.

## Architektura
- Xcode 27, format `project.xcproj` z folderami synchronizowanymi. Targety: `codziennik`, `codziennikWidgetExtension`, `codziennikTests`. iOS 26+.
- `Shared/` należy do aplikacji i widgetu. Typy wspólne są `nonisolated` (aplikacja ma `SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`).
- App Group `group.com.bartoszholecko.codziennik`: ustawienia (`BoardSettings`) i cache `board-snapshot.json` (`SnapshotStore`).
- `Shared/Secrets.swift` jest w `.gitignore` (klucz API). Szablon: `Secrets.swift.example`. Repo jest publiczne – nigdy nie commituj klucza.
- Widok tablicy: `Shared/BoardView.swift` (układ 25/25/50, w poziomie kolumny). Bez linii między segmentami – życzenie użytkownika.
- Wybór tematów tylko w aplikacji; widget pokazuje tylko tablicę (zegar, pogoda, 3 tematy).
- Pogoda domyślnie dla bieżącej lokalizacji; współrzędne zaokrąglane do 0,01°.

## Serwer
- `server/` → `ubuntuserver:~/apps/codziennik` (rsync bez `.env` i `caddy/`, potem `docker compose up -d --build`).
- `server/caddy/` → `ubuntuserver:~/apps/caddy`. Po zmianie Caddyfile: `docker restart caddy` (rsync zmienia inode pliku).
- Publicznie tylko `https://78.9.239.191/codziennik/v1/*` (certyfikat Let's Encrypt na IP, profil shortlived). Reszta 404.
- Katalog 100 tematów: `server/app/catalog.py`; po zmianie `python3 -m app.catalog ../Shared/Topics.json` (w `server/`).
- API bez logów dostępu (`--no-access-log`) – polityka prywatności to obiecuje.

## Strony
- `docs/privacy.html` i `docs/support.html` – adresy wpisane w ASC, nie zmieniaj nazw.
