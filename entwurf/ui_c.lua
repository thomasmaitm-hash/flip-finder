
-- ---------- Liste ----------
-- ents: { t = Art, h = Höhe, y = Lage, ... }. Gezeichnet wird nur, was zu sehen ist; jede Zeile behält ihr Feld, solange sie sichtbar ist.
local GAP, CARD = 8, 56
local pools, live, det = {}, {}, nil
local POOL = {}
local function myAmount(d) return amount(d) end
local function lines(parent, n, w)
  local t = {}
  for i = 1, n do
    local l, v = K.Text(parent, 12, "muted"), K.Text(parent, 12, "text")
    v:SetJustifyH("RIGHT"); t[i] = { l = l, v = v, w = w }
  end
  return t
end
-- Aufgeklappter Teil: Verlauf, Angebote, Rechnung. Es ist immer nur eine Karte offen, deshalb genügt einer.
local OFFERS, BILL = 6, 8
local function makeDetail()
  det = CreateFrame("Frame", nil, list.child); det:SetSize(CW, 10); det:Hide()
  det.h1, det.h2, det.h3 = K.Text(det, 12, "text", true), K.Text(det, 12, "text", true), K.Text(det, 12, "text", true)
  det.h1:SetPoint("TOPLEFT", 16, 0); det.h2:SetPoint("TOPLEFT", 282, 0); det.h3:SetPoint("TOPLEFT", 460, 0)
  det.plot = CreateFrame("Frame", nil, det); det.plot:SetPoint("TOPLEFT", 16, -22); det.plot:SetSize(244, 112); det.graph = FF.NewGraph(det.plot)
  det.empty = K.Text(det, 12, "faint"); det.empty:SetPoint("TOPLEFT", 16, -24); det.empty:SetWidth(230); det.empty:SetWordWrap(true)
  det.rows = {}
  for i = 1, OFFERS + 1 do
    local b = CreateFrame("Button", nil, det); b:SetSize(162, 18); b:SetPoint("TOPLEFT", 276, -20 - (i - 1) * 19)
    b.mark = b:CreateTexture(nil, "BACKGROUND"); b.mark:SetTexture("Interface\\Buttons\\WHITE8X8"); K.Tint(b.mark, "accent", 0.18); b.mark:SetAllPoints()
    b.l, b.v = K.Text(b, 12, "muted"), K.Text(b, 12, "text"); b.l:SetPoint("LEFT", 6, 0); b.v:SetPoint("RIGHT", -4, 0); b.v:SetJustifyH("RIGHT")
    b:SetScript("OnClick", function(self) if self.upTo and det.d then setAmount(det.d, self.upTo) end end)
    det.rows[i] = b
  end
  det.bill = lines(det, BILL)
  for i, r in ipairs(det.bill) do r.l:SetPoint("TOPLEFT", 460, -22 - (i - 1) * 19); r.v:SetPoint("TOPRIGHT", -16, -22 - (i - 1) * 19) end
  det.note = K.Text(det, 12, "muted"); det.note:SetWidth(CW - 32); det.note:SetWordWrap(true)
  det.a, det.b = K.Button(det, "", nil, 28, "plain", function() det.fa() end), K.Button(det, "", nil, 28, "plain", function() det.fb() end)
  -- Preis und Laufzeit beim Verkaufen
  det.pl = K.Text(det, 12, "muted"); det.pl:SetText("Preis pro Stück")
  det.price = K.Field(det, 112, 28, "RIGHT")
  det.price.box:SetScript("OnTextChanged", function(e, user)
    if not user or not det.d or stage then return end
    local p = FF.Parse(e:GetText()); slot(det.d).price = p; det.price.edge:Set(p and "accent" or "red"); draw(true)
  end)
  det.time = {}
  for i, h in ipairs(FF.HOURS) do det.time[i] = K.Button(det, h .. " Std.", nil, 28, "chip", function() if stage then return end db.dur = i; draw() end) end
  det:EnableMouseWheel(true)
  det:SetScript("OnMouseWheel", function(_, delta)
    local d = det.d
    local L = d and slot(d).L
    if L and det.offers and #L.all > OFFERS + 1 and det.overOffers() then det.from = math.max(0, math.min(#L.all - OFFERS - 1, (det.from or 0) - delta * 3)); draw()
    else list:To(list.offset - delta * 64) end
  end)
  function det.overOffers()
    if not GetCursorPosition or not det:GetLeft() then return false end
    local x = GetCursorPosition() / det:GetEffectiveScale() - det:GetLeft()
    return x > 270 and x < 446
  end
