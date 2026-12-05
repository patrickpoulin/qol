-- Cooking ("/qol cooking"): which Cooking recipes you have some of the
-- materials for.
--
-- The game's Cooking window already shows the recipes you can make right now.
-- This adds the next step down: recipes you can't make yet but have some of
-- the materials for. Cheap vendor goods (spices, water, milk, flour...) don't
-- count, because you can always buy them. They still show as missing when
-- you hover a recipe.
--
--   amber "2/3"  you have 2 of the 3 non-vendor materials (at least one of each)
--   blue "buy"   you have every non-vendor material; only vendor goods are missing
--
-- The tags go on the recipe list itself, and a panel beside the window lists
-- just those recipes; click one to select it in the window.
--
-- Which items count as vendor goods: a built-in list, plus everything sold by
-- any vendor you open (limited-stock items excluded). "/qol cooking vendor
-- <item>" flips one item either way when the guess is wrong.
--
-- Two client APIs are supported, picked when the window opens:
--   classic: TradeSkillFrame with GetTradeSkillInfo / GetTradeSkillReagentInfo
--   modern:  ProfessionsFrame with C_TradeSkillUI recipe schematics
local _, ns = ...
local QoL = ns.QoL

local COOKING_SPELL = 2550 -- Cooking (any rank); gives the profession's name in this client's language
local PANEL_WIDTH, PANEL_HEIGHT = 240, 330
local ROW_HEIGHT = 16
local SCROLLBAR_SPACE = 26
local REFRESH_DELAY = 0.2 -- seconds; bag changes come in bursts

local PARTIAL_COLOR = { 1, 0.6, 0.1 }
local BUY_COLOR = { 0.4, 0.75, 1 }

local BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- Vendor goods used in Cooking, known before you've visited any vendor.
local VENDOR_GOODS = {
    [159] = true,   -- Refreshing Spring Water
    [1179] = true,  -- Ice Cold Milk
    [2678] = true,  -- Mild Spices
    [2692] = true,  -- Hot Spices
    [2894] = true,  -- Rhapsody Malt
    [3713] = true,  -- Soothing Spices
    [17194] = true, -- Holiday Spices
    [17196] = true, -- Holiday Spirits
    [30817] = true, -- Simple Flour
}

local C = QoL:RegisterModule("cooking", {
    name = "Cooking",
    description = "show Cooking recipes you have some of the materials for",
    defaults = {
        enabled = true,
        vendorItems = {}, -- [itemID] = true, learned from vendors you open
        overrides = {},   -- [itemID] = true (always vendor goods) or false (never)
    },
    charDefaults = {
        panel = true, -- show the panel beside the Cooking window
    },
    slashHelp = {
        "/qol cooking - turn the Cooking materials helper on or off",
        "/qol cooking vendor <item link or id> - count an item as vendor goods, or stop counting it",
        "/qol cooking vendors - list the items you've marked by hand",
        "/qol cooking debug - print what QoL sees in the open Cooking window",
    },
})
ns.Cooking = C

C.results = {} -- sorted list of { recipe, status, some, total }
C.byKey = {}   -- [recipe key] = result

local function refreshHelpers()
    if ns.Todo and ns.Todo.RefreshHelpers then ns.Todo:RefreshHelpers() end
end

local function idFromLink(link)
    return link and tonumber(link:match("item:(%d+)")) or nil
end

local function cookingName()
    local name
    if _G.C_Spell and _G.C_Spell.GetSpellName then
        name = _G.C_Spell.GetSpellName(COOKING_SPELL)
    elseif _G.GetSpellInfo then
        name = _G.GetSpellInfo(COOKING_SPELL)
    end
    return name or "Cooking"
end

----------------------------------------------------------------------
-- Vendor goods
----------------------------------------------------------------------

function C:IsVendorItem(itemID)
    if not itemID then return false end
    local override = self.db.overrides[itemID]
    if override ~= nil then return override end
    return VENDOR_GOODS[itemID] or self.db.vendorItems[itemID] or false
end

