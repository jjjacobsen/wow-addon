local _, addon = ...

addon.RegisterFeature("feralClearcasting", "Clearcasting thorns", function(enabled)
    if not enabled or select(2, UnitClass("player")) ~= "DRUID" then return end

    C_AddOns.LoadAddOn("Blizzard_AuraContainer")
    local container = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
    container:SetAllPoints(UIParent)
    container:EnableMouse(false)
    container:SetUnit("player")
    container:AddAuraSlot("Clearcasting", "HELPFUL", {
        candidateFilters = { includeSpellIDs = { [16870] = true } }, -- Proc, not the passive Omen of Clarity talent
        initializeFrame = function(button)
            button:SetPoint("CENTER", UIParent, "CENTER")
            button:SetSize(200, 160)
            button:EnableMouse(false)
            -- Blizzard feral Omen of Clarity art, from SpellActivationOverlay's texture collection
            for _, side in ipairs({ "LEFT", "RIGHT" }) do
                local thorn = button:CreateTexture(nil, "ARTWORK")
                thorn:SetTexture("Interface\\AddOns\\wow-addon\\Media\\FeralClearcasting.blp")
                thorn:SetSize(80, 160)
                thorn:SetPoint(side == "LEFT" and "RIGHT" or "LEFT", button, side)
                if side == "RIGHT" then thorn:SetTexCoord(1, 0, 0, 1) end
            end
        end,
    })
end)