end
local function noteHeight(t) det.note:SetText(t or ""); return t and t ~= "" and math.ceil(det.note:GetStringHeight()) + 10 or 0 end
-- füllt den aufgeklappten Teil und gibt seine Höhe zurück
local function fillDetail(d, n, keepPrice)
  local m = MORE[d.kind] and MORE[d.kind](d, n) or { t3 = {} }
  if det.d == nil or det.d.key ~= d.key then det.from = 0 end
  det.d, det.offers = d, m.offers
  -- Verlauf
  local v, q = FF.History(d.id or 0)
  local has = det.graph.draw(v, q, 244, 112, m.fan, true)
  det.h1:SetText("Preis der letzten 30 Tage"); det.empty:SetText(has and "" or d.green or d.no and "Für einzelne Varianten gibt es keinen Verlauf." or "Für dieses Item gibt es keinen Verlauf.")
  -- Angebote oder Zutaten
  for _, r in ipairs(det.rows) do r:Hide(); r.upTo = nil; r.mark:Hide() end
  local function put(i, l, val, c, upTo, on)
    local r = det.rows[i]; r.l:SetText(l); r.v:SetText(val); r.l:Color(on and "text" or "muted"); r.v:Color(c or "text"); r.upTo = upTo; r.mark:SetShown(on or false); r:Show()
  end
  local used = 0
  if m.offers then
    local s = slot(d)
    local L = s.L
    det.h2:SetText("Angebote")
    if not atAH then put(1, "Siehst du im Auktionshaus", ""); used = 1
    elseif d.no then put(1, "Erst suchen", ""); used = 1
    elseif not L then put(1, s.busy and "Lädt …" or s.late and "Keine Antwort" or "Noch nicht geladen", ""); used = 1
    elseif #L.all == 0 then put(1, "Gerade keine", ""); used = 1
    else
      local max, seen, from = #L.all > OFFERS + 1 and OFFERS or OFFERS + 1, 0, det.from or 0
      local buying = d.kind ~= "bag" and d.kind ~= "own"
      for i, o in ipairs(L.all) do
        local free = o[2] - o[3]
        local take = buying and math.max(0, math.min(free, n - seen)) or 0
        seen = seen + free
        if i > from and i <= from + max then
          local text = take > 0 and take < free and count(take) .. " von " .. count(o[2]) or count(o[2]) .. " Stück"
          if o[3] > 0 then text = text .. (o[3] == o[2] and " (deine)" or " (" .. o[3] .. " deine)") end
          used = used + 1; put(used, text, G(o[1]), m.max and o[1] > m.max and "faint" or nil, buying and free > 0 and seen or nil, take > 0)
        end
      end
      if #L.all > OFFERS + 1 then local left = #L.all - from - max; used = used + 1; put(used, left > 0 and "und " .. left .. " weitere Preise" or "Ende der Liste", "", "faint") end
    end
  else
    det.h2:SetText(m.h2 or "")
    for i, l in ipairs(m.t2 or {}) do if i <= OFFERS + 1 then put(i, l[1], l[2]); used = i end end
  end
  -- Rechnung
  det.h3:SetText(#m.t3 > 0 and "Rechnung" or "")
  local k = 0
  for i = 1, 12 do
    local l = m.t3[i]
    if l and k < BILL then k = k + 1; local r = det.bill[k]; r.l:SetText(l[1]); r.v:SetText(l[2]); r.v:Color(l[3] or "text") end
  end
  for i = k + 1, BILL do det.bill[i].l:SetText(""); det.bill[i].v:SetText("") end
  local h = 22 + math.max(118, k * 19, used * 19)
  det.note:ClearAllPoints(); det.note:SetPoint("TOPLEFT", 16, -h - 4)
  h = h + noteHeight(m.note)
  -- Preisfeld und Knöpfe
  local bag = m.price and true or false
  det.pl:SetShown(bag); det.price:SetShown(bag)
  for _, b in ipairs(det.time) do b:SetShown(bag) end
  det.a:SetShown(m.a ~= nil); det.b:SetShown(m.b ~= nil)
  local x = -12
  if m.a then det.fa = m.a[2]; det.a:Label(m.a[1]); det.a:ClearAllPoints(); det.a:SetPoint("TOPRIGHT", x, -h - 4); x = x - det.a:GetWidth() - 8 end
  if m.b then det.fb = m.b[2]; det.b:Label(m.b[1]); det.b:ClearAllPoints(); det.b:SetPoint("TOPRIGHT", x, -h - 4) end
  if bag then
    det.pl:ClearAllPoints(); det.pl:SetPoint("TOPLEFT", 16, -h - 11)
    det.price:ClearAllPoints(); det.price:SetPoint("TOPLEFT", 116, -h - 4)
    if not keepPrice then local p = priceOf(d); det.price.box:SetText(p and M(p) or ""); det.price.edge:Set("line") end
    local tx = 244
    for i, b in ipairs(det.time) do b:ClearAllPoints(); b:SetPoint("TOPLEFT", tx, -h - 4); b:Style(db.dur == i and "accent" or "chip"); tx = tx + b:GetWidth() + 6 end
  end
  if bag or m.a or m.b then h = h + 36 end
  h = h + 10
  det:SetHeight(h)
  return h
end

function POOL.card()
  local c = K.Card(list.child, CW, CARD)
  c:EnableMouse(true)
  c:SetScript("OnMouseUp", function(_, btn)
    local d = c.d
    if not d or stage or btn == "RightButton" then return end
    if MORE[d.kind] == nil then return end
    open = open ~= d.key and d.key or nil
    if open and d.ask and not fresh(d) then query(d) end
    draw()
  end)
  c.ic = K.ItemIconFrame(c); c.ic:SetPoint("TOPLEFT", 10, -10); c.ic:EnableMouse(true)
  c.ic:SetScript("OnEnter", function(self) if c.d and c.d.id then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); FF.RowTip(c.d); GameTooltip:Show() end end)
  c.ic:SetScript("OnLeave", function() GameTooltip:Hide() end)
  c.ic:SetScript("OnMouseUp", function(_, btn) c:GetScript("OnMouseUp")(c, btn) end)
  c.name, c.sub = K.Text(c, 14, "text", true), K.Text(c, 12, "muted"); c.name:SetPoint("TOPLEFT", 56, -12); c.sub:SetPoint("TOPLEFT", 56, -31)
  c.risk, c.rl = K.Text(c, 13, "accent", true), K.Text(c, 11, "faint"); c.risk:SetPoint("TOPLEFT", 326, -13); c.rl:SetPoint("TOPLEFT", 326, -31)
  c.gain, c.gl = K.Text(c, 13, "text", true), K.Text(c, 11, "faint")
  c.gain:SetPoint("TOPRIGHT", c, "TOPLEFT", 486, -13); c.gl:SetPoint("TOPRIGHT", c, "TOPLEFT", 486, -31); c.gain:SetJustifyH("RIGHT"); c.gl:SetJustifyH("RIGHT")
  c.minus = K.Button(c, "−", 26, 26, "plain", function() setAmount(c.d, myAmount(c.d) - (c.d.step or 1)) end); c.minus:SetPoint("TOPLEFT", 498, -15)
  c.plus = K.Button(c, "+", 26, 26, "plain", function() setAmount(c.d, myAmount(c.d) + (c.d.step or 1)) end); c.plus:SetPoint("TOPLEFT", 564, -15)
  c.qty = K.Box(c, 14, "CENTER", true); c.qty:SetSize(40, 26); c.qty:SetPoint("TOPLEFT", 524, -15); c.qty:SetNumeric(true); c.qty:SetMaxLetters(5); c.qty:SetTextColor(K.C.gold[1], K.C.gold[2], K.C.gold[3])
  c.qty:SetScript("OnEditFocusGained", function(e) c.typing = true; e:HighlightText() end)
  c.qty:SetScript("OnEditFocusLost", function(e) c.typing = nil; e:HighlightText(0, 0); if c.d then draw() end end)
  c.qty:SetScript("OnTextChanged", function(e, user) local n = user and tonumber(e:GetText()); if n and n > 0 and c.d then setAmount(c.d, n) end end)
  c.fixed = K.Text(c, 14, "gold", true); c.fixed:SetPoint("TOP", c, "TOPLEFT", 544, -20)
  c.btn = K.Button(c, "Kaufen", 92, 32, "gold", function() if c.face and c.face.go and not c.face.off then c.face.go() end end); c.btn:SetPoint("TOPLEFT", 602, -12)
  function c.fill(e, keepPrice)
    local d = e.d
    c.d = d
    local n = amount(d)
    local o = FACE[d.kind](d, n)
    c.face = o
    c.ic.icon:SetTexture(d.icon or d.id and C_Item.GetItemIconByID(d.id) or 134400)
    local col = d.id and quality(d.link and not d.no and d.link or d.id) or K.C.text
    c.ic:Set(d.icon or d.id and C_Item.GetItemIconByID(d.id) or 134400, col)
    c.name:SetText(nameOf(d)); c.name:Color(col); c.sub:SetText(o.sub or ""); c.sub:Color(o.warn or "muted")
    local word, wc = o.word, o.wc
    if o.risk then word, wc = RN[o.risk], RC[o.risk] end
    c.name:SetWidth(word and 262 or 300); c.sub:SetWidth(word and 266 or 320)
    c.risk:SetText(word or ""); c.risk:Color(wc or "muted"); c.rl:SetText(word and (o.risk and "Risiko" or "Nächste 3 Tage") or "")
    c.gain:SetText(o.gain or ""); c.gain:Color(o.bad and "red" or "text"); c.gl:SetText(o.gl or "")
    local pick = not o.fixed and d.kind ~= "price" and d.kind ~= "log" and o.btn ~= nil
    c.minus:SetShown(pick); c.plus:SetShown(pick); c.qty:SetShown(pick); c.fixed:SetShown(o.fixed ~= nil); c.fixed:SetText(o.fixed and count(o.fixed) or "")
    if pick then c.minus:Active(n > 1); c.plus:Active(n < most(d)); if not c.typing then c.qty:SetText(tostring(n)) end end
    c.btn:SetShown(o.btn ~= nil)
    if o.btn then c.btn:Label(o.btn); c.btn:Style(o.style or "gold"); c.btn:Active(not o.off) end
    c:Highlight(open == d.key or e.first or false)
    local h = CARD
    if open == d.key then
      det:SetParent(c); det:ClearAllPoints(); det:SetPoint("TOPLEFT", 0, -64); det:SetFrameLevel(c:GetFrameLevel() + 2); det:Show()
      h = 64 + fillDetail(d, n, keepPrice)
    end
    c:SetHeight(h)
    return h
  end
  return c
end
function POOL.head()
  local h = CreateFrame("Frame", nil, list.child); h:SetSize(CW, 20)
  h.t, h.n = K.Text(h, 13, "muted", true), K.Text(h, 13, "faint"); h.t:SetPoint("LEFT", 2, 0); h.n:SetPoint("LEFT", h.t, "RIGHT", 6, 0)
  h.r = K.Button(h, "", nil, 22, "chip", function() h.go() end, true); h.r:SetPoint("RIGHT", 0, 0)
  function h.fill(e) h.t:SetText(e.text); h.t:Color(e.color or "muted"); h.n:SetText(e.n and tostring(e.n) or e.sub or ""); h.r:SetShown(e.link ~= nil); if e.link then h.r:Label(e.link[1]); h.go = e.link[2] end return 20 end
  return h
