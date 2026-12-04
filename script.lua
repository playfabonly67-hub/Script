--[[
	DJ Hub - Overload v10 (Luau / Roblox Lua)
	Put this in a LocalScript inside StarterPlayer > StarterPlayerScripts
	Open/close: RightShift, the X, or the small "DJ" button.
	Fly on/off hotkey: G, Aim on/off hotkey: H  (change in Settings)
	Aim: hold right mouse to lock onto the target part (or turn Hold off for always-on)

	Tabs
	  Scripts  - fly to a player, a group or CLANS, follow modes, orbit, noclip
	  Visuals  - ESP with adjustable max distance
	  Aim      - head tracking: closest player / closest to crosshair / lowest HP / selected
	  Settings - custom speed, hotkeys, stop everything

	Clans (Scripts tab > Clans):
	  * All 55 of your clans are already in the list (edit DEFAULT_CLANS below, or add more in the box).
	  * Click several clans to select them. You fly to the nearest animal with ANY selected clan tag.
	  * A banner appears at the top of the screen when someone with one of your clan tags
	    is in the lobby or joins it ("X joined the lobby with the clan tag Y").
	  * Capital letters never matter, and accents are folded, so AEU = ÆU and NOX = NØX.
	  * Tags must stand alone ("[NA] Rex" matches NA, "Savanna" does not). Turn on
	    "Partial clan match" if you want anything that contains the tag.
]]

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Teams = game:GetService("Teams")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

------------------------------------------------------------------
-- YOUR CLAN LIST (ÆU and the two Ø tags are written as codes so they survive copy/paste)
------------------------------------------------------------------
local DEFAULT_CLANS = {
	"111", "\u{C6}U", "AKDF", "ATL", "AV", "AXUS", "BDK", "BOW", "CLP", "CVLT",
	"DAK", "DAK-E", "DOA", "DTA", "ETRN", "EXR", "ExZ", "FAW", "FTK", "FTR",
	"HTR", "HWC", "KAN", "KBD", "KMD", "KOG", "LMS", "LVEN", "LVHR", "MKS",
	"N3W", "NA", "NAE", "NEC", "N\u{D8}X", "PRC", "PTR", "PUL", "RFG", "RM",
	"RVK", "RvN", "SGC", "SK", "SLWB", "SNF", "SRC", "THF", "TSD", "UFC",
	"VBA", "VTN", "VXR", "ZA", "Z\u{D8}R",
}

------------------------------------------------------------------
-- STATE
------------------------------------------------------------------
local state = {
	-- fly / target
	flyEnabled = false,
	speed = 60,            -- studs per second
	height = 8,            -- hover height above the target
	followMode = "Above",  -- "Above", "Behind", "Orbit"
	orbitRadius = 12,
	orbitSpeed = 1.5,      -- radians per second
	behindDistance = 10,
	lookAtTarget = true,
	autoRetarget = true,
	ignoreFriends = false,
	mode = "player",       -- "player", "group" or "clan"
	animalsFolder = "Animals", -- name of the Workspace folder holding the animals
	targetPlayer = nil,
	targetTeam = nil,
	lockedMember = nil,
	startCFrame = nil,
	returning = false,
	searchText = "",
	-- clans
	clans = {},            -- the list shown in the Clans tab (filled from DEFAULT_CLANS)
	clanSelected = {},     -- [normalized tag] = tag   (you can select several)
	clanTargetModel = nil, -- the animal you are currently flying to
	clanTargetName = nil,
	clanTargetTag = nil,
	clanPartial = false,   -- false = the tag must stand alone, true = anything containing it
	announce = true,       -- top-of-screen banner when a clan member is in the lobby
	-- misc
	noclip = false,
	-- esp
	esp = false,
	espNames = true,
	espDistance = true,
	espHealth = true,
	espTeamColors = true,
	espMaxDist = 1000,
	-- keys
	menuKey = Enum.KeyCode.RightShift,
	flyKey = Enum.KeyCode.G,
	aimKey = Enum.KeyCode.H,
	-- aim / head tracking
	aimEnabled = false,
	aimHold = true,            -- only aim while right mouse is held
	aimTargetMode = "Crosshair", -- "Crosshair", "Closest", "LowHP", "Selected"
	aimPart = "Head",          -- "Head" or "Torso"
	aimSmooth = 0.3,           -- 1 = instant snap, lower = smoother
	aimFOV = 200,              -- pixel radius around your cursor/crosshair
	aimMaxDist = 1000,
	aimPrediction = 0.15,      -- seconds to lead a moving target
	aimShowFOV = true,
	aimWallCheck = true,
	aimTeamCheck = false,
}
for _, t in ipairs(DEFAULT_CLANS) do table.insert(state.clans, t) end

