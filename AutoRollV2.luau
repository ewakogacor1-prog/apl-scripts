-- Anime Pixel Legends Hub (Custom Glass UI + Real Dropdowns + Save Config + Hard Task Cleanup)
if not game:IsLoaded() then game.Loaded:Wait() end
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local Defs = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Defs"))
local Crests = require(ReplicatedStorage.Shared.Crests)
local Pets = require(ReplicatedStorage.Shared.Pets)
local Equip = require(ReplicatedStorage.Shared.Equip)
local Meta = require(ReplicatedStorage.Shared.Meta)
local Auction = require(ReplicatedStorage.Shared.Auction)
local Ramen = require(ReplicatedStorage.Shared.Ramen)
local Raid = require(ReplicatedStorage.Shared.Raid)
local BossRush = require(ReplicatedStorage.Shared.BossRush)
local ServerClock = require(ReplicatedStorage.Shared.ServerClock)
local ClientFolder = ReplicatedStorage:WaitForChild("Client")
local function reqClient(name)
	local mod = ClientFolder:FindFirstChild(name)
	if not mod then
		local screens = ClientFolder:FindFirstChild("Screens")
		if screens then mod = screens:FindFirstChild(name) end
	end
	if not mod then
		mod = ClientFolder:FindFirstChild(name, true) or ClientFolder:WaitForChild(name, 5)
	end
	if not mod then return {} end
	local ok, res = pcall(require, mod)
	return (ok and res) or {}
end
local BannerUI = reqClient("BannerUI")
local RaidUI = reqClient("RaidUI")
local BossRushUI = reqClient("BossRushUI")
local PlayerData = reqClient("PlayerData")

for _ = 1, 150 do
	local okD, d = pcall(PlayerData.Get)
	if okD and type(d) == "table" and d.team then break end
	task.wait(0.1)
end

local Remotes = ReplicatedStorage.Remotes
local RollRemote = Remotes.Roll
local CrestRemote = Remotes.Crest
local PetRemote = Remotes.Pet
local GearRemote = Remotes.Gear
local AuctionRemote = Remotes.Auction
local RamenRemote = Remotes.Ramen
local RaidRemote = Remotes.Raid
local RushRemote = Remotes.Rush
local ClaimRemote = Remotes.Claim
local SettingRemote = Remotes.Setting

local function restoreId()
	if typeof(setthreadidentity) == "function" then
		pcall(setthreadidentity, 8)
	end
end

-- ==================== HARD ENDTASK CLEANUP SKRIP LAMA ====================
restoreId()
shared._APLRunToken = (tonumber(shared._APLRunToken) or 0) + 1
local MY_TOKEN = shared._APLRunToken

if type(shared.APLHubCleanup) == "function" then
	pcall(shared.APLHubCleanup)
end
local guiParent = (typeof(gethui) == "function" and gethui()) or CoreGui
for _, name in ipairs({ "APL_AutoRoll", "APL_AutoLelang", "APL_CustomHub" }) do
	local old = guiParent:FindFirstChild(name)
	if old then pcall(old.Destroy, old) end
end

-- ==================== SAVE / LOAD CONFIG ====================
local CFG_FILE = "APL_Hub_Config.json"
local saved = {
	rollBanner = "Limited",
	rollCount = 50,
	rollTier = "normal",
	rollStopGems = 25000,
	hatchKind = "egg",
	crestUnitKey = nil,
	crestMinRarity = 4,
	reforgeGearId = nil,
	reforgeTier = "S",
	ahFilter = "All",
	ahQty = 1,
	ahPrice = 110,
	ahBuyNow = 0,
	ahHoursIdx = 1,
	ahSelectedKey = nil,
	ramenMealId = "taiyaki",
	rollLogs = {},
	raidBossKey = "rb_golem",
	raidDiffIdx = 3,

	-- Simpan status toggle ON/OFF supaya auto-lanjut setelah AFK relog
	rollOn = false,
	hatchOn = false,
	crestOn = false,
	reforgeOn = false,
	ahOn = false,
	ramenCookOn = false,
	ramenEatOn = false,
	raidOn = false,
	rushOn = false,
	claimOn = false,
	lowOn = false,
}

local function loadConfig()
	local raw = nil
	if typeof(isfile) == "function" and typeof(readfile) == "function" then
		local okF, exists = pcall(isfile, CFG_FILE)
		if okF and exists then
			local okR, content = pcall(readfile, CFG_FILE)
			if okR and type(content) == "string" then
				local okJ, tbl = pcall(function() return HttpService:JSONDecode(content) end)
				if okJ and type(tbl) == "table" then raw = tbl end
			end
		end
	end
	if not raw and type(shared._APLSaved) == "table" then raw = shared._APLSaved end
	if type(raw) == "table" then
		for k, v in pairs(raw) do
			if saved[k] ~= nil or k == "crestUnitKey" or k == "reforgeGearId" or k == "ahSelectedKey" then
				saved[k] = v
			end
		end
	end
end

local function saveConfig()
	local copy = {}
	for k, v in pairs(saved) do copy[k] = v end
	shared._APLSaved = copy
	if typeof(writefile) == "function" then
		pcall(function()
			writefile(CFG_FILE, HttpService:JSONEncode(copy))
		end)
	end
end

loadConfig()
if type(saved.rollLogs) ~= "table" then saved.rollLogs = {} end

local state = {
	alive = true,
	threads = {},
	conns = {},

	rollOn = false,
	raidOn = false,
	rushOn = false,
	rushBusy = false,
	claimOn = false,
	claimCount = 0,
	rollBatchCount = 0,
	totalPulls = 0,

	hatchOn = false,
	hatchCount = 0,

	crestOn = false,
	crestRolls = 0,

	reforgeOn = false,

	ahOn = false,
	ahItems = {},
	ahSelected = nil,
	ahHoursList = { 0.25, 0.5, 1, 2 },
	ahAttempts = 0,
	ahFails = 0,

	ramenCookOn = false,
	ramenEatOn = false,
	ramenCooked = 0,
}

local function spawnWorker(fn)
	local th = task.spawn(fn)
	table.insert(state.threads, th)
	return th
end

local function trackConn(c)
	if c then table.insert(state.conns, c) end
	return c
end

-- Anti-AFK: cegah game auto-relog (18 menit) + cegah kick idle Roblox (20 menit)
if type(Defs.AfkDue) == "function" then
	Defs.AfkDue = function() return false end
end
if Players.LocalPlayer then
	local okVU, vu = pcall(function() return game:GetService("VirtualUser") end)
	if okVU and vu then
		trackConn(Players.LocalPlayer.Idled:Connect(function()
			pcall(function()
				vu:CaptureController()
				vu:ClickButton2(Vector2.new())
			end)
		end))
	end
end

local function isAlive()
	return state.alive and shared._APLRunToken == MY_TOKEN
end

local function parseGems(txt)
	local s = tostring(txt or ""):lower():gsub("%s+", ""):gsub(",", "")
	local num, suf = s:match("^([%d%.]+)([km]?)$")
	local n = tonumber(num)
	if not n then return 0 end
	if suf == "k" then n *= 1000
	elseif suf == "m" then n *= 1000000 end
	return math.max(0, math.floor(n))
end

local function fmtDots(n)
	n = math.max(0, math.floor(tonumber(n) or 0))
	local s = tostring(n)
	return s:reverse():gsub("(%d%d%d)", "%1."):reverse():gsub("^%.", "")
end

local function parsePrice(txt)
	local s = tostring(txt or ""):lower():gsub("%s+", "")
	if s:match("[km]$") then return parseGems(s) end
	s = s:gsub("[.,]", "")
	return math.max(0, math.floor(tonumber(s) or 0))
end

local function tableCount(t)
	local n = 0
	for _ in pairs(t or {}) do n += 1 end
	return n
end

local function fighterName(d, key)
	if not key then return "-" end
	local evo = d and d.evo and d.evo[key] == true
	local ok, form = pcall(Defs.Form, key, evo)
	if ok and form and form.name then return form.name end
	return (Defs.Chars[key] and Defs.Chars[key].name) or tostring(key)
end

local function getTeamList()
	local d = PlayerData.Get()
	local out = {}
	for i, key in ipairs((d and d.team) or {}) do
		table.insert(out, { value = key, label = string.format("[%d] %s", i, fighterName(d, key)) })
	end
	restoreId()
	return out
end

local function getGearList()
	local d = PlayerData.Get()
	local out = {}
	for id, g in pairs((d and d.gear) or {}) do
		if Equip.Is(g) then
			local gr = Equip.Grade(g)
			local gName = (Meta.GearName and Meta.GearName(g)) or tostring(id)
			table.insert(out, {
				value = id,
				r = tonumber(g.r) or 0,
				label = string.format("%s [%s] (%s)", tostring(gName), gr and gr.id or "?", tostring(id)),
			})
		end
	end
	table.sort(out, function(a, b)
		if a.r ~= b.r then return a.r > b.r end
		return tostring(a.value) < tostring(b.value)
	end)
	restoreId()
	return out
end

local GRADE_ORDER = { X = 7, SSS = 6, SS = 5, S = 4, A = 3, B = 2, C = 1, D = 0 }

local function scanSellables(filter)
	local d = PlayerData.Get()
	local rows = {}
	if not d then
		restoreId()
		return rows
	end

	if filter == "All" or filter == "Items" then
		for _, s in ipairs(Pets.Stacks or {}) do
			local have = Pets.Eggs(d, s.key)
			if have >= 1 and Auction.Pick(d, { k = "stack", n = 1, id = s.key }) then
				table.insert(rows, {
					order = 0, score = have,
					k = "stack", id = s.key, max = have,
					label = string.format("%s  (x%d)", s.name, have),
					tag = "ITEM",
					sample = { k = "stack", n = 1, t = s.key },
				})
			end
		end
	end

	if filter == "All" or filter == "Gear" then
		for id, g in pairs(d.gear or {}) do
			if Equip.Is(g) then
				local picked = Auction.Pick(d, { k = "gear", id = id })
				if picked then
					local gr = Equip.Grade(g)
					local gId = gr and gr.id or "?"
					local rInfo = Meta.GearRarities and Meta.GearRarities[g.r]
					local rName = (rInfo and rInfo.name) or "?"
					table.insert(rows, {
						order = 1, score = (tonumber(g.r) or 0) * 100 + (GRADE_ORDER[gId] or 0),
						k = "gear", id = id, max = 1,
						label = string.format("%s [%s] (%s)", tostring(Auction.Name(picked)), gId, rName),
						tag = "GEAR",
						sample = picked,
					})
				end
			end
		end
	end

	if filter == "All" or filter == "Pets" then
		for id, p in pairs(d.petBag or {}) do
			local picked = Auction.Pick(d, { k = "pet", id = id })
			if picked then
				local gr = Pets.Grade and Pets.Grade(p)
				local gId = gr and gr.id or "?"
				local stars = tonumber(p.st) or 0
				local starTxt = stars > 0 and (" " .. string.rep("*", stars)) or ""
				table.insert(rows, {
					order = 2, score = (GRADE_ORDER[gId] or 0) * 100 + stars * 10 + (p.sh and 500 or 0),
					k = "pet", id = id, max = 1,
					label = string.format("%s [%s]%s", tostring(Auction.Name(picked)), gId, starTxt),
					tag = "PET",
					sample = picked,
				})
			end
		end
	end

	table.sort(rows, function(a, b)
		if a.order ~= b.order then return a.order < b.order end
		if a.score ~= b.score then return a.score > b.score end
		return tostring(a.id) < tostring(b.id)
	end)
	restoreId()
	return rows
end

