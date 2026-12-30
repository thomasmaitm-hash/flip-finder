-- Reserve Roller, Symbol an der Minimap. LibDataBroker und LibDBIcon bringt LootReserve mit.
local _, NS = ...
local L = NS.L
local NAME = "ReserveRoller"
local icon, object

function NS.UpdateIcon()
  if not object then return end
  local c = NS.DB().on and 1 or 0.4 -- abgedunkelt, wenn ausgeschaltet
  object.iconR, object.iconG, object.iconB = c, c, c
end

function NS.InitIcon()
  local broker = LibStub("LibDataBroker-1.1", true)
  icon = LibStub("LibDBIcon-1.0", true)
  if not broker or not icon then return end
  object = broker:NewDataObject(NAME, {
    type = "launcher",
    label = "Reserve Roller",
    icon = "Interface\\AddOns\\ReserveRoller\\Icon",
    OnClick = function(_, button)
      if IsControlKeyDown() then NS.Toggle("bonus")
      elseif IsShiftKeyDown() then NS.ToggleTest()
      elseif button == "RightButton" then NS.SetOn(not NS.DB().on) else NS.Toggle() end
    end,
    OnTooltipShow = function(tip)
      tip:AddLine("Reserve Roller")
      tip:AddLine(L"Automatisch würfeln: " .. (NS.DB().on and L"|cff40ff40an|r" or L"|cffff4040aus|r"), 1, 1, 1)
      tip:AddLine(L"Linksklick: Fenster öffnen")
      tip:AddLine(L"Rechtsklick: Automatisches Würfeln an oder aus")
      tip:AddLine(L"Umschalt+Klick: Test starten oder beenden")
      tip:AddLine(L"Strg+Klick: Bad-Luck-Bonus (" .. (NS.BonusDB().on and L"an" or L"aus") .. ")")
    end,
  })
  NS.DB().minimap = NS.DB().minimap or {}
  icon:Register(NAME, object, NS.DB().minimap)
  NS.UpdateIcon()
end

function NS.IconShown() return object ~= nil and not NS.DB().minimap.hide end

function NS.ToggleIcon()
  if not object then return NS.Print(L"Die Symbol-Bibliothek wurde nicht gefunden.") end
  local m = NS.DB().minimap
  m.hide = not m.hide
  if m.hide then icon:Hide(NAME) else icon:Show(NAME) end
  NS.Print(m.hide and L"Symbol ausgeblendet, /srloot symbol holt es zurück." or L"Symbol eingeblendet.")
end
