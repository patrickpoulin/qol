-- Flyouts: the secure frames. A hidden toggle button the macro /clicks, and the
-- popup of secure action buttons it shows next to the action button.
--
-- Based on Flyout Bars by saestad (https://github.com/saestad/Forever-Flyout-Bars),
-- MIT License, Copyright (c) 2026 saestad. See LICENSE-FlyoutBars.txt in this folder.
--
-- Showing and hiding go through the restricted environment, so they work in
-- combat. Everything that creates frames or sets attributes, points or sizes
-- returns early in combat and is redone when combat ends.
local _, ns = ...
local QoL = ns.QoL
local F = ns.Flyouts

F.frames = {} -- [bar.id] = { toggle, popup, closer, buttons, anchor }

local GAP = 2           -- between the action button and the popup
local PAD = 3           -- inside the popup
local SPACING = 4       -- between popup buttons
local DEFAULT_SIZE = 36 -- button size when the macro isn't on a visible action button

-- popup point, anchor point, x, y
local ANCHORS = {
    UP    = { "BOTTOM", "TOP",    0,    GAP },
    DOWN  = { "TOP",    "BOTTOM", 0,   -GAP },
    RIGHT = { "LEFT",   "RIGHT",  GAP,  0   },
    LEFT  = { "RIGHT",  "LEFT",  -GAP,  0   },
}

-- The corner the first button sits in, the step away from the action button,
-- and the step to the next column or row of the same line.
local GRID = {
    UP    = { point = "BOTTOMLEFT", out = { 0,  1 }, across = { 1,  0 } },
    DOWN  = { point = "TOPLEFT",    out = { 0, -1 }, across = { 1,  0 } },
    RIGHT = { point = "TOPLEFT",    out = { 1,  0 }, across = { 0, -1 } },
    LEFT  = { point = "TOPRIGHT",   out = { -1, 0 }, across = { 0, -1 } },
}

-- Restricted code: the macro's /click.
local TOGGLE_SNIPPET = [[
    local popup = self:GetFrameRef("popup")
    if not popup then return end
    if popup:IsShown() then popup:Hide() else popup:Show() end
]]

-- Restricted code: after a popup button is used. The spell fires on key down or
-- up depending on a setting; the release always comes last, so close on it.
local CLOSE_AFTER_CLICK = [[
    if not down and self:GetAttribute("qol-close") then owner:Hide() end
]]

-- Restricted code: Escape closes the open popup.
local ON_SHOW = [[ self:SetBindingClick(true, "ESCAPE", self:GetAttribute("qol-closer")) ]]
local ON_HIDE = [[ self:ClearBindings() ]]
local CLOSER_CLICK = [[ self:GetFrameRef("popup"):Hide() ]]

local C_Spell = _G.C_Spell
local GetActionInfo = _G.GetActionInfo or (_G.C_ActionBar and _G.C_ActionBar.GetActionInfo)
local GetActionText = _G.GetActionText or (_G.C_ActionBar and _G.C_ActionBar.GetActionText)

---------------------------------------------------------------------------
-- Button visuals: cooldown, item count, out-of-mana and unusable tints
---------------------------------------------------------------------------

local function updateButton(b, e)
    local start, duration
    if e.type == "spell" then
        if C_Spell and C_Spell.GetSpellCooldown then
            local info = C_Spell.GetSpellCooldown(e.id)
            if info then start, duration = info.startTime, info.duration end
        elseif _G.GetSpellCooldown then
            start, duration = _G.GetSpellCooldown(e.id)
        end
    else
        local f = (_G.C_Container and _G.C_Container.GetItemCooldown) or _G.GetItemCooldown
        if f then start, duration = f(e.id) end
    end
    if QoL.IsSecret(start) or QoL.IsSecret(duration) then return end
    if start and duration and duration > 0 then
        b.cooldown:SetCooldown(start, duration)
    else
        b.cooldown:Clear()
    end

    local usable, noPower = true, false
    if e.type == "item" then
        local count = QoL.GetItemCount(e.id, false, true) or 0
        b.count:SetText(count ~= 1 and count or "")
        b.icon:SetDesaturated(count == 0)
        local f = (_G.C_Item and _G.C_Item.IsUsableItem) or _G.IsUsableItem
        if f then usable, noPower = f(e.id) end
    else
        b.count:SetText("")
        b.icon:SetDesaturated(false)
        local f = (C_Spell and C_Spell.IsSpellUsable) or _G.IsUsableSpell
        if f then usable, noPower = f(e.id) end
    end
    if QoL.IsSecret(usable) or QoL.IsSecret(noPower) then return end
    if usable then
        b.icon:SetVertexColor(1, 1, 1)
    elseif noPower then
        b.icon:SetVertexColor(0.5, 0.5, 1)
    else
        b.icon:SetVertexColor(0.4, 0.4, 0.4)
    end
end

function F:UpdateButtons(fr)
    for _, b in ipairs(fr.buttons) do
        if b.entry then
            b.icon:SetTexture(select(2, self:EntryInfo(b.entry)))
            updateButton(b, b.entry)
        end
    end
end

local updater = CreateFrame("Frame")
for _, e in ipairs({ "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "BAG_UPDATE_COOLDOWN",
    "BAG_UPDATE_DELAYED", "UNIT_POWER_FREQUENT" }) do
    pcall(updater.RegisterEvent, updater, e)
end
updater:SetScript("OnEvent", QoL:Guard("Flyout buttons", function(_, event, unit)
    if event == "UNIT_POWER_FREQUENT" and unit ~= "player" then return end
    for _, fr in pairs(F.frames) do
        if fr.popup:IsShown() then F:UpdateButtons(fr) end
    end
end))

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------

local function buttonOnEnter(b)
    if not b.entry then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    F:SetEntryTooltip(GameTooltip, b.entry)
end

local function createButton(fr, i)
    local popup = fr.popup
    local b = CreateFrame("Button", popup:GetName() .. "Button" .. i, popup, "SecureActionButtonTemplate")
    -- Newer clients run secure clicks on key down or up per the user's setting
    -- and need both registered; older ones would fire twice, so only the
    -- release there (as the one-key fishing button does).
    if GetCVar("ActionButtonUseKeyDown") ~= nil then
        b:RegisterForClicks("AnyUp", "AnyDown")
    else
        b:RegisterForClicks("AnyUp")
    end
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints()
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b:SetScript("OnEnter", buttonOnEnter)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetScript("PostClick", function() end) -- give the wrapper a script to wrap
    SecureHandlerWrapScript(b, "PostClick", popup, CLOSE_AFTER_CLICK)
    fr.buttons[i] = b
    return b
end

function F:GetFrames(bar)
    local fr = self.frames[bar.id]
    if fr then return fr end

    local id = bar.id
    local popup = CreateFrame("Frame", "QoLFlyoutPopup" .. id, UIParent, "SecureHandlerShowHideTemplate")
    popup:SetFrameStrata("DIALOG")
    popup:SetClampedToScreen(true)
    popup:Hide()
    local bg = popup:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.55)
    for _, pts in ipairs({
        { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, -1 },
        { "TOPLEFT", "BOTTOMLEFT", -1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 },
    }) do
        local t = popup:CreateTexture(nil, "BORDER")
        t:SetColorTexture(0.45, 0.55, 0.65, 0.8)
        t:SetPoint(pts[1], popup, pts[1], pts[3], pts[4])
        t:SetPoint(pts[2], popup, pts[2], pts[3], pts[4])
        if pts[3] == 0 then t:SetHeight(1) else t:SetWidth(1) end
    end

    -- Shown only while the popup is: it covers the screen below all other UI,
    -- so clicking the game world closes the popup, and Escape is bound to it.
    local closer = CreateFrame("Button", "QoLFlyoutPopup" .. id .. "Close", popup, "SecureHandlerClickTemplate")
    closer:SetFrameStrata("BACKGROUND")
    closer:SetAllPoints(UIParent)
    closer:EnableMouse(true)
    closer:RegisterForClicks("AnyDown")
    SecureHandlerSetFrameRef(closer, "popup", popup)
    closer:SetAttribute("_onclick", CLOSER_CLICK)

    popup:SetAttribute("qol-closer", closer:GetName())
    popup:SetAttribute("_onshow", ON_SHOW)
    popup:SetAttribute("_onhide", ON_HIDE)

    -- No size, so it's invisible; it only exists for the macro to /click.
    local toggle = CreateFrame("Button", self.ToggleName(bar), UIParent, "SecureHandlerClickTemplate")
    -- Both, so the /click works whichever way the game sends it.
    toggle:RegisterForClicks("AnyUp", "AnyDown")
    toggle:SetAttribute("_onclick", TOGGLE_SNIPPET)
    SecureHandlerSetFrameRef(toggle, "popup", popup)
    -- Out of combat, open next to whichever action button was clicked.
    toggle:SetScript("PreClick", function() F:AnchorFromMouse(id) end)

    fr = { id = id, popup = popup, toggle = toggle, buttons = {} }
    popup:HookScript("OnShow", function() F:UpdateButtons(fr) end)
    self.frames[id] = fr
    return fr
