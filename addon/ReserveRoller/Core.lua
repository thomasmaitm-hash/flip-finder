-- Reserve Roller: würfelt für die Reservierer aus LootReserve und verteilt das Item per Plündermeister.
-- Ansage des Gewinners, Verlauf und Austragen der Reserve übernimmt LootReserve selbst.
local _, NS = ...
local LR = LootReserve
local S = LR.Server
local NOT_ROLLED = LR.Constants.RollType.NotRolled
local ROLL_TIMEOUT, GIVE_RETRY, GIVE_TIMEOUT, OWED_DAYS = 4, 2, 6, 1
local RESULT_STAYS = 8 -- Sekunden, die das Ergebnis nach dem Schließen der Beute sichtbar bleibt
local TEST_PACE = 0.7 -- Sekunden je Wurf im Testlauf
local LOAD_WAIT, LOAD_TRIES = 0.3, 10 -- Warten auf Items, die das Spiel noch nicht geladen hat

local db
local slots = {}      -- [Lootplatz] = { id, link, key } vom Öffnen des Fensters
local skipped = {}    -- Items, die bei diesem Öffnen nicht verteilt werden
local auto = {}       -- reservierte Items der offenen Beute für die Anzeige, siehe NS.AutoItems
local looting, job, waiting
local localRolls = false -- true, sobald /roll-Ergebnisse nicht lesbar sind
local Next

local function Print(msg) print("|cff66ccffReserve Roller:|r " .. msg) end
-- Farben sind im Raidchat nicht möglich, Raidsymbole schon. Jede Art von Ansage hat ihr eigenes.
local MARK = { roll = "{rt6} ", free = "{rt2} ", win = "{rt1} ", enchant = "{rt3} ", fail = "{rt7} " }
local ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%1:0|t"
local function Say(msg, kind)
  msg = (MARK[kind] or "") .. msg
  if NS.test then return Print("|cffffd200[Test]|r " .. msg:gsub("{rt(%d)}", ICON)) end -- im Test geht nichts in den Raid
  LR:SendChatMessage(msg, "RAID") -- in einer Gruppe ohne Raid nimmt LootReserve den Gruppenchat
end
local function Secret(v) return issecretvalue and issecretvalue(v) end

-- ---------- LootReserve auslesen ----------
local function Reservers(id)
  local s = S.CurrentSession
  if not s then return end
  local r = s.ItemReserves[id]
  if not r and S.ReservableRewardIDs[id] then
    id = LR.Data:GetToken(id)
    r = id and s.ItemReserves[id]
  end
  if r and #r.Players > 0 then return r.Players, id end
end

