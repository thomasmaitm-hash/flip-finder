-- Reserve Roller, Testmodus: spielt eine Beute durch, ohne Raid, ohne Raidchat und ohne etwas zu verteilen.
-- Liest vorhandene Reserven nur aus. In LootReserve und in den gespeicherten Daten ändert sich nichts.
local _, NS = ...
local L = NS.L
local LR = LootReserve
local NAMES = { "Anna", "Bert", "Cora", "Dirk", "Elsa" }
local SAMPLES = { 17063, 18814, 18803, 19019 } -- Beispiel-Items

local function Icon(id)
  return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- Bis zu zwei echte Reserven, umkämpfte zuerst. Ohne Sitzung zwei Beispiele.
local function ReservedItems()
  local list, s = {}, LR.Server.CurrentSession
  for id, r in pairs(s and s.ItemReserves or {}) do
    if #r.Players > 0 then list[#list + 1] = { id = id, players = { unpack(r.Players) } } end
  end
  table.sort(list, function(a, b)
    if #a.players ~= #b.players then return #a.players > #b.players end
    return a.id < b.id
  end)
  if #list > 0 then return { list[1], list[2] }, true end
  return { { id = SAMPLES[1], players = { "Anna", "Bert", "Cora" } }, { id = SAMPLES[2], players = { "Dirk" } } }, false
end

local function Run(t)
  local drops = {}
  for i, e in ipairs(t.reserved) do
    e.key = "test:r" .. i
    drops[#drops + 1] = { key = e.key, id = e.id, link = e.link, res = e.players }
  end
  for _, e in ipairs(t.manual) do
    for _ = 1, e.count do drops[#drops + 1] = { key = e.key, id = e.id, link = e.link } end
  end
  NS.LogDrops(drops)
  local function step(i)
    if NS.test ~= t then return end
    local e = t.reserved[i]
    if not e then
      t.items = t.manual
      NS.Say(L"Im Fenster liegen zwei Items ohne Reserve: Posten klicken, Würfe abwarten, zuteilen. Du kannst auch selbst /roll 100 oder /roll 99 machen.")
      return NS.Refresh()
    end
    local function done(winner, rolls)
      e.state, e.winner, e.roll = "done", winner, rolls and math.max(unpack(rolls[winner]))
      NS.LogDone(e.key, winner, "auto", e.roll)
      NS.Render()
      C_Timer.After(1, function() step(i + 1) end)
    end
    local first, contested = e.players[1], false
    for _, p in ipairs(e.players) do if p ~= first then contested = true end end
    if contested then return NS.Decide(e.players, e.id, e.link, function() return NS.test == t end, done, e) end
    NS.SaySole(e.link, first)
    done(first)
  end
  if not NS.DB().on then -- die Spieler würfeln selbst: alles liegt als Karte zum Posten da
    t.items = {}
    for _, e in ipairs(t.reserved) do
      e.count, e.res, e.allowed = 1, {}, {}
      for _, p in ipairs(e.players) do
        if not e.allowed[p] then e.res[#e.res + 1] = p end
        e.allowed[p] = (e.allowed[p] or 0) + 1
      end
      t.items[#t.items + 1] = e
    end
    for _, e in ipairs(t.manual) do t.items[#t.items + 1] = e end
    NS.Say(L"Automatisches Würfeln ist aus. Posten klicken, Würfe abwarten, zuteilen.")
    return NS.Refresh()
  end
  for _, e in ipairs(t.reserved) do e.state = "wait" end
  t.auto = t.reserved
  NS.Refresh()
  step(1)
end

function NS.ToggleTest()
  if NS.test then return NS.EndTest() end
  if NS.Looting() then return NS.Print(L"Schließ erst das Beutefenster, dann geht der Test.") end
  NS.ResetRolls()
  local reserved, real = ReservedItems()
  local t = { items = {}, auto = {}, reserved = reserved, manual = {
    { id = SAMPLES[3], key = "test:1", count = 1 },
    { id = SAMPLES[4], key = "test:2", count = 2 },
  } }
  NS.test = t
  NS.NewTestRaid()
  NS.Say(L"gestartet. Nur du siehst diese Zeilen, es wird nichts verteilt.")
  NS.Say(real and L"Ich nehme Reserven aus deiner LootReserve-Sitzung. Alle Reservierer gelten als anwesend."
    or L"Keine Reserven in LootReserve gefunden, ich nehme erfundene Spieler.")
  local n = 0
  for _, list in ipairs({ t.reserved, t.manual }) do
    for _, e in ipairs(list) do
      n = n + 1
      e.link, e.icon = L"[Testitem " .. n .. "]", Icon(e.id)
      LR.ItemCache:Item(e.id):OnCache(function(item) e.link = item:GetLink() or e.link end)
    end
  end
  C_Timer.After(1.5, function() if NS.test == t then Run(t) end end) -- Zeit, um die Itemnamen zu laden
end

-- Erfundene Würfe nach dem Posten
function NS.TestRolls(target, reservers)
  local t = NS.test
  for i, name in ipairs(reservers or NAMES) do
    C_Timer.After(i * 0.8, function()
      if NS.test == t then
        local spec = (reservers or i % 2 == 1) and 1 or 2
        NS.AddRoll(target, name, math.random(1, target.specs[spec].max), spec)
      end
    end)
  end
end

function NS.TestGive(e)
  NS.LogDone(e.key, NS.Given(e.key))
  e.count = e.count - 1
  if e.count == 0 then
    for i, x in ipairs(NS.test.items) do if x == e then table.remove(NS.test.items, i); break end end
  end
  NS.Cleared(e.key)
  if NS.test and #NS.test.items == 0 then NS.EndTest() end
end

function NS.EndTest()
  if not NS.test then return end
  NS.Say(L"beendet. Es wurde nichts verteilt. Das Ergebnis steht noch unter Verlauf.")
  NS.test = nil
  NS.ResetRolls()
  NS.Refresh()
end
