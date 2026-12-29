-- Reserve Roller, Fenster zum Auswählen der Leute, mit denen die Bonusliste abgeglichen wird.
local _, NS = ...
local LR = LootReserve
local WIDTH, ROW, LIST, MAX_ROWS = 380, 22, 286, 100
local TABS = { { "raid", "Raid" }, { "guild", "Gilde" }, { "friends", "Freunde" }, { "trusted", "Eingetragen" } }
local frame, tab
local rows, tabButtons = {}, {}

-- ---------- Quellen: jede liefert { name, class, info, online } ----------
local sources = {}

function sources.raid(add)
  if not IsInGroup() then return end
  LR:ForEachRaider(function(name, _, _, _, _, class, _, online) add(name, class, nil, online) end)
end

function sources.guild(add)
  if not IsInGuild() then return end
  for i = 1, GetNumGuildMembers() do
    local name, rank, _, _, _, _, _, _, online, _, class = GetGuildRosterInfo(i)
    if name then add(name, class, rank, online) end
  end
end

function sources.friends(add)
  if C_FriendList then
    for i = 1, C_FriendList.GetNumFriends() do
      local f = C_FriendList.GetFriendInfoByIndex(i)
      if f and f.name then add(f.name, nil, f.className, f.connected) end
    end
  end
  -- Battle.net-Freunde kennt das Spiel nur mit Charakternamen, solange sie in WoW online sind
  if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendNumGameAccounts then
    for i = 1, BNGetNumFriends() do
      for j = 1, C_BattleNet.GetFriendNumGameAccounts(i) or 0 do
        local a = C_BattleNet.GetFriendGameAccountInfo(i, j)
        if a and a.characterName and a.characterName ~= "" and a.clientProgram == (BNET_CLIENT_WOW or "WoW")
          and (not a.wowProjectID or a.wowProjectID == WOW_PROJECT_ID) then
          local realm = a.realmName and a.realmName:gsub("[%s%-]", "") or ""
          add(a.characterName .. (realm ~= "" and "-" .. realm or ""), nil, "Battle.net", true)
        end
      end
    end
  end
end

function sources.trusted(add)
  for name in pairs(NS.BonusDB().trusted) do add(name) end
end

function NS.TrustList(which, search)
  local list, seen, me = {}, {}, NS.Norm(LR:Me())
  search = (search or ""):lower()
  sources[which](function(name, class, info, online)
    if issecretvalue and issecretvalue(name) then return end
    name = NS.Norm(name)
    if name == me or seen[name] or not name:lower():find(search, 1, true) then return end
    seen[name] = true
    list[#list + 1] = { name = name, class = class, info = info, online = online and true or false,
      trusted = NS.BonusDB().trusted[name] and true or false }
  end)
  table.sort(list, function(a, b)
    if a.trusted ~= b.trusted then return a.trusted end
    if a.online ~= b.online then return a.online end
    return a.name < b.name
  end)
  return list
end

-- ---------- Anzeige ----------
local EMPTY = {
  raid = "Du bist in keiner Gruppe.",
  guild = "Keine Gildenmitglieder gefunden.",
  friends = "Keine Freunde gefunden.",
  trusted = "Noch niemand eingetragen. Wähle die Leute in den anderen Reitern aus.",
}

local function RequestData()
  if tab == "guild" and IsInGuild() then
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() elseif GuildRoster then GuildRoster() end
  elseif tab == "friends" and C_FriendList and C_FriendList.ShowFriends then
    C_FriendList.ShowFriends()
  end
end

local function Select(which)
  tab = which
  frame.scroll:SetVerticalScroll(0)
  RequestData()
  NS.RefreshTrust()
end

