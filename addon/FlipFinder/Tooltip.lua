-- Market Goblin außerhalb des Auktionshauses: Zahlen an jedem Item, Berufsfenster, Post und Händler
local FF, K = FlipFinder, FlipFinder.K
local M, G, C = FF.Money, K.Money, K.C
local db
local say, names, itemName = FF.say, FF.names, FF.ItemName
local GOLD, WHITE, SOFT, GREY, GREEN, PEACH = C.accent, C.text, C.muted, C.faint, C.accent, C.amber
local RC = { [0] = C.accent, C.accent, C.amber, C.red }

-- ---------- Post ----------
local mailOpen, mailBtn, taking, tries, lastMail
local function pattern(s) return s and "^" .. s:gsub("([%(%)%.%%%+%-%*%?%[%^%$])", "%%%1"):gsub("%%%%s", ".+") .. "$" end
local SUBJECTS = { pattern(AUCTION_EXPIRED_MAIL_SUBJECT), pattern(AUCTION_REMOVED_MAIL_SUBJECT), pattern(AUCTION_SOLD_MAIL_SUBJECT), pattern(AUCTION_WON_MAIL_SUBJECT) }
local function auctionMail(i)
  local _, _, _, subject, money, cod, _, count = GetInboxHeaderInfo(i)
  if (cod or 0) > 0 or (money or 0) == 0 and (count or 0) == 0 then return false end
  local kind = GetInboxInvoiceInfo(i)
  if kind == "seller" or kind == "buyer" then return true, count end
  if kind then return false end
  for _, p in pairs(SUBJECTS) do if subject and subject:find(p) then return true, count end end
  return false
end
local function idOf(name)
  if db.names[name] then return db.names[name] end
  for id in pairs(FF.items) do if names[id] == name then return id end end
  if C_Item.GetItemInfoInstant then return (C_Item.GetItemInfoInstant(name)) end
end
local recorded = {}
-- läuft bei jedem Entnehmen mit, auch wenn du Post von Hand holst
local function record(i)
  local _, _, _, subject, money, cod, _, count = GetInboxHeaderInfo(i)
  if (cod or 0) > 0 then return end
  local kind, name, _, bid, _, _, cut, _, _, _, n = GetInboxInvoiceInfo(i)
  if kind == "seller" and (money or 0) == 0 or kind == "buyer" and (count or 0) == 0 or kind ~= "seller" and kind ~= "buyer" then return end
  local key = kind .. i .. "/" .. GetInboxNumItems() .. subject .. money
  if recorded[key] and GetTime() - recorded[key] < 5 then return end
  recorded[key] = GetTime()
  if kind == "seller" then FF.Sold(name and idOf(name), name, math.max(1, n or 1), bid, cut or 0)
  else
    local id, q = nil, 0
    for a = 1, ATTACHMENTS_MAX_RECEIVE or 16 do local _, item, _, m = GetInboxItem(i, a); if item then id = id or item; q = q + (m or 1) end end
    if id and bid and bid > 0 then FF.Bought(id, math.max(1, q), bid, true) end
  end
  FF.Refresh()
end
hooksecurefunc("TakeInboxMoney", record); hooksecurefunc("AutoLootMailItem", record); hooksecurefunc("TakeInboxItem", record)
local function freeSlots() local n = 0; for b = 0, 4 do n = n + (C_Container.GetContainerNumFreeSlots(b) or 0) end return n end
local function stopMail(t) taking = false; if mailBtn then mailBtn:Label("Auktionspost abholen"); mailBtn:Active(true) end if t then say(t) end end
local function takeMail()
  if not mailOpen or not taking then return end
  local num, total = GetInboxNumItems()
  for i = num, 1, -1 do
    local ok, count = auctionMail(i)
    if ok then
      if (count or 0) > 0 and freeSlots() == 0 then stopMail("Deine Taschen sind voll.") return end
      local key = i .. "/" .. num
      tries = key == lastMail and tries + 1 or 0; lastMail = key
      if tries > 5 then stopMail("Ein Brief lässt sich gerade nicht leeren. Versuche es gleich noch einmal.") return end
      AutoLootMailItem(i); C_Timer.After(0.6, takeMail) return
    end
  end
  stopMail((total or 0) > num and "Fertig. Es warten noch Briefe, sie erscheinen nach etwa einer Minute." or "Auktionspost abgeholt.")