end
function POOL.chips()
  local h = CreateFrame("Frame", nil, list.child); h:SetSize(CW, 28); h.b = {}
  function h.fill(e)
    for _, b in ipairs(h.b) do b:Hide() end
    local x, y = 0, 0
    if e.label then h.l = h.l or K.Text(h, 13, "text", true); h.l:SetPoint("TOPLEFT", 2, -7); x = 250 end
    if h.l then h.l:SetText(e.label or "") end
    for i, o in ipairs(e.items) do
      local b = h.b[i]
      if not b then b = K.Button(h, "", nil, 28, "chip", function() h.b[i].go() end, true); h.b[i] = b end
      b.go = o[3]; b:Label(o[1]); b:Style(o[2] and "accent" or o[4] or "chip")
      if x + b:GetWidth() > CW then x, y = 0, y + 34 end
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, -y); b:Show(); x = x + b:GetWidth() + 6
    end
    return y + 28
  end
  return h
end
function POOL.text()
  local h = CreateFrame("Frame", nil, list.child); h:SetSize(CW, 20); h.t = K.Text(h, 13, "faint"); h.t:SetPoint("TOPLEFT", 2, -2); h.t:SetWidth(CW - 10); h.t:SetWordWrap(true)
  function h.fill(e) h.t:SetText(e.text); h.t:Color(e.color or "faint"); return math.ceil(h.t:GetStringHeight()) + 4 end
  return h
end
-- Schalter und Zeilen mit Knöpfen: Einkaufslisten, Einstellungen
function POOL.row()
  local h = K.Card(list.child, CW, 52)
  h.t, h.s = K.Text(h, 14, "text", true), K.Text(h, 12, "muted"); h.t:SetPoint("TOPLEFT", 14, -10); h.s:SetPoint("TOPLEFT", 14, -29); h.s:SetWidth(440)
  h.sw = K.Switch(h, function() h.e.set(not h.e.on); refresh() end); h.sw:SetPoint("RIGHT", -14, 0)
  h.a = K.Button(h, "", nil, 32, "gold", function() h.e.a[2]() end); h.b = K.Button(h, "", nil, 32, "plain", function() h.e.b[2]() end); h.a:SetPoint("RIGHT", -12, 0); h.b:SetPoint("RIGHT", h.a, "LEFT", -8, 0)
  function h.fill(e)
    h.e = e; h.t:SetText(e.text); h.s:SetText(e.sub or ""); h.sw:SetShown(e.set ~= nil); if e.set then h.sw:Set(e.on) end
    h.a:SetShown(e.a ~= nil); h.b:SetShown(e.b ~= nil); if e.a then h.a:Label(e.a[1]); h.a:Style(e.a[3] or "gold") end if e.b then h.b:Label(e.b[1]) end
    return 52
  end
  return h
end
function POOL.field()
  local h = CreateFrame("Frame", nil, list.child); h:SetSize(CW, 34)
  h.f = K.Field(h, 470, 34); h.b = K.Button(h, "", nil, 32, "plain", function() h.e.go(h.f.box:GetText()); h.f.box:SetText(""); h.f.box:ClearFocus() end); h.f:SetPoint("TOPLEFT", 0, 0); h.b:SetPoint("LEFT", h.f, "RIGHT", 8, 0)
  h.hint = K.Text(h.f, 12, "faint"); h.hint:SetPoint("LEFT", 9, 0); h.f.box:SetMaxLetters(0)
  h.f.box:SetScript("OnTextChanged", function(e) h.hint:SetShown(e:GetText() == "") end)
  function h.fill(e) h.e = e; h.hint:SetText(e.hint); h.b:Label(e.button); return 34 end
  return h
end
-- Zahlen nebeneinander, darunter der Gewinn je Tag als Balken
function POOL.stats()
  local h = K.Card(list.child, CW, 150); h.c, h.bars, h.days = {}, {}, {}
  for i = 1, 4 do local v, l = K.Text(h, 16, "text", true), K.Text(h, 11, "faint"); v:SetPoint("TOPLEFT", 16 + (i - 1) * 172, -13); l:SetPoint("TOPLEFT", 16 + (i - 1) * 172, -35); h.c[i] = { v = v, l = l } end
  h.zero = h:CreateTexture(nil, "ARTWORK"); h.zero:SetTexture("Interface\\Buttons\\WHITE8X8"); K.Tint(h.zero, "edge"); h.zero:SetSize(CW - 32, 1)
  function h.fill(e)
    for i, c in ipairs(h.c) do local s = e.stats[i]; c.v:SetText(s[2]); c.v:Color(s[3] or "text"); c.l:SetText(s[1]) end
    local hi, lo = 1, 0
    for i = 0, e.days - 1 do local p = e.by[i] or 0; hi, lo = math.max(hi, p), math.min(lo, p) end
    local H, w = 62, (CW - 32) / e.days
    local base = 20 + H * -lo / (hi - lo)
    h.zero:ClearAllPoints(); h.zero:SetPoint("BOTTOMLEFT", 16, base)
    for i = 1, 30 do
      local b, l = h.bars[i], h.days[i]
      if not b then b = h:CreateTexture(nil, "ARTWORK"); b:SetTexture("Interface\\Buttons\\WHITE8X8"); h.bars[i] = b; l = K.Text(h, 10, "faint"); h.days[i] = l end
      local p = i <= e.days and (e.by[e.days - i] or 0) or nil
      b:SetShown(p ~= nil and p ~= 0); l:SetShown(p ~= nil and (e.days <= 7 or i % 5 == 1))
      if p then
        local x = 16 + (i - 1) * w
        b:ClearAllPoints(); b:SetSize(math.max(3, math.min(40, w - 4)), math.max(2, math.abs(p) / (hi - lo) * H)); b:SetPoint(p >= 0 and "BOTTOMLEFT" or "TOPLEFT", h, "BOTTOMLEFT", x + math.max(0, (w - math.min(40, w - 4)) / 2), base); K.Tint(b, p >= 0 and "accent" or "red")
        l:ClearAllPoints(); l:SetPoint("BOTTOM", h, "BOTTOMLEFT", x + w / 2, 5); l:SetText(e.days - i == 0 and "heute" or date("%d.%m.", GetServerTime() - (e.days - i) * 86400))
      end
    end
    return 150
  end
  return h
end
-- Neuigkeit mit anklickbaren Items
function POOL.news()
  local h = K.Card(list.child, CW, 60); h.b = {}
  h.t, h.d, h.s = K.Text(h, 13, "text", true), K.Text(h, 11, "faint"), K.Text(h, 12, "muted")
  h.t:SetPoint("TOPLEFT", 14, -11); h.t:SetWidth(540); h.t:SetWordWrap(true); h.d:SetPoint("TOPRIGHT", -14, -12); h.d:SetJustifyH("RIGHT"); h.s:SetWidth(CW - 28); h.s:SetWordWrap(true)
  function h.fill(e)
    h.t:SetText(e.text); h.d:SetText(e.when); h.s:SetText(e.body or "")
    local y = 11 + math.ceil(h.t:GetStringHeight()) + 6
    h.s:ClearAllPoints(); h.s:SetPoint("TOPLEFT", 14, -y); if e.body then y = y + math.ceil(h.s:GetStringHeight()) + 6 end
    for _, b in ipairs(h.b) do b:Hide() end
    local x = 12
    for i, id in ipairs(e.ids or {}) do
      if i > 12 then break end
      local b = h.b[i]
      if not b then b = K.Button(h, "", nil, 26, "plain", function(self) FF.SearchAH(self.id) end); h.b[i] = b; b:HookScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetItemByID(self.id); GameTooltip:Show() end); b:HookScript("OnLeave", function() GameTooltip:Hide() end) end
      b.id = id; b:Label(itemName(id) or "lädt …")
      if x + b:GetWidth() > CW - 12 then x, y = 12, y + 32 end
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, -y); b:Show(); x = x + b:GetWidth() + 6
    end
    if #(e.ids or {}) > 0 then y = y + 32 end
    h:SetHeight(y + 6)
    return y + 6
  end
  return h
