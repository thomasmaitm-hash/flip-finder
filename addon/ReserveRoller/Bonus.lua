-- Reserve Roller, Bad-Luck-Bonus: wer einen Wurf auf ein reserviertes Item verliert, bekommt beim nächsten Mal
-- einen Bonus auf dasselbe Item im selben Schlachtzug. Ein Gewinn setzt ihn zurück.
-- Gespeichert wird jeder Wurf als eigener Eintrag. So lassen sich Listen mehrerer Plündermeister zusammenführen,
-- ohne dass etwas doppelt zählt oder verloren geht.
local _, NS = ...
local L = NS.L
local LR = LootReserve
local STEP, CAP = 10, 50
local PREFIX = "RsvRoller"
local AceSerializer, LibDeflate = LibStub("AceSerializer-3.0"), LibStub("LibDeflate")
local comm = {}
LibStub("AceComm-3.0"):Embed(comm)

local cache          -- [Schlachtzug][Item][Spieler] = Bonus
local hinted = {}

local function DB()
  local db = NS.DB()
  db.bonus = db.bonus or { on = false, log = {}, trusted = {} }
  return db.bonus
end
NS.BonusDB = DB

-- Einheitliche Schreibweise: der eigene Realm fällt weg, fremde bleiben stehen
local function Norm(name)
  name = LR:Player(name)
  return Ambiguate and Ambiguate(name, "none") or name
end
NS.Norm = Norm

