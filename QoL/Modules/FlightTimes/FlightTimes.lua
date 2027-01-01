-- Flight times ("/qol flighttimes"): shows how long a flight takes on the
-- flight master's map when you hover a destination, and a small countdown bar
-- while you fly.
--
-- Works like InFlight and FlightMap. QoL ships about 970 routes' times
-- (Presets.lua, from InFlight's WoW Forever data, keyed by taxi node ID), and
-- also times every flight you take while it's on, from take-off to landing,
-- saved per faction, start and destination (routes can differ by faction even
-- between the same two towns). A time you've flown wins over the built-in one,
-- and the latest flight on a route replaces the old time. Both kinds are kept
-- without the Frequent Flier perk and sped up by it when shown, so getting the
-- perk doesn't leave your own times too long. A route with neither is added up
-- from the stretches between its stops (EstimateTime); if some stretch isn't
-- known either, it says so. A /reload mid-flight keeps the timer going; a
-- flight cut short by logging out isn't saved.
local _, ns = ...
local QoL = ns.QoL

local GetTime = _G.GetTime

local START_TIMEOUT = 10 -- seconds to wait for take-off after picking a destination
local MIN_FLIGHT = 5      -- shorter "flights" aren't saved
local MAX_RESUME = 3600   -- a saved flight older than this isn't resumed after a reload
local POLL = 0.1
local BAR_WIDTH, BAR_HEIGHT = 220, 18

local M = QoL:RegisterModule("flighttimes", {
    name = "Flight times",
    description = "learn how long flights take, show it on the flight map, and count down while flying",
    defaults = {
        enabled = true,
        -- [faction][from][to] = seconds without the Frequent Flier perk, or
        -- (times saved before 0.35.0) plain seconds as flown
        times = {},
    },
    charDefaults = {
        point = nil,  -- { left, top } of the countdown bar
        flight = nil, -- the flight in progress, so a /reload can pick it up
    },
    slashHelp = {
        "/qol flighttimes - turn flight times on or off (or on / off)",
        "/qol flighttimes list - print every flight time QoL knows",
        "/qol flighttimes test | reset - preview the countdown bar, or move it back",
        "/qol flighttimes clear - forget the flight times you timed (built-in times stay)",
        "/qol flighttimes debug - print what QoL sees, to help fix a missing time",
    },
})
ns.FlightTimes = M

M.nodeNames = {} -- [taxi node index] = name, while the flight map is open
M.nodeIDs = {}   -- [taxi node index] = taxi node ID, for the built-in times
local tooltipHasLine = false -- the flight time is already on the tooltip that's showing

-- Helpers -----------------------------------------------------------------

local function faction()
    return (_G.UnitFactionGroup and _G.UnitFactionGroup("player")) or "Neutral"
end

local function onTaxi()
    return _G.UnitOnTaxi and _G.UnitOnTaxi("player") and true or false
end

-- "Crossroads, The Barrens" -> "Crossroads"
local function shortName(name)
    return name and (name:match("^([^,]+)") or name) or "?"
end

function M.FormatTime(seconds)
    seconds = math.max(0, math.floor(seconds + 0.5))
    if seconds >= 3600 then
        return ("%d:%02d:%02d"):format(math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
    end
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- WoW Forever's Frequent Flier legacy perk (node 110300 of the Adventure
-- tree) makes flights 20% faster. Saved times are without it; this turns them
-- into the time you'll actually fly.
local function speedFactor()
    local legacy = _G.Constants and _G.Constants.LegacyConsts
    local traits = _G.C_Traits
    if not (legacy and legacy.LEGACY_TREE_ADVENTURE_ID and traits and traits.GetConfigIDByTreeID) then
        return 1
    end
    local ok, factor = pcall(function()
        local configID = traits.GetConfigIDByTreeID(legacy.LEGACY_TREE_ADVENTURE_ID)
        local node = configID and traits.GetNodeInfo(configID, 110300)
        return (node and node.activeRank and node.activeRank > 0) and 1 / 1.2 or 1
    end)
    return ok and factor or 1
end

function M:GetPresetTime(fromID, toID, fac)
    local presets = ns.FlightTimePresets
    local byFrom = fromID and toID and presets and presets[fac or faction()]
    local t = byFrom and byFrom[fromID] and byFrom[fromID][toID]
    return t and t * speedFactor()
end

-- A saved time as you'll fly it now. Times saved before 0.35.0 are plain
-- numbers, already as flown; newer ones are { base = seconds without the perk }.
local function learnedSeconds(entry)
    if type(entry) == "table" then return entry.base and entry.base * speedFactor() end
    return entry
end

-- Seconds a flight takes: your own time on the route if you've flown it,
-- otherwise the built-in one (from the node IDs), otherwise nil.
function M:GetTime(fromName, toName, fac, fromID, toID)
    local byFaction = self.db.times[fac or faction()]
    local byFrom = byFaction and byFaction[fromName]
    local learned = byFrom and learnedSeconds(byFrom[toName])
    if learned then return learned end
    return self:GetPresetTime(fromID, toID, fac)
end

-- `seconds` as flown; saved without the perk's speed-up.
function M:SaveTime(fromName, toName, fac, seconds)
    local times = self.db.times
    times[fac] = times[fac] or {}
    times[fac][fromName] = times[fac][fromName] or {}
    times[fac][fromName][toName] = { base = math.floor(seconds / speedFactor() + 0.5) }
end

-- Flight map ----------------------------------------------------------------

-- Remember every node's name while the map is open: by the time a flight
-- starts the map has closed and the names may be gone.
function M:ReadTaxiNodes()
    wipe(self.nodeNames)
    wipe(self.nodeIDs)
    self.currentNode, self.currentNodeID = nil, nil
    local count = _G.NumTaxiNodes and _G.NumTaxiNodes() or 0
    for i = 1, count do
        local name = _G.TaxiNodeName(i)
        self.nodeNames[i] = name
        if _G.TaxiNodeGetType and _G.TaxiNodeGetType(i) == "CURRENT" then
            self.currentNode = name
        end
    end
    -- Node IDs (what the built-in times are keyed by) come from C_TaxiMap.
    local taxiMap = _G.C_TaxiMap
    local flightMap = _G.FlightMapFrame
    local mapID = (flightMap and flightMap.GetMapID and flightMap:GetMapID())
        or (_G.GetTaxiMapID and _G.GetTaxiMapID())
    local current = _G.Enum and _G.Enum.FlightPathState and _G.Enum.FlightPathState.Current
    if taxiMap and taxiMap.GetAllTaxiNodes and mapID then
        for _, node in ipairs(taxiMap.GetAllTaxiNodes(mapID) or {}) do
            if node.slotIndex and node.nodeID then
                self.nodeIDs[node.slotIndex] = node.nodeID
                if (current and node.state == current) or node.name == self.currentNode then
                    self.currentNodeID = node.nodeID
                end
            end
        end
    end
end

-- A route with no time of its own, worked out from the legs it flies. The
-- flight map knows which flight points a route stops at (GetNumRoutes and
-- TaxiGetNodeSlot); this finds the quickest way to add up known times from the
-- start to the destination through those stops, so a leg can also be a known
-- stretch over several stops. Only while the flight map is open. Returns nil
-- if some stretch has no time.
function M:EstimateTime(index)
    local numHops = _G.GetNumRoutes and _G.GetNumRoutes(index)
    if not (numHops and numHops >= 2 and _G.TaxiGetNodeSlot) then return end
    local slots = { index } -- slots[1] is a stand-in for the start
    for hop = 2, numHops do
        slots[hop] = _G.TaxiGetNodeSlot(index, hop, true)
        if not slots[hop] then return end
    end
    slots[numHops + 1] = index
    local names, ids = { self.currentNode }, { self.currentNodeID }
    for i = 2, numHops + 1 do
        names[i] = self.nodeNames[slots[i]] or (_G.TaxiNodeName and _G.TaxiNodeName(slots[i]))
        ids[i] = self.nodeIDs[slots[i]]
    end
    local best = { [1] = 0 }
    for j = 2, numHops + 1 do
        for i = 1, j - 1 do
            -- the whole route isn't known (that's why we're here), so skip it
            if best[i] and not (i == 1 and j == numHops + 1) then
                local t = self:GetTime(names[i], names[j], nil, ids[i], ids[j])
                if t and (not best[j] or best[i] + t < best[j]) then best[j] = best[i] + t end
            end
        end
    end
    return best[numHops + 1]
end

-- Adds the flight time to the tooltip of taxi node `index`, once per tooltip.
function M:AddTooltipLine(index)
    if not (self.db.enabled and index) then return end
    if tooltipHasLine then return end
    if _G.TaxiNodeGetType and _G.TaxiNodeGetType(index) ~= "REACHABLE" then return end
    local from = self.currentNode
    local to = self.nodeNames[index] or (_G.TaxiNodeName and _G.TaxiNodeName(index))
    if not (from and to) then return end
    tooltipHasLine = true
    local t = self:GetTime(from, to, nil, self.currentNodeID, self.nodeIDs[index])
    local estimate = not t and self:EstimateTime(index)
    if t then
        GameTooltip:AddLine("Flight time: " .. M.FormatTime(t), 0.6, 0.9, 1)
    elseif estimate then
        GameTooltip:AddLine("Flight time: about " .. M.FormatTime(estimate), 0.6, 0.9, 1)
    else
        GameTooltip:AddLine("Flight time: not timed yet", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

local function onTaxiButtonEnter(button)
    if GameTooltip:GetOwner() ~= button then return end
    M:AddTooltipLine(button:GetID())
end

-- Classic flight map: TaxiButton1..N, made the first time they're needed.
function M:HookTaxiButtons()
    for i = 1, _G.NUM_TAXI_BUTTONS or 64 do
        local b = _G["TaxiButton" .. i]
        if b and not b.qolFlightTimes then
            b.qolFlightTimes = true
            b:HookScript("OnEnter", QoL:Guard("Flight time tooltip", onTaxiButtonEnter))
        end
    end
end

-- Newer clients' flight map (Blizzard_FlightMap) uses map pins instead.
function M:HookFlightMapPins()
    local mixin = _G.FlightMap_FlightPointPinMixin
    if self.pinsHooked or not mixin or not mixin.OnMouseEnter then return end
    self.pinsHooked = true
    hooksecurefunc(mixin, "OnMouseEnter", QoL:Guard("Flight time tooltip", function(pin)
        local data = pin.taxiNodeData
        if data and data.slotIndex then M:AddTooltipLine(data.slotIndex) end
    end))
end

-- Timing ------------------------------------------------------------------

-- Picked a destination: wait for the take-off.
function M:OnTakeTaxiNode(index)
    if not self.db.enabled then return end -- off: no timing, no bar
    local to = self.nodeNames[index] or (_G.TaxiNodeName and _G.TaxiNodeName(index))
    if not (self.currentNode and to) then return end
    self.pending = {
        from = self.currentNode, to = to, faction = faction(), at = GetTime(),
        fromID = self.currentNodeID, toID = self.nodeIDs[index],
    }
    if not self:GetTime(self.currentNode, to, nil, self.currentNodeID, self.nodeIDs[index]) then
        self.pending.guess = self:EstimateTime(index) -- the map closes on take-off
    end
    self.driver:Show()
end

function M:StartFlight(info, startedAt)
    local now = time()
    startedAt = startedAt or now
    self.flight = {
        from = info.from, to = info.to, faction = info.faction,
        startedAt = startedAt,
        clock = GetTime() - (now - startedAt),
    }
    self.charDB.flight = {
        from = info.from, to = info.to, faction = info.faction, startedAt = startedAt,
        fromID = info.fromID, toID = info.toID, guess = info.guess,
    }
    self.flight.estimate = self:GetTime(info.from, info.to, info.faction, info.fromID, info.toID)
    if not self.flight.estimate and info.guess then
        self.flight.estimate, self.flight.guessed = info.guess, true
    end
    self:UpdateBar()
end

function M:EndFlight()
    local f = self.flight
    self.flight = nil
    self.charDB.flight = nil
    if f and not f.test then
        local took = GetTime() - f.clock
        if took >= MIN_FLIGHT and self.db.enabled then -- turned off mid-flight: not saved
            local old = f.estimate
            self:SaveTime(f.from, f.to, f.faction, took)
            if not old or f.guessed then
                QoL:Print(("flight from %s to %s took %s. Saved for next time."):format(
                    shortName(f.from), shortName(f.to), M.FormatTime(took)))
            end
        end
    end
    self:UpdateBar()
end

function M:Poll()
    if self.pending and not self.flight then
        if onTaxi() then
            local p = self.pending
            self.pending = nil
            self:StartFlight(p)
        elseif GetTime() - self.pending.at > START_TIMEOUT then
            self.pending = nil
        end
    elseif self.flight then
        if self.flight.test then
            if GetTime() - self.flight.clock >= self.flight.estimate then self:EndFlight() end
        elseif not onTaxi() then
            self:EndFlight()
        end
    end
    if self.flight then self:UpdateBar() end
    if not (self.pending or self.flight) then self.driver:Hide() end
end

-- After a /reload in the air, pick the saved flight back up.
function M:ResumeFlight()
    local saved = self.charDB.flight
    if not saved then return end
    if onTaxi() and saved.startedAt and time() - saved.startedAt < MAX_RESUME then
        self:StartFlight(saved, saved.startedAt)
        self.driver:Show()
    else
        self.charDB.flight = nil
    end
end

-- Countdown bar -----------------------------------------------------------

local BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

function M:SavePosition()
    local f = self.bar
    local left, top = f:GetLeft(), f:GetTop()
    if not left or not top then return end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    self.charDB.point = { left, top }
end

function M:RestorePosition()
    local f, p = self.bar, self.charDB.point
    f:ClearAllPoints()
    if p and p[1] and p[2] then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1], p[2])
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
end