end

local function layout(bar, fr, size)
    local n = #bar.entries
    local g = GRID[bar.direction] or GRID.UP
    local across = math.max(1, math.min(bar.lines or 1, math.max(n, 1)))
    local outward = math.max(1, math.ceil(n / across))
    local stride = size + SPACING
    for i = 1, n do
        local b = fr.buttons[i]
        local o, a = math.floor((i - 1) / across), (i - 1) % across
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint(g.point, fr.popup, g.point,
            g.out[1] * (PAD + o * stride) + g.across[1] * (PAD + a * stride),
            g.out[2] * (PAD + o * stride) + g.across[2] * (PAD + a * stride))
    end
    local long = outward * size + (outward - 1) * SPACING + 2 * PAD
    local short = across * size + (across - 1) * SPACING + 2 * PAD
    if bar.direction == "LEFT" or bar.direction == "RIGHT" then
        fr.popup:SetSize(long, short)
    else
        fr.popup:SetSize(short, long)
    end
end

function F:BuildBar(bar)
    if InCombatLockdown() then self.pending = true return end
    local fr = self:GetFrames(bar)
    for i, e in ipairs(bar.entries) do
        local b = fr.buttons[i] or createButton(fr, i)
        b:SetAttribute("type", e.type)
        if e.type == "spell" then
            -- by name, so it casts the highest rank you know
            b:SetAttribute("spell", F.GetSpellName(e.id) or e.id)
            b:SetAttribute("item", nil)
        else
            b:SetAttribute("item", "item:" .. e.id)
            b:SetAttribute("spell", nil)
        end
        b:SetAttribute("qol-close", bar.closeOnUse and true or nil)
        b.entry = e
        b:Show()
    end
    for i = #bar.entries + 1, #fr.buttons do
        local b = fr.buttons[i]
        b:SetAttribute("type", nil)
        b.entry = nil
        b:Hide()
    end
    self:ApplyAnchor(bar, fr.anchor)
    if fr.popup:IsShown() then
        if #bar.entries == 0 then fr.popup:Hide() else self:UpdateButtons(fr) end
    end
    self:RequestScan()
