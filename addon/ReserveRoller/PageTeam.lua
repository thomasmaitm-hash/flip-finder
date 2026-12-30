-- Reserve Roller, Seite "Team": die Leute auswählen, mit denen die Bonusliste abgeglichen wird.
local _, NS = ...
local L = NS.L
local LR = LootReserve
local K = NS.K
local W = NS.PAGE_W
local MAX_ROWS = 100
local TABS = { { "raid", "Raid" }, { "guild", "Gilde" }, { "friends", "Freunde" }, { "trusted", "Dabei" } }
local tab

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

-- withMe: auch den eigenen Charakter aufführen
function NS.TrustList(which, search, withMe)
  local list, seen, me = {}, {}, NS.Norm(LR:Me())
  search = (search or ""):lower()
  sources[which](function(name, class, info, online)
    if issecretvalue and issecretvalue(name) then return end
    name = NS.Norm(name)
    if name == me and not withMe or seen[name] or not name:lower():find(search, 1, true) then return end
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
  trusted = "Noch niemand ausgewählt. Such dir eure Plündermeister unter Raid, Gilde oder Freunde aus.",
}

local function RequestData()
  if tab == "guild" and IsInGuild() then
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() elseif GuildRoster then GuildRoster() end
  elseif tab == "friends" and C_FriendList and C_FriendList.ShowFriends then
    C_FriendList.ShowFriends()
  end
end

local function Row(parent)
  local f = K.Card(parent, W, 48)
  f.avatar = K.Avatar(f)
  f.avatar:SetPoint("LEFT", 10, 0)
  f.head, f.sub = K.Lines(f, 52, 106)
  f.button = K.Button(f, "", nil, 26, "plain", function() NS.Trust(f.entry.name, not f.entry.trusted) end)
  f.button:SetPoint("RIGHT", -10, 0)
  return f
end

NS.pages.team = {
  build = function(page)
    local seg = CreateFrame("Frame", nil, page)
    seg:SetSize(W, 36)
    seg:SetPoint("TOPLEFT", 0, -4)
    K.Fill(seg, 10, "well")
    page.tabs = {}
    local w = (W - 6) / #TABS
    for i, t in ipairs(TABS) do
      local b = K.Button(seg, L(t[2]), w, 30, "plain", function()
        tab = t[1]
        page.scroll:To(0)
        RequestData()
        NS.Render()
      end)
      b:SetPoint("LEFT", 3 + (i - 1) * w, 0)
      page.tabs[t[1]] = b
    end
    page.search = K.Input(page, W, 34, L"Name suchen")
    page.search:SetPoint("TOPLEFT", 0, -48)
    page.search:OnChange(function() page.scroll:To(0); NS.Render() end)
    page.scroll = K.Scroll(page, W)
    page.scroll:SetPoint("TOPLEFT", 0, -92)
    page.scroll:SetHeight(NS.PAGE_H - 92 - 50)
    page.rows = K.Pool(function() return Row(page.scroll.child) end)
    page.empty = K.Text(page, 13, "muted")
    page.empty:SetWidth(270)
    page.empty:SetWordWrap(true)
    page.empty:SetJustifyH("CENTER")
    page.empty:SetPoint("CENTER", 0, 10)
    page.note = K.Text(page, 12, "faint")
    page.note:SetPoint("BOTTOMLEFT", 2, 9)
    page.note:SetWidth(W - 4)
    page.note:SetWordWrap(true)
    page:RegisterEvent("GUILD_ROSTER_UPDATE")
    page:RegisterEvent("FRIENDLIST_UPDATE")
    page:RegisterEvent("GROUP_ROSTER_UPDATE")
    page:SetScript("OnEvent", function() if page:IsVisible() then NS.Render() end end)
    tab = tab or IsInGroup() and "raid" or IsInGuild() and "guild" or "friends"
  end,
  open = function() RequestData() end,
  render = function(page)
    local chosen = 0
    for _ in pairs(NS.BonusDB().trusted) do chosen = chosen + 1 end
    for _, t in ipairs(TABS) do
      local b = page.tabs[t[1]]
      b:Label(L(t[2]) .. (t[1] == "trusted" and chosen > 0 and " " .. chosen or ""))
      b:Style(tab == t[1] and "plain" or "tab")
    end
    local search = page.search:Value()
    local list = NS.TrustList(tab, search)
    local total = #list
    for i = total, MAX_ROWS + 1, -1 do list[i] = nil end
    local exact = search == ""
    for _, e in ipairs(list) do if e.name:lower() == search:lower() then exact = true end end
    if not exact then list[#list + 1] = { name = search, info = L"nicht in der Liste", typed = true, online = true } end
    for i, e in ipairs(list) do
      local row = page.rows:Get(i)
      row.entry = e
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 0, -(i - 1) * 54)
      row:Highlight(e.trusted)
      local offline = tab ~= "trusted" and not e.online
      row:SetAlpha(offline and not e.trusted and 0.55 or 1)
      local color = K.ClassColor(e.class)
      row.avatar:Set(e.name, color)
      row.head:SetText(e.name)
      row.head:Color(color)
      local info = e.info
      if not e.typed and tab ~= "trusted" then info = (info and info .. "  ·  " or "") .. (offline and "offline" or "online") end
      row.sub:SetText(info or L"Bonusliste wird abgeglichen")
      row.button:Label(e.trusted and L"Dabei" or L"Eintragen")
      row.button:Style(e.trusted and "accent" or "plain")
      row.button:Check(e.trusted)
    end
    page.rows:Trim(#list)
    page.empty:SetText(L(EMPTY[tab]))
    page.empty:SetShown(#list == 0)
    page.scroll:Fit(#list * 54 - 6)
    page.note:SetText(total > MAX_ROWS and (L"%d von %d angezeigt, nutze die Suche."):format(MAX_ROWS, total)
      or L"Wähle nur eure Plündermeister aus. Sie müssen dich ebenfalls eintragen.")
  end,
}
