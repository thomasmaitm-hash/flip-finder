-- Reserve Roller, Verlauf: merkt sich je Raid alle Drops und wer sie wie bekommen hat.
-- Gespeichert in ReserveRollerDB.history = { { inst, iname, t, last, items = { Eintrag, ... } }, ... }
-- Eintrag: key, id, link, q, t, res = { Reservierer }, src = Boss, done = Zeit, winner, class, how, roll
-- how: "auto" (Wurf oder einziger Reservierer), "ms", "os", "enchant", "hand"
local _, NS = ...
local L = NS.L
local LR = LootReserve
local SAME_RAID, KEEP, MATCH = 4 * 3600, 20, 10

local recent, receipts = {}, {} -- gerade vergebene Items und Meldungen aus dem Chat, zum Abgleichen

local function DB()
  local db = NS.DB()
  db.history = db.history or {}
  return db.history
end

-- Alle Raids, neueste zuerst. Ein Testlauf steht bis zum nächsten Neuladen ganz oben.
function NS.History()
  local list, all = {}, DB()
  if NS.testRaid then list[1] = NS.testRaid end
  for i = #all, 1, -1 do list[#list + 1] = all[i] end
  return list
end

function NS.NewTestRaid() NS.testRaid = { iname = L"Testlauf", t = time(), last = time(), items = {}, test = true } end

local function Raid()
  if NS.test then return NS.testRaid end
  local name, _, _, _, _, _, _, inst = GetInstanceInfo()
  inst = inst or 0
  local all, now = DB(), time()
  for i = #all, 1, -1 do
    if all[i].inst == inst and now - all[i].last < SAME_RAID then
      all[i].last = now
      return all[i]
    end
  end
  local raid = { inst = inst, iname = name or "?", t = now, last = now, items = {} }
  all[#all + 1] = raid
  while #all > KEEP do table.remove(all, 1) end
  return raid
end

-- drops: { { key, id, link, q, res }, ... }, alles was gerade in der Beute liegt.
-- Beim erneuten Öffnen kommt nur dazu, was noch nicht als offen vermerkt ist.
function NS.LogDrops(drops, src)
  if #drops == 0 then return end
  local raid, open = Raid(), {}
  for _, e in ipairs(raid.items) do
    if not e.done then open[e.key] = (open[e.key] or 0) + 1 end
  end
  for _, d in ipairs(drops) do
    if (open[d.key] or 0) > 0 then
      open[d.key] = open[d.key] - 1
    else
      table.insert(raid.items, { key = d.key, id = d.id, link = d.link, q = d.q, res = d.res, src = src, t = time() })
    end
  end
end

local function SetWinner(e, who)
  e.winner = who
  local _, class = LR:UnitClass(who)
  e.class = class
end

-- Der Chat sagt, wer das Item wirklich bekommen hat. Weicht das ab, wurde es anders vergeben.
local function Confirm(x, who)
  x.confirmed = true
  if x.e.winner and LR:IsSamePlayer(x.e.winner, who) then return end
  if x.e.winner then x.e.how, x.e.roll = "hand", nil end
  SetWinner(x.e, who)
end

local function Fresh(list)
  for i = #list, 1, -1 do if time() - list[i].at > MATCH then table.remove(list, i) end end
end

-- Ein Exemplar ist vergeben
function NS.LogDone(key, winner, how, roll)
  local e
  for _, raid in ipairs(NS.test and { NS.testRaid } or DB()) do
    for _, x in ipairs(raid.items) do if x.key == key and not x.done then e = x; break end end
  end
  if not e then return end
  e.done, e.how, e.roll = time(), how or "hand", roll
  if winner then SetWinner(e, winner) end
  if NS.test then return end
  Fresh(recent)
  Fresh(receipts)
  local x = { e = e, at = time() }
  recent[#recent + 1] = x
  local hit
  for i, r in ipairs(receipts) do
    if r.id == e.id and (not hit or winner and LR:IsSamePlayer(r.who, winner)) then hit = i end
  end
  if hit then Confirm(x, table.remove(receipts, hit).who) end
end

local patterns
local function OnLoot(text)
  if NS.test or issecretvalue and issecretvalue(text) or not NS.IsMaster() then return end
  local id = tonumber(text:match("item:(%d+)"))
  if not id then return end
  if not patterns then
    patterns = {}
    for i, f in ipairs({ LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_SELF, LOOT_ITEM_MULTIPLE, LOOT_ITEM }) do
      local p = LR:FormatToRegexp(f)
      patterns[i] = "^" .. p
    end
  end
  local who
  if text:match(patterns[1]) or text:match(patterns[2]) then
    who = LR:Me()
  else
    who = text:match(patterns[3]) or text:match(patterns[4])
    who = who and LR:Player(who)
  end
  if not who then return end
  Fresh(recent)
  Fresh(receipts)
  local hit, exact
  for _, x in ipairs(recent) do
    if x.e.id == id and not x.confirmed then
      local same = x.e.winner and LR:IsSamePlayer(x.e.winner, who)
      if same and not exact then hit, exact = x, true elseif not hit then hit = x end
    end
  end
  if hit then
    Confirm(hit, who)
    NS.Render()
  else
    receipts[#receipts + 1] = { id = id, who = who, at = time() }
  end
end

local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_LOOT")
f:SetScript("OnEvent", function(_, _, text) OnLoot(text) end)
