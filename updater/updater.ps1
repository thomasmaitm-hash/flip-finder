# Market Goblin Updater: lädt die EU-Preise und schreibt sie in das WoW-Addon.
# Preise: Data by Umbral Market (https://umbralmarket.com/forever)
param([switch]$Install, [switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$task = 'FlipFinder Updater'
$dir = Join-Path $env:LOCALAPPDATA 'FlipFinder'
$cfg = Join-Path $dir 'addon-ordner.txt'
$log = Join-Path $dir 'log.txt'
# Ablage für das täglich neu angelernte Modell und die Neuigkeiten (leer = mitgelieferte Dateien behalten).
# Von dort kommen nur diese zwei Datendateien, niemals Programmcode.
$source = 'https://raw.githubusercontent.com/thomasmaitm-hash/flip-finder/main/modell'

function Update-Files {
  if (-not $source) { return }
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
  foreach ($f in @(@('model.txt', '^F d1 '), @('news.txt', '^# Neuigkeiten'))) {
    $new = Join-Path $dir "$($f[0]).neu"
    try {
      Invoke-WebRequest -Uri "$source/$($f[0])" -OutFile $new -UseBasicParsing -TimeoutSec 60
      # nur übernehmen, wenn die Datei vollständig aussieht
      $first = Get-Content -LiteralPath $new -Encoding UTF8 -TotalCount 1; $last = Get-Content -LiteralPath $new -Encoding UTF8 -Tail 1
      if ($first -match $f[1] -and ($f[0] -ne 'model.txt' -or $last -eq '# Ende')) { Move-Item -LiteralPath $new -Destination (Join-Path $dir $f[0]) -Force }
    } catch { } # offline oder Ablage weg: die vorhandene Datei bleibt
    Remove-Item -LiteralPath $new -ErrorAction SilentlyContinue
  }
}

function Update-Prices {
  $addon = (Get-Content -LiteralPath $cfg -Encoding UTF8 -TotalCount 1).Trim()
  if (-not (Test-Path -LiteralPath (Join-Path $addon 'FlipFinder.toc'))) { throw "Das Addon liegt nicht mehr in $addon. Bitte neu installieren." }
  Update-Files
  Add-Type -Path (Join-Path $PSScriptRoot 'Prices.cs') -ReferencedAssemblies 'System.Web.Extensions', 'System.Core'
  [FlipFinder.Prices]::Update((Join-Path $addon 'Data.lua'), (Join-Path $dir 'model.txt'), (Join-Path $dir 'news.txt'))
}

function Find-Addons {
  $roots = @()
  foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft', 'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft') {
    $p = (Get-ItemProperty -Path $k -ErrorAction SilentlyContinue).InstallPath
    if ($p) { $p = $p.TrimEnd('\'); if ((Split-Path $p -Leaf) -like '_*_') { $p = Split-Path $p -Parent }; $roots += $p }
  }
  $roots += "${env:ProgramFiles(x86)}\World of Warcraft", "$env:ProgramFiles\World of Warcraft"
  $hits = @($roots | Select-Object -Unique | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { Get-ChildItem -LiteralPath $_ -Directory -Filter '_*_' } |
    ForEach-Object { Join-Path $_.FullName 'Interface\AddOns' } | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'FlipFinder\FlipFinder.toc') })
  if ($hits.Count -eq 1) { return $hits[0] }
  Write-Host 'Bitte den Ordner von WoW Forever auswählen (der Ordner, in dem "Interface" liegt).'
  Add-Type -AssemblyName System.Windows.Forms
  $d = New-Object System.Windows.Forms.FolderBrowserDialog
  $d.Description = 'Ordner von WoW Forever auswählen (darin liegt der Ordner "Interface")'
  if ($d.ShowDialog() -ne 'OK') { throw 'Abgebrochen, es wurde nichts installiert.' }
  $p = $d.SelectedPath.TrimEnd('\')
  if ((Split-Path $p -Leaf) -eq 'AddOns') { return $p }
  if ((Split-Path $p -Leaf) -eq 'Interface') { return (Join-Path $p 'AddOns') }
  if (-not (Test-Path -LiteralPath (Join-Path $p 'Interface')) -and -not (Get-ChildItem -LiteralPath $p -Filter 'Wow*.exe')) { throw "In $p liegt kein WoW. Bitte noch einmal starten und den richtigen Ordner wählen." }
  return (Join-Path $p 'Interface\AddOns')
}

if ($Uninstall) {
  Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
  foreach ($f in 'updater.ps1', 'Prices.cs', 'unsichtbar.js', 'model.txt', 'news.txt', 'addon-ordner.txt', 'log.txt') { Remove-Item -LiteralPath (Join-Path $dir $f) -ErrorAction SilentlyContinue }
  Write-Host 'Der Updater ist entfernt. Das Addon selbst bleibt installiert.'
  exit 0
}

if ($Install) {
  try {
    $addons = Find-Addons
    $target = Join-Path $addons 'FlipFinder'
    New-Item -ItemType Directory -Force -Path $dir, $target | Out-Null
    foreach ($f in 'FlipFinder.toc', 'Core.lua', 'Kit.lua', 'UI.lua', 'Tooltip.lua', 'Media') { Copy-Item -LiteralPath (Join-Path $PSScriptRoot "FlipFinder\$f") -Destination $target -Recurse -Force }
    # vorhandene Preise nicht durch die leere Startdatei ersetzen
    if (-not (Test-Path -LiteralPath (Join-Path $target 'Data.lua'))) { Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'FlipFinder\Data.lua') -Destination $target }
    foreach ($f in 'updater.ps1', 'Prices.cs', 'unsichtbar.js', 'model.txt', 'news.txt') { Copy-Item -LiteralPath (Join-Path $PSScriptRoot $f) -Destination $dir -Force }
    Get-ChildItem -LiteralPath $dir -File | Unblock-File
    Set-Content -LiteralPath $cfg -Value $target -Encoding UTF8
    Write-Host "Addon installiert in $target"
    Write-Host 'Preise werden geladen, das dauert etwa eine Minute ...'
    Write-Host (Update-Prices)
    # Stündlich; war der PC aus, wird der Lauf nachgeholt
    $action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument "//B //Nologo `"$(Join-Path $dir 'unsichtbar.js')`""
    $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddHours(1) -RepetitionInterval (New-TimeSpan -Hours 1) -RepetitionDuration (New-TimeSpan -Days 3650)
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -RunOnlyIfNetworkAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 15)
    Register-ScheduledTask -TaskName $task -Action $action -Trigger $trigger -Settings $settings -Description 'Lädt Auktionshaus-Preise für das WoW-Addon Market Goblin' -Force | Out-Null
    Write-Host 'Fertig. Die Preise werden ab jetzt stündlich im Hintergrund aktualisiert.' -ForegroundColor Green
    exit 0
  } catch { Write-Host "Fehler: $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
}

try { $msg = Update-Prices; $code = 0 } catch { $msg = "Fehler: $($_.Exception.Message)"; $code = 1 }
$old = @(if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Encoding UTF8 -Tail 49 })
Set-Content -LiteralPath $log -Encoding UTF8 -Value ($old + "$(Get-Date -Format 'yyyy-MM-dd HH:mm')  $msg")
Write-Host $msg
exit $code
