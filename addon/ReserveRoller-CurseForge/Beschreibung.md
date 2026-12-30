# Reserve Roller

**Companion addon for LootReserve.** It rolls for everyone who reserved an item, announces the result in raid chat and hands the item to the winner via master loot. Everything nobody reserved is handled from one small window.

> **Language note:** the interface and all raid messages are available in **English and German**. Switch under "More" or with `/srloot language en`.

## What it does

**Reserved items, automatically**
- Reads the reserves from your running LootReserve session.
- When you open the loot, your character does one visible `/roll 100` per reserver, in turn. Nobody else has to roll.
- Results go to raid chat, ties are rerolled, and the winner gets the item via master loot.
- Only one reserver present? They get the item without a roll.
- Prefer real rolls? Untick "Automatic rolling" and the reservers roll themselves. Rolls from players without a reserve are listed separately, and you assign with a click.
- Reservers who are offline or not eligible for the loot are named and skipped.

**Unreserved items, one click**
- Post an item to the raid with one click.
- Rolls are collected live, split into main spec (`/roll 100`) and off spec (`/roll 99`).
- A roll timer (30 seconds by default) counts down and announces when time is up. Late rolls are marked.
- Assign the item with a button.
- Nobody rolled? Send it straight to your chosen enchanter, or to the backup if the enchanter is not in the raid.

**Loot history**
- Lists every drop per raid, whether it was handed out automatically or by hand, with winner, roll and time.
- Filter by reserved, unreserved and not yet handed out. The last 20 raids are kept.

**Optional bad luck bonus (off by default)**
- +10 for each lost roll on the same reserved item in the same raid instance, up to +50. Winning resets it.
- Can be switched off at any time, for example for runs with random players. While off, it is neither applied nor counted.
- Several master looters can share one bonus list. It syncs only between players who added each other.
- Bonuses can be corrected by hand, exported and imported.

**Test mode**
- `/srloot test` runs through everything on your own, without a raid and without giving out loot.

## Requirements
- [LootReserve](https://www.curseforge.com/projects/390790)
- You are the master looter and host the LootReserve session on the same character.
- Reservations must be closed in LootReserve before you open the loot.

Other raid members do not need this addon.

## Commands
| Command | Effect |
|---|---|
| `/srloot` | Status and list of commands |
| `/srloot window` | Open or close the window |
| `/srloot log` | Open the loot history |
| `/srloot test` | Start or stop the test mode |
| `/srloot on`, `/srloot off` | Automatic rolling on or off |
| `/srloot list` | Show all reserves in your own chat |
| `/srloot bonus` | Open the bonus page |
| `/srloot icon` | Show or hide the minimap button |

## Good to know
This is a beta. Please try the test mode first and keep an eye on the first real raid.

Reserve Roller is an independent project and is not affiliated with LootReserve or Blizzard Entertainment.

---

# Deutsch

**Zusatz-Addon für LootReserve.** Es würfelt für alle, die ein Item reserviert haben, sagt das Ergebnis im Raidchat an und gibt das Item per Plündermeister an den Gewinner. Alles, was niemand reserviert hat, vergibst du über ein kleines Fenster.

## Funktionen

**Reservierte Items, automatisch**
- Liest die Reserven aus deiner laufenden LootReserve-Sitzung.
- Öffnest du die Beute, würfelt dein Charakter der Reihe nach für jeden Reservierer ein sichtbares `/roll 100`. Sonst muss niemand würfeln.
- Die Ergebnisse stehen im Raidchat, bei Gleichstand wird neu gewürfelt, und der Gewinner bekommt das Item per Plündermeister.
- Ist nur ein Reservierer da, bekommt er das Item ohne Wurf.
- Lieber selbst würfeln lassen? Haken bei „Automatisch würfeln“ weg, dann würfeln die Reservierer selbst. Würfe ohne Reserve stehen getrennt darunter, und du vergibst per Klick.
- Wer offline ist oder keinen Anspruch auf die Beute hat, wird genannt und übersprungen.

**Nicht reservierte Items, mit einem Klick**
- Item mit einem Klick im Raid posten.
- Die Würfe erscheinen live, getrennt nach Mainspec (`/roll 100`) und Offspec (`/roll 99`).
- Eine Würfelzeit (anfangs 30 Sekunden) läuft herunter und wird im Raid angesagt. Zu späte Würfe sind markiert.
- Zuteilen per Knopf.
- Niemand hat gewürfelt? Dann geht das Item direkt an deinen Entzauberer oder an den Ersatz, wenn er nicht im Raid ist.

**Verlauf**
- Zeigt je Raid alle Drops, automatisch und von Hand vergebene, mit Gewinner, Wurf und Uhrzeit.
- Filter für reserviert, frei und noch offen. Die letzten 20 Raids bleiben gespeichert.

**Bad-Luck-Bonus (freiwillig, anfangs aus)**
- +10 für jeden verlorenen Wurf auf dasselbe reservierte Item im selben Schlachtzug, höchstens +50. Ein Gewinn setzt ihn zurück.
- Jederzeit abschaltbar, zum Beispiel wenn Randoms dabei sind. Dann zählt er nicht und es wird nichts mitgezählt.
- Mehrere Plündermeister können sich eine Liste teilen. Abgeglichen wird nur zwischen Leuten, die sich gegenseitig eingetragen haben.
- Boni lassen sich von Hand korrigieren, exportieren und importieren.

**Testlauf**
- Mit `/srloot test` spielst du alles allein durch, ohne Raid und ohne dass Beute verteilt wird.

## Voraussetzungen
- [LootReserve](https://www.curseforge.com/projects/390790)
- Du bist Plündermeister, und die LootReserve-Sitzung läuft auf demselben Charakter.
- Die Reservierung muss in LootReserve beendet sein, bevor du die Beute öffnest.

Die anderen im Raid brauchen das Addon nicht.

## Gut zu wissen
Das ist eine Beta. Probiere zuerst den Testlauf aus und schau beim ersten echten Raid genau hin.