-- ==================== WINDUI-STYLE GLASSMORPHISM ====================
local G = {
	base = Color3.fromRGB(15, 16, 22),
	glass = Color3.fromRGB(28, 31, 42),
	glassHover = Color3.fromRGB(40, 44, 58),
	dropBg = Color3.fromRGB(20, 22, 30),
	edge = Color3.fromRGB(255, 255, 255),
	accent = Color3.fromRGB(110, 148, 255),
	green = Color3.fromRGB(52, 211, 153),
	switchOff = Color3.fromRGB(58, 63, 80),
	text = Color3.fromRGB(246, 248, 255),
	sub = Color3.fromRGB(165, 173, 194),
	dim = Color3.fromRGB(115, 123, 144),
	input = Color3.fromRGB(16, 18, 25),
}

local TWEEN_FAST = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function corner(inst, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = inst
	return c
end

local function glassStroke(inst, trans, thick)
	local s = Instance.new("UIStroke")
	s.Color = G.edge
	s.Transparency = trans or 0.86
	s.Thickness = thick or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function glassSheen(inst, rot)
	local ug = Instance.new("UIGradient")
	ug.Rotation = rot or 135
	ug.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(205, 212, 232)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 172, 195)),
	})
	ug.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.5, 0.16),
		NumberSequenceKeypoint.new(1, 0.12),
	})
	ug.Parent = inst
	return ug
end

local function tween(inst, props)
	TweenService:Create(inst, TWEEN_FAST, props):Play()
end

local sg = Instance.new("ScreenGui")
sg.Name = "APL_CustomHub"
sg.ResetOnSpawn = false
sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
sg.Parent = guiParent

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(556, 420)
main.Position = UDim2.new(0, 24, 0.5, -210)
main.BackgroundColor3 = G.base
main.BackgroundTransparency = 0.14
main.BorderSizePixel = 0
main.Active = true
main.Draggable = true
main.ClipsDescendants = true
main.Parent = sg
corner(main, 14)
glassStroke(main, 0.82, 1.2)
glassSheen(main, 130)

-- Shared floating dropdown overlay inside main
local dropOverlay = Instance.new("TextButton")
dropOverlay.Name = "DropOverlay"
dropOverlay.Size = UDim2.new(1, 0, 1, 0)
dropOverlay.BackgroundTransparency = 1
dropOverlay.Text = ""
dropOverlay.Visible = false
dropOverlay.ZIndex = 40
dropOverlay.Parent = main

local dropMenu = Instance.new("Frame")
dropMenu.Name = "DropMenu"
dropMenu.Size = UDim2.fromOffset(220, 120)
dropMenu.BackgroundColor3 = G.dropBg
dropMenu.BackgroundTransparency = 0.06
dropMenu.BorderSizePixel = 0
dropMenu.ZIndex = 45
dropMenu.Parent = dropOverlay
corner(dropMenu, 9)
glassStroke(dropMenu, 0.78, 1)

local dropScroll = Instance.new("ScrollingFrame")
dropScroll.Size = UDim2.new(1, -8, 1, -8)
dropScroll.Position = UDim2.fromOffset(4, 4)
dropScroll.BackgroundTransparency = 1
dropScroll.BorderSizePixel = 0
dropScroll.ScrollBarThickness = 3
dropScroll.ScrollBarImageColor3 = G.accent
dropScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
dropScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
dropScroll.ZIndex = 46
dropScroll.Parent = dropMenu

local dropLay = Instance.new("UIListLayout")
dropLay.Padding = UDim.new(0, 3)
dropLay.SortOrder = Enum.SortOrder.LayoutOrder
dropLay.Parent = dropScroll

local activeDropOwner = nil
local function closeDropdown()
	dropOverlay.Visible = false
	activeDropOwner = nil
end
dropOverlay.MouseButton1Click:Connect(closeDropdown)

-- Top Bar
local topbar = Instance.new("Frame")
topbar.Size = UDim2.new(1, 0, 0, 44)
topbar.BackgroundColor3 = G.glass
topbar.BackgroundTransparency = 0.55
topbar.BorderSizePixel = 0
topbar.Parent = main

local topLine = Instance.new("Frame")
topLine.Size = UDim2.new(1, 0, 0, 1)
topLine.Position = UDim2.new(0, 0, 1, -1)
topLine.BackgroundColor3 = G.edge
topLine.BackgroundTransparency = 0.9
topLine.BorderSizePixel = 0
topLine.Parent = topbar

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(0.55, 0, 1, 0)
titleLbl.Position = UDim2.fromOffset(16, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Text = "Anime Pixel Legends"
titleLbl.TextColor3 = G.text
titleLbl.Font = Enum.Font.GothamBold
titleLbl.TextSize = 14
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Parent = topbar

local keyBadge = Instance.new("TextLabel")
keyBadge.Size = UDim2.fromOffset(74, 22)
keyBadge.Position = UDim2.new(1, -142, 0.5, -11)
keyBadge.BackgroundColor3 = G.glass
keyBadge.BackgroundTransparency = 0.35
keyBadge.Text = "RightShift"
keyBadge.TextColor3 = G.sub
keyBadge.Font = Enum.Font.GothamMedium
keyBadge.TextSize = 10
keyBadge.Parent = topbar
corner(keyBadge, 6)
glassStroke(keyBadge, 0.88, 1)

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(26, 26)
minBtn.Position = UDim2.new(1, -60, 0.5, -13)
minBtn.BackgroundColor3 = G.glass
minBtn.BackgroundTransparency = 0.35
minBtn.Text = "-"
minBtn.TextColor3 = G.text
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 14
minBtn.AutoButtonColor = false
minBtn.Parent = topbar
corner(minBtn, 7)
glassStroke(minBtn, 0.88, 1)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(26, 26)
closeBtn.Position = UDim2.new(1, -28, 0.5, -13)
closeBtn.BackgroundColor3 = G.glass
closeBtn.BackgroundTransparency = 0.35
closeBtn.Text = "X"
closeBtn.TextColor3 = G.text
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 15
closeBtn.AutoButtonColor = false
closeBtn.Parent = topbar
corner(closeBtn, 7)
glassStroke(closeBtn, 0.88, 1)

-- Sidebar
local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0, 134, 1, -44)
sidebar.Position = UDim2.fromOffset(0, 44)
sidebar.BackgroundColor3 = G.glass
sidebar.BackgroundTransparency = 0.68
sidebar.BorderSizePixel = 0
sidebar.Parent = main

local sideLine = Instance.new("Frame")
sideLine.Size = UDim2.new(0, 1, 1, 0)
sideLine.Position = UDim2.new(1, -1, 0, 0)
sideLine.BackgroundColor3 = G.edge
sideLine.BackgroundTransparency = 0.9
sideLine.BorderSizePixel = 0
sideLine.Parent = sidebar

local sideList = Instance.new("Frame")
sideList.Size = UDim2.new(1, -1, 1, 0)
sideList.BackgroundTransparency = 1
sideList.Parent = sidebar
local sideLayout = Instance.new("UIListLayout")
sideLayout.Padding = UDim.new(0, 6)
sideLayout.Parent = sideList
local sidePad = Instance.new("UIPadding")
sidePad.PaddingTop = UDim.new(0, 12)
sidePad.PaddingLeft = UDim.new(0, 10)
sidePad.PaddingRight = UDim.new(0, 10)
sidePad.Parent = sideList

-- Content
local content = Instance.new("Frame")
content.Size = UDim2.new(1, -134, 1, -44)
content.Position = UDim2.fromOffset(134, 44)
content.BackgroundTransparency = 1
content.Parent = main

local pages, tabMeta = {}, {}

local function createTab(name)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 0, 34)
	btn.BackgroundColor3 = G.glass
	btn.BackgroundTransparency = 1
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = sideList
	corner(btn, 8)

	local bStroke = glassStroke(btn, 1, 1)

	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromOffset(4, 16)
	dot.Position = UDim2.new(0, 6, 0.5, -8)
	dot.BackgroundColor3 = G.accent
	dot.BorderSizePixel = 0
	dot.Visible = false
	dot.Parent = btn
	corner(dot, 2)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -18, 1, 0)
	lbl.Position = UDim2.fromOffset(16, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = name
	lbl.TextColor3 = G.sub
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = btn

	local page = Instance.new("ScrollingFrame")
	page.Size = UDim2.new(1, 0, 1, 0)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.ScrollBarThickness = 3
	page.ScrollBarImageColor3 = G.accent
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.CanvasSize = UDim2.new(0, 0, 0, 0)
	page.Visible = false
	page.Parent = content

	local lay = Instance.new("UIListLayout")
	lay.Padding = UDim.new(0, 14)
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.Parent = page
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 12)
	pad.PaddingBottom = UDim.new(0, 14)
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = page

	pages[name] = page
	tabMeta[name] = { btn = btn, dot = dot, lbl = lbl, st = bStroke }

	btn.MouseButton1Click:Connect(function()
		closeDropdown()
		for k, pg in pairs(pages) do
			local active = (k == name)
			pg.Visible = active
			tabMeta[k].dot.Visible = active
			tabMeta[k].btn.BackgroundTransparency = active and 0.35 or 1
			tabMeta[k].st.Transparency = active and 0.84 or 1
			tabMeta[k].lbl.TextColor3 = active and G.text or G.sub
			tabMeta[k].lbl.Font = active and Enum.Font.GothamBold or Enum.Font.GothamMedium
		end
	end)

	return page
end

local function createSection(parent, heading, order)
	local wrap = Instance.new("Frame")
	wrap.Size = UDim2.new(1, 0, 0, 0)
	wrap.AutomaticSize = Enum.AutomaticSize.Y
	wrap.BackgroundTransparency = 1
	wrap.LayoutOrder = order
	wrap.Parent = parent

	local wLay = Instance.new("UIListLayout")
	wLay.Padding = UDim.new(0, 6)
	wLay.SortOrder = Enum.SortOrder.LayoutOrder
	wLay.Parent = wrap

	local h = Instance.new("TextLabel")
	h.Size = UDim2.new(1, 0, 0, 14)
	h.BackgroundTransparency = 1
	h.Text = string.upper(heading)
	h.TextColor3 = G.dim
	h.Font = Enum.Font.GothamBold
	h.TextSize = 10
	h.TextXAlignment = Enum.TextXAlignment.Left
	h.LayoutOrder = 0
	h.Parent = wrap

	local box = Instance.new("Frame")
	box.Size = UDim2.new(1, 0, 0, 0)
	box.AutomaticSize = Enum.AutomaticSize.Y
	box.BackgroundColor3 = G.glass
	box.BackgroundTransparency = 0.42
	box.BorderSizePixel = 0
	box.LayoutOrder = 1
	box.Parent = wrap
	corner(box, 10)
	glassStroke(box, 0.87, 1)

	local bLay = Instance.new("UIListLayout")
	bLay.Padding = UDim.new(0, 0)
	bLay.SortOrder = Enum.SortOrder.LayoutOrder
	bLay.Parent = box

	return box
end

local function addDivider(box, order)
	local wrap = Instance.new("Frame")
	wrap.Size = UDim2.new(1, 0, 0, 1)
	wrap.BackgroundTransparency = 1
	wrap.LayoutOrder = order
	wrap.Parent = box

	local d = Instance.new("Frame")
	d.Size = UDim2.new(1, -24, 0, 1)
	d.Position = UDim2.fromOffset(12, 0)
	d.BackgroundColor3 = G.edge
	d.BackgroundTransparency = 0.92
	d.BorderSizePixel = 0
	d.Parent = wrap
end

