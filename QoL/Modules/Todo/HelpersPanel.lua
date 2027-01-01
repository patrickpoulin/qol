-- The built-in Misc tab (id ref:helpers): on/off switches for small helpers such as the pet health warning.
local _, ns = ...
local QoL = ns.QoL
local T = ns.Todo

local SCROLLBAR_SPACE = 24

-- Layout grid. Every row lines up on the same few columns:
--   BOX_X    the left edge of the checkbox art (and of the section titles)
--   TEXT_X   where a checkbox's text starts; slider text starts here too
--   INDENT   how far a sub-setting moves right (one checkbox width, so a
--            sub-setting's box sits right under its parent's text)
local CHECK_SIZE = 24
local BOX_X = 4            -- UICheckButtonTemplate's art has ~4px of empty space on the left
local TEXT_X = CHECK_SIZE + 2
local INDENT = TEXT_X - BOX_X
local HEADER_HEIGHT = 22
local SECTION_GAP = 12     -- space above every section title but the first
local AFTER_HEADER = 2     -- space between a section title and its first row
local ROW_HEIGHT = 24
local LABEL_TOP = 7        -- puts one line of small text level with the checkbox
local ROW_GAP = 2
local SLIDER_HEIGHT = 34
local SLIDER_MAX_WIDTH = 300
local CHOICE_HEIGHT = 24
local CHOICE_BUTTON_WIDTH = 52

table.insert(T.referenceTabs, {
    id = "ref:helpers", name = "Misc", reference = true, panel = "helpers", tasks = {},
})

-- Each helper: label, tooltip, and get/set for its value. A helper with
-- kind = "slider" holds a number from min to max; kind = "choice" picks one
-- of its options ({ value, label } pairs) with a row of buttons; the rest
-- are checkboxes.
local function petOn() return ns.PetHealth.db.enabled end

local HELPERS = {
    { kind = "header", label = "Pet health" },
    {
        label = "Warn when your pet's health is low",
        tooltip = "Turns the whole low pet health warning on or off. "
            .. "Type /qol pet test to preview it.",
        get = function() return ns.PetHealth.db.enabled end,
        set = function(on) ns.PetHealth:SetOption("enabled", on) end,
    },
    {
        indent = true, enabledIf = petOn,
        label = "Glow on the pet portrait and health bar",
        tooltip = "A slow orange glow at the warning level, then a fast red pulse at the danger level.",
        get = function() return ns.PetHealth.db.glow end,
        set = function(on) ns.PetHealth:SetOption("glow", on) end,
    },
    {
        indent = true, enabledIf = petOn,
        label = "Big text at the danger level",
        tooltip = "Shows PET and its health above your character. "
            .. "Hunters also see Mend Pet when it's ready to cast.",
        get = function() return ns.PetHealth.db.text end,
        set = function(on) ns.PetHealth:SetOption("text", on) end,
    },
    {
        indent = true, enabledIf = petOn,
        label = "Red screen edges at the danger level",
        tooltip = "Pulses the edges of the screen red while your pet is at the danger level. "
            .. "It looks a lot like your own low health warning.",
        get = function() return ns.PetHealth.db.screen end,
        set = function(on) ns.PetHealth:SetOption("screen", on) end,
    },
    {
        indent = true, enabledIf = petOn,
        label = "Sound at the danger level",
        tooltip = "Plays the raid warning sound once when your pet drops to the danger level. "
            .. "Clients that hide unit health from addons can't play it.",
        get = function() return ns.PetHealth.db.sound end,
        set = function(on) ns.PetHealth:SetOption("sound", on) end,
    },
    {
        kind = "slider", indent = true, enabledIf = petOn,
        label = "Warning level",
        tooltip = "The orange glow starts when your pet's health drops to this %.",
        min = 10, max = 95, step = 5,
        format = function(v) return ("%d%%"):format(v) end,
        get = function() return ns.PetHealth.db.warn end,
        set = function(v) ns.PetHealth:SetWarn(v) end,
    },
    {
        kind = "slider", indent = true, enabledIf = petOn,
        label = "Danger level",
        tooltip = "The red pulse, text and sound start when your pet's health drops to this %.",
        min = 5, max = 90, step = 5,
        format = function(v) return ("%d%%"):format(v) end,
        get = function() return ns.PetHealth.db.danger end,
        set = function(v) ns.PetHealth:SetDanger(v) end,
    },

    { kind = "header", label = "Flights" },
    {
        label = "Show flight times and a countdown while flying",
        tooltip = "Hover a destination on the flight master's map to see how long it takes, and a "
            .. "small bar counts down to landing while you fly. About 970 routes' times come built in, others are added up from their stops; "
            .. "QoL also times each flight you take, and your own time wins. "
            .. "Type /qol flighttimes list to print the times QoL knows.",
        get = function() return ns.FlightTimes.db.enabled end,
        set = function(on) ns.FlightTimes:SetEnabled(on) end,
    },

    { kind = "header", label = "Window" },
    {
        kind = "slider",
        label = "Background opacity",
        tooltip = "How see-through the QoL window's background is. The text and border stay solid.",
        min = 0, max = 1, step = 0.05,
        format = function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end,
        get = function() return T.db.bgAlpha end,
        set = function(v) T:SetBackgroundAlpha(v) end,
    },

    { kind = "header", label = "Action bar" },
    {
        label = "Hide the gryphons beside the main action bar",
        tooltip = "Hides the two gryphon pictures on the left and right ends of the main action bar. "
            .. "Your buttons and keybinds are untouched, and it works in combat. "
            .. "Type /qol gryphons to switch it from chat.",
        get = function() return ns.ActionBar.db.hideGryphons end,
        set = function(on) ns.ActionBar:SetHideGryphons(on) end,
    },

    { kind = "header", label = "Cooking" },
    {
        label = "Show Cooking recipes you have some materials for",
        tooltip = "In the Cooking window, recipes you can't make yet but have some of the materials for "
            .. "get an amber tag like 2/3, and ones that only need vendor goods say buy. Spices, water, "
            .. "milk and other vendor goods aren't counted. Hover a tagged recipe to see what you have.",
        get = function() return ns.Cooking.db.enabled end,
        set = function(on) ns.Cooking:SetEnabled(on) end,
    },

    { kind = "header", label = "Trinkets" },
    {
        label = "Show a trinket window to use and swap trinkets",
        tooltip = "A small window with your two trinket slots. Click a slot to use that trinket. "
            .. "Hover a slot to see the trinkets in your bags, and click one to put it in that slot. "
            .. "In combat the swap waits until combat ends. Type /qol trinkets reset to move it back.",
        get = function() return ns.Trinkets.db.enabled end,
        set = function(on) ns.Trinkets:SetEnabled(on) end,
    },
    {
        indent = true, enabledIf = function() return ns.Trinkets.db.enabled end,
        label = "Lock the trinket window in place",
        tooltip = "Stops the window from being dragged and hides its background. "
            .. "The trinket buttons still work.",
        get = function() return ns.Trinkets.charDB.locked end,
        set = function(on) ns.Trinkets:SetLocked(on) end,
    },
    {
        kind = "choice", indent = true, enabledIf = function() return ns.Trinkets.db.enabled end,
        label = "Trinket menu flies out",
        tooltip = "Which way the trinkets in your bags fly out from a slot: "
            .. "a column for up and down, a row for left and right. "
            .. "Also /qol trinkets up, down, left or right.",
        options = { { "UP", "Up" }, { "DOWN", "Down" }, { "LEFT", "Left" }, { "RIGHT", "Right" } },
        get = function() return ns.Trinkets:Direction() end,
        set = function(dir) ns.Trinkets:SetDirection(dir) end,
    },
}