end

-- ---------- Berufsfenster ----------
local bySpell, craftUI, craftForm
local function recipeOf(info)
  if not info or not FF.recipes then return nil end
  if not bySpell then bySpell = {}; for _, r in ipairs(FF.recipes) do bySpell[r.spell] = r end end
  return bySpell[info.recipeID]
end
-- kurz für die Rezeptliste: nur die größte Einheit
local function short(c)
  local a = math.abs(c)
  return (c < 0 and "−" or "+") .. (a >= 10000 and math.floor(a / 10000) .. "g" or a >= 100 and math.floor(a / 100) .. "s" or math.floor(a) .. "c")
end
local function craftRow(row, node)
  local d = node and node.GetData and node:GetData()
  if not d or not d.recipeInfo or not row.Label then if row.goblin then row.goblin:SetText("") end return end
  local t = row.goblin
  if not t then t = K.Text(row, 11, "accent"); t:SetJustifyH("RIGHT"); row.goblin = t end
  local r = recipeOf(d.recipeInfo)
  local cost = r and FF.Craft(r)
  local m = cost and FF.items[r.id] and FF.MakeSum(r, cost)
  if not m then t:SetText("") return end
  t:SetText(short(m.gain)); t:Color(m.gain > 0 and "accent" or "faint")
  local lock = row.LockedIcon and row.LockedIcon:IsShown() and 18 or 0
  t:ClearAllPoints(); t:SetPoint("RIGHT", -6 - lock, 0)
  local count = row.Count and row.Count:IsShown() and row.Count:GetStringWidth() or 0
  local w = row:GetWidth() - t:GetStringWidth() - count - lock - 36
  if w > 40 and row.Label:GetWidth() > w then row.Label:SetWidth(w) end
