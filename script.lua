--[[
	DJ Hub - Overload v4 (Luau / Roblox Lua)
	Put this in a LocalScript inside StarterPlayer > StarterPlayerScripts
	Open/close: RightShift, the X, or the small "DJ" button.
	Fly on/off: G     Aim on/off: H     (change in Settings)

	Tabs
	  Scripts  - fly to a player or to animals, follow modes, orbit, noclip
	  Visuals  - ESP with adjustable max distance and animal type
	  Aim      - head tracking, lead/prediction, aim at selected animals
	  Settings - speeds, hotkeys, animal name source

	Animals (Scripts tab > Groups):
	  Animals = what each player is (read from the player's Animal/Species/Creature
	            attribute or value, then team name, then character name)
	  Teams   = the game's Teams
	  NPCs    = animal models standing in the world, grouped by name
	  Click one or more to select them (or "All"). Fly and Aim then use them.
]]

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Teams = game:GetService("Teams")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

------------------------------------------------------------------
-- STATE
------------------------------------------------------------------
local state = {
	-- fly / target
	flyEnabled = false,
	speed = 60,
	height = 8,
	followMode = "Above",  -- "Above", "Behind", "Orbit"
	orbitRadius = 12,
	orbitSpeed = 1.5,
	behindDistance = 10,
	lookAtTarget = true,
	autoRetarget = true,
	ignoreFriends = false,
	mode = "player",       -- "player" or "group"
	targetPlayer = nil,
	selectedGroups = {},   -- set of "Source:Name" keys, e.g. "Animals:Cat"
	groupSource = "Animals", -- "Animals", "Teams", "NPCs"
	lockedMember = nil,
	startCFrame = nil,
	returning = false,
	searchText = "",
	speciesKey = "",       -- optional exact attribute/value name that holds the animal
	-- misc
	noclip = false,
	-- esp
	esp = false,
	espNames = true,
	espDistance = true,
	espHealth = true,
	espSpecies = true,
	espTeamColors = true,
	espMaxDist = 1000,
	-- keys
	menuKey = Enum.KeyCode.RightShift,
	flyKey = Enum.KeyCode.G,
	aimKey = Enum.KeyCode.H,
	-- aim
	aimEnabled = false,
	aimHold = true,
	aimTargetMode = "Crosshair", -- "Crosshair", "Closest", "LowHP", "Selected"
	aimPart = "Head",
	aimSmooth = 0.3,
	aimFOV = 200,
	aimMaxDist = 1000,
	aimPrediction = 0.15,   -- seconds to lead a moving target
	aimProjSpeed = 0,       -- studs/sec of your projectile (0 = off)
	aimShowFOV = true,
	aimWallCheck = true,
	aimTeamCheck = false,
	aimOnlySelected = false,
}

local SPEEDS = { Slow = 25, Medium = 60, Fast = 150 }
local ACCENT = Color3.fromRGB(255, 105, 200)
local BG = Color3.fromRGB(20, 12, 32)
local PANEL = Color3.fromRGB(34, 22, 52)

------------------------------------------------------------------
-- UI HELPERS
------------------------------------------------------------------
local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 8)
	c.Parent = obj
	return c
end

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end

local function button(parent, text, pos, size, callback)
	local b = make("TextButton", {
		Text = text, Position = pos, Size = size,
		BackgroundColor3 = PANEL, TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamMedium, TextSize = 14, AutoButtonColor = true,
	}, parent)
	corner(b, 6)
	if callback then b.MouseButton1Click:Connect(callback) end
	return b
end