end

function F:BuildAll()
    if InCombatLockdown() then self.pending = true return end
    for _, bar in ipairs(self.charDB.bars) do
        local ok, err = pcall(self.BuildBar, self, bar)
        if not ok then QoL:Print(("|cffff5555flyout \"%s\" couldn't be built:|r %s"):format(bar.name, tostring(err))) end
    end
end

-- Frames can't be destroyed: a deleted flyout's frames are emptied and hidden.
function F:ReleaseBar(id)
    local fr = self.frames[id]
    if not fr or InCombatLockdown() then return end
    fr.popup:Hide()
    for _, b in ipairs(fr.buttons) do
        b:SetAttribute("type", nil)
        b.entry = nil
        b:Hide()
    end
    self.frames[id] = nil
end

---------------------------------------------------------------------------
-- Finding the action button that holds the macro
---------------------------------------------------------------------------

local function buttonSlot(f)
    local slot
    if f._state_type == "action" then slot = f._state_action end -- LibActionButton bars
    if type(slot) ~= "number" then slot = f.action end            -- Blizzard bars and most others
    if type(slot) == "number" and slot > 0 then return slot end
end

local function holdsMacro(f, name)
    local slot = buttonSlot(f)
    return slot and GetActionInfo(slot) == "macro" and GetActionText(slot) == name
end

function F:ApplyAnchor(bar, anchor)
    if InCombatLockdown() then return end
    local fr = self.frames[bar.id]
    if not fr then return end
    local size, scale = DEFAULT_SIZE, 1
    local w = anchor and anchor:GetWidth()
    if w and w > 1 then
        size = w
        scale = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
    end
    fr.popup:SetScale(scale)
    layout(bar, fr, size)
    fr.popup:ClearAllPoints()
    if anchor then
        local a = ANCHORS[bar.direction] or ANCHORS.UP
        fr.popup:SetPoint(a[1], anchor, a[2], a[3], a[4])
    else
        fr.popup:SetPoint("CENTER", UIParent, "CENTER", 0, 150)
    end
    fr.anchor = anchor
