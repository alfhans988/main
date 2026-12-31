-- 01 — Library Initialization
-- +1 Spider Arm Evolution · Orion Classic Mobile
-- Keep this as a separate client interface. Game-owned actions are configured in 04.
-- Retire only this interface before Classic Mobile replaces its ScreenGui.
if type(shared) == "table" and type(shared.SpiderArmClassicShutdown) == "function" then
    shared.SpiderArmClassicShutdown()
end
local loadedLibrary, OrionLib = pcall(function()
    return loadstring(game:HttpGet("https://raw.githubusercontent.com/alfhans988/Orion/classic-mobile/source"))()
end)
if not loadedLibrary or type(OrionLib) ~= "table" or type(OrionLib.IsRunning) ~= "function" then
    warn("Spider Arm could not load Orion Classic Mobile. " .. tostring(OrionLib))
    return
end
if not OrionLib:IsRunning() then return end

-- 02 — Roblox Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

-- 03 — Player References
local Player = Players.LocalPlayer
local PlayerGui = Player:FindFirstChildOfClass("PlayerGui")
-- Orion creates this temporary loading card before returning the library.
local screen = PlayerGui and PlayerGui:FindFirstChild("Orion")
local loadingCard = screen and screen:FindFirstChild("IconLoading", true)
local noticeStack = loadingCard and loadingCard.Parent

-- 04 — Configuration and Existing Callbacks
local VERSION = "1.1.0" -- Interface revision
local WORLD_COUNT, LANES_PER_WORLD = 5, 21
local EMPTY = "—"
local SUFFIXES = {"", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc", "Ud", "Dd", "Td", "Qad", "Qid", "Sxd", "Spd", "Ocd", "Nod", "Vg"}

-- Integration points for the controller in your own experience.
-- Supply functions here. A missing action stays off. Return false and an optional
-- message to reject a change. Keep setters synchronous and release work on disable.
-- Rates are settings. The interface does not send requests on each frame.
-- Replaces the whole "local Callbacks = { ... }" table in section 04
local Callbacks = (function()
    local env = getgenv()
    local Storage = cloneref(game:GetService("ReplicatedStorage"))

    local function remote(name)
        local node = Storage:FindFirstChild("Remotes")
        node = node and node:FindFirstChild("Events")
        return node and node:FindFirstChild(name)
    end

    -- Battle
    local healRun = 0

    local function installHook(battleHit)
        if env.hooked_battlehit == battleHit then return end
        local old
        old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            if self == battleHit and env.block_battlehit
                and string.lower(getnamecallmethod() or "") == "fireserver" then
                if not env.battlehit_only_20 or (select("#", ...) == 1 and (...) == 20) then
                    return
                end
            end
            return old(self, ...)
        end))
        env.hooked_battlehit = battleHit
    end

    local function battle(mode, enabled, needsHeal)
        healRun = healRun + 1
        env.block_battlehit = false
        if not enabled then return true end

        if mode == "Damage" then
            local battleHit = remote("BattleHit")
            if not battleHit then return false, "BattleHit not found." end
            installHook(battleHit)
            env.block_battlehit = true
            return true
        end

        local battleHeal = remote("BattleHeal")
        if not battleHeal then return false, "BattleHeal not found." end
        local run = healRun
        task.spawn(function()
            while run == healRun do
                if needsHeal() then battleHeal:FireServer(1) end
                task.wait(0.25)
            end
        end)
        return true
    end

    -- Infinite Spider Arm tier (client side)
    local restoreTier

    local function armTier(enabled)
        if restoreTier then
            pcall(restoreTier)
            restoreTier = nil
        end
        if not enabled then return true end

        local char = workspace:FindFirstChild(Player.Name) or Player.Character
        if not char then return false, "Character not loaded." end

        local attr = char:GetAttribute("SpiderArmTier")
        if attr ~= nil then
            char:SetAttribute("SpiderArmTier", type(attr) == "number" and math.huge or "inf")
            restoreTier = function() char:SetAttribute("SpiderArmTier", attr) end
            return true
        end

        local tier = char:FindFirstChild("SpiderArmTier")
        if not (tier and tier:IsA("ValueBase")) then return false, "SpiderArmTier not found." end
        local original = tier.Value
        tier.Value = tier:IsA("StringValue") and "inf" or math.huge
        restoreTier = function() tier.Value = original end
        return true
    end

    -- Timed loops
    local clicking, cps, clicksOwed, clickRemote = false, 10, 0, nil
    local winning, wps, winsOwed, winWorld, winLane = false, 1, 0, nil, nil

    local function findWinPart(world, lane)
        local node = workspace:FindFirstChild("Worlds")
        for _, name in ipairs({"World" .. world, "Map", "Win", "Lane" .. lane, "WinPart"}) do
            node = node and node:FindFirstChild(name)
        end
        return node
    end

    local function getWin(world, lane)
        local part = findWinPart(world, lane)
        local char = Player.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not part or not root then return false, "WinPart or character not loaded." end
        task.spawn(function()
            firetouchinterest(root, part, 0)
            task.wait(0.1)
            firetouchinterest(root, part, 1)
        end)
        return true
    end

    local loop = RunService.Heartbeat:Connect(function(dt)
        dt = math.min(dt, 0.1)
        if clicking then
            clicksOwed = clicksOwed + cps * dt
            while clicksOwed >= 1 do
                clicksOwed = clicksOwed - 1
                clickRemote:FireServer()
            end
        end
        if winning then
            winsOwed = winsOwed + wps * dt
            while winsOwed >= 1 do
                winsOwed = winsOwed - 1
                getWin(winWorld, winLane)
            end
        end
    end)

    -- ClickUI (server to client)
    local uiRun, disabled = 0, {}

    local function clickUI(blocked)
        uiRun = uiRun + 1
        for _, connection in ipairs(disabled) do
            pcall(function() connection:Enable() end)
        end
        table.clear(disabled)
        if not blocked then return true end

        local event = remote("ClickUI")
        if not event then return false, "ClickUI remote not found." end
        local run = uiRun
        task.spawn(function()
            while run == uiRun do
                for _, connection in ipairs(getconnections(event.OnClientEvent)) do
                    if connection.Enabled ~= false then
                        connection:Disable()
                        table.insert(disabled, connection)
                    end
                end
                task.wait(1)
            end
        end)
        return true
    end

    return {
        Battle = battle,
        InfiniteArmTier = armTier,
        ClickUI = clickUI,
        GetWin = getWin,
        AutoClick = function(enabled, rate)
            if enabled then
                clickRemote = remote("ClickRemote")
                if not clickRemote then return false, "ClickRemote not found." end
            end
            clicking, cps, clicksOwed = enabled, rate, 0
            return true
        end,
        AutoWin = function(enabled, rate, world, lane)
            if enabled and not findWinPart(world, lane) then return false, "WinPart not loaded." end
            winning, wps, winWorld, winLane = enabled, rate, world, lane
            winsOwed = enabled and 1 or 0
            return true
        end,
        OnClose = function()
            battle("Damage", false)
            armTier(false)
            clickUI(false)
            clicking, winning = false, false
            loop:Disconnect()
        end,
    }
end)()

-- 05 — Variables and States
local ready, closed = false, false
local showNotifications, showStatus = true, true
local startedAt = time()
local mode, enabled = "Damage", false
local clicking, cps = false, 10
local autoWin, wps = false, 1
local selectedWin, selectedIndex, selectedWorld, selectedLane
local armEnabled, effectsHidden, clickUIBlocked = false, false, false

local connections, statusFrames = {}, {}
local notify, cleanup, shutdown, syncMetrics
local closePrompt

local Input = game:GetService("UserInputService")
local defaults = {
    notices = true, status = true, tips = true, descriptions = true, optional = true,
    compact = false, motion = false, session = true, performance = true, confirm = true,
    format = "Abbreviated", precision = "2 Decimal Places",
    duration = "3 seconds", Success = true, Warning = true, Error = true,
    scale = "100%", transparency = "0%", period = "Last 1 Minute",
}
local prefs = table.clone(defaults)
local UI = {
    sections = {}, gates = {}, controls = {}, errors = {}, history = {}, tabButtons = {},
    displays = {}, fields = {}, cards = {}, optionFrames = {}, graphs = {}, pending = {},
    stats = {}, baseline = {}, metrics = {}, tracking = startedAt,
    recent = {}, archive = {}, stride = 1, evicted = 0, revision = 0, lastStyle = "",
    lastFormat = "Abbreviated", historyDirty = true,
}
local function registerTask(key, seconds, fn)
    local previous = UI.pending[key]
    if previous then task.cancel(previous) end
    local function run()
        UI.pending[key] = nil
        if not closed and OrionLib:IsRunning() then fn() end
    end
    UI.pending[key] = if seconds > 0 then task.delay(seconds, run) else task.defer(run)
end

-- 06 — Window Creation
local camera = workspace.CurrentCamera
local Window = OrionLib:MakeWindow({
    Name = "+1 Spider Arm Evolution",
    IntroEnabled = false,
    HidePremium = true,
    SaveConfig = false,
    -- Keep the content column wide on phones. Orion's sidebar button still works.
    SidebarCollapsed = camera ~= nil and camera.ViewportSize.X > 0 and camera.ViewportSize.X < 480,
})

-- 07 — Tab Creation
-- The current Fluent catalog bundled by Classic Mobile has no "zap" asset.
local iconFallback = {zap = "activity"}
-- Classic Mobile resolves known names internally. These are its bundled asset IDs.
local iconIds = {
    ["layout-dashboard"] = 10723424646, home = 10723407389, activity = 10709752035,
    trophy = 10747363809, eye = 10723346959, settings = 10734950309,
    ["alert-circle"] = 10709752996, ["x-circle"] = 10747383819, info = 10723415903,
    check = 10709790644, minus = 10734896206, x = 10747384394, star = 10734966248,
    ["trash-2"] = 10747362241, ["refresh-cw"] = 10734933222, crosshair = 10709818534,
    ["rotate-ccw"] = 10734940376, ["maximize-2"] = 10734886496, bookmark = 10709782154,
}
local function icon(name)
    return "rbxassetid://" .. tostring(iconIds[iconFallback[name] or name] or 4483345998)
end

local function makeTab(config)
    local list = OrionLib.ThemeObjects.Text or {}
    local mark = #list
    config.Icon = icon(config.Icon)
    local tab = Window:MakeTab(config)
    for i = mark + 1, #list do
        local item = list[i]
        if item:IsA("TextLabel") and item.Name == "Title" and item.Text == config.Name then
            UI.tabButtons[config.Name] = item.Parent
            if config.Name == "Dashboard" then item.Parent.LayoutOrder = -1 end
            break
        end
    end
    return tab
end

-- Classic Mobile selects the first registered page. LayoutOrder affects the rail only.
local Tabs = {}
Tabs.Main = makeTab({Name = "Main", Icon = "home"})
Tabs.Dashboard = makeTab({Name = "Dashboard", Icon = "layout-dashboard"})
Tabs.Automation = makeTab({Name = "Automation", Icon = "zap"})
Tabs.Wins = makeTab({Name = "Wins", Icon = "trophy"})
Tabs.Visuals = makeTab({Name = "Visuals", Icon = "eye"})
Tabs.Settings = makeTab({Name = "Settings", Icon = "settings"})

-- 08 — Utility Functions
local function running()
    return not closed and OrionLib:IsRunning()
end

-- One owner per slot. Replacing a stat or a character releases the old signal.
local function watch(key, signal, listener)
    local old = connections[key]
    if old then old:Disconnect() end
    connections[key] = nil
    if signal and not closed then
        connections[key] = signal:Connect(function(...)
            if running() then listener(...) end
        end)
    end
end

local function singleLine(text)
    return (tostring(text):gsub("%s+", " "):match("^%s*(.-)%s*$"))
end

local function escape(text)
    return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- 08.1 — Number Formatting
local function finite(n)
    return type(n) == "number" and n == n and math.abs(n) < math.huge
end

local magnitudes = {}
for i, suffix in ipairs(SUFFIXES) do magnitudes[suffix:lower()] = 1000 ^ (i - 1) end

local function numeric(raw)
    if finite(raw) then return raw end
    if type(raw) ~= "string" then return nil end
    local value = singleLine(raw):gsub(",", ""):lower()
    local n = tonumber(value)
    if not n then
        local digits, suffix = value:match("^([%+%-]?%d*%.?%d+)%s*(%a+)$")
        if digits and magnitudes[suffix] then n = tonumber(digits) * magnitudes[suffix] end
    end
    return if finite(n) then n else nil
