local _, addon = ...
local ROW_HEIGHT = 36
local FAVORITE_GAP = 8

function addon.CreateProfessionWindow(name, title)
    local window = CreateFrame("Frame", name, UIParent, "BasicFrameTemplate")
    window:Hide()
    window:SetSize(902, 548)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window.TitleText:SetText(title)
    addon.ManageWindow(window)
    table.insert(UISpecialFrames, name)
    return window
end

function addon.AttachProfessionProfitWindow(profession)
    local function Character() return _G[profession.characterName] end

    local function Text(parent, x, y, width, template)
        local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
        text:SetPoint("TOPLEFT", x, y)
        text:SetSize(width, 20)
        text:SetJustifyH("LEFT")
        return text
    end

    local function Money(value)
        if value == nil then return "Unavailable" end
        return (value < 0 and "-" or "") .. C_CurrencyInfo.GetCoinTextureString(math.floor(math.abs(value) + 0.5))
    end

    local function MarketName(key)
        local _, pvp, rp, hardcore, faction = strsplit(":", key)
        local labels = { pvp == "pvp1" and "PvP" or "PvE" }
        if rp == "rp1" then table.insert(labels, "RP") end
        if hardcore == "hc1" then table.insert(labels, "Hardcore") end
        table.insert(labels, faction)
        return table.concat(labels, " · ")
    end

    local function Tooltip(row)
        local entry = row.entry
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip_SuppressAutomaticCompareItem(GameTooltip)
        if entry.link then GameTooltip:SetHyperlink(entry.link) else GameTooltip:ClearLines() end
        for _, issue in ipairs(entry.issues) do GameTooltip:AddLine(issue, 1, 0.3, 0.3, true) end
        for _, line in ipairs(entry.lines) do
            local indent = string.rep("  ", line.depth)
            GameTooltip:AddDoubleLine(indent .. line.quantity .. " x " .. (line.link or ("Item " .. line.itemID)),
                line.expanded and "" or Money(line.cost), 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:AddDoubleLine("Gross sale", Money(entry.sale), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine("AH fee (5%)", Money(entry.saleCut), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine("Net proceeds", Money(entry.netSale), 1, 0.82, 0, 1, 1, 1)
        if entry.listings ~= nil then
            GameTooltip:AddDoubleLine("AH listings", tostring(entry.listings), 1, 0.82, 0, 1, 1, 1)
        end
        GameTooltip:Show()
    end

    local function IsFavorite(recipeID)
        local favorites = Character().gold.favorites
        return favorites and favorites[recipeID]
    end

    local function FavoriteTooltip(button)
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        GameTooltip:SetText(IsFavorite(button:GetParent().entry.recipeID) and "Remove favorite" or "Favorite recipe")
        GameTooltip:Show()
    end

    local UpdateRows
    local function MakeRow(view)
        local row = CreateFrame("Button", nil, view.content)
        row:SetSize(830, ROW_HEIGHT)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row.favorite = CreateFrame("Button", nil, row)
        row.favorite:SetSize(20, 18)
        row.favorite:SetPoint("TOPLEFT", 0, -1)
        local normal = row.favorite:CreateTexture(nil, "ARTWORK")
        normal:SetAllPoints()
        row.favorite:SetNormalTexture(normal)
        local highlight = row.favorite:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        row.favorite:SetHighlightTexture(highlight, "ADD")
        row.favorite:SetScript("OnEnter", FavoriteTooltip)
        row.favorite:SetScript("OnLeave", GameTooltip_Hide)
        row.favorite:SetScript("OnHide", function(self)
            if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        end)
        row.favorite:SetScript("OnClick", function()
            local gold = Character().gold
            gold.favorites = gold.favorites or {}
            gold.favorites[row.entry.recipeID] = not gold.favorites[row.entry.recipeID] or nil
            UpdateRows(view)
        end)
        row.item = Text(row, 24, 0, 216)
        row.recipe = Text(row, 24, -16, 216, "GameFontDisableSmall")
        row.skill = Text(row, 246, -5, 62)
        row.supply = Text(row, 314, -5, 64)
        row.cost = Text(row, 384, -5, 120)
        row.sale = Text(row, 510, -5, 120)
        row.margin = Text(row, 636, -5, 120)
        row.roi = Text(row, 762, -5, 68)
        row:SetScript("OnEnter", Tooltip)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:SetScript("OnHide", function(self)
            if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        end)
        row:SetScript("OnClick", function(self)
            if self.entry.link and HandleModifiedItemClick(self.entry.link) then return end
            view.OpenDetail(self.entry)
        end)
        return row
    end

    function profession.UpdateGoldScanStatus(view)
        if view.detail:IsShown() or view.hidden:IsShown() or view.records:IsShown() then return end
        if not _G[profession.catalogName] then
            view.message:SetText(profession.IsRefreshing() and ("Scanning recipes, keep your own " .. profession.name .. " open")
                or ("Open your own " .. profession.name .. " and use " .. profession.scanCommand))
        end
    end

    local function RenderRows(view, force)
        if not view.displayEntries then return end
        local offset = view.scroll:GetVerticalScroll()
        if view.divided and offset >= view.favoriteCount * ROW_HEIGHT then
            offset = math.max(view.favoriteCount * ROW_HEIGHT, offset - FAVORITE_GAP)
        end
        -- One row above, plus the partial bottom row and a small buffer below.
        local first = math.max(1, math.floor(offset / ROW_HEIGHT))
        local count = math.ceil(view.scroll:GetHeight() / ROW_HEIGHT) + 3
        local last = math.min(#view.displayEntries, first + count - 1)
        local used = 0
        for index = first, last do
            used = used + 1
            local entry = view.displayEntries[index]
            local row = view.rows[used]
            if not row then
                row = MakeRow(view)
                view.rows[used] = row
            end
            local changed = force or row.entry ~= entry or row.index ~= index
            if changed then
                local owner = GameTooltip:GetOwner()
                if owner == row or owner == row.favorite then GameTooltip:Hide() end
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT
                    - (view.divided and index > view.favoriteCount and FAVORITE_GAP or 0))
                row.entry, row.index = entry, index
                -- Forever 70938 AuctionHouseFavoriteButtonBaseMixin uses these atlases and highlight alphas.
                local favorite = IsFavorite(entry.recipeID)
                local atlas = favorite and "auctionhouse-icon-favorite" or "auctionhouse-icon-favorite-off"
                row.favorite:GetNormalTexture():SetAtlas(atlas)
                row.favorite:GetHighlightTexture():SetAtlas(atlas)
                row.favorite:GetHighlightTexture():SetAlpha(favorite and 0.2 or 0.4)
                row.item:SetText(entry.name)
                row.recipe:SetText("#" .. entry.recipeID .. (entry.needsRecipe and " | Unlearned/unknown recipe required" or " | Learned"))
                row.skill:SetText(entry.requiredSkill or "-")
                row.roi:SetText(entry.roi and string.format("%.1f%%", entry.roi) or "-")
                row.supply:SetText(entry.supply or "-")
                row.cost:SetText(Money(entry.cash))
                row.sale:SetText(Money(entry.sale))
                row.margin:SetText(Money(entry.margin))
                row.margin:SetTextColor(entry.margin and entry.margin > 0 and 0.2 or 1,
                    entry.margin and entry.margin < 0 and 0.2 or 1, entry.margin and entry.margin ~= 0 and 0.2 or 1)
            end
            row:Show()
            if changed and row:IsShown() then
                if row.favorite:IsMouseOver() then FavoriteTooltip(row.favorite)
                elseif row:IsMouseOver() then Tooltip(row) end
            end
        end
        for index = used + 1, #view.rows do
            local row = view.rows[index]
            row:Hide()
            row.entry, row.index = nil, nil
        end
    end

    UpdateRows = function(view)
        local gold = Character().gold
        local key = gold.sortKey or "margin"
        table.sort(view.entries, function(a, b)
            local x, y = a[key], b[key]
            if x == y then return a.recipeID < b.recipeID end
            if x == nil then return false end
            if y == nil then return true end
            if gold.sortAscending then return x < y end
            return x > y
        end)
        for field, button in pairs(view.sortHeaders) do
            button.arrow:SetShown(key == field)
            if key == field then button.arrow:SetRotation(gold.sortAscending and math.pi or 0) end
        end
        local rows, others = {}, {}
        for _, entry in ipairs(view.entries) do
            table.insert(IsFavorite(entry.recipeID) and rows or others, entry)
        end
        local favoriteCount = #rows
        for _, entry in ipairs(others) do table.insert(rows, entry) end
        local divided = favoriteCount > 0 and #others > 0
        view.displayEntries, view.favoriteCount, view.divided = rows, favoriteCount, divided
        view.divider:Hide()
        view.divider:ClearAllPoints()
        if divided then
            view.divider:SetPoint("TOPLEFT", 0, -favoriteCount * ROW_HEIGHT - FAVORITE_GAP / 2)
            view.divider:Show()
        end
        view.content:SetHeight(math.max(1, #rows * ROW_HEIGHT + (divided and FAVORITE_GAP or 0)))
        view.scroll:SetVerticalScroll(math.min(view.scroll:GetVerticalScroll(), view.scroll:GetVerticalScrollRange()))
        RenderRows(view, true)
        view.message:SetText(#rows == 0 and "No matching recipes" or "")
    end

    local function FilterRows(view)
        view.entries = {}
        local query = view.search:GetText():lower()
        local hiddenRecipes = Character().gold.hiddenRecipes or {}
        for _, entry in ipairs(view.rawEntries) do
            local name = entry.name:match("|h%[(.-)%]|h") or entry.name
            entry.sortName = name:lower()
            if not hiddenRecipes[entry.recipeID]
                and (not addon.emptySkillOnly or entry.requiredSkill == nil)
                and (query == "" or entry.sortName:find(query, 1, true)
                    or (entry.recipe.name or ""):lower():find(query, 1, true)) then
                table.insert(view.entries, entry)
            end
        end
        UpdateRows(view)
        profession.UpdateGoldScanStatus(view)
    end

    local function GoldInputs()
        local gold = Character().gold
        local _, _, _, marketKey = addon.AuctionPrices.Lookup()
        return {
            catalog = _G[profession.catalogName],
            marketKey = marketKey,
            market = JJAuctionPrices and JJAuctionPrices.markets[marketKey],
            day = math.floor(GetServerTime() / 86400),
            materials = gold.materials,
            prices = gold.prices,
            includeUnlearned = gold.includeUnlearned,
            excludeGear = gold.excludeGear,
            maxSkill = profession.GoldMaxSkill(),
        }
    end

    local function SameValues(previous, current)
        if not previous then return false end
        for key, value in pairs(current) do
            if previous[key] ~= value then return false end
        end
        for key, value in pairs(previous) do
            if current[key] ~= value then return false end
        end
        return true
    end

    function profession.UpdateGoldView(view)
        if not view:IsShown() then return end
        if view.records:IsShown() then view.RefreshRecords() return end
        if view.detail:IsShown() or view.hidden:IsShown() then return end
        view.materials:Update()
        view.prices:Update()
        if not view.skill:HasFocus() then view.skill:SetText(profession.GoldMaxSkill() or "") end
        view.rawEntries = profession.GoldRows()
        view.goldInputs = GoldInputs()
        -- NEW_RECIPE_LEARNED also changes learned status in place, without a catalog scan.
        view.goldLearned = {}
        for recipeID, learned in pairs(Character().learned) do view.goldLearned[recipeID] = learned end
        FilterRows(view)
        local _, _, scannedAt, market = addon.AuctionPrices.Lookup()
        local scan = "No AH scan for this market"
        if scannedAt then
            local minutes = math.floor((GetServerTime() - scannedAt) / 60)
            scan = "Scan " .. date("%Y-%m-%d %H:%M", scannedAt) .. " | " .. minutes .. " min ago"
        end
        view.scan:SetText((market and MarketName(market) or "Market unavailable") .. " | " .. scan)
    end

    function profession.CreateGoldView(window)
        local view = CreateFrame("Frame", nil, window)
        view:SetAllPoints()
        view:Hide()
        window.gold = view
        view.page = CreateFrame("Frame", nil, view)
        view.page:SetAllPoints()
        view.search = CreateFrame("EditBox", nil, view.page, "SearchBoxTemplate")
        view.search:SetPoint("TOPLEFT", 21, -59)
        view.search:SetSize(105, 20)
        view.search:SetAutoFocus(false)
        local function Dropdown(x, width, label, option, choices)
            Text(view.page, x, -34, width, "GameFontNormal"):SetText(label)
            local dropdown = CreateFrame("DropdownButton", nil, view.page, "WowStyle1DropdownTemplate")
            dropdown:SetPoint("TOPLEFT", x, -57)
            dropdown:SetWidth(width)
            dropdown:SetupMenu(function(_, root)
                for _, choice in ipairs(choices) do
                    root:CreateRadio(choice[1], function() return Character().gold[option] == choice[2] end, function()
                        Character().gold[option] = choice[2]
                        profession.UpdateWindow()
                    end)
                end
            end)
            return dropdown
        end
        view.materials = Dropdown(139, 160, "Materials", "materials", profession.materialChoices)
        view.prices = Dropdown(311, 135, "Prices", "prices", {
            { "Latest lowest", "lowest" }, { "14-day median", "median" },
        })
        local unlearned = CreateFrame("CheckButton", nil, view.page, "UICheckButtonTemplate")
        unlearned:SetPoint("TOPLEFT", 458, -55)
        unlearned.Text:SetText("Include unlearned")
        unlearned:SetChecked(Character().gold.includeUnlearned)
        unlearned:SetScript("OnClick", function(self)
            Character().gold.includeUnlearned = self:GetChecked()
            profession.UpdateWindow()
        end)
        if profession.excludeGear then
            local gear = CreateFrame("CheckButton", nil, view.page, "UICheckButtonTemplate")
            gear:SetPoint("TOPLEFT", 608, -55)
            gear.Text:SetText("Exclude gear")
            gear:SetChecked(Character().gold.excludeGear)
            gear:SetScript("OnClick", function(self)
                Character().gold.excludeGear = self:GetChecked()
                profession.UpdateWindow()
            end)
        end
        local skillX = profession.excludeGear and 752 or 650
        Text(view.page, skillX, -34, 878 - skillX, "GameFontNormal"):SetText("Max " .. profession.shortName .. " skill")
        view.skill = CreateFrame("EditBox", nil, view.page, "InputBoxTemplate")
        view.skill:SetPoint("TOPLEFT", skillX + 6, -58)
        view.skill:SetSize(54, 24)
        view.skill:SetAutoFocus(false)
        view.skill:SetNumeric(true)
        view.skill:SetMaxLetters(3)
        view.skill:SetScript("OnTextChanged", function(self, userInput)
            if userInput then self.edited = true end
        end)
        view.skill:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        view.skill:SetScript("OnEscapePressed", function(self)
            self.edited = false
            self:ClearFocus()
        end)
        view.skill:SetScript("OnEditFocusLost", function(self)
            local value = tonumber(self:GetText())
            if self.edited and value then Character().gold.maxSkill = value end
            self.edited = false
            profession.UpdateWindow()
        end)
        local auto = CreateFrame("Button", nil, view.page, "UIPanelButtonTemplate")
        auto:SetPoint("LEFT", view.skill, "RIGHT", 6, 0)
        auto:SetSize(48, 24)
        auto:SetText("Auto")
        auto:SetScript("OnClick", function()
            view.skill:ClearFocus()
            Character().gold.maxSkill = nil
            profession.UpdateWindow()
        end)
        local favoriteHeader = view.page:CreateTexture(nil, "ARTWORK")
        favoriteHeader:SetAtlas("auctionhouse-icon-favorite")
        favoriteHeader:SetSize(16, 16)
        favoriteHeader:SetPoint("TOPLEFT", 18, -95)
        view.sortHeaders = {}
        local function SortHeader(key, label, x, width)
            local button = CreateFrame("Button", nil, view.page)
            button:SetPoint("TOPLEFT", x, -93)
            button:SetSize(width, 20)
            button:SetFontString(Text(button, 0, 0, width, "GameFontNormal"))
            button:SetText(label)
            local arrow = button:CreateTexture(nil, "ARTWORK")
            arrow:SetTexture("Interface\\Buttons\\UI-ChatIcon-ScrollDown-Up")
            arrow:SetSize(12, 12)
            arrow:SetPoint("LEFT", button, "LEFT", math.min(button:GetFontString():GetStringWidth() + 2, width - 9), 0)
            arrow:Hide()
            button.arrow = arrow
            button:SetScript("OnClick", function()
                local gold = Character().gold
                if (gold.sortKey or "margin") == key then
                    gold.sortAscending = not gold.sortAscending
                else
                    gold.sortAscending = key == "sortName"
                end
                gold.sortKey = key
                UpdateRows(view)
                view.scroll:SetVerticalScroll(0)
            end)
            view.sortHeaders[key] = button
        end
        SortHeader("sortName", "Item / recipe", 40, 216)
        SortHeader("requiredSkill", profession.skillLabel, 262, 62)
        SortHeader("supply", "AH units", 330, 64)
        SortHeader("cash", "Cash materials", 400, 120)
        SortHeader("sale", "Gross sale", 526, 120)
        SortHeader("margin", "Net cash profit", 652, 120)
        SortHeader("roi", "ROI", 778, 68)
        view.scroll = CreateFrame("ScrollFrame", nil, view.page, "ScrollFrameTemplate")
        view.scroll:SetPoint("TOPLEFT", 16, -120)
        view.scroll:SetPoint("BOTTOMRIGHT", -40, 40)
        view.scroll.ScrollBar:ClearAllPoints()
        view.scroll.ScrollBar:SetPoint("TOPLEFT", view.scroll, "TOPRIGHT", 6, 0)
        view.scroll.ScrollBar:SetPoint("BOTTOMLEFT", view.scroll, "BOTTOMRIGHT", 6, 0)
        view.scroll.ScrollBar:SetHideIfUnscrollable(true)
        view.scroll:SetPanExtent(ROW_HEIGHT)
        view.content = CreateFrame("Frame", nil, view.scroll)
        view.content:SetWidth(830)
        view.scroll:SetScrollChild(view.content)
        view.divider = view.content:CreateTexture(nil, "ARTWORK")
        view.divider:SetSize(830, 1)
        view.divider:SetColorTexture(1, 0.82, 0, 0.3)
        view.divider:Hide()
        view.rows = {}
        view.rawEntries = {}
        view.scroll:HookScript("OnVerticalScroll", function() RenderRows(view) end)
        view.scroll:HookScript("OnSizeChanged", function() RenderRows(view) end)
        view.message = Text(view.scroll, 0, -10, 830, "GameFontHighlight")
        view.scan = Text(view.page, 16, -519, 618)
        local recordsButton = CreateFrame("Button", nil, view.page, "UIPanelButtonTemplate")
        recordsButton:SetPoint("BOTTOMRIGHT", -140, 8)
        recordsButton:SetSize(116, 24)
        recordsButton:SetText("Craft records")
        recordsButton:SetScript("OnClick", function() view.OpenRecords() end)
        local hiddenButton = CreateFrame("Button", nil, view.page, "UIPanelButtonTemplate")
        hiddenButton:SetPoint("BOTTOMRIGHT", -16, 8)
        hiddenButton:SetSize(116, 24)
        hiddenButton:SetText("Hidden recipes")
        hiddenButton:SetScript("OnClick", function() view.OpenHidden() end)
        view.search:HookScript("OnTextChanged", function()
            if not view.page:IsShown() then return end
            if SameValues(view.goldInputs, GoldInputs()) and SameValues(view.goldLearned, Character().learned) then
                FilterRows(view)
            else
                profession.UpdateGoldView(view)
            end
        end)
        addon.CreateProfessionDetailView(profession, view)
        addon.CreateProfessionHiddenView(profession, view)
        addon.CreateProfessionCraftRecordsView(profession, view)
    end
end
