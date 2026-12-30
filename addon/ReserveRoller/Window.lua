-- Reserve Roller, das Fenster: Kopf mit Status, Seiten, Leiste unten.
local _, NS = ...
local L = NS.L
local K = NS.K
local WIDTH, HEIGHT, HEAD, NAV, PAD = 372, 620, 68, 62, 14
NS.PAGE_W, NS.PAGE_H = WIDTH - 2 * PAD, HEIGHT - HEAD - NAV

local TABS = { { "loot", "Beute", "i_chest.tga" }, { "log", "Verlauf", "i_log.tga" }, { "bonus", "Bonus", "i_luck.tga" }, { "team", "Team", "i_team.tga" }, { "more", "Mehr", "i_more.tga" } }
NS.pages = {}      -- [Name] = { build = function(seite), render = function(seite) }, füllen die Page-Dateien
local frame, current
local built, tabs = {}, {}
local auto         -- von selbst für eine Beute geöffnet, schließt sich danach wieder
local shownFor
local escAdded     -- der Name bleibt beim Neubau gleich

local function Build()
  frame = CreateFrame("Frame", "ReserveRollerFrame", UIParent)
  frame:Hide()
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetFrameStrata("HIGH")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  local p = NS.DB().window
  if p then frame:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else frame:SetPoint("CENTER", 320, 0) end
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(f) f:StartMoving() end)
  frame:SetScript("OnDragStop", function(f)
    f:StopMovingOrSizing()
    local a, _, b, x, y = f:GetPoint()
    NS.DB().window = { a, b, x, y }
  end)
  frame:SetScript("OnShow", function() NS.UpdateCover() end)
  frame:SetScript("OnHide", function() auto = nil; NS.EndTest(); NS.UpdateCover() end)
  if UISpecialFrames and not escAdded then escAdded = true; table.insert(UISpecialFrames, "ReserveRollerFrame") end -- Esc schließt

  K.Fill(frame, 18, "window")
  K.Edge(frame, 18, "edge")
  local glow = K.Image(frame, "glow.tga", 200, "accent", "BORDER")
  glow:SetPoint("CENTER", frame, "TOPLEFT", 100, -100)
  glow:SetAlpha(0.13)

  local logo = K.Image(frame, "Logo.tga", 42)
  logo:SetPoint("TOPLEFT", PAD, -14)
  local title = K.Text(frame, 17, "text", true)
  title:SetPoint("TOPLEFT", PAD + 53, -17)
  title:SetText("Reserve Roller")
  frame.dot = K.Image(frame, "disc32.tga", 7, "accent")
  frame.dot:SetPoint("TOPLEFT", PAD + 54, -44)
  frame.status = K.Text(frame, 12, "muted")
  frame.status:SetPoint("LEFT", frame.dot, "RIGHT", 6, 0)
  frame.status:SetWidth(WIDTH - 2 * PAD - 110)

  local close = CreateFrame("Button", nil, frame)
  close:SetSize(32, 32)
  close:SetPoint("TOPRIGHT", -PAD, -18)
  local fill = K.Fill(close, 16, "card")
  K.Image(close, "i_x.tga", 22, "muted"):SetPoint("CENTER")
  close:SetScript("OnEnter", function() fill:Set("raised") end)
  close:SetScript("OnLeave", function() fill:Set("card") end)
  close:SetScript("OnClick", function() frame:Hide() end)
  frame.close = close

  local nav = CreateFrame("Frame", nil, frame)
  nav:SetPoint("BOTTOMLEFT", 1, 1)
  nav:SetPoint("BOTTOMRIGHT", -1, 1)
  nav:SetHeight(NAV)
  K.Fill(nav, 17, "nav", true)
  local line = nav:CreateTexture(nil, "BORDER")
  line:SetTexture("Interface\\Buttons\\WHITE8X8")
  line:SetPoint("TOPLEFT")
  line:SetPoint("TOPRIGHT")
  line:SetHeight(1)
  K.Tint(line, "line")
  local w = (WIDTH - 2) / #TABS
  for i, t in ipairs(TABS) do
    local b = CreateFrame("Button", nil, nav)
    b:SetSize(w, NAV)
    b:SetPoint("LEFT", (i - 1) * w, 0)
    b.icon = K.Image(b, t[3], 28, "faint")
    b.icon:SetPoint("CENTER", 0, 9)
    b.text = K.Text(b, 11, "faint", true)
    b.text:SetPoint("CENTER", 0, -15)
    b.text:SetText(L(t[2]))
    b.caption = "Leiste " .. t[2]
    b:SetScript("OnClick", function() NS.Open(t[1]) end)
    b:SetScript("OnEnter", function() if current ~= t[1] then K.Tint(b.icon, "text"); b.text:Color("text") end end)
    b:SetScript("OnLeave", function() if current ~= t[1] then K.Tint(b.icon, "faint"); b.text:Color("faint") end end)
    tabs[t[1]] = b
  end
end

local function Page(name)
  local page = built[name]
  if not page then
    page = CreateFrame("Frame", nil, frame)
    page:SetSize(NS.PAGE_W, NS.PAGE_H)
    page:SetPoint("TOPLEFT", PAD, -HEAD)
    NS.pages[name].build(page)
    built[name] = page
  end
  return page
end

function NS.Render()
  if not frame or not frame:IsShown() or not current then return end
  local text, color = NS.StatusLine()
  frame.status:SetText(text)
  K.Tint(frame.dot, color)
  NS.pages[current].render(Page(current))
end
NS.RefreshBonus, NS.RefreshTrust = NS.Render, NS.Render

function NS.Open(name)
  if not frame then Build() end
  if current ~= name then
    for other, page in pairs(built) do if other ~= name then page:Hide() end end
    current = name
    for id, b in pairs(tabs) do
      local on = id == (NS.pages[name].tab or name)
      K.Tint(b.icon, on and "accent" or "faint")
      b.text:Color(on and "accent" or "faint")
    end
    local page = Page(name)
    page:Show()
    if NS.pages[name].open then NS.pages[name].open(page) end
  end
  frame:Show()
  NS.Render()
end

-- Baut das Fenster neu auf, damit alle Beschriftungen die neue Sprache haben
function NS.Rebuild()
  if not frame then return end
  local old, page = frame, frame:IsShown() and current
  old:SetScript("OnHide", nil) -- ein laufender Test soll weitergehen
  frame, current, built, tabs = nil, nil, {}, {}
  old:Hide()
  if page then NS.Open(page) end
  NS.UpdateCover()
end

-- Öffnet die Seite. Ist sie schon offen, schließt sich das Fenster.
function NS.Toggle(name)
  name = name or "loot"
  if frame and frame:IsShown() and current == name then return frame:Hide() end
  auto = nil
  NS.Open(name)
end

function NS.WindowShown() return frame and frame:IsShown() end

local function Refresh()
  NS.ExpireRound()
  local n = #NS.ManualItems() + #NS.AutoItems()
  if n > 0 and NS.Looting() and shownFor ~= NS.Looting() then -- von Hand geschlossen bleibt es bis zur nächsten Beute zu
    shownFor = NS.Looting()
    if not (frame and frame:IsShown()) then auto = true end
    return NS.Open("loot")
  end
  if n == 0 and auto then
    auto = nil
    if current == "loot" then return frame:Hide() end
  end
  NS.Render()
end

-- Nach jeder Änderung an der Beute
function NS.Refresh()
  Refresh()
  NS.UpdateCover()
end