function M:CreateBar()
    local f = CreateFrame("Frame", "QoLFlightTimerBar", UIParent, "BackdropTemplate")
    f:SetSize(BAR_WIDTH + 10, BAR_HEIGHT + 10)
    f:SetFrameStrata("MEDIUM")
    if f.SetBackdrop then
        f:SetBackdrop(BACKDROP)
        f:SetBackdropColor(0.05, 0.05, 0.08, 0.8)
        f:SetBackdropBorderColor(0.5, 0.5, 0.55, 1)
    end
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(frame) frame:StartMoving() end)
    f:SetScript("OnDragStop", function(frame)
        frame:StopMovingOrSizing()
        M:SavePosition()
    end)
    f:SetScript("OnEnter", function(frame)
        local fl = M.flight
        if not fl then return end
        GameTooltip:SetOwner(frame, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Flight", 1, 1, 1)
        GameTooltip:AddLine(fl.from .. " to " .. fl.to, 1, 0.82, 0, true)
        if fl.guessed then
            GameTooltip:AddLine("About " .. M.FormatTime(fl.estimate) .. ", added up from the legs QoL knows. "
                .. "QoL is timing it for next time.", 0.8, 0.8, 0.8, true)
        elseif fl.estimate then
            GameTooltip:AddLine("Usually takes " .. M.FormatTime(fl.estimate) .. ".", 0.8, 0.8, 0.8, true)
        else
            GameTooltip:AddLine("First time on this route: QoL is timing it for next time.", 0.8, 0.8, 0.8, true)
        end
        GameTooltip:AddLine("Drag to move. /qol flighttimes reset puts it back.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", GameTooltip_Hide)

    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", 5, -5)
    bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -5, 5)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(0.25, 0.6, 1)
    bar:SetMinMaxValues(0, 1)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.5)

    local name = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetPoint("LEFT", bar, "LEFT", 4, 0)
    name:SetPoint("RIGHT", bar, "RIGHT", -44, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    local timeText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    timeText:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    timeText:SetJustifyH("RIGHT")

    f.status, f.name, f.time = bar, name, timeText
    f:Hide()
    self.bar = f
    self:RestorePosition()
end

function M:UpdateBar()
    local f = self.bar
    if not f then return end
    local fl = self.flight
    if not (fl and self.db.enabled) then
        f:Hide()
        return
    end
    local elapsed = GetTime() - fl.clock
    f.name:SetText(shortName(fl.to))
    if fl.estimate and fl.estimate > 0 then
        local left = fl.estimate - elapsed
        f.status:SetStatusBarColor(0.25, 0.6, 1)
        f.status:SetValue(math.max(0, math.min(1, left / fl.estimate)))
        if left >= 0 then
            f.time:SetText(M.FormatTime(left))
        else
            f.time:SetText("+" .. M.FormatTime(-left)) -- running late
        end
    else
        -- Unknown route: count up, so the bar still shows something.
        f.status:SetStatusBarColor(0.6, 0.6, 0.6)
        f.status:SetValue(1)
        f.time:SetText(M.FormatTime(elapsed))
    end
    f:Show()
end

-- Setup and commands --------------------------------------------------------

function M:OnEnable()
    self.driver = CreateFrame("Frame")
    self.driver:Hide()
    local elapsed = 0
    self.driver:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < POLL then return end
        elapsed = 0
        M:Poll()
    end)
    QoL:GuardScripts("Flight timer", self.driver, "OnUpdate")

    self:CreateBar()

    local function reset() tooltipHasLine = false end
    for _, script in ipairs({ "OnTooltipCleared", "OnHide" }) do
        if GameTooltip:HasScript(script) then GameTooltip:HookScript(script, reset) end
    end

    if _G.TakeTaxiNode then
        hooksecurefunc("TakeTaxiNode", QoL:Guard("Flight timer", function(index) M:OnTakeTaxiNode(index) end))
    end

    local events = CreateFrame("Frame")
    events:RegisterEvent("TAXIMAP_OPENED")
    events:RegisterEvent("ADDON_LOADED")
    events:SetScript("OnEvent", QoL:Guard("Flight times", function(_, event, arg1)
        if event == "TAXIMAP_OPENED" then
            M:ReadTaxiNodes()
            M:HookTaxiButtons()
            M:HookFlightMapPins()
            -- The classic map makes its buttons as it draws; catch new ones.
            if C_Timer then C_Timer.After(0, function() M:HookTaxiButtons() end) end
        elseif event == "ADDON_LOADED" and arg1 == "Blizzard_FlightMap" then
            M:HookFlightMapPins()
        end
    end))
    self:HookTaxiButtons()
    self:HookFlightMapPins()

    self:ResumeFlight()
