-- Reserve Roller: blendet das Beutefenster von Blizzard aus, solange das eigene Fenster alle großen Items zeigt.
-- Ist nur noch kleine Beute übrig, kommt es zurück.
-- Es wird nur winzig und durchsichtig. Ein echtes Hide() würde die Beute schließen.
local _, NS = ...
local TINY = 0.01
local covered -- { frame, scale, alpha }, solange ausgeblendet

-- Manche Versionen überschreiben SetScale für den Bearbeitungsmodus, SetScaleBase ist dann das Original
local function Scale(f, value) (f.SetScaleBase or f.SetScale)(f, value) end

function NS.HideLoot() return NS.DB().hideLoot ~= false end

-- Liegt noch mindestens ein großes Item (ab der Plünderschwelle) da, und zeigt das eigene Fenster sie alle?
local function ShowsAll()
  local known, big = {}, false
  for _, e in ipairs(NS.ManualItems()) do known[e.key] = true end
  for _, e in ipairs(NS.AutoItems()) do known[e.key] = true end
  local threshold = GetLootThreshold()
  for slot = 1, GetNumLootItems() do
    if LootSlotHasItem(slot) then
      local key, quality = NS.SlotKey(slot), select(5, GetLootSlotInfo(slot))
      if key then
        if not known[key] then return false end
        big = true
      elseif not quality or quality >= threshold then
        return false
      end
    end
  end
  return big
end

-- Liefert true, wenn sich etwas geändert hat
function NS.UpdateCover()
  local want = NS.HideLoot() and LootFrame and not NS.test and NS.Looting() and NS.IsMaster() and NS.WindowShown() and ShowsAll()
  if want and not covered then
    covered = { frame = LootFrame, scale = LootFrame:GetScale(), alpha = LootFrame:GetAlpha() }
    LootFrame:SetAlpha(0)
    Scale(LootFrame, TINY)
    return true
  elseif not want and covered then
    local c = covered
    covered = nil
    Scale(c.frame, c.scale)
    c.frame:SetAlpha(c.alpha)
    return true
  end
end

function NS.SetHideLoot(on)
  NS.DB().hideLoot = on
  NS.Refresh()
end