local function Build()
  frame = NS.Panel("ReserveRollerTrustFrame", WIDTH, LIST + 180)
  frame.title:SetText("Bonusliste abgleichen mit")
  local w = (WIDTH - 20) / #TABS
  for i, t in ipairs(TABS) do
    local b = NS.Button(frame, t[2], w - 2)
    b:SetPoint("TOPLEFT", 10 + (i - 1) * w, -32)
    b:SetScript("OnClick", function() Select(t[1]) end)
    tabButtons[t[1]] = b
  end
  local label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("TOPLEFT", 10, -64)
  label:SetText("Suche:")
  frame.search = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  frame.search:SetSize(170, 20)
  frame.search:SetPoint("TOPLEFT", 60, -60)
  frame.search:SetAutoFocus(false)
  frame.search:SetScript("OnTextChanged", function() NS.RefreshTrust() end)
  frame.search:SetScript("OnEscapePressed", function(e) e:SetText(""); e:ClearFocus() end)
  frame.add = NS.Button(frame, "Name eintragen", 120)
  frame.add:SetPoint("TOPRIGHT", -10, -60)
  frame.add:SetScript("OnClick", function()
    local name = frame.search:GetText():match("^%s*(.-)%s*$")
    if name ~= "" then
      NS.Trust(name, true)
      frame.search:SetText("")
      Select("trusted")
    end
  end)
  frame.scroll = CreateFrame("ScrollFrame", "ReserveRollerTrustScroll", frame, "UIPanelScrollFrameTemplate")
  frame.scroll:SetPoint("TOPLEFT", 10, -88)
  frame.scroll:SetSize(WIDTH - 42, LIST)
  frame.content = CreateFrame("Frame", nil, frame.scroll)
  frame.content:SetSize(WIDTH - 42, 1)
  frame.scroll:SetScrollChild(frame.content)
  frame.info = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  frame.info:SetPoint("TOPLEFT", 10, -96 - LIST)
  frame.info:SetWidth(WIDTH - 20)
  frame.info:SetJustifyH("LEFT")
  frame:RegisterEvent("GUILD_ROSTER_UPDATE")
  frame:RegisterEvent("FRIENDLIST_UPDATE")
  frame:RegisterEvent("GROUP_ROSTER_UPDATE")
  frame:SetScript("OnEvent", function() NS.RefreshTrust() end)
end

local function Row(i)
  local row = rows[i]
  if row then return row end
  row = CreateFrame("Frame", nil, frame.content)
  row:SetSize(WIDTH - 46, ROW)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
  row.back = row:CreateTexture(nil, "BACKGROUND")
  row.back:SetAllPoints()
  row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.name:SetPoint("LEFT", 6, 0)
  row.name:SetWidth(WIDTH - 150)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.button = NS.Button(row, "", 86)
  row.button:SetPoint("RIGHT")
  row.button:SetScript("OnClick", function() NS.Trust(row.entry.name, not row.entry.trusted) end)
  rows[i] = row
  return row
end

function NS.RefreshTrust()
  if not frame or not tab or not frame:IsShown() then return end
  local count = 0
  for _ in pairs(NS.BonusDB().trusted) do count = count + 1 end
  for _, t in ipairs(TABS) do
    tabButtons[t[1]]:SetText(t[2] .. (t[1] == "trusted" and " (" .. count .. ")" or ""))
    tabButtons[t[1]]:SetEnabled(tab ~= t[1])
  end
  local search = frame.search:GetText():match("^%s*(.-)%s*$")
  frame.add:SetEnabled(search ~= "")
  local list = NS.TrustList(tab, search)
  local shown = math.min(#list, MAX_ROWS)
  for i = 1, shown do
    local e, row = list[i], Row(i)
    row.entry = e
    local color = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
    local hex = tab ~= "trusted" and not e.online and "ff777777" or color and color.colorStr or "ffffffff"
    local info = e.info or ""
    if tab ~= "trusted" and not e.online then info = info .. (info ~= "" and ", " or "") .. "offline" end
    row.name:SetText("|c" .. hex .. e.name .. "|r" .. (info ~= "" and "  |cff888888" .. info .. "|r" or ""))
    row.back:SetColorTexture(0.25, 0.85, 0.35, e.trusted and 0.18 or 0)
    row.button:SetText(e.trusted and "Entfernen" or "Eintragen")
    row:Show()
  end
  for i = shown + 1, #rows do rows[i]:Hide() end
  frame.content:SetHeight(math.max(1, shown * ROW))
  frame.info:SetText((#list == 0 and (search ~= "" and "Kein Treffer. Mit „Name eintragen“ trägst du den Namen trotzdem ein." or EMPTY[tab])
      or #list > shown and ("%d von %d angezeigt, nutze die Suche."):format(shown, #list) or #list .. " Spieler")
    .. "\n\nGrün = eingetragen. Eingetragene dürfen deine Bonusliste ergänzen, wähle also nur eure Plündermeister. Sie müssen dich ebenfalls eintragen.")
end

function NS.ToggleTrust()
  if frame and frame:IsShown() then return frame:Hide() end
  if not frame then Build() end
  frame:Show()
  Select(tab or IsInGroup() and "raid" or IsInGuild() and "guild" or "friends")
end