local SPEEDS = { Slow = 25, Medium = 60, Fast = 150 }
local ACCENT = Color3.fromRGB(255, 105, 200)
local GOLD = Color3.fromRGB(255, 220, 60)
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
			callback(n)
			box.Text = tostring(n)
		else
			box.Text = tostring(initial)
		end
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
label(titleBar, "  DJ Hub  -  Overload v10", UDim2.new(0, 0, 0, 0), UDim2.new(1, -40, 1, 0), 16).Font = Enum.Font.GothamBold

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
-- TOP-OF-SCREEN BANNERS (clan announcements)
------------------------------------------------------------------
local bannerHolder = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 46),
	Size = UDim2.new(0.92, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
}, gui)
make("UISizeConstraint", { MaxSize = Vector2.new(520, math.huge) }, bannerHolder)
make("UIListLayout", {
	Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
}, bannerHolder)

local bannerQueue, bannerOrder, bannersShown = {}, 0, 0

local function showBanner(title, sub)
	bannerOrder += 1
	bannersShown += 1
	local f = make("Frame", {
		Size = UDim2.new(1, 0, 0, sub and 54 or 38), BackgroundColor3 = BG,
		BackgroundTransparency = 0.05, LayoutOrder = bannerOrder,
	}, bannerHolder)
	corner(f, 10)
	local stroke = make("UIStroke", { Color = GOLD, Thickness = 2 }, f)
	local t1 = make("TextLabel", {
		Text = title, Position = UDim2.new(0, 12, 0, 4), Size = UDim2.new(1, -24, 0, sub and 24 or 30),
		BackgroundTransparency = 1, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold,
		TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
	}, f)
	local t2
	if sub then
		t2 = make("TextLabel", {
			Text = sub, Position = UDim2.new(0, 12, 0, 29), Size = UDim2.new(1, -24, 0, 20),
			BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(215, 200, 235), Font = Enum.Font.Gotham,
			TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
		}, f)
	end
	task.delay(6, function()
		local info = TweenInfo.new(0.5)
		TweenService:Create(f, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(stroke, info, { Transparency = 1 }):Play()
		TweenService:Create(t1, info, { TextTransparency = 1 }):Play()
		if t2 then TweenService:Create(t2, info, { TextTransparency = 1 }):Play() end
		task.wait(0.55)
		f:Destroy()
		bannersShown -= 1
	end)
end

local function announce(title, sub)
	table.insert(bannerQueue, { title, sub })
end

task.spawn(function()
	while task.wait(0.4) do
		if #bannerQueue > 0 and bannersShown < 5 then
			local b = table.remove(bannerQueue, 1)
			showBanner(b[1], b[2])
		end
	end
end)

------------------------------------------------------------------
-- CHARACTER / PLAYER HELPERS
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
	if plr == player or not isAlive(plr) then return false end
	if state.ignoreFriends and friendCache[plr] then return false end
	return true
end

local function nearestPlayer(list)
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
-- CLAN SEARCH (logic)
-- Reads the ANIMAL's in-game name (name tags, attributes, string values, humanoid
-- display name), not the Roblox display name.
------------------------------------------------------------------