-- Remember everything the open vendor sells without a stock limit.
function C:LearnMerchant()
    local count = _G.GetMerchantNumItems and _G.GetMerchantNumItems() or 0
    for i = 1, count do
        local id = _G.GetMerchantItemID and _G.GetMerchantItemID(i)
            or idFromLink(_G.GetMerchantItemLink and _G.GetMerchantItemLink(i))
        local stock
        local MF = _G.C_MerchantFrame
        if MF and MF.GetItemInfo then
            local info = MF.GetItemInfo(i)
            stock = info and info.numAvailable
        elseif _G.GetMerchantItemInfo then
            stock = select(5, _G.GetMerchantItemInfo(i))
        end
        if id and (stock == nil or stock < 0) then
            self.db.vendorItems[id] = true
        end
    end
end

----------------------------------------------------------------------
-- Client APIs. Each backend returns recipes as
--   { key, name, numAvailable, reagents = { { itemID, name, need, have } } }
----------------------------------------------------------------------

local Classic = { label = "classic (TradeSkillFrame)" }

function Classic.Usable()
    return _G.GetNumTradeSkills and _G.GetTradeSkillInfo and _G.TradeSkillFrame and true or false
end

function Classic.Host() return _G.TradeSkillFrame end

function Classic.Profession()
    return _G.GetTradeSkillLine and (_G.GetTradeSkillLine()) or nil
end

function Classic.Recipes()
    local list = {}
    for i = 1, _G.GetNumTradeSkills() or 0 do
        local name, kind, numAvailable = _G.GetTradeSkillInfo(i)
        if name and kind ~= "header" and kind ~= "subheader" then
            local recipe = { key = i, name = name, numAvailable = numAvailable or 0, reagents = {} }
            for j = 1, _G.GetTradeSkillNumReagents(i) or 0 do
                local rName, _, need, have = _G.GetTradeSkillReagentInfo(i, j)
                local link = _G.GetTradeSkillReagentItemLink and _G.GetTradeSkillReagentItemLink(i, j)
                table.insert(recipe.reagents, {
                    itemID = idFromLink(link), name = rName, need = need or 1, have = have or 0,
                })
            end
            table.insert(list, recipe)
        end
    end
    return list
end

-- Select the recipe and scroll the list so it's on screen.
function Classic.Select(index)
    if _G.TradeSkillFrame_SetSelection then _G.TradeSkillFrame_SetSelection(index) end
    local scroll, bar = _G.TradeSkillListScrollFrame, _G.TradeSkillListScrollFrameScrollBar
    local shown = _G.TRADE_SKILLS_DISPLAYED or 8
    if scroll and bar and _G.FauxScrollFrame_GetOffset then
        local offset = _G.FauxScrollFrame_GetOffset(scroll)
        if index <= offset or index > offset + shown then
            local maxOffset = math.max(0, (_G.GetNumTradeSkills() or 0) - shown)
            local target = math.min(math.max(0, index - 1), maxOffset)
            bar:SetValue(target * (_G.TRADE_SKILL_HEIGHT or 16))
        end
    end
    if _G.TradeSkillFrame_Update then _G.TradeSkillFrame_Update() end
end

local Modern = { label = "modern (C_TradeSkillUI)" }

function Modern.Usable()
    local T = _G.C_TradeSkillUI
    return T and T.GetAllRecipeIDs and T.GetRecipeInfo and T.GetRecipeSchematic and true or false
end

function Modern.Host() return _G.ProfessionsFrame or _G.TradeSkillFrame end

function Modern.Profession()
    local T = _G.C_TradeSkillUI
    local info = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
    if info and info.professionName then return info.professionName end
    info = T.GetChildProfessionInfo and T.GetChildProfessionInfo()
    return info and (info.parentProfessionName or info.professionName) or nil
end

function Modern.Recipes()
    local T = _G.C_TradeSkillUI
    local list = {}
    for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
        local info = T.GetRecipeInfo(id)
        if info and info.learned then
            local recipe = { key = id, name = info.name, numAvailable = info.numAvailable or 0, reagents = {} }
            local schematic = T.GetRecipeSchematic(id, false)
            for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
                -- Required materials only; optional and finishing slots are skipped.
                if slot.required ~= false and slot.reagents and slot.reagents[1] then
                    local itemID, have = nil, 0
                    for _, reagent in ipairs(slot.reagents) do
                        if reagent.itemID then
                            itemID = itemID or reagent.itemID
                            have = have + (QoL.GetItemCount(reagent.itemID) or 0)
                        end
                    end
                    if itemID then
                        table.insert(recipe.reagents, {
                            itemID = itemID,
                            name = QoL.GetItemName(itemID) or ("item " .. itemID),
                            need = slot.quantityRequired or 1,
                            have = have,
                        })
                    end
                end
            end
            table.insert(list, recipe)
        end
    end
    return list
