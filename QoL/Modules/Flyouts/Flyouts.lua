-- Flyouts: one action bar button opens a small popup bar of spells and items,
-- like the mage portal flyout.
--
-- Based on Flyout Bars by saestad (https://github.com/saestad/Forever-Flyout-Bars),
-- MIT License, Copyright (c) 2026 saestad. See LICENSE-FlyoutBars.txt in this folder.
-- This is a cut-down rewrite: spells and items dragged in from the spellbook and bags, no bars inside bars, no
-- popup keys and no import.
--
-- Flyouts belong to one character: they're saved per character, and each one
-- has a macro in that character's own macros, "/click QoLFlyoutToggle<id>".
-- That toggle is a secure button that shows or hides the popup from the
-- restricted environment, so opening, casting and closing all work in combat.
-- Frames, attributes and macros are only ever changed out of combat; changes
-- asked for in combat wait for PLAYER_REGEN_ENABLED. Blizzard's action bars are
-- only read (to find the button holding the macro). The one exception is the
-- one-time move from account-wide macros (0.35 and earlier), which puts the new
-- character macro back on the action slots the old one was on, out of combat.
local _, ns = ...
local QoL = ns.QoL

local F = QoL:RegisterModule("flyouts", {
    name = "Flyouts",
    description = "one action button opens a popup bar of spells and items",
    charDefaults = {
        bars = {},
        nextId = 1,
    },
    slashHelp = {
        "/qol flyouts - open the Flyouts tab",
        "/qol flyouts new <name> - create a flyout",
        "/qol flyouts list - list your flyouts",
        "/qol flyouts scan - find the action buttons holding your flyouts again",
    },
})
ns.Flyouts = F

F.MAX_ENTRIES = 24
F.MAX_NAME = 16 -- macro name limit
F.MAX_LINES = 6
F.QUESTION_ICON = 134400 -- INV_Misc_QuestionMark
F.TOGGLE_PREFIX = "QoLFlyoutToggle"

local BAR_DEFAULTS = {
    direction = "UP", -- UP, DOWN, LEFT, RIGHT
    lines = 1,        -- columns (up/down) or rows (left/right)
    closeOnUse = true,
}

---------------------------------------------------------------------------
-- Spell and item lookups across client versions
---------------------------------------------------------------------------

local C_Spell, C_Item = _G.C_Spell, _G.C_Item

function F.GetSpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return _G.GetSpellInfo and (_G.GetSpellInfo(id))
end

function F.GetSpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    return _G.GetSpellTexture and _G.GetSpellTexture(id)
end

function F.GetItemName(id)
    if C_Item and C_Item.GetItemNameByID then return C_Item.GetItemNameByID(id) end
    return QoL.GetItemName(id)
end

function F.GetItemIcon(id)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    local _, _, _, _, icon = QoL.GetItemInfoInstant(id)
    return icon
end

---------------------------------------------------------------------------
-- Messages
---------------------------------------------------------------------------

-- Shown on the Flyouts tab when it's open, otherwise printed in chat.
function F:Notify(msg, level)
    if self.ShowFeedback and self:ShowFeedback(msg, level or "error") then return end
    QoL:Print(msg)
end

function F:CheckCombat()
    if InCombatLockdown() then
        self:Notify("Flyouts can't be changed in combat.")
        return false
    end
    return true
end

function F:Refresh()
    if self.RefreshPanel then self:RefreshPanel() end
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------

function F:OnLoad()
    -- Up to 0.35 flyouts were shared by every character. The first character
    -- to log in after the update keeps them; the others start empty.
    local old = self.db.bars
    if type(old) == "table" and #old > 0 and #self.charDB.bars == 0 then
        self.charDB.bars = old
        self.charDB.nextId = math.max(self.charDB.nextId or 1, self.db.nextId or 1)
        self.claimed = #old
    end
    self.db.bars, self.db.nextId = nil, nil
    for _, bar in ipairs(self.charDB.bars) do
        for k, v in pairs(BAR_DEFAULTS) do
            if bar[k] == nil then bar[k] = v end
        end
        bar.entries = bar.entries or {}
        if bar.id >= self.charDB.nextId then self.charDB.nextId = bar.id + 1 end
    end
end

function F:GetBar(id)
    for _, bar in ipairs(self.charDB.bars) do
        if bar.id == id then return bar end
    end
end

function F.ToggleName(bar)
    return F.TOGGLE_PREFIX .. bar.id
end

---------------------------------------------------------------------------
-- Entries: { type = "spell", id = spellID } or { type = "item", id = itemID }
---------------------------------------------------------------------------

function F:EntryInfo(e)
    if e.type == "spell" then
        return F.GetSpellName(e.id) or ("Spell #" .. e.id), F.GetSpellIcon(e.id) or self.QUESTION_ICON
    end
    return F.GetItemName(e.id) or ("Item #" .. e.id), F.GetItemIcon(e.id) or self.QUESTION_ICON
end

function F:SetEntryTooltip(tt, e)
    if e.type == "spell" then
        tt:SetSpellByID(e.id)
    else
        tt:SetItemByID(e.id)
    end
end

-- The spell (from the spellbook) or item (from your bags) on the cursor, or
-- nil and why not.
function F:EntryFromCursor()
    local kind, a, b, c, d = GetCursorInfo()
    if kind == "spell" then
        local id = c or d
        if type(id) ~= "number" and type(a) == "number" and _G.GetSpellBookItemInfo then
            id = select(2, _G.GetSpellBookItemInfo(a, b)) -- older clients: slot and book only
        end
        if type(id) == "number" then return { type = "spell", id = id } end
    elseif kind == "item" then
        if type(a) == "number" then return { type = "item", id = a } end
    end
    if kind then return nil, "Flyouts hold spells and items. Drag them from your spellbook or bags." end
end

-- Open all your bags, so items can be dragged in.
function F:OpenBags()
    if _G.OpenAllBags then
        _G.OpenAllBags()
    elseif _G.ToggleAllBags then
        _G.ToggleAllBags()
    elseif _G.ToggleBackpack then
        _G.ToggleBackpack()
    else
        self:Notify("Couldn't open your bags. Press B.")
    end
end

-- Open the spellbook, out of combat (opening it from addon code in combat can
-- be blocked). Tries each way the different clients offer.
function F:OpenSpellbook()
    if not self:CheckCombat() then return end
    local util = _G.PlayerSpellsUtil
    if _G.ToggleSpellBook then
        local book = _G.BOOKTYPE_SPELL or "spell"
        local frame = _G.SpellBookFrame
        if not (frame and frame:IsShown()) then _G.ToggleSpellBook(book) end
    elseif util and util.OpenToSpellBookTab then
        util.OpenToSpellBookTab()
    elseif util and util.ToggleSpellBookFrame then
        util.ToggleSpellBookFrame()
    elseif _G.SpellbookMicroButton then
        _G.SpellbookMicroButton:Click()
    else
        self:Notify("Couldn't open the spellbook. Press its key (P by default).")
    end
end

local function sameEntry(a, b) return a.type == b.type and a.id == b.id end

function F:AddEntry(bar, entry, pos)
    if not self:CheckCombat() then return end
    if #bar.entries >= self.MAX_ENTRIES then
        return self:Notify(("A flyout holds at most %d buttons."):format(self.MAX_ENTRIES))
    end
    for _, e in ipairs(bar.entries) do
        if sameEntry(e, entry) then return self:Notify((self:EntryInfo(entry)) .. " is already in this flyout.") end
    end
    if not pos or pos > #bar.entries + 1 then pos = #bar.entries + 1 end
    table.insert(bar.entries, pos, { type = entry.type, id = entry.id })
    self:OnBarChanged(bar)
    return true
end

function F:RemoveEntry(bar, index)
    if not self:CheckCombat() or not bar.entries[index] then return end
    table.remove(bar.entries, index)
    self:OnBarChanged(bar)
end

function F:MoveEntry(bar, from, to)
    if not self:CheckCombat() or not bar.entries[from] then return end
    to = math.max(1, math.min(#bar.entries, to))
    if to == from then return end
    table.insert(bar.entries, to, table.remove(bar.entries, from))
    self:OnBarChanged(bar)
end

function F:SetOption(bar, key, value)
    if not self:CheckCombat() then return end
    if key == "lines" then value = math.max(1, math.min(self.MAX_LINES, value)) end
    bar[key] = value
    self:OnBarChanged(bar)
end

function F:OnBarChanged(bar)
    self:BuildBar(bar)
    self:SyncMacro(bar)
    self:Refresh()
end

---------------------------------------------------------------------------
-- Flyouts and their macros
---------------------------------------------------------------------------

-- The flyout id in a macro this module wrote, or nil.
local function macroBarId(index)
    local _, _, body = GetMacroInfo(index)
    return body and tonumber(body:match("/click " .. F.TOGGLE_PREFIX .. "(%d+)"))
end

local function maxAccountMacros() return _G.MAX_ACCOUNT_MACROS or 120 end
local function isCharacterMacro(index) return index > maxAccountMacros() end

-- This flyout's macro index, found by name, then by its /click line in this
-- character's macros (and in the account-wide ones, from before 0.36).
function F:FindMacro(bar)
    local idx = GetMacroIndexByName(bar.name)
    if idx and idx > 0 and macroBarId(idx) == bar.id then return idx end
    local numAccount, numChar = GetNumMacros()
    local first = maxAccountMacros() + 1
    for i = first, first + (numChar or 0) - 1 do
        if macroBarId(i) == bar.id then return i end
    end
    for i = 1, numAccount do
        if macroBarId(i) == bar.id then return i end
    end
end

local GetActionInfo = _G.GetActionInfo or (_G.C_ActionBar and _G.C_ActionBar.GetActionInfo)

-- Move a flyout's account-wide macro (0.35 and earlier) into this character's
-- macros, so other characters don't see it, and put it back on the same action
-- slots. Out of combat only. Returns the new index, or nil if it couldn't.
function F:MoveMacroToCharacter(bar, idx)
    if InCombatLockdown() then self.pending = true return end
    local _, numChar = GetNumMacros()
    if (numChar or 0) >= (_G.MAX_CHARACTER_MACROS or 18) then
        if not self.warnedFull then
            self.warnedFull = true
            self:Notify(("Your character macro slots are full, so the flyout \"%s\" still uses an account-wide macro. "
                .. "Free a character macro slot and /reload."):format(bar.name))
        end
        return
    end
    local slots = {}
    for slot = 1, 180 do
        local kind, id = GetActionInfo(slot)
        if kind == "macro" and id == idx then slots[#slots + 1] = slot end
    end
    DeleteMacro(idx)
    local newIdx = CreateMacro(bar.name, self.QUESTION_ICON, self:MacroBody(bar), true)
    if newIdx then
        ClearCursor()
        for _, slot in ipairs(slots) do
            PickupMacro(newIdx)
            PlaceAction(slot)
            ClearCursor()
        end
    end
    return newIdx
end

function F:MacroBody(bar)
    local body = "/click " .. self.ToggleName(bar)
    local e = bar.entries[1]
    local tip
    if e and e.type == "spell" then
        tip = F.GetSpellName(e.id)
    elseif e then
        tip = "item:" .. e.id
    end
    if tip then body = "#showtooltip " .. tip .. "\n" .. body end
    return body
end

-- Create or update the flyout's macro. Returns its index.
function F:SyncMacro(bar, create)
    if InCombatLockdown() then self.pending = true return end
    local body = self:MacroBody(bar)
    local idx = self:FindMacro(bar)
    if idx and not isCharacterMacro(idx) then
        idx = self:MoveMacroToCharacter(bar, idx) or idx
    end
    if idx then
        local name, _, current = GetMacroInfo(idx)
        if name ~= bar.name or strtrim(current or "") ~= body then
            idx = EditMacro(idx, bar.name, self.QUESTION_ICON, body) or idx
        end
        return idx
    end
    if not create then return end
    local other = GetMacroIndexByName(bar.name)
    if other and other > 0 then
        return self:Notify(("You already have a macro called \"%s\". Rename the flyout or that macro."):format(bar.name))
    end
    local _, numChar = GetNumMacros()
    if (numChar or 0) >= (_G.MAX_CHARACTER_MACROS or 18) then
        return self:Notify("This character's macro slots are full. Delete one of its macros and try again.")
    end
    return CreateMacro(bar.name, self.QUESTION_ICON, body, true)
end

function F:SyncAllMacros()
    if InCombatLockdown() then self.pending = true return end
    for _, bar in ipairs(self.charDB.bars) do self:SyncMacro(bar) end
end

function F:ValidateName(name, ignoreBar)
    name = strtrim(name or "")
    if name == "" then return nil, "Give the flyout a name." end
    if #name > self.MAX_NAME then return nil, ("Names can be at most %d letters (the macro name limit)."):format(self.MAX_NAME) end
    for _, b in ipairs(self.charDB.bars) do
        if b ~= ignoreBar and b.name:lower() == name:lower() then
            return nil, ("There's already a flyout called \"%s\"."):format(b.name)
        end
    end
    local idx = GetMacroIndexByName(name)
    if idx and idx > 0 and not (ignoreBar and macroBarId(idx) == ignoreBar.id) then
        return nil, ("You already have a macro called \"%s\". Pick another name."):format(name)
    end
    return name
end

function F:CreateBar(name)
    if not self:CheckCombat() then return end
    local valid, err = self:ValidateName(name)
    if not valid then return self:Notify(err) end
    local bar = { id = self.charDB.nextId, name = valid, entries = {} }
    for k, v in pairs(BAR_DEFAULTS) do bar[k] = v end
    self.charDB.nextId = self.charDB.nextId + 1
    table.insert(self.charDB.bars, bar)
    self:BuildBar(bar)
    self:SyncMacro(bar, true)
    self.selectedId = bar.id
    self:Refresh()
    return bar
end

function F:RenameBar(bar, newName)
    if not self:CheckCombat() then return end
    local name, err = self:ValidateName(newName, bar)
    if not name then return self:Notify(err) end
    if name == bar.name then return true end
    local idx = self:FindMacro(bar)
    bar.name = name
    if idx then EditMacro(idx, name, self.QUESTION_ICON, self:MacroBody(bar)) end
    self:RequestScan()
    self:Refresh()
    return true
end

function F:DeleteBar(bar)
    if not self:CheckCombat() then return end
    local idx = self:FindMacro(bar)
    if idx then DeleteMacro(idx) end
    for i, b in ipairs(self.charDB.bars) do
        if b == bar then table.remove(self.charDB.bars, i) break end
    end
    self:ReleaseBar(bar.id)
    if self.selectedId == bar.id then self.selectedId = nil end
    self:Refresh()
end

-- Put the flyout's macro on the cursor, to drop on an action bar.
function F:PickupMacro(bar)
    if not self:CheckCombat() then return end
    local idx = self:SyncMacro(bar, true)
    if idx and idx > 0 then PickupMacro(idx) end
end

function F:BarIcon(bar)
    local e = bar.entries[1]
    return e and select(2, self:EntryInfo(e)) or self.QUESTION_ICON
end

---------------------------------------------------------------------------
-- Lifecycle, events and slash commands
---------------------------------------------------------------------------

function F:OnEnable()
    self:BuildAll()
    local events = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "ACTIONBAR_SLOT_CHANGED",
        "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "EDIT_MODE_LAYOUTS_UPDATED", "ADDON_LOADED" }) do
        pcall(events.RegisterEvent, events, e) -- not every client has every event
    end
    events:SetScript("OnEvent", QoL:Guard("Flyouts", function(_, event)
        if event == "PLAYER_ENTERING_WORLD" or event == "ADDON_LOADED" then
            self:ForgetButtons() -- bar addons may have made new buttons
        end
        if event == "PLAYER_ENTERING_WORLD" then
            self:SyncAllMacros()
            if self.claimed then
                QoL:Print(("your %d flyout(s) now belong to this character. Your other characters start with none."):format(self.claimed))
                self.claimed = nil
            end
        elseif event == "PLAYER_REGEN_ENABLED" and self.pending then
            self.pending = false
            self:BuildAll()
            self:SyncAllMacros()
            self:Refresh()
        end
        self:RequestScan()
    end))
end

function F:OnSlash(args)
    local cmd, rest = args:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "" or cmd == "tab" then
        local todo = ns.Todo
        if todo and todo.frame then
            todo:SetShown(true)
            if todo.charDB.collapsed then todo:SetCollapsed(false) end
            todo:SetActiveTab("ref:flyouts")
        end
    elseif cmd == "new" then
        local bar = self:CreateBar(rest)
        if bar then QoL:Print(("created flyout \"%s\". Drag spells and items into it on the Flyouts tab."):format(bar.name)) end
    elseif cmd == "list" then
        if #self.charDB.bars == 0 then return QoL:Print("no flyouts yet.") end
        for _, bar in ipairs(self.charDB.bars) do
            QoL:Print(("%s - %d buttons, opens %s%s"):format(bar.name, #bar.entries, bar.direction:lower(),
                self:IsPlaced(bar) and "" or ", not on an action bar"))
        end
    elseif cmd == "scan" then
        self:ForgetButtons()
        self:ScanAnchors()
        QoL:Print("looked for your flyouts on the action bars again.")
    else
        QoL:Print("unknown command. Type /qol for help.")
    end
end
