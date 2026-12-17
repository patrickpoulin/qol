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
-- The tags go at the right end of the recipe's row in the Cooking window's own
-- list. Hover a tagged recipe to see each material with how many you have.
--
-- Which items count as vendor goods: a built-in list, plus everything sold
-- without a stock limit by a cooking supplier you open (a vendor that sells at
-- least one item on the built-in list), so a meat or egg some other vendor
-- happens to sell isn't counted. "/qol cooking vendor <item>" flips one item
-- either way when the guess is wrong; "/qol cooking vendors reset" forgets
-- what was learned.
--
-- Two client APIs are supported, picked when the window opens:
--   classic: TradeSkillFrame with GetTradeSkillInfo / GetTradeSkillReagentInfo
--   modern:  ProfessionsFrame with C_TradeSkillUI recipe schematics
local _, ns = ...
local QoL = ns.QoL

local COOKING_SPELL = 2550 -- Cooking (any rank); gives the profession's name in this client's language
local REFRESH_DELAY = 0.2 -- seconds; bag changes come in bursts

local PARTIAL_COLOR = { 1, 0.6, 0.1 }
local BUY_COLOR = { 0.4, 0.75, 1 }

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
        vendorItems = {}, -- [itemID] = true, learned from cooking suppliers you open
        learnVersion = nil, -- 2 once the list learned from every vendor (before 0.35.0) was cleared
        overrides = {},   -- [itemID] = true (always vendor goods) or false (never)
    },
    slashHelp = {
        "/qol cooking - turn the Cooking materials helper on or off",
        "/qol cooking vendor <item link or id> - count an item as vendor goods, or stop counting it",
        "/qol cooking vendors - list the items you've marked by hand",
        "/qol cooking vendors reset - forget the items learned from vendors",
        "/qol cooking debug - print what QoL sees in the open Cooking window",
    },
})
ns.Cooking = C

C.results = {} -- list of { recipe, status, some, total }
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

-- If the open vendor is a cooking supplier (sells something on the built-in
-- list), remember everything it sells without a stock limit.
function C:LearnMerchant()
    local count = _G.GetMerchantNumItems and _G.GetMerchantNumItems() or 0
    local unlimited, supplier = {}, false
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
            table.insert(unlimited, id)
            if VENDOR_GOODS[id] then supplier = true end
        end
    end
    if not supplier then return end
    for _, id in ipairs(unlimited) do self.db.vendorItems[id] = true end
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
    for _, recipe in ipairs(self.backend.Recipes()) do
        local status, some, total = self:Classify(recipe)
        if status then
            local res = { recipe = recipe, status = status, some = some, total = total }
            table.insert(self.results, res)
            self.byKey[recipe.key] = res
        end
    end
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
-- Tags on the recipe list
----------------------------------------------------------------------

local function rowOnEnter(row)
    if C.active and row.qolRes then
        C:ShowTooltip(row, row.qolRes)
        row.qolTooltip = true
    end
end

local function rowOnLeave(row)
    if row.qolTooltip then
        row.qolTooltip = nil
        GameTooltip:Hide()
    end
end

-- Show res's tag on a row of the window's list, or hide it when res is nil.
local function setTag(row, res)
    if not row.qolTag then
        if not res then return end
        local tag = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        tag:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.qolTag = tag
        row:HookScript("OnEnter", rowOnEnter)
        row:HookScript("OnLeave", rowOnLeave)
    end
    row.qolRes = res or nil
    if res then
        local text, color = tagFor(res)
        row.qolTag:SetText(text)
        row.qolTag:SetTextColor(color[1], color[2], color[3])
        row.qolTag:Show()
    else
        row.qolTag:Hide()
    end
end

-- Classic list: a fixed set of buttons, TradeSkillSkill1..N, each with the
-- recipe's index as its ID.
function Classic.UpdateTags()
    for i = 1, _G.TRADE_SKILLS_DISPLAYED or 8 do
        local button = _G["TradeSkillSkill" .. i]
        if not button then break end
        setTag(button, C.active and button:IsShown() and C.byKey[button:GetID()] or nil)
    end
end

-- Modern list: a ScrollBox whose rows carry the recipe info as element data.
local function modernRecipeID(row)
    local node = row.GetElementData and row:GetElementData()
    local data = node and node.GetData and node:GetData()
    local info = type(data) == "table" and data.recipeInfo
    return info and info.recipeID
end

function Modern.UpdateTags()
    local page = _G.ProfessionsFrame and _G.ProfessionsFrame.CraftingPage
    local box = page and page.RecipeList and page.RecipeList.ScrollBox
    if not (box and box.ForEachFrame) then return end
    if not C.boxHooked and box.Update then
        -- Runs whenever the list redraws: scrolling, filtering, collapsing.
        hooksecurefunc(box, "Update", QoL:Guard("Cooking list", function() Modern.UpdateTags() end))
        C.boxHooked = true
    end
    box:ForEachFrame(function(row)
        local id = C.active and modernRecipeID(row)
        setTag(row, id and C.byKey[id] or nil)
    end)
end

-- How many rows of the window's list QoL can see, for /qol cooking debug.
function C:CountRows()
    local rows, tagged = 0, 0
    local function count(row)
        rows = rows + 1
        if row.qolRes then tagged = tagged + 1 end
    end
    if self.backend == Classic then
        for i = 1, _G.TRADE_SKILLS_DISPLAYED or 8 do
            local button = _G["TradeSkillSkill" .. i]
            if button then count(button) end
        end
    elseif self.backend == Modern then
        local page = _G.ProfessionsFrame and _G.ProfessionsFrame.CraftingPage
        local box = page and page.RecipeList and page.RecipeList.ScrollBox
        if box and box.ForEachFrame then box:ForEachFrame(count) end
    end
    return rows, tagged
end

function C:UpdateRowTags()
    if self.backend and self.backend.UpdateTags then self.backend.UpdateTags() end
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
    if self.backend == Classic then
        if not self.hooked and _G.TradeSkillFrame_Update then
            hooksecurefunc("TradeSkillFrame_Update", QoL:Guard("Cooking list", function() C:OnListUpdate() end))
            self.hooked = true
        end
    end
    self:UpdateRowTags()
end

-- The classic list redraws on every scroll, selection and collapse, and row
-- numbers shift when a section is collapsed, so rescan with it.
function C:OnListUpdate()
    if self.refreshing then return end
    self.refreshing = true
    self:Scan()
    self:UpdateRowTags()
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

function C:OnLoad()
    self.charDB.panel = nil -- the side panel was removed in 0.28.1
    -- Before 0.35.0 every vendor's goods were learned, which could count real
    -- ingredients as vendor goods. Start that list over.
    if self.db.learnVersion ~= 2 then
        wipe(self.db.vendorItems)
        self.db.learnVersion = 2
    end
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
            C:UpdateRowTags()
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
    elseif cmd == "vendors" and rest:lower() == "reset" then
        wipe(self.db.vendorItems)
        QoL:Print("forgot the items learned from vendors. Open a cooking supplier to learn them again.")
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
        QoL:Print(("list rows seen: %d, tagged on screen: %d"):format(self:CountRows()))
    else
        QoL:Print("unknown command. Type /qol for help.")
    end
end
