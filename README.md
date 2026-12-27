# Astra Getij

**[Download Android APK](android/downloads/Astra-Getij-Android.apk?raw=true) · [Android: installatie en bouwen / setup and build](android/README.md)**

**[Bekijk de kust](https://rpg86x.github.io/astra-getij/) · [View the coast in English](https://rpg86x.github.io/astra-getij/?lang=en) · [Download macOS 1.0](https://rpg86x.github.io/astra-getij/Downloads/Astra-Getij-1.0-macOS.zip) · [Gumroad ☕](https://urbantechmonk.gumroad.com/coffee)**

Volg de getijden bij Kijkduin, van de eerste ochtendgloed tot de lichten op de pier. Bekijk wanneer het water weer keert, hoe hard het waait en hoe hoog de golven op zee zijn.

Watch the tide at Kijkduin from first light to the glow of the pier at night. See when the tide turns, how hard the wind is blowing and how high the waves are offshore.

![Astra Getij bij nacht met vloed, een getijcurve en weergegevens / Night view with a rising tide, water level chart and sea weather](assets/preview.png)

*Voorbeeld uit de Mac-app. De waarden horen bij het moment van de opname. · Example from the Mac app. The readings reflect the time of capture.*

## Nederlands

**[Open de webversie](https://rpg86x.github.io/astra-getij/)** of pak de [Mac-download](https://rpg86x.github.io/astra-getij/Downloads/Astra-Getij-1.0-macOS.zip) uit. Open `Astra Getij.app` voor de animatie of installeer `Astra Getij.saver` als schermbeveiliging. De app start in het Nederlands en onthoudt je taalkeuze. De schermbeveiliging heeft een eigen taalinstelling.

De download is voor macOS 13+ op Apple Silicon en Intel. De bestanden zijn lokaal ondertekend en niet door Apple genotariseerd. macOS kan ze blokkeren.

**Lees de grafiek** — De doorgetrokken lijn toont metingen en de stippellijn de verwachting voor Scheveningen. De waterstand staat in cm ten opzichte van NAP. De klok volgt de Nederlandse zomer- en wintertijd. Druk op **I** voor de meettijden. Is de waterstandsmeting ouder dan 40 minuten? Dan zie je een verwachting of een lege waarde.

**Alleen ter informatie.** De golfhoogte op zee kan afwijken van de branding. Gebruik de animatie niet voor navigatie of om te bepalen of zwemmen veilig is.

## English

**[Open the web version](https://rpg86x.github.io/astra-getij/?lang=en)** or unzip the [Mac download](https://rpg86x.github.io/astra-getij/Downloads/Astra-Getij-1.0-macOS.zip). Open `Astra Getij.app` for the animation or install `Astra Getij.saver` as a screen saver. The app starts in Dutch. Press **T** for English. It remembers your choice. The screen saver has its own language setting.

The download targets macOS 13+ on Apple Silicon and Intel. The files are ad hoc signed and have not been notarized by Apple. macOS may block them.

**Read the chart** — The solid line shows observations. The dotted line shows the forecast for Scheveningen. Water levels are in centimetres relative to NAP, the Dutch vertical datum. Times use Europe/Amsterdam, including daylight saving time. Press **I** for timestamps. After 40 minutes the latest water level reading gives way to a forecast if available. Otherwise the value stays blank.

**For information only.** Offshore wave heights may differ from the surf at the beach. Do not rely on the animation for navigation or swimming decisions.

## Bediening / Controls

| | Nederlands | English |
| --- | --- | --- |
| **I** | Kustgegevens | Coastal data |
| **T** | Wissel van taal | Switch languages |
| **R** | Gegevens verversen | Refresh data |
| **F** · web | Volledig scherm | Full screen |
| **P** · web | Animatie pauzeren of hervatten | Pause or resume animation |
| **Esc** · Mac | Info sluiten of app afsluiten | Close the panel or quit |
| **D** · Mac Info | [Vrijwillig doneren](https://urbantechmonk.gumroad.com/coffee) | [Optional donation](https://urbantechmonk.gumroad.com/coffee) |

## Gegevens / Data

| Gegeven / Field | Bron / Source |
| --- | --- |
| Getij en waterstand / Tides and water levels | Scheveningen · [Rijkswaterstaat Waterinfo](https://waterinfo.rws.nl/) · [Hydro Meteo Centrum](https://waterberichtgeving.rws.nl/dynamisch/hmc-api/hmc-api.html) |
| Wind | Hoek van Holland · Lage Licht · [Rijkswaterstaat](https://rijkswaterstaatdata.nl/waterdata/) |
| Golven en zeetemperatuur / Waves and sea temperature | Hollandse Kust Zuid · [Rijkswaterstaat](https://waterinfo.rws.nl/) |
| Weer en aanvullende modelwaarden / Weather and fallback estimates | [Open-Meteo](https://open-meteo.com/) · [Marine API](https://open-meteo.com/en/docs/marine-weather-api) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |

GitHub Actions probeert elke 15 minuten de getijgegevens op de [tak `readings`](https://github.com/rpg86x/astra-getij/tree/readings) te vernieuwen. Dat kan vertraging oplopen. De website vraagt daarnaast rechtstreeks metingen op via de WFS van Rijkswaterstaat en modelgegevens bij Open-Meteo. De Mac-app haalt gegevens zelf op.

GitHub Actions is scheduled to refresh the [`readings` branch](https://github.com/rpg86x/astra-getij/tree/readings) every 15 minutes. Updates can be delayed. The website also requests observations directly from the Rijkswaterstaat WFS and model data from Open-Meteo. The Mac app fetches its own data.

## Zelf bouwen / Development

Begin in de [projectmap](https://github.com/rpg86x/astra-getij). De Mac-build vereist Python 3 en de Command Line Tools van Apple.

Run these commands from the [repository](https://github.com/rpg86x/astra-getij) root. The Mac build requires Python 3 and Apple’s Command Line Tools.

**Website** · [localhost:8000](http://localhost:8000/)

```sh
python3 -m http.server 8000 --bind 127.0.0.1
```

**macOS** · Universal ZIP + SHA-256

```sh
./macOS/build.sh build
(cd build && shasum -a 256 -c SHA256SUMS)
```

[Controlegetal van de download / Download checksum](Downloads/SHA256SUMS) · [Handleiding / User guide](macOS/Lees%20mij%20-%20Read%20me.txt)