end

local function decimalCount()
    return tonumber(prefs.precision:sub(1, 1)) or 2
end

local function formatNumber(raw)
    if raw == nil or raw ~= raw then return EMPTY end
    if raw == math.huge or raw == -math.huge then return raw < 0 and "-∞" or "∞" end
    local value = numeric(raw)
    if not value then
        local text = singleLine(raw)
        return text ~= "" and text or EMPTY
    end
    local places = decimalCount()
    local function scientific()
        return string.format("%." .. places .. "e", value)
    end
    if prefs.format == "Scientific Notation" then return scientific() end

    local scaled, index = math.abs(value), 1
    if prefs.format == "Abbreviated" then
        while scaled >= 1000 and index < #SUFFIXES do
            scaled = scaled / 1000
            index = index + 1
        end
        -- Promote a rounded 1,000K to 1M instead of displaying a four-digit prefix.
        if scaled >= 1000 - 0.5 * 10 ^ (-places) then
            if index == #SUFFIXES then return scientific() end
            scaled, index = 1, index + 1
        end
    end
    local digits = string.format("%." .. places .. "f", scaled)
    if places > 0 then digits = digits:gsub("0+$", ""):gsub("%.$", "") end
    if digits == "0" and scaled > 0 then return scientific() end
    if prefs.format == "Full Numbers" then
        local whole, frac = digits:match("^(%d+)(.*)$")
        if not whole then return scientific() end
        digits = whole:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "") .. frac
    end
    return (value < 0 and digits ~= "0" and "-" or "") .. digits .. SUFFIXES[index]
end

local function difference(n)
    if not finite(n) then return EMPTY end
    local text = formatNumber(n)
    return n > 0 and "+" .. text or text
end

-- 08.2 — Time Formatting
local function duration(seconds)
    local t = math.max(0, math.floor(seconds))
    return string.format("%02d:%02d:%02d", math.floor(t / 3600), math.floor(t / 60) % 60, t % 60)
end

-- Classic Mobile returns only :Set() for labels and no handle for textboxes.
-- Its ThemeObjects.Text list records the actual widgets. Inspect only entries
-- created by this one call, never other windows or identical labels by name.
local function textMark()
    return #(OrionLib.ThemeObjects.Text or {})
end

local function newTextObject(mark, class)
    local list = OrionLib.ThemeObjects.Text or {}
    for i = #list, mark + 1, -1 do
        if list[i]:IsA(class) then return list[i] end
    end
end

-- 08.3 — Status Management
local ink = {
    Active = "#89DAB0", Enabled = "#89DAB0", Available = "#89DAB0", Success = "#89DAB0",
    Inactive = "#ABB2C1", Disabled = "#ABB2C1", Original = "#ABB2C1",
    Waiting = "#E8C87B", Loading = "#E8C87B", Warning = "#E8C87B",
    Unavailable = "#F4979C", Error = "#F4979C", Information = "#B4CFF5",
}

local function gate(frame, key)
    if not frame or not key then return end
    UI.gates[frame] = UI.gates[frame] or {}
    UI.gates[frame][key] = true
    if key == "status" then statusFrames[frame] = true end
end

local function applyVisibility()
    for frame, rules in pairs(UI.gates) do
        if frame.Parent then
            local visible = not statusFrames[frame] or showStatus
            for key in pairs(rules) do
                if not prefs[key] then visible = false break end
            end
            if frame.Visible ~= visible then frame.Visible = visible end
        end
    end
end

local function onScreen(frame, clipped)
    if not frame or not frame.Parent or not running() then return false end
    if screen and not screen.Enabled then return false end
    local obj = frame
    while obj and obj:IsA("GuiObject") do
        if not obj.Visible then return false end
        if clipped and obj:IsA("ScrollingFrame") then
            local y = frame.AbsolutePosition.Y - obj.AbsolutePosition.Y
            if y >= obj.AbsoluteSize.Y or y + frame.AbsoluteSize.Y <= 0 then return false end
        end
        obj = obj.Parent
    end
    return true
end

local function section(tab, name, collapsed, preference)
    local dark = OrionLib.ThemeObjects.TextDark or {}
    local mark = #dark
    local parent = tab:AddSection({Name = name, Collapsible = true, Collapsed = collapsed == true})
    for i = mark + 1, #dark do
        local header = dark[i]
        if header:IsA("TextLabel") and header.Text == name then
            local frame = header.Parent
            if frame and frame:FindFirstChild("Holder") then
                UI.sections[parent] = frame
                gate(frame, preference)
                header.TextTruncate = Enum.TextTruncate.AtEnd
                break
            end
        end
    end
    return parent
end

local function row(parent, title, initial, optional, wholeSection)
    local function line(value, state)
        local key = state or value:match("^([%a]+)")
        local color = ink[key] or "#B4CFF5"
        local prefix = title ~= "" and (escape(title) .. "  ") or ""
        return prefix .. '<font color="' .. color .. '">' .. escape(value) .. "</font>"
    end
    local last, lastState = tostring(initial), nil
    local mark = textMark()
    local label = parent:AddLabel(line(last))
    local content = newTextObject(mark, "TextLabel")
    if content and content.Name == "Content" then
        local frame = content.Parent
        -- A short row stays at Orion's 30 px. Longer values can wrap on phones.
        content.Size = UDim2.new(1, -22, 0, 30)
        content.TextTruncate = Enum.TextTruncate.None
        content.TextWrapped, content.RichText = true, true
        content.AutomaticSize = Enum.AutomaticSize.Y
        frame.AutomaticSize = Enum.AutomaticSize.Y
        if optional then
            local target = frame
            if wholeSection and frame.Parent.Name == "Holder" then target = frame.Parent.Parent end
            gate(target, optional == true and "status" or optional)
        end
    end
    local function set(value, state)
        local nextText = tostring(value)
        if (last == nextText and lastState == state) or not running() then return end
        last, lastState = nextText, state
        label:Set(line(last, state))
    end
    return set, content
end

local function description(parent, title, body)
    local mark = textMark()
    local paragraph = parent:AddParagraph(title, body)
    local text = newTextObject(mark, "TextLabel")
    if text then gate(text.Parent, "descriptions") end
    return paragraph
end

local function button(parent, title, image, fn)
    return parent:AddButton({
        Name = title, Icon = icon(image),
        Callback = function()
            if ready and running() then fn() end
        end,
    })
end

local function confirm(title, body, yes, fn)
    if not running() or (closePrompt and closePrompt:IsOpen()) then return end
    closePrompt = Window:Dialog({
        Title = title, Content = body, ConfirmText = yes, CancelText = "Cancel",
        OnConfirm = function() if ready and running() then fn() end end,
    })
end

local function action(key, title, ...)
    local handler = Callbacks[key]
    if type(handler) ~= "function" then
        UI.errors[key] = "Unavailable"
        if UI.features then UI.features() end
        notify("missing-" .. key, title, "This action has no game handler.", "Error")
        return false
    end
    local ok, result, reason = pcall(handler, ...)
    if not ok or result == false then
        UI.errors[key] = ok and "Unavailable" or "Error"
        if not ok then warn(title .. " failed. " .. tostring(result)) end
        if UI.features then UI.features() end
        if ok then
            notify("rejected-" .. key, title, reason or "The game declined this action.", true)
        else
            notify("error-" .. key, title, "Action failed. Check the current state.", "Error")
        end
        return false
    end
    UI.errors[key] = nil
    return true
end

-- Orion calls :Set() during construction and on rollback. Neither call is a user action.
local function toggle(parent, title, default, commit)
    local control, syncing
    local current = default
    local function sync(value)
        current = value
        if control.Value == value then return end
        syncing = true
        control:Set(value)
        syncing = false
    end
    control = parent:AddToggle({
        Name = title,
        Default = default,
        Callback = function(value)
            if not ready or not running() or syncing or value == current then return end
            if commit(value) == false then
                sync(current)
                return
            end
            current = value
            if UI.features then UI.features() end
        end,
    })
    return control, sync
end

local function dropdown(parent, name, choices, default, commit)
    local silent, control
    local mark = textMark()
    control = parent:AddDropdown({
        Name = name, Default = default, Options = choices,
        Callback = function(value)
            if ready and running() and not silent then commit(value) end
        end,
    })
    local label = newTextObject(mark, "TextLabel")
    local list = OrionLib.ThemeObjects.Text or {}
    for i = mark + 1, #list do
        if list[i].Name == "Content" and list[i]:IsA("TextLabel") then label = list[i] break end
    end
    if label and label.Parent and label.Parent.Name == "F" then
        UI.optionFrames[control] = label.Parent.Parent
    end
    local function sync(value, force)
        if not force and control.Value == value then return end
        silent = true
        control:Set(value)
        silent = false
    end
    return control, sync
end

-- 08.4 — Input Validation
-- Keep invalid edits visible as a warning even when the notification stack is off.
local function inputBox(parent, name, initial, validate, commit, issue)
    local last, field, message, warningFrame = tostring(initial)
    local mark = textMark()
    local function feedback(reason)
        if warningFrame and warningFrame.Parent then
            if reason then message(reason, "Warning") end
            warningFrame.Visible = reason ~= nil
        end
        if reason then notify("invalid-" .. name, "Invalid input", reason, true) end
        if issue then issue(reason ~= nil) end
    end
    parent:AddTextbox({
        Name = name, Default = last, TextDisappear = false,
        Callback = function(text)
            if not ready or not running() then return end
            local value, reason, displayed = validate(text)
            if value == nil then
                feedback(reason or "Check the value and try again.")
            elseif commit(value) ~= false then
                last = displayed or tostring(value)
                feedback(nil)
            else
                feedback("The previous value was kept.")
            end
            if field and field.Parent and field.Text ~= last then field.Text = last end
        end,
    })
    field = newTextObject(mark, "TextBox")
    if field then table.insert(UI.fields, field) end
    local content
    message, content = row(parent, "", "")
    if content then
        warningFrame = content.Parent
        warningFrame.Visible = false
    end
    return field, function(value)
        last = tostring(value)
        if field and field.Parent then field.Text = last end
        feedback(nil)
    end
end

local function positive(text, maximum)
    if type(text) ~= "string" or #text > 24 then return nil, "Enter up to 24 characters." end
    local value = singleLine(text)
    if value == "" then return nil, "Enter a value first." end
    if not value:match("^%d*%.?%d+$") and not value:match("^%d+%.$") then
        return nil, "Use a positive decimal number."
    end
    local n = tonumber(value)
    if not finite(n) or n <= 0 then return nil, "Enter a finite number above zero." end
    if n > 9007199254740991 then return nil, "The input is too large to represent accurately." end
    if maximum and (n % 1 ~= 0 or n > maximum) then
        return nil, "Enter a whole number from 1 to " .. maximum .. "."
    end
    return n
end

local function rateBox(parent, name, default, commit)
    local last = default
    inputBox(parent, name, default, function(text)
        local value, reason = positive(text)
        if not value then return nil, reason end
        -- Keep the existing positive-rate range. Preserve small decimal inputs without
        -- rewriting them as a different notation on focus loss.
        return value, nil, singleLine(text)
    end, function(value)
        if value == last then return true end
        if commit(value) == false then return false end
        last = value
        notify("rate-" .. name, "Settings updated", name .. " configured at " .. formatNumber(value) .. ".")
        return true
    end)
end

-- 09 — Live Stats
local Stats = section(Tabs.Main, "Live Stats")
local statBinders = {}
local rebindQueued = false

-- 09.1 — Dashboard
local dash = {}
do
    local playerInfo = section(Tabs.Dashboard, "Player Information")
    row(playerInfo, "Display Name", Player.DisplayName)
    row(playerInfo, "Username", "@" .. Player.Name)
    row(playerInfo, "User ID", tostring(Player.UserId))
    dash.age = row(playerInfo, "Account Age", EMPTY)
    dash.health = row(playerInfo, "Current Health", "Loading")
    dash.maximum = row(playerInfo, "Maximum Health", "Loading")
    dash.percent = row(playerInfo, "Health Percentage", "Loading")
    local overview = section(Tabs.Dashboard, "Statistics Overview")
    for _, key in ipairs({"Power", "Wins", "Level", "Rebirth", "Spider Arms", "Spider Arm Tier"}) do
        dash[key] = row(overview, "Current " .. key, "Loading")
    end
end

