-- Reserve Roller, Bausteine der Oberfläche: Farben, Schrift, runde Flächen, Knöpfe, Schalter, Listen.
local _, NS = ...
local K = {}
NS.K = K
local MEDIA = "Interface\\AddOns\\ReserveRoller\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"

local function hex(s, a)
  return { tonumber(s:sub(1, 2), 16) / 255, tonumber(s:sub(3, 4), 16) / 255, tonumber(s:sub(5, 6), 16) / 255, a or 1 }
end
-- Petrol und Anthrazit, Türkis als Akzent, Gold nur für die wichtigste Aktion
K.C = {
  window = hex("0E1519"), edge = hex("2C3E45"), nav = hex("121C21"), card = hex("18252B"), cardOn = hex("19343A"),
  line = hex("22333A"), raised = hex("2A3D45"), raisedOn = hex("36505A"), well = hex("0A1013"),
  text = hex("EEF5F4"), muted = hex("9DB2B6"), faint = hex("70868B"), ink = hex("0E1519"),
  accent = hex("3DD6BE"), accentOn = hex("74EBD8"), gold = hex("F6C04A"), goldOn = hex("FFD677"),
  amber = hex("F59B4B"), red = hex("F2707B"),
}
local C = K.C

local function Color(c) return type(c) == "string" and C[c] or c end
local function Tint(t, c, alpha)
  c = Color(c)
  t:SetVertexColor(c[1], c[2], c[3], (c[4] or 1) * (alpha or 1))
end
K.Tint = Tint

function K.Text(parent, size, color, bold)
  local t = parent:CreateFontString(nil, "OVERLAY")
  if not t:SetFont(MEDIA .. (bold and "Inter-Bold.ttf" or "Inter-Medium.ttf"), size, "") then
    t:SetFont(STANDARD_TEXT_FONT, size, "")
  end
  t:SetJustifyH("LEFT")
  t:SetWordWrap(false)
  function t:Color(c) c = Color(c); self:SetTextColor(c[1], c[2], c[3]) end
  t:Color(color or "text")
  return t
end

function K.Image(parent, file, size, color, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(MEDIA .. file)
  t:SetSize(size, size)
  if color then Tint(t, color) end
  return t
end

-- ---------- Runde Flächen ----------
local CORNERS = { { "TOPLEFT", 0, 0.5, 0, 0.5 }, { "TOPRIGHT", 0.5, 1, 0, 0.5 }, { "BOTTOMLEFT", 0, 0.5, 0.5, 1 }, { "BOTTOMRIGHT", 0.5, 1, 0.5, 1 } }

-- Gefüllte Fläche mit Radius r. flatTop: obere Ecken bleiben eckig.
function K.Fill(frame, r, color, flatTop)
  local parts = {}
  local function Part(file)
    local t = frame:CreateTexture(nil, "BACKGROUND")
    t:SetTexture(file)
    parts[#parts + 1] = t
    return t
  end
  for i, c in ipairs(CORNERS) do
    if not (flatTop and i <= 2) then
      local t = Part(MEDIA .. (r > 13 and "disc.tga" or "disc32.tga"))
      t:SetTexCoord(c[2], c[3], c[4], c[5])
      t:SetSize(r, r)
      t:SetPoint(c[1])
    end
  end
  local top = flatTop and 0 or r
  if not flatTop then
    local t = Part(WHITE)
    t:SetPoint("TOPLEFT", r, 0)
    t:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -r, -r)
  end
  local mid = Part(WHITE)
  mid:SetPoint("TOPLEFT", 0, -top)
  mid:SetPoint("BOTTOMRIGHT", 0, r)
  local low = Part(WHITE)
  low:SetPoint("BOTTOMLEFT", r, 0)
  low:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -r, r)
  local fill = {}
  function fill:Set(c, alpha) for _, t in ipairs(parts) do Tint(t, c, alpha) end end
  fill:Set(color)
  return fill
end