end
local function craftPanel(form)
  local p = CreateFrame("Frame", nil, form); p:SetHeight(122); p:EnableMouse(true); p:SetFrameLevel(form:GetFrameLevel() + 30)
  K.Fill(p, 12, "window"); K.Edge(p, 12, "edge")
  local t = K.Text(p, 12, "accent", true); t:SetPoint("TOPLEFT", 12, -8); t:SetText("Market Goblin")
  p.rows = {}
  for i = 1, 5 do
    local l, v = K.Text(p, 12, "muted"), K.Text(p, 12, "text")
    l:SetPoint("TOPLEFT", 12, -8 - i * 18); v:SetPoint("TOPRIGHT", p, "TOPLEFT", 176, -8 - i * 18); v:SetJustifyH("RIGHT"); p.rows[i] = { l = l, v = v }
  end
  p.box = K.Box(p, 14, "CENTER", true); p.box:SetSize(44, 28); p.box:SetNumeric(true); p.box:SetMaxLetters(4); p.box:SetPoint("TOPRIGHT", -42, -28); p.box:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
  local function step(d) return function() p.box:SetText(tostring(math.max(1, math.min(9999, p.n() + d)))); p.show() end end
  K.Button(p, "−", 28, 28, "plain", step(-1)):SetPoint("TOPRIGHT", -88, -28); K.Button(p, "+", 28, 28, "plain", step(1)):SetPoint("TOPRIGHT", -12, -28)
  local many = K.Text(p, 11, "faint"); many:SetPoint("TOPRIGHT", -12, -9); many:SetText("Wie viele?")
  function p.n() return math.max(1, tonumber(p.box:GetText()) or 1) end
  local function line(i, l, v, c) p.rows[i].l:SetText(l or ""); p.rows[i].v:SetText(v or ""); p.rows[i].v:Color(c or "text") end
  function p.show()
    local r, x = p.recipe, FF.items[p.recipe.id]
    local n = math.ceil(p.n() / r.qty) * r.qty
    local cost = FF.Craft(r)
    local m = cost and x and FF.MakeSum(r, cost)
    line(1, "Zutaten", cost and G(math.floor(cost * n / r.qty)) or "–")
    line(2, "Verkauf jetzt", m and G(m.target * n) or "–")
    line(3, m and m.gain < 0 and "Verlust" or "Gewinn", m and G(m.gain * n) or "–", m and (m.gain > 0 and "accent" or "red") or "faint")
    local w, c = FF.word(x); line(4, "Prognose", w, c)
    -- steht der Preis gerade höher als sonst, zeigt die letzte Zeile, womit man an anderen Tagen rechnen muss
    line(5, m and m.usual and "Sonst üblich", m and m.usual and G(m.usual * n), "amber")
  end
  p.box:SetScript("OnTextChanged", function(_, user) if user then p.show() end end)
  local buy = K.Button(p, "Zutaten kaufen", nil, 32, "gold", function()
    local l = FF.Build(p.recipe, p.n(), p.name)
    if not l then say("Du hast schon alle Zutaten dafür.") return end
    FF.Cancel()
    if not FF.Toggle("buy") then say("Die Zutaten für „" .. l.name .. "“ warten im Auktionshaus unter Kaufen auf dich.") end
  end)
  buy:SetPoint("BOTTOMRIGHT", -12, 9)
  function p.set(info)
    local r = recipeOf(info)
    p:SetShown(r ~= nil)
    if not r then return end
    if p.recipe ~= r then p.box:SetText(tostring(r.qty)) end
    p.recipe, p.name = r, r.id > 0 and itemName(r.id) or info.name or "Verzauberung"
    -- im Fenster unten; ist dort zu wenig Platz, darunter
    p:ClearAllPoints(); p:SetPoint("BOTTOMLEFT", 8, 8); p:SetPoint("BOTTOMRIGHT", -8, 8)
    local low, base = form.Reagents and form.Reagents:IsShown() and form.Reagents:GetBottom(), form:GetBottom()
    if low and base and low < base + 132 then
      p:ClearAllPoints(); p:SetPoint("TOPLEFT", ProfessionsFrame, "BOTTOMLEFT", 0, -2); p:SetPoint("TOPRIGHT", ProfessionsFrame, "BOTTOMRIGHT", 0, -2)
    end
    p.show()
  end
  return p
end
local function addCraft()
  local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
  if craftUI or not page or not page.SchematicForm then return craftUI ~= nil end
  craftForm = page.SchematicForm
  craftUI = craftPanel(craftForm)
  hooksecurefunc(craftForm, "Init", function(_, info)
    craftUI.set(info)
    C_Timer.After(0, function() craftUI.set(craftForm:GetRecipeInfo()) end) -- Reagenzien haben erst jetzt ihren Platz
  end)
  craftUI.set(craftForm:GetRecipeInfo())
  local list = page.RecipeList and page.RecipeList.ScrollBox
  if list and ScrollUtil and ScrollUtil.AddInitializedFrameCallback then
    if list:GetView() then list:ForEachFrame(craftRow) end
    ScrollUtil.AddInitializedFrameCallback(list, function(_, row, node) craftRow(row, node) end, FF)
  end
  return true
end

-- ---------- Ereignisse ----------
local E, f = {}, CreateFrame("Frame")
function E.PLAYER_LOGIN() db = FF.db end
function E.TRADE_SKILL_SHOW()
  local tries = 0
  local function try() tries = tries + 1; if not addCraft() and tries < 20 then C_Timer.After(0.1, try) end end
  C_Timer.After(0, try)
  -- die Rezepte sind nicht sofort da
  for _, s in ipairs({ 0.5, 2, 5 }) do C_Timer.After(s, FF.Learn) end
end
-- merkt sich, was Händler verlangen: nur Ware für Gold, die nicht ausgeht
function E.MERCHANT_SHOW()
  if not C_MerchantFrame or not C_MerchantFrame.GetItemInfo then return end
  for i = 1, GetMerchantNumItems() do
    local id, m = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
    if id and m and (m.price or 0) > 0 and not m.hasExtendedCost and m.numAvailable == -1 then db.merchant[id] = math.ceil(m.price / math.max(1, m.stackCount or 1)) end
  end