local function setTooltip(frame, helper)
    frame:SetScript("OnEnter", function(f)
        GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
        GameTooltip:SetText(helper.label, 1, 1, 1)
        GameTooltip:AddLine(helper.tooltip, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", GameTooltip_Hide)
end

-- A gold section title with a faint line under it.
local function createHeader(parent, helper)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(HEADER_HEIGHT)
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", BOX_X, 5)
    label:SetJustifyH("LEFT")
    label:SetText(helper.label)
    local line = row:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.25)
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", BOX_X, 1)
    line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 1)
    row.helper = helper
    row.Refresh = function() end
    return row
end

-- Dims a setting whose parent switch is off.
local function refreshEnabled(item, check)
    local helper = item.helper
    if not helper.enabledIf then return end
    local on = helper.enabledIf() and true or false
    item:SetAlpha(on and 1 or 0.45)
    if check and check.SetEnabled then check:SetEnabled(on) end
end

-- A plain horizontal slider: built by hand so it doesn't depend on
-- slider templates that differ between clients.
local function createSlider(parent, helper)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(SLIDER_HEIGHT)
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -4)
    label:SetJustifyH("LEFT")
    label:SetText(helper.label)
    local value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -4)

    local slider = CreateFrame("Slider", nil, row)
    slider:SetOrientation("HORIZONTAL")
    slider:SetHeight(16)
    slider:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
    slider:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    slider:SetMinMaxValues(helper.min, helper.max)
    slider:SetValueStep(helper.step)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    slider:EnableMouse(true)
    slider:EnableMouseWheel(true)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT", slider, "LEFT", 0, 0)
    track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
    track:SetHeight(4)
    track:SetColorTexture(0.4, 0.4, 0.45, 0.9)
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local thumb = slider:GetThumbTexture()
    if thumb then thumb:SetSize(32, 32) end

    slider:SetScript("OnValueChanged", function(s, v)
        v = math.floor(v / helper.step + 0.5) * helper.step
        value:SetText(helper.format(v))
        if not s.refreshing then helper.set(v) end
    end)
    slider:SetScript("OnMouseWheel", function(s, delta)
        s:SetValue(s:GetValue() + delta * helper.step)
    end)
    setTooltip(slider, helper)

    row.helper, row.slider, row.label = helper, slider, label
    row.Refresh = function()
        slider.refreshing = true
        slider:SetValue(helper.get())
        value:SetText(helper.format(helper.get()))
        slider.refreshing = false
        refreshEnabled(row)
    end
    return row