local function label(parent, text, pos, size, textSize)
	return make("TextLabel", {
		Text = text, Position = pos, Size = size, BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Gotham,
		TextSize = textSize or 14, TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
end

-- toggle: returns the button and a setter (setter also fires the callback)
local function toggle(parent, name, pos, size, initial, callback)
	local value = initial
	local b
	local function refresh()
		b.Text = name .. ": " .. (value and "ON" or "OFF")
		b.BackgroundColor3 = value and ACCENT or PANEL
	end
	local function set(v)
		value = v
		refresh()
		callback(value)
	end
	b = button(parent, "", pos, size, function() set(not value) end)
	refresh()
	return b, set, function() return value end
end

-- labelled number box: returns the TextBox
local function numberBox(parent, name, initial, minV, maxV, pos, size, callback)
	local holder = make("Frame", { Position = pos, Size = size, BackgroundTransparency = 1 }, parent)
	label(holder, name, UDim2.new(0, 0, 0, 0), UDim2.new(0.6, 0, 1, 0), 13)
	local last = initial
	local box = make("TextBox", {
		Text = tostring(initial), Position = UDim2.new(0.6, 0, 0, 0), Size = UDim2.new(0.4, 0, 1, 0),
		BackgroundColor3 = PANEL, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Gotham,
		TextSize = 14, ClearTextOnFocus = false,
	}, holder)
	corner(box, 6)
	box.FocusLost:Connect(function()
		local n = tonumber(box.Text)
		if n then
			n = math.clamp(n, minV, maxV)
			last = n
			callback(n)
		end
		box.Text = tostring(last)
	end)
	return box
end

------------------------------------------------------------------
-- MAIN GUI
------------------------------------------------------------------
local gui = make("ScreenGui", {
	Name = "DJHubOverload", ResetOnSpawn = false, IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

local main = make("Frame", {
	Size = UDim2.fromOffset(580, 400),
	Position = UDim2.new(0.5, -290, 0.5, -200),
	BackgroundColor3 = BG, BorderSizePixel = 0,
}, gui)
corner(main, 12)
make("UIStroke", { Color = ACCENT, Thickness = 2 }, main)

local titleBar = make("Frame", {
	Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = PANEL, BorderSizePixel = 0,
}, main)
corner(titleBar, 12)
label(titleBar, "  DJ Hub  -  Overload v4", UDim2.new(0, 0, 0, 0), UDim2.new(1, -40, 1, 0), 16).Font = Enum.Font.GothamBold

local closeBtn = button(titleBar, "X", UDim2.new(1, -34, 0, 4), UDim2.fromOffset(28, 28))
closeBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 90)

local openBtn = make("TextButton", {
	Text = "DJ", Size = UDim2.fromOffset(46, 46), Position = UDim2.new(0, 12, 0.5, -23),
	BackgroundColor3 = ACCENT, TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold, TextSize = 18, Visible = false,
}, gui)
corner(openBtn, 23)

local function setMenu(open)
	main.Visible = open
	openBtn.Visible = not open
end
closeBtn.MouseButton1Click:Connect(function() setMenu(false) end)
openBtn.MouseButton1Click:Connect(function() setMenu(true) end)

-- dragging
do
	local dragging, dragStart, startPos
	titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = main.Position
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - dragStart
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
				startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

-- tabs
local tabBar = make("Frame", {
	Position = UDim2.new(0, 10, 0, 44), Size = UDim2.new(1, -20, 0, 30), BackgroundTransparency = 1,
}, main)
local pages, tabButtons = {}, {}

local function showTab(name)
	for n, p in pairs(pages) do p.Visible = (n == name) end
	for n, b in pairs(tabButtons) do b.BackgroundColor3 = (n == name) and ACCENT or PANEL end
end

local function newTab(name, index)
	tabButtons[name] = button(tabBar, name, UDim2.new(0, (index - 1) * 110, 0, 0), UDim2.fromOffset(104, 30),
		function() showTab(name) end)
	local page = make("Frame", {
		Position = UDim2.new(0, 10, 0, 82), Size = UDim2.new(1, -20, 1, -92),
		BackgroundTransparency = 1, Visible = false,
	}, main)
	pages[name] = page
	return page
end

local scriptsPage = newTab("Scripts", 1)
local visualsPage = newTab("Visuals", 2)
local aimPage = newTab("Aim", 3)
local settingsPage = newTab("Settings", 4)

------------------------------------------------------------------
-- ENTITY HELPERS (an "entity" is a Player or an NPC Model)
------------------------------------------------------------------
local function isPlayer(e)
	return typeof(e) == "Instance" and e:IsA("Player")
end

local function charOf(e)
	if typeof(e) ~= "Instance" then return nil end
	if e:IsA("Player") then return e.Character end
	return e
end

local function getHRP(e)
	local char = charOf(e)
	if not char then return nil end
	return char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart or char:FindFirstChildWhichIsA("BasePart")
end

local function isAlive(e)
	local char = charOf(e)
	if not char or not char.Parent then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health <= 0 then return false end
	return getHRP(e) ~= nil
end

local function nameOf(e)
	return isPlayer(e) and e.DisplayName or e.Name
end

local function distanceTo(e)
	local a, b = getHRP(player), getHRP(e)
	if a and b then return (a.Position - b.Position).Magnitude end
	return math.huge
end

-- friends cache (IsFriendsWith yields, so it runs in the background)
local friendCache = {}
local function cacheFriend(plr)
	if plr == player then return end
	task.spawn(function()
		local ok, res = pcall(function() return player:IsFriendsWith(plr.UserId) end)
		friendCache[plr] = ok and res or false
	end)
end
for _, p in ipairs(Players:GetPlayers()) do cacheFriend(p) end
Players.PlayerAdded:Connect(cacheFriend)

local function validTarget(e)
	if e == nil or e == player or not isAlive(e) then return false end
	if state.ignoreFriends and isPlayer(e) and friendCache[e] then return false end
	return true
end

local function nearestOf(list)
	local best, bestDist
	for _, e in ipairs(list) do
		if validTarget(e) then
			local d = distanceTo(e)
			if not bestDist or d < bestDist then best, bestDist = e, d end
		end
	end
	return best
end

------------------------------------------------------------------
-- ANIMALS / GROUPS
------------------------------------------------------------------
local SPECIES_WORDS = { "animal", "species", "creature", "pet", "morph", "form", "race", "class", "type", "skin", "character", "role" }

local function wordPriority(name)
	local l = name:lower()
	for i, w in ipairs(SPECIES_WORDS) do
		if l:find(w, 1, true) then return i end
	end
	return nil
end

-- looks through attributes and StringValues (one folder deep, e.g. leaderstats/Data)
local function readSpeciesFrom(inst)
	if state.speciesKey ~= "" then
		local a = inst:GetAttribute(state.speciesKey)
		if a ~= nil then return tostring(a) end
		local c = inst:FindFirstChild(state.speciesKey, true)
		if c and c:IsA("ValueBase") then return tostring(c.Value) end
		return nil
	end

	local bestVal, bestP
	local function consider(name, val)
		if type(val) == "string" and val ~= "" then
			local p = wordPriority(name)
			if p and (not bestP or p < bestP) then bestVal, bestP = val, p end
		end
	end
	for n, v in pairs(inst:GetAttributes()) do consider(n, v) end
	for _, c in ipairs(inst:GetChildren()) do
		if c:IsA("StringValue") then
			consider(c.Name, c.Value)
		elseif c:IsA("Folder") or c:IsA("Configuration") then
			for _, d in ipairs(c:GetChildren()) do
				if d:IsA("StringValue") then consider(d.Name, d.Value) end
			end
		end
	end
	return bestVal
end

local function detectSpecies(plr)
	local s = readSpeciesFrom(plr)
	if not s and plr.Character then s = readSpeciesFrom(plr.Character) end
	if s then return s end
	if state.speciesKey == "" then
		if plr.Team then return plr.Team.Name end
		local char = plr.Character
		if char and char.Name ~= plr.Name and char.Name ~= plr.DisplayName then return char.Name end
	end
	return nil
end

local speciesCache = {}
local function refreshSpecies()
	for _, p in ipairs(Players:GetPlayers()) do
		local ok, s = pcall(detectSpecies, p)
		speciesCache[p] = (ok and s) or "Unknown"
	end
end
refreshSpecies()
Players.PlayerRemoving:Connect(function(p) speciesCache[p] = nil end)

-- NPC animals standing in the world, grouped by model name
local npcByName = {}
local function refreshNPCs()
	local found = {}
	for _, inst in ipairs(workspace:GetDescendants()) do
		if inst:IsA("Model")
			and (inst:FindFirstChildOfClass("Humanoid") or inst:FindFirstChildOfClass("AnimationController")) then
			local skip = Players:GetPlayerFromCharacter(inst) ~= nil
			if not skip then
				local anc = inst:FindFirstAncestorOfClass("Model")
				if anc and (Players:GetPlayerFromCharacter(anc) or anc:FindFirstChildOfClass("Humanoid")) then
					skip = true
				end
			end
			if not skip then
				found[inst.Name] = found[inst.Name] or {}
				table.insert(found[inst.Name], inst)
			end
		end
	end
	npcByName = found
end

local function keyOf(source, name) return source .. ":" .. name end
local function parseKey(key) return key:match("^(%a+):(.+)$") end

local function selectedCount()
	local n = 0
	for _ in pairs(state.selectedGroups) do n += 1 end
	return n
end

local function needNPCs()
	if state.groupSource == "NPCs" then return true end
	for key in pairs(state.selectedGroups) do
		if key:sub(1, 5) == "NPCs:" then return true end
	end
	return false
end
task.spawn(function()
	while task.wait(3) do
		if needNPCs() then pcall(refreshNPCs) end
	end
end)
task.spawn(function()
	while task.wait(1) do refreshSpecies() end
end)

-- list of {name, count} for one source
local function catalog(source)
	local counts = {}
	if source == "Teams" then
		for _, t in ipairs(Teams:GetTeams()) do
			local n = 0
			for _, p in ipairs(t:GetPlayers()) do if p ~= player then n += 1 end end
			counts[t.Name] = n
		end
	elseif source == "Animals" then
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= player then
				local s = speciesCache[p] or "Unknown"
				counts[s] = (counts[s] or 0) + 1
			end
		end
	else
		for n, list in pairs(npcByName) do counts[n] = #list end
	end
	local arr = {}
	for n, c in pairs(counts) do table.insert(arr, { name = n, count = c }) end
	table.sort(arr, function(a, b) return a.name:lower() < b.name:lower() end)
	return arr
end

local function membersOf(source, name, out, seen)
	local function add(e)
		if not seen[e] then
			seen[e] = true
			table.insert(out, e)
		end
	end
	if source == "Teams" then
		local t = Teams:FindFirstChild(name)
		if t then
			for _, p in ipairs(t:GetPlayers()) do add(p) end
		end
	elseif source == "Animals" then
		for _, p in ipairs(Players:GetPlayers()) do
			if (speciesCache[p] or "Unknown") == name then add(p) end
		end
	else
		for _, m in ipairs(npcByName[name] or {}) do add(m) end
	end
end

-- everything in the selected groups (cached for a moment so it is cheap per frame)
local memberCache = { t = 0, list = {} }
local function invalidateMembers() memberCache.t = 0 end
local function getGroupMembers()
	local now = os.clock()
	if now - memberCache.t < 0.25 then return memberCache.list end
	local out, seen = {}, {}
	for key in pairs(state.selectedGroups) do
		local source, name = parseKey(key)
		if source then membersOf(source, name, out, seen) end
	end
	local valid = {}
	for _, e in ipairs(out) do
		if validTarget(e) then table.insert(valid, e) end
	end
	memberCache.t, memberCache.list = now, valid
	return valid
end

local function selectedNames()
	local names = {}
	for key in pairs(state.selectedGroups) do
		local _, n = parseKey(key)
		if n then table.insert(names, n) end
	end
	table.sort(names)
	return names
end

------------------------------------------------------------------
-- SCRIPTS TAB
------------------------------------------------------------------
local controls = make("ScrollingFrame", {
	Size = UDim2.new(0, 250, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 4, CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, scriptsPage)
make("UIListLayout", { Padding = UDim.new(0, 5) }, controls)

local ROW = UDim2.new(1, -8, 0, 30)
local POS = UDim2.new()

local statusLabel = label(controls, "Target: none", POS, UDim2.new(1, -8, 0, 36), 13)
statusLabel.TextColor3 = ACCENT
statusLabel.TextWrapped = true

local function updateStatus()
	local text = "Target: none"
	if state.mode == "player" and state.targetPlayer then
		text = "Target: " .. nameOf(state.targetPlayer)
	elseif state.mode == "group" and selectedCount() > 0 then
		local names = selectedNames()
		local shown = table.concat(names, ", ", 1, math.min(#names, 3))
		if #names > 3 then shown ..= " +" .. (#names - 3) end
		text = "Animals: " .. shown
		if state.lockedMember then
			text ..= " > " .. nameOf(state.lockedMember)
		else
			text ..= " (nearest)"
		end
	end
	statusLabel.Text = text
end

local flyBtn, setFly = toggle(controls, "Fly to target", POS, ROW, false, function(v)
	state.flyEnabled = v
	if v then
		state.returning = false
		local hrp = getHRP(player)
		if hrp then state.startCFrame = hrp.CFrame end
	end
end)

label(controls, "Speed", POS, UDim2.new(1, -8, 0, 16), 13)
local speedRow = make("Frame", { Size = UDim2.new(1, -8, 0, 28), BackgroundTransparency = 1 }, controls)
local speedButtons = {}
local function refreshSpeedButtons()
	for name, b in pairs(speedButtons) do
		b.BackgroundColor3 = (SPEEDS[name] == state.speed) and ACCENT or PANEL
	end
end
for idx, name in ipairs({ "Slow", "Medium", "Fast" }) do
	speedButtons[name] = button(speedRow, name, UDim2.new(0, (idx - 1) * 78, 0, 0), UDim2.fromOffset(72, 28), function()
		state.speed = SPEEDS[name]
		refreshSpeedButtons()
	end)
end
refreshSpeedButtons()

label(controls, "Follow mode", POS, UDim2.new(1, -8, 0, 16), 13)
local modeRow = make("Frame", { Size = UDim2.new(1, -8, 0, 28), BackgroundTransparency = 1 }, controls)
local modeButtons = {}
local function refreshModeButtons()
	for name, b in pairs(modeButtons) do
		b.BackgroundColor3 = (state.followMode == name) and ACCENT or PANEL
	end
end
for idx, name in ipairs({ "Above", "Behind", "Orbit" }) do
	modeButtons[name] = button(modeRow, name, UDim2.new(0, (idx - 1) * 78, 0, 0), UDim2.fromOffset(72, 28), function()
		state.followMode = name
		refreshModeButtons()
	end)
end
refreshModeButtons()

numberBox(controls, "Height above", state.height, -50, 150, POS, UDim2.new(1, -8, 0, 28), function(n) state.height = n end)
numberBox(controls, "Orbit radius", state.orbitRadius, 3, 100, POS, UDim2.new(1, -8, 0, 28), function(n) state.orbitRadius = n end)
numberBox(controls, "Orbit speed", state.orbitSpeed, 0.1, 10, POS, UDim2.new(1, -8, 0, 28), function(n) state.orbitSpeed = n end)
numberBox(controls, "Behind dist", state.behindDistance, 3, 100, POS, UDim2.new(1, -8, 0, 28), function(n) state.behindDistance = n end)

toggle(controls, "Look at target", POS, ROW, state.lookAtTarget, function(v) state.lookAtTarget = v end)
toggle(controls, "Auto retarget", POS, ROW, state.autoRetarget, function(v) state.autoRetarget = v end)
toggle(controls, "Ignore friends", POS, ROW, state.ignoreFriends, function(v) state.ignoreFriends = v end)
toggle(controls, "Noclip", POS, ROW, false, function(v) state.noclip = v end)

local refreshPlayers, refreshGroups -- defined with the lists below

button(controls, "Target nearest player", POS, ROW, function()
	local p = nearestOf(Players:GetPlayers())
	if p then
		state.mode, state.targetPlayer, state.selectedGroups, state.lockedMember = "player", p, {}, nil
		invalidateMembers()
		updateStatus()
		refreshPlayers()
		refreshGroups()
	end
end)

local cycleRow = make("Frame", { Size = UDim2.new(1, -8, 0, 28), BackgroundTransparency = 1 }, controls)
local function cycleMember(dir)
	if state.mode ~= "group" then return end
	local members = getGroupMembers()
	if #members == 0 then return end
	local idx = 0
	for k, e in ipairs(members) do
		if e == state.lockedMember then idx = k end
	end
	local nextIdx = ((idx - 1 + dir) % #members) + 1
	state.lockedMember = members[nextIdx]
	updateStatus()
end
button(cycleRow, "< Prev", UDim2.new(0, 0, 0, 0), UDim2.fromOffset(72, 28), function() cycleMember(-1) end)
button(cycleRow, "Next >", UDim2.new(0, 78, 0, 0), UDim2.fromOffset(72, 28), function() cycleMember(1) end)
button(cycleRow, "Unlock", UDim2.new(0, 156, 0, 0), UDim2.fromOffset(72, 28), function()
	state.lockedMember = nil
	updateStatus()
end)

button(controls, "Return to start spot", POS, ROW, function()
	if state.startCFrame then
		setFly(false)
		state.returning = true
	end
end)

button(controls, "Clear target", POS, ROW, function()
	state.targetPlayer, state.selectedGroups, state.lockedMember = nil, {}, nil
	invalidateMembers()
	updateStatus()
	refreshPlayers()
	refreshGroups()
end)

-- right side: players / groups lists
local listArea = make("Frame", {
	Position = UDim2.new(0, 258, 0, 0), Size = UDim2.new(1, -258, 1, 0), BackgroundTransparency = 1,
}, scriptsPage)

local playersTabBtn = button(listArea, "Players", UDim2.new(0, 0, 0, 0), UDim2.new(0.5, -3, 0, 28))
local groupsTabBtn = button(listArea, "Animals", UDim2.new(0.5, 3, 0, 0), UDim2.new(0.5, -3, 0, 28))

local searchBox = make("TextBox", {
	PlaceholderText = "Search players...", Text = "", Position = UDim2.new(0, 0, 0, 34),
	Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = PANEL, TextColor3 = Color3.new(1, 1, 1),
	PlaceholderColor3 = Color3.fromRGB(150, 150, 150), Font = Enum.Font.Gotham, TextSize = 13,
	ClearTextOnFocus = false,
}, listArea)
corner(searchBox, 6)

local sourceRow = make("Frame", {
	Position = UDim2.new(0, 0, 0, 34), Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Visible = false,
}, listArea)
local sourceBtns = {}
local function refreshSourceButtons()
	for n, b in pairs(sourceBtns) do
		b.BackgroundColor3 = (state.groupSource == n) and ACCENT or PANEL
	end
end

local function newList()
	local l = make("ScrollingFrame", {
		Position = UDim2.new(0, 0, 0, 66), Size = UDim2.new(1, 0, 1, -66),
		BackgroundColor3 = PANEL, BorderSizePixel = 0, ScrollBarThickness = 4,
		CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, listArea)
	corner(l, 8)
	make("UIListLayout", { Padding = UDim.new(0, 4) }, l)
	make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, l)
	return l
end
local playerList, groupList = newList(), newList()

local function showList(which)
	playerList.Visible = (which == "player")
	groupList.Visible = (which == "group")
	searchBox.Visible = (which == "player")
	sourceRow.Visible = (which == "group")
	playersTabBtn.BackgroundColor3 = (which == "player") and ACCENT or PANEL
	groupsTabBtn.BackgroundColor3 = (which == "group") and ACCENT or PANEL
end
playersTabBtn.MouseButton1Click:Connect(function() showList("player") end)
groupsTabBtn.MouseButton1Click:Connect(function()
	showList("group")
	if needNPCs() then
		task.spawn(function()
			pcall(refreshNPCs)
			refreshGroups()
		end)
	end
end)

local function clearList(list)
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
end

local function onGroupsChanged()
	if selectedCount() > 0 then
		state.mode = "group"
		state.targetPlayer = nil
	elseif state.mode == "group" then
		state.mode = "player"
	end
	state.lockedMember = nil
	invalidateMembers()
	updateStatus()
	refreshGroups()
	refreshPlayers()
end

function refreshPlayers()
	clearList(playerList)
	local entries = {}
	local q = state.searchText:lower()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player then
			if q == "" or p.Name:lower():find(q, 1, true) or p.DisplayName:lower():find(q, 1, true) then
				table.insert(entries, p)
			end
		end
	end
	table.sort(entries, function(a, b) return distanceTo(a) < distanceTo(b) end)

	for _, p in ipairs(entries) do
		local d = distanceTo(p)
		local dText = (d == math.huge) and "?" or tostring(math.floor(d))
		local friendTag = friendCache[p] and " [friend]" or ""
		local b = make("TextButton", {
			Text = p.DisplayName .. " (" .. (speciesCache[p] or "?") .. ")" .. friendTag .. " - " .. dText,
			Size = UDim2.new(1, -4, 0, 28), BackgroundColor3 = BG,
			TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Gotham, TextSize = 12,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, playerList)
		corner(b, 6)
		if state.targetPlayer == p then b.BackgroundColor3 = ACCENT end
		b.MouseButton1Click:Connect(function()
			state.mode, state.targetPlayer, state.selectedGroups, state.lockedMember = "player", p, {}, nil
			invalidateMembers()
			updateStatus()
			refreshPlayers()
			refreshGroups()
		end)
	end
end

function refreshGroups()
	clearList(groupList)
	local source = state.groupSource
	local arr = catalog(source)

	if #arr == 0 then
		local hint = ({
			Animals = "No animals found. If your animals are stored under a custom name, type it in Settings.",
			Teams = "No teams in this game.",
			NPCs = "No NPC animals found in the world.",
		})[source]
		local l = make("TextLabel", {
			Text = hint, Size = UDim2.new(1, -4, 0, 60), BackgroundTransparency = 1,
			TextColor3 = Color3.fromRGB(190, 170, 215), Font = Enum.Font.Gotham, TextSize = 12,
			TextWrapped = true,
		}, groupList)
		return
	end

	local allSelected = true
	for _, g in ipairs(arr) do
		if not state.selectedGroups[keyOf(source, g.name)] then allSelected = false end
	end

	local allBtn = make("TextButton", {
		Text = "* All " .. source:lower() .. " (" .. #arr .. ")",
		Size = UDim2.new(1, -4, 0, 28), BackgroundColor3 = allSelected and ACCENT or BG,
		TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 13,
	}, groupList)
	corner(allBtn, 6)
	allBtn.MouseButton1Click:Connect(function()
		for _, g in ipairs(arr) do
			state.selectedGroups[keyOf(source, g.name)] = (not allSelected) or nil
		end
		onGroupsChanged()
	end)

	for _, g in ipairs(arr) do
		local key = keyOf(source, g.name)
		local selected = state.selectedGroups[key] == true
		local b = make("TextButton", {
			Text = g.name .. "  (" .. g.count .. ")",
			Size = UDim2.new(1, -4, 0, 28), BackgroundColor3 = selected and ACCENT or BG,
			TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamMedium, TextSize = 13,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, groupList)
		corner(b, 6)
		b.MouseButton1Click:Connect(function()
			if state.selectedGroups[key] then
				state.selectedGroups[key] = nil
			else
				state.selectedGroups[key] = true
			end
			onGroupsChanged()
		end)
	end
end

for i, n in ipairs({ "Animals", "Teams", "NPCs" }) do
	sourceBtns[n] = button(sourceRow, n, UDim2.new((i - 1) / 3, 0, 0, 0), UDim2.new(1 / 3, -3, 1, 0), function()
		state.groupSource = n
		refreshSourceButtons()
		if n == "NPCs" then
			task.spawn(function()
				pcall(refreshNPCs)
				refreshGroups()
			end)
		end
		refreshGroups()
	end)
end
refreshSourceButtons()
showList("player")

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	state.searchText = searchBox.Text
	refreshPlayers()
end)
Players.PlayerAdded:Connect(function()
	task.defer(refreshPlayers)
	task.defer(refreshGroups)
end)
Players.PlayerRemoving:Connect(function(p)
	if state.targetPlayer == p then
		state.targetPlayer = nil
		updateStatus()
	end
	invalidateMembers()
	task.defer(refreshPlayers)
	task.defer(refreshGroups)
end)
task.spawn(function()
	while task.wait(2) do
		if main.Visible then
			refreshPlayers()
			refreshGroups()
		end
	end
end)
refreshPlayers()
refreshGroups()

------------------------------------------------------------------
-- FLY-TO / FOLLOW LOGIC
------------------------------------------------------------------
local function resolveTarget()
	if state.mode == "player" then
		if validTarget(state.targetPlayer) then return state.targetPlayer end
		if state.autoRetarget and state.targetPlayer then
			local p = nearestOf(Players:GetPlayers())
			if p then
				state.targetPlayer = p
				updateStatus()
				return p
			end
		end
		return nil
	end

	if state.mode == "group" then
		local list = getGroupMembers()
		local locked = state.lockedMember
		if locked and validTarget(locked) then
			for _, e in ipairs(list) do
				if e == locked then return locked end
			end
		end
		state.lockedMember = nil
		return nearestOf(list)
	end
	return nil
end

local orbitAngle = 0

local function moveToward(myHRP, goal, dt, faceTarget)
	local delta = goal - myHRP.Position
	local step = state.speed * dt
	local newPos
	if delta.Magnitude <= step then
		newPos = goal
	else
		newPos = myHRP.Position + delta.Unit * step
	end

	local newCF
	if faceTarget then
		local flat = Vector3.new(faceTarget.X, newPos.Y, faceTarget.Z)
		if (flat - newPos).Magnitude > 0.1 then
			newCF = CFrame.lookAt(newPos, flat)
		end
	end
	newCF = newCF or (CFrame.new(newPos) * (myHRP.CFrame - myHRP.CFrame.Position))

	myHRP.CFrame = newCF
	myHRP.AssemblyLinearVelocity = Vector3.zero
	myHRP.AssemblyAngularVelocity = Vector3.zero
	return delta.Magnitude <= step
end

RunService.Heartbeat:Connect(function(dt)
	local myHRP = getHRP(player)
	if not myHRP then return end

	if state.returning and state.startCFrame then
		if moveToward(myHRP, state.startCFrame.Position, dt) then
			state.returning = false
		end
		return
	end

	if not state.flyEnabled then return end
	local target = resolveTarget()
	if not target then return end

	local tHRP = getHRP(target)
	if not tHRP then return end
	local tpos = tHRP.Position
	local goal

	if state.followMode == "Above" then
		goal = tpos + Vector3.new(0, state.height, 0)
	elseif state.followMode == "Behind" then
		goal = tpos - tHRP.CFrame.LookVector * state.behindDistance + Vector3.new(0, state.height, 0)
	else -- Orbit
		orbitAngle = (orbitAngle + state.orbitSpeed * dt) % (math.pi * 2)
		goal = tpos + Vector3.new(math.cos(orbitAngle) * state.orbitRadius, state.height,
			math.sin(orbitAngle) * state.orbitRadius)
	end

	moveToward(myHRP, goal, dt, state.lookAtTarget and tpos or nil)
end)

------------------------------------------------------------------
-- NOCLIP
------------------------------------------------------------------
RunService.Stepped:Connect(function()
	if not state.noclip then return end
	local char = player.Character
	if not char then return end
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") and part.CanCollide then
			part.CanCollide = false
		end
	end
end)

------------------------------------------------------------------
-- ESP (with max distance)
------------------------------------------------------------------
local espObjects = {} -- [player] = { highlight, billboard, label }

local function removeESP(plr)
	local o = espObjects[plr]
	if o then
		if o.highlight then o.highlight:Destroy() end
		if o.billboard then o.billboard:Destroy() end
		espObjects[plr] = nil
	end
end

local function applyESP(plr)
	removeESP(plr)
	if not state.esp or plr == player then return end
	local char = plr.Character
	local head = char and char:FindFirstChild("Head")
	if not char or not head then return end

	local hl = make("Highlight", {
		Adornee = char,
		FillColor = state.espTeamColors and plr.TeamColor.Color or Color3.fromRGB(255, 105, 200),
		OutlineColor = Color3.new(1, 1, 1), FillTransparency = 0.5,
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
	}, char)

	local bb = make("BillboardGui", {
		Adornee = head, Size = UDim2.fromOffset(240, 30), StudsOffset = Vector3.new(0, 2.5, 0),
		AlwaysOnTop = true,
	}, char)
	local lbl = make("TextLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0, Font = Enum.Font.GothamBold, TextSize = 14, Text = plr.DisplayName,
	}, bb)

	espObjects[plr] = { highlight = hl, billboard = bb, label = lbl }
end

local function reapplyAllESP()
	for _, p in ipairs(Players:GetPlayers()) do
		if state.esp then applyESP(p) else removeESP(p) end
	end
end

local function hookPlayer(plr)
	plr.CharacterAdded:Connect(function()
		task.wait(0.5)
		applyESP(plr)
	end)
	plr:GetPropertyChangedSignal("Team"):Connect(function()
		if state.esp then applyESP(plr) end
	end)
	if plr.Character then applyESP(plr) end
end
for _, p in ipairs(Players:GetPlayers()) do hookPlayer(p) end
Players.PlayerAdded:Connect(hookPlayer)
Players.PlayerRemoving:Connect(removeESP)

RunService.RenderStepped:Connect(function()
	if not state.esp then return end
	local myHRP = getHRP(player)
	for plr, o in pairs(espObjects) do
		local hrp = getHRP(plr)
		if not (o.label and hrp and myHRP) then
			if o.highlight then o.highlight.Enabled = false end
			if o.billboard then o.billboard.Enabled = false end
		else
			local dist = (hrp.Position - myHRP.Position).Magnitude
			local inRange = dist <= state.espMaxDist
			o.highlight.Enabled = inRange
			o.billboard.Enabled = inRange and state.espNames
			if inRange then
				local text = plr.DisplayName
				if state.espSpecies then
					text ..= " (" .. (speciesCache[plr] or "?") .. ")"
				end
				if state.espDistance then text ..= " [" .. math.floor(dist) .. "]" end
				if state.espHealth then
					local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
					if hum then text ..= "  " .. math.floor(hum.Health) .. "hp" end
				end
				o.label.Text = text
			end
		end
	end
end)

toggle(visualsPage, "Player ESP", UDim2.new(0, 0, 0, 0), UDim2.fromOffset(240, 30), false, function(v)
	state.esp = v
	reapplyAllESP()
end)
toggle(visualsPage, "Names", UDim2.new(0, 0, 0, 36), UDim2.fromOffset(240, 30), state.espNames, function(v) state.espNames = v end)
toggle(visualsPage, "Animal type", UDim2.new(0, 0, 0, 72), UDim2.fromOffset(240, 30), state.espSpecies, function(v) state.espSpecies = v end)
toggle(visualsPage, "Distance", UDim2.new(0, 0, 0, 108), UDim2.fromOffset(240, 30), state.espDistance, function(v) state.espDistance = v end)
toggle(visualsPage, "Health", UDim2.new(0, 0, 0, 144), UDim2.fromOffset(240, 30), state.espHealth, function(v) state.espHealth = v end)
toggle(visualsPage, "Team colours", UDim2.new(0, 0, 0, 180), UDim2.fromOffset(240, 30), state.espTeamColors, function(v)
	state.espTeamColors = v
	reapplyAllESP()
end)

label(visualsPage, "ESP max distance (studs) - players further than this are hidden:",
	UDim2.new(0, 260, 0, 0), UDim2.new(1, -260, 0, 36), 13).TextWrapped = true
local maxDistBox = numberBox(visualsPage, "Max distance", state.espMaxDist, 10, 100000,
	UDim2.new(0, 260, 0, 40), UDim2.fromOffset(250, 30), function(n) state.espMaxDist = n end)

local presetRow = make("Frame", {
	Position = UDim2.new(0, 260, 0, 76), Size = UDim2.fromOffset(250, 28), BackgroundTransparency = 1,
}, visualsPage)
for idx, d in ipairs({ 100, 500, 1000, 5000 }) do
	button(presetRow, tostring(d), UDim2.new(0, (idx - 1) * 62, 0, 0), UDim2.fromOffset(56, 28), function()
		state.espMaxDist = d
		maxDistBox.Text = tostring(d)
	end)
end

------------------------------------------------------------------
-- AIM / HEAD TRACKING (Aim tab)
------------------------------------------------------------------
local camera = workspace.CurrentCamera
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	camera = workspace.CurrentCamera
end)

local aimHeld = false
UIS.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then aimHeld = true end
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then aimHeld = false end
end)

local fovCircle = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1,
	Size = UDim2.fromOffset(state.aimFOV * 2, state.aimFOV * 2), Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, fovCircle)
make("UIStroke", { Color = ACCENT, Thickness = 1.5 }, fovCircle)

local aimControls = make("ScrollingFrame", {
	Size = UDim2.new(0, 330, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 4, CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, aimPage)
make("UIListLayout", { Padding = UDim.new(0, 5) }, aimControls)

local aimStatus = label(aimPage, "Aim: off", UDim2.new(0, 345, 0, 0), UDim2.new(1, -345, 0, 40), 13)
aimStatus.TextColor3 = ACCENT
aimStatus.TextWrapped = true
local aimHelp = label(aimPage,
	"Crosshair = closest to your cursor inside the circle.\nClosest = nearest in studs.\nLow HP = weakest.\nSelected = the player or animals picked on the Scripts tab.\n\nLead target: sec of travel time to aim ahead. Projectile speed: leads by distance (0 = off).",
	UDim2.new(0, 345, 0, 50), UDim2.new(1, -345, 0, 190), 12)
aimHelp.TextWrapped = true
aimHelp.TextYAlignment = Enum.TextYAlignment.Top
aimHelp.TextColor3 = Color3.fromRGB(190, 170, 215)

local _, setAim = toggle(aimControls, "Aim assist", POS, ROW, false, function(v)
	state.aimEnabled = v
end)
toggle(aimControls, "Hold right mouse to aim", POS, ROW, state.aimHold, function(v) state.aimHold = v end)

local function choiceRow(parent, title, choices, key)
	label(parent, title, POS, UDim2.new(1, -8, 0, 16), 13)
	local row = make("Frame", { Size = UDim2.new(1, -8, 0, 28), BackgroundTransparency = 1 }, parent)
	local btns = {}
	local function refresh()
		for value, b in pairs(btns) do
			b.BackgroundColor3 = (state[key] == value) and ACCENT or PANEL
		end
	end
	for idx, choice in ipairs(choices) do
		btns[choice[2]] = button(row, choice[1], UDim2.new(0, (idx - 1) * 78, 0, 0), UDim2.fromOffset(72, 28), function()
			state[key] = choice[2]
			refresh()
		end)
	end
	refresh()
end

choiceRow(aimControls, "Who to aim at",
	{ { "Crosshair", "Crosshair" }, { "Closest", "Closest" }, { "Low HP", "LowHP" }, { "Selected", "Selected" } },
	"aimTargetMode")
choiceRow(aimControls, "Body part", { { "Head", "Head" }, { "Torso", "Torso" } }, "aimPart")

local AROW = UDim2.new(1, -8, 0, 28)
numberBox(aimControls, "Smoothness (1=snap)", state.aimSmooth, 0.02, 1, POS, AROW, function(n) state.aimSmooth = n end)
numberBox(aimControls, "FOV radius (px)", state.aimFOV, 20, 1500, POS, AROW, function(n) state.aimFOV = n end)
numberBox(aimControls, "Max distance", state.aimMaxDist, 10, 100000, POS, AROW, function(n) state.aimMaxDist = n end)
numberBox(aimControls, "Lead target (sec)", state.aimPrediction, 0, 2, POS, AROW, function(n) state.aimPrediction = n end)
numberBox(aimControls, "Projectile speed", state.aimProjSpeed, 0, 10000, POS, AROW, function(n) state.aimProjSpeed = n end)

toggle(aimControls, "Show FOV circle", POS, ROW, state.aimShowFOV, function(v) state.aimShowFOV = v end)
toggle(aimControls, "Wall check", POS, ROW, state.aimWallCheck, function(v) state.aimWallCheck = v end)
toggle(aimControls, "Skip teammates", POS, ROW, state.aimTeamCheck, function(v) state.aimTeamCheck = v end)
toggle(aimControls, "Only selected animals", POS, ROW, state.aimOnlySelected, function(v) state.aimOnlySelected = v end)

local function getAimPart(e)
	local char = charOf(e)
	if not char then return nil end
	if state.aimPart == "Head" then
		return char:FindFirstChild("Head") or getHRP(e)
	end
	return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or getHRP(e)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function canSee(part, e)
	if not state.aimWallCheck then return true end
	rayParams.FilterDescendantsInstances = { player.Character }
	local origin = camera.CFrame.Position
	local result = workspace:Raycast(origin, part.Position - origin, rayParams)
	return result == nil or result.Instance:IsDescendantOf(charOf(e))
end

local function aimCandidates()
	if state.aimOnlySelected and selectedCount() > 0 then
		return getGroupMembers()
	end
	return Players:GetPlayers()
end

local function getAimTarget()
	if state.aimTargetMode == "Selected" then
		local t = resolveTarget()
		if t then
			local part = getAimPart(t)
			if part then return t, part end
		end
		return nil
	end

	local mouse = UIS:GetMouseLocation()
	local camPos = camera.CFrame.Position
	local best, bestPart, bestScore

	for _, e in ipairs(aimCandidates()) do
		local skipTeam = state.aimTeamCheck and isPlayer(e) and e.Team ~= nil and e.Team == player.Team
		if validTarget(e) and not skipTeam then
			local part = getAimPart(e)
			if part then
				local dist = (part.Position - camPos).Magnitude
				if dist <= state.aimMaxDist then
					local score
					if state.aimTargetMode == "Crosshair" then
						local sp, onScreen = camera:WorldToViewportPoint(part.Position)
						local sd = (Vector2.new(sp.X, sp.Y) - mouse).Magnitude
						if onScreen and sd <= state.aimFOV then score = sd end
					elseif state.aimTargetMode == "Closest" then
						score = dist
					else -- LowHP
						local hum = charOf(e):FindFirstChildOfClass("Humanoid")
						score = hum and hum.Health or math.huge
					end
					if score and (not bestScore or score < bestScore) and canSee(part, e) then
						best, bestPart, bestScore = e, part, score
					end
				end
			end
		end
	end
	return best, bestPart
end

-- Velocity tracking for the lead. Other players' positions only update a few times a
-- second, so a per-frame difference reads as zero most frames. Instead the velocity
-- is measured over the last ~0.3 seconds of samples.
local tracks = setmetatable({}, { __mode = "k" })

local function sampleTrack(e, pos, now)
	local tr = tracks[e]
	if not tr then
		tr = {}
		tracks[e] = tr
	end
	table.insert(tr, { t = now, p = pos })
	while #tr > 0 and now - tr[1].t > 0.3 do
		table.remove(tr, 1)
	end
end

local function velocityOf(e, hrp)
	local tr = tracks[e]
	if tr and #tr >= 2 then
		local a, b = tr[1], tr[#tr]
		local span = b.t - a.t
		if span > 0.08 then
			local v = (b.p - a.p) / span
			if v.Magnitude < 250 then return v end -- ignore teleports
		end
	end
	return hrp.AssemblyLinearVelocity
end

RunService:BindToRenderStep("DJHubAim", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local mouse = UIS:GetMouseLocation()
	fovCircle.Position = UDim2.fromOffset(mouse.X, mouse.Y)
	fovCircle.Size = UDim2.fromOffset(state.aimFOV * 2, state.aimFOV * 2)
	fovCircle.Visible = state.aimShowFOV and state.aimEnabled and state.aimTargetMode == "Crosshair"

	if not state.aimEnabled then
		aimStatus.Text = "Aim: off"
		return
	end
	if state.aimHold and not aimHeld then
		aimStatus.Text = "Aim: ready (hold right mouse)"
		return
	end

	local e, part = getAimTarget()
	if not e then
		aimStatus.Text = "Aim: no target"
		return
	end

	local pos = part.Position
	local hrp = getHRP(e)
	local leadText = ""
	if hrp then
		sampleTrack(e, hrp.Position, os.clock())
		local t = state.aimPrediction
		if state.aimProjSpeed > 0 then
			t += (pos - camera.CFrame.Position).Magnitude / state.aimProjSpeed
		end
		if t > 0 then
			local vel = velocityOf(e, hrp)
			local lead = vel * t
			local hum = charOf(e):FindFirstChildOfClass("Humanoid")
			if hum and hum.FloorMaterial ~= Enum.Material.Air then
				lead = Vector3.new(lead.X, 0, lead.Z) -- walking: lead sideways only
			end
			if lead.Magnitude > 60 then lead = lead.Unit * 60 end
			pos += lead
			leadText = string.format("  lead %.1f studs", lead.Magnitude)
		end
	end

	local goal = CFrame.lookAt(camera.CFrame.Position, pos)
	local alpha = math.clamp(state.aimSmooth * dt * 60, 0, 1)
	camera.CFrame = camera.CFrame:Lerp(goal, alpha)
	aimStatus.Text = "Aiming at: " .. nameOf(e) .. " (" .. state.aimPart .. ")" .. leadText
end)

------------------------------------------------------------------
-- SETTINGS TAB
------------------------------------------------------------------
label(settingsPage, "Menu key: " .. state.menuKey.Name .. "   |   Fly key: " .. state.flyKey.Name
	.. "   |   Aim key: " .. state.aimKey.Name,
	UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0, 22), 14)

numberBox(settingsPage, "Custom fly speed (studs/sec)", state.speed, 5, 500,
	UDim2.new(0, 0, 0, 34), UDim2.fromOffset(330, 30), function(n)
		state.speed = n
		refreshSpeedButtons()
	end)

local function rebindButton(name, posY, stateKey)
	local b
	b = button(settingsPage, name .. ": " .. state[stateKey].Name, UDim2.new(0, 0, 0, posY), UDim2.fromOffset(330, 30))
	b.MouseButton1Click:Connect(function()
		b.Text = name .. ": press a key..."
		local conn
		conn = UIS.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Keyboard then
				state[stateKey] = input.KeyCode
				b.Text = name .. ": " .. input.KeyCode.Name
				conn:Disconnect()
			end
		end)
	end)
end
rebindButton("Menu key", 74, "menuKey")
rebindButton("Fly key", 112, "flyKey")
rebindButton("Aim key", 150, "aimKey")

button(settingsPage, "Stop everything", UDim2.new(0, 0, 0, 188), UDim2.fromOffset(330, 32), function()
	setFly(false)
	state.noclip = false
	setAim(false)
	state.returning = false
	statusLabel.Text = "Stopped"
end)

label(settingsPage, "Animal name (attribute/value name, blank = auto-detect):",
	UDim2.new(0, 0, 0, 226), UDim2.fromOffset(400, 18), 12)
local speciesBox = make("TextBox", {
	Text = state.speciesKey, PlaceholderText = "e.g. Animal", PlaceholderColor3 = Color3.fromRGB(150, 150, 150),
	Position = UDim2.new(0, 0, 0, 246), Size = UDim2.fromOffset(330, 28),
	BackgroundColor3 = PANEL, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Gotham,
	TextSize = 14, ClearTextOnFocus = false,
}, settingsPage)
corner(speciesBox, 6)
speciesBox.FocusLost:Connect(function()
	local s = (speciesBox.Text:gsub("^%s+", ""))
	s = (s:gsub("%s+$", ""))
	state.speciesKey = s
	speciesBox.Text = s
	refreshSpecies()
	invalidateMembers()
	refreshGroups()
	refreshPlayers()
end)

------------------------------------------------------------------
-- HOTKEYS
------------------------------------------------------------------
UIS.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	if input.KeyCode == state.menuKey then
		setMenu(not main.Visible)
	elseif input.KeyCode == state.flyKey then
		setFly(not state.flyEnabled)
	elseif input.KeyCode == state.aimKey then
		setAim(not state.aimEnabled)
	end
end)

------------------------------------------------------------------
showTab("Scripts")
setMenu(true)