end
E.MERCHANT_UPDATE = E.MERCHANT_SHOW
function E.MAIL_SHOW()
  mailOpen = true
  if not mailBtn then
    mailBtn = K.Button(MailFrame, "Auktionspost abholen", 190, 30, "gold", function() if taking then return end taking, tries, lastMail = true, 0, nil; mailBtn:Label("Post wird geholt …"); mailBtn:Active(false); takeMail() end)
    mailBtn:SetPoint("BOTTOMLEFT", MailFrame, "TOPLEFT", 60, 4)
  end
  stopMail()
end
function E.MAIL_CLOSED() mailOpen, taking = false, false end
for n in pairs(E) do f:RegisterEvent(n) end
f:SetScript("OnEvent", function(_, e, ...) db = FF.db; if db then E[e](...) end end)

-- Alle Daten an jedem Item, auch fern vom Auktionshaus: Taschen, Bank, Beute, Berufe, Links im Chat
-- Der Graph sitzt in leeren Zeilen des Tooltips, damit der Rahmen von selbst mitwächst
local tipGraphs, TIP_H = {}, 104
local function hideGraph(tt) local h = tipGraphs[tt]; if h then h:Hide() end end
local function addGraph(tt, id)
  if not FF.history[id] then return end
  local v, q = FF.History(id)
  local n = 0
  for _, c in ipairs(v) do if c > 0 then n = n + 1 end end
  local name = tt:GetName()
  if n < 2 or not name then return end
  local h = tipGraphs[tt]
  if not h then
    h = CreateFrame("Frame", nil, tt); tipGraphs[tt] = h; h.graph = FF.NewGraph(h)
    if tt:HasScript("OnTooltipCleared") then tt:HookScript("OnTooltipCleared", hideGraph) end
    tt:HookScript("OnHide", hideGraph)
    -- die Breite steht erst fest, wenn der Tooltip fertig ist
    h:SetScript("OnUpdate", function(self)
      local w = tt:GetWidth()
      if issecretvalue and issecretvalue(w) then w = 260 end
      w = math.floor(math.max(210, math.min(w - 20, 420)))
      if self.drawn == self.want and self.w == w then return end
      self.drawn, self.w = self.want, w
      self:SetSize(w, TIP_H); self.graph.draw(self.v, self.q, w, TIP_H, nil, true)
    end)
  end
  tt:AddLine("Marktwert, 30 Tage. Grau: angebotene Menge", GREY[1], GREY[2], GREY[3])
  tt:AddLine(" ")
  local at = tt:NumLines()
  local line = _G[name .. "TextLeft" .. at]
  if not line then return end
  local size = line:GetStringHeight()
  if issecretvalue and issecretvalue(size) or not size or size < 8 then size = 12 end
  for _ = 2, math.ceil((TIP_H + 4) / (size + 2)) do tt:AddLine(" ") end
  h.v, h.q, h.want = v, q, FF.key .. id .. ":" .. FF.Stand()
  h:ClearAllPoints(); h:SetPoint("TOPLEFT", line, "TOPLEFT", 0, -2); h:SetSize(h.w or 210, TIP_H); h:Show()
end
-- Gebundene Items lassen sich nicht verkaufen, dort steht nur der Entzauberungswert
local BOUND = {}
for _, k in ipairs({ "ITEM_SOULBOUND", "ITEM_BIND_ON_PICKUP", "ITEM_BIND_QUEST", "ITEM_ACCOUNTBOUND", "ITEM_BIND_TO_ACCOUNT", "ITEM_BNETACCOUNTBOUND", "ITEM_BIND_TO_BNETACCOUNT" }) do if _G[k] then BOUND[_G[k]] = true end end
local function isBound(tt, id, link)
  local info = { C_Item.GetItemInfo(link or id) }
  local bind = info[14]
  if bind == 1 or bind == 4 then return true end -- beim Aufheben gebunden, Questgegenstand
  -- Rezepte zeigen weiter unten auch die Bindung des fertigen Items, die zählt nicht
  local name = tt:GetName()
  for i = 2, math.min(tt:NumLines(), info[12] == 9 and 3 or 7) do
    local l = name and _G[name .. "TextLeft" .. i]
    local s = l and l:GetText()
    if s and not (issecretvalue and issecretvalue(s)) and BOUND[s] then return true end
  end
  return false