-- Teilt die Reservierer in anwesende und fehlende. Mehrfache Reserven ergeben mehrere Würfe,
-- wenn das in LootReserve so eingestellt ist.
local function Eligible(players, slot)
  local cands, any = {}, false
  if slot then
    for i = 1, MAX_RAID_MEMBERS or 40 do
      local c = GetMasterLootCandidate(slot, i)
      if c then cands[LR:Player(c)] = true; any = true end
    end
  end
  local here, away, seen = {}, {}, {}
  for _, p in ipairs(players) do
    local ok = LR:IsPlayerOnline(p) and (not any or cands[LR:Player(p)])
    if ok and (S.Settings.AllowMultipleRollsOnReserves or not seen[p]) then
      here[#here + 1] = p
    elseif not ok and not seen[p] then
      away[#away + 1] = p
    end
    seen[p] = true
  end
  return here, away
end

-- ---------- Würfeln ----------
-- Würfelt der Reihe nach je Eintrag ein echtes /roll 1-100, damit der Raid mitlesen kann.
-- progress(i, Wurf) meldet jeden Wurf sofort.
local function RollFor(entries, cb, progress)
  local rolls, i, test = {}, 0, NS.test
  local function step(value)
    if value then rolls[i] = value; progress(i, value) end
    i = i + 1
    if i > #entries then waiting = nil; return cb(rolls) end
    if test then
      return C_Timer.After(TEST_PACE, function() if NS.test == test then step(math.random(1, 100)) end end)
    end
    if localRolls or not RandomRoll then return step(math.random(1, 100)) end
    local token = {}
    waiting = { token = token, step = step }
    C_Timer.After(i == 1 and 0.5 or 0.3, function()
      if waiting and waiting.token == token then waiting.armed = true; RandomRoll(1, 100) end
    end)
    C_Timer.After(ROLL_TIMEOUT, function()
      if waiting and waiting.token == token then
        localRolls, waiting = true, nil
        Say("/roll ist gerade nicht lesbar, die restlichen Würfe macht das Addon.")
        step(math.random(1, 100))
      end
    end)
  end
  step()
end

local rollPattern = LR:FormatToRegexp(RANDOM_ROLL_RESULT)
local function OnSystemMessage(text)
  if not waiting or not waiting.armed or Secret(text) then return end
  local who, roll, min, max = text:match(rollPattern)
  if not who or tonumber(min) ~= 1 or tonumber(max) ~= 100 then return end
  if who ~= UnitName("player") and not LR:IsMe(who) then return end
  local w = waiting
  waiting = nil
  w.step(tonumber(roll))
  return true
end

local function Bonus(player, id)
  local m = S.CurrentSession and S.CurrentSession.Members[player]
  return (m and m.RollBonus and m.RollBonus[id] or 0) + NS.LuckBonus(player, id)
end

-- "Anna 60 (40+20)", ohne Bonus nur "Anna 40"
local function RollText(r)
  if r.bonus == 0 then return tostring(r.total) end
  return ("%d (%d%s%d)"):format(r.total, r.roll, r.bonus > 0 and "+" or "-", math.abs(r.bonus))
end

local function Numbered(names)
  local list = {}
  for i, p in ipairs(names) do list[i] = i .. ". " .. p end
  return table.concat(list, ", ")
end

local function Missing(away)
  return away and #away > 0 and " (nicht da: " .. table.concat(away, ", ") .. ")" or ""
end

local function SaySole(link, player, away)
  Say(("%s geht an >> %s <<, einzige Reserve%s"):format(link, player, Missing(away)), "win")
end

-- Liefert den Gewinner und die Würfe der entscheidenden Runde: { Spieler = { Wurf, ... } }
-- view ist der Eintrag für die Anzeige: state, rolls = { { player, roll, bonus, total }, ... }, away
local function Decide(entries, id, link, valid, cb, view, tie)
  view.state, view.tie, view.rolls = "roll", tie, {}
  for i, p in ipairs(entries) do view.rolls[i] = { player = p } end
  if not tie then Say(("%s: Ich würfle für %s%s"):format(link, Numbered(entries), Missing(view.away)), "roll") end
  NS.Render()
  RollFor(entries, function(rolls)
    if not valid() then return end
    local best
    for _, r in ipairs(view.rolls) do if not best or r.total > best then best = r.total end end
    local top, seen, result, rest = {}, {}, {}, {}
    for _, r in ipairs(view.rolls) do
      local p = r.player
      result[p] = result[p] or {}
      if r.total < best then
        table.insert(result[p], r.total)
        rest[#rest + 1] = r
      elseif not seen[p] then -- derselbe Höchstwurf eines Spielers zählt nur einmal
        seen[p] = r
        top[#top + 1] = p
        table.insert(result[p], r.total)
      end
    end
    table.sort(rest, function(x, y)
      if x.total ~= y.total then return x.total > y.total end
      return x.player < y.player
    end)
    local others = {}
    for i, r in ipairs(rest) do others[i] = r.player .. " " .. RollText(r) end
    others = #others > 0 and ". Weitere: " .. table.concat(others, ", ") or ""
    if #top > 1 then
      Say(("%s: Gleichstand mit %d, neuer Wurf für %s%s"):format(link, best, Numbered(top), others), "roll")
      return Decide(top, id, link, valid, cb, view, true)
    end
    Say(("%s geht an >> %s << mit %s%s"):format(link, top[1], RollText(seen[top[1]]), others), "win")
    cb(top[1], result)
  end, function(i, value)
    local r = view.rolls[i]
    r.roll, r.bonus = value, tie and 0 or Bonus(r.player, id) -- beim Stechen zählt nur noch der Wurf
    r.total = r.roll + r.bonus
    NS.Render()
  end)
end

-- ---------- Verteilen ----------
local function CanRun(quiet)
  local why
  if not db.on then return false end
  if not (LR:IsLootMethodMasterLooter() and IsMasterLooter()) then return false end
  if not S.CurrentSession then return false end
  if S.CurrentSession.AcceptingReserves then
    why = "In LootReserve kann noch reserviert werden. Beende dort erst die Reservierung und öffne die Beute dann erneut."
  end
  if why and not quiet then Print(why) end
  return not why
end

local function Finish(j)
  if job == j then job = nil end
  C_Timer.After(0.3, function() Next(); NS.Refresh() end)
end

-- Entfernt den Eintrag aus der Anzeige
local function DropView(view)
  for i, v in ipairs(auto) do if v == view then table.remove(auto, i); return end end
end

local function GiveUp(j, why)
  skipped[j.key] = true
  if db.owed[j.key] then j.view.state = "fail" else DropView(j.view) end
  Say(j.link .. ": " .. why, "fail")
  Finish(j)
end

local function GiveDirect(slot, player)
  for i = 1, MAX_RAID_MEMBERS or 40 do
    local c = GetMasterLootCandidate(slot, i)
    if c and LR:IsSamePlayer(c, player) then GiveMasterLoot(slot, i); return end
  end
end

local function WatchDelivery(j)
  C_Timer.After(GIVE_RETRY, function()
    if job == j and looting then GiveDirect(j.slot, j.winner) end
  end)
  C_Timer.After(GIVE_TIMEOUT, function()
    if job == j then
      GiveUp(j, "ging nicht an " .. j.winner .. " (zu weit weg oder Taschen voll?). Beim nächsten Öffnen der Beute versuche ich es ohne neuen Wurf noch einmal.")
    end
  end)
end

local function Remember(j)
  db.owed[j.key] = db.owed[j.key] or {}
  table.insert(db.owed[j.key], { winner = j.winner, roll = j.roll, link = j.link, time = time() })
end

-- Trägt die Würfe als laufenden Roll in LootReserve ein und schließt ihn dort ab.
local function Award(j, rolls, sole)
  if not sole then j.roll = math.max(unpack(rolls[j.winner])) end
  Remember(j)
  S.RequestedRoll = { Item = j.item, StartTime = time(), Players = rolls }
  S.SaveProfile.RequestedRoll = S.RequestedRoll
  WatchDelivery(j)
  j.view.state, j.view.winner, j.view.roll = "give", j.winner, j.roll
  NS.Render()
  -- Den Gewinner hat das Addon schon angesagt. LootReserve soll ihn nicht noch einmal auf Englisch posten,
  -- aber weiter an alle melden, die LootReserve haben. Mit Gildenansage läuft es dort wie gewohnt.
  local silent = not S.Settings.ChatAnnounceWinToGuild
  if silent and sole then
    LR.Comm:SendWinner(j.winner, j.item, { j.winner }, {})
  elseif silent then
    local best, winners, losers = S:GetWinningRollAndPlayers(S.RequestedRoll)
    if winners then LR.Comm:BroadcastWinner(j.item, winners, losers, best, nil, LR.Constants.WonRollPhase.Reserve) end
  end
  S:FinishRollRequest(j.item, sole, silent)
  if job == j and not S.Settings.RollMasterLoot then S:MasterLootItem(j.item, j.winner) end
end

local function Start(slot, info)
  local j = { slot = slot, id = info.id, link = info.link, key = info.key, item = LR.ItemCache:Item(info.link), view = {} }
  for _, v in ipairs(auto) do if v.slot == slot then j.view = v end end
  job = j
  local function valid() return job == j and looting end
  j.item:OnCache(function()
    if not valid() then return end
    local owed = db.owed[j.key] and db.owed[j.key][1]
    if owed then -- schon ausgewürfelt, nur noch nicht übergeben
      j.winner = owed.winner
      j.view.state, j.view.winner, j.view.roll = "give", owed.winner, owed.roll
      NS.Render()
      Say(("%s: neuer Versuch, geht an >> %s << (bereits gewonnen)"):format(j.link, j.winner), "win")
      WatchDelivery(j)
      S:MasterLootItem(j.item, j.winner)
      return
    end
    local players, reservedID = Reservers(j.id)
    if not players then return Finish(j) end
    local here, away = Eligible(players, slot)
    if #here == 0 then
      return GiveUp(j, "kein Reservierer ist da (" .. table.concat(away, ", ") .. "). Das Item wird von Hand vergeben.")
    end
    j.view.away = away
    local unique, count = {}, 0
    for _, p in ipairs(here) do
      if not unique[p] then unique[p] = true; count = count + 1 end
    end
    if count == 1 then
      j.winner = here[1]
      SaySole(j.link, j.winner, away)
      NS.RecordRoll(here, j.winner, reservedID)
      return Award(j, { [j.winner] = { NOT_ROLLED } }, true)
    end
    Decide(here, reservedID, j.link, valid, function(winner, rolls)
      j.winner = winner
      if S.RequestedRoll then return GiveUp(j, "in LootReserve läuft gerade ein anderer Roll. Das Item geht von Hand an " .. winner .. ".") end
      NS.RecordRoll(here, winner, reservedID)
      Award(j, rolls)
    end, j.view)
  end)
end

local busyNoted
Next = function()
  if not looting or job or not CanRun(true) then return end
  local pending = S.PendingMasterLoot
  if S.RequestedRoll or pending and pending.Timeout >= time() then
    if S.RequestedRoll and not busyNoted then
      busyNoted = true
      Print("In LootReserve läuft noch ein Roll. Ich mache weiter, sobald er beendet ist.")
    end
    local l = looting
    C_Timer.After(1, function() if looting == l then Next() end end)
    return
  end
  for slot = 1, GetNumLootItems() do
    local info = slots[slot]
    if info and not skipped[info.key] and GetLootSlotLink(slot) and (db.owed[info.key] or Reservers(info.id)) then
      return Start(slot, info)
    end
  end
end

-- Merkt sich alle Items ab der Plünderschwelle. Liefert true, wenn das Spiel noch nicht alle geladen hat.
local function Snapshot()
  local missing = false
  local threshold = GetLootThreshold()
  for slot = 1, GetNumLootItems() do
    local link = not slots[slot] and GetLootSlotLink(slot)
    local id = link and tonumber(link:match("item:(%d+)"))
    local quality = select(5, GetLootSlotInfo(slot))
    if not slots[slot] and LootSlotHasItem(slot) and (not quality or quality >= threshold and not id) then missing = true end
    if id and quality and quality >= threshold then
      local guid = GetLootSourceInfo and GetLootSourceInfo(slot)
      if not guid or Secret(guid) then guid = "?" end
      slots[slot] = { id = id, link = link, q = quality, guid = guid, key = guid .. ":" .. id }
    end
  end
  return missing
end

-- Name des angewählten Gegners, wenn die Beute von ihm stammt
local function Source(guid)
  local target = UnitGUID and UnitGUID("target")
  if not target or Secret(target) or target ~= guid then return end
  local name = UnitName("target")
  if name and not Secret(name) then return name end
end

-- Schreibt die Beute in den Verlauf
local function LogLoot()
  if not NS.IsMaster() then return end
  local drops, src = {}, nil
  for slot = 1, GetNumLootItems() do
    local info = slots[slot]
    if info then
      local players, res, seen = Reservers(info.id), nil, {}
      for _, p in ipairs(players or {}) do
        res = res or {}
        if not seen[p] then seen[p] = true; res[#res + 1] = p end
      end
      src = src or Source(info.guid)
      drops[#drops + 1] = { key = info.key, id = info.id, link = info.link, q = info.q, res = res }
    end
  end
  NS.LogDrops(drops, src)
end

-- ---------- Schnittstelle für das Fenster (Window.lua) ----------
NS.Print, NS.Say, NS.GiveDirect, NS.Decide, NS.SaySole = Print, Say, GiveDirect, Decide, SaySole
-- Reservierte Items dieser Beute: { slot, id, key, link, state, rolls, away, winner, roll }
-- state: "wait", "roll", "give", "done" oder "fail" (gewonnen, aber nicht angekommen)
function NS.AutoItems()
  if NS.test then return NS.test.auto end
  local list = {}
  for _, v in ipairs(auto) do
    if v.state ~= "wait" or db.on and not skipped[v.key] and (db.owed[v.key] or Reservers(v.id)) then list[#list + 1] = v end
  end
  return list
end
function NS.DB() return db end
function NS.Busy() return job ~= nil end
function NS.Looting() return NS.test or looting end
function NS.IsMaster() return LR:IsLootMethodMasterLooter() and IsMasterLooter() end
-- Items, die von Hand vergeben werden: ohne Reserve, oder reserviert und kein Reservierer ist da
function NS.ManualItems()
  if NS.test then return NS.test.items end
  local list, byKey = {}, {}
  if not looting or not NS.IsMaster() then return list end
  for slot = 1, GetNumLootItems() do
    local info = slots[slot]
    if info and not db.owed[info.key] and (skipped[info.key] or not Reservers(info.id)) then
      local e = byKey[info.key]
      if e then
        e.count = e.count + 1
      else
        e = { slot = slot, id = info.id, key = info.key, link = info.link, count = 1 }
        byKey[info.key] = e
        list[#list + 1] = e
      end
    end
  end
  return list
end

local events = {}
function events.ADDON_LOADED(name)
  if name ~= "ReserveRoller" then return end
  ReserveRollerDB = ReserveRollerDB or {}
  db = ReserveRollerDB
  if db.on == nil then db.on = true end
  db.owed = db.owed or {}
  for key, list in pairs(db.owed) do
    if time() - list[1].time > OWED_DAYS * 86400 then db.owed[key] = nil end
  end
  NS.InitIcon()
end
local function ReadLoot(l, try)
  local missing = Snapshot()
  LogLoot()
  local wanted, run, shown = false, CanRun(true), {}
  for _, v in ipairs(auto) do shown[v.slot] = true end
  for slot = 1, GetNumLootItems() do
    local info = slots[slot]
    if info and (db.owed[info.key] or Reservers(info.id)) then
      wanted = true
      if run and not shown[slot] then
        auto[#auto + 1] = { slot = slot, id = info.id, key = info.key, link = info.link, state = "wait" }
      end
    end
  end
  if wanted and CanRun(try > 1) then
    C_Timer.After(0.3, function() if looting == l then Next() end end)
  end
  if missing and try < LOAD_TRIES then
    C_Timer.After(LOAD_WAIT, function() if looting == l then ReadLoot(l, try + 1) end end)
  end
  NS.Refresh()
end
function events.LOOT_OPENED()
  NS.EndTest()
  local l = {}
  slots, auto = {}, {}
  looting, skipped, busyNoted, job, waiting = l, {}, nil, nil, nil
  ReadLoot(l, 1)
end
function events.LOOT_SLOT_CLEARED(slot)
  local info = slots[slot]
  if not info then return end
  slots[slot] = nil
  local owed = db.owed[info.key]
  if owed then
    local o = table.remove(owed, 1)
    NS.LogDone(info.key, o.winner, "auto", o.roll)
    if #owed == 0 then db.owed[info.key] = nil end
  else
    NS.LogDone(info.key, NS.Given(info.key))
  end
  for i = #auto, 1, -1 do
    local v = auto[i]
    if v.slot == slot and v.state ~= "done" then
      if v.winner then v.state = "done" else table.remove(auto, i) end
    end
  end
  if job and job.slot == slot then
    waiting = nil
    Finish(job)
  end
  NS.Cleared(info.key)
end
function events.LOOT_CLOSED()
  if job and not job.winner then Say(job.link .. ": Beutefenster geschlossen, der Wurf ist abgebrochen und zählt nicht.", "fail") end
  looting, job, waiting = nil, nil, nil
  for i = #auto, 1, -1 do
    if auto[i].state ~= "done" and auto[i].state ~= "fail" then table.remove(auto, i) end
  end
  local last = auto
  C_Timer.After(RESULT_STAYS, function() -- das Ergebnis bleibt noch kurz stehen
    if auto == last and #last > 0 then auto = {}; NS.Refresh() end
  end)
  NS.Refresh()
end
function events.CHAT_MSG_SYSTEM(text)
  if not OnSystemMessage(text) then NS.OnRoll(text, rollPattern) end
end

local f = CreateFrame("Frame")
for e in pairs(events) do f:RegisterEvent(e) end
f:SetScript("OnEvent", function(_, e, ...) events[e](...) end)

-- ---------- Befehle ----------
local function Status()
  Print(db.on and "eingeschaltet" or "ausgeschaltet")
  local s = S.CurrentSession
  if not s then return Print("Auf diesem Charakter läuft keine LootReserve-Sitzung.") end
  local n = 0
  for _, r in pairs(s.ItemReserves) do if #r.Players > 0 then n = n + 1 end end
  Print(n .. " reservierte Items gefunden." .. (s.AcceptingReserves and " Die Reservierung ist noch offen." or ""))
  if not (LR:IsLootMethodMasterLooter() and IsMasterLooter()) then Print("Du bist gerade nicht Plündermeister.") end
end

local function List()
  local s = S.CurrentSession
  if not s then return Status() end
  for id, r in pairs(s.ItemReserves) do
    if #r.Players > 0 then
      LR.ItemCache:Item(id):OnCache(function(item) print(item:GetLink() .. ": " .. table.concat(r.Players, ", ")) end)
    end
  end
end

NS.ShowReserves = List

-- Kurzer Zustand für den Fensterkopf: Text und Farbe
function NS.StatusLine()
  if NS.test then return "Testlauf, es wird nichts verteilt", "gold" end
  local s = S.CurrentSession
  if not s then return "Keine LootReserve-Sitzung", "red" end
  if s.AcceptingReserves then return "Reservierung ist noch offen", "amber" end
  if not NS.IsMaster() then return "Du bist nicht Plündermeister", "amber" end
  local n = 0
  for _, r in pairs(s.ItemReserves) do if #r.Players > 0 then n = n + 1 end end
  if not db.on then return "Automatik ist aus", "amber" end
  return "Bereit  ·  " .. n .. (n == 1 and " Item reserviert" or " Items reserviert"), "accent"
end

function NS.SetOn(on)
  db.on = on
  if not on then job, waiting, auto = nil, nil, {} end
  NS.UpdateIcon()
  Status()
  NS.Render()
end

SLASH_RESERVEROLLER1 = "/srloot"
SlashCmdList.RESERVEROLLER = function(msg)
  local word, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  word = word:lower()
  if word == "vertrauen" then
    if rest == "" then return NS.Toggle("team") end
    return NS.Trust(rest, true)
  end
  if word == "entfernen" and rest ~= "" then return NS.Trust(rest, false) end
  msg = (msg or ""):lower():gsub("%s", "")
  if msg == "an" then
    NS.SetOn(true)
  elseif msg == "aus" or msg == "stop" then
    NS.SetOn(false)
  elseif msg == "fenster" then
    NS.Toggle()
  elseif msg == "bonus" then
    NS.Toggle("bonus")
  elseif msg == "bonusan" or msg == "bonusaus" then
    NS.SetBonus(msg == "bonusan")
  elseif msg == "verlauf" then
    NS.Toggle("log")
  elseif msg == "test" then
    NS.ToggleTest()
  elseif msg == "symbol" then
    NS.ToggleIcon()
  elseif msg == "liste" then
    List()
  else
    Status()
    Print("Befehle: /srloot an, /srloot aus, /srloot liste, /srloot fenster, /srloot verlauf, /srloot test, /srloot symbol, /srloot bonus, /srloot bonus an, /srloot bonus aus, /srloot vertrauen")
  end
end
