# Auktionshaus-Helfer für WoW: Forever

Addon und Windows-Updater, die zeigen, welche Items sich im Auktionshaus (EU) zum Flippen lohnen.
Data by Umbral Market: https://umbralmarket.com/forever

- `addon/FlipFinder`: das Addon. `Core.lua` rechnet, `UI.lua` zeichnet und spricht mit dem Auktionshaus. `/flip` öffnet es.
- `updater/`: lädt stündlich Preise, rechnet Prognosen (`Prices.cs`) und schreibt `Data.lua`.
- `modell/train.py`: lernt das Prognosemodell neu an und schreibt `model.txt` nur nach bestandener Prüfung.
- `modell/news.txt`: Meldungen aus Patchnotes und Hinweise zu Feiertagen, Format steht in der Datei.
- `paket.sh`: baut `Auktionshaus-Helfer.zip` zum Installieren.
- `index.html`: Web-App, `node update.js` füllt ihre Daten in `data/`.

Kursdaten gehören nicht in dieses Repository (Bedingungen der Preisquelle).