end
local function addInfo(tt, id, link)
  if not id or not db or not FF.items then return false end
  local bound = isBound(tt, id, link)
  local x = FF.items[id]
  local title = tt:GetName() and _G[tt:GetName() .. "TextLeft1"]
  title = title and title:GetText()
  if issecretvalue and issecretvalue(title) then title = nil end
  local v, known = FF.Variant(id, link, title)
  if v and (known or not x) then x = v end
  if bound then x = nil end
  local ench, mat = FF.Disenchant(link or id)
  if not ench and link then ench, mat = FF.Disenchant(id) end
  -- Ausrüstung ab grün bekommt immer eine Antwort, auch wenn nichts bekannt ist
  local _, _, _, _, _, class = C_Item.GetItemInfoInstant(id)
  local gear = (class == 2 or class == 4) and (C_Item.GetItemQualityByID(link or id) or 0) >= 2
  local make, cheap
  if not bound then make, cheap = FF.MakeText(id, x) end
  if not x and not ench and not make and (bound or not gear) then return false end
  local function row(l, v, c) c = c or WHITE; tt:AddDoubleLine(l, v, SOFT[1], SOFT[2], SOFT[3], c[1], c[2], c[3]) end
  tt:AddLine(" ")
  tt:AddDoubleLine("Market Goblin", "Stand " .. date(GetServerTime() - FF.Stand() > 86400 and "%d.%m. %H:%M" or "%H:%M", FF.Stand()), GOLD[1], GOLD[2], GOLD[3], GREY[1], GREY[2], GREY[3])
  if ench then
    local sale = x and FF.Net((FF.Now(x))) or 0
    row("Entzaubern bringt etwa", M(ench), ench > sale and GOLD or WHITE)
    row("Meist", (mat[2] == mat[3] and mat[2] or mat[2] .. "-" .. mat[3]) .. "x " .. (itemName(mat[1]) or "lädt …") .. " (" .. math.floor(mat[4] * 100 + 0.5) .. " %)", GREY)
    if x and x.sold > 0 then row("Besser", ench > sale and "entzaubern" or "verkaufen", ench > sale and GOLD or GREEN) end
  end
  if bound then return true end
  if make then row("Herstellungskosten", make, cheap and GREEN or nil) end
  if not x then row("Marktwert", "keine Daten", GREY) return true end
  row(x.mixed and "Marktwert (alle Varianten)" or "Marktwert", M(x.mkt)); row("Günstigstes Angebot", x.minp and M(x.minp) or "gerade keins", x.minp and WHITE or GREY)
  -- gekauft wird bei Varianten nur auf den gemeinsamen Verkaufsschnitt hin, nicht auf den geschätzten höheren Preis
  local careful = x
  if x.safe and x.safe < x.target then careful = {}; for k, e in pairs(x) do careful[k] = e end; careful.target = x.safe end
  local fl = FF.Flip(id, 1, nil, x ~= FF.items[id] and careful or nil)
  local now, usual = FF.Now(careful)
  row("Im AH verkaufen für", M(now), GOLD)
  local shop = select(11, C_Item.GetItemInfo(link or id)) or db.vendor[id]
  if shop then
    row("Händler zahlt", shop > 0 and M(shop) or "nichts")
    row("Besser verkaufen", shop > FF.Net(now) - FF.Lost(id, x, (FF.Risk(id, x))) and "beim Händler" or "im Auktionshaus", GOLD)
  end
  if usual then row("Sonst üblich", M(usual), PEACH) end
  local dep = FF.DepositOne(id); if dep then row("Anzahlung", M(math.ceil(dep))) end
  if fl and (fl.deal or x.rare) and fl.profit > 0 and fl.buy <= fl.max then
    row("Kaufen lohnt bis", M(fl.max)); row("Dann im AH verkaufen für", M(fl.target)); row("Gewinn pro Stück", M(fl.profit), GOLD)
    row("Risiko", FF.RISK[fl.risk][1], RC[fl.risk])
  end
  row((known or x.mixed) and "Verkäufe pro Tag (alle Varianten)" or "Verkäufe pro Tag", x.sold > 0 and tostring(x.sold) or "weniger als 1")
  local w, c = FF.word(x); c = C[c]; row("Prognose", w, c)
  if x.dir > 0 then row("In 3 Tagen etwa", M(x.lo) .. " bis " .. M(x.hi), c) end
  local paid = FF.Paid(id); if paid then row("Du hast bezahlt", M(paid)) end
  local nt, nb = FF.Note(id); if nt then tt:AddLine(nt .. ": " .. nb, PEACH[1], PEACH[2], PEACH[3], true) end
  if not known and not x.mixed then addGraph(tt, id) end
  return true
