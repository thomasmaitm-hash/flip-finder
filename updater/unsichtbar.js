// Startet den Updater ohne Fenster (0 = unsichtbar)
var shell = new ActiveXObject("WScript.Shell");
var dir = WScript.ScriptFullName.replace(/[^\\]+$/, "");
WScript.Quit(shell.Run('powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + dir + 'updater.ps1"', 0, true));