end

-- A label and a row of buttons, one per option; the chosen one stays lit.
local function createChoice(parent, helper)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(CHOICE_HEIGHT)
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", row, "LEFT", 0, 0)
    label:SetJustifyH("LEFT")
    label:SetText(helper.label)
    row.buttons = {}
    local prev
    for i, opt in ipairs(helper.options) do
        local b = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        b:SetSize(CHOICE_BUTTON_WIDTH, 20)
        b:SetText(opt[2])
        if prev then
            b:SetPoint("LEFT", prev, "RIGHT", 2, 0)
        else
            b:SetPoint("LEFT", label, "RIGHT", 8, 0)
        end
        b.value = opt[1]
        b:SetScript("OnClick", function() helper.set(opt[1]) end)
        setTooltip(b, helper)
        row.buttons[i], prev = b, b
    end
    row.helper, row.label = helper, label
    row.Refresh = function()
        local current = helper.get()
        local on = not helper.enabledIf or helper.enabledIf()
        for _, b in ipairs(row.buttons) do
            if b.value == current then b:LockHighlight() else b:UnlockHighlight() end
            b:SetEnabled(on and true or false)
        end
        refreshEnabled(row)
    end
    return row
end

local function createCheck(parent, helper)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(CHECK_SIZE, CHECK_SIZE)
    local label = check:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    -- Left-justified (a sized font string centers its text by default) and
    -- pinned to the top, so a label that wraps grows downward.
    label:SetPoint("TOPLEFT", check, "TOPRIGHT", TEXT_X - CHECK_SIZE, -LABEL_TOP)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    label:SetText(helper.label)
    check.label = label
    check:SetScript("OnClick", function(btn) helper.set(btn:GetChecked() and true or false) end)
    setTooltip(check, helper)
    check.helper = helper
    check.Refresh = function()
        check:SetChecked(helper.get())
        refreshEnabled(check, check)
    end
    return check
end

function T:CreateHelpersPanel(parent)
    local scroll = QoL.CreateScrollFrame(parent)
    scroll:SetPoint("TOPLEFT", self.tabStrip, "BOTTOMLEFT", 0, -6)
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -SCROLLBAR_SPACE, 4)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll:Hide()

    scroll.checks = {}
    for i, helper in ipairs(HELPERS) do
        local item
        if helper.kind == "header" then
            item = createHeader(child, helper)
        elseif helper.kind == "slider" then
            item = createSlider(child, helper)
        elseif helper.kind == "choice" then
            item = createChoice(child, helper)
        else
            item = createCheck(child, helper)
        end
        scroll.checks[i] = item
    end
    self.helpersPanel = scroll
end

function T:RefreshHelpers()
    local panel = self.helpersPanel
    if not panel then return end
    for _, item in ipairs(panel.checks) do
        item.Refresh()
    end
end

function T:ShowHelpers()
    self.helpersPanel:Show()
    self:RefreshHelpers()
    self:LayoutHelpers()
end

function T:LayoutHelpers()
    local panel = self.helpersPanel
    if not panel or not panel:IsShown() then return end
    local width = self:GetContentWidth() - SCROLLBAR_SPACE
    if width <= 0 then return end
    local child = panel:GetScrollChild()
    child:SetWidth(width)
    -- Stack the rows top to bottom. Done here rather than at creation so a
    -- checkbox label that wraps on a narrow window gets a taller row.
    local y = 0
    for i, item in ipairs(panel.checks) do
        local helper = item.helper
        local x = helper.indent and INDENT or 0
        item:ClearAllPoints()
        if helper.kind == "header" then
            if i > 1 then y = y + SECTION_GAP end
            item:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
            item:SetPoint("RIGHT", child, "RIGHT", 0, 0)
            y = y + HEADER_HEIGHT + AFTER_HEADER
        elseif helper.kind == "slider" then
            -- Sliders sit in the text column, so their label lines up with
            -- the checkbox labels at the same level.
            item:SetPoint("TOPLEFT", child, "TOPLEFT", x + TEXT_X, -y)
            item:SetWidth(math.max(1, math.min(SLIDER_MAX_WIDTH, width - x - TEXT_X - 8)))
            y = y + SLIDER_HEIGHT + ROW_GAP
        elseif helper.kind == "choice" then
            -- In the text column, like sliders.
            item:SetPoint("TOPLEFT", child, "TOPLEFT", x + TEXT_X, -y)
            item:SetPoint("RIGHT", child, "RIGHT", 0, 0)
            y = y + CHOICE_HEIGHT + ROW_GAP
        else
            item:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
            item.label:SetWidth(math.max(1, width - x - TEXT_X - 4))
            local textHeight = item.label:GetStringHeight() or 0
            y = y + math.max(ROW_HEIGHT, LABEL_TOP + textHeight + LABEL_TOP) + ROW_GAP
        end
    end
    child:SetHeight(y + 4)
end
