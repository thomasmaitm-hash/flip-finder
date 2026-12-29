-- Reserve Roller, freie Beute: posten, Würfe sammeln, zuteilen. Die Anzeige dazu steht in PageLoot.lua.
local _, NS = ...
local LR = LootReserve
local S = LR.Server
local MAX_AGE = 600 -- Würfe nach 10 Minuten vergessen

-- Mainspec geht immer vor Offspec, danach zählt der Wurf
local SPECS = {
  { name = "Mainspec", short = "MS", how = "ms", max = 100, color = "accent" },
  { name = "Offspec", short = "OS", how = "os", max = 99, color = "amber" },
}
NS.SPECS = SPECS
-- Reservierte Items, wenn die Spieler selbst würfeln
local SELF = {
  { name = "Reserviert", max = 100, color = "accent", how = "self" },
  { name = "Ohne Reserve", max = 100, color = "amber", how = "hand" },
}

local WARN = 5 -- Sekunden vor Schluss noch einmal ansagen
local active  -- { key, id, link, time, limit, left, over, rolls = { { player, roll, spec, late }, ... } }
local giving  -- { key, player, roll }

local function Find(key)
  for _, e in ipairs(NS.ManualItems()) do if e.key == key then return e end end
end

local function Expire()
  if active and time() - active.time > MAX_AGE then active = nil end
end
NS.ExpireRound = Expire

-- ---------- Würfelzeit ----------
-- Sekunden zum Würfeln nach dem Posten, 0 = ohne Timer
function NS.RollTime() return NS.DB().rollTime or 30 end
function NS.SetRollTime(sec)
  NS.DB().rollTime = math.max(0, math.min(120, sec))
  NS.Render()
end