-- ---------- Rechnen ----------
local function Sorted()
  local list = {}
  for id, e in pairs(DB().log) do list[#list + 1] = { id = id, e = e } end
  table.sort(list, function(a, b)
    if a.e.t ~= b.e.t then return a.e.t < b.e.t end
    return a.id < b.id
  end)
  return list
end

local function Compute()
  if cache then return cache end
  cache = {}
  for _, x in ipairs(Sorted()) do
    local e = x.e
    cache[e.inst] = cache[e.inst] or {}
    local items = cache[e.inst]
    items[e.item] = items[e.item] or {}
    local p = items[e.item]
    if e.set then
      p[e.set] = e.val
    else
      for _, name in ipairs(e.lose) do p[name] = math.min(CAP, (p[name] or 0) + STEP) end
      p[e.win] = nil
    end
  end
  return cache
end

local function Instance()
  local name, _, _, _, _, _, _, id = GetInstanceInfo()
  return id or 0, name or "?"
end

-- Bonus für den nächsten Wurf hier. Ausgeschaltet wird weder angerechnet noch gezählt.
function NS.LuckBonus(player, item)
  if not DB().on then return 0 end
  local c = Compute()[(Instance())]
  return c and c[item] and c[item][player] or 0
end

-- Alle Boni größer 0 als sortierte Zeilen
function NS.BonusRows()
  local names, rows = {}, {}
  for _, x in ipairs(Sorted()) do names[x.e.inst] = x.e.iname end
  for inst, items in pairs(Compute()) do
    for item, players in pairs(items) do
      for player, value in pairs(players) do
        if value > 0 then rows[#rows + 1] = { inst = inst, iname = names[inst], item = item, player = player, value = value } end
      end
    end
  end
  table.sort(rows, function(a, b)
    if a.iname ~= b.iname then return a.iname < b.iname end
    if a.item ~= b.item then return a.item < b.item end
    if a.value ~= b.value then return a.value > b.value end
    return a.player < b.player
  end)
  return rows
end

function NS.LastEntry()
  local list = Sorted()
  return list[#list] and list[#list].e
end

-- ---------- Senden und Empfangen ----------
local function Channel()
  if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
  return IsInRaid() and "RAID" or IsInGroup() and "PARTY" or nil
end

local function Send(msg)
  local channel = Channel()
  if not channel then return end
  local data = LibDeflate:CompressDeflate(AceSerializer:Serialize(msg))
  comm:SendCommMessage(PREFIX, LibDeflate:EncodeForWoWAddonChannel(data), channel, nil, "BULK")
end

local function Digest()
  local n, sum = 0, 0
  for id in pairs(DB().log) do
    local h = 7
    for i = 1, #id do h = (h * 31 + id:byte(i)) % 2147483647 end
    n, sum = n + 1, (sum + h) % 2147483647
  end
  return n .. ":" .. sum
end

local function IsNumber(v) return type(v) == "number" and v == v and math.abs(v) < 1e12 end
local function IsName(v) return type(v) == "string" and #v > 0 and #v < 100 end

-- Nimmt nur vollständige Einträge an und kopiert nur bekannte Felder
local function Clean(e)
  if type(e) ~= "table" or not (IsNumber(e.t) and IsNumber(e.inst) and IsNumber(e.item) and IsName(e.iname) and IsName(e.by)) then return end
  local c = { t = e.t, inst = e.inst, item = e.item, iname = e.iname, by = e.by }
  if e.set ~= nil then
    if not IsName(e.set) or not IsNumber(e.val) then return end
    c.set, c.val = e.set, math.max(0, math.min(CAP, e.val))
    return c
  end
  if not IsName(e.win) or type(e.lose) ~= "table" then return end
  c.win, c.lose = e.win, {}
  for i, name in ipairs(e.lose) do
    if i > 40 or not IsName(name) then return end
    c.lose[i] = name
  end
  return c
end

local function Merge(log)
  local added = 0
  if type(log) ~= "table" then return 0 end
  for id, e in pairs(log) do
    if type(id) == "string" and #id < 150 and not DB().log[id] then
      local c = Clean(e)
      if c then DB().log[id] = c; added = added + 1 end
    end
  end
  if added > 0 then cache = nil; NS.RefreshBonus() end
  return added
end

local function OnMessage(_, text, _, sender)
  if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
  sender = Norm(sender)
  if sender == Norm(LR:Me()) then return end
  local data = LibDeflate:DecodeForWoWAddonChannel(text)
  data = data and LibDeflate:DecompressDeflate(data)
  if not data then return end
  local ok, msg = AceSerializer:Deserialize(data)
  if not ok or type(msg) ~= "table" then return end
  if not DB().trusted[sender] then
    if msg.kind == "hello" and not hinted[sender] and next(DB().log) then
      hinted[sender] = true
      NS.Print(sender .. L" hat auch Reserve Roller. Zum Abgleichen der Bonusliste eintragen: /srloot vertrauen")
    end
    return
  end
  if msg.to and msg.to ~= Norm(LR:Me()) then return end
  if msg.kind == "hello" then
    if msg.digest ~= Digest() then Send({ kind = "full", to = sender, log = DB().log }) end
  elseif msg.kind == "full" and type(msg.log) == "table" then
    local missing, any = {}, false
    for id, e in pairs(DB().log) do
      if not msg.log[id] then missing[id] = e; any = true end
    end
    local added = Merge(msg.log)
    if added > 0 then NS.Print((L"Bonusliste mit %s abgeglichen, %d neue Einträge."):format(sender, added)) end
    if any then Send({ kind = "add", log = missing }) end
  elseif msg.kind == "add" then
    Merge(msg.log)
  end
end

local lastHello
function NS.Hello()
  if not Channel() or lastHello and GetTime() - lastHello < 10 then return end
  lastHello = GetTime()
  Send({ kind = "hello", digest = Digest() })
end

-- ---------- Eintragen ----------
local function Add(e)
  e.t, e.by = GetServerTime(), LR:Me()
  local id = ("%s-%d-%04d"):format(e.by, e.t, math.random(0, 9999))
  while DB().log[id] do id = id .. "x" end
  DB().log[id] = e
  cache = nil
  Send({ kind = "add", log = { [id] = e } })
  NS.RefreshBonus()
end

function NS.RecordRoll(entries, winner, item)
  if not DB().on or NS.test then return end
  local lose, seen = {}, { [winner] = true }
  for _, p in ipairs(entries) do
    if not seen[p] then seen[p] = true; lose[#lose + 1] = p end
  end
  if #lose == 0 and NS.LuckBonus(winner, item) == 0 then return end
  local inst, iname = Instance()
  Add({ inst = inst, iname = iname, item = item, win = winner, lose = lose })
end

function NS.AdjustBonus(row, delta)
  local value = math.max(0, math.min(CAP, row.value + delta))
  if value ~= row.value then
    Add({ inst = row.inst, iname = row.iname, item = row.item, set = row.player, val = value })
  end
end

-- ---------- Bedienung ----------
function NS.SetBonus(on)
  DB().on = on
  NS.Print(L"Bad-Luck-Bonus ist " .. (on and L"an." or L"aus. Alle würfeln gleich, es wird nichts gezählt, und die gespeicherten Boni bleiben unverändert."))
  NS.RefreshBonus()
end

function NS.PostRule()
  NS.Say(DB().on and (L"Bad-Luck-Bonus ist an: +%d pro verlorenem Wurf auf dasselbe reservierte Item im selben Schlachtzug, höchstens +%d. Wer gewinnt, fängt wieder bei 0 an."):format(STEP, CAP)
    or L"Bad-Luck-Bonus ist aus: alle würfeln ohne Bonus, und es wird nichts gezählt.")
end

function NS.PostBonus(inst)
  local groups, byKey = {}, {}
  for _, r in ipairs(NS.BonusRows()) do
    if not inst or r.inst == inst then
      local key = r.inst .. ":" .. r.item
      if not byKey[key] then
        byKey[key] = { iname = r.iname, item = r.item, parts = {} }
        groups[#groups + 1] = byKey[key]
      end
      table.insert(byKey[key].parts, r.player .. " +" .. r.value)
    end
  end
  if #groups == 0 then return NS.Say(L"Bad-Luck-Bonus: noch keine Einträge.") end
  for i = 1, math.min(10, #groups) do
    local g = groups[i]
    LR.ItemCache:Item(g.item):OnCache(function(item)
      NS.Say(("%s, %s: %s"):format(g.iname, item:GetLink() or "Item " .. g.item, table.concat(g.parts, ", ")))
    end)
  end
  if #groups > 10 then NS.Say((L"und %d weitere Items"):format(#groups - 10)) end
end

-- Name wie im Raid geschrieben, Groß- und Kleinschreibung egal
local function FindName(typed)
  local want = typed:lower()
  return LR:ForEachRaider(function(name) if name:lower() == want then return name end end) or typed
end

function NS.Trust(typed, on)
  if not typed or typed == "" then
    local list = {}
    for name in pairs(DB().trusted) do list[#list + 1] = name end
    table.sort(list)
    return NS.Print(L"Abgleich mit: " .. (#list > 0 and table.concat(list, ", ") or L"niemandem"))
  end
  local name = Norm(FindName(typed))
  if not on then
    for known in pairs(DB().trusted) do if known:lower() == typed:lower() then name = known end end
  end
  if name == Norm(LR:Me()) then return NS.Print(L"Das bist du selbst.") end
  DB().trusted[name] = on or nil
  NS.Print(on and L"Bonuslisten von " .. name .. L" werden übernommen. " .. name .. L" muss dich ebenfalls eintragen."
    or name .. L" ist aus dem Abgleich entfernt.")
  lastHello = nil
  if on then NS.Hello() end
  NS.RefreshBonus()
  NS.RefreshTrust()
end

function NS.ExportBonus()
  return "RR1:" .. LibDeflate:EncodeForPrint(LibDeflate:CompressDeflate(AceSerializer:Serialize(DB().log)))
end

function NS.ImportBonus(text)
  local code = (text or ""):gsub("%s", ""):match("^RR1:(.+)$")
  local data = code and LibDeflate:DecodeForPrint(code)
  data = data and LibDeflate:DecompressDeflate(data)
  local ok, log
  if data then ok, log = AceSerializer:Deserialize(data) end
  if not ok or type(log) ~= "table" then return NS.Print(L"Import fehlgeschlagen: Der Text ist unvollständig oder kein Export von Reserve Roller.") end
  local added = Merge(log)
  NS.Print(added .. L" neue Einträge übernommen." .. (added == 0 and L" Du warst schon auf diesem Stand." or ""))
  if added > 0 then lastHello = nil; NS.Hello() end
  return added
end

comm:RegisterComm(PREFIX, OnMessage)
local inGroup = false
local f = CreateFrame("Frame")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(_, event)
  local now = IsInGroup() and true or false
  if now and (not inGroup or event == "PLAYER_ENTERING_WORLD") then C_Timer.After(5, NS.Hello) end
  inGroup = now
end)