end
local ESTIMATE = { head = 20, card = CARD, chips = 28, text = 24, row = 52, field = 34, stats = 150, news = 70 }
local function keyOf(e, i) return e.t .. (e.d and e.d.key or e.id or i) end
-- Feld für eine Zeile: dasselbe wie vorher, sonst ein freies
local function widget(e, i, used)
  local key = keyOf(e, i)
  local w = live[key]
  if w then return w, key end
  pools[e.t] = pools[e.t] or {}
  for _, p in ipairs(pools[e.t]) do if not used[p] and not (p.key and live[p.key] == p and used.keep[p.key]) then w = p break end end
  if not w then w = POOL[e.t](); table.insert(pools[e.t], w) end
  if w.key and live[w.key] == w then live[w.key] = nil end
  if w.qty and w.key ~= key then w.qty:ClearFocus(); w.typing = nil end
  w.key = key; live[key] = w
  return w, key
end
local drawing
local function paint(keepPrice)
  if drawing then return end
  drawing = true
  local view = f:IsShown() and list:GetHeight() or 0
  -- Höhen: gezeichnete Zeilen kennen ihre genaue Höhe, der Rest ist geschätzt
  local used, y = { keep = {} }, 2
  for i, e in ipairs(ents) do used.keep[keyOf(e, i)] = true end
  local seenOpen
  local top = list.offset
  for i, e in ipairs(ents) do
    if e.t == "head" and i > 1 then y = y + 8 end
    local h = e.h or ESTIMATE[e.t]
    local isOpen = e.d and e.d.key == open
    if y + h >= top - 60 and y <= top + view + 60 or isOpen then
      local w = widget(e, i, used)
      used[w] = true
      if isOpen then seenOpen = true end
      e.h = w.fill(e, keepPrice); h = e.h
      w:ClearAllPoints(); w:SetPoint("TOPLEFT", 0, -y); w:Show()
    end
    y = y + h + GAP
  end
  for _, p in pairs(pools) do for _, w in ipairs(p) do if not used[w] then w:Hide(); if w.key and live[w.key] == w then live[w.key] = nil end w.key = nil end end end
  if not seenOpen and det then det:Hide(); det.d = nil end
  drawing = nil
  list:Fit(y + 4)
end
local lastOffset = 0
list.OnMove = function() if not drawing and list.offset ~= lastOffset then lastOffset = list.offset; paint(true) end end
draw = function(keepPrice) if db and f:IsShown() then FF.Head(); paint(keepPrice or det and det.price.box.HasFocus and det.price.box:HasFocus()) end end