-- 09.2 — Session Statistics
local tracked = {"Power", "Wins", "Level", "Rebirth"}
local session = section(Tabs.Dashboard, "Session Statistics", false, "session")
dash.duration = row(session, "Session Duration", "00:00:00")
for i, title in ipairs({"Power", "Wins", "Levels", "Rebirths"}) do
    dash["gain" .. tracked[i]] = row(session, title .. " gained", "Loading")
end
dash.powerRate = row(session, "Average Power / min", EMPTY)
dash.winRate = row(session, "Average Wins / min", EMPTY)

local function renderStat(name, now)
    local stat = UI.stats[name]
    local n, base = stat.value, UI.baseline[name]
    if n ~= nil and not base then
        base = {value = n, at = now}
        UI.baseline[name] = base
    end
    local delta = n and base and n - base.value
    local value = if stat.raw == nil then "Loading" elseif n then formatNumber(stat.raw) else "Unavailable"
    if not finite(delta) then delta = nil end
    dash[name](value)
    local diff = difference(delta)
    stat.set(if prefs.session and delta then value .. "   (" .. diff .. ")" else value)
    dash["gain" .. name](if delta then diff else value)
    local rate = name == "Power" and dash.powerRate or name == "Wins" and dash.winRate
    if rate then
        local elapsed = base and (now - base.at) or 0
        local perMinute = delta and elapsed >= 1 and delta * 60 / elapsed
        rate(if finite(perMinute) then difference(perMinute) else EMPTY)
    end
end

local function renderStats(now)
    for _, name in ipairs(tracked) do renderStat(name, now) end
    dash.duration(duration(now - UI.tracking))
end

button(session, "Reset Session Statistics", "rotate-ccw", function()
    confirm("Reset session statistics?", "Start tracking gains from the current readings. Your stats and graphs stay intact.", "Reset", function()
        table.clear(UI.baseline)
        UI.tracking = time()
        renderStats(UI.tracking)
        notify("session-reset", "Session statistics", "Started a new tracking period.")
    end)
end)

local function addStat(folderName, statName, title)
    local set = row(Stats, title, "Loading")
    local current
    local record = {set = set}
    UI.stats[statName] = record
    local function render()
        record.raw = if current then current.Value else nil
        record.value = numeric(record.raw)
        renderStat(statName, time())
    end

    local function bind()
        if not running() then return end
        local folder = Player:FindFirstChild(folderName)
        local stat = folder and folder:FindFirstChild(statName)
        if stat and not stat:IsA("ValueBase") then stat = nil end
        if stat == current then return end
        current = stat
        watch("stat-" .. statName, stat and stat:GetPropertyChangedSignal("Value"), render)
        render()
    end

    statBinders[statName] = bind
    bind()
end

-- Reconnect if leaderstats or this stat loads late or gets replaced.
-- All four stats share one pair of listeners. Defer until removal has completed.
local function onChange(child)
    if rebindQueued then return end
    if child.Name ~= "leaderstats" and not statBinders[child.Name] then return end
    rebindQueued = true
    registerTask("rebind", 0, function()
        rebindQueued = false
        if not running() then return end
        for _, bind in pairs(statBinders) do bind() end
    end)
end

addStat("leaderstats", "Power", "Power")
addStat("leaderstats", "Wins", "Leaderboard Wins")
addStat("leaderstats", "Level", "Level")
addStat("leaderstats", "Rebirth", "Rebirth")

-- 09.3 — Performance Tracking
do
    local performance = section(Tabs.Dashboard, "Performance", false, "performance")
    for _, item in ipairs({
        {"fps", "Current FPS"}, {"avgFPS", "Average FPS"}, {"low", "Lowest FPS"},
        {"high", "Highest FPS"}, {"ping", "Current Ping"}, {"avgPing", "Average Ping"},
    }) do
        dash[item[1]] = row(performance, item[2], "Loading")
    end
    local features = section(Tabs.Dashboard, "Feature Overview", false, "optional")
    local rows = {}
    for _, info in ipairs({
        {"Battle", "Battle"}, {"InfiniteArmTier", "Infinite Arm Tier"}, {"AutoClick", "Auto Click"},
        {"AutoWin", "Auto Win"}, {"Effects", "Remove Effects"}, {"ClickUI", "Block Click UI"},
    }) do
        rows[info[1]] = row(features, info[2], "Inactive", true, true)
    end
    function UI.state(key, active, waiting)
        if key ~= "Effects" and type(Callbacks[key]) ~= "function" then return "Unavailable" end
        if UI.errors[key] then return UI.errors[key] end
        if waiting then return "Waiting" end
        return active and "Active" or "Inactive"
    end
    function UI.features()
        if not running() then return end
        rows.Battle(UI.state("Battle", enabled) .. " · " .. mode)
        rows.InfiniteArmTier(UI.state("InfiniteArmTier", armEnabled, armEnabled and UI.tier == nil))
        rows.AutoClick(UI.state("AutoClick", clicking))
        rows.AutoWin(UI.state("AutoWin", autoWin, not selectedIndex))
        rows.Effects(UI.state("Effects", effectsHidden))
        rows.ClickUI(UI.state("ClickUI", clickUIBlocked, clickUIBlocked and not UI.layerReady))
        if UI.availability then UI.availability() end
    end
end

local function performanceText(name, unit)
    local value = UI.metrics[name]
    if value == nil then return (UI.metrics.samples or 0) == 0 and "Loading" or "Unavailable" end
    return formatNumber(value) .. (unit or "")
end

local function measure(frames, elapsed)
    local m = UI.metrics
    m.samples = (m.samples or 0) + 1
    m.frames, m.elapsed = (m.frames or 0) + frames, (m.elapsed or 0) + elapsed
    m.fps, m.avgFPS = frames / elapsed, m.frames / m.elapsed
    m.low, m.high = math.min(m.low or m.fps, m.fps), math.max(m.high or m.fps, m.fps)
    local ok, seconds = pcall(function() return Player:GetNetworkPing() end)
    m.ping = nil
    if ok and finite(seconds) and seconds >= 0 and finite(seconds * 1000) then
        m.ping = seconds * 1000
        m.pings = (m.pings or 0) + 1
        m.avgPing = (m.avgPing or 0) + (m.ping - (m.avgPing or 0)) / m.pings
    end
end