end

function Modern.Select(id)
    local T = _G.C_TradeSkillUI
    local page = _G.ProfessionsFrame and _G.ProfessionsFrame.CraftingPage
    local list = page and page.RecipeList
    local info = T.GetRecipeInfo(id)
    if list and list.SelectRecipe and info and pcall(list.SelectRecipe, list, info, true) then return end
    if T.OpenRecipe then pcall(T.OpenRecipe, id) end
end

local function pickBackend()
    if Classic.Usable() then return Classic end
    if Modern.Usable() then return Modern end
end

----------------------------------------------------------------------
-- Scanning
----------------------------------------------------------------------

-- "partial", "buy" or nil, plus how many non-vendor materials you have some
-- of and how many the recipe needs.
function C:Classify(recipe)
    if (recipe.numAvailable or 0) > 0 then return nil end
    local total, some, full = 0, 0, 0
    for _, reagent in ipairs(recipe.reagents) do
        reagent.vendor = self:IsVendorItem(reagent.itemID)
        if not reagent.vendor then
            total = total + 1
            if reagent.have > 0 then some = some + 1 end
            if reagent.have >= reagent.need then full = full + 1 end
        end
    end
    if total == 0 then return nil end -- nothing but vendor goods
    if full == total then return "buy", some, total end
    if some > 0 then return "partial", some, total end
end

function C:Scan()
    wipe(self.results)
    wipe(self.byKey)
    if not self.active then return end
    for order, recipe in ipairs(self.backend.Recipes()) do
        local status, some, total = self:Classify(recipe)
        if status then
            local res = { recipe = recipe, status = status, some = some, total = total, order = order }
            table.insert(self.results, res)
            self.byKey[recipe.key] = res
        end
    end
    -- "buy" first, then the closest to complete, then the window's own order.
    table.sort(self.results, function(a, b)
        if a.status ~= b.status then return a.status == "buy" end
        local fa, fb = a.some / a.total, b.some / b.total
        if fa ~= fb then return fa > fb end
        return a.order < b.order
    end)
end

local function tagFor(res)
    if res.status == "buy" then return "buy", BUY_COLOR end
    return ("%d/%d"):format(res.some, res.total), PARTIAL_COLOR
end

----------------------------------------------------------------------
-- Tooltip
----------------------------------------------------------------------

function C:ShowTooltip(owner, res)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(res.recipe.name, 1, 1, 1)
    if res.status == "buy" then
        GameTooltip:AddLine("You only need vendor goods for this.", BUY_COLOR[1], BUY_COLOR[2], BUY_COLOR[3], true)
    else
        GameTooltip:AddLine(("You have some of %d of %d materials (vendor goods not counted)."):format(res.some, res.total),
            PARTIAL_COLOR[1], PARTIAL_COLOR[2], PARTIAL_COLOR[3], true)
    end
    for _, reagent in ipairs(res.recipe.reagents) do
        local enough = reagent.have >= reagent.need
        local name = reagent.name or ("item " .. tostring(reagent.itemID))
        local r, g, b = 1, 1, 1
        if reagent.vendor then
            name = name .. " (vendor)"
            r, g, b = 0.6, 0.6, 0.6
        end
        local cr, cg, cb = 1, 0.25, 0.25
        if enough then cr, cg, cb = 0.25, 1, 0.25 end
        GameTooltip:AddDoubleLine(name, ("%d/%d"):format(reagent.have, reagent.need), r, g, b, cr, cg, cb)
    end
    GameTooltip:Show()
end

----------------------------------------------------------------------
-- Tags on the classic recipe list
----------------------------------------------------------------------

local function rowOnEnter(button)
    local res = C.active and C.byKey[button:GetID()]
    if res then
        C:ShowTooltip(button, res)
        button.qolTooltip = true
    end
end

local function rowOnLeave(button)
    if button.qolTooltip then
        button.qolTooltip = nil
        GameTooltip:Hide()
    end
end