-- Case + accent folding, so FBT = fbt and ÆU = AEU, NØX = NOX
-- (Lua's own lower() ignores non-English letters, so this does it by hand.)
local FOLD_MAP = {}
local function addFold(list, replacement)
	for _, cp in ipairs(list) do FOLD_MAP[cp] = replacement end
end
addFold({ 0xC0, 0xC1, 0xC2, 0xC3, 0xC4, 0xC5, 0xE0, 0xE1, 0xE2, 0xE3, 0xE4, 0xE5 }, "a")
addFold({ 0xC6, 0xE6 }, "ae")
addFold({ 0xC7, 0xE7 }, "c")
addFold({ 0xC8, 0xC9, 0xCA, 0xCB, 0xE8, 0xE9, 0xEA, 0xEB }, "e")
addFold({ 0xCC, 0xCD, 0xCE, 0xCF, 0xEC, 0xED, 0xEE, 0xEF }, "i")
addFold({ 0xD0, 0xF0 }, "d")
addFold({ 0xD1, 0xF1 }, "n")
addFold({ 0xD2, 0xD3, 0xD4, 0xD5, 0xD6, 0xD8, 0xF2, 0xF3, 0xF4, 0xF5, 0xF6, 0xF8 }, "o")
addFold({ 0xD9, 0xDA, 0xDB, 0xDC, 0xF9, 0xFA, 0xFB, 0xFC }, "u")
addFold({ 0xDD, 0xFD, 0xFF }, "y")
addFold({ 0xDF }, "ss")
addFold({ 0x152, 0x153 }, "oe")

local function foldRaw(s)
	local out = {}
	for _, cp in utf8.codes(s) do
		if cp < 128 then
			out[#out + 1] = string.lower(string.char(cp))
		elseif FOLD_MAP[cp] then
			out[#out + 1] = FOLD_MAP[cp]
		else
			out[#out + 1] = utf8.char(cp)
		end
	end
	return table.concat(out)
end

local function normalize(s)
	s = tostring(s or "")
	local ok, res = pcall(foldRaw, s)
	s = ok and res or string.lower(s)
	s = string.gsub(s, "%s+", " ")
	s = string.gsub(s, "^ ", "")
	s = string.gsub(s, " $", "")
	return s
end

-- does the tag appear on its own in the text? ("[na] rex" yes, "savanna" no)
local function hasToken(text, tag)
	local init = 1
	while true do
		local s, e = string.find(text, tag, init, true)
		if not s then return false end
		local before = s > 1 and string.sub(text, s - 1, s - 1) or ""
		local after = e < #text and string.sub(text, e + 1, e + 1) or ""
		if not string.find(before, "[%w\128-\255]") and not string.find(after, "[%w\128-\255]") then
			return true
		end
		init = s + 1
	end
end

local function tagMatches(text, tag)
	if tag == "" then return false end
	if state.clanPartial then
		return string.find(text, tag, 1, true) ~= nil
	end
	return hasToken(text, tag)
end

local function stripRich(s)
	return (string.gsub(s, "<[^>]->", ""))
end

local NAME_ATTRS = { "ClanName", "AnimalName", "PetName", "CustomName", "DisplayName", "Name", "Clan", "Tag" }

-- name tags can live in the world or in your own PlayerGui, so track both
local tagGuis = {}
local function trackGui(inst)
	if inst:IsA("BillboardGui") or inst:IsA("SurfaceGui") then tagGuis[inst] = true end
end
local function watchGuis(root)
	task.spawn(function()
		for _, d in ipairs(root:GetDescendants()) do trackGui(d) end
	end)
	root.DescendantAdded:Connect(trackGui)
	root.DescendantRemoving:Connect(function(d) tagGuis[d] = nil end)
end
watchGuis(workspace)
watchGuis(playerGui)

-- [model] = { text, ... } for every name tag that belongs to that animal
local function buildGuiMap()
	local map = {}
	for g in pairs(tagGuis) do
		if g.Parent then
			local inst = g.Adornee or g.Parent
			local model
			while inst and inst ~= game do
				if inst:IsA("Model")
					and (Players:GetPlayerFromCharacter(inst) or inst:FindFirstChildOfClass("Humanoid")) then
					model = inst
					break
				end
				inst = inst.Parent
			end
			if model then
				for _, d in ipairs(g:GetDescendants()) do
					if (d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")) and d.Text ~= "" then
						map[model] = map[model] or {}
						table.insert(map[model], d.Text)
					end
				end
			end
		end
	end
	return map
end

local function gatherNames(model, guiMap)
	local names = {}
	local owner = Players:GetPlayerFromCharacter(model)
	local ownerName = owner and normalize(owner.Name)
	local ownerDisplay = owner and normalize(owner.DisplayName)
	local ownerAt = ownerName and ("@" .. ownerName)
	local function add(s)
		if typeof(s) ~= "string" or s == "" or #s > 120 then return end
		s = stripRich(s)
		local n = normalize(s)
		if n == "" or n == ownerName or n == ownerDisplay or n == ownerAt then return end -- skip Roblox names
		-- skip plain numbers (health, level...) so they are not mistaken for a tag like 111
		if string.match(n, "^[%d%s%.%%/,:%-]+$") then return end
		names[n] = s
	end
	for _, a in ipairs(NAME_ATTRS) do add(model:GetAttribute(a)) end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then add(hum.DisplayName) end
	add(model.Name)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("TextLabel") or d:IsA("TextBox") then
			add(d.Text)
		elseif d:IsA("StringValue") then
			add(d.Value)
		end
	end
	for _, t in ipairs((guiMap and guiMap[model]) or {}) do add(t) end
	if owner then
		for _, a in ipairs(NAME_ATTRS) do add(owner:GetAttribute(a)) end
		for _, d in ipairs(owner:GetDescendants()) do
			if d:IsA("StringValue") then add(d.Value) end
		end
	end
	return names
end

local animalIndex = {} -- { {model = Model, names = { [normalized] = original }} }

local function buildIndex()
	local guiMap = buildGuiMap()
	local models, seen = {}, {}
	local function consider(m)
		if m and m:IsA("Model") and not seen[m] and m ~= player.Character
			and not (player.Character and m:IsDescendantOf(player.Character)) then
			seen[m] = true
			table.insert(models, m)
		end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Humanoid") then
			consider(d.Parent)
		elseif d:IsA("BillboardGui") then
			consider(d:FindFirstAncestorOfClass("Model"))
		end
	end
	local folder = workspace:FindFirstChild(state.animalsFolder)
	if folder then
		for _, m in ipairs(folder:GetChildren()) do consider(m) end
	end
	local idx = {}
	for _, m in ipairs(models) do
		table.insert(idx, { model = m, names = gatherNames(m, guiMap) })
	end
	animalIndex = idx
end

-- tag helpers: { orig = "FBT", norm = "fbt" }
local function allTags()
	local arr = {}
	for _, t in ipairs(state.clans) do
		local n = normalize(t)
		if n ~= "" then table.insert(arr, { orig = t, norm = n }) end
	end
	return arr
end

local function selectedTagArray()
	local arr = {}
	for n, orig in pairs(state.clanSelected) do table.insert(arr, { orig = orig, norm = n }) end
	return arr
end

local function clanSelectedCount()
	local c = 0
	for _ in pairs(state.clanSelected) do c += 1 end
	return c
end

-- the longest tag from `tags` found in this animal's names, plus the name it was found in
local function bestTagFor(entry, tags)
	local bestTag, bestLen, bestName
	for n, original in pairs(entry.names) do
		for _, t in ipairs(tags) do
			if #t.norm > (bestLen or 0) and tagMatches(n, t.norm) then
				bestTag, bestLen, bestName = t, #t.norm, original
			end
		end
	end
	return bestTag, bestName
end

local function countClan(tag)
	local q, n = normalize(tag), 0
	if q == "" then return 0 end
	for _, entry in ipairs(animalIndex) do
		if entry.model.Parent then
			for name in pairs(entry.names) do
				if tagMatches(name, q) then
					n += 1
					break
				end
			end
		end
	end
	return n
end

-- nearest animal that has ANY of the selected clan tags
local function updateClanTarget()
	local tags = selectedTagArray()
	local myHRP = getHRP(player)
	if #tags == 0 or not myHRP then
		state.clanTargetModel, state.clanTargetName, state.clanTargetTag = nil, nil, nil
		return
	end
	local best, bestDist, bestName, bestTag
	for _, entry in ipairs(animalIndex) do
		local m = entry.model
		if m.Parent then
			local hum = m:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health > 0 then
				local tag, name = bestTagFor(entry, tags)
				if tag then
					local d = (m:GetPivot().Position - myHRP.Position).Magnitude
					if not bestDist or d < bestDist then best, bestDist, bestName, bestTag = m, d, name, tag end
				end
			end
		end
	end
	state.clanTargetModel, state.clanTargetName, state.clanTargetTag = best, bestName, bestTag
end

-- ANNOUNCEMENTS: banner at the top of the screen when someone with one of your clan tags
-- is in the lobby (already there when the script started) or joins it
local announced = {}      -- [userId] = normalized tag already announced for that player
local presentAtStart = {}
for _, p in ipairs(Players:GetPlayers()) do presentAtStart[p] = true end

Players.PlayerRemoving:Connect(function(p)
	announced[p.UserId] = nil
	presentAtStart[p] = nil
end)

local function scanForAnnouncements()
	if not state.announce then return end
	local tags = allTags()
	if #tags == 0 then return end
	local guiMap = buildGuiMap()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and p.Character then
			local entry = { names = gatherNames(p.Character, guiMap) }
			local tag, animalName = bestTagFor(entry, tags)
			if tag and announced[p.UserId] ~= tag.norm then
				announced[p.UserId] = tag.norm
				local verb = presentAtStart[p] and "is in the lobby" or "joined the lobby"
				announce(p.DisplayName .. " " .. verb .. " with the clan tag " .. tag.orig,
					"animal name: " .. tostring(animalName))
			end
		end
	end
end

task.spawn(function()
	while task.wait(2) do
		pcall(scanForAnnouncements)
	end
end)

------------------------------------------------------------------
-- SCRIPTS TAB
------------------------------------------------------------------
-- left: scrolling controls
local controls = make("ScrollingFrame", {
	Size = UDim2.new(0, 250, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 4, CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, scriptsPage)
make("UIListLayout", { Padding = UDim.new(0, 5) }, controls)

local ROW = UDim2.new(1, -8, 0, 30)
local POS = UDim2.new()

local statusLabel = label(controls, "Target: none", POS, UDim2.new(1, -8, 0, 52), 13)
statusLabel.TextColor3 = ACCENT
statusLabel.TextWrapped = true
statusLabel.TextYAlignment = Enum.TextYAlignment.Top

local function updateStatus()
	local text = "Target: none"
	if state.mode == "player" and state.targetPlayer then
		text = "Target: " .. state.targetPlayer.DisplayName
	elseif state.mode == "clan" and clanSelectedCount() > 0 then
		local names = {}
		for _, orig in pairs(state.clanSelected) do table.insert(names, orig) end
		table.sort(names)
		local shown = table.concat(names, ", ", 1, math.min(#names, 4))
		if #names > 4 then shown ..= " +" .. (#names - 4) end
		text = "Clans: " .. shown
		if state.clanTargetModel then
			text ..= "\n> " .. tostring(state.clanTargetName) .. " [" .. tostring(state.clanTargetTag and state.clanTargetTag.orig) .. "]"
		else
			text ..= "\n(waiting for a match)"
		end
	elseif state.mode == "group" and state.targetTeam then
		if state.lockedMember then
			text = "Group: " .. state.targetTeam.Name .. " > " .. state.lockedMember.DisplayName
		else
			text = "Group: " .. state.targetTeam.Name .. " (nearest)"
		end
	end
	statusLabel.Text = text
end

local flyBtn, setFly = toggle(controls, "Fly to target", POS, ROW, false, function(v)
	state.flyEnabled = v
	if v then
		state.returning = false
		local hrp = getHRP(player)
		if hrp then state.startCFrame = hrp.CFrame end -- remember where you started
	end
end)

-- speed presets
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

-- follow mode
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
toggle(controls, "Announce clans", POS, ROW, state.announce, function(v) state.announce = v end)
toggle(controls, "Partial clan match", POS, ROW, state.clanPartial, function(v) state.clanPartial = v end)

local refreshPlayers, refreshGroups, refreshClans

button(controls, "Target nearest player", POS, ROW, function()
	local p = nearestPlayer(Players:GetPlayers())
	if p then
		state.mode, state.targetPlayer, state.targetTeam, state.lockedMember = "player", p, nil, nil
		state.clanSelected = {}
		updateStatus()
		refreshPlayers()
		refreshClans()
	end
end)

-- group member cycling
local cycleRow = make("Frame", { Size = UDim2.new(1, -8, 0, 28), BackgroundTransparency = 1 }, controls)
local function groupMembers()
	local members = {}
	if state.targetTeam then
		for _, p in ipairs(state.targetTeam:GetPlayers()) do
			if validTarget(p) then table.insert(members, p) end
		end
	end
	return members
end
local function cycleMember(dir)
	if state.mode ~= "group" or not state.targetTeam then return end
	local members = groupMembers()
	if #members == 0 then return end
	local idx = 0
	for k, p in ipairs(members) do if p == state.lockedMember then idx = k end end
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
	state.targetPlayer, state.targetTeam, state.lockedMember = nil, nil, nil
	state.clanSelected = {}
	state.clanTargetModel, state.clanTargetName, state.clanTargetTag = nil, nil, nil
	if state.mode == "clan" then state.mode = "player" end
	updateStatus()
	refreshClans()
end)

-- debug: prints every name found so you can see what the game calls animals
button(controls, "Print animal names (F9)", POS, ROW, function()
	buildIndex()
	print("[DJ Hub] animals found: " .. #animalIndex)
	for _, entry in ipairs(animalIndex) do
		local list = {}
		for _, original in pairs(entry.names) do table.insert(list, original) end
		print(entry.model:GetFullName() .. "  ->  " .. table.concat(list, " | "))
	end
end)

-- right: search + player / group / clan lists
local listArea = make("Frame", {
	Position = UDim2.new(0, 258, 0, 0), Size = UDim2.new(1, -258, 1, 0), BackgroundTransparency = 1,
}, scriptsPage)

local playersTabBtn = button(listArea, "Players", UDim2.new(0, 0, 0, 0), UDim2.new(1/3, -3, 0, 28))
local groupsTabBtn = button(listArea, "Groups", UDim2.new(1/3, 0, 0, 0), UDim2.new(1/3, -3, 0, 28))
local clansTabBtn = button(listArea, "Clans", UDim2.new(2/3, 0, 0, 0), UDim2.new(1/3, 0, 0, 28))

local searchBox = make("TextBox", {
	PlaceholderText = "Search players...", Text = "", Position = UDim2.new(0, 0, 0, 34),
	Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = PANEL, TextColor3 = Color3.new(1, 1, 1),
	PlaceholderColor3 = Color3.fromRGB(150, 150, 150), Font = Enum.Font.Gotham, TextSize = 13,
	ClearTextOnFocus = false,
}, listArea)
corner(searchBox, 6)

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
local playerList, groupList, clanList = newList(), newList(), newList()
-- the clan list has an add box and a button row above it, so it starts lower
clanList.Position = UDim2.new(0, 0, 0, 92)
clanList.Size = UDim2.new(1, 0, 1, -92)

local clanAddBox = make("TextBox", {
	PlaceholderText = "Add clans (e.g. FBT, abc) + Enter", Text = "", Position = UDim2.new(0, 0, 0, 34),
	Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = PANEL, TextColor3 = Color3.new(1, 1, 1),
	PlaceholderColor3 = Color3.fromRGB(150, 150, 150), Font = Enum.Font.Gotham, TextSize = 13,
	ClearTextOnFocus = false,
}, listArea)
corner(clanAddBox, 6)

local clanBtnRow = make("Frame", {
	Position = UDim2.new(0, 0, 0, 63), Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1,
}, listArea)

local function showList(which)
	playerList.Visible = (which == "player")
	groupList.Visible = (which == "group")
	clanList.Visible = (which == "clan")
	searchBox.Visible = (which == "player")
	clanAddBox.Visible = (which == "clan")
	clanBtnRow.Visible = (which == "clan")
	playersTabBtn.BackgroundColor3 = (which == "player") and ACCENT or PANEL
	groupsTabBtn.BackgroundColor3 = (which == "group") and ACCENT or PANEL
	clansTabBtn.BackgroundColor3 = (which == "clan") and ACCENT or PANEL
end
playersTabBtn.MouseButton1Click:Connect(function() showList("player") end)
groupsTabBtn.MouseButton1Click:Connect(function() showList("group") end)
clansTabBtn.MouseButton1Click:Connect(function() showList("clan") end)
showList("player")

local function clearList(list)
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("TextButton") then c:Destroy() end
	end
end

function refreshPlayers()
	clearList(playerList)
	local entries = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player then
			local q = state.searchText:lower()
			if q == "" or p.Name:lower():find(q, 1, true) or p.DisplayName:lower():find(q, 1, true) then
				table.insert(entries, p)
			end
		end
	end
	table.sort(entries, function(a, b) return distanceTo(a) < distanceTo(b) end) -- closest first

	for _, p in ipairs(entries) do
		local d = distanceTo(p)
		local dText = (d == math.huge) and "?" or tostring(math.floor(d))
		local friendTag = friendCache[p] and " [friend]" or ""
		local b = make("TextButton", {
			Text = p.DisplayName .. friendTag .. "  -  " .. dText .. " studs",
			Size = UDim2.new(1, -4, 0, 28), BackgroundColor3 = BG,
			TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Gotham, TextSize = 13,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, playerList)
		corner(b, 6)
		if state.targetPlayer == p then b.BackgroundColor3 = ACCENT end
		b.MouseButton1Click:Connect(function()
			state.mode, state.targetPlayer, state.targetTeam, state.lockedMember = "player", p, nil, nil
			state.clanSelected = {}
			updateStatus()
			refreshPlayers()
			refreshClans()
		end)
	end
end

function refreshGroups()
	clearList(groupList)
	local teams = Teams:GetTeams()
	if #teams == 0 then
		make("TextLabel", {
			Text = "No groups/teams in this game", Size = UDim2.new(1, -4, 0, 28),
			BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(180, 180, 180),
			Font = Enum.Font.Gotham, TextSize = 13,
		}, groupList)
		return
	end
	for _, t in ipairs(teams) do
		local b = make("TextButton", {
			Text = t.Name .. "  (" .. #t:GetPlayers() .. ")",
			Size = UDim2.new(1, -4, 0, 28), BackgroundColor3 = BG,
			TextColor3 = t.TeamColor.Color, Font = Enum.Font.GothamMedium, TextSize = 13,
		}, groupList)
		corner(b, 6)
		if state.targetTeam == t then b.BackgroundColor3 = ACCENT end
		b.MouseButton1Click:Connect(function()
			state.mode, state.targetTeam, state.targetPlayer, state.lockedMember = "group", t, nil, nil
			state.clanSelected = {}
			updateStatus()
			refreshGroups()
			refreshClans()
		end)
	end
end

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	state.searchText = searchBox.Text
	refreshPlayers()
end)
Players.PlayerAdded:Connect(function() task.defer(refreshPlayers); task.defer(refreshGroups) end)
Players.PlayerRemoving:Connect(function(p)
	if state.targetPlayer == p then state.targetPlayer = nil; updateStatus() end
	task.defer(refreshPlayers)
	task.defer(refreshGroups)
end)
task.spawn(function()
	while task.wait(2) do
		if main.Visible then refreshPlayers(); refreshGroups(); refreshClans() end
	end
end)
refreshPlayers()
refreshGroups()

------------------------------------------------------------------
-- CLANS LIST (all your clans, select several at once)
------------------------------------------------------------------
-- selecting clans switches to clan mode and starts flying to the nearest matching animal
local function onClanSelectionChanged()
	if clanSelectedCount() > 0 then
		state.mode = "clan"
		state.targetPlayer, state.targetTeam, state.lockedMember = nil, nil, nil
		pcall(buildIndex)
		updateClanTarget()
		setFly(true) -- flies as soon as a match exists (and keeps looking if there is none yet)
	else
		if state.mode == "clan" then
			state.mode = "player"
			setFly(false)
		end
		state.clanTargetModel, state.clanTargetName, state.clanTargetTag = nil, nil, nil
	end
	updateStatus()
	refreshClans()
end

function refreshClans()
	clearList(clanList)
	if #state.clans == 0 then
		make("TextButton", {
			Text = "No clans yet - type one above", Size = UDim2.new(1, -4, 0, 28),
			BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(180, 180, 180),
			Font = Enum.Font.Gotham, TextSize = 13, AutoButtonColor = false,
		}, clanList)
		return
	end
	for _, tag in ipairs(state.clans) do
		local n = normalize(tag)
		local found = countClan(tag)
		local selected = state.clanSelected[n] ~= nil
		local b = make("TextButton", {
			Text = tag .. "  (" .. found .. " found)",
			Size = UDim2.new(1, -4, 0, 28), BackgroundColor3 = selected and ACCENT or BG,
			TextColor3 = (found > 0) and GOLD or Color3.new(1, 1, 1),
			Font = Enum.Font.GothamMedium, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
		}, clanList)
		corner(b, 6)
		make("UIPadding", { PaddingLeft = UDim.new(0, 8) }, b)
		b.MouseButton1Click:Connect(function()
			if state.clanSelected[n] then
				state.clanSelected[n] = nil
			else
				state.clanSelected[n] = tag
			end
			onClanSelectionChanged()
		end)
		local x = make("TextButton", {
			Text = "X", Size = UDim2.fromOffset(22, 22), Position = UDim2.new(1, -26, 0, 3),
			BackgroundColor3 = Color3.fromRGB(200, 50, 90), TextColor3 = Color3.new(1, 1, 1),
			Font = Enum.Font.GothamBold, TextSize = 12,
		}, b)
		corner(x, 5)
		x.MouseButton1Click:Connect(function()
			for i, t in ipairs(state.clans) do
				if normalize(t) == n then
					table.remove(state.clans, i)
					break
				end
			end
			state.clanSelected[n] = nil
			onClanSelectionChanged()
		end)
	end
end

button(clanBtnRow, "Select all", UDim2.new(0, 0, 0, 0), UDim2.new(1/3, -3, 1, 0), function()
	for _, tag in ipairs(state.clans) do state.clanSelected[normalize(tag)] = tag end
	onClanSelectionChanged()
end).TextSize = 12
button(clanBtnRow, "Clear", UDim2.new(1/3, 0, 0, 0), UDim2.new(1/3, -3, 1, 0), function()
	state.clanSelected = {}
	onClanSelectionChanged()
end).TextSize = 12
button(clanBtnRow, "Test banner", UDim2.new(2/3, 0, 0, 0), UDim2.new(1/3, 0, 1, 0), function()
	announce("TestPlayer joined the lobby with the clan tag XYZ", "animal name: [XYZ] Test")
end).TextSize = 12

clanAddBox.FocusLost:Connect(function(enterPressed)
	if not enterPressed then return end
	for tag in string.gmatch(clanAddBox.Text, "[^,\n]+") do
		tag = string.gsub(tag, "^%s+", "")
		tag = string.gsub(tag, "%s+$", "")
		local dupe = false
		for _, t in ipairs(state.clans) do
			if normalize(t) == normalize(tag) then dupe = true end
		end
		if tag ~= "" and not dupe then table.insert(state.clans, tag) end
	end
	clanAddBox.Text = ""
	pcall(buildIndex)
	refreshClans()
end)
refreshClans()

-- keep the animal index and your current clan target fresh while clans are in use
task.spawn(function()
	while task.wait(1.5) do
		if state.mode == "clan" or clanList.Visible then
			pcall(buildIndex)
		end
		if state.mode == "clan" then
			pcall(updateClanTarget)
			pcall(updateStatus)
		end
	end
end)

------------------------------------------------------------------
-- FLY-TO / FOLLOW LOGIC
------------------------------------------------------------------
local function resolveTarget()
	if state.mode == "player" then
		if validTarget(state.targetPlayer) then return state.targetPlayer end
		if state.autoRetarget and state.targetPlayer then
			-- target died / left: hop to whoever is closest
			local p = nearestPlayer(Players:GetPlayers())
			if p then
				state.targetPlayer = p
				updateStatus()
				return p
			end
		end
		return nil
	end
	if state.mode == "group" and state.targetTeam then
		local locked = state.lockedMember
		if locked and locked.Team == state.targetTeam and validTarget(locked) then
			return locked
		end
		state.lockedMember = nil
		return nearestPlayer(state.targetTeam:GetPlayers())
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

	-- flying back to where you started (always a slow glide at your chosen speed)
	if state.returning and state.startCFrame then
		if moveToward(myHRP, state.startCFrame.Position, dt) then
			state.returning = false
		end
		return
	end

	if not state.flyEnabled then return end
	local tpos, tlook
	if state.mode == "clan" then
		local animal = state.clanTargetModel
		if not animal or not animal.Parent then return end
		local cf = animal:GetPivot()
		tpos, tlook = cf.Position, cf.LookVector
	else
		local target = resolveTarget()
		if not target then return end
		local tHRP = getHRP(target)
		tpos, tlook = tHRP.Position, tHRP.CFrame.LookVector
	end
	local goal

	if state.followMode == "Above" then
		goal = tpos + Vector3.new(0, state.height, 0)
	elseif state.followMode == "Behind" then
		goal = tpos - tlook * state.behindDistance + Vector3.new(0, state.height, 0)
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
		Adornee = head, Size = UDim2.fromOffset(200, 30), StudsOffset = Vector3.new(0, 2.5, 0),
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
toggle(visualsPage, "Distance", UDim2.new(0, 0, 0, 72), UDim2.fromOffset(240, 30), state.espDistance, function(v) state.espDistance = v end)
toggle(visualsPage, "Health", UDim2.new(0, 0, 0, 108), UDim2.fromOffset(240, 30), state.espHealth, function(v) state.espHealth = v end)
toggle(visualsPage, "Team colours", UDim2.new(0, 0, 0, 144), UDim2.fromOffset(240, 30), state.espTeamColors, function(v)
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

-- FOV circle that follows your cursor
local fovCircle = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1,
	Size = UDim2.fromOffset(state.aimFOV * 2, state.aimFOV * 2), Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, fovCircle)
make("UIStroke", { Color = ACCENT, Thickness = 1.5 }, fovCircle)

-- controls (left) + status (right)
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
	"Crosshair = closest to your cursor inside the circle.\nClosest = nearest player in studs.\nLow HP = weakest player.\nSelected = the player/group picked on the Scripts tab.",
	UDim2.new(0, 345, 0, 50), UDim2.new(1, -345, 0, 120), 12)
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

toggle(aimControls, "Show FOV circle", POS, ROW, state.aimShowFOV, function(v) state.aimShowFOV = v end)
toggle(aimControls, "Wall check", POS, ROW, state.aimWallCheck, function(v) state.aimWallCheck = v end)
toggle(aimControls, "Skip teammates", POS, ROW, state.aimTeamCheck, function(v) state.aimTeamCheck = v end)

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

	for _, p in ipairs(Players:GetPlayers()) do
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
						local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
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

-- Velocity for the lead: measured over the last ~0.3 s of samples, because other players'
-- positions only update a few times a second (so a per-frame difference reads as zero).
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
	if hrp then
		sampleTrack(plr, hrp.Position, os.clock())
		if state.aimPrediction > 0 then
			local lead = velocityOf(plr, hrp) * state.aimPrediction
			local hum = plr.Character:FindFirstChildOfClass("Humanoid")
			if hum and hum.FloorMaterial ~= Enum.Material.Air then
				lead = Vector3.new(lead.X, 0, lead.Z) -- walking: lead sideways only
			end
			if lead.Magnitude > 60 then lead = lead.Unit * 60 end
			pos += lead
		end
	end

	local goal = CFrame.lookAt(camera.CFrame.Position, pos)
	local alpha = math.clamp(state.aimSmooth * dt * 60, 0, 1)
	camera.CFrame = camera.CFrame:Lerp(goal, alpha)
	aimStatus.Text = "Aiming at: " .. plr.DisplayName .. " (" .. state.aimPart .. ")"
end)

------------------------------------------------------------------
-- SETTINGS TAB
------------------------------------------------------------------
label(settingsPage, "Menu key: " .. state.menuKey.Name .. "   |   Fly key: " .. state.flyKey.Name .. "   |   Aim key: " .. state.aimKey.Name,
	UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0, 22), 14)

local customSpeed = numberBox(settingsPage, "Custom fly speed (studs/sec)", state.speed, 5, 500,
	UDim2.new(0, 0, 0, 34), UDim2.fromOffset(330, 30), function(n)
		state.speed = n
		refreshSpeedButtons()
	end)

-- rebind keys: click, then press a key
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