-- ---------- Inhalte der Bereiche ----------
local BUILD = {}
local filter = "" -- Text im Suchfeld
local function add(t, e) e.t = t; ents[#ents + 1] = e; return e end
local function hit(id, name)
  if filter == "" then return true end
  name = name or itemName(id)
  return name ~= nil and name:lower():find(filter, 1, true) ~= nil
end
local function gone(key) local at = done[key]; return at and GetTime() - at < 900 end
-- Gold, das für eine Ware noch ausgegeben werden darf; was davon schon auf Lager liegt, zählt mit
local function room(id, price)
  local s = db.stock[id]
  return math.max(0, math.floor((FF.Share(GetMoney()) - (s and s[2] or 0)) / price)), s and s[1] or 0
end
-- sinnvolle Menge zum Flippen: höchstens ein Zehntel eines Tages und ein Fünftel des Goldes
local function flipN(d, x, fl, L)
  local most, have = room(d.id, fl.buy)
  local cap = math.max(1, math.floor(x.sold / 10)) - (x.sold >= 10 and have or 0)
  if L then return math.min(FF.FlipCount(L.offers, fl.max, x.sold, GetMoney()), math.max(1, math.min(cap, most))) end
  return math.max(1, math.min(cap, most))
end
local SORTS = {
  { "Gewinn zusammen", function(e) return e.gain * e.n end },
  { "Gewinn pro Stück", function(e) return e.gain end },
  { "Risiko", function(e) return -e.risk * 1e9 + e.gain * e.n end },
}
-- alles, was sich gerade zu kaufen lohnt
local function deals()
  local out, money = {}, GetMoney()
  local function put(d, gain, n, risk) d.ask, d.buy = not d.no, true; d.n = n; out[#out + 1] = { d = d, gain = gain, n = n, risk = risk, sure = fresh(d) ~= nil or (d.x.nextAt ~= nil) } end
  for id, x in pairs(FF.items) do
    local key = "f" .. id
    if x.usual and x.minp <= money and not gone(key) then
      local fl = FF.Flip(id, 1)
      if fl and fl.deal and fl.profit >= 300 and fl.buy <= fl.max and hit(id) then
        local most, have = room(id, fl.buy)
        if most > 0 and (have == 0 or x.sold >= 10 and have < x.sold / 10) then
          local d = { key = key, kind = "flip", id = id, x = x }
          d.tip = function(L) local now = FF.Flip(id, 1, L.offers[1] and L.offers[1][1]); return now and flipN(d, x, now, L) or 1 end
          put(d, fl.profit, flipN(d, x, fl), fl.risk)
        end
      end
    end
  end
  for _, c in ipairs((FF.Tips(money, function(id) return gone("t" .. id) end))) do
    if hit(c.id) then
      local d = { key = "t" .. c.id, kind = "fest", id = c.id, x = FF.items[c.id], c = c }
      d.tip = function(L) local n, got = c.n, 0; for _, o in ipairs(L.offers) do if o[1] > c.max then break end got = got + o[2] end return math.min(n, math.max(1, got)) end
      put(d, c.gain, c.n, c.risk)
    end
  end
  -- der Händler zahlt mehr: kein Risiko, deshalb so viel wie da ist
  local function shopDeal(d, price)
    local x = d.x
    if gone(d.key) or x.minp <= 0 or price - x.minp < 20 or x.minp > money then return end
    d.kind, d.price = "vendor", price
    d.tip = function(L) local n, gold = 0, GetMoney(); for _, o in ipairs(L.offers) do local k = math.min(o[2], math.floor(gold / o[1])); if o[1] >= price or k < 1 then break end n, gold = n + k, gold - k * o[1] end return n end
    put(d, price - x.minp, 1, 0)
  end
  for _, v in ipairs(FF.VendorStock()) do
    local price = not v.no and db.vendor[v.id]
    if price and v.x.minp < price and hit(v.id) then shopDeal({ key = "v" .. v.id, id = v.id, x = v.x }, price) end
  end
  if atAH and not atNeutral and FF.scanned then
    for k, r in pairs(FF.scanned) do
      local price = db.vendor[r.key.itemID]
      if price and price - r.minp >= 20 then
        local info = AH.GetItemKeyInfo(r.key)
        if hit(r.key.itemID, info and info.itemName) then shopDeal({ key = "vg" .. k, id = r.key.itemID, itemKey = r.key, name = info and info.itemName, icon = info and info.iconFileID, green = true, x = { minp = r.minp, mkt = r.minp, target = r.minp, sold = 0, dir = 0, lo = 0, hi = 0, qty = r.qty, rare = true } }, price) end
      end
    end
  end
  -- grüne Ausrüstung mit Zusatz: kein Verlauf bekannt, deshalb immer hohes Risiko und nur ein Stück
  local function green(d, v)
    if gone(d.key) then return end
    local fl = FF.Flip(d.id, 1, nil, v.x)
    if fl and fl.profit >= 500 and fl.profit <= fl.buy * 3 and fl.buy <= fl.max and fl.buy <= FF.Share(money) and (v.x.qty or 0) <= v.x.sold * 10 and hit(d.id, nameOf(d)) then
      d.kind, d.x, d.tip = "flip", v.x, function() return 1 end
      put(d, fl.profit, 1, 3)
    end
  end
  if db.risk and atAH and FF.greens then
    for _, v in ipairs(FF.greens) do local k = v.key; green({ key = "fg" .. k.itemID .. ":" .. (k.itemLevel or 0) .. ":" .. k.itemSuffix, id = k.itemID, name = v.name, icon = v.icon, itemKey = k, green = true }, v) end
  elseif db.risk and not atAH then
    for _, v in ipairs(FF.Variants()) do green({ key = "f" .. v.id .. ":" .. v.no, id = v.id, no = v.no, link = v.link }, v) end
  end
  local s = SORTS[db.fsort] or SORTS[1]
  for _, e in ipairs(out) do e.score = s[2](e) end
  table.sort(out, function(a, b) if a.score == b.score then return a.d.key < b.d.key end return a.score > b.score end)
  return out
end
-- Was die Kauftaste als Nächstes kauft: geprüft, mit Gewinn, kein hohes Risiko
function FF.NextDeal(all)
  for i, e in ipairs(all) do
    if e.risk < 3 and not e.d.no then
      local L = fresh(e.d)
      if L and L.offers[1] then
        local n = amount(e.d)
        local o = FACE[e.d.kind](e.d, n)
        if o.btn == "Kaufen" and o.style == "gold" and not o.bad and not o.warn then return i, e, o end
      end
    end
  end
end
local function listSection(l, i)
  local e = add("head", { text = l.name, n = nil, id = "l" .. i, color = "text", link = { l.build and "Fertig, entfernen" or "Ausblenden", function() cancelQuote(); open = nil; if l.build then FF.RemoveList(i) else l.open = nil end refresh() end } })
  local sum, missing = 0, 0
  for _, it in ipairs(l.items) do local L, x = slots["b" .. i .. ":" .. it.id] and slots["b" .. i .. ":" .. it.id].L, FF.items[it.id]; local c, got; if L then c, got = FF.CostFor(L.offers, it.n) end if c and got >= it.n then sum = sum + c elseif x then sum = sum + x.minp * it.n else missing = missing + 1 end end
  e.sub = #l.items > 0 and "zusammen etwa " .. G(sum) .. (missing > 0 and ", " .. missing .. " nicht im Angebot" or "") or "leer"
  for _, it in ipairs(l.items) do
    if hit(it.id) then add("card", { d = { key = "b" .. i .. ":" .. it.id, kind = "list", id = it.id, n = it.n, entry = it, list = l, x = FF.items[it.id], ask = true, buy = true } }) end
  end
  if l.build then
    local t = {}
    for _, s in ipairs(l.steps or {}) do t[#t + 1] = s.n .. "x " .. (itemName(s.id) or "lädt …") end
    add("text", { text = "Danach " .. (#t > 0 and "zuerst " .. table.concat(t, " und ") .. ", dann " or "") .. l.name .. " herstellen." })
  end
end
function FF.DropEntry(l, e)
  for k, x in ipairs(l.items) do if x == e then table.remove(l.items, k) break end end
  if #l.items == 0 and l.build then
    for i, x in ipairs(db.lists) do if x == l then FF.RemoveList(i) break end end
    local t = {}
    for _, s in ipairs(l.steps or {}) do t[#t + 1] = s.n .. "x " .. (itemName(s.id) or "?") end
    if e.n <= 0 then say("Alles für " .. l.name .. " ist gekauft. Hol die Post ab" .. (#t > 0 and ", stelle zuerst " .. table.concat(t, " und ") .. " her" or "") .. " und stelle es her.") end
  end
end
function FF.MakeList(d, n)
  local l = FF.Build(d.recipe, n, d.id and d.id > 0 and (itemName(d.id) or "Item") or d.name or "Verzauberung")
  if not l then say("Du hast schon alle Zutaten dafür.") return end
  FF.Go("buy")
end
function BUILD.buy()
  if FF.find then
    local s = FF.find
    add("head", { text = "Suche „" .. s.q .. "“", n = #s.rows, link = { "Zurück", function() FF.EndSearch(); search.box:SetText(""); refresh() end } })
    for _, r in ipairs(s.rows) do
      local k, info = r.itemKey, AH.GetItemKeyInfo(r.itemKey)
      local plain = (k.itemSuffix or 0) == 0
      local x = plain and FF.items[k.itemID] or nil
      if not x and info then local v, known = FF.Variant(k.itemID, nil, info.itemName); x = known and v or nil end
      add("card", { d = { key = "s" .. k.itemID .. ":" .. (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0), kind = "find", id = k.itemID, name = info and info.itemName, icon = info and info.iconFileID, itemKey = k, find = true, x = x, plain = plain, total = r.totalQuantity, minPrice = r.minPrice, ask = true, buy = true } })
    end
    if #s.rows == 0 then add("text", { text = s.busy and "Sucht …" or "Nichts im Angebot für „" .. s.q .. "“." }) end
    return s.busy and "Sucht nach „" .. s.q .. "“ …" or #s.rows .. " Treffer im Auktionshaus"
  end
  if atNeutral then
    add("text", { text = "Das ist das neutrale Auktionshaus von Blackwater. Die Gebühr ist hier viel höher (15 statt 5 %), deshalb schlägt Market Goblin nichts vor. Suchen und kaufen kannst du trotzdem." })
    return "Neutrales Auktionshaus"
  end
  if filter ~= "" then add("chips", { items = { { "Im ganzen Auktionshaus suchen", true, function() FF.Search() end } } }) end
  FF.Home()
  for i = #db.lists, 1, -1 do if db.lists[i].build then listSection(db.lists[i], i) end end
  for i, l in ipairs(db.lists) do if not l.build and l.open then listSection(l, i) end end
  local all, queue, now = deals(), {}, GetTime()
  FF.all = all
  local at, nxt = nil, nil
  if atAH and not FF.hold then at, nxt = FF.NextDeal(all) end
  FF.next = nxt and nxt.d or nil
  local key = FF.KeyName()
  if nxt then
    add("head", { text = "Nächster Kauf", sub = key and key .. " kauft, Tab überspringt" or "geprüft und günstig", color = "accent" })
    add("card", { d = nxt.d, first = true })
    if FF.rang ~= nxt.d.key then FF.rang = nxt.d.key; if db.sound and PlaySound then PlaySound(SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND or 120, "Master") end end
  end
  local s, shown = SORTS[db.fsort] or SORTS[1], 0
  add("head", { text = nxt and "Lohnt sich auch" or "Lohnt sich jetzt", n = #all - (nxt and 1 or 0), link = #all > 1 and { "Sortiert: " .. s[1], function() db.fsort = (db.fsort or 1) % #SORTS + 1; refresh() end } or nil })
  for pass = 1, 2 do -- geprüfte zuerst
    for i, e in ipairs(all) do if i ~= at and e.sure == (pass == 1) and shown < 40 then shown = shown + 1; add("card", { d = e.d }) end end
  end
  for _, e in ipairs(all) do
    local s2 = slot(e.d)
    if atAH and e.d.ask and not fresh(e.d) and not (s2.tried and now - s2.tried < 120) and #queue < 40 then queue[#queue + 1] = e.d end
  end
  FF.queue = queue
  if #queue > 0 then FF.Probe() end
  if #all == 0 then
    add("text", { text = filter ~= "" and "Nichts davon lohnt sich gerade." or atAH and (scan and "Market Goblin liest gerade das Auktionshaus. Gleich stehen hier die Funde." or "Gerade ist nichts billig genug. Market Goblin sucht weiter und meldet sich, sobald etwas auftaucht.") or "In den stündlichen Preisen ist gerade nichts billig genug. Im Auktionshaus sucht Market Goblin laufend nach neuen Angeboten." })
    if next(FF.Known()) and filter == "" then add("chips", { items = { { "Stattdessen etwas herstellen", false, function() FF.Go("make") end } } }) end
  end
  -- für den eigenen Verbrauch
  local shop = {}
  for id, price in pairs(db.merchant) do
    local x = FF.items[id]
    if x and x.minp > 0 and x.minp < price * 0.95 and hit(id) then shop[#shop + 1] = { key = "h" .. id, kind = "shop", id = id, x = x, price = price, ask = true, buy = true, step = 5, n = 20, g = price - x.minp } end
  end
  table.sort(shop, function(a, b) if a.g == b.g then return a.id < b.id end return a.g > b.g end)
  if #shop > 0 then
    add("head", { text = "Billiger als beim Händler", sub = "für dich selbst", id = "shop" })
    for i, d in ipairs(shop) do if i <= 5 then add("card", { d = d }) end end
  end
  if not FF.vendorWait then FF.VendorLoad(function(ready) if ready and page == "buy" and not stage then refresh() end end) end
  return "Du hast " .. G(GetMoney()) .. " · " .. (#all == 1 and "1 Sache lohnt sich" or #all .. " Sachen lohnen sich"), FF.ScanText()
end
-- Alle Rezepte mit Gewinn, gerechnet einmal je Preisstand
local function recipes()
  local stamp = FF.key .. FF.Stand() .. ":" .. (FF.rev or 0)
  if FF.craftAt == stamp then return FF.crafts end
  local t = {}
  for _, r in ipairs(FF.recipes) do
    local cost = FF.Craft(r)
    local x = FF.items[r.id]
    local m = cost and x and FF.MakeSum(r, cost) or nil
    t[#t + 1] = { r = r, cost = cost, m = m, score = m and (m.gain > 0 and m.gain * math.min(x.sold / 10, 50) * (m.risk == 3 and 0.1 or 1) or m.gain) or cost and -1e8 or -1e9 }
  end
  table.sort(t, function(a, b) if a.score == b.score then return a.r.spell < b.r.spell end return a.score > b.score end)
  FF.crafts, FF.craftAt = t, stamp
  return t
end
local function makeCard(r, cost, m, n, mine)
  local id = r.id > 0 and r.id or nil
  return { key = "m" .. r.spell .. "-" .. r.id, kind = "make", id = id, name = not id and (C_Spell.GetSpellName(r.spell) or "Verzauberung") or nil, recipe = r, cost = cost and cost / r.qty, m = m, n = n, step = r.qty, x = id and FF.items[id], mine = mine }
end
function BUILD.make()
  local mine, seen = FF.Makes(GetMoney()), {}
  local shown = 0
  for _, m in ipairs(mine) do if hit(m.recipe.id) then shown = shown + 1 end end
  add("head", { text = "Kannst du bauen und bezahlen", n = shown })
  for _, m in ipairs(mine) do seen[m.recipe] = true; if hit(m.recipe.id) then add("card", { d = makeCard(m.recipe, m.cost * m.recipe.qty, m, m.n, true) }) end end
  if not next(FF.Known()) then add("text", { text = "Öffne einmal dein Berufsfenster, dann kennt Market Goblin deine Rezepte." })
  elseif shown == 0 then add("text", { text = "Keins deiner Rezepte bringt gerade sicher Gewinn." }) end
  add("head", { text = "Andere Rezepte", id = "other" })
  local have, chips = {}, { { "Alle", prof == nil, function() prof = nil; list:To(0); refresh() end } }
  for _, r in ipairs(FF.recipes) do have[r.prof] = true end
  for _, p in ipairs({ "alchemy", "enchanting", "blacksmithing", "engineering", "leatherworking", "tailoring", "cooking", "first-aid", "fishing", "mining", "herbalism", "skinning" }) do
    if have[p] then chips[#chips + 1] = { FF.PROF[p] or p, prof == p, function() prof = p; refresh() end } end
  end
  add("chips", { items = chips, id = "prof" })
  local n = 0
  for _, e in ipairs(recipes()) do
    local r = e.r
    if n < 200 and not seen[r] and (not prof or r.prof == prof) and (prof or filter ~= "" or e.m and e.m.gain > 0 and FF.items[r.id].sold >= 1) then
      local c = makeCard(r, e.cost, e.m, r.qty)
      if hit(r.id, c.name) then n = n + 1; add("card", { d = c }) end
    end
  end
  if n == 0 then add("text", { text = "Kein Rezept gefunden." }) end
  return shown == 1 and "1 deiner Rezepte bringt Gewinn" or shown .. " deiner Rezepte bringen Gewinn", "„Zutaten“ kauft ein, was dir fehlt."
end
function BUILD.sell()
  local seen, bags, under = {}, {}, 0
  for bag = 0, 5 do
    for place = 1, C_Container.GetContainerNumSlots(bag) do
      local c = C_Container.GetContainerItemInfo(bag, place)
      if c and c.hyperlink and not c.isBound and not skipped["s" .. c.hyperlink] then
        local name = c.hyperlink:match("%[(.-)%]")
        local loc = ItemLocation:CreateFromBagAndSlot(bag, place)
        if hit(c.itemID, name) and (not atAH or AH.IsSellItemValid(loc, false)) then
          local d = seen[c.hyperlink]
          if d then d.n = d.n + c.stackCount
          else
            local v, known = FF.Variant(c.itemID, c.hyperlink, name)
            d = { key = "s" .. c.hyperlink, kind = "bag", link = c.hyperlink, id = c.itemID, n = c.stackCount, name = name, loc = loc, itemKey = atAH and AH.GetItemKeyFromItem(loc) or nil, x = known and v or FF.items[c.itemID] or v, ask = true }
            seen[c.hyperlink] = d; bags[#bags + 1] = d
          end
        end
      end
    end
  end
  for _, d in ipairs(bags) do d.score = d.x and FF.SellNow(d.x) * d.n or 0 end
  table.sort(bags, function(a, b) if a.score == b.score then return a.key < b.key end return a.score > b.score end)
  add("head", { text = "In deinen Taschen", n = #bags })
  for _, d in ipairs(bags) do add("card", { d = d }) end
  if #bags == 0 then add("text", { text = "Nichts Verkäufliches in den Taschen." }) end
  local mine = {}
  for _, o in ipairs(owned) do
    local low = FF.low[o.id]
    o.kind, o.ask, o.under = "own", true, o.plain and low ~= nil and low < o.price
    if not skipped[o.key] and hit(o.id, o.name) then mine[#mine + 1] = o; if o.under then under = under + 1 end end
  end
  table.sort(mine, function(a, b) if a.under ~= b.under then return a.under end if a.price * a.n ~= b.price * b.n then return a.price * a.n > b.price * b.n end return a.key < b.key end)
  if atAH or #mine > 0 then
    add("head", { text = "Schon eingestellt", n = #mine, id = "own" })
    for _, o in ipairs(mine) do add("card", { d = o }) end
  end
  return (#bags == 1 and "1 Sache" or #bags .. " Sachen") .. " in deinen Taschen" .. (under > 0 and " · " .. (under == 1 and "1 Auktion" or under .. " Auktionen") .. " unterboten" or ""), "Laufzeit " .. FF.HOURS[db.dur] .. " Stunden"
end
local PSORT = {
  { "Meistgehandelt", function(x) return x.mkt * x.sold end },
  { "Steigt", function(x) return x.dir >= 4 and x.dir * 1e9 + math.min(1e8, x.mkt * x.sold / 100) end },
  { "Fällt", function(x) return (x.dir == 1 or x.dir == 2) and (3 - x.dir) * 1e9 + math.min(1e8, x.mkt * x.sold / 100) end },
  { "Teuerste", function(x) return x.sold >= 1 and x.mkt end },
}
function BUILD.price()
  local chips, s = {}, PSORT[db.psort or 1] or PSORT[1]
  for i, p in ipairs(PSORT) do chips[i] = { p[1], s == p, function() db.psort = i; list:To(0); refresh() end } end
  add("chips", { items = chips, id = "sort" })
  local t, up, down = {}, 0, 0
  for id, x in pairs(FF.items) do
    if x.dir >= 4 then up = up + 1 elseif x.dir == 1 or x.dir == 2 then down = down + 1 end
    local v = (filter ~= "" and s ~= PSORT[1]) and (s[2](x) or 0) or s[2](x)
    if v and hit(id) then t[#t + 1] = { id = id, x = x, v = v } end
  end
  table.sort(t, function(a, b) if a.v == b.v then return a.id < b.id end return a.v > b.v end)
  for i, e in ipairs(t) do if i > 200 then break end add("card", { d = { key = "k" .. e.id, kind = "price", id = e.id, x = e.x, ask = true } }) end
  if #t == 0 then add("text", { text = "Nichts gefunden. Namen lädt das Spiel beim ersten Suchen kurz nach." }) end
  return count(up) .. " Waren steigen wohl, " .. count(down) .. " fallen wohl", "Prognose für die nächsten 3 Tage."
end
-- Zeile im Verlauf: ein Einkauf oder ein Verkauf
function FACE.log(d)
  local e = d.e
  local when = date(GetServerTime() - e.t < 86400 and "%H:%M" or "%d.%m. %H:%M", e.t)
  if e.k == "B" then
    local left = e.left or 0
    local state = e.left == nil and "" or left <= 0 and " · verkauft" or left < e.n and " · noch " .. left .. " da" or " · noch nicht verkauft"
    return { sub = when .. " · je " .. G(e.sum / e.n) .. (e.plan and " · geplant " .. G(e.plan) or ""), word = "Gekauft", wc = "gold", wl = (state:gsub("^ · ", "")), gain = G(e.sum), gl = "Ausgegeben", fixed = e.n }
  end
  local free = e.own >= e.n
  local profit = e.sum * (e.n - e.own) / e.n - e.cost
  return { sub = when .. " · je " .. G((e.sum + e.fee) / e.n) .. " · Gebühr " .. G(e.fee), word = "Verkauft", wc = "accent", wl = free and "ohne Einkauf" or "Eingenommen " .. M(e.sum), gain = free and G(e.sum) or G(profit), gl = free and "Eingenommen" or profit < 0 and "Verlust" or "Gewinn", bad = profit < 0, fixed = e.n }
end
function MORE.log(d, n)
  local m = plain(d, n)
  m.offers, m.h2, m.t2 = nil, "Dieser Eintrag", {}
  local e = d.e
  m.t2[1] = { e.k == "B" and "Bezahlt" or "Verkauft für", G(e.k == "B" and e.sum or e.sum + e.fee) }
  if e.k == "B" then
    if e.plan then m.t2[2] = { "Geplanter Verkauf", G(e.plan * e.n) }; m.t2[3] = { "Gewinn, wenn es klappt", G(FF.Net(e.plan) * e.n - e.sum) } end
  else m.t2[2] = { "AH-Gebühr", G(e.fee) }; m.t2[3] = { "Einkauf", e.cost > 0 and G(e.cost) or "unbekannt" } end
  return m
end
local MOREPAGE = {}
function BUILD.more()
  local chips = {}
  for _, p in ipairs({ { "log", "Verlauf" }, { "lists", "Einkaufslisten" }, { "news", "Neuigkeiten" }, { "set", "Einstellungen" } }) do chips[#chips + 1] = { p[2], more == p[1], function() more = p[1]; open = nil; list:To(0); refresh() end } end
  add("chips", { items = chips, id = "more" })
  return MOREPAGE[more]()
end
function MOREPAGE.log()
  local r = FF.Report(db.days)
  local stock, open_ = 0, 0
  for _, s in pairs(db.stock) do stock = stock + s[2]; open_ = open_ + 1 end
  local function d(n, t) return { t, db.days == n, function() db.days = n; refresh() end } end
  add("chips", { items = { d(7, "7 Tage"), d(30, "30 Tage"), d(0, "Alles") }, id = "days" })
  add("stats", { stats = { { "Gewinn", G(r.profit), r.profit < 0 and "red" or "accent" }, { "Ausgegeben", G(r.out) }, { "Eingenommen", G(r.inn - r.fee) }, { "Noch nicht verkauft", G(stock), "gold" } }, by = r.days, days = db.days == 7 and 7 or 30 })
  local kind, now, n, sub = FF.logKind, GetServerTime(), 0, nil
  add("head", { text = "Jeder Kauf und Verkauf", sub = "neueste zuerst", id = "log" })
  add("chips", { id = "kind", items = { { "Alles", not kind, function() FF.logKind = nil; refresh() end }, { "Gekauft", kind == "B", function() FF.logKind = "B"; refresh() end }, { "Verkauft", kind == "S", function() FF.logKind = "S"; refresh() end } } })
  for i = #db.book, 1, -1 do
    local e = db.book[i]
    if db.days > 0 and now - e.t > db.days * 86400 or n >= 300 then break end
    if (not kind or e.k == kind) and hit(e.id, e.name) then n = n + 1; add("card", { d = { key = "l" .. i, kind = "log", id = e.id, name = not e.id and e.name or nil, e = e, n = e.n } }) end
  end
  if n == 0 then add("text", { text = "Noch keine Einträge. Käufe stehen sofort hier, Verkäufe, sobald du die Post abholst." }) end
  return "Gewinn " .. (db.days == 0 and "insgesamt " or "in " .. db.days .. " Tagen ") .. G(r.profit)
end
function MOREPAGE.lists()
  for i, l in ipairs(db.lists) do
    if not l.build then
      local n, t = #l.items, {}
      for k, e in ipairs(l.items) do if k <= 4 then t[#t + 1] = e.n .. "x " .. (itemName(e.id) or "…") end end
      add("row", { id = "list" .. i, text = l.name, sub = n == 0 and "leer" or table.concat(t, ", ") .. (n > 4 and " und " .. n - 4 .. " weitere" or ""),
        a = { l.open and "Ausblenden" or "Einkaufen", function() l.open = not l.open or nil; db.cur, db.home = i, i; if l.open then FF.Go("buy") else refresh() end end, l.open and "plain" or "gold" },
        b = { sure == i and "Wirklich löschen?" or "Löschen", function() if sure ~= i then sure = i; C_Timer.After(4, function() if sure == i then sure = nil; draw() end end) else sure = nil; FF.RemoveList(i) end refresh() end } })
    end
  end
  add("field", { id = "new", hint = "Name der neuen Liste", button = "Liste anlegen", go = function(t) t = strtrim(t); db.lists[#db.lists + 1] = { name = t ~= "" and t or "Neue Liste", items = {} }; db.cur, db.home = #db.lists, #db.lists; refresh() end })
  add("field", { id = "import", hint = "Listen-Code einfügen (Strg+V)", button = "Liste übernehmen", go = function(t) local l = FF.ParseList(t); if not l then say("Der Code ist nicht lesbar. Kopiere ihn noch einmal.") return end db.lists[#db.lists + 1] = l; db.cur, db.home = #db.lists, #db.lists; refresh() end })
  return "Einkaufslisten", "„Auf die Liste“ legt Ware in „" .. FF.Home().name .. "“."
end
function MOREPAGE.news()
  local now = GetServerTime()
  local function day(t) return date("%d.%m.", t) end
  local n = 0
  for i, e in ipairs(D.news or {}) do
    if now <= e[2] then
      if n == 0 then add("head", { text = "Patchnotes und Ankündigungen" }) end
      n = n + 1; add("news", { id = "n" .. i, text = e[3], when = day(e[1]), ids = e[4] })
    end
  end
  if #FF.calendar > 0 then add("head", { text = "Feiertage im Spielkalender", id = "cal" }) end
  for i, e in ipairs(FF.calendar) do add("news", { id = "e" .. i, text = e.title, when = e.from <= now and "läuft bis " .. day(e.to) or "in " .. math.ceil((e.from - now) / 86400) .. " Tagen", body = e.text or day(e.from) .. " bis " .. day(e.to), ids = e.ids }) end
  if n + #FF.calendar == 0 then add("text", { text = "Gerade keine Neuigkeiten." }) end
  return "Was sich im Spiel ändert", "Ein Klick auf ein Item sucht es im Auktionshaus."
end
function MOREPAGE.set()
  local function switch(k, text, sub, fn) add("row", { id = k, text = text, sub = sub, on = db[k] and true or false, set = function(v) db[k] = v; if fn then fn(v) end end }) end
  switch("auto", "Mit dem Auktionshaus öffnen", "Market Goblin geht sofort auf, wenn du den Auktionator ansprichst.")
  switch("autoscan", "Laufend nach Angeboten suchen", "Liest das Auktionshaus immer wieder neu, solange das Fenster offen ist.", function(v) if v and atAH then FF.LoopScan(1) end end)
  switch("sound", "Ton bei einem Fund", "Spielt einen Ton, sobald etwas Günstiges geprüft ist.")
  switch("risk", "Auch hohes Risiko zeigen", "Grüne Ausrüstung mit Zusatz wie „des Bären“. Die Kauftaste kauft sie nie.")
  local keys, dur, set = {}, {}, {}
  for _, k in ipairs(FF.KEYS) do keys[#keys + 1] = { k[2], db.key == k[1], function() db.key = k[1]; FF.SetKey(); refresh() end } end
  for i, h in ipairs(FF.HOURS) do dur[i] = { h .. " Stunden", db.dur == i, function() db.dur = i; refresh() end } end
  for _, s in ipairs(SETS) do set[#set + 1] = { SETNAME[s], db.set == s, function() db.manual = true; db.set = s; FF.Load(s .. "-" .. faction); slots, done = {}, {}; refresh() end } end
  add("chips", { label = "Kauftaste", items = keys, id = "key" }); add("chips", { label = "Laufzeit beim Einstellen", items = dur, id = "dur" }); add("chips", { label = "Art deines Realms", items = set, id = "realm" })
  return "Einstellungen", "Version " .. (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("FlipFinder", "Version") or "4")
end

-- ---------- Kopf, Leiste, Aufbau ----------
local nav = {}
for i, p in ipairs({ { "buy", "Kaufen", "i_cart.tga" }, { "make", "Herstellen", "i_flask.tga" }, { "sell", "Verkaufen", "i_tag.tga" }, { "price", "Preise", "i_trend.tga" }, { "more", "Mehr", "i_more.tga" } }) do
  local b = CreateFrame("Button", nil, side); b:SetSize(NAV, 74); b:SetPoint("TOPLEFT", 0, -10 - (i - 1) * 74)
  b.icon, b.label = K.Image(b, p[3], 26, "faint"), K.Text(b, 12, "faint", true); b.icon:SetPoint("TOP", 0, -12); b.label:SetPoint("TOP", 0, -43)
  b.page = p[1]
  function b.paint(on) local c = page == b.page and "accent" or on and "text" or "faint"; K.Tint(b.icon, c); b.label:Color(c) end
  b:SetScript("OnEnter", function() b.paint(true) end); b:SetScript("OnLeave", function() b.paint() end); b:SetScript("OnClick", function() FF.Go(p[1]) end)
  b.label:SetText(p[2]); nav[i] = b
end
function FF.Go(p)
  cancelQuote(); page, open = p, nil
  if FF.find then FF.EndSearch() end
  if search:Value() ~= "" then search.box:SetText("") end
  list:To(0); refresh()
end
local head, hint = "", nil
function FF.Head()
  status:SetText(head); credit:SetText("Data by Umbral Market, " .. date(GetServerTime() - FF.Stand() > 86400 and "%d.%m. %H:%M" or "%H:%M", FF.Stand()) .. " Uhr")
  K.Tint(dot, scan and "gold" or "accent")
  for _, b in ipairs(nav) do b.paint() end
  if FF.flash and GetTime() - FF.flashAt < 7 then return end
  foot:Color("faint"); foot:SetText(page == "buy" and FF.ScanText() or hint or "Klick auf ein Item zeigt die Einzelheiten.")
end
refresh = function()
  if not db or not f:IsShown() then return end
  if not det then makeDetail() end
  filter = search:Value():lower()
  ents = {}; FF.next = page == "buy" and FF.next or nil
  head, hint = BUILD[page]()
  -- ein laufender Kauf behält seine Karte, auch wenn sie gerade nicht mehr dazugehört
  if stage then
    local seen
    for _, e in ipairs(ents) do if e.d and e.d.key == stage.d.key then seen = true end end
    if not seen then table.insert(ents, 1, { t = "card", d = stage.d }) end
  end
  if open then local seen; for _, e in ipairs(ents) do if e.d and e.d.key == open then seen = true end end if not seen then open = nil end end
  FF.Head(); paint(det.price.box.HasFocus and det.price.box:HasFocus())
end
search:OnChange(function()
  if FF.find and search:Value() ~= FF.find.q then FF.EndSearch() end
  list.offset = 0; refresh()
end)
search.box:SetScript("OnEnterPressed", function(e) e:ClearFocus(); if atAH and search:Value() ~= "" and page == "buy" then FF.Search() end end)

-- ---------- Kauftaste ----------
-- Ein Druck kauft den nächsten geprüften Fund oder drückt den Knopf der aufgeklappten Karte. Ohne Tastendruck kauft das Addon nichts.
FF.KEYS = { { "SPACE", "Leertaste" }, { "F", "F" }, { "", "aus" } }
function FF.KeyName() if db.key == "" then return nil end for _, k in ipairs(FF.KEYS) do if k[1] == db.key then return k[2] end end end
function FF.Target()
  if open then for _, e in ipairs(ents) do if e.d and e.d.key == open then return e.d end end end
  return page == "buy" and not FF.find and FF.next or nil
end
local function press(name, fn)
  local b = CreateFrame("Button", name, f); b:SetSize(1, 1); b:SetPoint("BOTTOMLEFT", 0, 0)
  b:SetScript("OnClick", function() if not atAH or FF.keyAt and GetTime() - FF.keyAt < 0.4 then return end FF.keyAt = GetTime(); fn() end)
end
press("FlipFinderKey", function()
  local d = stage and stage.d or FF.Target()
  if not d then if page == "buy" then FF.flash, FF.flashAt = "x", GetTime(); foot:SetText("Noch kein geprüfter Fund. Market Goblin sucht weiter."); foot:Color("amber"); C_Timer.After(3, function() if FF.flash == "x" then FF.flash = nil; draw() end end) end return end
  local o = FACE[d.kind](d, amount(d))
  -- teurer als angezeigt oder eine Warnung: das soll nicht aus Versehen durchgehen
  if o.warn or o.btn == "Bestätigen" then say("Bitte sieh dir das an und bestätige mit der Maus.") return end
  if o.go and not o.off and (o.style or "gold") == "gold" then o.go() end
end)
press("FlipFinderSkip", function()
  if stage then return end
  local d = FF.Target()
  if not d then return end
  if d.buy then done[d.key] = GetTime() end
  open = nil; refresh()
end)
function FF.SetKey()
  if not db or InCombatLockdown() then return end
  ClearOverrideBindings(f)
  if atAH and f:IsShown() and db.key ~= "" then SetOverrideBindingClick(f, true, db.key, "FlipFinderKey"); SetOverrideBindingClick(f, true, "TAB", "FlipFinderSkip") end
end
