--[[
	DJ Hub - Overload v6 (Luau / Roblox Lua)
	Put this in a LocalScript inside StarterPlayer > StarterPlayerScripts
	Open/close: RightShift, the X, or the small "DJ" button.
	Aim on/off: H  (change in Settings)

	Tabs
	  Groups   - each group shows its colour, its name and the animals in it
	             (e.g. Savannah - Elephant, Dog, Crocodile).
	             Click one or more to select them (or "All groups").
	  Visuals  - ESP with adjustable max distance and animal type
	  Aim      - head tracking with lead/prediction, can use the selected groups
	  Settings - hotkeys, animal name source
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
	-- groups
	selectedGroups = {},   -- set of "Source:Name" keys, e.g. "Teams:Red"
	lockedMember = nil,
	ignoreFriends = false,
	speciesKey = "",       -- optional exact attribute/value name that holds the animal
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
	aimKey = Enum.KeyCode.H,
	-- aim
	aimEnabled = false,
	aimHold = true,
	aimTargetMode = "Crosshair", -- "Crosshair", "Closest", "LowHP", "Selected"
	aimPart = "Head",
	aimSmooth = 0.3,
	aimFOV = 200,
	aimMaxDist = 1000,
	aimPrediction = 0.15,
	aimProjSpeed = 0,
	aimShowFOV = true,
	aimWallCheck = true,
	aimTeamCheck = false,
	aimOnlySelected = false,
}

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
label(titleBar, "  DJ Hub  -  Overload v6", UDim2.new(0, 0, 0, 0), UDim2.new(1, -40, 1, 0), 16).Font = Enum.Font.GothamBold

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

local groupsPage = newTab("Groups", 1)
local visualsPage = newTab("Visuals", 2)
local aimPage = newTab("Aim", 3)
local settingsPage = newTab("Settings", 4)

------------------------------------------------------------------
-- PLAYER HELPERS
------------------------------------------------------------------
local function getHRP(plr)
	local char = plr and plr.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function isAlive(plr)
	local char = plr and plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0 and getHRP(plr) ~= nil
end

local function distanceTo(plr)
	local a, b = getHRP(player), getHRP(plr)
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

local function validTarget(plr)
	if plr == nil or plr == player or not isAlive(plr) then return false end
	if state.ignoreFriends and friendCache[plr] then return false end
	return true
end

local function nearestOf(list)
	local best, bestDist
	for _, p in ipairs(list) do
		if validTarget(p) then
			local d = distanceTo(p)
			if not bestDist or d < bestDist then best, bestDist = p, d end
		end
	end
	return best
end

------------------------------------------------------------------
-- ANIMALS / GROUPS
------------------------------------------------------------------
local SPECIES_WORDS = { "animal", "species", "creature", "pet", "morph", "form", "race", "class", "type", "skin", "character" }
local SKIP = { PlayerGui = true, Backpack = true, PlayerScripts = true, StarterGear = true }

local function wordPriority(name)
	local l = name:lower()
	for i, w in ipairs(SPECIES_WORDS) do
		if l:find(w, 1, true) then return i end
	end
	return nil
end

-- best-matching animal text on an instance: attributes and StringValues (folders searched a few levels deep)
local function readBest(inst, depth)
	local bestVal, bestP, bestSrc
	local function consider(name, val, src)
		if type(val) == "string" and val ~= "" then
			local p = wordPriority(name)
			if p and (not bestP or p < bestP) then bestVal, bestP, bestSrc = val, p, src end
		end
	end
	local function walk(i, d)
		for n, v in pairs(i:GetAttributes()) do consider(n, v, i.Name .. " attribute " .. n) end
		for _, c in ipairs(i:GetChildren()) do
			if c:IsA("StringValue") then
				consider(c.Name, c.Value, i.Name .. "/" .. c.Name)
			elseif d > 0 and not SKIP[c.Name] and (c:IsA("Folder") or c:IsA("Configuration")) then
				walk(c, d - 1)
			end
		end
	end
	walk(inst, depth)
	return bestVal, bestSrc
end

-- when you type an exact attribute/value name in Settings
local function findKey(inst, key, depth)
	local a = inst:GetAttribute(key)
	if a ~= nil then return tostring(a) end
	for _, c in ipairs(inst:GetChildren()) do
		if c.Name == key and c:IsA("ValueBase") then return tostring(c.Value) end
	end
	if depth > 0 then
		for _, c in ipairs(inst:GetChildren()) do
			if not SKIP[c.Name] and (c:IsA("Folder") or c:IsA("Configuration")) then
				local r = findKey(c, key, depth - 1)
				if r then return r end
			end
		end
	end
	return nil
end

local function readAnimal(inst, depth)
	if state.speciesKey ~= "" then
		local v = findKey(inst, state.speciesKey, depth)
		return v, v and (inst.Name .. " / " .. state.speciesKey) or nil
	end
	return readBest(inst, depth)
end

-- what animal a player is. Returns the animal and where it was found.
-- (The team name is NOT used: a team like "Savannah" is a habitat, not an animal.)
local function detectSpecies(plr)
	local v, s = readAnimal(plr, 2)
	local char = plr.Character
	if not v and char then v, s = readAnimal(char, 1) end
	if not v and char then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then v, s = readAnimal(hum, 0) end
	end
	if v then return v, s end
	if state.speciesKey == "" and char and char.Name ~= plr.Name and char.Name ~= plr.DisplayName then
		return char.Name, "character model name"
	end
	return nil, nil
end

local speciesCache, speciesSrc = {}, {}
local function refreshSpecies()
	for _, p in ipairs(Players:GetPlayers()) do
		local ok, s, src = pcall(detectSpecies, p)
		speciesCache[p] = (ok and s) or "Unknown"
		speciesSrc[p] = ok and src or nil
	end
end
refreshSpecies()
Players.PlayerRemoving:Connect(function(p)
	speciesCache[p] = nil
	speciesSrc[p] = nil
end)
task.spawn(function()
	while task.wait(1) do refreshSpecies() end
end)

local function keyOf(source, name) return source .. ":" .. name end
local function parseKey(key) return key:match("^(%a+):(.+)$") end

local function selectedCount()
	local n = 0
	for _ in pairs(state.selectedGroups) do n += 1 end
	return n
end

-- the animals in a group, e.g. "Elephant x2, Dog, Crocodile", read from the players who are in it
-- (falls back to an Animal/Species value on the team itself if nobody's animal could be read)
local function teamAnimals(team)
	local counts = {}
	for _, p in ipairs(team:GetPlayers()) do
		local sp = speciesCache[p]
		if sp and sp ~= "Unknown" then counts[sp] = (counts[sp] or 0) + 1 end
	end
	local arr = {}
	for sp, c in pairs(counts) do table.insert(arr, { sp, c }) end
	table.sort(arr, function(a, b)
		if a[2] ~= b[2] then return a[2] > b[2] end
		return a[1] < b[1]
	end)
	local parts = {}
	for _, a in ipairs(arr) do
		table.insert(parts, a[2] > 1 and (a[1] .. " x" .. a[2]) or a[1])
	end
	if #parts > 0 then return table.concat(parts, ", ") end

	local own = readAnimal(team, 1)
	if own and own:lower() ~= team.Name:lower() then return own end
	return nil
end

-- "Savannah - Elephant x2, Dog" (just the name if there is no animal info)
local function groupLabel(animals, name)
	if animals and animals ~= "" and animals:lower() ~= name:lower() then
		return name .. " - " .. animals
	end
	return name
end

local labelByKey = {}

-- one entry per group: key, name, animals, color, colorName, count
-- uses the game's Teams; if the game has none, players are grouped by animal instead
local function catalog()
	local arr = {}
	local teams = Teams:GetTeams()
	if #teams > 0 then
		for _, t in ipairs(teams) do
			local n = 0
			for _, p in ipairs(t:GetPlayers()) do
				if p ~= player then n += 1 end
			end
			table.insert(arr, {
				key = keyOf("Teams", t.Name), name = t.Name, animals = teamAnimals(t),
				color = t.TeamColor.Color, colorName = t.TeamColor.Name, count = n,
			})
		end
	else
		local counts = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= player then
				local s = speciesCache[p] or "Unknown"
				counts[s] = (counts[s] or 0) + 1
			end
		end
		for s, c in pairs(counts) do
			table.insert(arr, {
				key = keyOf("Animals", s), name = s, animals = s,
				color = Color3.fromRGB(150, 150, 150), colorName = "no colour", count = c,
			})
		end
	end
	table.sort(arr, function(a, b) return a.name:lower() < b.name:lower() end)
	for _, g in ipairs(arr) do labelByKey[g.key] = groupLabel(g.animals, g.name) end
	return arr
end

local function membersOf(source, name, out, seen)
	local function add(p)
		if not seen[p] then
			seen[p] = true
			table.insert(out, p)
		end
	end
	if source == "Teams" then
		local t = Teams:FindFirstChild(name)
		if t then
			for _, p in ipairs(t:GetPlayers()) do add(p) end
		end
	else
		for _, p in ipairs(Players:GetPlayers()) do
			if (speciesCache[p] or "Unknown") == name then add(p) end
		end
	end
end

-- everyone in the selected groups (cached briefly so it is cheap per frame)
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
	for _, p in ipairs(out) do
		if validTarget(p) then table.insert(valid, p) end
	end
	memberCache.t, memberCache.list = now, valid
	return valid
end

local function resolveTarget()
	local list = getGroupMembers()
	local locked = state.lockedMember
	if locked and validTarget(locked) then
		for _, p in ipairs(list) do
			if p == locked then return locked end
		end
	end
	state.lockedMember = nil
	return nearestOf(list)
end

------------------------------------------------------------------
-- GROUPS TAB
------------------------------------------------------------------
local controls = make("ScrollingFrame", {
	Size = UDim2.new(0, 210, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 4, CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, groupsPage)
make("UIListLayout", { Padding = UDim.new(0, 5) }, controls)

local ROW = UDim2.new(1, -8, 0, 30)
local POS = UDim2.new()

local statusLabel = label(controls, "Selected: none", POS, UDim2.new(1, -8, 0, 54), 13)
statusLabel.TextColor3 = ACCENT
statusLabel.TextWrapped = true
statusLabel.TextYAlignment = Enum.TextYAlignment.Top

local function updateStatus()
	local names = {}
	for key in pairs(state.selectedGroups) do
		table.insert(names, labelByKey[key] or select(2, parseKey(key)) or key)
	end
	table.sort(names)
	local text = "Selected: none"
	if #names > 0 then
		local shown = table.concat(names, ", ", 1, math.min(#names, 3))
		if #names > 3 then shown ..= " +" .. (#names - 3) end
		text = "Selected: " .. shown
		if state.lockedMember then
			text ..= "\nLocked on: " .. state.lockedMember.DisplayName
		else
			text ..= "\n(nearest member)"
		end
	end
	statusLabel.Text = text
end

toggle(controls, "Noclip", POS, ROW, false, function(v) state.noclip = v end)
toggle(controls, "Ignore friends", POS, ROW, state.ignoreFriends, function(v)
	state.ignoreFriends = v
	invalidateMembers()
end)

local cycleRow = make("Frame", { Size = UDim2.new(1, -8, 0, 28), BackgroundTransparency = 1 }, controls)
local function cycleMember(dir)
	local members = getGroupMembers()
	if #members == 0 then return end
	local idx = 0
	for k, p in ipairs(members) do
		if p == state.lockedMember then idx = k end
	end
	state.lockedMember = members[((idx - 1 + dir) % #members) + 1]
	updateStatus()
end
button(cycleRow, "< Prev", UDim2.new(0, 0, 0, 0), UDim2.fromOffset(62, 28), function() cycleMember(-1) end)
button(cycleRow, "Next >", UDim2.new(0, 66, 0, 0), UDim2.fromOffset(62, 28), function() cycleMember(1) end)
button(cycleRow, "Unlock", UDim2.new(0, 132, 0, 0), UDim2.fromOffset(62, 28), function()
	state.lockedMember = nil
	updateStatus()
end)

local refreshGroups

button(controls, "Clear selection", POS, ROW, function()
	state.selectedGroups, state.lockedMember = {}, nil
	invalidateMembers()
	updateStatus()
	refreshGroups()
end)

local hint = label(controls,
	"Selected groups are used by Aim: set 'Who to aim at' to Selected, or turn on 'Only selected groups'.",
	POS, UDim2.new(1, -8, 0, 70), 12)
hint.TextWrapped = true
hint.TextYAlignment = Enum.TextYAlignment.Top
hint.TextColor3 = Color3.fromRGB(190, 170, 215)

-- right side: the group list
local listArea = make("Frame", {
	Position = UDim2.new(0, 218, 0, 0), Size = UDim2.new(1, -218, 1, 0), BackgroundTransparency = 1,
}, groupsPage)
label(listArea, "Groups - click to select (pick several)", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0, 22), 13)

local groupList = make("ScrollingFrame", {
	Position = UDim2.new(0, 0, 0, 26), Size = UDim2.new(1, 0, 1, -26),
	BackgroundColor3 = PANEL, BorderSizePixel = 0, ScrollBarThickness = 4,
	CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, listArea)
corner(groupList, 8)
make("UIListLayout", { Padding = UDim.new(0, 4) }, groupList)
make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, groupList)

local function clearList(list)
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
end

local function onGroupsChanged()
	state.lockedMember = nil
	invalidateMembers()
	updateStatus()
	refreshGroups()
end

local function groupRow(titleText, animalsText, subText, color, selected, onClick)
	local b = make("TextButton", {
		Text = "", Size = UDim2.new(1, -4, 0, 62), AutoButtonColor = true,
		BackgroundColor3 = selected and ACCENT or BG,
	}, groupList)
	corner(b, 6)

	-- colour swatch
	local swatch = make("Frame", {
		Position = UDim2.new(0, 8, 0.5, -12), Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = color, BorderSizePixel = 0, Active = false,
	}, b)
	corner(swatch, 12)
	make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1.5, Transparency = 0.3 }, swatch)

	local function line(text, y, h, size, font, textColor)
		make("TextLabel", {
			Text = text, Position = UDim2.new(0, 40, 0, y), Size = UDim2.new(1, -46, 0, h),
			BackgroundTransparency = 1, TextColor3 = textColor, Font = font, TextSize = size,
			TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Active = false,
		}, b)
	end
	line(titleText, 4, 20, 14, Enum.Font.GothamBold, Color3.new(1, 1, 1))
	line(animalsText, 24, 18, 13, Enum.Font.GothamMedium, Color3.fromRGB(255, 232, 160))
	line(subText, 43, 15, 11, Enum.Font.Gotham, Color3.fromRGB(215, 200, 235))

	b.MouseButton1Click:Connect(onClick)
	return b
end

function refreshGroups()
	clearList(groupList)
	local arr = catalog()

	if #arr == 0 then
		make("TextLabel", {
			Text = "No groups found. Use Settings > Scan game data to see what the game exposes.",
			Size = UDim2.new(1, -4, 0, 60), BackgroundTransparency = 1,
			TextColor3 = Color3.fromRGB(190, 170, 215), Font = Enum.Font.Gotham, TextSize = 12,
			TextWrapped = true,
		}, groupList)
		return
	end

	local allSelected = true
	for _, g in ipairs(arr) do
		if not state.selectedGroups[g.key] then allSelected = false end
	end

	groupRow("All groups", "Every animal", #arr .. " groups", ACCENT, allSelected, function()
		for _, g in ipairs(arr) do
			state.selectedGroups[g.key] = (not allSelected) or nil
		end
		onGroupsChanged()
	end)

	for _, g in ipairs(arr) do
		local animalsLine = g.animals and ("Animals: " .. g.animals) or "Animals: not detected (Settings > Scan)"
		local sub = g.colorName .. "  |  " .. g.count .. (g.count == 1 and " other player" or " other players")
		groupRow(g.name, animalsLine, sub, g.color, state.selectedGroups[g.key] == true, function()
			if state.selectedGroups[g.key] then
				state.selectedGroups[g.key] = nil
			else
				state.selectedGroups[g.key] = true
			end
			onGroupsChanged()
		end)
	end
end

Players.PlayerAdded:Connect(function() task.defer(refreshGroups) end)
Players.PlayerRemoving:Connect(function()
	invalidateMembers()
	task.defer(refreshGroups)
end)
task.spawn(function()
	while task.wait(2) do
		if main.Visible then
			refreshGroups()
			updateStatus()
		end
	end
end)
refreshGroups()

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
	"Crosshair = closest to your cursor inside the circle.\nClosest = nearest in studs.\nLow HP = weakest.\nSelected = nearest member of the groups picked on the Groups tab.\n\nLead target: seconds of travel time to aim ahead. Projectile speed: leads by distance (0 = off).",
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
toggle(aimControls, "Only selected groups", POS, ROW, state.aimOnlySelected, function(v) state.aimOnlySelected = v end)

local function getAimPart(plr)
	local char = plr.Character
	if not char then return nil end
	if state.aimPart == "Head" then
		return char:FindFirstChild("Head") or getHRP(plr)
	end
	return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or getHRP(plr)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function canSee(part, plr)
	if not state.aimWallCheck then return true end
	rayParams.FilterDescendantsInstances = { player.Character }
	local origin = camera.CFrame.Position
	local result = workspace:Raycast(origin, part.Position - origin, rayParams)
	return result == nil or result.Instance:IsDescendantOf(plr.Character)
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

	for _, p in ipairs(aimCandidates()) do
		local skipTeam = state.aimTeamCheck and p.Team ~= nil and p.Team == player.Team
		if validTarget(p) and not skipTeam then
			local part = getAimPart(p)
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
						local hum = p.Character:FindFirstChildOfClass("Humanoid")
						score = hum and hum.Health or math.huge
					end
					if score and (not bestScore or score < bestScore) and canSee(part, p) then
						best, bestPart, bestScore = p, part, score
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

local function sampleTrack(plr, pos, now)
	local tr = tracks[plr]
	if not tr then
		tr = {}
		tracks[plr] = tr
	end
	table.insert(tr, { t = now, p = pos })
	while #tr > 0 and now - tr[1].t > 0.3 do
		table.remove(tr, 1)
	end
end

local function velocityOf(plr, hrp)
	local tr = tracks[plr]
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

	local plr, part = getAimTarget()
	if not plr then
		aimStatus.Text = "Aim: no target"
		return
	end

	local pos = part.Position
	local hrp = getHRP(plr)
	local leadText = ""
	if hrp then
		sampleTrack(plr, hrp.Position, os.clock())
		local t = state.aimPrediction
		if state.aimProjSpeed > 0 then
			t += (pos - camera.CFrame.Position).Magnitude / state.aimProjSpeed
		end
		if t > 0 then
			local vel = velocityOf(plr, hrp)
			local lead = vel * t
			local hum = plr.Character:FindFirstChildOfClass("Humanoid")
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
	aimStatus.Text = "Aiming at: " .. plr.DisplayName .. " (" .. state.aimPart .. ")" .. leadText
end)

------------------------------------------------------------------
-- SETTINGS TAB
------------------------------------------------------------------
label(settingsPage, "Menu key: " .. state.menuKey.Name .. "   |   Aim key: " .. state.aimKey.Name,
	UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0, 22), 14)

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
rebindButton("Menu key", 34, "menuKey")
rebindButton("Aim key", 72, "aimKey")

button(settingsPage, "Stop everything", UDim2.new(0, 0, 0, 110), UDim2.fromOffset(330, 32), function()
	state.noclip = false
	setAim(false)
	statusLabel.Text = "Stopped (noclip and aim off)"
end)

label(settingsPage, "Animal name (attribute/value name, blank = auto-detect):",
	UDim2.new(0, 0, 0, 152), UDim2.fromOffset(400, 18), 12)
local speciesBox = make("TextBox", {
	Text = state.speciesKey, PlaceholderText = "e.g. Animal", PlaceholderColor3 = Color3.fromRGB(150, 150, 150),
	Position = UDim2.new(0, 0, 0, 172), Size = UDim2.fromOffset(330, 28),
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
end)

------------------------------------------------------------------
-- DATA SCAN (Settings tab button)
------------------------------------------------------------------
local function scanText()
	local lines = {}
	local function add(s) table.insert(lines, s) end
	local function valueText(c)
		if c:IsA("ValueBase") then return " = " .. tostring(c.Value) end
		return ""
	end

	add("=== TEAMS ===")
	local teams = Teams:GetTeams()
	if #teams == 0 then add("(no teams in this game)") end
	for _, t in ipairs(teams) do
		add(t.Name .. "  [" .. t.TeamColor.Name .. "]  animals shown: " .. tostring(teamAnimals(t)))
		for n, v in pairs(t:GetAttributes()) do add("   attr " .. n .. " = " .. tostring(v)) end
		for _, c in ipairs(t:GetChildren()) do add("   child " .. c.ClassName .. " " .. c.Name .. valueText(c)) end
	end

	add("")
	add("=== PLAYERS ===")
	for _, p in ipairs(Players:GetPlayers()) do
		local v, srcText = detectSpecies(p)
		add(p.DisplayName .. " | team: " .. (p.Team and p.Team.Name or "none")
			.. " | animal: " .. (v or "NOT FOUND") .. (srcText and (" (from " .. srcText .. ")") or ""))
		for n, val in pairs(p:GetAttributes()) do add("   player attr " .. n .. " = " .. tostring(val)) end
		for _, c in ipairs(p:GetChildren()) do
			if not SKIP[c.Name] then
				add("   player child " .. c.ClassName .. " " .. c.Name .. valueText(c))
				if c:IsA("Folder") or c:IsA("Configuration") then
					for _, d in ipairs(c:GetChildren()) do
						add("      " .. d.ClassName .. " " .. d.Name .. valueText(d))
					end
				end
			end
		end
		local char = p.Character
		if char then
			add("   character model: " .. char.Name)
			for n, val in pairs(char:GetAttributes()) do add("   character attr " .. n .. " = " .. tostring(val)) end
			for _, c in ipairs(char:GetChildren()) do
				if c:IsA("ValueBase") or c:IsA("Folder") or c:IsA("Configuration") then
					add("   character child " .. c.ClassName .. " " .. c.Name .. valueText(c))
				end
			end
		end
	end

	local MAX = 220
	if #lines > MAX then
		local cut = #lines - MAX
		lines = { table.unpack(lines, 1, MAX) }
		add("... " .. cut .. " more lines not shown")
	end
	return table.concat(lines, "\n")
end

local scanOverlay = make("Frame", {
	Position = UDim2.new(0, 10, 0, 82), Size = UDim2.new(1, -20, 1, -92),
	BackgroundColor3 = BG, BorderSizePixel = 0, Visible = false, ZIndex = 10,
}, main)
corner(scanOverlay, 8)
make("UIStroke", { Color = ACCENT, Thickness = 1.5 }, scanOverlay)
local scanScroll = make("ScrollingFrame", {
	Position = UDim2.new(0, 6, 0, 6), Size = UDim2.new(1, -12, 1, -48), BackgroundColor3 = PANEL,
	BorderSizePixel = 0, ScrollBarThickness = 5, CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 10,
}, scanOverlay)
corner(scanScroll, 6)
local scanLabel = make("TextLabel", {
	Size = UDim2.new(1, -10, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
	TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 12, TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
	TextSelectable = true, Text = "", ZIndex = 11,
}, scanScroll)
make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingTop = UDim.new(0, 4) }, scanScroll)
local scanClose = button(scanOverlay, "Close", UDim2.new(1, -90, 1, -36), UDim2.fromOffset(82, 28),
	function() scanOverlay.Visible = false end)
scanClose.ZIndex = 11
local scanRefresh = button(scanOverlay, "Rescan", UDim2.new(1, -180, 1, -36), UDim2.fromOffset(82, 28), function()
	refreshSpecies()
	scanLabel.Text = scanText()
end)
scanRefresh.ZIndex = 11
label(scanOverlay, "Select the text to copy it (also printed in the Output window)",
	UDim2.new(0, 8, 1, -36), UDim2.new(1, -200, 0, 28), 11).ZIndex = 11

button(settingsPage, "Scan game data (teams, animals found)", UDim2.new(0, 0, 0, 208), UDim2.fromOffset(330, 32), function()
	refreshSpecies()
	local text = scanText()
	scanLabel.Text = text
	print("[DJ Hub scan]\n" .. text)
	scanOverlay.Visible = true
end)

------------------------------------------------------------------
-- HOTKEYS
------------------------------------------------------------------
UIS.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	if input.KeyCode == state.menuKey then
		setMenu(not main.Visible)
	elseif input.KeyCode == state.aimKey then
		setAim(not state.aimEnabled)
	end
end)

------------------------------------------------------------------
showTab("Groups")
setMenu(true)
