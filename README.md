<p align="center"><img src="docs/logo.png" width="128" alt="Orbit"></p>

# Orbit

Wszystkie moje aplikacje na Maca w jednym miejscu — w pasku menu.

## Co robi

- Pokazuje **Sift**, **Lumen**, **Period**, **Flurry** i **Ferry**: która jest zainstalowana, w jakiej wersji i czy działa.
- **Instaluje** brakujące aplikacje jednym kliknięciem (z wydań na GitHubie).
- **Aktualizuje** — pojedynczo albo wszystkie naraz. Działającą aplikację zamyka, podmienia i uruchamia ponownie.
- **Uruchamia i zamyka** aplikacje; prawy przycisk → „Pokaż w Finderze”, strona wydania.
- Sprawdza wersje co 6 godzin; sam też się aktualizuje.

## Bezpieczeństwo

- Pobiera tylko z GitHuba po HTTPS.
- Przed instalacją sprawdza identyfikator aplikacji, numer wersji i podpis (`codesign --verify --deep --strict`).
- Stara wersja trafia do Kosza — można ją przywrócić.
- Bez telemetrii. Łączy się wyłącznie z publicznym API GitHuba.

## Instalacja (ze źródeł)

```bash
git clone https://github.com/gaddlyfr/Orbit.git
cd Orbit
./scripts/install.sh
```

Wymaga macOS 14+ i Xcode (XcodeGen skrypt zainstaluje przez Homebrew).

## Dla programistów

```bash
./scripts/check.sh                       # xcodegen + build + testy
python3 -I scripts/update_strings.py     # tłumaczenia (PL/EN)
swift scripts/generate_icon.swift Orbit/Resources/Assets.xcassets/AppIcon.appiconset
```

## Licencja

MIT — zobacz [LICENSE](LICENSE).