function C:UpdateRowTags()
    local shown = _G.TRADE_SKILLS_DISPLAYED or 8
    for i = 1, shown do
        local button = _G["TradeSkillSkill" .. i]
        if not button then break end
        if not button.qolTag then
            local tag = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            tag:SetPoint("RIGHT", button, "RIGHT", -4, 0)
            button.qolTag = tag
            button:HookScript("OnEnter", rowOnEnter)
            button:HookScript("OnLeave", rowOnLeave)
        end
        local res = self.active and button:IsShown() and self.byKey[button:GetID()]
        if res then
            local text, color = tagFor(res)
            button.qolTag:SetText(text)
            button.qolTag:SetTextColor(color[1], color[2], color[3])
            button.qolTag:Show()
        else
            button.qolTag:Hide()
        end
    end
end

----------------------------------------------------------------------
-- Panel beside the window
----------------------------------------------------------------------

function C:BuildPanel(host)
    if self.panel then
        if self.panel:GetParent() ~= host then
            self.panel:SetParent(host)
            self.reopen:SetParent(host)
            self:AnchorPanel(host)
        end
        return
    end

    local f = CreateFrame("Frame", "QoLCookingPanel", host, "BackdropTemplate")
    f:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0, 0, 0, 0.85)
    f:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    f:EnableMouse(true)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -10)
    title:SetText("Some materials")

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    hint:SetText("Vendor goods aren't counted.")

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() C:SetPanelShown(false) end)

    local scroll = QoL.CreateScrollFrame(f)
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -42)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -SCROLLBAR_SPACE, 8)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(PANEL_WIDTH - SCROLLBAR_SPACE - 6, 1)
    scroll:SetScrollChild(child)

    local empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("TOPLEFT", scroll, "TOPLEFT", 4, -4)
    empty:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    empty:SetJustifyH("LEFT")
    empty:SetText("No recipes where you have some of the materials.")

    -- Shown in place of the panel after it's closed.
    local reopen = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    reopen:SetSize(110, 22)
    reopen:SetText("Some materials")
    reopen:SetScript("OnClick", function() C:SetPanelShown(true) end)

    f.scroll, f.child, f.empty, f.rows = scroll, child, empty, {}
    self.panel, self.reopen = f, reopen
    self:AnchorPanel(host)
    QoL:GuardScripts("Cooking panel", close, "OnClick")
end

function C:AnchorPanel(host)
    -- The classic window's art has a wide see-through border on the right.
    local x, y = 2, 0
    if host == _G.TradeSkillFrame and self.backend == Classic then x, y = -32, -12 end
    self.panel:ClearAllPoints()
    self.panel:SetPoint("TOPLEFT", host, "TOPRIGHT", x, y)
    self.reopen:ClearAllPoints()
    self.reopen:SetPoint("TOPLEFT", host, "TOPRIGHT", x, y)
end

