#!/bin/sh
# Baut Market-Goblin.zip aus addon/, updater/ und modell/
set -e; cd "$(dirname "$0")"; t=$(mktemp -d); p="$t/Market-Goblin"; mkdir -p "$p/FlipFinder"
cp -r addon/FlipFinder/*.toc addon/FlipFinder/*.lua addon/FlipFinder/Media "$p/FlipFinder/"; cp updater/Data-leer.lua "$p/FlipFinder/Data.lua"
cp updater/updater.ps1 updater/Prices.cs updater/unsichtbar.js updater/Installieren.cmd updater/Updater-entfernen.cmd updater/LIESMICH.txt modell/model.txt modell/news.txt "$p/"
rm -f Market-Goblin.zip; (cd "$t" && python3 -m zipfile -c paket.zip Market-Goblin); mv "$t/paket.zip" Market-Goblin.zip; rm -r "$t"