-- Feiner Rand, Radius 8, 12 oder 18
function K.Edge(frame, r, color)
  local parts = {}
  for i, c in ipairs(CORNERS) do
    local t = frame:CreateTexture(nil, "BORDER")
    t:SetTexture(MEDIA .. "ring" .. r .. ".tga")
    t:SetTexCoord(c[2], c[3], c[4], c[5])
    t:SetSize(r, r)
    t:SetPoint(c[1])
    parts[i] = t
  end
  local function Line(a, x1, y1, b, x2, y2, w, h)
    local t = frame:CreateTexture(nil, "BORDER")
    t:SetTexture(WHITE)
    t:SetPoint(a, x1, y1)
    t:SetPoint(b, x2, y2)
    if w then t:SetWidth(w) else t:SetHeight(h) end
    parts[#parts + 1] = t
  end
  Line("TOPLEFT", r, 0, "TOPRIGHT", -r, 0, nil, 1)
  Line("BOTTOMLEFT", r, 0, "BOTTOMRIGHT", -r, 0, nil, 1)
  Line("TOPLEFT", 0, -r, "BOTTOMLEFT", 0, r, 1)
  Line("TOPRIGHT", 0, -r, "BOTTOMRIGHT", 0, r, 1)
  local edge = {}
  function edge:Set(c, alpha) for _, t in ipairs(parts) do Tint(t, c, alpha) end end
  edge:Set(color)
  return edge
end

function K.Card(parent, w, h)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w, h)
  f.fill, f.edge = K.Fill(f, 12, "card"), K.Edge(f, 12, "line")
  function f:Highlight(on)
    self.fill:Set(on and "cardOn" or "card")
    self.edge:Set(on and "accent" or "line")
  end
  return f
end

-- ---------- Bedienelemente ----------
local STYLES = {
  gold = { "gold", "goldOn", "ink" },
  accent = { "accent", "accentOn", "ink" },
  plain = { "raised", "raisedOn", "text" },
  tab = { "well", "card", "muted" },
  chip = { "card", "raised", "muted" },
}
-- w = nil: Breite richtet sich nach der Beschriftung. pill: ganz runde Enden.
function K.Button(parent, text, w, h, style, onClick, pill)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w or 40, h)
  b.fill = K.Fill(b, pill and h / 2 or h >= 30 and 9 or h >= 26 and 8 or 7, "raised")
  b.label = K.Text(b, h >= 30 and 13 or 12, "text", true)
  b.label:SetPoint("CENTER")
  local pad = h >= 30 and 13 or pill and 12 or 11
  function b:Fit()
    if w then return end
    local extra = self.check and self.check:IsShown() and 14 or 0
    self:SetWidth(math.ceil(self.label:GetStringWidth()) + 2 * pad + extra)
    self.label:SetPoint("CENTER", extra / 2, 0)
  end
  -- Haken vor der Beschriftung
  function b:Check(on)
    if not self.check then
      self.check = K.Image(self, "i_check.tga", 10, "ink")
      self.check:SetPoint("RIGHT", self.label, "LEFT", -4, 0)
    end
    self.check:SetShown(on)
    self:Fit()
  end
  function b:Paint()
    local s = STYLES[self.style]
    self.fill:Set(self.hover and self.active and s[2] or s[1])
    self.label:Color(s[3])
    self:SetAlpha(self.active and 1 or 0.4)
  end
  function b:Style(s) self.style = s; self:Paint() end
  function b:Active(on) self.active = on and true or false; self:SetEnabled(self.active); self:Paint() end
  function b:Label(t) self.caption = t; self.label:SetText(t); self:Fit() end
  b.active, b.style = true, style or "plain"
  b:Label(text)
  b:Paint()
  b:SetScript("OnEnter", function() b.hover = true; b:Paint() end)
  b:SetScript("OnLeave", function() b.hover = false; b:Paint() end)
  b:SetScript("OnClick", onClick)
  return b
