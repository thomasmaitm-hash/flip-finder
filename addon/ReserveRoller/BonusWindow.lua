-- Reserve Roller, Fenster für den Bad-Luck-Bonus.
local _, NS = ...
local LR = LootReserve
local WIDTH, ROW, LIST = 420, 22, 260
local frame, box
local rows = {}
local filter -- Schlachtzug, nil = alle

local function Panel(name, w, h)
  local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
  f:SetSize(w, h)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  f:SetBackdropColor(0.06, 0.06, 0.08, 0.97)
  f:SetBackdropBorderColor(0.35, 0.35, 0.4, 1)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.title:SetPoint("TOPLEFT", 10, -10)
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 0, 0)
  close:SetScript("OnClick", function() f:Hide() end)
  return f
end

-- Textfeld für Export und Import
local function ShowBox(export)
  if not box then
    box = Panel("ReserveRollerBox", 420, 240)
    local scroll = CreateFrame("ScrollFrame", "ReserveRollerBoxScroll", box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -32)
    scroll:SetSize(378, 164)
    box.edit = CreateFrame("EditBox", nil, scroll)
    box.edit:SetMultiLine(true)
    box.edit:SetFontObject("ChatFontNormal")
    box.edit:SetWidth(374)
    box.edit:SetAutoFocus(false)
    box.edit:SetScript("OnEscapePressed", function() box:Hide() end)
    scroll:SetScrollChild(box.edit)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function() box.edit:SetFocus() end)
    box.ok = NS.Button(box, "Importieren", 110)
    box.ok:SetPoint("BOTTOMRIGHT", -10, 10)
    box.ok:SetScript("OnClick", function() if NS.ImportBonus(box.edit:GetText()) then box:Hide() end end)
  end
  box.title:SetText(export and "Export: mit Strg+C kopieren" or "Import: mit Strg+V einfügen")
  box.edit:SetText(export and NS.ExportBonus() or "")
  box.ok:SetShown(not export)
  box:Show()
  box.edit:SetFocus()
  if export then box.edit:HighlightText() end
end

local function NextFilter()
  local list, seen = {}, {}
  for _, r in ipairs(NS.BonusRows()) do
    if not seen[r.inst] then seen[r.inst] = true; list[#list + 1] = r.inst end
  end
  if not filter then
    filter = list[1]
  else
    local at
    for i, inst in ipairs(list) do if inst == filter then at = i end end
    filter = at and list[at + 1] or nil
  end
  NS.RefreshBonus()
end

local function Build()
  frame = Panel("ReserveRollerBonusFrame", WIDTH, LIST + 160)
  frame.title:SetText("Bad-Luck-Bonus")
  local function B(text, w, x, y, click)
    local b = NS.Button(frame, text, w)
    b:SetPoint("TOPLEFT", x, y)
    b:SetScript("OnClick", click)
    return b
  end
  frame.toggle = B("", 130, 10, -32, function() NS.SetBonus(not NS.BonusDB().on) end)
  B("Regel posten", 130, 145, -32, NS.PostRule)
  B("Liste posten", 130, 280, -32, function() NS.PostBonus(filter) end)
  frame.filter = B("", 400, 10, -56, NextFilter)
  frame.scroll = CreateFrame("ScrollFrame", "ReserveRollerBonusScroll", frame, "UIPanelScrollFrameTemplate")
  frame.scroll:SetPoint("TOPLEFT", 10, -82)
  frame.scroll:SetSize(WIDTH - 42, LIST)
  frame.content = CreateFrame("Frame", nil, frame.scroll)
  frame.content:SetSize(WIDTH - 42, 1)
  frame.scroll:SetScrollChild(frame.content)
  frame.info = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  frame.info:SetPoint("TOPLEFT", 10, -88 - LIST)
  frame.info:SetWidth(WIDTH - 20)
  frame.info:SetJustifyH("LEFT")
  local y = -126 - LIST
  B("Export", 90, 10, y, function() ShowBox(true) end)
  B("Import", 90, 105, y, function() ShowBox(false) end)
  B("Ziel vertrauen", 130, 280, y, function()
    if not UnitIsPlayer("target") then return NS.Print("Nimm erst den Spieler ins Ziel, mit dem du abgleichen willst.") end
    NS.Trust(LR:Player(UnitNameUnmodified("target")), true)
  end)
end

local function Row(i)
  local row = rows[i]
  if row then return row end
  row = CreateFrame("Frame", nil, frame.content)
  row:SetSize(WIDTH - 46, ROW)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
  row.value = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.value:SetPoint("LEFT", 4, 0)
  row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.text:SetPoint("LEFT", 40, 0)
  row.text:SetWidth(WIDTH - 150)
  row.text:SetJustifyH("LEFT")
  row.text:SetWordWrap(false)
  row.plus = NS.Button(row, "+", 24)
  row.plus:SetPoint("RIGHT")
  row.plus:SetScript("OnClick", function() NS.AdjustBonus(row.entry, 10) end)
  row.minus = NS.Button(row, "-", 24)
  row.minus:SetPoint("RIGHT", -26, 0)
  row.minus:SetScript("OnClick", function() NS.AdjustBonus(row.entry, -10) end)
  rows[i] = row
  return row
end

function NS.RefreshBonus()
  if not frame or not frame:IsShown() then return end
  local db = NS.BonusDB()
  frame.toggle:SetText(db.on and "Bonus: an" or "Bonus: aus")
  local n, fname = 0, nil
  for _, r in ipairs(NS.BonusRows()) do
    if not filter or r.inst == filter then
      n = n + 1
      local row = Row(n)
      row.entry, fname = r, r.iname
      row.value:SetText("+" .. r.value)
      local function Label(item) row.text:SetText(r.player .. "  " .. item .. (filter and "" or "  |cff888888" .. r.iname .. "|r")) end
      Label("Item " .. r.item)
      LR.ItemCache:Item(r.item):OnCache(function(item)
        if row.entry == r then Label(item:GetLink() or "Item " .. r.item) end
      end)
      row:Show()
    end
  end
  for i = n + 1, #rows do rows[i]:Hide() end
  frame.content:SetHeight(math.max(1, n * ROW))
  frame.filter:SetText("Schlachtzug: " .. (filter and (fname or "keine Einträge") or "alle"))
  local trusted = {}
  for name in pairs(db.trusted) do trusted[#trusted + 1] = name end
  table.sort(trusted)
  local last = NS.LastEntry()
  frame.info:SetText((last and ("Letzter Eintrag: %s von %s (%s)"):format(date("%d.%m.%Y %H:%M", last.t), last.by, last.iname) or "Noch keine Einträge")
    .. "\nAbgleich mit: " .. (#trusted > 0 and table.concat(trusted, ", ") or "niemandem"))
end

function NS.ToggleBonusWindow()
  if frame and frame:IsShown() then return frame:Hide() end
  if not frame then Build() end
  frame:Show()
  NS.RefreshBonus()
end