local function addToggleRow(box, titleText, subText, order, onToggle)
	local row = Instance.new("TextButton")
	row.Size = UDim2.new(1, 0, 0, subText and 46 or 40)
	row.BackgroundColor3 = G.glassHover
	row.BackgroundTransparency = 1
	row.Text = ""
	row.AutoButtonColor = false
	row.LayoutOrder = order
	row.Parent = box

	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, -68, 0, 16)
	t.Position = UDim2.fromOffset(12, subText and 7 or 12)
	t.BackgroundTransparency = 1
	t.Text = titleText
	t.TextColor3 = G.text
	t.Font = Enum.Font.GothamMedium
	t.TextSize = 12
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Parent = row

	local sLbl
	if subText then
		sLbl = Instance.new("TextLabel")
		sLbl.Size = UDim2.new(1, -68, 0, 14)
		sLbl.Position = UDim2.fromOffset(12, 25)
		sLbl.BackgroundTransparency = 1
		sLbl.Text = subText
		sLbl.TextColor3 = G.sub
		sLbl.Font = Enum.Font.Gotham
		sLbl.TextSize = 10
		sLbl.TextXAlignment = Enum.TextXAlignment.Left
		sLbl.TextTruncate = Enum.TextTruncate.AtEnd
		sLbl.Parent = row
	end

	local pill = Instance.new("Frame")
	pill.Size = UDim2.fromOffset(40, 22)
	pill.Position = UDim2.new(1, -52, 0.5, -11)
	pill.BackgroundColor3 = G.switchOff
	pill.BackgroundTransparency = 0.15
	pill.BorderSizePixel = 0
	pill.Parent = row
	corner(pill, 11)
	glassStroke(pill, 0.85, 1)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(16, 16)
	knob.Position = UDim2.fromOffset(3, 3)
	knob.BackgroundColor3 = G.text
	knob.BorderSizePixel = 0
	knob.Parent = pill
	corner(knob, 8)

	local val = false
	local function setVisual(v)
		val = v
		tween(pill, { BackgroundColor3 = v and G.green or G.switchOff })
		tween(knob, { Position = v and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3) })
	end

	row.MouseEnter:Connect(function() tween(row, { BackgroundTransparency = 0.55 }) end)
	row.MouseLeave:Connect(function() tween(row, { BackgroundTransparency = 1 }) end)
	row.MouseButton1Click:Connect(function()
		setVisual(not val)
		onToggle(val)
	end)

	return {
		set = setVisual,
		setSub = function(txt) if sLbl then sLbl.Text = txt end end,
	}
end

