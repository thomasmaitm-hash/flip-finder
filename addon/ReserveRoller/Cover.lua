-- Reserve Roller: blendet das Beutefenster von Blizzard aus, solange das eigene Fenster alles zeigt.
-- Es wird nur winzig und durchsichtig. Ein echtes Hide() würde die Beute schließen.
local _, NS = ...
local TINY = 0.01
local covered -- { frame, scale, alpha }, solange ausgeblendet

-- Manche Versionen überschreiben SetScale für den Bearbeitungsmodus, SetScaleBase ist dann das Original
local function Scale(f, value) (f.SetScaleBase or f.SetScale)(f, value) end

function NS.HideLoot() return NS.DB().hideLoot ~= false end

-- Beute unter der Plünderschwelle: Gold und kleine Items. nil, wenn das eigene Fenster etwas nicht zeigen kann.
local function Rest()
  local known, rest = {}, {}
  for _, e in ipairs(NS.ManualItems()) do known[e.key] = true end
  for _, e in ipairs(NS.AutoItems()) do known[e.key] = true end
  if not next(known) then return end
  local threshold = GetLootThreshold()
  for slot = 1, GetNumLootItems() do
    if LootSlotHasItem(slot) then
      local key, quality = NS.SlotKey(slot), select(5, GetLootSlotInfo(slot))
      if key then
        if not known[key] then return end
      elseif not quality or quality >= threshold then
        return
      else
        rest[#rest + 1] = slot
      end
    end
  end
  return rest
end

-- Kleine Beute, die nur im ausgeblendeten Fenster liegt
function NS.SmallLoot() return covered and Rest() or {} end

function NS.TakeSmallLoot()
  local rest = NS.SmallLoot()
  for i = #rest, 1, -1 do LootSlot(rest[i]) end
end

-- Liefert true, wenn sich etwas geändert hat
function NS.UpdateCover()
  local want = NS.HideLoot() and LootFrame and not NS.test and NS.Looting() and NS.IsMaster() and NS.WindowShown() and Rest() ~= nil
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