end

function F:AnchorFromMouse(id)
    if InCombatLockdown() then return end
    local bar = self:GetBar(id)
    if not bar then return end
    local focus
    if _G.GetMouseFoci then
        focus = _G.GetMouseFoci()[1]
    elseif _G.GetMouseFocus then
        focus = _G.GetMouseFocus()
    end
    if type(focus) == "table" then
        local ok, holds = pcall(holdsMacro, focus, bar.name)
        if ok and holds then self:ApplyAnchor(bar, focus) end
    end
end

-- Every action button in the UI (Blizzard's and bar addons'), found by
-- walking all frames once. Walking every frame is slow with a big UI, so the
-- list is kept and only rebuilt after a loading screen, when an addon loads,
-- on /qol flyouts scan, or (at most every RECOLLECT seconds) when a flyout
-- isn't found on it.
local RECOLLECT = 30
local candidates, collectedAt

local function isActionButton(f)
    return buttonSlot(f) ~= nil
end

local function collectButtons()
    candidates, collectedAt = {}, GetTime()
    if not _G.EnumerateFrames then return end
    local f = _G.EnumerateFrames()
    while f do
        if not (f.IsForbidden and f:IsForbidden()) then
            local ok, yes = pcall(isActionButton, f)
            if ok and yes then table.insert(candidates, f) end
        end
        f = _G.EnumerateFrames(f)
    end
end

function F:ForgetButtons()
    candidates = nil
end

-- Look through the visible action buttons for ones holding a flyout macro.
-- Read-only: nothing on the action bars is changed.
function F:ScanAnchors()
    if InCombatLockdown() then self.pending = true return end
    local byName, found = {}, {}
    for _, bar in ipairs(self.charDB.bars) do byName[bar.name] = bar end
    if next(byName) then
        local function check(f)
            if not f:IsVisible() then return end
            local slot = buttonSlot(f)
            if slot and GetActionInfo(slot) == "macro" then
                local bar = byName[GetActionText(slot) or ""]
                if bar and not found[bar.id] then found[bar.id] = f end
            end
        end
        local function scan()
            for _, f in ipairs(candidates) do pcall(check, f) end
        end
        if not candidates then collectButtons() end
        scan()
        -- A bar addon may have made new buttons since the list was built.
        local missing = false
        for _, bar in ipairs(self.charDB.bars) do
            if not found[bar.id] then missing = true end
        end
        if missing and GetTime() - collectedAt >= RECOLLECT then
            collectButtons()
            scan()
        end
    end
    for _, bar in ipairs(self.charDB.bars) do self:ApplyAnchor(bar, found[bar.id]) end
    self:Refresh()
end

-- Many action bar events come in bursts; scan once after they settle.
function F:RequestScan()
    if self.scanQueued then return end
    self.scanQueued = true
    C_Timer.After(0.25, function()
        F.scanQueued = false
        if InCombatLockdown() then F.pending = true else F:ScanAnchors() end
    end)
end

function F:IsPlaced(bar)
    local fr = self.frames[bar.id]
    return fr and fr.anchor ~= nil
end

-- Out of combat, a click on any other part of the UI closes open popups too.
-- (In combat only world clicks and Escape close them, through the secure closer.)
local clickWatcher = CreateFrame("Frame")
pcall(clickWatcher.RegisterEvent, clickWatcher, "GLOBAL_MOUSE_DOWN")
clickWatcher:SetScript("OnEvent", QoL:Guard("Flyout clicks", function()
    if InCombatLockdown() then return end
    local focus
    if _G.GetMouseFoci then
        focus = _G.GetMouseFoci()[1]
    elseif _G.GetMouseFocus then
        focus = _G.GetMouseFocus()
    end
    for id, fr in pairs(F.frames) do
        local popup = fr.popup
        if popup:IsShown() and not popup:IsMouseOver() and not (fr.anchor and fr.anchor:IsMouseOver()) then
            local bar = F:GetBar(id)
            local ok, onMacro = false, false
            if bar and type(focus) == "table" then ok, onMacro = pcall(holdsMacro, focus, bar.name) end
            -- a click on a button holding this macro is left to the macro's own toggle
            if not (ok and onMacro) then popup:Hide() end
        end
    end
end))
