#!/bin/sh
# Baut Auktionshaus-Helfer.zip aus addon/, updater/ und modell/
set -e; cd "$(dirname "$0")"; t=$(mktemp -d); p="$t/Auktionshaus-Helfer"; mkdir -p "$p/FlipFinder"
cp addon/FlipFinder/FlipFinder.toc addon/FlipFinder/Core.lua addon/FlipFinder/UI.lua "$p/FlipFinder/"; cp updater/Data-leer.lua "$p/FlipFinder/Data.lua"
cp updater/updater.ps1 updater/Prices.cs updater/unsichtbar.js updater/Installieren.cmd updater/Updater-entfernen.cmd updater/LIESMICH.txt modell/model.txt modell/news.txt "$p/"
rm -f Auktionshaus-Helfer.zip; (cd "$t" && python3 -m zipfile -c paket.zip Auktionshaus-Helfer); mv "$t/paket.zip" Auktionshaus-Helfer.zip; rm -r "$t"
