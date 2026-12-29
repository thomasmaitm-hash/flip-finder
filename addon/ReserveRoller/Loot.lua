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
    if r.spec == top.spec and r.roll == top.roll then names[#names + 1] = r.player end
  end
  return ("vorne: %s (%s, Wurf %d)"):format(table.concat(names, " und "), SPECS[top.spec].name, top.roll)
end

-- Zählt im Sekundentakt herunter. Vergeben wird nichts, das bleibt ein Klick.
local function Tick(round)
  C_Timer.After(1, function()
    if active ~= round or not round.left then return end
    round.left = round.left - 1
    if round.left <= 0 then
      round.left, round.over = nil, true
      NS.Say(round.link .. ": Zeit ist um, " .. Leaders(round), "free")
    else
      if round.left == WARN and round.limit > 2 * WARN then NS.Say(("%s: noch %d Sekunden"):format(round.link, WARN), "free") end
      Tick(round)
    end
    NS.Render()
  end)
end

-- ---------- Ablauf ----------
function NS.Post(e)
  if NS.Busy() then return NS.Print("Erst sind die reservierten Items dran, gleich noch einmal klicken.") end
  if giving then return end
  active = { key = e.key, id = e.id, link = e.link, time = time(), rolls = {} }
  local limit = NS.RollTime()
  if limit > 0 then active.limit, active.left = limit, limit end
  NS.Say(e.link .. (e.count > 1 and " x" .. e.count or "") .. (": nicht reserviert. Mainspec (MS): /roll %d - Offspec (OS): /roll %d - MS geht vor OS"):format(SPECS[1].max, SPECS[2].max)
    .. (limit > 0 and (" - %d Sekunden Zeit"):format(limit) or ""), "free")
  if limit > 0 then Tick(active) end
  NS.Refresh()
  if NS.test then NS.TestRolls(active) end
end

-- Laufende Runde und ob gerade zugeteilt wird, für die Anzeige
function NS.Round() return active, giving ~= nil end

function NS.ResetRolls() active, giving = nil, nil end

function NS.OnRoll(text, pattern)
  if not active or issecretvalue and issecretvalue(text) then return end
  local who, roll, min, max = text:match(pattern)
  if not who or tonumber(min) > 1 then return end
  for spec, s in ipairs(SPECS) do
    if tonumber(max) == s.max then return NS.AddRoll(active, LR:Player(who), tonumber(roll), spec) end
  end
end

function NS.AddRoll(target, who, roll, spec)
  if not active or active ~= target then return end
  for _, r in ipairs(active.rolls) do if r.player == who then return end end -- nur der erste Wurf zählt
  table.insert(active.rolls, { player = who, roll = roll, spec = spec, late = active.over })
  table.sort(active.rolls, function(a, b)
    if a.late ~= b.late then return not a.late end
    if a.spec ~= b.spec then return a.spec < b.spec end
    if a.roll ~= b.roll then return a.roll > b.roll end
    return a.player < b.player
  end)
  NS.Refresh()
end

-- r: { player, roll, spec } oder { player, enchant = true }
local function Give(r)
  local e = active and Find(active.key)
  if not e then return NS.Print("Das Item liegt nicht im offenen Beutefenster.") end
  if NS.Busy() or giving then return NS.Print("Es wird gerade noch ein Item verteilt.") end
  local g = { key = e.key, player = r.player, roll = r.roll, spec = r.spec, enchant = r.enchant, link = e.link }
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

function NS.Assign(r) Give(r) end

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
  Give({ player = who, enchant = true })
end

-- An wen dieses Item gerade über das Fenster geht, für den Verlauf: Spieler, Art, Wurf
function NS.Given(key)
  local g = giving
  if g and g.key == key then return g.player, g.enchant and "enchant" or SPECS[g.spec].how, g.roll end
end

-- Ein Lootplatz mit diesem Item wurde geleert
function NS.Cleared(key)
  local g = giving
  if g and g.key == key then
    giving = nil
    if active and active.key == key then active.left = nil end -- schon vergeben, der Timer ist erledigt
    NS.Say(g.enchant and ("%s: kein Wurf, geht zum Entzaubern an >> %s <<"):format(g.link, g.player)
      or ("%s geht an >> %s << (%s, Wurf %d)"):format(g.link, g.player, SPECS[g.spec].name, g.roll), g.enchant and "enchant" or "win")
    if active and active.key == key then
      for i, r in ipairs(active.rolls) do
        if r.player == g.player then table.remove(active.rolls, i); break end
      end
    end
  end
  if active and active.key == key and NS.Looting() and not Find(key) then active = nil end
  NS.Refresh()
end
