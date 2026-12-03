local _, addon = ...

-- Forever 1.60.1.71139: item 15846 uses spell 19566 to make item 15409.
local shaker, shakeSalt, refinedSalt = 15846, 19566, 15409
local arcanite, transmuteCategory = 17187, 310
-- SpellCategories: a cast in this category can start Arcanite's cooldown.
local sharedTransmutes = {
    [arcanite] = true, [17559] = true, [17560] = true, [17561] = true,
    [17562] = true, [17563] = true, [17564] = true, [17565] = true,
    [17566] = true, [22430] = true, [25146] = true, [1289305] = true, [1317279] = true,
}

local function Remaining(start, duration)
    if start == 0 and duration == 0 then return 0 end
    if not start or not duration or duration <= 0 then return end
    local elapsed = GetTime() - start
    -- Long item cooldown starts can wrap the 32-bit millisecond clock after a reboot.
    local wrap = 2 ^ 32 / 1000
    if elapsed < -wrap / 2 then elapsed = elapsed + wrap end
    if elapsed >= 0 then return math.max(0, duration - elapsed) end
end

local function SaltRemaining()
    local start, duration, enabled = C_Container.GetItemCooldown(shaker)
    if not issecretvalue(enabled) and enabled == 1 and not issecretvalue(start) and not issecretvalue(duration) then
        return Remaining(start, duration)
    end
end

local function TransmuteRemaining(spell)
    if C_Secrets.ShouldSpellCooldownBeSecret(spell) then return end
    local cooldown = C_Spell.GetSpellCooldown(spell)
    -- Use only the shared category, not a GCD or an ambiguous zero outside the book.
    if cooldown and cooldown.isEnabled and cooldown.activeCategory == transmuteCategory then
        return Remaining(cooldown.startTime, cooldown.duration)
    end
end

local function OwnArcaniteRecipe()
    if addon.Alchemy.OwnProfessionOpen() and not C_TradeSkillUI.IsDataSourceChanging()
        and C_TradeSkillUI.IsTradeSkillReady() then
        return C_TradeSkillUI.GetRecipeInfo(arcanite)
    end
end

local function SaveReading(character, spell, remaining, now)
    local previous = character[spell]
    if remaining == nil then return previous end
    if remaining == 0 and previous and previous <= now then return previous end
    local readyAt = now + math.ceil(remaining)
    -- GetServerTime has one-second resolution. Do not publish rounding jitter.
    if remaining > 0 and previous and previous > now and math.abs(previous - readyAt) <= 1 then
        return previous
    end
    character[spell] = readyAt
    return readyAt
end

addon.RegisterFeature("professionCooldowns", "Profession cooldown reminders", function(enabled)
    if not enabled then return end
    JJProfessionCooldowns = JJProfessionCooldowns or {}
    local reminder, character, queued, expiry, nextReady
    local lastEntries, lastNow = {}, 0
    local pendingCast = {}

    local function Refresh()
        local now = GetServerTime()
        local entries, earliest = {}, nil
        local leatherworking, alchemy
        for _, index in pairs({ GetProfessions() }) do
            local _, _, rank, _, _, _, skill = GetProfessionInfo(index)
            if skill == 165 then leatherworking = rank end
            if skill == 171 then alchemy = rank end
        end

        local function Add(name, icon, readyAt)
            entries[#entries + 1] = { name = name, icon = icon, readyAt = readyAt }
            if readyAt and readyAt > now and (not earliest or readyAt < earliest) then
                earliest = readyAt
            end
        end

        if leatherworking and leatherworking >= 250 then
            local hasShaker = C_Item.GetItemCount(shaker) > 0
            local remaining = hasShaker and SaltRemaining() or nil
            if pendingCast[shakeSalt] and remaining == 0 then remaining = nil end
            local readyAt = SaveReading(character, shakeSalt, remaining, now)
            if not hasShaker and readyAt and readyAt <= now then readyAt = nil end
            Add("Refined Deeprock Salt", C_Item.GetItemIconByID(refinedSalt), readyAt)
        end

        if alchemy and alchemy >= 275 then
            local recipe = OwnArcaniteRecipe()
            if recipe then
                character.knowsArcanite = recipe.learned
                if not recipe.learned then character[arcanite] = nil end
            elseif C_SpellBook.IsSpellKnown(arcanite) then
                character.knowsArcanite = true
            end

            if character.knowsArcanite then
                local cast = pendingCast[arcanite]
                local remaining = TransmuteRemaining(arcanite)
                if remaining == nil and cast and cast ~= arcanite then
                    remaining = TransmuteRemaining(cast)
                end
                if recipe and not recipe.disabled then
                    -- The native schematic shows no cooldown for nil on a loaded recipe.
                    local seconds = C_TradeSkillUI.GetRecipeCooldown(arcanite)
                    if not issecretvalue(seconds) then
                        if seconds and seconds > 0 then
                            remaining = seconds
                        elseif not cast and remaining == nil then
                            remaining = 0
                        end
                    end
                end
                if cast and remaining == 0 then remaining = nil end
                Add("Transmute: Arcanite", C_Spell.GetSpellTexture(arcanite),
                    SaveReading(character, arcanite, remaining, now))
            end
        end

        local changed = #entries ~= #lastEntries
        for i, entry in ipairs(entries) do
            local last = lastEntries[i]
            if not last or entry.name ~= last.name or entry.icon ~= last.icon or entry.readyAt ~= last.readyAt
                or (entry.readyAt and entry.readyAt > lastNow and entry.readyAt <= now) then
                changed = true
                break
            end
        end
        lastNow = now
        if changed then
            lastEntries = entries
            reminder(entries)
        end
        if earliest ~= nextReady then
            if expiry then expiry:Cancel() end
            expiry, nextReady = nil, earliest
            if earliest then
                expiry = C_Timer.NewTimer(earliest - now, function()
                    expiry, nextReady = nil, nil
                    Refresh()
                end)
            end
        end
    end

    local function QueueRefresh()
        if queued then return end
        queued = true
        C_Timer.After(0, function()
            queued = false
            Refresh()
        end)
    end

    local frame = CreateFrame("Frame")
    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED",
        "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN", "TRADE_SKILL_SHOW",
        "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "TRADE_SKILL_CLOSE",
    }) do
        frame:RegisterEvent(event)
    end
    frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    frame:SetScript("OnEvent", function(_, event, first, _, third)
        if not character then
            if event ~= "PLAYER_ENTERING_WORLD" then return end
            character = JJProfessionCooldowns
            reminder = addon.CreateProfessionCooldownReminder()
        end
        if event == "SPELL_UPDATE_COOLDOWN" and not issecretvalue(first) and first and not issecretvalue(third)
            and third ~= transmuteCategory and not sharedTransmutes[first] and first ~= shakeSalt then return end
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            local spell = third
            if issecretvalue(spell) then return end
            local tracked = spell == shakeSalt and shakeSalt or sharedTransmutes[spell] and arcanite
            if not tracked then return end
            if spell == arcanite then character.knowsArcanite = true end
            character[tracked] = nil
            pendingCast[tracked] = spell
            -- Recheck after the cast; the cooldown update can arrive later.
            C_Timer.After(1, function()
                Refresh()
                pendingCast[tracked] = nil
            end)
        end
        QueueRefresh()
    end)
end)