-- Real Dropdown Row (opens floating scrollable list)
local function addDropdownRow(box, titleText, initLabel, order, getOptions, currentValFn, onSelect)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 40)
	row.BackgroundTransparency = 1
	row.LayoutOrder = order
	row.Parent = box

	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(0.45, 0, 1, 0)
	t.Position = UDim2.fromOffset(12, 0)
	t.BackgroundTransparency = 1
	t.Text = titleText
	t.TextColor3 = G.text
	t.Font = Enum.Font.GothamMedium
	t.TextSize = 12
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Parent = row

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0.51, -12, 0, 26)
	btn.Position = UDim2.new(0.49, 0, 0.5, -13)
	btn.BackgroundColor3 = G.glass
	btn.BackgroundTransparency = 0.25
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = row
	corner(btn, 7)
	glassStroke(btn, 0.85, 1)

	local valLbl = Instance.new("TextLabel")
	valLbl.Size = UDim2.new(1, -24, 1, 0)
	valLbl.Position = UDim2.fromOffset(8, 0)
	valLbl.BackgroundTransparency = 1
	valLbl.Text = initLabel
	valLbl.TextColor3 = G.text
	valLbl.Font = Enum.Font.GothamMedium
	valLbl.TextSize = 11
	valLbl.TextXAlignment = Enum.TextXAlignment.Left
	valLbl.TextTruncate = Enum.TextTruncate.AtEnd
	valLbl.Parent = btn

	local arrow = Instance.new("TextLabel")
	arrow.Size = UDim2.fromOffset(16, 26)
	arrow.Position = UDim2.new(1, -18, 0, 0)
	arrow.BackgroundTransparency = 1
	arrow.Text = "v"
	arrow.TextColor3 = G.sub
	arrow.Font = Enum.Font.GothamBold
	arrow.TextSize = 11
	arrow.Parent = btn

	btn.MouseEnter:Connect(function() tween(btn, { BackgroundTransparency = 0.05 }) end)
	btn.MouseLeave:Connect(function() tween(btn, { BackgroundTransparency = 0.25 }) end)

	btn.MouseButton1Click:Connect(function()
		if dropOverlay.Visible and activeDropOwner == btn then
			closeDropdown()
			return
		end
		activeDropOwner = btn
		for _, c in ipairs(dropScroll:GetChildren()) do
			if c:IsA("TextButton") then c:Destroy() end
		end

		local opts = getOptions()
		local curVal = currentValFn()
		for i, opt in ipairs(opts) do
			local label = type(opt) == "table" and opt.label or tostring(opt)
			local value = type(opt) == "table" and opt.value or opt
			local isSel = (value == curVal)
			local itemBtn = Instance.new("TextButton")
			itemBtn.Size = UDim2.new(1, 0, 0, 26)
			itemBtn.BackgroundColor3 = isSel and G.accent or G.glass
			itemBtn.BackgroundTransparency = isSel and 0.25 or 0.5
			itemBtn.Text = "  " .. label
			itemBtn.TextColor3 = isSel and G.text or G.sub
			itemBtn.Font = isSel and Enum.Font.GothamBold or Enum.Font.GothamMedium
			itemBtn.TextSize = 11
			itemBtn.TextXAlignment = Enum.TextXAlignment.Left
			itemBtn.TextTruncate = Enum.TextTruncate.AtEnd
			itemBtn.AutoButtonColor = false
			itemBtn.LayoutOrder = i
			itemBtn.ZIndex = 47
			itemBtn.Parent = dropScroll
			corner(itemBtn, 6)
			itemBtn.MouseButton1Click:Connect(function()
				valLbl.Text = label
				closeDropdown()
				onSelect(value, label)
			end)
		end

		local w = math.max(190, btn.AbsoluteSize.X)
		local h = math.min(168, math.max(36, #opts * 29 + 8))
		local relX = btn.AbsolutePosition.X - main.AbsolutePosition.X
		local relY = (btn.AbsolutePosition.Y - main.AbsolutePosition.Y) + btn.AbsoluteSize.Y + 4
		if relY + h > main.AbsoluteSize.Y - 8 then
			relY = math.max(46, (btn.AbsolutePosition.Y - main.AbsolutePosition.Y) - h - 4)
		end
		if relX + w > main.AbsoluteSize.X - 8 then
			relX = main.AbsoluteSize.X - w - 8
		end
		dropMenu.Size = UDim2.fromOffset(w, h)
		dropMenu.Position = UDim2.fromOffset(relX, relY)
		dropOverlay.Visible = true
	end)

	return { setLabel = function(txt) valLbl.Text = txt end }
end

local function addInputRow(box, titleText, placeholder, defVal, order, onChange)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 40)
	row.BackgroundTransparency = 1
	row.LayoutOrder = order
	row.Parent = box

	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(0.54, 0, 1, 0)
	t.Position = UDim2.fromOffset(12, 0)
	t.BackgroundTransparency = 1
	t.Text = titleText
	t.TextColor3 = G.text
	t.Font = Enum.Font.GothamMedium
	t.TextSize = 12
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Parent = row

	local tb = Instance.new("TextBox")
	tb.Size = UDim2.new(0.42, -12, 0, 26)
	tb.Position = UDim2.new(0.58, 0, 0.5, -13)
	tb.BackgroundColor3 = G.input
	tb.BackgroundTransparency = 0.2
	tb.TextColor3 = G.text
	tb.PlaceholderColor3 = G.dim
	tb.PlaceholderText = placeholder
	tb.Text = defVal
	tb.ClearTextOnFocus = false
	tb.Font = Enum.Font.GothamMedium
	tb.TextSize = 11
	tb.Parent = row
	corner(tb, 7)
	glassStroke(tb, 0.85, 1)

	tb:GetPropertyChangedSignal("Text"):Connect(function()
		onChange(tb.Text)
	end)
	return tb
end

-- ==================== TAB 1: SUMMON & HATCH ====================
local pageSummon = createTab("Summon")

local secRoll = createSection(pageSummon, "Auto Roll Fighter", 1)
local rollCtrl = addToggleRow(secRoll, "Auto Roll (No Animation)", "Roll ke-0  |  Total: 0 pulls", 1, function(v)
	state.rollOn = v
	saved.rollOn = v
	saveConfig()
	if v then
		state.rollBatchCount = 0
		state.totalPulls = 0
	end
end)
addDivider(secRoll, 2)
addDropdownRow(
	secRoll,
	"Banner",
	saved.rollBanner,
	3,
	function() return { "Limited", "Standard" } end,
	function() return saved.rollBanner end,
	function(v)
		saved.rollBanner = v
		saveConfig()
	end
)
addDivider(secRoll, 4)
addDropdownRow(
	secRoll,
	"Jumlah per Roll",
	"x" .. tostring(saved.rollCount),
	5,
	function() return { { label = "x50", value = 50 }, { label = "x10", value = 10 }, { label = "x1", value = 1 } } end,
	function() return saved.rollCount end,
	function(v)
		saved.rollCount = v
		saveConfig()
	end
)
addDivider(secRoll, 6)
local function getRollTierOptions()
	local opts = {}
	for _, t in ipairs(Defs.SummonTiers or {}) do
		local c = tonumber(t.cost) or 100
		table.insert(opts, { label = string.format("%s (%d/pull)", t.name or string.upper(t.id), c), value = t.id })
	end
	if #opts == 0 then
		return {
			{ label = "NORMAL (100/pull)", value = "normal" },
			{ label = "GOLD (1500/pull)", value = "gold" },
			{ label = "DIAMOND (7500/pull)", value = "diamond" },
		}
	end
	return opts
end

local function rollTierLabel(id)
	for _, t in ipairs(Defs.SummonTiers or {}) do
		if t.id == id then
			return string.format("%s (%d/pull)", t.name or string.upper(t.id), tonumber(t.cost) or 100)
		end
	end
	return string.upper(tostring(id or "normal"))
end

local function getRollTierTbl(id)
	for _, t in ipairs(Defs.SummonTiers or {}) do
		if t.id == id then return t end
	end
	return nil
end

addDropdownRow(
	secRoll,
	"Luck Tier",
	rollTierLabel(saved.rollTier),
	7,
	getRollTierOptions,
	function() return saved.rollTier end,
	function(v)
		saved.rollTier = v
		saveConfig()
	end
)
addDivider(secRoll, 8)
local stopGemsBox = addInputRow(secRoll, "Stop di Min Gems", "25k / 25000 (0 = off)", tostring(saved.rollStopGems), 9, function(txt)
	saved.rollStopGems = parseGems(txt)
	saveConfig()
	rollCtrl.setSub(string.format("Stop min gems: %d  |  Total: %d pulls", saved.rollStopGems, state.totalPulls))
end)
addDivider(secRoll, 10)
local rollLogBox = Instance.new("Frame")
rollLogBox.Size = UDim2.new(1, 0, 0, 108)
rollLogBox.BackgroundTransparency = 1
rollLogBox.LayoutOrder = 11
rollLogBox.Parent = secRoll

local rollLogHdr = Instance.new("TextLabel")
rollLogHdr.Size = UDim2.new(1, -24, 0, 18)
rollLogHdr.Position = UDim2.fromOffset(12, 4)
rollLogHdr.BackgroundTransparency = 1
rollLogHdr.Text = "Log Limit / Mythic / Secret Terakhir"
rollLogHdr.TextColor3 = G.text
rollLogHdr.Font = Enum.Font.GothamMedium
rollLogHdr.TextSize = 11
rollLogHdr.TextXAlignment = Enum.TextXAlignment.Left
rollLogHdr.Parent = rollLogBox

local rollLogLbl = Instance.new("TextLabel")
rollLogLbl.Size = UDim2.new(1, -24, 0, 82)
rollLogLbl.Position = UDim2.fromOffset(12, 22)
rollLogLbl.BackgroundColor3 = G.input
rollLogLbl.BackgroundTransparency = 0.35
rollLogLbl.TextColor3 = G.sub
rollLogLbl.Font = Enum.Font.Code
rollLogLbl.TextSize = 11
rollLogLbl.TextXAlignment = Enum.TextXAlignment.Left
rollLogLbl.TextYAlignment = Enum.TextYAlignment.Top
rollLogLbl.TextWrapped = true
rollLogLbl.Parent = rollLogBox
corner(rollLogLbl, 7)

local rollLogPad = Instance.new("UIPadding")
rollLogPad.PaddingLeft = UDim.new(0, 8)
rollLogPad.PaddingRight = UDim.new(0, 8)
rollLogPad.PaddingTop = UDim.new(0, 5)
rollLogPad.Parent = rollLogLbl

local function formatRollLogs()
	if #saved.rollLogs == 0 then
		return "Belum ada pull Mythic / Limited / Secret."
	end
	return table.concat(saved.rollLogs, "\n")
end
rollLogLbl.Text = formatRollLogs()

local function recordRollResults(results)
	if type(results) ~= "table" then return end
	local changed = false
	for _, item in ipairs(results) do
		local key = item and item.key
		local ch = key and Defs.Chars[key]
		local isSecret = (key and Defs.IsSecret and Defs.IsSecret(key)) or (ch and ch.secret)
		local isLimited = ch and ch.limited
		local isDivine = ch and ch.divine
		local rarity = (ch and ch.rarity) or 1
		if isDivine or isSecret or isLimited or rarity >= 4 then
			local tag = isDivine and "DIVINE" or (isSecret and "SECRET") or (isLimited and "LIMITED") or "MYTHIC"
			local formInfo = Defs.Form and Defs.Form(key, false)
			local uName = (formInfo and formInfo.name) or (ch and ch.name) or tostring(key)
			table.insert(saved.rollLogs, 1, string.format("[%s] [%s] %s", os.date("%H:%M"), tag, uName))
			while #saved.rollLogs > 6 do
				table.remove(saved.rollLogs)
			end
			changed = true
		end
	end
	if changed then
		saveConfig()
		rollLogLbl.Text = formatRollLogs()
	end
end

local secHatch = createSection(pageSummon, "Auto Hatch Pet & Beast", 2)
local hatchCtrl = addToggleRow(secHatch, "Auto Hatch (No Animation)", "Hatched: 0", 1, function(v)
	state.hatchOn = v
	saved.hatchOn = v
	saveConfig()
	if v then state.hatchCount = 0 end
end)
addDivider(secHatch, 2)
addDropdownRow(
	secHatch,
	"Jenis Egg",
	saved.hatchKind == "beast" and "Beast Egg" or "Pet Egg",
	3,
	function() return { { label = "Pet Egg", value = "egg" }, { label = "Beast Egg", value = "beast" } } end,
	function() return saved.hatchKind end,
	function(v)
		saved.hatchKind = v
		saveConfig()
	end
)

local secVis = createSection(pageSummon, "Battle Visual", 3)
local cutinCtrl = addToggleRow(secVis, "No Skill Cut-In", "Hilangkan pop-up cut-in jurus", 1, function(v)
	pcall(function() SettingRemote:FireServer("opt", { name = "cutin", value = not v }) end)
	restoreId()
end)

-- ==================== TAB 2: CREST & GEAR ====================
local pageCrest = createTab("Crest & Gear")

local RARITY_OPTS = {
	{ label = "Epic+", value = 2 },
	{ label = "Legendary+", value = 3 },
	{ label = "Mythic+", value = 4 },
	{ label = "Secret", value = 5 },
}
local function rarityLabel(r)
	local info = Crests.Rarities[r]
	local nm = info and info.name or ("R" .. tostring(r))
	return nm .. (r < 5 and "+" or "")
end

local secCrest = createSection(pageCrest, "Auto Roll Crest (Bypass Pass & Animasi)", 1)
local crestCtrl = addToggleRow(secCrest, "Auto Roll Crest", "Otomatis keep/replace pending", 1, function(v)
	state.crestOn = v
	saved.crestOn = v
	saveConfig()
	if v then state.crestRolls = 0 end
end)
addDivider(secCrest, 2)
local crestUnitDrop = addDropdownRow(
	secCrest,
	"Target Unit",
	"-",
	3,
	getTeamList,
	function() return saved.crestUnitKey end,
	function(v)
		saved.crestUnitKey = v
		saveConfig()
	end
)
addDivider(secCrest, 4)
addDropdownRow(
	secCrest,
	"Target Rarity",
	rarityLabel(saved.crestMinRarity),
	5,
	function() return RARITY_OPTS end,
	function() return saved.crestMinRarity end,
	function(v)
		saved.crestMinRarity = v
		saveConfig()
	end
)

local TIER_OPTS = {
	{ label = "A+", value = "A" },
	{ label = "S+", value = "S" },
	{ label = "SS+", value = "SS" },
	{ label = "SSS+", value = "SSS" },
	{ label = "X", value = "X" },
}

local secGear = createSection(pageCrest, "Blacksmith Fast Auto-Reforge", 2)
local reforgeCtrl = addToggleRow(secGear, "Fast Auto-Reforge", "Skip jeda 0.25s", 1, function(v)
	state.reforgeOn = v
	saved.reforgeOn = v
	saveConfig()
end)
addDivider(secGear, 2)
local reforgeGearDrop = addDropdownRow(
	secGear,
	"Target Gear",
	"-",
	3,
	getGearList,
	function() return saved.reforgeGearId end,
	function(v)
		saved.reforgeGearId = v
		saveConfig()
	end
)
addDivider(secGear, 4)
addDropdownRow(
	secGear,
	"Target Tier",
	saved.reforgeTier .. (saved.reforgeTier ~= "X" and "+" or ""),
	5,
	function() return TIER_OPTS end,
	function() return saved.reforgeTier end,
	function(v)
		saved.reforgeTier = v
		saveConfig()
	end
)

-- ==================== TAB 3: AUTO LELANG ====================
local pageAH = createTab("Auto Lelang")

local secAHPick = createSection(pageAH, "Pilih Item dari Bag", 1)

local filterBar = Instance.new("Frame")
filterBar.Size = UDim2.new(1, 0, 0, 36)
filterBar.BackgroundTransparency = 1
filterBar.LayoutOrder = 1
filterBar.Parent = secAHPick

local fPad = Instance.new("UIPadding")
fPad.PaddingLeft = UDim.new(0, 10)
fPad.PaddingRight = UDim.new(0, 10)
fPad.PaddingTop = UDim.new(0, 7)
fPad.Parent = filterBar

local filterBtns = {}
for i, fname in ipairs({ "All", "Items", "Pets", "Gear" }) do
	local fb = Instance.new("TextButton")
	fb.Size = UDim2.new(0.2, -4, 0, 22)
	fb.Position = UDim2.new((i - 1) * 0.2, 0, 0, 0)
	fb.BackgroundColor3 = G.glass
	fb.BackgroundTransparency = 0.25
	fb.Text = fname
	fb.TextColor3 = G.sub
	fb.Font = Enum.Font.GothamMedium
	fb.TextSize = 10
	fb.AutoButtonColor = false
	fb.Parent = filterBar
	corner(fb, 6)
	filterBtns[fname] = fb
end

local ahRefBtn = Instance.new("TextButton")
ahRefBtn.Size = UDim2.new(0.2, 0, 0, 22)
ahRefBtn.Position = UDim2.new(0.8, 0, 0, 0)
ahRefBtn.BackgroundColor3 = G.glass
ahRefBtn.BackgroundTransparency = 0.2
ahRefBtn.Text = "Refresh"
ahRefBtn.TextColor3 = G.text
ahRefBtn.Font = Enum.Font.GothamMedium
ahRefBtn.TextSize = 10
ahRefBtn.AutoButtonColor = false
ahRefBtn.Parent = filterBar
corner(ahRefBtn, 6)
glassStroke(ahRefBtn, 0.86, 1)

local ahScroll = Instance.new("ScrollingFrame")
ahScroll.Size = UDim2.new(1, 0, 0, 108)
ahScroll.BackgroundTransparency = 1
ahScroll.BorderSizePixel = 0
ahScroll.ScrollBarThickness = 3
ahScroll.ScrollBarImageColor3 = G.accent
ahScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
ahScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
ahScroll.LayoutOrder = 2
ahScroll.Parent = secAHPick

local ahLay = Instance.new("UIListLayout")
ahLay.Padding = UDim.new(0, 3)
ahLay.Parent = ahScroll
local ahPad = Instance.new("UIPadding")
ahPad.PaddingLeft = UDim.new(0, 10)
ahPad.PaddingRight = UDim.new(0, 10)
ahPad.PaddingBottom = UDim.new(0, 8)
ahPad.Parent = ahScroll

local secAHRun = createSection(pageAH, "Pengaturan & Jalankan Lelang", 2)

local inputRow = Instance.new("Frame")
inputRow.Size = UDim2.new(1, 0, 0, 42)
inputRow.BackgroundTransparency = 1
inputRow.LayoutOrder = 1
inputRow.Parent = secAHRun

local function mkInput(xScale, wScale, placeholder, defVal)
	local tb = Instance.new("TextBox")
	tb.Size = UDim2.new(wScale, -6, 0, 28)
	tb.Position = UDim2.new(xScale, 10, 0.5, -14)
	tb.BackgroundColor3 = G.input
	tb.BackgroundTransparency = 0.22
	tb.TextColor3 = G.text
	tb.PlaceholderColor3 = G.dim
	tb.PlaceholderText = placeholder
	tb.Text = defVal
	tb.ClearTextOnFocus = false
	tb.Font = Enum.Font.GothamMedium
	tb.TextSize = 11
	tb.Parent = inputRow
	corner(tb, 7)
	glassStroke(tb, 0.85, 1)
	return tb
end

local ahQtyBox = mkInput(0, 0.19, "Qty", tostring(saved.ahQty))
local ahPriceBox = mkInput(0.19, 0.30, "Harga", fmtDots(saved.ahPrice))
local ahBuyBox = mkInput(0.49, 0.27, "BuyNow", saved.ahBuyNow > 0 and fmtDots(saved.ahBuyNow) or "")

ahQtyBox:GetPropertyChangedSignal("Text"):Connect(function()
	saved.ahQty = math.max(1, math.floor(tonumber(ahQtyBox.Text) or 1))
	saveConfig()
end)
ahPriceBox:GetPropertyChangedSignal("Text"):Connect(function()
	saved.ahPrice = parsePrice(ahPriceBox.Text)
	saveConfig()
end)
ahPriceBox.FocusLost:Connect(function()
	saved.ahPrice = parsePrice(ahPriceBox.Text)
	if saved.ahPrice > 0 then ahPriceBox.Text = fmtDots(saved.ahPrice) end
	saveConfig()
end)
ahBuyBox:GetPropertyChangedSignal("Text"):Connect(function()
	saved.ahBuyNow = parsePrice(ahBuyBox.Text)
	saveConfig()
end)
ahBuyBox.FocusLost:Connect(function()
	saved.ahBuyNow = parsePrice(ahBuyBox.Text)
	ahBuyBox.Text = saved.ahBuyNow > 0 and fmtDots(saved.ahBuyNow) or ""
	saveConfig()
end)

local ahFillBtn = Instance.new("TextButton")
ahFillBtn.Size = UDim2.new(0.24, -14, 0, 28)
ahFillBtn.Position = UDim2.new(0.76, 4, 0.5, -14)
ahFillBtn.BackgroundColor3 = G.glass
ahFillBtn.BackgroundTransparency = 0.2
ahFillBtn.Text = "Max/Min"
ahFillBtn.TextColor3 = G.text
ahFillBtn.Font = Enum.Font.GothamMedium
ahFillBtn.TextSize = 10
ahFillBtn.AutoButtonColor = false
ahFillBtn.Parent = inputRow
corner(ahFillBtn, 7)
glassStroke(ahFillBtn, 0.85, 1)

addDivider(secAHRun, 2)
local DUR_OPTS = {
	{ label = "15M", value = 1 },
	{ label = "30M", value = 2 },
	{ label = "1H", value = 3 },
	{ label = "2H", value = 4 },
}
addDropdownRow(
	secAHRun,
	"Durasi Lelang",
	(DUR_OPTS[saved.ahHoursIdx] and DUR_OPTS[saved.ahHoursIdx].label) or "15M",
	3,
	function() return DUR_OPTS end,
	function() return saved.ahHoursIdx end,
	function(v)
		saved.ahHoursIdx = v
		saveConfig()
	end
)
addDivider(secAHRun, 4)
local ahToggleCtrl = addToggleRow(secAHRun, "Auto Lelang (Anti-Mental)", "Pilih item lalu nyalakan", 5, function(v)
	state.ahOn = v
	saved.ahOn = v
	saveConfig()
	if v then
		state.ahAttempts = 0
		state.ahFails = 0
	end
end)

-- ==================== TAB 4: RAMEN (MAKANAN) ====================
local pageRamen = createTab("Ramen")

local function getMealOptions()
	local d = PlayerData.Get()
	local out = {}
	for _, m in ipairs(Ramen.Meals or {}) do
		local maxC = d and Ramen.MaxCook(d, m.id) or 0
		local bag = d and Ramen.Food(d, m.id) or 0
		table.insert(out, {
			value = m.id,
			label = string.format("%s (%s) [Bag:%d | Masak:%d]", m.name, m.text, bag, maxC),
		})
	end
	restoreId()
	return out
end

local function mealLabelById(id)
	local m = Ramen.MealById and Ramen.MealById[id]
	return m and (m.name .. " (" .. m.text .. ")") or tostring(id)
end

local secRamen = createSection(pageRamen, "Auto Masak & Makan Otomatis", 1)
local ramenMealDrop = addDropdownRow(
	secRamen,
	"Pilih Makanan",
	mealLabelById(saved.ramenMealId),
	1,
	getMealOptions,
	function() return saved.ramenMealId end,
	function(v)
		saved.ramenMealId = v
		saveConfig()
	end
)
addDivider(secRamen, 2)
local ramenCookCtrl = addToggleRow(secRamen, "Auto Masak Makanan", "Masak maksimal sesuai bahan", 3, function(v)
	state.ramenCookOn = v
	saved.ramenCookOn = v
	saveConfig()
	if v then state.ramenCooked = 0 end
end)
addDivider(secRamen, 4)
local ramenEatCtrl = addToggleRow(secRamen, "Auto Pakai / Makan", "Otomatis makan saat buff habis / <= 60s", 5, function(v)
	state.ramenEatOn = v
	saved.ramenEatOn = v
	saveConfig()
end)

-- ==================== TAB 5: RAID & GEMS TRACKER ====================
local pageRaid = createTab("Raid")

local function getRaidBossOptions()
	local opts = {}
	for _, bKey in ipairs(Raid.List or {}) do
		local info = Raid.Bosses and Raid.Bosses[bKey]
		table.insert(opts, { label = (info and info.name) or tostring(bKey), value = bKey })
	end
	if #opts == 0 then
		for k, info in pairs(Raid.Bosses or {}) do
			table.insert(opts, { label = info.name or tostring(k), value = k })
		end
	end
	return opts
end

local function raidBossLabel(bKey)
	local info = Raid.Bosses and Raid.Bosses[bKey]
	return (info and info.name) or tostring(bKey)
end

local function getRaidDiffOptions()
	local opts = {}
	for i, d in ipairs(Raid.Diffs or {}) do
		table.insert(opts, { label = d.name or tostring(i), value = i })
	end
	return opts
end

local function raidDiffLabel(idx)
	local d = Raid.Diffs and Raid.Diffs[idx]
	return (d and d.name) or tostring(idx)
end

local secRaid = createSection(pageRaid, "Auto Boss Raid", 1)
local raidCtrl = addToggleRow(secRaid, "Auto Boss Raid", "Buat & mulai raid otomatis", 1, function(v)
	state.raidOn = v
	saved.raidOn = v
	saveConfig()
end)
addDivider(secRaid, 2)
addDropdownRow(
	secRaid,
	"Boss Raid",
	raidBossLabel(saved.raidBossKey),
	3,
	getRaidBossOptions,
	function() return saved.raidBossKey end,
	function(v)
		saved.raidBossKey = v
		saveConfig()
	end
)
addDivider(secRaid, 4)
addDropdownRow(
	secRaid,
	"Difficulty",
	raidDiffLabel(saved.raidDiffIdx),
	5,
	getRaidDiffOptions,
	function() return saved.raidDiffIdx end,
	function(v)
		saved.raidDiffIdx = v
		saveConfig()
	end
)
addDivider(secRaid, 6)
local rushCtrl = addToggleRow(secRaid, "Auto Boss Rush", "Masuk saat ready, selesai balik Raid", 7, function(v)
	state.rushOn = v
	saved.rushOn = v
	saveConfig()
	if not v then state.rushBusy = false end
end)

local secGems = createSection(pageRaid, "Perkiraan Gems (DM) Tracker", 2)
local gemStatFrame = Instance.new("Frame")
gemStatFrame.Size = UDim2.new(1, 0, 0, 54)
gemStatFrame.BackgroundTransparency = 1
gemStatFrame.LayoutOrder = 1
gemStatFrame.Parent = secGems

local gemGainLbl = Instance.new("TextLabel")
gemGainLbl.Size = UDim2.new(1, -24, 0, 20)
gemGainLbl.Position = UDim2.fromOffset(12, 6)
gemGainLbl.BackgroundTransparency = 1
gemGainLbl.Text = "Gems didapat: +0  |  Durasi: 00:00"
gemGainLbl.TextColor3 = G.text
gemGainLbl.Font = Enum.Font.GothamMedium
gemGainLbl.TextSize = 12
gemGainLbl.TextXAlignment = Enum.TextXAlignment.Left
gemGainLbl.Parent = gemStatFrame

local gemRateLbl = Instance.new("TextLabel")
gemRateLbl.Size = UDim2.new(1, -24, 0, 20)
gemRateLbl.Position = UDim2.fromOffset(12, 28)
gemRateLbl.BackgroundTransparency = 1
gemRateLbl.Text = "Estimasi: ~0 / Jam  |  ~0 / Hari"
gemRateLbl.TextColor3 = G.green
gemRateLbl.Font = Enum.Font.GothamBold
gemRateLbl.TextSize = 12
gemRateLbl.TextXAlignment = Enum.TextXAlignment.Left
gemRateLbl.Parent = gemStatFrame

addDivider(secGems, 2)
local gemResetRow = Instance.new("Frame")
gemResetRow.Size = UDim2.new(1, 0, 0, 38)
gemResetRow.BackgroundTransparency = 1
gemResetRow.LayoutOrder = 3
gemResetRow.Parent = secGems

local gemResetBtn = Instance.new("TextButton")
gemResetBtn.Size = UDim2.new(1, -24, 0, 26)
gemResetBtn.Position = UDim2.fromOffset(12, 6)
gemResetBtn.BackgroundColor3 = G.input
gemResetBtn.BackgroundTransparency = 0.2
gemResetBtn.Text = "Reset Counter Gems"
gemResetBtn.TextColor3 = G.text
gemResetBtn.Font = Enum.Font.GothamMedium
gemResetBtn.TextSize = 11
gemResetBtn.AutoButtonColor = false
gemResetBtn.Parent = gemResetRow
corner(gemResetBtn, 7)
glassStroke(gemResetBtn, 0.85, 1)

local secHop = createSection(pageRaid, "Hop Server", 3)
local hopRow = Instance.new("Frame")
hopRow.Size = UDim2.new(1, 0, 0, 56)
hopRow.BackgroundTransparency = 1
hopRow.LayoutOrder = 1
hopRow.Parent = secHop

local hopBtn = Instance.new("TextButton")
hopBtn.Size = UDim2.new(1, -24, 0, 28)
hopBtn.Position = UDim2.fromOffset(12, 6)
hopBtn.BackgroundColor3 = G.accent
hopBtn.BackgroundTransparency = 0.25
hopBtn.Text = "Hop Server"
hopBtn.TextColor3 = G.text
hopBtn.Font = Enum.Font.GothamBold
hopBtn.TextSize = 12
hopBtn.AutoButtonColor = false
hopBtn.Parent = hopRow
corner(hopBtn, 7)
glassStroke(hopBtn, 0.8, 1)

local hopStatusLbl = Instance.new("TextLabel")
hopStatusLbl.Size = UDim2.new(1, -24, 0, 16)
hopStatusLbl.Position = UDim2.fromOffset(12, 37)
hopStatusLbl.BackgroundTransparency = 1
hopStatusLbl.Text = "Pindah ke server lain (hindari server saat ini)"
hopStatusLbl.TextColor3 = G.sub
hopStatusLbl.Font = Enum.Font.Gotham
hopStatusLbl.TextSize = 10
hopStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
hopStatusLbl.Parent = hopRow

local hopping = false
local hopPool = {}
local hopTries = 0

local function tryNextHop()
	if #hopPool > 0 and hopTries < 3 then
		hopTries += 1
		local idx = math.random(1, #hopPool)
		local pick = table.remove(hopPool, idx)
		hopStatusLbl.Text = string.format("Teleporting (#%d)...", hopTries)
		local okT, errT = pcall(function()
			TeleportService:TeleportToPlaceInstance(game.PlaceId, pick, Players.LocalPlayer)
		end)
		if not okT then
			restoreId()
			hopStatusLbl.Text = "Gagal TP: " .. tostring(errT):sub(1, 60)
			hopping = false
		end
	elseif hopTries < 4 then
		hopTries = 4
		hopStatusLbl.Text = "Fallback Teleport..."
		local okT, errT = pcall(function()
			TeleportService:Teleport(game.PlaceId, Players.LocalPlayer)
		end)
		if not okT then
			restoreId()
			hopStatusLbl.Text = "Gagal TP: " .. tostring(errT):sub(1, 60)
			hopping = false
		end
	else
		hopStatusLbl.Text = "Gagal hop (server penuh/restricted). Klik lagi."
		hopping = false
	end
end

trackConn(TeleportService.TeleportInitFailed:Connect(function(_, result, errMsg)
	if not hopping then return end
	restoreId()
	hopStatusLbl.Text = string.format("TP ditolak (%s), coba server lain...", tostring(result.Name))
	task.delay(0.6, function()
		if isAlive() and hopping then
			tryNextHop()
		end
	end)
end))

hopBtn.MouseButton1Click:Connect(function()
	if hopping then return end
	hopping = true
	hopTries = 0
	table.clear(hopPool)
	hopStatusLbl.Text = "Mencari server lain..."
	task.spawn(function()
		local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100", game.PlaceId)
		local okH, raw = pcall(function() return game:HttpGet(url) end)
		if okH and type(raw) == "string" then
			local okJ, data = pcall(function() return HttpService:JSONDecode(raw) end)
			if okJ and type(data) == "table" and type(data.data) == "table" then
				for _, s in ipairs(data.data) do
					local pl = tonumber(s.playing) or 0
					local mx = tonumber(s.maxPlayers) or 0
					if type(s) == "table" and s.id and s.id ~= game.JobId and s.ping ~= nil and pl >= 2 and pl < (mx - 1) then
						table.insert(hopPool, s.id)
					end
				end
			end
		end
		restoreId()
		tryNextHop()
	end)
end)

local secClaim = createSection(pageRaid, "Auto Claim", 4)
local claimCtrl = addToggleRow(secClaim, "Auto Claim Rewards", "Claim quests, achievements & daily (tiap 30s)", 1, function(v)
	state.claimOn = v
	saved.claimOn = v
	saveConfig()
end)

-- Super Low Mode: no 3D, sembunyikan UI game, FPS 5, matikan VFX/SFX/Text spawner (hemat CPU & RAM)
local lowFxPrev = {}
local lowOrig = nil
local noop = function() end
local function applyLowMode(on)
	pcall(function() RunService:Set3dRenderingEnabled(not on) end)
	if typeof(setfpscap) == "function" then pcall(setfpscap, on and 5 or 60) end
	local pg = Players.LocalPlayer and Players.LocalPlayer:FindFirstChild("PlayerGui")
	local rb = pg and pg:FindFirstChild("RollBrawl")
	if rb and rb:IsA("ScreenGui") then rb.Enabled = not on end
	for _, e in ipairs(Lighting:GetChildren()) do
		if e:IsA("PostEffect") then
			if on then
				if lowFxPrev[e] == nil then lowFxPrev[e] = e.Enabled end
				e.Enabled = false
			elseif lowFxPrev[e] ~= nil then
				e.Enabled = lowFxPrev[e]
			end
		end
	end

	local okPE, PE = pcall(require, ReplicatedStorage.Client.PixelEffects)
	local okF, Field = pcall(require, ReplicatedStorage.Client.Field)
	local okBA, BA = pcall(require, ReplicatedStorage.Client.BattleAudio)
	local okUgs, ugs = pcall(function() return UserSettings():GetService("UserGameSettings") end)

	if on then
		if not lowOrig then
			lowOrig = { pe = {}, field = {}, ba = {} }
			if okPE and type(PE) == "table" then
				if type(PE.Opts) == "table" then
					lowOrig.peOpts = { fx = PE.Opts.fx, shake = PE.Opts.shake, nums = PE.Opts.nums, flash = PE.Opts.flash }
				end
				for _, k in ipairs({ "Bits", "Flash", "Shake", "Dim" }) do
					if type(PE[k]) == "function" then lowOrig.pe[k] = PE[k] end
				end
			end
			if okF and type(Field) == "table" then
				lowOrig.animFps = Field.AnimFps
				for _, k in ipairs({ "PopNumber", "PText", "ReadyAura" }) do
					if type(Field[k]) == "function" then lowOrig.field[k] = Field[k] end
				end
			end
			if okBA and type(BA) == "table" then
				for _, k in ipairs({ "Event", "Theme" }) do
					if type(BA[k]) == "function" then lowOrig.ba[k] = BA[k] end
				end
			end
			if okUgs and ugs then lowOrig.vol = ugs.MasterVolume end
		end
		if okPE and type(PE) == "table" then
			if type(PE.Opts) == "table" then
				PE.Opts.fx = 0; PE.Opts.shake = false; PE.Opts.nums = false; PE.Opts.flash = false
			end
			for k in pairs(lowOrig.pe) do PE[k] = noop end
		end
		if okF and type(Field) == "table" then
			Field.AnimFps = 1
			for k in pairs(lowOrig.field) do Field[k] = noop end
		end
		if okBA and type(BA) == "table" then
			for k in pairs(lowOrig.ba) do BA[k] = noop end
		end
		if okUgs and ugs then pcall(function() ugs.MasterVolume = 0 end) end
		pcall(collectgarbage, "collect")
	else
		table.clear(lowFxPrev)
		if lowOrig then
			if okPE and type(PE) == "table" then
				if type(PE.Opts) == "table" and lowOrig.peOpts then
					for k, v in pairs(lowOrig.peOpts) do PE.Opts[k] = v end
				end
				for k, fn in pairs(lowOrig.pe) do PE[k] = fn end
			end
			if okF and type(Field) == "table" then
				if lowOrig.animFps ~= nil then Field.AnimFps = lowOrig.animFps end
				for k, fn in pairs(lowOrig.field) do Field[k] = fn end
			end
			if okBA and type(BA) == "table" then
				for k, fn in pairs(lowOrig.ba) do BA[k] = fn end
			end
			if okUgs and ugs and lowOrig.vol ~= nil then pcall(function() ugs.MasterVolume = lowOrig.vol end) end
			lowOrig = nil
		end
	end
	restoreId()
end

local secPerf = createSection(pageRaid, "Performa", 5)
local lowCtrl = addToggleRow(secPerf, "Super Low Mode (AFK)", "No 3D, hide UI, matikan VFX/SFX, FPS 5", 1, function(v)
	saved.lowOn = v
	saveConfig()
	applyLowMode(v)
end)

-- ==================== STATE SYNC & HANDLERS ====================
local function rebuildAHList()
	state.ahItems = scanSellables(saved.ahFilter)
	restoreId()
	for _, c in ipairs(ahScroll:GetChildren()) do
		if c:IsA("TextButton") then c:Destroy() end
	end

	local wantKey = (state.ahSelected and (state.ahSelected.k .. ":" .. tostring(state.ahSelected.id))) or saved.ahSelectedKey
	local found = false
	for _, item in ipairs(state.ahItems) do
		local key = item.k .. ":" .. tostring(item.id)
		if wantKey and key == wantKey then
			state.ahSelected = item
			saved.ahSelectedKey = key
			found = true
			break
		end
	end
	if not found then
		if wantKey then
			state.ahSelected = nil
			saved.ahSelectedKey = nil
		else
			state.ahSelected = state.ahItems[1]
			saved.ahSelectedKey = state.ahSelected and (state.ahSelected.k .. ":" .. tostring(state.ahSelected.id)) or nil
		end
	end

	for idx, item in ipairs(state.ahItems) do
		local isSel = (state.ahSelected == item)
		local r = Instance.new("TextButton")
		r.Size = UDim2.new(1, 0, 0, 24)
		r.BackgroundColor3 = isSel and G.accent or G.input
		r.BackgroundTransparency = isSel and 0.25 or 0.35
		r.Text = string.format("  [%s]  %s", item.tag, item.label)
		r.TextColor3 = isSel and G.text or G.sub
		r.Font = isSel and Enum.Font.GothamBold or Enum.Font.Gotham
		r.TextSize = 11
		r.TextXAlignment = Enum.TextXAlignment.Left
		r.TextTruncate = Enum.TextTruncate.AtEnd
		r.AutoButtonColor = false
		r.LayoutOrder = idx
		r.Parent = ahScroll
		corner(r, 6)
		r.MouseButton1Click:Connect(function()
			state.ahSelected = item
			saved.ahSelectedKey = item.k .. ":" .. tostring(item.id)
			saved.ahQty = math.clamp(saved.ahQty, 1, item.max)
			ahQtyBox.Text = tostring(saved.ahQty)
			saveConfig()
			for _, b in ipairs(ahScroll:GetChildren()) do
				if b:IsA("TextButton") then
					local active = (b == r)
					b.BackgroundColor3 = active and G.accent or G.input
					b.BackgroundTransparency = active and 0.25 or 0.35
					b.TextColor3 = active and G.text or G.sub
					b.Font = active and Enum.Font.GothamBold or Enum.Font.Gotham
				end
			end
			ahToggleCtrl.setSub("Dipilih: " .. item.label)
		end)
	end

	for fname, fb in pairs(filterBtns) do
		local act = (fname == saved.ahFilter)
		fb.BackgroundColor3 = act and G.accent or G.glass
		fb.BackgroundTransparency = 0.25
		fb.TextColor3 = act and G.text or G.sub
	end
	ahToggleCtrl.setSub(string.format("%d item siap (%s)", #state.ahItems, saved.ahFilter))
end

for fname, fb in pairs(filterBtns) do
	fb.MouseButton1Click:Connect(function()
		saved.ahFilter = fname
		saveConfig()
		rebuildAHList()
	end)
end
ahRefBtn.MouseButton1Click:Connect(rebuildAHList)

ahFillBtn.MouseButton1Click:Connect(function()
	local cur = state.ahSelected
	if not cur then return end
	saved.ahQty = cur.max
	local item = (cur.k == "stack") and { k = "stack", t = cur.id, n = saved.ahQty } or cur.sample
	local minP = Auction.Start(item, 0)
	if not minP then
		local ok, p = pcall(Auction.MinPrice, item)
		minP = ok and p or 100
	end
	restoreId()
	saved.ahPrice = math.max(1, math.floor(tonumber(minP) or 100))
	ahQtyBox.Text = tostring(saved.ahQty)
	ahPriceBox.Text = fmtDots(saved.ahPrice)
	saveConfig()
	ahToggleCtrl.setSub(string.format("Set Qty %d  |  Min %s gems", saved.ahQty, fmtDots(saved.ahPrice)))
end)

local minimized = false
minBtn.MouseButton1Click:Connect(function()
	closeDropdown()
	minimized = not minimized
	sidebar.Visible = not minimized
	content.Visible = not minimized
	tween(main, { Size = minimized and UDim2.fromOffset(260, 44) or UDim2.fromOffset(556, 420) })
	minBtn.Text = minimized and "+" or "-"
end)

trackConn(UserInputService.InputBegan:Connect(function(inp, gp)
	if not gp and inp.KeyCode == Enum.KeyCode.RightShift then
		sg.Enabled = not sg.Enabled
	end
end))

local function cleanup()
	state.alive = false
	state.rollOn = false
	state.hatchOn = false
	state.crestOn = false
	state.reforgeOn = false
	state.ahOn = false
	state.ramenCookOn = false
	state.ramenEatOn = false
	state.raidOn = false
	state.rushOn = false
	state.rushBusy = false
	state.claimOn = false
	if saved.lowOn then pcall(applyLowMode, false) end
	for _, c in ipairs(state.conns) do
		pcall(function() c:Disconnect() end)
	end
	for _, th in ipairs(state.threads) do
		pcall(task.cancel, th)
	end
	table.clear(state.conns)
	table.clear(state.threads)
	restoreId()
	if sg and sg.Parent then pcall(sg.Destroy, sg) end
end
shared.APLHubCleanup = cleanup
closeBtn.MouseButton1Click:Connect(cleanup)

-- ==================== WORKER LOOPS (BOUND TO MY_TOKEN + XPCALL) ====================

local function runSafeWorker(flagKey, ctrl, stepFn)
	spawnWorker(function()
		while isAlive() do
			if state[flagKey] then
				local okStep, errStep = xpcall(stepFn, debug.traceback)
				if not okStep then
					restoreId()
					state[flagKey] = false
					ctrl.set(false)
					ctrl.setSub("ERR: " .. tostring(errStep):sub(1, 90))
					warn("[APLHub] " .. flagKey .. ": " .. tostring(errStep))
					task.wait(0.3)
				end
			else
				task.wait(0.15)
			end
		end
	end)
end

runSafeWorker("rollOn", rollCtrl, function()
	saved.rollStopGems = parseGems(stopGemsBox.Text)
	local d = PlayerData.Get()
	local gems = tonumber(d and d.gems) or 0
	local tierId = saved.rollTier or "normal"
	local tierTbl = getRollTierTbl(tierId)
	local cost = tonumber(Defs.SummonCost(d, saved.rollCount, nil, tierTbl)) or (saved.rollCount * 100)
	restoreId()

	if saved.rollStopGems > 0 and (gems - cost) < saved.rollStopGems then
		state.rollOn = false
		rollCtrl.set(false)
		rollCtrl.setSub(string.format("Stop: Gems %d (batas %d)  |  Total: %d pulls", gems, saved.rollStopGems, state.totalPulls))
		return
	end

	local live = BannerUI.Live()
	local bannerId = (saved.rollBanner == "Limited" and live[1] and live[1].id) or nil
	local featured = (not bannerId) and BannerUI.FeaturedNow() or nil
	local waitCd = (Defs.SummonWait(saved.rollCount) or 2) + 0.1
	local ok, res = pcall(function()
		return RollRemote:InvokeServer(saved.rollCount, bannerId, nil, featured, tierId)
	end)
	restoreId()
	if not isAlive() then return end
	if ok and type(res) == "table" and res.ok then
		state.rollBatchCount += 1
		state.totalPulls += saved.rollCount
		recordRollResults(res.results)
		rollCtrl.setSub(string.format("Roll ke-%d (x%d)  |  Total: %d pulls", state.rollBatchCount, saved.rollCount, state.totalPulls))
	else
		local err = (type(res) == "table" and (res.err or res.msg)) or "Gems kurang / cooldown"
		rollCtrl.setSub(string.format("Roll ke-%d  |  %s", state.rollBatchCount, tostring(err)))
	end
	task.wait(waitCd)
end)

runSafeWorker("hatchOn", hatchCtrl, function()
	local d = PlayerData.Get()
	local have = d and Pets.Eggs(d, saved.hatchKind) or 0
	local room = d and Pets.Room(d) or 0
	local batch = math.min(have, room, Pets.HatchMany)
	restoreId()
	if batch < 1 then
		state.hatchOn = false
		hatchCtrl.set(false)
		hatchCtrl.setSub(have < 1 and "Egg habis" or "Pet bag penuh")
	else
		local action = (saved.hatchKind == "beast") and "beast" or "hatch"
		local ok, res = pcall(function()
			return PetRemote:InvokeServer(action, batch)
		end)
		restoreId()
		if not isAlive() then return end
		if ok and type(res) == "table" and res.results then
			state.hatchCount += #res.results
			hatchCtrl.setSub(string.format("Hatched +%d  |  Total: %d", #res.results, state.hatchCount))
		else
			state.hatchOn = false
			hatchCtrl.set(false)
			hatchCtrl.setSub(tostring(type(res) == "table" and res.msg or "Gagal"))
		end
	end
	task.wait(0.05)
end)

runSafeWorker("crestOn", crestCtrl, function()
	local d = PlayerData.Get()
	local charKey = saved.crestUnitKey
	local tokens = d and tonumber(d.crestTokens) or 0
	local cost = Crests.RollCost or 1
	local uName = fighterName(d, charKey)
	restoreId()
	if not charKey then
		state.crestOn = false
		crestCtrl.set(false)
		crestCtrl.setSub("Pilih unit dulu")
	elseif tokens < cost then
		state.crestOn = false
		crestCtrl.set(false)
		crestCtrl.setSub("Crest Token habis")
	else
		local ok, res = pcall(function()
			return CrestRemote:InvokeServer("roll", charKey)
		end)
		if not isAlive() then return end
		local r = ok and type(res) == "table" and res.ok and res.res or nil
		local def = r and Crests.Defs[r.crest] or nil
		if not def then
			restoreId()
			state.crestOn = false
			crestCtrl.set(false)
			crestCtrl.setSub(tostring(type(res) == "table" and res.msg or "Error"))
		else
			state.crestRolls += 1
			local oldR = r.old and Crests.Defs[r.old] and Crests.Defs[r.old].r or 0
			local rarName = Crests.Rarities[def.r] and Crests.Rarities[def.r].name or ("R" .. def.r)
			if r.pending then
				local choice = (def.r >= saved.crestMinRarity or def.r > oldR) and "replace" or "keep"
				pcall(function() CrestRemote:InvokeServer(choice) end)
			end
			restoreId()
			crestCtrl.setSub(string.format("#%d  %s  |  %s (%s)", state.crestRolls, uName, tostring(def.name), rarName))
			if def.r >= saved.crestMinRarity then
				state.crestOn = false
				crestCtrl.set(false)
				crestCtrl.setSub(string.format("TARGET HIT #%d  |  %s (%s)", state.crestRolls, tostring(def.name), rarName))
			end
		end
	end
end)

runSafeWorker("reforgeOn", reforgeCtrl, function()
	local gId = saved.reforgeGearId
	local tier = saved.reforgeTier
	if not gId then
		state.reforgeOn = false
		reforgeCtrl.set(false)
		reforgeCtrl.setSub("Belum ada gear")
	else
		local ok, res = pcall(function()
			return GearRemote:InvokeServer("autoreforge", { gId, tier })
		end)
		restoreId()
		if not isAlive() then return end
		local ex = ok and type(res) == "table" and res.ok and res.extra or nil
		if not ex then
			state.reforgeOn = false
			reforgeCtrl.set(false)
			reforgeCtrl.setSub(tostring(type(res) == "table" and res.msg or "Error"))
		elseif ex.hit then
			state.reforgeOn = false
			reforgeCtrl.set(false)
			reforgeCtrl.setSub("Target Tier " .. tier .. "+ tercapai!")
		elseif ex.out then
			state.reforgeOn = false
			reforgeCtrl.set(false)
			reforgeCtrl.setSub("Ore habis")
		else
			reforgeCtrl.setSub("Reforge berjalan  |  target " .. tier .. "+")
		end
	end
end)

runSafeWorker("ramenCookOn", ramenCookCtrl, function()
	local d = PlayerData.Get()
	local id = saved.ramenMealId
	local maxCook = d and Ramen.MaxCook(d, id) or 0
	local inBag = d and Ramen.Food(d, id) or 0
	restoreId()
	if maxCook < 1 then
		ramenCookCtrl.setSub(string.format("Bahan habis  |  Bag: %d  |  Dimasak: %d", inBag, state.ramenCooked))
		task.wait(1)
		return
	end
	local qty = math.min(maxCook, 50)
	local ok, res = pcall(function()
		return RamenRemote:InvokeServer("cook", id, qty)
	end)
	restoreId()
	if not isAlive() then return end
	if ok and type(res) == "table" and res.ok then
		state.ramenCooked += qty
		ramenCookCtrl.setSub(string.format("Masak +%d %s  |  Total: %d", qty, mealLabelById(id), state.ramenCooked))
	else
		ramenCookCtrl.setSub("Masak tunggu: " .. tostring(type(res) == "table" and res.msg or "error"))
	end
	task.wait(0.35)
end)

runSafeWorker("ramenEatOn", ramenEatCtrl, function()
	local d = PlayerData.Get()
	local id = saved.ramenMealId
	local curMeal, left = Ramen.Meal(d)
	local inBag = d and Ramen.Food(d, id) or 0
	local timeTxt = (curMeal and left and left > 0) and Ramen.TimeText(left) or "0s"
	restoreId()

	local needEat = (not curMeal) or (left or 0) <= 60
	if needEat then
		if inBag < 1 then
			ramenEatCtrl.setSub("Makanan habis di bag - nyalakan Auto Masak")
			task.wait(1.5)
			return
		end
		local ok, res = pcall(function()
			return RamenRemote:InvokeServer("eat", id, true)
		end)
		restoreId()
		if not isAlive() then return end
		if ok and type(res) == "table" and res.ok then
			local newLeft = Ramen.TimeText(res.left or Ramen.Duration or 3600)
			restoreId()
			ramenEatCtrl.setSub(string.format("Dipakai: %s (%s)", mealLabelById(id), newLeft))
		else
			ramenEatCtrl.setSub("Gagal makan: " .. tostring(type(res) == "table" and res.msg or "error"))
		end
		task.wait(1)
	else
		ramenEatCtrl.setSub(string.format("Aktif: %s (%s)  |  Bag: %d", curMeal.name, timeTxt, inBag))
		task.wait(2)
	end
end)

local function stopAH(msg)
	state.ahOn = false
	saved.ahOn = false
	saveConfig()
	ahToggleCtrl.set(false)
	if msg then ahToggleCtrl.setSub(msg) end
end

local function findOwnedItem(cur)
	if not cur then return nil end
	local all = scanSellables("All")
	restoreId()
	for _, it in ipairs(all) do
		if it.k == cur.k and tostring(it.id) == tostring(cur.id) then
			return it
		end
	end
	-- Saat Gear/Pet mental dari lelang, server mengembalikan dengan ID baru; cocokkan ulang via label
	if cur.k == "gear" or cur.k == "pet" then
		for _, it in ipairs(all) do
			if it.k == cur.k and it.label == cur.label then
				return it
			end
		end
	end
	return nil
end

spawnWorker(function()
	while isAlive() do
		if state.ahOn then
			local okStep, errStep = xpcall(function()
				local d = PlayerData.Get()
				local ah = d and d.ah or {}
				local outCount = tableCount(ah.out)
				local maxSlots = Auction.Slots(d)
				local cd = Auction.CooldownLeft(d, math.floor(ServerClock.Now()))
				local hours = state.ahHoursList[saved.ahHoursIdx] or 0.25
				local hoursTxt = Auction.HoursText(hours)
				local gap = (Auction.ListGap or 2) + 0.08
				restoreId()

				if outCount >= maxSlots then
					stopAH(string.format("Masuk lelang (%d/%d slot)", outCount, maxSlots))
					return
				end

				if cd > 0 then
					local cdTxt = Auction.TimeText(cd)
					restoreId()
					ahToggleCtrl.setSub("Cooldown lelang: " .. cdTxt)
					task.wait(1)
					return
				end

				if tableCount(ah.hold) > 0 then
					ahToggleCtrl.setSub("Menunggu proses hold lelang...")
					task.wait(0.3)
					return
				end

				local cur = state.ahSelected
				local price = parsePrice(ahPriceBox.Text)
				local qty = math.max(1, math.floor(tonumber(ahQtyBox.Text) or 1))
				local buyout = parsePrice(ahBuyBox.Text)
				if buyout <= 0 then buyout = nil end

				if not cur then
					stopAH("Pilih item dulu")
					return
				elseif price < 1 then
					stopAH("Harga start harus >= 1")
					return
				end

				local liveCur = findOwnedItem(cur)
				if not liveCur and state.ahAttempts > 0 then
					ahToggleCtrl.setSub("Menunggu item balik ke bag...")
					for _ = 1, 30 do
						task.wait(0.5)
						if not isAlive() or not state.ahOn then return end
						local dWait = PlayerData.Get()
						restoreId()
						local ahWait = dWait and dWait.ah or {}
						if tableCount(ahWait.out) > outCount then
							stopAH(string.format("MASUK #%d  |  %s @ %s (%s)", state.ahAttempts, cur.label, fmtDots(price), hoursTxt))
							return
						end
						liveCur = findOwnedItem(cur)
						if liveCur then break end
					end
				end
				if not liveCur then
					stopAH("Item sudah masuk / tidak ada di bag")
					return
				end
				if tostring(liveCur.id) ~= tostring(cur.id) then
					cur = liveCur
					state.ahSelected = liveCur
					saved.ahSelectedKey = liveCur.k .. ":" .. tostring(liveCur.id)
					saveConfig()
				else
					cur = liveCur
				end

				qty = math.clamp(qty, 1, cur.max)
				local ref = { k = cur.k, id = cur.id, n = qty }
				local opts = { p = price, h = hours, b = buyout }
				local prevLogAt = (type(ah.log) == "table" and ah.log[1] and ah.log[1].at) or 0
				local prevLogLen = (type(ah.log) == "table") and #ah.log or 0

				ahToggleCtrl.setSub(string.format("Mengirim...  |  %s (x%d) @ %s", cur.label, qty, fmtDots(price)))
				local ok, res = pcall(function()
					return AuctionRemote:InvokeServer("list", ref, opts)
				end)
				restoreId()

				if not isAlive() or not state.ahOn then return end

				if ok and type(res) == "table" and res.ok then
					local settled = false
					local seenHold = false
					for _ = 1, 65 do
						task.wait(0.15)
						if not isAlive() or not state.ahOn then return end
						local dNow = PlayerData.Get()
						restoreId()
						local ahNow = dNow and dNow.ah or {}
						if tableCount(ahNow.out) > outCount then
							state.ahAttempts += 1
							stopAH(string.format("MASUK #%d  |  %s @ %s (%s)", state.ahAttempts, cur.label, fmtDots(price), hoursTxt))
							settled = true
							break
						end
						if tableCount(ahNow.hold) > 0 then
							seenHold = true
						end
						local logNow = ahNow.log
						local bounced = (type(logNow) == "table" and logNow[1] and logNow[1].k == "back"
							and (logNow[1].at ~= prevLogAt or #logNow ~= prevLogLen))
						if bounced or (seenHold and tableCount(ahNow.hold) == 0) then
							break
						end
					end
					if settled then return end
					state.ahAttempts += 1
					ahToggleCtrl.setSub(string.format("Mental #%d  |  retry otomatis...", state.ahAttempts))
					task.wait(gap)
				else
					state.ahFails += 1
					local msg = (type(res) == "table" and res.msg) or tostring(res)
					ahToggleCtrl.setSub(string.format("Gagal x%d (%s)  |  Mental: %d", state.ahFails, tostring(msg), state.ahAttempts))
					task.wait(1)
				end
			end, debug.traceback)

			if not okStep then
				restoreId()
				stopAH("ERR: " .. tostring(errStep):sub(1, 100))
				warn("[APLHub] " .. tostring(errStep))
			end
		else
			task.wait(0.1)
		end
	end
end)

runSafeWorker("raidOn", raidCtrl, function()
	local inRush = BossRushUI.InRush and (BossRushUI.InRush() == true)
	if state.rushBusy or inRush then
		restoreId()
		raidCtrl.setSub("Pause: sedang Boss Rush")
		task.wait(4)
		return
	end

	local d = PlayerData.Get()
	local inRaid = RaidUI.InRaid and (RaidUI.InRaid() == true)
	local party = RaidUI.Party and RaidUI.Party()
	local autoIsOn = d and d.raidAuto == true
	restoreId()

	if not autoIsOn then
		pcall(function() SettingRemote:FireServer("raidAuto", true) end)
	end

	local bName = raidBossLabel(saved.raidBossKey)
	local dName = raidDiffLabel(saved.raidDiffIdx)

	if inRaid or (type(party) == "table" and party.state == "fight") then
		raidCtrl.setSub(string.format("Sedang raid: %s (%s)", bName, dName))
		task.wait(4)
		return
	end

	if type(party) == "table" then
		if party.boss ~= saved.raidBossKey or party.diff ~= saved.raidDiffIdx then
			pcall(function() RaidRemote:InvokeServer("leave") end)
			restoreId()
			task.wait(0.4)
			return
		end
		raidCtrl.setSub(string.format("Mulai lobby: %s (%s)", bName, dName))
		pcall(function() RaidRemote:InvokeServer("start") end)
		restoreId()
		task.wait(1.2)
		return
	end

	local okC, resC = pcall(function()
		return RaidRemote:InvokeServer("create", saved.raidDiffIdx, saved.raidBossKey)
	end)
	restoreId()
	if not isAlive() or not state.raidOn then return end

	if okC and type(resC) == "table" and resC.ok then
		task.wait(0.25)
		pcall(function() RaidRemote:InvokeServer("start") end)
		restoreId()
		raidCtrl.setSub(string.format("Mulai raid: %s (%s)", bName, dName))
	else
		local msg = (type(resC) == "table" and (resC.msg or resC.err)) or tostring(resC)
		raidCtrl.setSub("Gagal buat raid: " .. tostring(msg))
	end
	task.wait(1.5)
end)

runSafeWorker("rushOn", rushCtrl, function()
	local d = PlayerData.Get()
	local inRush = BossRushUI.InRush and (BossRushUI.InRush() == true)
	local rest = (BossRushUI.RestLeft and BossRushUI.RestLeft()) or BossRush.RestLeft(d and d.rushClearAt, ServerClock.Now())
	local inRaid = RaidUI.InRaid and (RaidUI.InRaid() == true)
	local party = RaidUI.Party and RaidUI.Party()
	restoreId()

	if inRush then
		state.rushBusy = true
		rushCtrl.setSub("Sedang Boss Rush (auto lanjut)...")
		local pg = Players.LocalPlayer and Players.LocalPlayer:FindFirstChild("PlayerGui")
		local rb = pg and pg:FindFirstChild("RollBrawl")
		local hud = rb and rb:FindFirstChild("HUD")
		local choice = hud and hud:FindFirstChild("RushChoice")
		if choice and choice:IsA("GuiObject") and choice.Visible then
			local okC, resC = pcall(function()
				return RushRemote:InvokeServer("continue")
			end)
			restoreId()
			if okC and type(resC) == "table" and resC.ok then
				choice.Visible = false
			end
		end
		local result = hud and hud:FindFirstChild("RushResult")
		if result and result:IsA("GuiObject") and result.Visible then
			local okL, resL = pcall(function()
				return RushRemote:InvokeServer("leave")
			end)
			restoreId()
			if okL and type(resL) == "table" and resL.ok then
				result.Visible = false
				state.rushBusy = false
			end
		end
		task.wait(0.5)
		return
	end

	if (tonumber(rest) or 0) > 0 then
		state.rushBusy = false
		local cdTxt = (BossRushUI.Clock and BossRushUI.Clock(rest)) or (tostring(math.ceil(rest)) .. "s")
		restoreId()
		rushCtrl.setSub("Cooldown: " .. cdTxt .. " (lanjut Raid)")
		task.wait(10)
		return
	end

	local memberCount = (type(party) == "table" and type(party.members) == "table") and #party.members or 0
	if memberCount > 1 then
		state.rushBusy = false
		rushCtrl.setSub(string.format("Tahan Boss Rush: Raid Party (%d orang)", memberCount))
		task.wait(10)
		return
	end

	state.rushBusy = true
	if inRaid or type(party) == "table" then
		if d and d.raidAuto == true then
			pcall(function() SettingRemote:FireServer("raidAuto", false) end)
		end
		pcall(function() RaidRemote:InvokeServer("leave") end)
		restoreId()
		rushCtrl.setSub("Keluar raid, masuk Boss Rush...")
		task.wait(0.4)
		return
	end

	if type(d and d.opts) == "table" and d.opts.rushAuto == false then
		pcall(function() SettingRemote:FireServer("opt", { "rushAuto", true }) end)
	end

	local rushId = (BossRush.Rushes and BossRush.Rushes[1] and BossRush.Rushes[1].id) or "bijuu"
	local okR, resR = pcall(function()
		return RushRemote:InvokeServer("start", rushId)
	end)
	restoreId()

	if okR and type(resR) == "table" and resR.ok then
		rushCtrl.setSub("Boss Rush dimulai!")
		task.wait(4)
	else
		local msg = (type(resR) == "table" and (resR.msg or resR.err)) or tostring(resR)
		rushCtrl.setSub("Tunggu Boss Rush: " .. tostring(msg))
		state.rushBusy = false
		task.wait(5)
	end
end)

runSafeWorker("claimOn", claimCtrl, function()
	local d = PlayerData.Get()
	local needDaily = d and type(d.daily) == "table" and d.daily.claimed == false
	restoreId()

	local got = 0
	local okA, resA = pcall(function() return ClaimRemote:InvokeServer("all") end)
	restoreId()
	if okA and type(resA) == "table" and resA.ok and resA.reward then
		got += (tonumber(resA.reward.count) or 1)
	end

	if needDaily then
		local okD, resD = pcall(function() return ClaimRemote:InvokeServer("daily") end)
		restoreId()
		if okD and type(resD) == "table" and resD.ok then
			got += 1
		end
	end

	if got > 0 then
		state.claimCount += got
		claimCtrl.setSub(string.format("Claimed +%d  |  Total: %d", got, state.claimCount))
	else
		claimCtrl.setSub(string.format("Standby (cek tiap 30s)  |  Total: %d", state.claimCount))
	end
	task.wait(30)
end)

local function fmtNum(n)
	n = math.floor(tonumber(n) or 0)
	local s = tostring(n)
	return s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

local function fmtDur(sec)
	sec = math.max(0, math.floor(sec))
	local h = math.floor(sec / 3600)
	local m = math.floor((sec % 3600) / 60)
	local s = sec % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%02d:%02d", m, s)
end

local gemStartClock = os.clock()
local gemGained = 0
local lastGems = nil

local function updateGemUI()
	local elapsed = math.max(1, os.clock() - gemStartClock)
	local perHour = (gemGained / elapsed) * 3600
	local perDay = perHour * 24
	gemGainLbl.Text = string.format("Gems didapat: +%s  |  Durasi: %s", fmtNum(gemGained), fmtDur(elapsed))
	gemRateLbl.Text = string.format("Estimasi: ~%s / Jam  |  ~%s / Hari", fmtNum(perHour), fmtNum(perDay))
end

gemResetBtn.MouseButton1Click:Connect(function()
	gemGained = 0
	gemStartClock = os.clock()
	local okD, d = pcall(PlayerData.Get)
	restoreId()
	if okD and type(d) == "table" and tonumber(d.gems) then
		lastGems = tonumber(d.gems)
	end
	updateGemUI()
end)

trackConn(pageRaid:GetPropertyChangedSignal("Visible"):Connect(function()
	if pageRaid.Visible then updateGemUI() end
end))

spawnWorker(function()
	while isAlive() do
		local okD, d = pcall(PlayerData.Get)
		restoreId()
		if okD and type(d) == "table" and tonumber(d.gems) then
			local cur = tonumber(d.gems)
			if lastGems ~= nil and cur > lastGems then
				gemGained += (cur - lastGems)
			end
			lastGems = cur
		end
		if pageRaid.Visible then updateGemUI() end
		task.wait(10)
	end
end)

-- Init defaults (restore saved unit/gear if still owned, otherwise first available)
local d0 = PlayerData.Get()
local team0 = getTeamList()
local gear0 = getGearList()
local initNoCut = d0 and type(d0.opts) == "table" and d0.opts.cutin == false
restoreId()

local unitMatch = nil
for _, item in ipairs(team0) do
	if item.value == saved.crestUnitKey then unitMatch = item break end
end
if not unitMatch and #team0 > 0 then unitMatch = team0[1] end
if unitMatch then
	saved.crestUnitKey = unitMatch.value
	crestUnitDrop.setLabel(unitMatch.label)
end

local gearMatch = nil
for _, item in ipairs(gear0) do
	if item.value == saved.reforgeGearId then gearMatch = item break end
end
if not gearMatch and #gear0 > 0 then gearMatch = gear0[1] end
if gearMatch then
	saved.reforgeGearId = gearMatch.value
	reforgeGearDrop.setLabel(gearMatch.label)
end

cutinCtrl.set(initNoCut)

-- Restore toggle ON/OFF terakhir setelah relog/rejoin
local restorePairs = {
	{ "rollOn", rollCtrl },
	{ "hatchOn", hatchCtrl },
	{ "crestOn", crestCtrl },
	{ "reforgeOn", reforgeCtrl },
	{ "ahOn", ahToggleCtrl },
	{ "ramenCookOn", ramenCookCtrl },
	{ "ramenEatOn", ramenEatCtrl },
	{ "raidOn", raidCtrl },
	{ "rushOn", rushCtrl },
	{ "claimOn", claimCtrl },
}
for _, pair in ipairs(restorePairs) do
	local on = (saved[pair[1]] == true)
	state[pair[1]] = on
	pair[2].set(on)
end
lowCtrl.set(saved.lowOn == true)
if saved.lowOn then applyLowMode(true) end

pages["Summon"].Visible = true
tabMeta["Summon"].dot.Visible = true
tabMeta["Summon"].btn.BackgroundTransparency = 0.35
tabMeta["Summon"].st.Transparency = 0.84
tabMeta["Summon"].lbl.TextColor3 = G.text
tabMeta["Summon"].lbl.Font = Enum.Font.GothamBold

rebuildAHList()
print(string.format("[APLHub] Loaded token=%d (%d item lelang)", MY_TOKEN, #state.ahItems))