end
-- Vollständiger Link des gezeigten Items, nur er verrät „des Bären“. Im Beutel nennt das Spiel statt des Links oft nur
-- die Kennung (guid). Ein Link mit anderer ID gehört zum Ergebnis eines Rezepts und zählt nicht.
function FF.LinkOf(tt, d, link)
  if not d then return link end
  local function good(l)
    if issecretvalue and issecretvalue(l) then return nil end
    return type(l) == "string" and tonumber(l:match("item:(%d+)")) == d.id and l or nil
  end
  local function try(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    return ok and (good(a) or good(b)) or nil
  end
  local guid = d.guid
  if issecretvalue and issecretvalue(guid) then guid = nil end
  local l = guid and try(C_Item.GetItemLinkByGUID, guid) or good(link)
  local info = tt.processingInfo
  local a = type(info) == "table" and info.getterArgs
  if not l and type(a) == "table" then
    local get = ({ GetBagItem = C_Container.GetContainerItemLink, GetInventoryItem = GetInventoryItemLink, GetLootItem = GetLootSlotLink, GetLootRollItem = GetLootRollItemLink })[info.getterName]
    l = try(get, a[1], a[2])
  end
  return l or try(tt.GetItem, tt)
end
-- Die angelegten Taschen selbst bleiben ohne Preise, eine gleiche Tasche zum Verkaufen im Beutel nicht
function FF.IsWornBag(tt, d)
  local o = tt.GetOwner and tt:GetOwner()
  local name = o and o.GetName and o:GetName()
  if type(name) == "string" and not (issecretvalue and issecretvalue(name)) and name:find("^CharacterBag%dSlot$") then return true end
  local guid = d and d.guid
  if not guid or issecretvalue and issecretvalue(guid) then return false end
  for bag = 1, 5 do
    local slot = C_Container.ContainerIDToInventoryID(bag)
    local loc = slot and ItemLocation:CreateFromEquipmentSlot(slot)
    if loc and loc:IsValid() and C_Item.GetItemGUID(loc) == guid then return true end
  end
  return false
end
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, d)
  if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
  local id = d and d.id
  if issecretvalue and issecretvalue(id) then return end
  local link = d and d.hyperlink
  if issecretvalue and issecretvalue(link) then link = nil end
  if tt == GameTooltip and FF.IsWornBag(tt, d) then return end
  addInfo(tt, id, FF.LinkOf(tt, d, link))
end)
-- Lootfenster und Würfelfenster: Fehlen die Zeilen dort, kommen sie über den Link des Items dazu
local function hasInfo(tt)
  for i = 1, tt:NumLines() do
    local l = _G["GameTooltipTextLeft" .. i]
    local s = l and l:GetText()
    if s and not (issecretvalue and issecretvalue(s)) and s == "Market Goblin" then return true end
  end
  return false
end
local function fromLink(getLink)
  return function(tt, slot)
    local link = slot and getLink(slot)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id and not hasInfo(tt) and addInfo(tt, id, link) then tt:Show() end
  end
end
if GameTooltip.SetLootItem then hooksecurefunc(GameTooltip, "SetLootItem", fromLink(GetLootSlotLink)) end
if GameTooltip.SetLootRollItem then hooksecurefunc(GameTooltip, "SetLootRollItem", fromLink(GetLootRollItemLink)) end
