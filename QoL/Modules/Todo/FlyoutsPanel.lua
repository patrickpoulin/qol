-- The built-in Flyouts tab: create flyouts, fill them with spells and items,
-- and drag their macro onto an action bar. The flyouts themselves live in the
-- Flyouts module (ns.Flyouts), which loads after this file, so it is only
-- looked up when the tab is used.
--
-- Nothing here is a secure frame, so the window can still be moved, hidden
-- and used in combat. Changes are refused in combat by the Flyouts module.
local _, ns = ...
local QoL = ns.QoL
local T = ns.Todo

local SCROLLBAR_SPACE = 24
local ROW_HEIGHT = 24
local SLOT, SLOT_GAP = 30, 4
local GAP = 8
local DIRECTIONS = { { "UP", "Up" }, { "DOWN", "Down" }, { "LEFT", "Left" }, { "RIGHT", "Right" } }

table.insert(T.referenceTabs, {
    id = "ref:flyouts", name = "Flyouts", reference = true, panel = "flyouts", tasks = {},
})

local function F() return ns.Flyouts end

local function selectedBar()
    local mod = F()
    return mod and mod.selectedId and mod:GetBar(mod.selectedId)
end

local function setTooltip(frame, title, text)
    frame:SetScript("OnEnter", function(f)
        GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", GameTooltip_Hide)
end

local function createButton(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    return b
end

local function createEditBox(parent, hintText, maxLetters)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetHeight(20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(maxLetters)
    local hint = box:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("LEFT", box, "LEFT", 2, 0)
    hint:SetText(hintText)
    local function update() hint:SetShown(box:GetText() == "" and not box:HasFocus()) end
    box:SetScript("OnTextChanged", update)
    box:SetScript("OnEditFocusGained", function() hint:Hide() end)
    box:SetScript("OnEditFocusLost", update)
    box:SetScript("OnEscapePressed", function(b) b:ClearFocus() end)
    return box
end

---------------------------------------------------------------------------
-- Dialogs
---------------------------------------------------------------------------

local function promptRename(bar)
    StaticPopup_Show("QOL_TODO_NAME_TAB", "Rename flyout:", nil, {
        initial = bar.name,
        onAccept = function(text) F():RenameBar(bar, text) end,
    })
end

local function confirmDelete(bar)
    StaticPopup_Show("QOL_TODO_CONFIRM",
        ("Delete the flyout \"%s\" and its macro?"):format(bar.name), nil, {
            onAccept = function() F():DeleteBar(bar) end,
        })
end

---------------------------------------------------------------------------
-- Flyout list
---------------------------------------------------------------------------

local function createListRow(self, parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.sel = row:CreateTexture(nil, "BACKGROUND")
    row.sel:SetAllPoints()
    row.sel:SetColorTexture(0.2, 0.45, 0.8, 0.35)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    -- The icon is the macro: drag it (or click it) onto an action bar.
    local icon = CreateFrame("Button", nil, row)
    icon:SetSize(ROW_HEIGHT - 2, ROW_HEIGHT - 2)
    icon:SetPoint("LEFT", row, "LEFT", 1, 0)
    icon:RegisterForDrag("LeftButton")
    icon.tex = icon:CreateTexture(nil, "ARTWORK")
    icon.tex:SetAllPoints()
    icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    icon:SetScript("OnDragStart", function() F():PickupMacro(row.bar) end)
    icon:SetScript("OnClick", function() F():PickupMacro(row.bar) end)
    setTooltip(icon, "Drag onto an action bar", "Click that action button to open the flyout.")
    row.icon = icon

    row.status = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.status:SetPoint("RIGHT", row, "RIGHT", -2, 0)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.status, "LEFT", -4, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row:SetScript("OnClick", function(r, mouse)
        if mouse == "RightButton" then
            QoL.ShowContextMenu(r, {
                { text = "Rename", func = function() promptRename(r.bar) end },
                { text = "Delete", func = function() confirmDelete(r.bar) end },
            })
        else
            F().selectedId = r.bar.id
            self:RefreshFlyouts()
        end
    end)
    return row
end

---------------------------------------------------------------------------
-- Grid of the selected flyout's buttons
---------------------------------------------------------------------------

local dragFrom

local function slotUnderMouse(panel)
    for _, s in ipairs(panel.slots) do
        if s:IsVisible() and s:IsMouseOver() then return s end
    end
end

local function dropOnSlot(slot)
    local mod, bar = F(), selectedBar()
    if not bar or not GetCursorInfo() then return end
    -- OnReceiveDrag and OnClick can both fire for the same release
    local now = GetTime()
    if mod.lastDrop == now then return end
    mod.lastDrop = now
    local entry, err = mod:EntryFromCursor()
    if entry then
        if mod:AddEntry(bar, entry, slot.index) then ClearCursor() end
    elseif err then
        mod:Notify(err)
    end
end

local function createSlot(self, parent, i)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(SLOT, SLOT)
    s.index = i
    s.bg = s:CreateTexture(nil, "BACKGROUND")
    s.bg:SetAllPoints()
    s.bg:SetColorTexture(1, 1, 1, 0.08)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetAllPoints()
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    s.plus = s:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
    s.plus:SetPoint("CENTER")
    s.plus:SetText("+")
    s:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    s:RegisterForDrag("LeftButton")

    s:SetScript("OnReceiveDrag", dropOnSlot)
    s:SetScript("OnDragStart", function(slot)
        local bar = selectedBar()
        if not bar or not bar.entries[slot.index] or InCombatLockdown() then return end
        dragFrom = slot.index
        slot.icon:SetAlpha(0.3)
    end)
    s:SetScript("OnDragStop", function(slot)
        slot.icon:SetAlpha(1)
        local from, bar = dragFrom, selectedBar()
        dragFrom = nil
        local target = slotUnderMouse(self.flyoutsPanel)
        if from and bar and target then F():MoveEntry(bar, from, target.index) end
    end)
    s:SetScript("OnClick", function(slot, mouse)
        if GetCursorInfo() then return dropOnSlot(slot) end
        local bar = selectedBar()
        if not bar or not bar.entries[slot.index] then return end
        if mouse == "RightButton" then
            F():RemoveEntry(bar, slot.index)
        elseif IsShiftKeyDown() then
            F():MoveEntry(bar, slot.index, 1)
        end
    end)
    s:SetScript("OnEnter", function(slot)
        local bar = selectedBar()
        local e = bar and bar.entries[slot.index]
        GameTooltip:SetOwner(slot, "ANCHOR_RIGHT")
        if e then
            F():SetEntryTooltip(GameTooltip, e)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Drag to move. Shift-click: make first. Right-click: remove.", 0.5, 0.5, 0.5, true)
        else
            GameTooltip:SetText("Empty", 1, 1, 1)
            GameTooltip:AddLine("Drop a spell, item or mount here.", nil, nil, nil, true)
        end
        GameTooltip:Show()
    end)
    s:SetScript("OnLeave", GameTooltip_Hide)
    return s
end

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------

function T:CreateFlyoutsPanel(parent)
    local scroll = QoL.CreateScrollFrame(parent)
    scroll:SetPoint("TOPLEFT", self.tabStrip, "BOTTOMLEFT", 0, -6)
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -SCROLLBAR_SPACE, 4)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll:Hide()
    self.flyoutsPanel = scroll
    local p = scroll

    -- New flyout
    p.newBox = createEditBox(child, "New flyout name", 16)
    p.create = createButton(child, "Create", 60)
    local function create()
        local mod = F()
        if mod and mod:CreateBar(p.newBox:GetText()) then
            p.newBox:SetText("")
            p.newBox:ClearFocus()
        end
    end
    p.newBox:SetScript("OnEnterPressed", create)
    p.create:SetScript("OnClick", create)

    p.empty = child:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.empty:SetJustifyH("LEFT")
    p.empty:SetText("No flyouts yet. Name one above, then drop spells and items into it.")
    p.rows = {}

    -- Selected flyout
    p.title = child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.title:SetJustifyH("LEFT")
    p.title:SetWordWrap(false)
    p.pickup = createButton(child, "Pick up", 70)
    p.pickup:SetScript("OnClick", function() local bar = selectedBar() if bar then F():PickupMacro(bar) end end)
    setTooltip(p.pickup, "Pick up", "Puts the flyout's macro on your cursor. Drop it on an action bar.")
    p.preview = createButton(child, "Show", 60)
    p.preview:SetScript("OnClick", function() local bar = selectedBar() if bar then F():Preview(bar) end end)
    setTooltip(p.preview, "Show", "Opens or closes the flyout, so you can see how it looks.")

    p.grid = CreateFrame("Frame", nil, child)
    p.slots = {}
    for i = 1, 24 do p.slots[i] = createSlot(self, p.grid, i) end
    p.hint = child:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.hint:SetJustifyH("LEFT")
    p.hint:SetText("Drop spells, items or mounts on the grid, or type one below. Shift-click a link to add it.")

    p.addBox = createEditBox(child, "Spell or item, press Enter", 255)
    p.addBox:SetScript("OnEnterPressed", function(box)
        local mod, bar = F(), selectedBar()
        if not bar then return end
        local entry, err = mod:EntryFromText(box:GetText())
        if not entry then return mod:Notify(err) end
        if mod:AddEntry(bar, entry) then box:SetText("") end
    end)

    p.dirLabel = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.dirLabel:SetText("Opens")
    p.dirs = {}
    for i, d in ipairs(DIRECTIONS) do
        local b = createButton(child, d[2], 46)
        b.dir = d[1]
        b:SetScript("OnClick", function() local bar = selectedBar() if bar then F():SetOption(bar, "direction", d[1]) end end)
        p.dirs[i] = b
    end

    p.linesLabel = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.minus = createButton(child, "-", 24)
    p.plusBtn = createButton(child, "+", 24)
    local function step(delta)
        local bar = selectedBar()
        if bar then F():SetOption(bar, "lines", (bar.lines or 1) + delta) end
    end
    p.minus:SetScript("OnClick", function() step(-1) end)
    p.plusBtn:SetScript("OnClick", function() step(1) end)

    p.close = CreateFrame("CheckButton", nil, child, "UICheckButtonTemplate")
    p.close:SetSize(24, 24)
    p.close.label = p.close:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.close.label:SetPoint("LEFT", p.close, "RIGHT", 2, 0)
    p.close.label:SetText("Close after using a button")
    p.close:SetScript("OnClick", function(btn)
        local bar = selectedBar()
        if bar then F():SetOption(bar, "closeOnUse", btn:GetChecked() and true or false) end
    end)

    p.feedback = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.feedback:SetJustifyH("LEFT")

    -- Shift-clicking a spell or item link while the add box has focus types it in.
    local function onInsertLink(link)
        if p.addBox:HasFocus() and type(link) == "string" then p.addBox:Insert(link) end
    end
    local util = _G.ChatFrameUtil
    if util and util.InsertLink then
        hooksecurefunc(util, "InsertLink", onInsertLink)
    elseif _G.ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", onInsertLink)
    end

    scroll:HookScript("OnHide", function() p.feedback:SetText("") end)
end

-- Messages from the Flyouts module show at the bottom of the tab while it's open.
local function hookFeedback(self)
    local mod = F()
    if not mod or mod.ShowFeedback then return end
    function mod.ShowFeedback(_, msg, level)
        local p = self.flyoutsPanel
        if not p or not p:IsVisible() then return false end
        if level == "error" then p.feedback:SetTextColor(1, 0.35, 0.35) else p.feedback:SetTextColor(0.4, 1, 0.4) end
        p.feedback:SetText(msg)
        self:LayoutFlyouts()
        return true
    end
    function mod.RefreshPanel()
        if self.flyoutsPanel and self.flyoutsPanel:IsShown() then self:RefreshFlyouts() end
    end
    mod.previewButton = self.flyoutsPanel.preview
end

function T:ShowFlyouts()
    hookFeedback(self)
    self.flyoutsPanel:Show()
    self:RefreshFlyouts()
end

function T:RefreshFlyouts()
    local p, mod = self.flyoutsPanel, F()
    if not p or not mod then return end
    local bars = mod.db.bars
    if not selectedBar() and bars[1] then mod.selectedId = bars[1].id end

    for i, bar in ipairs(bars) do
        local row = p.rows[i] or createListRow(self, p:GetScrollChild())
        p.rows[i] = row
        row.bar = bar
        row.icon.tex:SetTexture(mod:BarIcon(bar))
        row.name:SetText(bar.name)
        row.status:SetText(mod:IsPlaced(bar) and "" or "not on a bar")
        row.sel:SetShown(bar.id == mod.selectedId)
        row:Show()
    end
    for i = #bars + 1, #p.rows do p.rows[i]:Hide() end
    p.empty:SetShown(#bars == 0)

    local bar = selectedBar()
    local shown = bar ~= nil
    for _, w in ipairs({ p.title, p.pickup, p.preview, p.grid, p.hint, p.addBox, p.dirLabel,
        p.linesLabel, p.minus, p.plusBtn, p.close }) do
        w:SetShown(shown)
    end
    for _, b in ipairs(p.dirs) do b:SetShown(shown) end
    if bar then
        p.title:SetText(bar.name)
        for i, s in ipairs(p.slots) do
            local e = bar.entries[i]
            s.icon:SetTexture(e and select(2, mod:EntryInfo(e)) or nil)
            s.plus:SetShown(not e and i == #bar.entries + 1)
        end
        for _, b in ipairs(p.dirs) do
            if b.dir == bar.direction then b:LockHighlight() else b:UnlockHighlight() end
        end
        local horizontal = bar.direction == "LEFT" or bar.direction == "RIGHT"
        p.linesLabel:SetText(("%s: %d"):format(horizontal and "Rows" or "Columns", bar.lines or 1))
        p.close:SetChecked(bar.closeOnUse)
    end
    self:LayoutFlyouts()
end

function T:LayoutFlyouts()
    local p = self.flyoutsPanel
    if not p or not p:IsShown() then return end
    local width = self:GetContentWidth() - SCROLLBAR_SPACE
    if width <= 0 then return end
    local child = p:GetScrollChild()
    child:SetWidth(width)

    local y = 2
    p.newBox:ClearAllPoints()
    p.newBox:SetPoint("TOPLEFT", child, "TOPLEFT", 6, -y)
    p.newBox:SetWidth(math.max(40, width - 6 - 64 - 6))
    p.create:ClearAllPoints()
    p.create:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -y + 1)
    y = y + 24 + 4

    if p.empty:IsShown() then
        p.empty:ClearAllPoints()
        p.empty:SetPoint("TOPLEFT", child, "TOPLEFT", 2, -y)
        p.empty:SetWidth(width - 4)
        y = y + p.empty:GetStringHeight() + GAP
    end
    for _, row in ipairs(p.rows) do
        if row:IsShown() then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
            row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
            y = y + ROW_HEIGHT
        end
    end

    local bar = selectedBar()
    if bar then
        y = y + GAP
        p.preview:ClearAllPoints()
        p.preview:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -y)
        p.pickup:ClearAllPoints()
        p.pickup:SetPoint("RIGHT", p.preview, "LEFT", -4, 0)
        p.title:ClearAllPoints()
        p.title:SetPoint("LEFT", child, "TOPLEFT", 2, -y - 11)
        p.title:SetPoint("RIGHT", p.pickup, "LEFT", -4, 0)
        y = y + 22 + 6

        -- as many slots per row as fit, showing every button plus one empty slot
        local cols = math.max(1, math.floor((width + SLOT_GAP) / (SLOT + SLOT_GAP)))
        local count = math.min(#p.slots, #bar.entries + 1)
        for i, s in ipairs(p.slots) do
            s:ClearAllPoints()
            if i <= count then
                local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
                s:SetPoint("TOPLEFT", p.grid, "TOPLEFT", c * (SLOT + SLOT_GAP), -r * (SLOT + SLOT_GAP))
                s:Show()
            else
                s:Hide()
            end
        end
        local rows = math.ceil(count / cols)
        p.grid:ClearAllPoints()
        p.grid:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
        p.grid:SetSize(width, rows * (SLOT + SLOT_GAP))
        y = y + rows * (SLOT + SLOT_GAP)

        p.hint:ClearAllPoints()
        p.hint:SetPoint("TOPLEFT", child, "TOPLEFT", 2, -y)
        p.hint:SetWidth(width - 4)
        y = y + p.hint:GetStringHeight() + 6

        p.addBox:ClearAllPoints()
        p.addBox:SetPoint("TOPLEFT", child, "TOPLEFT", 6, -y)
        p.addBox:SetWidth(width - 8)
        y = y + 24 + GAP

        p.dirLabel:ClearAllPoints()
        p.dirLabel:SetPoint("TOPLEFT", child, "TOPLEFT", 2, -y - 5)
        local x = 46
        for _, b in ipairs(p.dirs) do
            if x + 46 > width then
                x = 46
                y = y + 24
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
            x = x + 48
        end
        y = y + 24 + 4

        p.linesLabel:ClearAllPoints()
        p.linesLabel:SetPoint("TOPLEFT", child, "TOPLEFT", 2, -y - 5)
        p.minus:ClearAllPoints()
        p.minus:SetPoint("TOPLEFT", child, "TOPLEFT", 90, -y)
        p.plusBtn:ClearAllPoints()
        p.plusBtn:SetPoint("LEFT", p.minus, "RIGHT", 2, 0)
        y = y + 24 + 2

        p.close:ClearAllPoints()
        p.close:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
        y = y + 24 + 4
    end

    p.feedback:ClearAllPoints()
    p.feedback:SetPoint("TOPLEFT", child, "TOPLEFT", 2, -y)
    p.feedback:SetWidth(width - 4)
    y = y + (p.feedback:GetText() and p.feedback:GetStringHeight() or 0) + 4
    child:SetHeight(y)
end
