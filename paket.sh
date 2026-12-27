#!/bin/sh
# Baut FlipFinder-Paket.zip aus addon/, updater/ und modell/
set -e; cd "$(dirname "$0")"; t=$(mktemp -d); p="$t/FlipFinder-Paket"; mkdir -p "$p/FlipFinder"
cp addon/FlipFinder/FlipFinder.toc addon/FlipFinder/Core.lua addon/FlipFinder/UI.lua "$p/FlipFinder/"; cp updater/Data-leer.lua "$p/FlipFinder/Data.lua"
cp updater/updater.ps1 updater/Prices.cs updater/unsichtbar.js updater/Installieren.cmd updater/Updater-entfernen.cmd updater/LIESMICH.txt modell/model.txt modell/news.txt "$p/"
rm -f FlipFinder-Paket.zip; (cd "$t" && python3 -m zipfile -c paket.zip FlipFinder-Paket); mv "$t/paket.zip" FlipFinder-Paket.zip; rm -r "$t"