end

function K.Switch(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(44, 24)
  b.fill = K.Fill(b, 12, "raised")
  b.knob = K.Image(b, "disc.tga", 18, "text")
  function b:Set(on)
    self.on = on and true or false
    self.fill:Set(self.on and "accent" or "raised")
    self.knob:ClearAllPoints()
    self.knob:SetPoint(self.on and "RIGHT" or "LEFT", self.on and -3 or 3, 0)
  end
  b:SetScript("OnClick", onClick)
  b:Set(false)
  return b
end

-- Haken mit Beschriftung, die ganze Zeile ist klickbar
function K.Check(parent, w, text, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 28)
  b.box = CreateFrame("Frame", nil, b)
  b.box:SetSize(22, 22)
  b.box:SetPoint("LEFT", 2, 0)
  b.fill, b.edge = K.Fill(b.box, 7, "well"), K.Edge(b.box, 8, "raisedOn")
  b.mark = K.Image(b.box, "i_check.tga", 14, "ink", "OVERLAY")
  b.mark:SetPoint("CENTER")
  b.label = K.Text(b, 13, "text", true)
  b.label:SetPoint("LEFT", 34, 0)
  b.label:SetText(text)
  b.note = K.Text(b, 12, "muted")
  b.note:SetPoint("RIGHT", -4, 0)
  b.caption = text
  function b:Set(on, note)
    self.fill:Set(on and "accent" or "well")
    self.edge:Set(on and "accent" or "raisedOn")
    self.mark:SetShown(on)
    self.note:SetText(note)
  end
  b:SetScript("OnClick", onClick)
  return b
end

-- Item-Symbol mit runden Ecken und Rand in Qualitätsfarbe
function K.ItemIconFrame(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(36, 36)
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetPoint("TOPLEFT", 1, -1)
  f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local mask = f:CreateMaskTexture()
  mask:SetTexture(MEDIA .. "iconmask.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints(f.icon)
  f.icon:AddMaskTexture(mask)
  f.frame = K.Image(f, "iconframe.tga", 36, "text", "OVERLAY")
  f.frame:SetPoint("CENTER")
  function f:Set(texture, color) self.icon:SetTexture(texture); Tint(self.frame, color) end
  return f
end

-- Kreis mit Anfangsbuchstaben
function K.Avatar(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(32, 32)
  f.ring = K.Image(f, "avatar.tga", 32, "text")
  f.ring:SetPoint("CENTER")
  f.letter = K.Text(f, 14, "text", true)
  f.letter:SetPoint("CENTER")
  function f:Set(name, color)
    -- erstes Zeichen, auch bei Umlauten aus mehreren Bytes
    self.letter:SetText(name:match("^[%z\1-\127\194-\244][\128-\191]*") or "?")
    self.letter:Color(color)
    Tint(self.ring, color)
  end
  return f
end

-- Überschrift und Unterzeile, bis rechts zum Abstand right
function K.Lines(parent, left, right, size)
  local head = K.Text(parent, size or 14, "text", true)
  head:SetPoint("LEFT", left, 8)
  head:SetPoint("RIGHT", -right, 8)
  local sub = K.Text(parent, 12, "muted")
  sub:SetPoint("LEFT", left, -9)
  sub:SetPoint("RIGHT", -right, -9)
  return head, sub
end

function K.Section(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(100, 18)
  f.head = K.Text(f, 12, "muted", true)
  f.head:SetPoint("LEFT")
  f.count = K.Text(f, 12, "faint")
  f.count:SetPoint("LEFT", f.head, "RIGHT", 6, 0)
  function f:Set(head, count) self.head:SetText(head); self.count:SetText(count or "") end
  return f
end

-- Vorrat an gleichen Zeilen: Get(i) holt oder baut, Trim(n) blendet den Rest aus
function K.Pool(create)
  local p = { rows = {} }
  function p:Get(i)
    local r = self.rows[i]
    if not r then r = create(); self.rows[i] = r end
    r:Show()
    return r
  end
  function p:Trim(n) for i = n + 1, #self.rows do self.rows[i]:Hide() end end
  return p
end

-- Liste zum Scrollen mit dem Mausrad, schmale Anzeige rechts
function K.Scroll(parent, w)
  local s = CreateFrame("ScrollFrame", nil, parent)
  s:SetWidth(w)
  s.child = CreateFrame("Frame", nil, s)
  s.child:SetSize(w, 1)
  s:SetScrollChild(s.child)
  s.thumb = parent:CreateTexture(nil, "OVERLAY")
  s.thumb:SetTexture(WHITE)
  s.thumb:SetWidth(3)
  Tint(s.thumb, "raisedOn")
  s.total, s.offset = 1, 0
  function s:To(y)
    local view = self:GetHeight()
    local most = math.max(0, self.total - view)
    self.offset = math.max(0, math.min(most, y))
    self:SetVerticalScroll(self.offset)
    if most <= 0 then return self.thumb:Hide() end
    local h = math.max(24, view * view / self.total)
    self.thumb:SetHeight(h)
    self.thumb:ClearAllPoints()
    self.thumb:SetPoint("TOPLEFT", self, "TOPRIGHT", 6, -(view - h) * self.offset / most)
    self.thumb:Show()
  end
  function s:Fit(total)
    self.total = math.max(1, total)
    self.child:SetHeight(self.total)
    self:To(self.offset)
  end
  s:EnableMouseWheel(true)
  s:SetScript("OnMouseWheel", function(_, delta) s:To(s.offset - delta * 54) end)
  return s
end

-- Eingabefeld im dunklen Kasten
function K.Input(parent, w, h, hint)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w, h)
  K.Fill(f, 8, "well")
  f.edge = K.Edge(f, 8, "line")
  f.icon = K.Image(f, "i_search.tga", 20, "faint")
  f.icon:SetPoint("LEFT", 8, 0)
  f.box = CreateFrame("EditBox", nil, f)
  f.box:SetPoint("TOPLEFT", 34, 0)
  f.box:SetPoint("BOTTOMRIGHT", -10, 0)
  if not f.box:SetFont(MEDIA .. "Inter-Medium.ttf", 13, "") then f.box:SetFont(STANDARD_TEXT_FONT, 13, "") end
  f.box:SetTextColor(C.text[1], C.text[2], C.text[3])
  f.box:SetAutoFocus(false)
  f.hint = K.Text(f, 13, "faint")
  f.hint:SetPoint("LEFT", 34, 0)
  f.hint:SetText(hint)
  f.box:SetScript("OnEditFocusGained", function() f.edge:Set("accent") end)
  f.box:SetScript("OnEditFocusLost", function() f.edge:Set("line") end)
  f.box:SetScript("OnEscapePressed", function(e) e:SetText(""); e:ClearFocus() end)
  f.box:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
  function f:OnChange(fn)
    self.box:SetScript("OnTextChanged", function(e) f.hint:SetShown(e:GetText() == ""); fn() end)
  end
  function f:Value() return (self.box:GetText() or ""):match("^%s*(.-)%s*$") end
  return f
end

-- ---------- Farben und Namen aus dem Spiel ----------
function K.ClassColor(file)
  local c = file and RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
  return c and { c.r, c.g, c.b } or C.text
end
function K.PlayerColor(name)
  local _, file = LootReserve:UnitClass(name)
  return K.ClassColor(file)
end
function K.Colored(text, c)
  return ("|cff%02x%02x%02x%s|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, text)
end
function K.QualityColor(q)
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  return c and { c.r, c.g, c.b } or C.text
end
function K.LinkName(link) return link and link:match("%[(.-)%]") or link or "?" end
function K.ItemQuality(id) return C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id) end
function K.ItemIcon(id)
  return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or "Interface\\Icons\\INV_Misc_QuestionMark"
end