-- 09.4 — Graph Management
-- Keep five minutes at 1 Hz. Decimate only evicted observations, retaining the first.
do
    local periods = {"Last 30 Seconds", "Last 1 Minute", "Last 5 Minutes", "Current Session"}
    local span = { [periods[1]] = 30, [periods[2]] = 60, [periods[3]] = 300 }
    local history = section(Tabs.Dashboard, "History", false, "session")
    local function sample(now)
        local recent, archive = UI.recent, UI.archive
        if #recent == 302 then
            local old = table.remove(recent, 1)
            if UI.evicted % UI.stride == 0 then
                table.insert(archive, old)
                if #archive == 256 then
                    for i = 1, 128 do archive[i] = archive[2 * i - 1] end
                    for i = 256, 129, -1 do archive[i] = nil end
                    UI.stride = UI.stride * 2
                end
            end
            UI.evicted = UI.evicted + 1
        end
        table.insert(recent, {
            t = now - startedAt, Power = UI.stats.Power.value, Wins = UI.stats.Wins.value,
            fps = UI.metrics.fps, ping = UI.metrics.ping,
        })
        UI.revision = UI.revision + 1
    end
    UI.sample = sample

    local function pointsFor(key, now, limit)
        local width = span[prefs.period]
        local cutoff = if width then now - startedAt - width else 0
        local samples, data = {}, {}
        local function collect(records)
            for _, p in ipairs(records) do
                if p.t >= cutoff and finite(p[key]) then table.insert(samples, p) end
            end
        end
        if not width then collect(UI.archive) end
        collect(UI.recent)
        local count = math.min(limit, #samples)
        if count == 0 then return data end
        local from, to = samples[1].t, samples[#samples].t
        local previous = 0
        for i = 1, count do
            -- Take a real reading nearest each time bucket, including both endpoints.
            local target = from + (to - from) * (i - 1) / math.max(1, count - 1)
            local index = previous + 1
            while index < #samples - (count - i)
                and math.abs(samples[index + 1].t - target) <= math.abs(samples[index].t - target) do
                index = index + 1
            end
            local point = samples[index]
            data[i] = {Value = point[key], Label = duration(point.t)}
            previous = index
        end
        return data
    end

    local function readout(graph, value, stamp)
        if graph.readout and graph.readout.Parent then
            local text = stamp .. "  ·  " .. formatNumber(value) .. graph.unit
            if graph.readout.Text ~= text then graph.readout.Text = text end
        end
    end

    function UI.drawGraphs(force)
        if not ready or not running() or not prefs.session then return end
        local now = time()
        for _, graph in ipairs(UI.graphs) do
            local handle = graph.handle
            if handle.Dead or not onScreen(handle.Frame, true) then continue end
            if not force and (graph.revision == UI.revision or now < graph.resume) then continue end
            local limit = math.clamp(math.floor((handle.Frame.AbsoluteSize.X - 62) / 6), 12, 60)
            local points = pointsFor(graph.key, now, limit)
            graph.revision = UI.revision
            graph.resume = now + (prefs.motion and 2.9 or 0)
            if #points == 0 and graph.empty then continue end
            graph.empty = #points == 0
            -- On very large, flat series the native ±1 margin can round back
            -- to the same number. Widen the axis only, retaining every reading.
            local first, flat = points[1] and points[1].Value, true
            graph.config.Min, graph.config.Max = nil, nil
            if first and first + 1 == first then
                for _, point in ipairs(points) do
                    if point.Value ~= first then flat = false break end
                end
                if flat then
                    local margin = math.abs(first) * 0.01
                    graph.config.Min = finite(first - margin) and first - margin or first
                    graph.config.Max = finite(first + margin) and first + margin or first
                end
            end
            handle:Set(points)
            local newest = points[#points]
            if newest then readout(graph, newest.Value, newest.Label) end
        end
    end

    if type(history.AddGraph) == "function" then
        local _, sync = dropdown(history, "Display Period", periods, prefs.period, function(choice)
            prefs.period = choice
            UI.drawGraphs(true)
        end)
        UI.controls.period = sync
        description(history, "Reading a graph", "Open a chart and drag or hover to inspect a sample. "
            .. "Times are relative to launch. Missing readings are skipped.")
        for _, config in ipairs({
            {"Power", "Power History", "", Color3.fromRGB(169, 148, 233)},
            {"Wins", "Wins History", "", Color3.fromRGB(120, 172, 233)},
            {"fps", "FPS History", " FPS", Color3.fromRGB(131, 208, 179)},
            {"ping", "Ping History", " ms", Color3.fromRGB(224, 190, 122)},
        }) do
            local isPerf = config[1] == "fps" or config[1] == "ping"
            local group = section(Tabs.Dashboard, config[2], true, "session")
            if isPerf then gate(UI.sections[group], "performance") end
            local graph = {key = config[1], unit = config[3], revision = -1, resume = 0}
            graph.config = {
                Name = config[2], Height = 155, Color = config[4], MaxPoints = 60, Data = {},
                Callback = function(_, value, stamp)
                    if not running() then return end
                    graph.resume = time() + 2.5
                    readout(graph, value, stamp)
                end,
            }
            graph.handle = group:AddGraph(graph.config)
            graph.readout = graph.handle.Frame:FindFirstChild("Readout")
            table.insert(UI.graphs, graph)
            local holder = graph.handle.Frame.Parent
            watch(holder, holder:GetPropertyChangedSignal("Visible"), function()
                if holder.Visible then registerTask("plot", 0, function() UI.drawGraphs(true) end) end
            end)
        end
    else
        row(history, "Interactive charts", "Unavailable on this Orion build")
    end
end

-- 10 — Battle Settings
local Battle = section(Tabs.Main, "Battle Settings")

-- Original controller note, retained for reference only.
-- Remotes and hook (installed once)
-- This view delegates approved actions to the game's controller.
-- Heal while health is below max, or if max health can't be detected
local function needsHeal()
    local character = Player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.MaxHealth <= 0 then return true end
    return humanoid.Health < humanoid.MaxHealth
end

local setMode, setEnabled
local function apply(nextMode, nextEnabled)
    if enabled or nextEnabled then
        if not action("Battle", "Battle settings", nextMode, nextEnabled, needsHeal) then return false end
    end
    mode, enabled = nextMode, nextEnabled
    setMode(mode)
    setEnabled(enabled and "Enabled" or "Disabled")
    UI.features()
    notify("battle", "Battle settings", mode .. (enabled and " enabled." or " selected. Battle is off."))
    return true
end

local ModeDropdown, resettingMode
ModeDropdown = dropdown(Battle, "Mode", {"Heal", "Damage"}, "Damage", function(choice)
    if resettingMode or mode == choice then return end
    if not apply(choice, enabled) then
        resettingMode = true
        ModeDropdown:Set(mode)
        resettingMode = false
    end
end)

toggle(Battle, "Enabled", false, function(value)
    return apply(mode, value)
end)
setMode = row(Battle, "Mode", mode, true)
setEnabled = row(Battle, "Battle", "Disabled", true)

-- 11 — Spider Arm Settings
-- Infinite Spider Arm tier (client side)
local Arm = section(Tabs.Main, "Spider Arm")

local function setInfTier()
    if not action("InfiniteArmTier", "Infinite Arm Tier", true) then return false end
    armEnabled = true
    return true
end

local function resetTier()
    if armEnabled and not action("InfiniteArmTier", "Infinite Arm Tier", false) then return false end
    armEnabled = false
    return true
end

toggle(Arm, "Infinite Arm Tier", false, function(value)
    if value then return setInfTier() end
    return resetTier()
end)

-- Always show the actual character data, even if the game declines a setting.
local setArms = row(Arm, "Current Spider Arms", "Loading", true)
local setTier = row(Arm, "Current Spider Arm Tier", "Loading", true)
local tierCharacter, tierValue, armsValue, humanoid

local function observed(name, object)
    local value = tierCharacter and tierCharacter:GetAttribute(name)
    if value == nil and object then value = object.Value end
    return value
end

local function renderTier()
    local arms = observed("SpiderArms", armsValue)
    UI.tier = observed("SpiderArmTier", tierValue)
    local missing = tierCharacter and "Unavailable" or "Loading"
    local a = arms ~= nil and formatNumber(arms) or missing
    local t = UI.tier ~= nil and formatNumber(UI.tier) or missing
    setArms(a)
    setTier(t)
    dash["Spider Arms"](a)
    dash["Spider Arm Tier"](t)
    UI.features()
end

local function renderHealth()
    local health = humanoid and humanoid.Health
    local maximum = humanoid and humanoid.MaxHealth
    local missing = tierCharacter and "Waiting" or "Loading"
    dash.health(finite(health) and formatNumber(health) or missing)
    dash.maximum(finite(maximum) and formatNumber(maximum) or missing)
    local valid = finite(health) and finite(maximum) and maximum > 0
    dash.percent(valid and (formatNumber(100 * health / maximum) .. "%") or EMPTY)
end

local function bindTierValue()
    local function findValue(name)
        local obj = tierCharacter and tierCharacter:FindFirstChild(name)
        return if obj and obj:IsA("ValueBase") then obj else nil
    end
    local value = findValue("SpiderArmTier")
    if value ~= tierValue then
        tierValue = value
        watch("tier-value", value and value:GetPropertyChangedSignal("Value"), renderTier)
    end
    local arms = findValue("SpiderArms")
    if arms ~= armsValue then
        armsValue = arms
        watch("arms-value", arms and arms:GetPropertyChangedSignal("Value"), renderTier)
    end
    local nextHumanoid = tierCharacter and tierCharacter:FindFirstChildOfClass("Humanoid")
    if humanoid ~= nextHumanoid then
        humanoid = nextHumanoid
        watch("health", humanoid and humanoid:GetPropertyChangedSignal("Health"), renderHealth)
        watch("max-health", humanoid and humanoid:GetPropertyChangedSignal("MaxHealth"), renderHealth)
    end
    renderTier()
    renderHealth()
end

local function bindCharacter(character)
    tierCharacter = character
    local function onTierChild(child)
        if child.Name == "SpiderArmTier" or child.Name == "SpiderArms" or child:IsA("Humanoid") then
            bindTierValue()
        end
    end
    watch("tier-attribute", character and character:GetAttributeChangedSignal("SpiderArmTier"), renderTier)
    watch("arms-attribute", character and character:GetAttributeChangedSignal("SpiderArms"), renderTier)
    watch("tier-added", character and character.ChildAdded, onTierChild)
    watch("tier-removed", character and character.ChildRemoved, onTierChild)
    bindTierValue()
end

do
    local function setCharValue(name, value)
        local char = workspace:FindFirstChild(Player.Name) or Player.Character
        if not char then return false end

        local attr = char:GetAttribute(name)
        if attr ~= nil then
            char:SetAttribute(name, type(attr) == "string" and tostring(value) or value)
            return true
        end

        local obj = char:FindFirstChild(name)
        if obj and obj:IsA("ValueBase") then
            obj.Value = obj:IsA("StringValue") and tostring(value) or value
            return true
        end
        return false
    end

    description(Arm, "Requested values", "The fields below are requests. The two readings above reflect your current local character.")
    local function addNumberBox(title, name, max)
        local chosen, invalid
        local field = inputBox(Arm, title .. " (1-" .. max .. ")", "", function(text)
            return positive(text, max)
        end, function(value)
            chosen = value
        end, function(rejected) invalid = rejected end)
        if field then field.PlaceholderText = "1–" .. max end

        button(Arm, "Set " .. title, "check", function()
            if not running() then return end
            if not chosen or invalid or (field and tonumber(field.Text) ~= chosen) then
                notify("empty-" .. name, title, "Enter a valid whole number first.", true)
                return
            end
            local ok, accepted = pcall(setCharValue, name, chosen)
            if not ok or not accepted then
                notify("missing-value-" .. name, title, "Character value unavailable.", true)
                return
            end
            bindTierValue()
            local value = observed(name, if name == "SpiderArms" then armsValue else tierValue)
            if numeric(value) == chosen and tierCharacter == (workspace:FindFirstChild(Player.Name) or Player.Character) then
                notify("set-" .. name, title, "Observed locally at " .. formatNumber(chosen) .. ".")
            else
                notify("unconfirmed-" .. name, title, "The current reading has not confirmed the request.", true)
            end
        end)
    end

    addNumberBox("Spider Arms", "SpiderArms", 20)
    addNumberBox("Spider Arm Tier", "SpiderArmTier", 100)
end

-- 12 — Auto Click Interface
-- Auto clicker
local Clicker = section(Tabs.Automation, "Auto Click")
local setCPS, setClickStatus, setClickSummary, setWinSummary

local function renderAutomation()
    setCPS(formatNumber(cps) .. " · configured")
    setClickStatus(clicking and "Active" or "Inactive")
    setClickSummary(clicking and "Active" or "Inactive")
    setWinSummary(autoWin and "Active" or "Inactive")
    UI.features()
end

rateBox(Clicker, "CPS", 10, function(value)
    if clicking and value ~= cps and not action("AutoClick", "Auto Click", true, value) then return false end
    cps = value
    renderAutomation()
end)

toggle(Clicker, "Auto Click", false, function(value)
    if not action("AutoClick", "Auto Click", value, cps) then return false end
    clicking = value
    renderAutomation()
end)

-- Original controller note. The UI only reports the accepted configuration.
-- Frame-based timing, so CPS above the frame rate still works
setCPS = row(Clicker, "Current CPS", cps, true)
setClickStatus = row(Clicker, "Auto Click", "Inactive", true)

local AutomationInfo = section(Tabs.Automation, "Automation Information", false, "optional")
setClickSummary = row(AutomationInfo, "Auto Click", EMPTY, true)
setWinSummary = row(AutomationInfo, "Auto Win", EMPTY, true)
do
    local clickReady = row(AutomationInfo, "Click handler", EMPTY, true)
    local winReady = row(AutomationInfo, "Win handler", EMPTY, true)
    local configured = row(AutomationInfo, "Configured rates", EMPTY)
    function UI.availability()
        local function availability(key)
            if type(Callbacks[key]) ~= "function" then return "Unavailable" end
            return UI.errors[key] or "Available"
        end
        clickReady(availability("AutoClick"))
        winReady(not selectedIndex and availability("AutoWin") == "Available"
            and "Waiting for lane" or availability("AutoWin"))
        configured(formatNumber(cps) .. " CPS  ·  " .. formatNumber(wps) .. " WPS")
    end
end
description(AutomationInfo, "Rates", "CPS means clicks per second. WPS means wins per second. Choose a lane and set WPS in Wins. "
    .. "These are configured targets. Actual rates are not measured.")

-- 12.1 — Auto Rebirth
do
    local rebirth = section(Tabs.Automation, "Auto Rebirth")
    local token, status = 0, nil

    local function readLabel()
        local node = Player:FindFirstChildOfClass("PlayerGui")
        for _, name in ipairs({"MainGui", "RebirthMenu", "ProgressBar", "LevelLabel"}) do
            node = node and node:FindFirstChild(name)
        end
        if not node or not node:IsA("TextLabel") then return nil end
        return singleLine(node.RichText and node.ContentText or node.Text)
    end

    -- Reads "current / required", such as "Level 25/25" or "1.2K / 5K"
    local function isReady(text)
        local have, need = text:match("([%d%.,]+%a*)%s*/%s*([%d%.,]+%a*)")
        have, need = have and numeric(have), need and numeric(need)
        return have ~= nil and need ~= nil and have >= need
    end

    toggle(rebirth, "Auto Rebirth", false, function(value)
        token = token + 1
        local run = token
        if not value then
            status("Inactive")
            return
        end

        local node = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
        node = node and node:FindFirstChild("Events")
        local remote = node and node:FindFirstChild("RebirthRemote")
        if not remote then
            notify("rebirth-missing", "Auto Rebirth", "RebirthRemote not found.", true)
            return false
        end

        task.spawn(function()
            while run == token and running() do
                local text = readLabel()
                status(text or "LevelLabel not found")
                if text and isReady(text) then
                    remote:FireServer()
                    task.wait(1)
                end
                task.wait(0.5)
            end
        end)
    end)
    status = row(rebirth, "Rebirth progress", "Inactive", true)
end

-- 13 — Win Lanes Interface
-- Win amounts for every world and lane
do
    local count = WORLD_COUNT * LANES_PER_WORLD
    local view = {world = "All Worlds", query = "", sort = "Default Order", hide = false}
    local favorites, preview, shown = {}, nil, {}
    local WinDropdown, resettingWin, FavoriteDropdown, syncWin, syncFav
    local setWorld, setLane, setAmount, setWPS, setWinStatus
    local labels, filterControls = {}, {}
    local redraw, _

    -- 13.1 — World Filtering
    local worlds = {"All Worlds"}
    for world = 1, WORLD_COUNT do table.insert(worlds, "World " .. world) end
    local filter = section(Tabs.Wins, "World Filter")
    _, filterControls.world = dropdown(filter, "World", worlds, view.world, function(choice)
        if choice == view.world then return end
        view.world = choice
        redraw()
    end)

    -- 13.2 — Lane Search
    local search = section(Tabs.Wins, "Lane Search")
    local searchField, setSearch = inputBox(search, "Search lanes", "", function(text)
        if #text > 80 or text:find("%c") then return nil, "Use a single line of up to 80 characters." end
        return singleLine(text)
    end, function(text)
        local query = text:lower()
        if view.query == query then return end
        view.query = query
        redraw()
    end)
    if searchField then searchField.PlaceholderText = "Lane 15" end
    button(search, "Clear Search", "x", function()
        setSearch("")
        if view.query == "" then return end
        view.query = ""
        redraw()
    end)
    description(search, "Search by name or amount", "Try World 3, Lane 15 or World 2 Lane 10. Finish editing to filter. Your active lane stays selected.")

    -- 13.3 — Sorting
    local display = section(Tabs.Wins, "Display Options")
    _, filterControls.sort = dropdown(display, "Sort", {
        "Default Order", "Lowest Amount", "Highest Amount", "World Number", "Lane Number",
    }, view.sort, function(choice)
        if view.sort == choice then return end
        view.sort = choice
        redraw()
    end)
    _, filterControls.hide = toggle(display, "Hide unloaded amounts", false, function(value)
        view.hide = value
        redraw()
    end)
    local Wins = section(Tabs.Wins, "Win Lanes")
    labels.count = row(Wins, "Visible lanes", EMPTY)
    local hiddenLabel
    labels.pinned, hiddenLabel = row(Wins, "Selected outside filter", EMPTY)
    if hiddenLabel then hiddenLabel.Parent.Visible = false end

    local function getAmount(world, lane)
        local node = workspace:FindFirstChild("Worlds")
        local path = {"World" .. world, "Map", "Win", "Lane" .. lane, "BillboardGui", "WinLabel", "AmountLabel"}
        for _, name in ipairs(path) do
            if not node then return nil end
            node = node:FindFirstChild(name)
        end
        if not node or not (node:IsA("TextLabel") or node:IsA("TextButton") or node:IsA("TextBox")) then
            return nil
        end
        local text = singleLine(node.RichText and node.ContentText or node.Text)
        local missing = text:lower()
        if missing == "" or missing == "not loaded" or missing == "..." or missing == EMPTY
            or missing == "loading" or missing == "loading..." then return nil end
        return text
    end

    local function getWinList()
        local raw, loaded = {}, 0
        for world = 1, WORLD_COUNT do
            for lane = 1, LANES_PER_WORLD do
                local index = (world - 1) * LANES_PER_WORLD + lane
                raw[index] = getAmount(world, lane)
                if raw[index] then loaded = loaded + 1 end
            end
        end
        return raw, loaded
    end

    local amounts, loaded = getWinList()
    local refreshed = duration(time() - startedAt)
    local options, lookup, entries = {}, {}, {}
    local function catalog()
        table.clear(lookup)
        for id = 1, count do
            local world = math.floor((id - 1) / LANES_PER_WORLD) + 1
            local lane = (id - 1) % LANES_PER_WORLD + 1
            local amount = amounts[id]
            local token = amount and amount:lower():gsub("%s*wins?$", "") or nil
            local n = numeric(token)
            local displayAmount = n and formatNumber(n) or amount or "not loaded"
            local prefix = "World " .. world .. " | Lane " .. lane .. " | "
            local caption = prefix .. escape(displayAmount)
            options[id], lookup[caption] = caption, id
            entries[id] = {
                id = id, world = world, lane = lane, numeric = n, amount = displayAmount,
                terms = (prefix .. displayAmount .. " " .. (amount or "")):lower():gsub(",", ""),
            }
        end
    end
    catalog()

    local function matches()
        local filtered, pins = {}, {}
        local world = tonumber(view.world:match("%d+"))
        local queryWorld = tonumber(view.query:match("world%s*(%d+)"))
        local queryLane = tonumber(view.query:match("lane%s*(%d+)"))
        local query = view.query:gsub("world%s*%d+", " "):gsub("lane%s*%d+", " "):gsub(",", ""):gsub("|", " ")
        local tokens = {}
        for term in query:gmatch("%S+") do table.insert(tokens, term) end
        for id, item in ipairs(entries) do
            if favorites[id] then table.insert(pins, options[id]) end
            if world and item.world ~= world then continue end
            if queryWorld and queryWorld ~= item.world then continue end
            if queryLane and queryLane ~= item.lane then continue end
            if view.hide and not amounts[id] then continue end
            local include = true
            for _, term in ipairs(tokens) do
                if not item.terms:find(term, 1, true) then include = false break end
            end
            if include then table.insert(filtered, item) end
        end
        if view.sort ~= "Default Order" then
            table.sort(filtered, function(a, b)
                if view.sort == "Lowest Amount" or view.sort == "Highest Amount" then
                    local x, y = a.numeric, b.numeric
                    if x ~= y then
                        if x == nil then return false end
                        if y == nil then return true end
                        if view.sort == "Lowest Amount" then return x < y end
                        return x > y
                    end
                elseif view.sort == "Lane Number" and a.lane ~= b.lane then
                    return a.lane < b.lane
                elseif view.sort == "World Number" and a.world ~= b.world then
                    return a.world < b.world
                end
                return a.id < b.id
            end)
        end
        local choices = {}
        table.clear(shown)
        for _, item in ipairs(filtered) do
            shown[item.id] = true
            table.insert(choices, options[item.id])
        end
        return choices, pins
    end

    local function renderSelection()
        local status = UI.state("AutoWin", autoWin, not selectedIndex)
        setWorld(selectedWorld or EMPTY)
        setLane(selectedLane or EMPTY)
        local amount = selectedIndex and entries[selectedIndex].amount or EMPTY
        setAmount(if selectedIndex and not amounts[selectedIndex] then "Unavailable" else amount)
        setWPS(formatNumber(wps) .. " · configured")
        setWinStatus(autoWin and "Active" or "Inactive")
        labels.status(status)
        labels.loaded(loaded)
        labels.missing(count - loaded)
        labels.refreshed(refreshed .. " from launch")
        local hiddenSelection = selectedIndex ~= nil and not shown[selectedIndex]
        if hiddenLabel then hiddenLabel.Parent.Visible = hiddenSelection end
        if hiddenSelection then labels.pinned("World " .. selectedWorld .. " · Lane " .. selectedLane, "Waiting") end
        renderAutomation()
    end

    UI.renderSelection = renderSelection

    local function laneRequired()
        if selectedIndex then return true end
        notify("no-lane", "No lane selected", "Select a world and lane in Wins first.", true)
        return false
    end

    local function touchWin(choice)
        if not laneRequired() or choice ~= selectedWin then return end
        action("GetWin", "Get Win", selectedWorld, selectedLane)
    end

    -- Selection is keyed by position in the 5 × 21 list. A changed amount isn't a new lane.
    -- Only the original catalog supplies IDs. The sorted view supplies captions.
    local function chooseWin(choice)
        if not ready or not running() or resettingWin then return end
        local index = lookup[choice]
        if not index or not shown[index] then return end
        local world, lane = entries[index].world, entries[index].lane
        if autoWin and index ~= selectedIndex and not action("AutoWin", "Auto Win", true, wps, world, lane) then
            syncWin(shown[selectedIndex] and selectedWin or "", true)
            return
        end
        selectedIndex, selectedWin = index, choice
        selectedWorld, selectedLane = world, lane
        renderSelection()
        if not amounts[index] then
            notify("no-amount", "Amount unavailable", "Refresh Wins when the lane has loaded.", true)
        end
    end

    WinDropdown, syncWin = dropdown(Wins, "Wins", table.clone(options), "", chooseWin)
    button(Wins, "Get Win", "trophy", function()
        if running() then touchWin(selectedWin) end
    end)

    -- On this branch :Refresh(..., true) destroys the old buttons but keeps their
    -- theme references and disconnected signals. Drop just the retired references.
    local function compact(list, retired)
        local write = 1
        for _, item in ipairs(list) do
            if not retired[item] then
                list[write] = item
                write = write + 1
            end
        end
        for i = #list, write, -1 do list[i] = nil end
    end

    local function replaceWinOptions(control, updated)
        -- :Refresh(..., true) recreates every option. Skip it on identical snapshots.
        local same = #updated == #control.Options
        if same then
            for index, caption in ipairs(updated) do
                if control.Options[index] ~= caption then same = false break end
            end
            if same then return false end
        end
        local retired = {}
        for _, item in pairs(control.Buttons) do
            retired[item] = true
            local title = item:FindFirstChild("Title")
            if title then retired[title] = true end
        end
        control:Refresh(updated, true)
        for _, connection in ipairs(OrionLib.Connections) do
            if connection.Connected == false then retired[connection] = true end
        end
        compact(OrionLib.ThemeObjects.Text, retired)
        compact(OrionLib.ThemeObjects.Divider, retired)
        compact(OrionLib.Connections, retired)
        if UI.sizeDropdown then UI.sizeDropdown(control, true) end
        return true
    end

    local function previewFavorite()
        local item = preview and entries[preview]
        if item and favorites[preview] then
            labels.preview("World " .. item.world .. " · Lane " .. item.lane .. " · " .. item.amount)
        else
            labels.preview("No favorite selected")
        end
    end

    redraw = function()
        local choices, pins = matches()
        selectedWin = selectedIndex and options[selectedIndex] or nil
        resettingWin = true
        local changed = replaceWinOptions(WinDropdown, choices)
        local changedPins = replaceWinOptions(FavoriteDropdown, pins)
        syncWin(shown[selectedIndex] and selectedWin or "...", changed and shown[selectedIndex])
        syncFav(preview and options[preview] or "...", changedPins and preview ~= nil)
        resettingWin = false
        labels.count(#choices .. " / " .. count .. (#choices == 0 and " · No matches" or ""))
        previewFavorite()
        renderSelection()
    end
    UI.reformatWins = function()
        catalog()
        redraw()
    end
    UI.resetFilters = function()
        view.world, view.query, view.sort, view.hide = "All Worlds", "", "Default Order", false
        setSearch("")
        for key, sync in pairs(filterControls) do sync(view[key]) end
        redraw()
    end

    local function refreshWins()
        if not running() then return end
        amounts, loaded = getWinList()
        refreshed = duration(time() - startedAt)
        UI.reformatWins()
        notify("wins", "Wins list refreshed", loaded .. " of " .. count .. " lane amounts available.", "Information")
    end
    button(Wins, "Refresh Wins", "refresh-cw", refreshWins)

    local AutoWin = section(Tabs.Wins, "Auto Win")
    rateBox(AutoWin, "WPS", 1, function(value)
        if autoWin and value ~= wps and not action("AutoWin", "Auto Win", true, value, selectedWorld, selectedLane) then
            return false
        end
        wps = value
        renderSelection()
    end)

    toggle(AutoWin, "Auto Win", false, function(value)
        if value and not laneRequired() then return false end
        if not action("AutoWin", "Auto Win", value, wps, selectedWorld, selectedLane) then return false end
        autoWin = value
        renderSelection()
    end)
    setWinStatus = row(AutoWin, "Auto Win", "Inactive", true)

    local Selection = section(Tabs.Wins, "Selection Information", false, "optional")
    setWorld = row(Selection, "World", EMPTY, true, true)
    setLane = row(Selection, "Lane", EMPTY, true, true)
    setAmount = row(Selection, "Win amount", EMPTY, true, true)
    setWPS = row(Selection, "Current WPS", wps, true, true)
    labels.status = row(Selection, "Current Status", "Waiting", true, true)
    labels.loaded = row(Selection, "Available Lane Amounts", EMPTY, true, true)
    labels.missing = row(Selection, "Unavailable Lane Amounts", EMPTY, true, true)
    labels.refreshed = row(Selection, "Last Refresh Time", EMPTY, true, true)

    -- 13.4 — Favorites
    local fav = section(Tabs.Wins, "Favorites")
    description(fav, "Session bookmarks", "Add the selected Wins lane. Picking a bookmark only previews it. Remove Favorite removes the previewed bookmark.")
    button(fav, "Add Favorite", "star", function()
        if not laneRequired() then return end
        favorites[selectedIndex], preview = true, selectedIndex
        redraw()
    end)
    FavoriteDropdown, syncFav = dropdown(fav, "Favorite Lanes", {}, "", function(choice)
        if resettingWin then return end
        local id = lookup[choice]
        if id and favorites[id] then
            preview = id
            previewFavorite()
        end
    end)
    labels.preview = row(fav, "Preview", "No favorite selected")
    button(fav, "Remove Favorite", "minus", function()
        if not preview or not favorites[preview] then
            notify("no-favorite", "No favorite selected", "Choose a bookmark to remove.", true)
            return
        end
        favorites[preview] = nil
        preview = nil
        redraw()
    end)
    button(fav, "Clear Favorites", "trash-2", function()
        confirm("Clear favorites?", "Remove all session bookmarks and keep the active lane.", "Clear", function()
            table.clear(favorites)
            preview = nil
            redraw()
        end)
    end)
    function UI.clearLanes()
        table.clear(favorites)
        table.clear(shown)
        table.clear(lookup)
        table.clear(entries)
        table.clear(amounts)
        table.clear(options)
        preview, selectedIndex, selectedWorld, selectedLane, selectedWin = nil, nil, nil, nil, nil
    end
    redraw()
end

-- 14 — Visual Settings
local Visuals = section(Tabs.Visuals, "Visual Settings")
local setEffectsStatus, setClickUIStatus

-- Remove visual effects (client side)
local EFFECT_CLASSES = {"ParticleEmitter", "Trail", "Beam", "Smoke", "Fire", "Sparkles", "PostEffect"}
local hidden, effectConnections = {}, {}

local function hideEffect(obj)
    if not effectsHidden or hidden[obj] ~= nil then return end
    for _, class in ipairs(EFFECT_CLASSES) do
        if obj:IsA(class) then
            hidden[obj] = obj.Enabled
            obj.Enabled = false
            return
        end
    end
end

local function restoreEffect(obj)
    local wasEnabled = hidden[obj]
    if wasEnabled == nil then return end
    hidden[obj] = nil
    pcall(function() obj.Enabled = wasEnabled end)
end

local function restoreEffects()
    effectsHidden = false
    for _, connection in ipairs(effectConnections) do
        connection:Disconnect()
    end
    table.clear(effectConnections)
    for obj in pairs(hidden) do restoreEffect(obj) end
    table.clear(hidden)
end

toggle(Visuals, "Remove Effects", false, function(value)
    restoreEffects()
    if value then
        effectsHidden = true
        -- Workspace already includes its camera. Avoid scanning that subtree twice.
        local roots = {workspace, Lighting}
        local currentCamera = workspace.CurrentCamera
        if currentCamera and not currentCamera:IsDescendantOf(workspace) then table.insert(roots, currentCamera) end
        for _, root in ipairs(roots) do
            table.insert(effectConnections, root.DescendantAdded:Connect(hideEffect))
            table.insert(effectConnections, root.DescendantRemoving:Connect(restoreEffect))
            for _, obj in ipairs(root:GetDescendants()) do hideEffect(obj) end
        end
    end
    setEffectsStatus(value and "Active · Hidden" or "Inactive · Original")
end)

-- Block ClickUI (server to client)
-- This is a local visibility preference for a ClickUI layer in PlayerGui.
-- It never disables event listeners. Restore the exact visibility on close.
-- The previous note describes only releaseLayer/syncClickUI. The separate
-- Section 04 controller still handles its own listener state.
local clickLayer, clickProperty, wasVisible
local function releaseLayer()
    UI.layerReady = false
    watch("click-visibility", nil)
    if clickLayer then
        pcall(function() clickLayer[clickProperty] = wasVisible end)
        clickLayer, clickProperty, wasVisible = nil, nil, nil
    end
end

local function syncClickUI()
    if not clickUIBlocked then return end
    local layer = PlayerGui and PlayerGui:FindFirstChild("ClickUI", true)
    if layer ~= clickLayer then
        releaseLayer()
        if layer and (layer:IsA("ScreenGui") or layer:IsA("GuiObject")) then
            clickLayer = layer
            clickProperty = layer:IsA("ScreenGui") and "Enabled" or "Visible"
            wasVisible = layer[clickProperty]
            layer[clickProperty] = false
            watch("click-visibility", layer:GetPropertyChangedSignal(clickProperty), function()
                if clickUIBlocked and layer == clickLayer and layer[clickProperty] then
                    layer[clickProperty] = false
                end
            end)
        end
    end
    UI.layerReady = clickLayer ~= nil
    setClickUIStatus(clickLayer and "Active · Hidden" or "Waiting for ClickUI")
    UI.features()
end

local function unblockClickUI()
    clickUIBlocked = false
    watch("click-added", nil)
    watch("click-removing", nil)
    releaseLayer()
end

toggle(Visuals, "Block Click UI", false, function(value)
    if value and not Player:FindFirstChildOfClass("PlayerGui") then
        notify("player-gui", "Click UI unavailable", "PlayerGui has not loaded yet.", true)
        return false
    end
    if not action("ClickUI", "Click UI", value) then return false end -- NEW
    unblockClickUI()
    if not value then
        setClickUIStatus("Inactive · Original")
        return
    end
    PlayerGui = Player:FindFirstChildOfClass("PlayerGui")
    if not PlayerGui then
        action("ClickUI", "Click UI", false)
        notify("player-gui", "Click UI unavailable", "PlayerGui has not loaded yet.", true)
        return false
    end
    clickUIBlocked = true
    -- Repeat so listeners added later (e.g. after respawn) are caught
    -- Here the same lifecycle is covered by layer changes, with no polling.
    watch("click-added", PlayerGui.DescendantAdded, function(obj)
        if obj.Name == "ClickUI" then syncClickUI() end
    end)
    watch("click-removing", PlayerGui.DescendantRemoving, function(obj)
        if obj == clickLayer then
            releaseLayer()
            registerTask("layer", 0, function()
                if running() then syncClickUI() end
            end)
        end
    end)
    syncClickUI()
    if not clickLayer then
        notify("click-ui", "Click UI unavailable", "Waiting for a local ClickUI layer.", true)
    end
end)

local Appearance = section(Tabs.Visuals, "Interface Appearance")
local VisualInfo = section(Tabs.Visuals, "Visual Information", false, "optional")
setEffectsStatus = row(VisualInfo, "Effects", "Inactive · Original", true)
setClickUIStatus = row(VisualInfo, "Click UI", "Inactive · Original", true)
UI.displays.scale = row(VisualInfo, "Interface Scale", prefs.scale)
UI.displays.size = row(VisualInfo, "Current Resolution", EMPTY)
UI.displays.orientation = row(VisualInfo, "Current Orientation", EMPTY)
UI.displays.theme = row(VisualInfo, "Current Theme", EMPTY)
local restoreAppearance = section(Tabs.Visuals, "Restore Appearance")

-- 15 — Interface Settings
local Interface = section(Tabs.Settings, "Interface")
local metricsParents = {}
local mainFrame = screen and screen:FindFirstChild("MainWindow", true)
local tag = type(Window.Tag) == "function" and Window:Tag({
    Title = "v" .. VERSION, AccentColor = Color3.fromRGB(119, 110, 184),
    AnimationEnabled = false, Transparency = 0.22, Height = 17, TextSize = 10,
})
-- Native Classic Mobile keeps its layout record on the owner of the title tag.
-- Treat that path as optional. Never assume a public Center or SetSize API.
local layout = tag and tag.Owner and tag.Owner.Record
if layout and layout.Frame ~= mainFrame then layout = nil end

-- 15.1 — Appearance Settings
do
    local textService = game:GetService("TextService")
    local original = {}
    local function remember(object, property, value)
        if not object then return end
        local saved = original[object]
        if not saved then saved = {} original[object] = saved end
        if saved[property] == nil then saved[property] = object[property] end
        if object[property] ~= value then object[property] = value end
    end
    local function scale()
        return (tonumber(prefs.scale:match("%d+")) or 100) / 100
    end
    local function scaled(px)
        return math.floor(px * scale() + 0.5)
    end

    function UI.restoreStyle()
        for object, properties in pairs(original) do
            if object.Parent then
                for name, v in pairs(properties) do
                    pcall(function() object[name] = v end)
                end
            end
        end
        table.clear(original)
    end

    local function revealList(frame, isOpen)
        if not isOpen or not ready then return end
        registerTask("open-list", 0.2, function()
            if not onScreen(frame, false) then return end
            local page = frame:FindFirstAncestorOfClass("ScrollingFrame")
            if not page or not page.ScrollingEnabled then return end
            local height = page.AbsoluteWindowSize.Y
            if height <= 0 then return end
            local y = frame.AbsolutePosition.Y - page.AbsolutePosition.Y
            local bottom = y + frame.AbsoluteSize.Y
            local shift = if y < 4 then y - 4 elseif bottom > height - 4 then bottom - height + 4 else 0
            if shift == 0 then return end
            local limit = math.max(0, page.AbsoluteCanvasSize.Y - height)
            local current = page.CanvasPosition
            pcall(function() page:ResetScrollVelocity() end)
            page.CanvasPosition = Vector2.new(current.X, math.clamp(current.Y + shift, 0, limit))
        end)
    end
    -- Collect only direct section children, once. Orion owns its page, scroll
    -- physics, keyboard positioning, hit testing and the window animation UIScale.
    function UI.collect()
        for control, frame in pairs(UI.optionFrames) do
            local line = frame.F:FindFirstChild("Line")
            if line then
                watch(line, line:GetPropertyChangedSignal("Visible"), function()
                    revealList(frame, control.Toggled and line.Visible)
                end)
            end
        end
        if UI.quick and UI.quick.Frame then
            local list = UI.quick.Frame:FindFirstChild("Choices")
            if list then
                watch("quick-open", list:GetPropertyChangedSignal("ScrollingEnabled"), function()
                    revealList(UI.quick.Frame, list.ScrollingEnabled)
                end)
            end
        end
        for _, group in pairs(UI.sections) do
            local holder = group:FindFirstChild("Holder")
            if not holder then continue end
            for _, frame in ipairs(holder:GetChildren()) do
                if not frame:IsA("Frame") then continue end
                local title = frame:FindFirstChild("Content")
                if not title or not title:IsA("TextLabel") then continue end
                local role = "control"
                if frame:FindFirstChild("Title") then role = "description"
                elseif frame.AutomaticSize == Enum.AutomaticSize.Y then role = "reading" end
                table.insert(UI.cards, {
                    frame = frame, title = title, role = role, height = frame.Size.Y.Offset,
                    initial = title.TextSize,
                })
            end
        end
    end

    local function limitHeight(frame, height)
        local limit = frame:FindFirstChild("ListBounds")
        if not limit then
            limit = Instance.new("UISizeConstraint")
            limit.Name = "ListBounds"
            limit.Parent = frame
        end
        limit.MaxSize = Vector2.new(100000, math.max(74, height))
    end

    function UI.sizeDropdown(control, rebuilt)
        local frame = UI.optionFrames[control]
        if not frame or not frame.Parent then return end
        local title = frame.F.Content
        local selected = frame.F.Selected
        title.TextSize = math.clamp(scaled(14), 12, 15)
        selected.TextSize = math.clamp(scaled(13), 12, 14)
        title.TextWrapped, selected.TextWrapped = true, true
        local viewport = mainFrame and mainFrame:FindFirstChild("ContentViewport")
        local width = math.max(90, (viewport and viewport.AbsoluteSize.X or frame.AbsoluteSize.X) - 20)
        local textWidth = textService:GetTextSize(title.Text, title.TextSize, title.Font, Vector2.new(1000, 40)).X
        local left = math.clamp(textWidth + 17, 42, math.max(42, math.floor((width - 40) * 0.52)))
        title.Size = UDim2.new(0, left - 12, 1, 0)
        selected.Position = UDim2.fromOffset(left + 2, 0)
        selected.Size = UDim2.new(1, -left - 38, 1, 0)
        local page = frame:FindFirstAncestorOfClass("ScrollingFrame")
        local bound = page and page.AbsoluteSize.Y or 240
        if bound <= 0 then bound = 240 end
        limitHeight(frame, bound - 12)
        local optionHeight = math.max(Input.TouchEnabled and 38 or 30, scaled(32))
        for i, caption in ipairs(control.Options) do
            local item = control.Buttons[caption]
            if not item then continue end
            item.LayoutOrder = i
            item.Size = UDim2.new(1, 0, 0, optionHeight)
            local text = item:FindFirstChild("Title")
            if text then
                text.TextSize = math.clamp(scaled(13), 12, 14)
                text.TextWrapped = true
                text.TextTruncate = Enum.TextTruncate.AtEnd
                text.Size = UDim2.new(1, -16, 1, 0)
            end
        end
        if rebuilt then
            local list = frame:FindFirstChildOfClass("ScrollingFrame")
            if list then list.CanvasPosition = Vector2.new(0, 0) end
        end
        if control.Toggled then
            frame.Size = UDim2.new(1, 0, 0, 38 + math.min(#control.Options, 5) * optionHeight)
        end
    end

    function UI.applyStyle(force)
        if not mainFrame or not mainFrame.Parent then return end
        local viewport = mainFrame:FindFirstChild("ContentViewport")
        local width = viewport and viewport.AbsoluteSize.X or mainFrame.AbsoluteSize.X
        local height = viewport and viewport.AbsoluteSize.Y or mainFrame.AbsoluteSize.Y
        local signature = table.concat({math.floor(width), math.floor(height), prefs.scale, prefs.transparency,
            tostring(prefs.compact), tostring(prefs.motion), tostring(prefs.tips)}, "/")
        if not force and signature == UI.lastStyle then return end
        UI.lastStyle = signature
        local alpha = (tonumber(prefs.transparency:match("%d+")) or 0) / 100
        remember(mainFrame, "BackgroundTransparency", alpha)
        remember(mainFrame:FindFirstChild("Sidebar"), "BackgroundTransparency", alpha)
        local tip = mainFrame:FindFirstChild("TabTooltip")
        if tip and not prefs.tips then tip.Visible = false end
        local gap = prefs.compact and 3 or scaled(6)
        for _, group in pairs(UI.sections) do
            local holder = group:FindFirstChild("Holder")
            local layoutList = holder and holder:FindFirstChildOfClass("UIListLayout")
            remember(layoutList, "Padding", UDim.new(0, gap))
        end
        for _, card in ipairs(UI.cards) do
            local f, title = card.frame, card.title
            local size = math.max(12, scaled(card.initial) - (prefs.compact and 1 or 0))
            remember(title, "TextSize", size)
            if card.role == "reading" then
                local h = math.max(25, scaled(prefs.compact and 26 or 30))
                remember(f, "Size", UDim2.new(1, 0, 0, h))
                remember(title, "Size", UDim2.new(1, -22, 0, h))
            elseif card.role == "control" then
                local usable = math.max(45, math.floor((width - 22) * title.Size.X.Scale + title.Size.X.Offset))
                local bounds = textService:GetTextSize(title.Text, size, title.Font, Vector2.new(usable, 1000))
                local h = math.max(Input.TouchEnabled and 40 or 32, scaled(card.height), bounds.Y + 10)
                remember(title, "TextWrapped", true)
                remember(title, "TextTruncate", Enum.TextTruncate.None)
                remember(f, "Size", UDim2.new(1, 0, 0, h))
                local image = f:FindFirstChildOfClass("ImageLabel")
                if image then remember(image, "Position", UDim2.new(1, -30, 0.5, -10)) end
            end
        end
        for _, field in ipairs(UI.fields) do remember(field, "TextSize", math.max(13, scaled(14))) end
        for control in pairs(UI.optionFrames) do UI.sizeDropdown(control, false) end
        if UI.quick then limitHeight(UI.quick.Frame, height - 12) end
    end

    local motionKey = "page-motion"
    function UI.applyMotion()
        local viewport = mainFrame and mainFrame:FindFirstChild("ContentViewport")
        local layer = viewport and viewport:FindFirstChild("PageLayer")
        watch(motionKey, nil)
        if layer and prefs.motion then
            local origin = UDim2.fromOffset(0, 0)
            watch(motionKey, layer:GetPropertyChangedSignal("Position"), function()
                if layer.Position ~= origin then layer.Position = origin end
            end)
        end
    end
end

-- 15.2 — Window Management
local function windowTools(parent)
    local nativeLayout = layout and type(layout.Move) == "function" and type(layout.Settle) == "function"
        and type(Window.GetSnap) == "function" and type(Window.Unsnap) == "function"
        and layout.Sidebar and type(layout.Sidebar.Fit) == "function" and screen ~= nil
    local preferred
    local function place()
        if not nativeLayout or not preferred or not running() or layout.Hidden or layout.Minimized
            or layout.Surface or Window:GetSnap() or not mainFrame.Parent then return end
        local area = screen.AbsoluteSize
        if area.X < 20 or area.Y < 20 then return end
        local w = math.min(preferred.w, area.X - 16)
        local h = math.min(preferred.h, area.Y - 16)
        local x = preferred.center and (area.X - w) / 2 or preferred.x
        local y = preferred.center and (area.Y - h) / 2 or preferred.y
        x = math.floor(math.clamp(x, 8, math.max(8, area.X - w - 8)))
        y = math.floor(math.clamp(y, 8, math.max(8, area.Y - h - 8)))
        layout.LayoutWidth, layout.LayoutHeight = w, h
        layout.Sidebar.Fit(w, h)
        layout.Move({X = x, Y = y, W = w, H = h}, false)
    end
    local function position(resetSize)
        if not nativeLayout then
            notify("layout", "Window layout", "Unavailable on this version of Classic Mobile.", true)
            return
        end
        Window:Restore()
        if Window:GetSnap() then Window:Unsnap() end
        layout.Settle()
        preferred = {
            w = resetSize and 615 or mainFrame.Size.X.Offset,
            h = resetSize and 344 or mainFrame.Size.Y.Offset,
            center = not resetSize or (preferred and preferred.center) or false,
            x = mainFrame.Position.X.Offset, y = mainFrame.Position.Y.Offset,
        }
        place()
    end
    if nativeLayout then
        -- Native dragging, resizing and snapping take ownership again immediately.
        for _, name in ipairs({"DragPoint", "ResizeGrip"}) do
            local target = mainFrame:FindFirstChild(name)
            if target then
                watch("manual-" .. name, target.InputBegan, function(input)
                    if input.UserInputType == Enum.UserInputType.Touch
                        or input.UserInputType == Enum.UserInputType.MouseButton1 then preferred = nil end
                end)
            end
        end
        local progress = mainFrame:FindFirstChild("WindowProgress")
        if progress then
            watch("window-motion", progress:GetPropertyChangedSignal("Value"), function()
                if prefs.motion and progress.Value < 1 then
                    registerTask("settle", 0, function() layout.Settle() place() end)
                elseif preferred and progress.Value >= 1 then
                    registerTask("place", 0, place)
                end
            end)
        end
        watch("screen-fit", screen:GetPropertyChangedSignal("AbsoluteSize"), function()
            if preferred then registerTask("place", 0, place) end
        end)
    end

    button(parent, "Minimize Window", "minus", function() Window:Minimize() end)
    button(parent, "Restore Window", "maximize-2", function() Window:Restore() end)
    if nativeLayout then
        button(parent, "Center Window", "crosshair", function() position(false) end)
        button(parent, "Reset Window Size", "rotate-ccw", function() position(true) end)
    else
        row(parent, "Center Window", "Unavailable")
        row(parent, "Reset Window Size", "Unavailable")
    end
    -- The title-bar X is Orion's reversible hide action. This button ends the session.
    button(parent, "Close Window", "x", function()
        if not prefs.confirm then shutdown() return end
        confirm("Close Spider Arm?", "This ends the session and restores local visuals. Minimize instead if you want to return.",
            "Close", function() shutdown() end)
    end)
end

-- 15.3 — One source of truth for shared preferences
do
    local sharedOptions = {
        {"compact", "Compact Mode"}, {"motion", "Reduce Motion"},
        {"status", "Show Status Labels"}, {"descriptions", "Show Descriptions"},
        {"optional", "Show Optional Information"},
    }
    local function quickValues()
        local values = {}
        for _, item in ipairs(sharedOptions) do
            if prefs[item[1]] then table.insert(values, item[2]) end
        end
        return values
    end
    local function applySettings(changes, reset)
        local wasFormat, wasPrecision = prefs.format, prefs.precision
        local wasMotion, wasStatus, wasNotices = prefs.motion, showStatus, showNotifications
        local oldSession, oldPerformance = prefs.session, prefs.performance
        for key, value in pairs(changes) do prefs[key] = value end
        if prefs.format ~= "Full Numbers" then UI.lastFormat = prefs.format end
        showNotifications, showStatus = prefs.notices, prefs.status
        for key, sync in pairs(UI.controls) do
            if key == "full" then sync(prefs.format == "Full Numbers")
            elseif changes[key] ~= nil then sync(prefs[key]) end
        end
        if UI.quick then UI.quick:Set(quickValues(), true) end
        if noticeStack and noticeStack.Parent then noticeStack.Visible = showNotifications end
        if wasMotion ~= prefs.motion then UI.applyMotion() end
        applyVisibility()
        UI.applyStyle(false)
        UI.displays.scale(prefs.scale)
        if UI.displays.master then UI.displays.master(showNotifications and "Enabled" or "Disabled") end
        if prefs.format ~= wasFormat or prefs.precision ~= wasPrecision then
            UI.reformatWins()
            renderTier()
            renderHealth()
            dash.age(formatNumber(Player.AccountAge) .. " days")
        end
        if reset or oldSession ~= prefs.session or oldPerformance ~= prefs.performance or showStatus ~= wasStatus
            or prefs.format ~= wasFormat or prefs.precision ~= wasPrecision then
            renderStats(time())
            syncMetrics()
            UI.drawGraphs(true)
        end
        if reset then return end
        if not wasNotices and showNotifications then notify("alerts", "Interface updated", "Notifications are on.") end
        if showStatus ~= wasStatus then
            notify("status", "Interface updated", showStatus and "Status labels are visible." or "Status labels are hidden.")
        end
    end

    local function preference(parent, name, key)
        local _, sync = toggle(parent, name, prefs[key], function(value)
            applySettings({[key] = value})
        end)
        UI.controls[key] = sync
    end
    local function choice(parent, name, key, options)
        local _, sync = dropdown(parent, name, options, prefs[key], function(value)
            if value ~= prefs[key] then applySettings({[key] = value}) end
        end)
        UI.controls[key] = sync
    end
    if type(Appearance.AddMultiDropdown) == "function" then
        local names = {}
        for _, option in ipairs(sharedOptions) do table.insert(names, option[2]) end
        UI.quick = Appearance:AddMultiDropdown({
            Name = "Shared preferences", Options = names, Default = quickValues(), Placeholder = "None enabled",
            Callback = function(values)
                if not ready or not running() then return end
                local changes = {}
                for _, item in ipairs(sharedOptions) do changes[item[1]] = table.find(values, item[2]) ~= nil end
                applySettings(changes)
            end,
        })
    end
    choice(Appearance, "Interface Transparency", "transparency", {"0%", "5%", "10%", "15%", "20%", "25%"})
    choice(Appearance, "Interface Scale", "scale", {"90%", "95%", "100%", "105%", "110%"})
    description(Appearance, "Content scale", "Scale adjusts text, rows and spacing. Reduce Motion limits window and tab movement and slows graph redraws.")
    button(restoreAppearance, "Restore Default Appearance", "rotate-ccw", function()
        confirm("Restore appearance?", "Restore layout, visibility, motion, tooltips and scale. Game controls stay as they are.", "Restore", function()
            local changed = {}
            for _, item in ipairs(sharedOptions) do changed[item[1]] = defaults[item[1]] end
            for _, key in ipairs({"tips", "scale", "transparency", "session", "performance"}) do
                changed[key] = defaults[key]
            end
            applySettings(changed, true)
            notify("appearance-reset", "Appearance", "Default appearance restored.")
        end)
    end)

    preference(Interface, "Show Notifications", "notices")
    preference(Interface, "Show Status Labels", "status")
    preference(Interface, "Show Tooltips", "tips")
    preference(Interface, "Show Descriptions", "descriptions")
    preference(Interface, "Compact Mode", "compact")
    preference(Interface, "Reduce Motion", "motion")
    preference(Interface, "Show Optional Information", "optional")
    preference(Interface, "Show Session Statistics", "session")
    preference(Interface, "Show Performance Information", "performance")
    local _, syncFull = toggle(Interface, "Show Full Numbers", false, function(value)
        applySettings({format = value and "Full Numbers" or UI.lastFormat})
    end)
    UI.controls.full = syncFull
    preference(Interface, "Confirm Before Closing", "confirm")

    -- 15.4 — Number Formatting
    local formatting = section(Tabs.Settings, "Number Formatting")
    choice(formatting, "Number Format", "format", {"Abbreviated", "Full Numbers", "Scientific Notation"})
    choice(formatting, "Decimal Precision", "precision", {
        "0 Decimal Places", "1 Decimal Place", "2 Decimal Places", "3 Decimal Places",
    })

    local alerts = section(Tabs.Settings, "Notification Settings")
    UI.displays.master = row(alerts, "Notifications", "Enabled", true)
    description(alerts, "Enable notifications", "Use Show Notifications in Interface for the master switch. Information notices follow that switch.")
    choice(alerts, "Notification Duration", "duration", {"2 seconds", "3 seconds", "4 seconds", "5 seconds"})
    preference(alerts, "Show Success Notifications", "Success")
    preference(alerts, "Show Warning Notifications", "Warning")
    preference(alerts, "Show Error Notifications", "Error")

    local reset = section(Tabs.Settings, "Reset Settings")
    button(reset, "Reset Interface Settings", "rotate-ccw", function()
        confirm("Reset interface settings?", "Reset preferences and filters. Keep gameplay, lane, favorites and history.", "Reset", function()
            applySettings(defaults, true)
            UI.resetFilters()
            notify("interface-reset", "Interface settings", "Defaults restored.")
        end)
    end)
    windowTools(section(Tabs.Settings, "Window Management"))
end

-- 15.5 — Script Information
local Info = section(Tabs.Settings, "Script Information")
Info:AddParagraph("Script version  " .. VERSION, "+1 Spider Arm Evolution\nOrion Classic Mobile")
row(Info, "Library Branch", "classic-mobile")
local setTime, timeLabel = row(Info, "Session Duration", "00:00:00", true)
local setFPS, fpsLabel = row(Info, "FPS", EMPTY, true)
local setPing, pingLabel = row(Info, "Ping", EMPTY, true)
if timeLabel then gate(timeLabel.Parent, "session") end
if fpsLabel then gate(fpsLabel.Parent, "performance") end
if pingLabel then gate(pingLabel.Parent, "performance") end
UI.displays.resolution = row(Info, "Screen Resolution", EMPTY)
UI.displays.input = row(Info, "Input Method", EMPTY)

local function reportScreen()
    local size = camera and camera.ViewportSize
    local valid = size and size.X > 0 and size.Y > 0
    local resolution = if valid then tostring(math.floor(size.X)) .. " × " .. math.floor(size.Y) else "Waiting"
    local orientation = if not valid then "Waiting" elseif size.X < size.Y then "Portrait"
        elseif size.X == size.Y then "Square" else "Landscape"
    UI.displays.size(resolution)
    UI.displays.resolution(resolution)
    UI.displays.orientation(orientation)
    UI.displays.theme("Orion Classic Mobile · " .. (OrionLib.SelectedTheme or "Default"))
    UI.displays.scale(prefs.scale)
    if valid then
        local narrow = size.X < 480
        if narrow and UI.narrow ~= true and not Window:IsSidebarCollapsed() then
            UI.autoCollapsed = true
            Window:SetSidebarCollapsed(true)
        elseif not narrow and UI.narrow and UI.autoCollapsed then
            if Window:IsSidebarCollapsed() then Window:SetSidebarCollapsed(false) end
            UI.autoCollapsed = false
        end
        if UI.narrow == nil and narrow then UI.autoCollapsed = true end
        UI.narrow = narrow
    end
end

local function inputChanged(input)
    local name = input and input.Name or ""
    if name == "Touch" then UI.displays.input("Touch")
    elseif name:find("Gamepad", 1, true) then UI.displays.input("Gamepad")
    elseif name == "Keyboard" or name:find("Mouse", 1, true) then UI.displays.input("Keyboard / mouse")
    else UI.displays.input(Input.TouchEnabled and "Touch" or "Keyboard / mouse") end
end

local function updateSession()
    if not running() then return end
    local now = time()
    local dashboardVisible = onScreen(UI.dashboardPage, false)
    if prefs.session and dashboardVisible then renderStats(now) end
    if showStatus and onScreen(timeLabel, false) then setTime(duration(now - startedAt)) end
    if prefs.performance then
        if dashboardVisible then
            for _, name in ipairs({"fps", "avgFPS", "low", "high", "ping", "avgPing"}) do
                dash[name](performanceText(name, (name == "ping" or name == "avgPing") and " ms" or ""))
            end
        end
        if showStatus and onScreen(fpsLabel, false) then
            setFPS(performanceText("fps"))
            setPing(performanceText("ping", " ms"))
        end
    end
end

-- 16 — Notifications
-- 16.1 — Notification History
local historySection = section(Tabs.Settings, "Notification History", true)
local setHistory, historyLabel = row(historySection, "", "No notifications yet.")
local function refreshHistory()
    if not UI.historyDirty or not onScreen(historyLabel, false) then return end
    local lines = {}
    for i = #UI.history, 1, -1 do
        local entry = UI.history[i]
        table.insert(lines, entry.at .. "  ·  " .. entry.category .. "\n" .. entry.title .. "\n" .. entry.message)
    end
    setHistory(#lines > 0 and table.concat(lines, "\n\n") or "No notifications yet.")
    UI.historyDirty = false
end

button(historySection, "Clear History", "trash-2", function()
    table.clear(UI.history)
    UI.historyDirty = true
    refreshHistory()
end)

-- Fixed keys bound the cache. Repeated taps and rapid setting changes don't stack alerts.
local lastNotice, lastAny, lastWarning = {}, -math.huge, -math.huge
local noticeIcon = {Success = "check", Information = "info", Warning = "alert-circle", Error = "x-circle"}
notify = function(key, title, text, warning)
    if not ready or not running() or not showNotifications then return end
    local category = if warning == true then "Warning" elseif type(warning) == "string" then warning else "Success"
    if prefs[category] == false then return end
    local now = os.clock()
    if now - (lastNotice[key] or -math.huge) < 2 then return end
    local urgent = category == "Warning" or category == "Error"
    if urgent then
        if now - lastWarning < 0.8 then return end
    elseif now - lastAny < 1.2 then
        return
    end
    -- Custom controller messages can contain private details. Never log them.
    local message = if key:sub(1, 9) == "rejected-" then "The controller declined the action." else singleLine(text)
    local last = UI.history[#UI.history]
    if last and last.title == title and last.message == message and last.category == category
        and now - last.clock < 6 then return end
    if urgent then lastWarning = now end
    lastNotice[key], lastAny = now, now
    if #UI.history == 20 then table.remove(UI.history, 1) end
    table.insert(UI.history, {
        title = title, message = message, category = category, at = duration(time() - startedAt), clock = now,
    })
    UI.historyDirty = true
    refreshHistory()
    OrionLib:MakeNotification({
        Name = title,
        Content = escape(text),
        Image = icon(noticeIcon[category]),
        Time = tonumber(prefs.duration:match("%d+")) or 3,
    })
end

-- 17 — Connection Management
if noticeStack then
    -- The native toast animation destroys its card but leaves the outer slot.
    local function watchSlot(slot)
        if not slot:IsA("Frame") or slot == loadingCard then return end
        watch(slot, slot.ChildRemoved, function()
            watch(slot, nil)
            registerTask(slot, 0, function()
                if slot.Parent == noticeStack and #slot:GetChildren() == 0 then
                    slot:Destroy()
                end
            end)
        end)
    end
    watch("notice-slot", noticeStack.ChildAdded, watchSlot)
    for _, slot in ipairs(noticeStack:GetChildren()) do watchSlot(slot) end
end
watch("stat-added", Player.DescendantAdded, onChange)
watch("stat-removing", Player.DescendantRemoving, onChange)
watch("character-added", Player.CharacterAdded, bindCharacter)
watch("character-removing", Player.CharacterRemoving, function(character)
    if character == tierCharacter then bindCharacter(nil) end
end)
bindCharacter(Player.Character or workspace:FindFirstChild(Player.Name))

-- 17.1 — One sampler for all four graphs and both numeric readouts
-- Measure frames only when the Settings readout is on screen. Refresh text once a second.
-- In 1.1.0 the Dashboard also needs session-wide samples. Only visible pages
-- repaint. Time continues to advance during minimize and reversible hide.
local function countFrames()
    local frames, elapsed = 0, 0
    return function(dt)
        if not finite(dt) or dt <= 0 then return end
        frames, elapsed = frames + 1, elapsed + dt
        if elapsed < 1 then return end
        measure(frames, elapsed)
        frames, elapsed = 0, 0
        UI.sample(time())
        if onScreen(UI.dashboardPage, false) or onScreen(UI.settingsPage, false) then
            updateSession()
            UI.drawGraphs(false)
        end
    end
end

syncMetrics = function()
    if not ready or not running() then return end
    if not connections.frames then watch("frames", RunService.RenderStepped, countFrames()) end
    updateSession()
    refreshHistory()
    UI.drawGraphs(false)
end

local function observeVisibility(object)
    if not object or metricsParents[object] then return end
    metricsParents[object] = true
    watch(object, object:GetPropertyChangedSignal("Visible"), syncMetrics)
end

local ancestor = timeLabel and timeLabel.Parent
while ancestor and ancestor:IsA("GuiObject") do
    observeVisibility(ancestor)
    if ancestor:IsA("ScrollingFrame") then UI.settingsPage = ancestor end
    if ancestor.Name == "MainWindow" then break end
    ancestor = ancestor.Parent
end
UI.dashboardPage = UI.sections[session] and UI.sections[session].Parent
observeVisibility(UI.dashboardPage)
if historyLabel then observeVisibility(historyLabel.Parent.Parent) end
if UI.dashboardPage then
    watch("plot-scroll", UI.dashboardPage:GetPropertyChangedSignal("CanvasPosition"), function()
        if not prefs.session or UI.pending.plot then return end
        registerTask("plot", 0.12, function() UI.drawGraphs(false) end)
    end)
end

-- 17.2 — Rotation, safe areas and keyboard / pointer changes
local function bindCamera()
    camera = workspace.CurrentCamera
    watch("viewport", camera and camera:GetPropertyChangedSignal("ViewportSize"), reportScreen)
    reportScreen()
end
watch("camera", workspace:GetPropertyChangedSignal("CurrentCamera"), bindCamera)
watch("input", Input.LastInputTypeChanged, inputChanged)
bindCamera()
inputChanged(Input:GetLastInputType())
if mainFrame then
    local viewport = mainFrame:FindFirstChild("ContentViewport")
    if viewport then
        watch("content-width", viewport:GetPropertyChangedSignal("AbsoluteSize"), function()
            registerTask("layout", 0.12, function()
                UI.applyStyle(false)
                UI.drawGraphs(true)
            end)
        end)
    end
    -- The loader has already preloaded the bundled set. Recheck only our six
    -- sidebar assets once, after allowing cached images to reach the renderer.
    registerTask("tab-icons", 3, function()
        for name, tabButton in pairs(UI.tabButtons) do
            local image = tabButton:FindFirstChild("Ico")
            if image and image:IsA("ImageLabel") and image.IsLoaded == false then
                image.Image = name == "Settings" and "rbxassetid://4384403532" or "rbxassetid://4483345998"
            end
        end
    end)
    local tip = mainFrame:FindFirstChild("TabTooltip")
    if tip then
        watch("tooltip", tip:GetPropertyChangedSignal("Visible"), function()
            if not prefs.tips and tip.Visible then tip.Visible = false end
        end)
    end
end

-- 18 — Cleanup
-- Orion also invokes this when another instance replaces its ScreenGui.
cleanup = function()
    if closed then return end
    closed, ready = true, false
    for _, connection in pairs(connections) do connection:Disconnect() end
    table.clear(connections)
    if clicking then action("AutoClick", "Auto Click", false, cps) end
    if autoWin then action("AutoWin", "Auto Win", false, wps, selectedWorld, selectedLane) end
    if enabled then action("Battle", "Battle settings", mode, false, needsHeal) end
    resetTier()
    restoreEffects()
    unblockClickUI()
    if Callbacks.OnClose then action("OnClose", "Close") end
    table.clear(statusFrames)
    table.clear(metricsParents)
    table.clear(statBinders)
    table.clear(lastNotice)
    for _, thread in pairs(UI.pending) do pcall(task.cancel, thread) end
    table.clear(UI.pending)
    if closePrompt and closePrompt:IsOpen() then closePrompt:Destroy() end
    UI.restoreStyle()
    UI.clearLanes()
    for _, graph in ipairs(UI.graphs) do
        if not graph.handle.Dead and graph.handle.Frame.Parent then graph.handle:Destroy() end
    end
    for _, field in ipairs({
        "history", "recent", "archive", "metrics", "graphs", "baseline", "stats", "errors", "controls",
        "sections", "gates", "cards", "optionFrames", "tabButtons", "fields", "displays",
    }) do table.clear(UI[field]) end
    table.clear(dash)
    UI.quick, UI.dashboardPage, UI.settingsPage = nil, nil, nil
    tierCharacter, tierValue, armsValue, humanoid, closePrompt = nil, nil, nil, nil, nil
    tag, layout, mainFrame, camera, loadingCard = nil, nil, nil, nil, nil
    if type(shared) == "table" and not table.isfrozen(shared) and shared.SpiderArmClassicShutdown == shutdown then
        shared.SpiderArmClassicShutdown = nil
    end
end
table.insert(OrionLib.Connections, {Disconnect = cleanup})

shutdown = function()
    if not running() then return end
    cleanup()
    -- Orion animates a toast after a wait. Let already-started animations finish
    -- offscreen, so they never try to tween children of a destroyed card.
    if noticeStack and noticeStack.Parent == screen and PlayerGui then
        local retiring = noticeStack
        retiring.Visible = false
        retiring.Parent = PlayerGui
        task.delay(6.5, function()
            if retiring.Parent == PlayerGui then retiring:Destroy() end
        end)
    end
    OrionLib:Destroy()
    noticeStack, screen = nil, nil
end

-- 19 — Final Initialization
if not running() then
    cleanup()
    return
end
UI.collect()
UI.applyStyle(true)
applyVisibility()
dash.age(formatNumber(Player.AccountAge) .. " days")
UI.renderSelection()
OrionLib:Init()
Window:Focus()
ready = true
if type(shared) == "table" and not table.isfrozen(shared) then shared.SpiderArmClassicShutdown = shutdown end
syncMetrics()
notify("loaded", "Spider Arm Evolution", "Interface loaded successfully.")