end

local function refreshMisc()
    if ns.Todo and ns.Todo.RefreshHelpers then ns.Todo:RefreshHelpers() end
end

function M:SetEnabled(on)
    self.db.enabled = on and true or false
    self:UpdateBar()
    refreshMisc()
end

function M:Test()
    if self.flight and not self.flight.test then
        QoL:Print("you're already flying; the bar is showing your real flight.")
        return
    end
    self.flight = {
        from = "Somewhere, Test", to = "Test Flight, Preview", faction = faction(),
        clock = GetTime(), estimate = 15, test = true,
    }
    self.driver:Show()
    self:UpdateBar()
    if not self.db.enabled then
        QoL:Print("flight times are off. Turn them on to see the bar.")
    end
end

function M:PrintList()
    local count = 0
    for fac, byFrom in pairs(self.db.times) do
        for from, byTo in pairs(byFrom) do
            for to, entry in pairs(byTo) do
                local t = learnedSeconds(entry)
                if t then
                    if count == 0 then QoL:Print("known flight times:") end
                    count = count + 1
                    print(("  %s to %s: |cffffffff%s|r (%s)"):format(shortName(from), shortName(to), M.FormatTime(t), fac))
                end
            end
        end
    end
    local presets = 0
    for _, byFrom in pairs(ns.FlightTimePresets or {}) do
        for _, byTo in pairs(byFrom) do
            for _ in pairs(byTo) do presets = presets + 1 end
        end
    end
    if count == 0 then
        QoL:Print(("no flights timed by you yet. %d built-in route times are used until you fly a route."):format(presets))
    else
        print(("  plus %d built-in route times for routes you haven't flown."):format(presets))
    end