local function Leaders(round)
  local top, names = round.rolls[1], {}
  if not top then return "keine Würfe" end
  for _, r in ipairs(round.rolls) do
    if r.spec == top.spec and r.total == top.total then names[#names + 1] = r.player end
  end
  return ("vorne: %s (%s, Wurf %d)"):format(table.concat(names, " und "), round.specs[top.spec].name, top.total)
end

-- Zählt im Sekundentakt herunter. Vergeben wird nichts, das bleibt ein Klick.
local function Tick(round)
  C_Timer.After(1, function()
    if active ~= round or not round.left then return end
    round.left = round.left - 1
    if round.left <= 0 then
      round.left, round.over = nil, true
      NS.Say(round.link .. ": Zeit ist um, " .. Leaders(round), round.allowed and "roll" or "free")
    else
      if round.left == WARN and round.limit > 2 * WARN then NS.Say(("%s: noch %d Sekunden"):format(round.link, WARN), round.allowed and "roll" or "free") end
      Tick(round)
    end
    NS.Render()
  end)
end

-- ---------- Ablauf ----------
-- Freie Items: Mainspec und Offspec. Reservierte ohne automatisches Würfeln: die Reservierer selbst.
function NS.Post(e)
  if NS.Busy() then return NS.Print("Erst sind die reservierten Items dran, gleich noch einmal klicken.") end
  if giving then return end
  active = { key = e.key, id = e.id, link = e.link, time = time(), rolls = {}, specs = e.res and SELF or SPECS, allowed = e.allowed }
  local limit = NS.RollTime()
  if limit > 0 then active.limit, active.left = limit, limit end
  NS.Say(e.link .. (e.count > 1 and " x" .. e.count or "") .. (e.res
    and (": reserviert von %s%s. Bitte selbst würfeln: /roll %d"):format(table.concat(e.res, ", "), NS.Missing(e.away), SELF[1].max)
    or (": nicht reserviert. Mainspec (MS): /roll %d - Offspec (OS): /roll %d - MS geht vor OS"):format(SPECS[1].max, SPECS[2].max))
    .. (limit > 0 and (" - %d Sekunden Zeit"):format(limit) or ""), e.res and "roll" or "free")
  if limit > 0 then Tick(active) end
  NS.Refresh()
  if NS.test then NS.TestRolls(active, e.res) end
end

-- Laufende Runde und ob gerade zugeteilt wird, für die Anzeige
function NS.Round() return active, giving ~= nil or NS.Busy() end

function NS.ResetRolls() active, giving = nil, nil end

-- Beim Einschalten des automatischen Würfelns: eine laufende Runde um ein reserviertes Item endet
function NS.StopSelfRoll()
  if active and active.allowed then active = nil end
end

function NS.OnRoll(text, pattern)
  if not active or issecretvalue and issecretvalue(text) then return end
  local who, roll, min, max = text:match(pattern)
  if not who or tonumber(min) > 1 then return end
  who, roll, max = LR:Player(who), tonumber(roll), tonumber(max)
  if active.allowed then
    if max == SELF[1].max then NS.AddRoll(active, who, roll, active.allowed[who] and 1 or 2) end
    return
  end
  for spec, s in ipairs(SPECS) do
    if max == s.max then return NS.AddRoll(active, who, roll, spec) end
  end
end

function NS.AddRoll(target, who, roll, spec)
  if not active or active ~= target then return end
  local left = active.allowed and active.allowed[who] or 1 -- mehrfach reserviert: so viele Würfe zählen, sonst nur der erste
  for _, r in ipairs(active.rolls) do if r.player == who then left = left - 1 end end
  if left <= 0 then return end
  local bonus = active.allowed and spec == 1 and NS.Bonus(who, active.id) or 0
  table.insert(active.rolls, { player = who, roll = roll, bonus = bonus, total = roll + bonus, spec = spec, late = active.over })
  table.sort(active.rolls, function(a, b)
    if a.late ~= b.late then return not a.late end
    if a.spec ~= b.spec then return a.spec < b.spec end
    if a.total ~= b.total then return a.total > b.total end
    return a.player < b.player
  end)
  NS.Refresh()
end

-- r: Zeile aus der Runde oder { player, enchant = true } oder { player, sole = true }
local function Give(e, r)
  if not e then return NS.Print("Das Item liegt nicht im offenen Beutefenster.") end
  if NS.Busy() or giving then return NS.Print("Es wird gerade noch ein Item verteilt.") end
  local g = { key = e.key, player = r.player, roll = r.total, link = e.link, mark = "win" }
  if r.enchant then
    g.how, g.mark, g.text = "enchant", "enchant", ("%s: kein Wurf, geht zum Entzaubern an >> %s <<"):format(e.link, r.player)
  elseif e.res and (r.sole or r.spec == 1) then
    local rows, rest = {}, {}
    for _, x in ipairs(r.sole and {} or active.rolls) do
      if x.spec == 1 then
        rows[#rows + 1] = x
        if x ~= r then rest[#rest + 1] = x end
      end
    end
    if not NS.test then
      if active and active.key == e.key then active.left = nil end
      return NS.GiveReserved(e, r, rows, r.sole)
    end
    g.how = "self"
    g.text = r.sole and ("%s geht an >> %s <<, einzige Reserve"):format(e.link, r.player) or NS.WinText(e.link, r, rest)
  else
    local s = active.specs[r.spec]
    g.how, g.text = s.how, ("%s geht an >> %s << (%s, Wurf %d)"):format(e.link, r.player, s.name, r.total)
  end
  giving = g
  if NS.test then return NS.TestGive(e) end
  C_Timer.After(1.5, function()
    local now = giving == g and Find(g.key)
    if now then NS.GiveDirect(now.slot, g.player) end
  end)
  C_Timer.After(4, function()
    if giving ~= g then return end
    giving = nil
    NS.Say(g.link .. " ging nicht an " .. g.player .. " (zu weit weg oder Taschen voll?).", "fail")
    NS.Refresh()
  end)
  S:MasterLootItem(LR.ItemCache:Item(e.link), r.player)
  NS.Refresh()
end

function NS.Assign(r) Give(active and Find(active.key), r) end

-- Einziger Reservierer: ohne Wurf direkt vergeben
function NS.GiveSole(e) Give(Find(e.key), { player = e.res[1], sole = true }) end

-- Wer entzaubert: der Eingetragene, sonst der Ersatz. Beide müssen online in der Gruppe sein.
function NS.Enchanter()
  local e = NS.DB().enchant or {}
  if NS.test then return e.main or e.backup or "Elsa" end
  if e.main and LR:IsPlayerOnline(e.main) then return e.main end
  if e.backup and LR:IsPlayerOnline(e.backup) then return e.backup end
end

-- Gibt das gepostete Item ohne Wurf an den Entzauberer, nur solange niemand gewürfelt hat
function NS.Disenchant()
  if not active or #active.rolls > 0 then return end
  local who = NS.Enchanter()
  if not who then return NS.Print("Kein Entzauberer in der Gruppe. Trag ihn unter Mehr ein.") end
  Give(Find(active.key), { player = who, enchant = true })
end

-- An wen dieses Item gerade über das Fenster geht, für den Verlauf: Spieler, Art, Wurf
function NS.Given(key)
  local g = giving
  if g and g.key == key then return g.player, g.how, g.roll end
end

-- Ein Lootplatz mit diesem Item wurde geleert. winner: über LootReserve vergeben
function NS.Cleared(key, winner)
  local g = giving
  if g and g.key == key then
    giving = nil
    NS.Say(g.text, g.mark)
    winner = g.player
  end
  if active and active.key == key then
    if winner then
      active.left = nil -- schon vergeben, der Timer ist erledigt
      for i, r in ipairs(active.rolls) do
        if r.player == winner then table.remove(active.rolls, i); break end
      end
    end
    local e = NS.Looting() and Find(key)
    if NS.Looting() and (not e or active.allowed and not e.res) then
      active = nil
    elseif e and active.allowed and winner and not e.allowed[winner] then -- hat keine Reserve mehr übrig
      for i = #active.rolls, 1, -1 do if active.rolls[i].player == winner then table.remove(active.rolls, i) end end
    end
  end
  NS.Refresh()
end
