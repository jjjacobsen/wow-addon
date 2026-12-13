local _, addon = ...
local mana, energy = Enum.PowerType.Mana, Enum.PowerType.Energy
local feralForms = { [1] = true, [5] = true, [8] = true } -- Cat, Bear, Dire Bear

local function Initialize(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    local _, class = UnitClass("player")
    if class ~= "DRUID" then
        return
    end

    local powerBar = PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.ManaBarArea.ManaBar
    local height = powerBar:GetHeight()
    local drop = height + 2
    local row = CreateFrame("Frame", nil, PlayerFrame)
    row:SetPoint("TOPLEFT", powerBar, "TOPLEFT", -2, 2 - drop)
    row:SetPoint("TOPRIGHT", powerBar, "TOPRIGHT", 2, 2 - drop)
    row:SetHeight(height + 4)
    row:SetFrameLevel(powerBar:GetFrameLevel() + 1)
    row:SetClipsChildren(true)

    -- Copy only the power-bar strip of the native portrait frame, not the portrait.
    local original = PlayerFrame.PlayerFrameContainer.FrameTexture
    local trim = row:CreateTexture(nil, "BACKGROUND")
    trim:SetAtlas(original:GetAtlas())
    trim:SetPoint("TOPLEFT", original, "TOPLEFT", 0, -drop)
    trim:SetPoint("BOTTOMRIGHT", original, "BOTTOMRIGHT", 0, -drop)

    local bar = CreateFrame("StatusBar", nil, row)
    bar:SetPoint("TOPLEFT", powerBar, "TOPLEFT", 1, -drop - 1)
    bar:SetPoint("TOPRIGHT", powerBar, "TOPRIGHT", -1, -drop - 1)
    bar:SetHeight(height - 2)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, 100)

    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.09, 0.14, 0.23, 1)
    local text = bar:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
    text:SetPoint("RIGHT", powerBar.RightText, "RIGHT", 0, -drop)

    local function Refresh()
        local power
        if GetShapeshiftForm() == 0 then
            power = energy
            bar:SetStatusBarColor(1, 0.85, 0.1)
        elseif feralForms[GetShapeshiftFormID()] then
            power = mana
            bar:SetStatusBarColor(0.18, 0.52, 0.94)
        else
            bar:SetValue(0)
            text:SetText("")
            return
        end
        bar:SetValue(UnitPowerPercent("player", power, false, CurveConstants.ScaleTo100))
        text:SetFormattedText("%d", UnitPower("player", power))
    end
    bar:RegisterEvent("PLAYER_ENTERING_WORLD")
    bar:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    bar:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
    bar:RegisterUnitEvent("UNIT_MAXPOWER", "player")
    bar:SetScript("OnEvent", function(_, event, _, powerToken)
        if (event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER") and powerToken ~= "MANA" and powerToken ~= "ENERGY" then
            return
        end
        Refresh()
    end)
    Refresh()
end

addon.RegisterFeature("feralManaBar", "Feral mana bar", function(enabled)
    if not enabled then
        return
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_LOGIN")
    events:SetScript("OnEvent", Initialize)
end)