local function createRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local tag = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tag:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetPoint("LEFT", row, "LEFT", 4, 0)
    name:SetPoint("RIGHT", tag, "LEFT", -4, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    row.tag, row.name = tag, name
    row:SetScript("OnEnter", function(r) if r.res then C:ShowTooltip(r, r.res) end end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(r)
        if r.res and C.backend and C.active then C.backend.Select(r.res.recipe.key) end
    end)
    return row
end

function C:UpdatePanel()
    local f = self.panel
    if not f then return end
    local show = self.active and self.charDB.panel
    f:SetShown(show and true or false)
    self.reopen:SetShown((self.active and not self.charDB.panel) and true or false)
    if not show then return end

    local width = f.child:GetWidth()
    for i, res in ipairs(self.results) do
        local row = f.rows[i]
        if not row then
            row = createRow(f.child)
            row:SetPoint("TOPLEFT", f.child, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
            f.rows[i] = row
        end
        row:SetWidth(width)
        row.res = res
        local text, color = tagFor(res)
        row.name:SetText(res.recipe.name)
        row.tag:SetText(text)
        row.tag:SetTextColor(color[1], color[2], color[3])
        row:Show()
    end
    for i = #self.results + 1, #f.rows do
        f.rows[i].res = nil
        f.rows[i]:Hide()
    end
    f.child:SetHeight(math.max(1, #self.results * ROW_HEIGHT))
    f.empty:SetShown(#self.results == 0)
end

function C:SetPanelShown(on)
    self.charDB.panel = on and true or false
    self:UpdatePanel()
end

----------------------------------------------------------------------
-- Window open / close / refresh
----------------------------------------------------------------------

function C:Refresh()
    self.backend = pickBackend()
    local host = self.backend and self.backend.Host()
    local profession = self.backend and self.backend.Profession()
    self.active = (self.db.enabled and host and host:IsShown() and profession == cookingName()) and true or false
    self:Scan()
    if self.active then self:BuildPanel(host) end -- builds it once, re-parents if the window changed
    if self.backend == Classic then
        if not self.hooked and _G.TradeSkillFrame_Update then
            hooksecurefunc("TradeSkillFrame_Update", QoL:Guard("Cooking list", function() C:OnListUpdate() end))
            self.hooked = true
        end
        self:UpdateRowTags()
    end
    self:UpdatePanel()
end

-- The classic list redraws on every scroll, selection and collapse, and row
-- numbers shift when a section is collapsed, so rescan with it.
function C:OnListUpdate()
    if self.refreshing then return end
    self.refreshing = true
    self:Scan()
    self:UpdateRowTags()
    self:UpdatePanel()
    self.refreshing = false
end

function C:QueueRefresh()
    if self.queued then return end
    self.queued = true
    C_Timer.After(REFRESH_DELAY, function()
        C.queued = false
        C:Refresh()
    end)
end

function C:SetEnabled(on)
    self.db.enabled = on and true or false
    self:Refresh()
    refreshHelpers()
end

function C:OnEnable()
    local f = CreateFrame("Frame")
    for _, event in ipairs({
        "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_UPDATE",
        "TRADE_SKILL_LIST_UPDATE", "BAG_UPDATE_DELAYED", "MERCHANT_SHOW",
    }) do
        pcall(f.RegisterEvent, f, event) -- not every client has every event
    end
    f:SetScript("OnEvent", QoL:Guard("Cooking", function(_, event)
        if event == "MERCHANT_SHOW" then
            C:LearnMerchant()
        elseif event == "TRADE_SKILL_CLOSE" then
            C.active = false
            C:Scan()
            C:UpdatePanel()
        else
            C:QueueRefresh()
        end
    end))
end

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------

local function itemLabel(itemID)
    return QoL.GetItemName(itemID) or ("item " .. itemID)
end

function C:OnSlash(args)
    local cmd, rest = (args or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "" or cmd == "on" or cmd == "off" then
        local on = not self.db.enabled
        if cmd ~= "" then on = cmd == "on" end
        self:SetEnabled(on)
        QoL:Print("Cooking materials helper " .. (on and "on." or "off."))
    elseif cmd == "vendor" then
        local itemID = idFromLink(rest) or tonumber(rest)
        if not itemID then
            QoL:Print("usage: /qol cooking vendor <item link or id> (shift-click the item to link it)")
            return
        end
        local now = not self:IsVendorItem(itemID)
        local default = VENDOR_GOODS[itemID] or self.db.vendorItems[itemID] or false
        -- Store only what differs from the default, so going back clears it.
        if now == default then self.db.overrides[itemID] = nil else self.db.overrides[itemID] = now end
        QoL:Print(("%s %s."):format(itemLabel(itemID),
            now and "now counts as vendor goods" or "no longer counts as vendor goods"))
        self:Refresh()
    elseif cmd == "vendors" then
        local any = false
        for itemID, isVendor in pairs(self.db.overrides) do
            any = true
            print(("  %s: %s"):format(itemLabel(itemID), isVendor and "vendor goods" or "not vendor goods"))
        end
        local learned = 0
        for _ in pairs(self.db.vendorItems) do learned = learned + 1 end
        if not any then QoL:Print("no items marked by hand.") end
        QoL:Print(("%d items learned from vendors you've opened."):format(learned))
    elseif cmd == "debug" then
        local backend = pickBackend()
        QoL:Print("API: " .. (backend and backend.label or "none found"))
        if backend then
            local host = backend.Host()
            QoL:Print(("window: %s, profession: %s (looking for %s)"):format(
                host and (host:IsShown() and "open" or "closed") or "missing",
                tostring(backend.Profession()), cookingName()))
        end
        self:Refresh()
        local partial, buy = 0, 0
        for _, res in ipairs(self.results) do
            if res.status == "buy" then buy = buy + 1 else partial = partial + 1 end
        end
        QoL:Print(("active: %s, some materials: %d, vendor goods only: %d"):format(tostring(self.active), partial, buy))
    else
        QoL:Print("unknown command. Type /qol for help.")
    end
end
