# Astra Getij voor Android

[Download de APK / Download the APK](downloads/Astra-Getij-Android.apk?raw=true) · [SHA-256](downloads/SHA256SUMS)

Download de APK op je telefoon en open hem vanuit Bestanden. Geef die app zo nodig toestemming om de APK te installeren. Vereist Android 8 of nieuwer. Deze lokaal ondertekende ontwikkelbuild is dezelfde versie die op de Pixel is geïnstalleerd; hij is niet via de Play Store uitgegeven.

Android-host voor de bestaande tweetalige webapp op https://rpg86x.github.io/astra-getij/. Internet en een recente Android System WebView zijn nodig. NL/EN, grafiek, animatie en informatiepaneel komen uit dezelfde website; de taalkeuze blijft in de lokale webopslag bewaard.

De app vraagt alleen internettoegang. Geen locatie, opslagtoegang of JavaScript/native bridge. Externe links openen in de browser. macOS-downloadlinks worden verborgen. Het scherm volgt je normale timeout; gebruik Schermtimer als je de kust langer wilt laten staan.

Alleen ter informatie, niet voor navigatie of zwemveiligheid. De bronnen en meettijden staan in het informatiepaneel. GitHub Pages of gegevensbronnen kunnen onbereikbaar zijn.

Build op Windows met Java en Android SDK 34: `powershell -ExecutionPolicy Bypass -File android/build.ps1`. Installeer `android/build/Astra-Getij-Android.apk` op je telefoon. Met `-Sdk` en `-Java` kun je de lokale gereedschappen aanwijzen.

Het buildscript vereist Android SDK-platform 34 en build-tools 34.0.0, plus een JDK van versie 11 of nieuwer. Gradle en npm zijn niet nodig. De lokale ontwikkelsleutel staat onder `android/build/local-debug.keystore`; bewaar die voor updates en houd hem privé. De sleutel en tijdelijke buildbestanden worden niet geüpload. Een build met een nieuwe sleutel kan de bestaande installatie niet bijwerken zonder die eerst te verwijderen.

## English

This Android app hosts the existing bilingual website. Download the APK and open it on Android 8 or newer to install. If Android asks, allow the file-opening app to install this APK. Internet and a recent Android System WebView are required: the app loads the live website rather than bundling an offline tide database.

The NL/EN controls, chart, animation and information panel come from the website. Language preference is saved locally. The only requested permission is internet access; there is no location, storage or microphone permission and no JavaScript/native bridge. External links open in your browser. The app follows your normal screen timeout.

For information only, not for navigation or swimming decisions. Check the information panel for data sources and observation timestamps. Website or data-source outages can affect readings.

Build on Windows with `powershell -ExecutionPolicy Bypass -File android/build.ps1`. Supply `-Sdk` and `-Java` for different Android SDK/JDK locations. Retain the local signing key privately for updates.

## Controle op de Pixel / Device verification

Op de Pixel zijn het laden van de live pagina, de klok, de kustweergave, NL/EN en het informatiepaneel gecontroleerd. De APK-handtekening is gecontroleerd. De testmodule staat onder `android/tests`.

Bouw eerst de app. Bouw de test met `-Root "$PWD\android\tests" -Name AstraTests`, kopieer de lokale app-signeersleutel naar `android/tests/build/local-debug.keystore` en bouw de test nogmaals. Installeer beide APK's via adb en voer `adb shell am instrument -w nl.rpg86x.astragetij.tests/.WebTest` uit. Verwijder daarna alleen de testmodule met `adb uninstall nl.rpg86x.astragetij.tests`.