end

function M:OnSlash(args)
    local cmd = (args or ""):lower()
    if cmd == "" or cmd == "on" or cmd == "off" then
        if cmd == "" then
            self:SetEnabled(not self.db.enabled)
        else
            self:SetEnabled(cmd == "on")
        end
        QoL:Print("flight times are " .. (self.db.enabled and "on" or "off") .. ".")
    elseif cmd == "list" then
        self:PrintList()
    elseif cmd == "test" then
        self:Test()
    elseif cmd == "reset" then
        self.charDB.point = nil
        if self.bar then self:RestorePosition() end
        QoL:Print("flight timer moved back to the top of the screen.")
    elseif cmd == "clear" then
        wipe(self.db.times)
        QoL:Print("forgot every flight time you timed. The built-in times stay.")
    elseif cmd == "debug" then
        local p = function(...) print("  " .. string.format(...)) end
        QoL:Print("flight times debug")
        p("enabled: %s, on taxi: %s, faction: %s", tostring(self.db.enabled), tostring(onTaxi()), faction())
        p("TakeTaxiNode: %s, TaxiButton1: %s, FlightMap pins: %s", tostring(_G.TakeTaxiNode ~= nil),
            tostring(_G.TaxiButton1 ~= nil), tostring(self.pinsHooked == true))
        p("current node: %s (ID %s), speed factor: %.2f", tostring(self.currentNode),
            tostring(self.currentNodeID), speedFactor())
        local ids, known = 0, 0
        for _ in pairs(self.nodeIDs) do ids = ids + 1 end
        local presets = ns.FlightTimePresets and ns.FlightTimePresets[faction()]
        local fromHere = presets and self.currentNodeID and presets[self.currentNodeID]
        for _ in pairs(fromHere or {}) do known = known + 1 end
        p("flight points read: %d names, %d IDs; built-in routes from here: %d",
            #self.nodeNames, ids, known)
        if self.flight then
            p("flying %s to %s, %.0fs in, estimate %s", self.flight.from, self.flight.to,
                GetTime() - self.flight.clock, tostring(self.flight.estimate))
        end
    else
        QoL:Print("unknown command. Type /qol for help.")
    end
end
