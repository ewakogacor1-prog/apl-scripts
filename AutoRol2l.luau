-- ============================================================================
-- APL Hub v2.0  --  Anime Pixel Legends (universe 10774764208)
-- Desain RINGAN: tidak ada loop per-frame, semua worker berbasis task.wait,
-- teks status hanya di-update saat berubah, GUI dibangun sekali per halaman.
-- ====================a========================================================
if not game:IsLoaded() then game.Loaded:Wait() end
if game.GameId ~= 10774764208 then return end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")

local Player = Players.LocalPlayer
if not Player then return end

local Hub: any = {
	VERSION = "2.1.0",
	Player = Player,
	M = {},
	Remotes = {},
	cfg = {},
	state = { alive = true, startedAt = os.clock() },
	log = {},
	_status = {},
	_lastStatus = {},
	_flagCtrls = {},
	_pages = {},
	_pageOpen = {},
}

-- ------------------------------------------------------------------ identitas
local function restoreId()
	if typeof(setthreadidentity) == "function" then
		pcall(setthreadidentity, 8)
	end
end
Hub.RestoreId = restoreId

local function child(inst, name, timeout)
	if not inst then return nil end
	local c = inst:FindFirstChild(name)
	if c then return c end
	local ok, res = pcall(function() return inst:WaitForChild(name, timeout or 20) end)
	return ok and res or nil
end

-- ------------------------------------------------------------------- modul game
do
	local function need(path)
		local inst = ReplicatedStorage
		for part in string.gmatch(path, "[^%.]+") do
			inst = child(inst, part, 20)
			if not inst then return nil end
		end
		if not inst:IsA("ModuleScript") then return nil end
		restoreId()
		local ok, mod = pcall(require, inst)
		restoreId()
		return ok and mod or nil
	end
	local list = {
		Defs = "Shared.Defs", Crests = "Shared.Crests", Pets = "Shared.Pets", Equip = "Shared.Equip",
		Meta = "Shared.Meta", Auction = "Shared.Auction", Ramen = "Shared.Ramen", Raid = "Shared.Raid",
		BossRush = "Shared.BossRush", ServerClock = "Shared.ServerClock", Tavern = "Shared.Tavern",
		Balance = "Shared.Balance", Elements = "Shared.Elements",
		PlayerData = "Client.PlayerData", BannerUI = "Client.Screens.BannerUI", RaidUI = "Client.Screens.RaidUI",
		BossRushUI = "Client.Screens.BossRushUI",
	}
	for k, path in pairs(list) do
		Hub.M[k] = need(path)
	end
end

do
	local folder = child(ReplicatedStorage, "Remotes", 20)
	Hub.RemotesFolder = folder
	for _, name in ipairs({ "Roll", "Crest", "Pet", "Gear", "Auction", "Ramen", "Raid", "Rush", "Claim", "Setting", "Level", "Tavern", "Trade" }) do
		Hub.Remotes[name] = child(folder, name, 10)
	end
end

-- ----------------------------------------------------------------------- config
Hub.CFG_FILE = "APL_Hub_Config_" .. Player.UserId .. ".json"
local cfgDefaults = {}
local cfgOrder = {}
local cfgLoaded = false

function Hub.DefCfg(key, default)
	if cfgDefaults[key] == nil and not cfgLoaded then
		table.insert(cfgOrder, key)
	end
	cfgDefaults[key] = default
	if Hub.cfg[key] == nil and not cfgLoaded then
		Hub.cfg[key] = (type(default) == "table") and table.clone(default) or default
	end
end

local function freshDefault(key)
	local d = cfgDefaults[key]
	return type(d) == "table" and table.clone(d) or d
end

function Hub.LoadCfg()
	local raw = nil
	if typeof(isfile) == "function" and typeof(readfile) == "function" then
		local okF, exists = pcall(isfile, Hub.CFG_FILE)
		if okF and exists then
			local okR, content = pcall(readfile, Hub.CFG_FILE)
			if okR and type(content) == "string" then
				local okJ, tbl = pcall(function() return HttpService:JSONDecode(content) end)
				if okJ and type(tbl) == "table" then raw = tbl end
			end
		end
	end
	if type(raw) ~= "table" and type(shared._APLSaved) == "table" then raw = shared._APLSaved end
	for _, key in ipairs(cfgOrder) do
		Hub.cfg[key] = freshDefault(key)
	end
	if type(raw) == "table" then
		for _, key in ipairs(cfgOrder) do
			local v = raw[key]
			local d = cfgDefaults[key]
			if type(v) == type(d) then
				Hub.cfg[key] = (type(v) == "table") and table.clone(v) or v
			elseif d == nil and (type(v) == "string" or type(v) == "number" or type(v) == "boolean") then
				Hub.cfg[key] = v
			elseif type(d) == "number" and tonumber(v) ~= nil then
				Hub.cfg[key] = tonumber(v)
			end
		end
		if raw.lowOn == true and raw.perfLevel == nil then Hub.cfg.perfLevel = 1 end
	end
	cfgLoaded = true
end

local function encodeCfg()
	local copy = {}
	for _, key in ipairs(cfgOrder) do
		local v = Hub.cfg[key]
		if type(v) == "table" then
			local c, n = {}, 0
			for k2, v2 in pairs(v) do
				n += 1
				if n > 60 then break end
				if type(v2) == "string" or type(v2) == "number" or type(v2) == "boolean" then c[k2] = v2 end
			end
			v = c
		elseif type(v) ~= "string" and type(v) ~= "number" and type(v) ~= "boolean" then
			v = nil
		end
		copy[key] = v
	end
	return copy
end

function Hub.SaveCfg()
	local copy = encodeCfg()
	shared._APLSaved = copy
	if typeof(writefile) == "function" then
		pcall(function() writefile(Hub.CFG_FILE, HttpService:JSONEncode(copy)) end)
	end
end

function Hub.ResetCfg()
	for _, key in ipairs(cfgOrder) do
		Hub.cfg[key] = freshDefault(key)
	end
	-- toggle di layar ikut kembali ke posisi mati
	for key, c in pairs(Hub._flagCtrls) do
		pcall(c.Set, c, Hub.cfg[key] == true, true)
	end
	Hub.SaveCfg()
end

-- -------------------------------------------------------------------- lifecycle
-- hentikan instance lama (v1/v2) kalau masih hidup
if type(shared.APLHubCleanup) == "function" then pcall(shared.APLHubCleanup) end
shared._APLRunToken = (tonumber(shared._APLRunToken) or 0) + 1
Hub.TOKEN = shared._APLRunToken

local cleanups = {}
local conns = {}

function Hub.IsAlive()
	return Hub.state.alive and shared._APLRunToken == Hub.TOKEN
end

function Hub.OnCleanup(fn)
	if type(fn) == "function" then table.insert(cleanups, fn) end
end

function Hub.Cleanup()
	if not Hub.state.alive then return end
	Hub.state.alive = false
	if shared.APLHub == Hub then shared.APLHub = nil end
	for i = #cleanups, 1, -1 do
		pcall(cleanups[i])
	end
	local parent = nil
	if typeof(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok then parent = h end
	end
	parent = parent or CoreGui
	for _, name in ipairs({ "APL_CustomHub", "APL_HubFloat", "APL_Toasts" }) do
		local g = parent and parent:FindFirstChild(name)
		if g then pcall(g.Destroy, g) end
	end
end
shared.APLHubCleanup = Hub.Cleanup

Hub.OnCleanup(function()
	for i = #conns, 1, -1 do
		pcall(function() conns[i]:Disconnect() end)
		conns[i] = nil
	end
end)

function Hub.Conn(sig, fn)
	local ok, c = pcall(function()
		return sig:Connect(function(...)
			if Hub.IsAlive() then fn(...) end
		end)
	end)
	if ok and c then
		table.insert(conns, c)
		return c
	end
	return nil
end

function Hub.Spawn(fn)
	task.spawn(function()
		if not Hub.IsAlive() then return end
		local ok, err = xpcall(fn, debug.traceback)
		if not ok then warn("[APLHub] "..tostring(err)) end
	end)
end

-- ----------------------------------------------------------------------- data
function Hub.Data()
	local PD = Hub.M.PlayerData
	if not PD then return {} end
	local ok, d = pcall(function() return PD.Get() end)
	restoreId()
	if ok and type(d) == "table" then return d end
	return {}
end

function Hub.WaitData(timeout)
	local deadline = os.clock() + (timeout or 15)
	while Hub.IsAlive() and os.clock() < deadline do
		local d = Hub.Data()
		if d.team ~= nil then return d end
		task.wait(0.1)
	end
	return Hub.Data()
end

function Hub.Now()
	local SC = Hub.M.ServerClock
	if SC then
		local ok, t = pcall(function() return SC.Now() end)
		restoreId()
		if ok and tonumber(t) then return tonumber(t) end
	end
	return os.time()
end

-- --------------------------------------------------------------------- remotes
function Hub.Remote(name)
	local r = Hub.Remotes[name]
	if not r and Hub.RemotesFolder then
		r = child(Hub.RemotesFolder, name, 3)
		Hub.Remotes[name] = r
	end
	return r
end

-- InvokeServer aman: return okPcall, hasil (table respons {ok=,msg=} atau error string)
function Hub.Ask(name, ...)
	local r = Hub.Remote(name)
	if not r then return false, "remote "..name.." tidak ada" end
	local args = table.pack(...)
	local a0 = os.clock()
	local ok, res = pcall(function() return r:InvokeServer(table.unpack(args, 1, args.n)) end)
	Hub.state.waited = (Hub.state.waited or 0) + (os.clock() - a0)
	restoreId()
	return ok, res
end

function Hub.Fire(name, ...)
	local r = Hub.Remote(name)
	if not r then return false end
	local args = table.pack(...)
	local ok = pcall(function() r:FireServer(table.unpack(args, 1, args.n)) end)
	restoreId()
	return ok
end

function Hub.Ok(res)
	return type(res) == "table" and res.ok == true
end

function Hub.Msg(res, fallback)
	if type(res) == "table" then
		return tostring(res.msg or res.err or fallback or "gagal")
	end
	return tostring(res or fallback or "gagal")
end

-- --------------------------------------------------------------------- worker
-- tidur mengikuti mode hemat (makin berat mode, makin jarang worker bangun)
function Hub.Wait(sec)
	local scale = 1
	if Hub.Perf and Hub.Perf.WaitScale then
		local ok, s = pcall(Hub.Perf.WaitScale)
		if ok and tonumber(s) then scale = tonumber(s) end
	end
	local t0 = os.clock()
	task.wait(math.max(0.03, (tonumber(sec) or 0.2) * scale))
	Hub.state.waited = (Hub.state.waited or 0) + (os.clock() - t0)
end

-- perkiraan beban CPU semua worker hub (persen sejak hub dimuat), tanpa waktu tidur / tunggu server
function Hub.CpuPct()
	local up = math.max(1, os.clock() - (Hub.state.startedAt or os.clock()))
	return 100 * math.max(0, Hub.state.cpu or 0) / up
end

-- Hub.Worker({ flag = "rollOn" | function() -> bool, key = "roll" (untuk status),
--   step = function(ctx) ... return detikTidur end, idleWait = 1, activeWait = 0.2, maxErrors = 8 })
-- ctx: ctx.Off(teks)  ctx.Fail()  ctx.OK()  ctx.Status(teks)  ctx.Stop()  ctx.Data()  ctx.Now()
function Hub.Worker(opts)
	local flag, step, key = opts.flag, opts.step, opts.key
	local idleWait = opts.idleWait or 1
	local activeWait = opts.activeWait or 0.2
	local maxErrors = opts.maxErrors or 8
	local w = { errors = 0, failed = false, runs = 0, stopped = false }

	local function isOn()
		if type(flag) == "function" then
			local ok, on = pcall(flag)
			return ok and on == true
		end
		return Hub.cfg[flag] == true
	end

	local ctx = {}
	function ctx.Status(text) Hub.Status(key, text) end
	-- ctx.Fail: langkah ini "gagal" (mis. ditolak server); maxErrors kali berturut-turut -> fitur mati
	function ctx.Fail(err)
		w.errors += 1
		w.failed = true
		if err then warn("[APLHub] "..tostring(key or "worker")..": "..tostring(err)) end
	end
	function ctx.OK() w.errors = 0 end
	function ctx.Off(text)
		if type(flag) == "string" then Hub.SetFlag(flag, false) end
		if text then Hub.Status(key, text) end
	end
	function ctx.Stop()
		w.stopped = true
		if type(flag) == "string" then Hub.SetFlag(flag, false) end
	end
	ctx.Data = Hub.Data
	ctx.Now = Hub.Now

	Hub.Spawn(function()
		while Hub.IsAlive() and not w.stopped do
			if isOn() then
				w.runs += 1
				local c0, w0 = os.clock(), Hub.state.waited or 0
				local okStep, result = xpcall(step, debug.traceback, ctx)
				-- waktu tunggu di dalam langkah (Hub.Wait / InvokeServer) tidak dihitung sebagai beban
				Hub.state.cpu = (Hub.state.cpu or 0) + math.max(0, (os.clock() - c0) - ((Hub.state.waited or 0) - w0))
				Hub.state.steps = (Hub.state.steps or 0) + 1
				local sleep = type(result) == "number" and result or activeWait
				if okStep then
					if w.failed then
						w.failed = false
						if w.errors >= maxErrors then
							ctx.Off("BERHENTI: ditolak x" .. w.errors .. " - cek console")
						else
							Hub.Wait(sleep)
						end
					else
						w.errors = 0
						Hub.Wait(sleep)
					end
				else
					w.errors += 1
					warn("[APLHub] "..tostring(key or "worker").." error x"..w.errors..": "..tostring(result))
					if w.errors >= maxErrors then
						ctx.Off("BERHENTI: error x"..w.errors.." - cek console")
					else
						Hub.Wait(math.min(8, w.errors))
					end
				end
			else
				Hub.Wait(math.max(idleWait, Hub.Perf and Hub.Perf.Level() >= 2 and 5 or 1))
			end
		end
	end)
	return w
end

-- --------------------------------------------------------------- status & flag
function Hub.Status(key, text)
	if not key then return end
	text = tostring(text or "")
	if Hub._lastStatus[key] == text then return end
	Hub._lastStatus[key] = text
	-- log ring kecil (maks 60 baris) untuk diagnosis - tidak ada loop, hanya saat teks berubah
	local lg = Hub.log
	lg[#lg + 1] = string.format("%s %s: %s", os.date("%H:%M:%S"), tostring(key), text)
	if #lg > 60 then table.remove(lg, 1) end
	local c = Hub._status[key]
	if c then
		-- toggle: status tampil di baris kecil di bawah judulnya (gaya hub lama); lainnya: Set
		local fn = c.ShowStatus or c.Set
		pcall(fn, c, text)
	end
end

function Hub.BindStatus(key, ctrl)
	Hub._status[key] = ctrl
	local last = Hub._lastStatus[key]
	if last then
		local fn = ctrl.ShowStatus or ctrl.Set
		pcall(fn, ctrl, last)
	end
end

function Hub.SetFlag(key, value, dontSave)
	Hub.cfg[key] = value
	local c = Hub._flagCtrls[key]
	if c then pcall(c.Set, c, value == true, true) end
	if not dontSave then Hub.SaveCfg() end
end

-- Toggle yang terikat langsung ke cfg[key]
function Hub.BindFlag(page, key, info)
	info.value = Hub.cfg[key] == true
	local c -- toggle-nya (dibuat di bawah)
	info.onChange = function(v)
		Hub.cfg[key] = v
		Hub.SaveCfg()
		-- dimatikan sendiri oleh pengguna: hapus semua status yang tampil di toggle ini supaya
		-- baris kecilnya kembali menunjukkan deskripsi. (worker yang mematikan dirinya lewat
		-- ctx.Off tidak lewat sini, jadi alasannya tetap terlihat)
		if not v and c then
			for skey, sc in pairs(Hub._status) do
				if sc == c then Hub.Status(skey, "") end
			end
		end
	end
	c = page:Toggle(info)
	Hub._flagCtrls[key] = c
	return c
end

-- ------------------------------------------------------------------ halaman
-- Hub.RegisterPage({ id = "summon", name = "Summon", order = 10, build = function(page) end })
-- Beberapa bagian skrip boleh mendaftar ke id tab yang sama: build-nya dijalankan berurutan
-- menurut urutan pendaftaran (nama & urutan tab diambil dari pendaftaran pertama).
function Hub.RegisterPage(def)
	local cur = Hub._pages[def.id]
	if not cur then
		cur = { id = def.id, name = def.name, order = def.order or 100, builds = {} }
		Hub._pages[def.id] = cur
	end
	if type(def.build) == "function" then
		table.insert(cur.builds, def.build)
	end
end

function Hub.PageList()
	local list = {}
	for _, def in pairs(Hub._pages) do
		table.insert(list, { id = def.id, name = def.name, order = def.order or 100 })
	end
	table.sort(list, function(a, b)
		if a.order ~= b.order then return a.order < b.order end
		return a.id < b.id
	end)
	return list
end

function Hub.OnPageOpen(fn)
	table.insert(Hub._pageOpen, fn)
end

-- ------------------------------------------------------------------ util umum
function Hub.Count(t)
	local n = 0
	for _ in pairs(t or {}) do n += 1 end
	return n
end

local SUFFIX = { k = 1e3, m = 1e6, b = 1e9 }

-- "25k" / "1.5m"(dibaca 15m, sama seperti v1) / "1,000,000" -> integer
function Hub.ParseNum(str)
	local s = tostring(str or ""):lower():gsub("%s+", ""):gsub("[.,]", "")
	local num, suf = s:match("^([%d]+)([kmb]?)$")
	local n = tonumber(num)
	if not n then return 0 end
	return math.max(0, math.floor(n * (SUFFIX[suf] or 1) + 0.5))
end

function Hub.FmtInt(n)
	n = math.floor(tonumber(n) or 0)
	local s = tostring(math.abs(n)):reverse():gsub("(%d%d%d)", "%1."):reverse():gsub("^%.", "")
	return (n < 0 and "-" or "") .. s
end

function Hub.FmtDur(sec)
	sec = math.max(0, math.floor(tonumber(sec) or 0))
	local h = math.floor(sec / 3600)
	local m = math.floor((sec % 3600) / 60)
	local s = sec % 60
	if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
	return string.format("%02d:%02d", m, s)
end

function Hub.FmtClock(sec)
	sec = math.max(0, math.ceil(tonumber(sec) or 0))
	local h = math.floor(sec / 3600)
	local m = math.floor((sec % 3600) / 60)
	local s = sec % 60
	if h > 0 then return string.format("%dh %02dm", h, m) end
	if m > 0 then return string.format("%dm %02ds", m, s) end
	return string.format("%ds", s)
end

function Hub.FighterName(d, key)
	local Defs = Hub.M.Defs
	if not key or not Defs then return tostring(key or "-") end
	local ok, form = pcall(function()
		return Defs.Form(key, d and d.evo and d.evo[key] == true)
	end)
	restoreId()
	if ok and type(form) == "table" and form.name then return tostring(form.name) end
	local ch = Defs.Chars and Defs.Chars[key]
	return (ch and ch.name) and tostring(ch.name) or tostring(key)
end

-- {{ value = key, label = "[1] Nama", stars = n }} mengikuti urutan tim aktif
function Hub.TeamList(d)
	local out = {}
	for i, key in ipairs((d and d.team) or {}) do
		table.insert(out, {
			value = key,
			label = string.format("[%d] %s", i, Hub.FighterName(d, key)),
			stars = tonumber(d and d.owned and d.owned[key]) or 0,
		})
	end
	return out
end

-- semua fighter yang dimiliki: { { key, stars, name } }, bintang tertinggi dulu
function Hub.OwnedList(d)
	local Defs = Hub.M.Defs
	local out = {}
	for key, stars in pairs((d and d.owned) or {}) do
		if Defs and Defs.Chars and Defs.Chars[key] then
			table.insert(out, { key = key, stars = tonumber(stars) or 0, name = Hub.FighterName(d, key) })
		end
	end
	table.sort(out, function(a, b)
		if a.stars ~= b.stars then return a.stars > b.stars end
		return a.key < b.key
	end)
	return out
end

function Hub.GearList(d)
	local M = Hub.M
	local out = {}
	local Equip, Meta = M.Equip, M.Meta
	if not (Equip and Meta) then return out end
	for id, g in pairs((d and d.gear) or {}) do
		local ok, isGear, gr, gName = pcall(function()
			return Equip.Is(g), Equip.Grade(g), (Meta.GearName and Meta.GearName(g)) or tostring(id)
		end)
		restoreId()
		if ok and isGear then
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
	return out
end

-- ============================================================================
-- 10_ui: GUI gaya hub lama (WindUI glass gelap), ukuran jendela mengikuti layar device.
-- RINGAN: tab dibangun saat pertama dibuka, teks & properti hanya ditulis saat berubah,
-- tidak ada loop per-frame, tween hanya saat interaksi (bisa dimatikan).
-- ============================================================================
do
	local UI = {}
	Hub.UI = UI

	local TweenService = game:GetService("TweenService")
	local UserInputService = game:GetService("UserInputService")
	local CoreGui = game:GetService("CoreGui")

	local G = {
		base = Color3.fromRGB(15, 16, 22),
		glass = Color3.fromRGB(28, 31, 42),
		glassHover = Color3.fromRGB(40, 44, 58),
		dropBg = Color3.fromRGB(20, 22, 30),
		input = Color3.fromRGB(16, 18, 25),
		switchOff = Color3.fromRGB(58, 63, 80),
		edge = Color3.fromRGB(255, 255, 255),
		accent = Color3.fromRGB(110, 148, 255),
		accentOff = Color3.fromRGB(58, 63, 80),
		green = Color3.fromRGB(52, 211, 153),
		red = Color3.fromRGB(255, 107, 107),
		orange = Color3.fromRGB(255, 170, 80),
		gold = Color3.fromRGB(250, 204, 90),
		cyan = Color3.fromRGB(96, 200, 232),
		white = Color3.fromRGB(255, 255, 255),
		text = Color3.fromRGB(246, 248, 255),
		sub = Color3.fromRGB(165, 173, 194),
		dim = Color3.fromRGB(115, 123, 144),
		panel = Color3.fromRGB(28, 31, 42),
		panelHover = Color3.fromRGB(40, 44, 58),
		sidebar = Color3.fromRGB(28, 31, 42),
		active = Color3.fromRGB(110, 148, 255),
		stroke = Color3.fromRGB(255, 255, 255),
		bg = Color3.fromRGB(15, 16, 22),
	}
	UI.Theme = G

	local DESIGN_W, DESIGN_H = 556, 420   -- ukuran dasar (sama seperti hub lama), diskalakan ke layar
	local SIDE_W, TOP_H = 134, 44

	local animations, compact = true, false
	local scaleMul, glassOn = 1, true
	local relayouters, reflowers, lastWin = {}, {}, nil -- relayouters: ukuran jendela; reflowers: tinggi baris + isi list
	local TWEEN = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	-- ------------------------------------------------------------- util dasar
	local function new(class, props, parent)
		local inst = Instance.new(class)
		for k, v in pairs(props or {}) do
			inst[k] = v
		end
		inst.Parent = parent
		return inst
	end

	local function corner(inst, r)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, r)
		c.Parent = inst
		return c
	end

	-- garis tepi putih tipis = kesan kaca
	local function stroke(inst, trans, thick)
		local s = Instance.new("UIStroke")
		s.Color = G.edge
		s.Transparency = trans
		s.Thickness = thick or 1
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = inst
		return s
	end

	-- kilau lembut di jendela utama (satu-satunya UIGradient; bisa dimatikan)
	local function sheen(inst)
		local ug = Instance.new("UIGradient")
		ug.Rotation = 130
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

	local function label(parent, size, pos, text, color, font, sizePx)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = size
		l.Position = pos
		l.Font = font or Enum.Font.Gotham
		l.TextSize = sizePx or 12
		l.TextColor3 = color or G.text
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Text = text or ""
		l.Parent = parent
		return l
	end

	-- transisi kecil hanya saat interaksi; langsung tulis kalau animasi dimatikan
	local function tw(inst, props)
		if animations then
			local ok = pcall(function()
				TweenService:Create(inst, TWEEN, props):Play()
			end)
			if ok then return end
		end
		for k, v in pairs(props) do
			inst[k] = v
		end
	end

	local function later(sec, fn)
		local tok = { alive = true }
		task.delay(sec, function()
			if tok.alive and Hub.IsAlive() then fn() end
		end)
		return tok
	end

	local function cancel(tok)
		if tok then tok.alive = false end
	end

	local function guiParent(fallback)
		local parent = nil
		if typeof(gethui) == "function" then
			local ok, h = pcall(gethui)
			if ok and h then parent = h end
		end
		return parent or fallback or CoreGui
	end

	local function runAll(list)
		for i = #list, 1, -1 do
			local fn = list[i]
			if type(fn) == "function" then
				pcall(fn)
			else
				table.remove(list, i)
			end
		end
	end

	function UI.SetAnimations(on)
		animations = (on == true)
	end

	function UI.SetCompact(on)
		on = (on == true)
		if compact == on then return end
		compact = on
		runAll(reflowers)
	end

	-- pengali ukuran jendela (1 = ikuti layar)
	function UI.SetScaleMul(v)
		v = tonumber(v) or 1
		if scaleMul == v then return end
		scaleMul = v
		runAll(relayouters)
	end

	function UI.SetGlass(on)
		on = (on == true)
		if glassOn == on then return end
		glassOn = on
		runAll(relayouters)
	end

	-- ---------------------------------------------------------------- toast
	do
		local toastSg, slots = nil, nil
		local function ensure()
			if toastSg and toastSg.Parent then return end
			toastSg = new("ScreenGui", {
				Name = "APL_Toasts", ResetOnSpawn = false,
				ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 60,
			}, guiParent())
			local host = new("Frame", {
				Name = "Host", BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -70),
				Size = UDim2.new(0, 360, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			}, toastSg)
			new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom }, host)
			slots = {}
			for i = 1, 3 do
				local f = new("Frame", {
					BackgroundColor3 = G.dropBg, BackgroundTransparency = 0.04,
					Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
					Visible = false, LayoutOrder = i, BorderSizePixel = 0,
				}, host)
				corner(f, 8)
				stroke(f, 0.82, 1)
				new("UIPadding", { PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 7), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, f)
				local tx = new("TextLabel", {
					BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
					Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = G.text, TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left, Text = "",
				}, f)
				slots[i] = { frame = f, text = tx, order = 0, tok = nil }
			end
			Hub.OnCleanup(function()
				if toastSg then pcall(toastSg.Destroy, toastSg) end
			end)
		end

		function UI.Toast(text, color, seconds)
			if not Hub.IsAlive() then return end
			ensure()
			if not slots then return end
			local best, oldest = nil, nil
			for _, s in ipairs(slots) do
				if not s.frame.Visible then best = s break end
				if not oldest or s.order < oldest.order then oldest = s end
			end
			local s = best or oldest
			cancel(s.tok)
			s.order += 1
			s.text.Text = tostring(text or "")
			s.text.TextColor3 = color or G.text
			s.frame.Visible = true
			s.tok = later(seconds or 3, function()
				s.frame.Visible = false
			end)
		end
	end

	-- ------------------------------------------------------------- jendela
	function UI.CreateWindow(opts)
		opts = opts or {}
		local pageDefs = opts.pages or {}
		local orderOf, pages, navItems = {}, {}, {}

		local sg = new("ScreenGui", {
			Name = "APL_CustomHub", ResetOnSpawn = false,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 50,
		}, opts.parent or guiParent())

		-- latar gelap: hanya saat mode hemat mematikan render 3D (tanpa ini layar putih polos)
		local backdrop = new("Frame", {
			Name = "Backdrop", BackgroundColor3 = G.base, BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 0,
		}, sg)

		-- tombol kecil buat membuka lagi setelah RightShift (berguna di HP yang tidak punya keyboard)
		local floatSg = new("ScreenGui", {
			Name = "APL_HubFloat", ResetOnSpawn = false,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 50,
		}, opts.parent or guiParent())
		local floatBtn = new("TextButton", {
			BackgroundColor3 = G.glass, BackgroundTransparency = 0.2, Size = UDim2.fromOffset(48, 20),
			Position = UDim2.fromOffset(8, 8), Font = Enum.Font.GothamBold, TextSize = 11,
			TextColor3 = G.text, Text = "APL", AutoButtonColor = false, Visible = false, BorderSizePixel = 0,
		}, floatSg)
		corner(floatBtn, 6)
		stroke(floatBtn, 0.8, 1)

		local holder = new("Frame", { Name = "Holder", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, sg)
		local uiScale = new("UIScale", {}, holder)

		local main = new("Frame", {
			Name = "Main", BackgroundColor3 = G.base, BackgroundTransparency = 0.14,
			Size = UDim2.fromOffset(DESIGN_W, DESIGN_H),
			Position = UDim2.new(0, 24, 0.5, -DESIGN_H / 2),
			Active = true, ClipsDescendants = true,
		}, holder)
		corner(main, 14)
		stroke(main, 0.82, 1.2)

		-- ------------------------------------------------------------- bilah atas
		local topbar = new("Frame", {
			Size = UDim2.new(1, 0, 0, TOP_H), BackgroundColor3 = G.glass,
			BackgroundTransparency = 0.55, BorderSizePixel = 0, Active = true,
		}, main)
		new("Frame", {
			Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1),
			BackgroundColor3 = G.edge, BackgroundTransparency = 0.9, BorderSizePixel = 0,
		}, topbar)
		local titleText = label(topbar, UDim2.new(1, -164, 1, 0), UDim2.fromOffset(16, 0), opts.title or "Anime Pixel Legends", G.text, Enum.Font.GothamBold, 14)

		titleText.TextTruncate = Enum.TextTruncate.AtEnd
        if false then
			local keyBadge = new("Frame", {
				Size = UDim2.fromOffset(74, 22), Position = UDim2.new(1, -142, 0.5, -11),
				BackgroundColor3 = G.glass, BackgroundTransparency = 0.35, BorderSizePixel = 0,
			}, topbar)
			corner(keyBadge, 6)
			stroke(keyBadge, 0.88, 1)
			local keyLbl = label(keyBadge, UDim2.fromScale(1, 1), UDim2.new(), "RightShift", G.sub, Enum.Font.GothamMedium, 10)
			keyLbl.TextXAlignment = Enum.TextXAlignment.Center
		end

		local function squareBtn(x, text)
			local b = new("TextButton", {
				Size = UDim2.fromOffset(26, 26), Position = UDim2.new(1, x, 0.5, -13),
				BackgroundColor3 = G.glass, BackgroundTransparency = 0.35, Text = text,
				TextColor3 = G.text, Font = Enum.Font.GothamBold, TextSize = 14,
				AutoButtonColor = false, BorderSizePixel = 0,
			}, topbar)
			corner(b, 7)
			stroke(b, 0.88, 1)
			Hub.Conn(b.MouseEnter, function() tw(b, { BackgroundTransparency = 0.1 }) end)
			Hub.Conn(b.MouseLeave, function() tw(b, { BackgroundTransparency = 0.35 }) end)
			return b
		end
		local minBtn = squareBtn(-60, "-")
		local closeBtn = squareBtn(-28, "X")
        local pauseBtn = squareBtn(-126, "ON")
        pauseBtn.Name = "AutomationPause"
        pauseBtn.Size = UDim2.fromOffset(58, 30)
        pauseBtn.TextSize = 11
        Hub.Conn(pauseBtn.Activated, function()
            if Hub.ToggleAutomation then
                local on = Hub.ToggleAutomation()
                pauseBtn.Text = on and "ON" or "PAUSE"
                pauseBtn.TextColor3 = on and G.text or Color3.fromRGB(255,180,80)
            end
        end)

		-- posisi jendela disimpan dalam px layar (relatif ke area ScreenGui), diset di relayout()
		local px, py, userMoved = nil, nil, false
		local dragging, dragStart, dragPx, dragPy = false, nil, nil, nil
		local function pressType(input)
			return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
		end
		Hub.Conn(topbar.InputBegan, function(input)
			if pressType(input) then
				dragging = true
				dragStart = input.Position
				dragPx, dragPy = px, py
			end
		end)
		Hub.Conn(topbar.InputEnded, function(input)
			if pressType(input) then dragging = false end
		end)
		Hub.Conn(UserInputService.InputChanged, function(input)
			if not dragging then return end
			if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
				local s = uiScale.Scale
				if s <= 0 or not dragPx then return end
				local delta = input.Position - dragStart
				px, py = dragPx + delta.X, dragPy + delta.Y
				userMoved = true
				main.Position = UDim2.fromOffset(px / s, py / s)
			end
		end)

		-- ---------------------------------------------------------- sidebar
		local sidebar = new("Frame", {
			Size = UDim2.fromOffset(SIDE_W, DESIGN_H - TOP_H), Position = UDim2.fromOffset(0, TOP_H),
			BackgroundColor3 = G.glass, BackgroundTransparency = 0.68, BorderSizePixel = 0,
		}, main)
		new("Frame", {
			Size = UDim2.fromOffset(1, DESIGN_H - TOP_H), Position = UDim2.fromOffset(SIDE_W - 1, 0),
			BackgroundColor3 = G.edge, BackgroundTransparency = 0.9, BorderSizePixel = 0,
		}, sidebar)
		local sideList = new("ScrollingFrame", {
			Size = UDim2.new(1, -1, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
			CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 0,
			ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.Never,
		}, sidebar)
		new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, sideList)
		new("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, sideList)

		local content = new("Frame", {
			Size = UDim2.new(1, -SIDE_W, 1, -TOP_H), Position = UDim2.fromOffset(SIDE_W, TOP_H),
			BackgroundTransparency = 1,
		}, main)

		-- ------------------------------------------------- dropdown bersama
		local dropOverlay = new("TextButton", {
			Name = "DropOverlay", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "",
			AutoButtonColor = false, Visible = false, ZIndex = 40,
		}, main)
		local dropMenu = new("Frame", {
			Name = "DropMenu", Size = UDim2.fromOffset(220, 120), BackgroundColor3 = G.dropBg,
			BackgroundTransparency = 0.06, BorderSizePixel = 0, ZIndex = 45,
		}, dropOverlay)
		corner(dropMenu, 9)
		stroke(dropMenu, 0.78, 1)
		local dropScroll = new("ScrollingFrame", {
			Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 4), BackgroundTransparency = 1,
			BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = G.accent,
			AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 46,
			ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.Never,
		}, dropMenu)
		new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, dropScroll)
		local dropOwner = nil
		local function closeDropdown()
			dropOverlay.Visible = false
			dropOwner = nil
		end
		-- elemen seumur popup/list: Connect langsung (putus otomatis saat instansinya dihancurkan)
		dropOverlay.MouseButton1Click:Connect(function()
			if Hub.IsAlive() then closeDropdown() end
		end)

		local function openDropdown(btn, options, curVal, onPick)
			if dropOwner == btn then
				closeDropdown()
				return
			end
			for _, c in ipairs(dropScroll:GetChildren()) do
				if c:IsA("TextButton") then c:Destroy() end
			end
			for i, o in ipairs(options) do
				local isSel = (o.value == curVal)
				local it = new("TextButton", {
					Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = isSel and G.accent or G.glass,
					BackgroundTransparency = isSel and 0.25 or 0.5, Text = "  " .. tostring(o.label),
					TextColor3 = isSel and G.text or G.sub,
					Font = isSel and Enum.Font.GothamBold or Enum.Font.GothamMedium, TextSize = 11,
					TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
					AutoButtonColor = false, LayoutOrder = i, ZIndex = 47, BorderSizePixel = 0,
				}, dropScroll)
				corner(it, 6)
				local ov = o.value
				it.MouseButton1Click:Connect(function()
					if not Hub.IsAlive() then return end
					closeDropdown()
					onPick(ov)
				end)
			end
			local s = uiScale.Scale
			if s <= 0 then s = 1 end
			local w = math.max(190, btn.AbsoluteSize.X / s)
			local h = math.min(168, math.max(36, #options * 29 + 8))
			local relX = (btn.AbsolutePosition.X - main.AbsolutePosition.X) / s
			local relY = (btn.AbsolutePosition.Y - main.AbsolutePosition.Y) / s + btn.AbsoluteSize.Y / s + 4
			if relY + h > main.Size.Y.Offset - 8 then
				relY = math.max(TOP_H + 2, (btn.AbsolutePosition.Y - main.AbsolutePosition.Y) / s - h - 4)
			end
			if relX + w > main.Size.X.Offset - 8 then
				relX = main.Size.X.Offset - w - 8
			end
			dropMenu.Size = UDim2.fromOffset(w, h)
			dropMenu.Position = UDim2.fromOffset(relX, relY)
			dropOverlay.Visible = true
			dropOwner = btn
		end

		-- ukuran mengikuti layar
		local sheenInst, lastW, lastH = nil, nil, nil
		local function relayout()
			-- ukuran area ScreenGui dalam px layar. UIScale ada di dalam Holder, jadi AbsoluteSize
			-- Holder sudah termasuk skala kita sendiri -> dibagi lagi dengan skala sekarang.
			local cur = uiScale.Scale
			local availW, availH = 0, 0
			if cur > 0 then
				availW, availH = holder.AbsoluteSize.X / cur, holder.AbsoluteSize.Y / cur
			end
			if availW < 100 or availH < 100 then
				-- belum terlayout: pakai viewport kamera dikurangi inset atas
				local cam = workspace.CurrentCamera
				local vp = (cam and cam.ViewportSize) or Vector2.new(1280, 720)
				availW, availH = vp.X, vp.Y
				pcall(function()
					local inset = game:GetService("GuiService"):GetGuiInset()
					availW = math.max(100, vp.X - inset.X)
					availH = math.max(100, vp.Y - inset.Y)
				end)
			end
			local fit = math.min(availW / DESIGN_W, availH / DESIGN_H)
			local s
			if fit < 1.1 then
				s = fit * 0.95 -- layar kecil (HP): penuhi layar
			else
				-- layar besar: proporsional (tinggi maks 86% / lebar maks 78% layar)
				s = math.min(availH * 0.86 / DESIGN_H, availW * 0.78 / DESIGN_W, 2.6)
			end
			s = math.clamp(s * scaleMul, 0.3, 3.5)
			if uiScale.Scale ~= s then uiScale.Scale = s end
			-- kilau kaca hanya di jendela utama
			if glassOn then
				if not sheenInst then sheenInst = sheen(main) end
			elseif sheenInst then
				sheenInst:Destroy()
				sheenInst = nil
			end
			local w, h = main.Size.X.Offset * s, main.Size.Y.Offset * s
			if not px or (not userMoved and (availW ~= lastW or availH ~= lastH)) then
				-- posisi awal sama seperti hub lama: menempel di kiri, tinggi di tengah layar
				px, py = 24, math.max(0, (availH - DESIGN_H * s) / 2)
			end
			lastW, lastH = availW, availH
			px = math.clamp(px, 0, math.max(0, availW - w))
			py = math.clamp(py, 0, math.max(0, availH - h))
			main.Position = UDim2.fromOffset(px / s, py / s)
		end
		table.insert(relayouters, relayout)
		-- area ScreenGui berubah (jendela diubah ukurannya / rotasi layar): hitung ulang
		Hub.Conn(holder:GetPropertyChangedSignal("AbsoluteSize"), relayout)

		-- minim: sisakan bilah atas saja (tidak ada halaman yang dirender)
		local minimized = false
		local function setMinimized(on)
			minimized = on
            titleText.Text = on and "APL AFK" or (opts.title or "Anime Pixel Legends")
            if Hub.Perf and Hub.Perf.SetInteractive then Hub.Perf.SetInteractive(not on) end
			closeDropdown()
			sidebar.Visible = not on
			content.Visible = not on
			minBtn.Text = on and "+" or "-"
			tw(main, { Size = on and UDim2.fromOffset(310, TOP_H) or UDim2.fromOffset(DESIGN_W, DESIGN_H) })
			relayout()
		end
		Hub.Conn(minBtn.MouseButton1Click, function()
			setMinimized(not minimized)
		end)

		-- X = tutup hub: dua klik (biar tidak sengaja), seperti simpan/keluar
		do
			local confirming, tok = false, nil
			local function revert()
				confirming = false
				cancel(tok)
				closeBtn.Text = "X"
				closeBtn.TextColor3 = G.text
			end
			Hub.Conn(closeBtn.MouseButton1Click, function()
				if not confirming then
					confirming = true
					closeBtn.Text = "?"
					closeBtn.TextColor3 = G.red
					tok = later(3, revert)
					return
				end
				revert()
				if type(opts.onClose) == "function" then opts.onClose() end
			end)
		end

		-- ---------------------------------------------------------------- halaman
		local win = { pages = pages, current = nil }

		local function styleNav()
			for id, it in pairs(navItems) do
				local on = (win.current ~= nil and win.current.id == id)
				it.btn.BackgroundTransparency = on and 0.35 or 1
				it.dot.Visible = on
				it.lbl.TextColor3 = on and G.text or G.sub
				it.lbl.Font = on and Enum.Font.GothamBold or Enum.Font.GothamMedium
				it.st.Transparency = on and 0.84 or 1
			end
		end

		local function makePage(id)
			local def = nil
			for _, p in ipairs(pageDefs) do
				if p.id == id then def = p break end
			end
			local page = { id = id, name = (def and def.name) or id, _order = 0, _n = 0, _box = nil }
			local frame = new("ScrollingFrame", {
				Name = "Page_" .. id, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
				ScrollBarThickness = 3, ScrollBarImageColor3 = G.accent, AutomaticCanvasSize = Enum.AutomaticSize.Y,
				CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y,
				ElasticBehavior = Enum.ElasticBehavior.Never, Visible = false,
			}, content)
			page.frame = frame
			new("UIListLayout", { Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder }, frame)
			new("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, frame)

			local function nextOrder()
				page._order += 1
				return page._order
			end

			-- kotak kaca dengan judul kecil (gaya lama)
			function page:Section(title)
				local wrap = new("Frame", {
					Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1, LayoutOrder = nextOrder(),
				}, frame)
				new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, wrap)
				if type(title) == "string" and title ~= "" then
					label(wrap, UDim2.new(1, 0, 0, 14), UDim2.new(), string.upper(title), G.dim, Enum.Font.GothamBold, 10)
				end
				local box = new("Frame", {
					Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundColor3 = G.glass, BackgroundTransparency = 0.42, BorderSizePixel = 0,
				}, wrap)
				corner(box, 10)
				stroke(box, 0.87, 1)
				new("UIListLayout", { Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder }, box)
				page._box = box
				page._n = 0
			end

			-- baris baru di kotak aktif (kotak tanpa judul dibuat otomatis), lengkap dengan garis pemisah
			local function beginRow(height, clickable)
				if not page._box then page:Section(nil) end
				local box = page._box
				if page._n > 0 then
					local wrap = new("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundTransparency = 1, BorderSizePixel = 0, LayoutOrder = nextOrder() }, box)
					new("Frame", {
						Size = UDim2.new(1, -24, 0, 1), Position = UDim2.fromOffset(12, 0),
						BackgroundColor3 = G.edge, BackgroundTransparency = 0.92, BorderSizePixel = 0,
					}, wrap)
				end
				page._n += 1
				local props = {
					Size = UDim2.new(1, 0, 0, height), BackgroundTransparency = 1,
					BorderSizePixel = 0, LayoutOrder = nextOrder(),
				}
				if clickable then
					props.BackgroundTransparency = 1
					return new("TextButton", {
						Size = props.Size, BackgroundColor3 = G.glassHover, BackgroundTransparency = 1, Text = "",
						AutoButtonColor = false, BorderSizePixel = 0, LayoutOrder = props.LayoutOrder,
					}, box)
				end
				return new("Frame", props, box)
			end

			-- judul + baris kecil (deskripsi / status) di kiri; status menimpa deskripsi
			local function rowTexts(r, info, titleW)
				titleW = titleW or UDim2.new(1, -68, 0, 16)
				local ttl = label(r, titleW, UDim2.fromOffset(12, 12), tostring(info.title or ""), G.text, Enum.Font.GothamMedium, 12)
				ttl.TextTruncate = Enum.TextTruncate.AtEnd
				local dsc = label(r, UDim2.new(titleW.X.Scale, titleW.X.Offset, 0, 14), UDim2.fromOffset(12, 25), "", G.sub, Enum.Font.Gotham, 10)
				dsc.TextTruncate = Enum.TextTruncate.AtEnd
				local descText = (type(info.desc) == "string") and info.desc or ""
				local statusText = nil
				local api = {}
				local function layout()
					local hasStatus = (statusText ~= nil and statusText ~= "")
					local show = hasStatus or (not compact and descText ~= "")
					r.Size = UDim2.new(1, 0, 0, show and 46 or 40)
					ttl.Position = UDim2.fromOffset(12, show and 7 or 12)
					dsc.Visible = show
					local want = hasStatus and statusText or descText
					if dsc.Text ~= want then dsc.Text = want end
				end
				table.insert(reflowers, layout)
				layout()
				function api.SetTitle(text)
					text = tostring(text or "")
					if ttl.Text ~= text then ttl.Text = text end
				end
				function api.SetDesc(text)
					descText = tostring(text or "")
					layout()
				end
				function api.ShowStatus(text)
					statusText = tostring(text or "")
					layout()
				end
				return api
			end

			local function wrapCtrl(c, api, extra)
				local w = {
					Set = function(self, v, silent)
						if c.Set then c:Set(v, silent) end
					end,
					Get = function(self)
						return c:Get()
					end,
					SetDesc = function(self, text) api.SetDesc(text) end,
					SetTitle = function(self, text) api.SetTitle(text) end,
					SetEnabled = function(self, en) c:SetEnabled(en) end,
					ShowStatus = function(self, text) api.ShowStatus(text) end,
				}
				if extra then
					for k, fn in pairs(extra) do w[k] = fn end
				end
				return w
			end

			local function makeToggle(parent, value, onChange)
				local pill = new("Frame", {
					Size = UDim2.fromOffset(40, 22), Position = UDim2.new(1, -52, 0.5, -11),
					BackgroundColor3 = G.switchOff, BackgroundTransparency = 0.15, BorderSizePixel = 0,
				}, parent)
				corner(pill, 11)
				stroke(pill, 0.85, 1)
				local knob = new("Frame", {
					Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(3, 3),
					BackgroundColor3 = G.text, BorderSizePixel = 0,
				}, pill)
				corner(knob, 8)
				local c = { _v = (value == true), _enabled = true }
				local function paint(anim)
					local on = c._v
					if anim and animations then
						tw(pill, { BackgroundColor3 = on and G.green or G.switchOff })
						tw(knob, { Position = on and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3) })
					else
						pill.BackgroundColor3 = on and G.green or G.switchOff
						knob.Position = on and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3)
					end
				end
				Hub.Conn(parent.MouseButton1Click, function()
					if not c._enabled then return end
					c._v = not c._v
					paint(true)
					onChange(c._v)
				end)
				function c:Set(v, silent)
					local nv = (v == true)
					local changed = (nv ~= self._v)
					self._v = nv
					paint(false)
					if changed and not silent then onChange(nv) end
				end
				function c:Get() return self._v end
				function c:SetEnabled(en)
					self._enabled = (en ~= false)
					pill.BackgroundTransparency = self._enabled and 0.15 or 0.5
				end
				paint(false)
				return c
			end

			-- tombol kaca di kanan baris (dropdown / aksi)
			local function rightButton(parent, wScale, xScale)
				local b = new("TextButton", {
					Size = UDim2.new(wScale, -12, 0, 26), Position = UDim2.new(xScale, 0, 0.5, -13),
					BackgroundColor3 = G.glass, BackgroundTransparency = 0.25, Text = "",
					AutoButtonColor = false, BorderSizePixel = 0,
				}, parent)
				corner(b, 7)
				stroke(b, 0.85, 1)
				Hub.Conn(b.MouseEnter, function() tw(b, { BackgroundTransparency = 0.05 }) end)
				Hub.Conn(b.MouseLeave, function() tw(b, { BackgroundTransparency = 0.25 }) end)
				return b
			end

			function page:Toggle(info)
				info = info or {}
				local r = beginRow(40, true)
				local api = rowTexts(r, info)
				local c = makeToggle(r, info.value, info.onChange or function() end)
				Hub.Conn(r.MouseEnter, function() tw(r, { BackgroundTransparency = 0.55 }) end)
				Hub.Conn(r.MouseLeave, function() tw(r, { BackgroundTransparency = 1 }) end)
				return wrapCtrl(c, api)
			end

			function page:Choice(info)
				info = info or {}
				local r = beginRow(40)
				local api = rowTexts(r, { title = info.title, desc = info.desc }, UDim2.new(0.45, -12, 0, 16))
				local btn = rightButton(r, 0.51, 0.49)
				local tx = label(btn, UDim2.new(1, -24, 1, 0), UDim2.fromOffset(8, 0), "", G.text, Enum.Font.GothamMedium, 11)
				tx.TextTruncate = Enum.TextTruncate.AtEnd
				local arrow = label(btn, UDim2.fromOffset(16, 26), UDim2.new(1, -18, 0, 0), "v", G.sub, Enum.Font.GothamBold, 11)
				arrow.TextXAlignment = Enum.TextXAlignment.Center
				local onChange = info.onChange or function() end
				local c = { _options = info.options or {}, _v = info.value, _enabled = true }
				local function labelOf(v)
					for _, o in ipairs(c._options) do
						if o.value == v then return tostring(o.label) end
					end
					return nil
				end
				local function paint()
					local l = labelOf(c._v)
					local t = l or (c._v ~= nil and tostring(c._v) or "-")
					if tx.Text ~= t then tx.Text = t end
				end
				Hub.Conn(btn.MouseButton1Click, function()
					if c._enabled then openDropdown(btn, c._options, c._v, function(v) c:Set(v, false) end) end
				end)
				function c:Set(v, silent)
					local changed = (v ~= self._v)
					self._v = v
					paint()
					if changed and not silent then onChange(v) end
				end
				function c:Get() return self._v end
				function c:SetOptions(options, keepValue)
					self._options = options or {}
					if not keepValue and labelOf(self._v) == nil then
						self._v = (self._options[1] and self._options[1].value) or nil
					end
					paint()
				end
				function c:SetEnabled(en)
					self._enabled = (en ~= false)
					btn.BackgroundTransparency = self._enabled and 0.25 or 0.6
					tx.TextTransparency = self._enabled and 0 or 0.4
				end
				paint()
				return wrapCtrl(c, api, { SetOptions = function(self, options, keepValue) c:SetOptions(options, keepValue) end })
			end

			local function makeBox(r, info, numeric)
				local box = new("TextBox", {
					Size = UDim2.new(0.42, -12, 0, 26), Position = UDim2.new(0.58, 0, 0.5, -13),
					BackgroundColor3 = G.input, BackgroundTransparency = 0.22, TextColor3 = G.text,
					PlaceholderText = info.placeholder or "", PlaceholderColor3 = G.dim,
					Text = tostring(info.value or ""), ClearTextOnFocus = false,
					Font = Enum.Font.GothamMedium, TextSize = 11, BorderSizePixel = 0,
				}, r)
				corner(box, 7)
				stroke(box, 0.85, 1)
				new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, box)
				local onChange = info.onChange or function() end
				local c = { _v = info.value, _enabled = true }
				local tok = nil
				local function commit()
					local raw = box.Text
					if numeric then
						local n = tonumber(string.gsub(raw, "[^%d]", "")) or 0
						if info.min then n = math.max(info.min, n) end
						if info.max then n = math.min(info.max, n) end
						n = math.floor(n + 0.5)
						if box.Text ~= tostring(n) then box.Text = tostring(n) end
						if n ~= c._v then
							c._v = n
							onChange(n)
						end
					elseif raw ~= c._v then
						c._v = raw
						onChange(raw)
					end
				end
				if numeric then
					Hub.Conn(box.FocusLost, commit)
				else
					Hub.Conn(box:GetPropertyChangedSignal("Text"), function()
						if not box:IsFocused() then return end
						cancel(tok)
						tok = later(0.4, commit)
					end)
					Hub.Conn(box.FocusLost, function()
						cancel(tok)
						commit()
					end)
				end
				function c:Set(v, silent)
					if numeric then
						local n = math.floor((tonumber(v) or 0) + 0.5)
						if info.min then n = math.max(info.min, n) end
						if info.max then n = math.min(info.max, n) end
						local changed = (n ~= self._v)
						self._v = n
						if box.Text ~= tostring(n) then box.Text = tostring(n) end
						if changed and not silent then onChange(n) end
					else
						local sv = tostring(v or "")
						local changed = (sv ~= self._v)
						self._v = sv
						if box.Text ~= sv then box.Text = sv end
						if changed and not silent then onChange(sv) end
					end
				end
				function c:Get() return self._v end
				function c:SetEnabled(en)
					self._enabled = (en ~= false)
					box.TextTransparency = self._enabled and 0 or 0.4
				end
				return c
			end

			function page:Number(info)
				info = info or {}
				local r = beginRow(40)
				local api = rowTexts(r, { title = info.title, desc = info.desc }, UDim2.new(0.54, -12, 0, 16))
				return wrapCtrl(makeBox(r, info, true), api)
			end

			function page:Text(info)
				info = info or {}
				local r = beginRow(40)
				local api = rowTexts(r, { title = info.title, desc = info.desc }, UDim2.new(0.54, -12, 0, 16))
				return wrapCtrl(makeBox(r, info, false), api)
			end

			function page:Button(info)
				info = info or {}
				local full = (info.full == true)
				local r = beginRow(full and 38 or 40)
				local api
				if full then
					-- tombol selebar kotak (gaya tombol "Hop Server" / "Reset Counter" yang dulu)
					api = rowTexts(r, { title = info.title, desc = nil }, UDim2.new(1, -24, 0, 0))
				else
					api = rowTexts(r, { title = info.title, desc = info.desc }, UDim2.new(0.45, -12, 0, 16))
				end
				local color = info.color or (full and G.input or G.glass)
				local b
				if full then
					b = new("TextButton", {
						Size = UDim2.new(1, -24, 0, 26), Position = UDim2.fromOffset(12, 6),
						BackgroundColor3 = color, BackgroundTransparency = full and 0.2 or 0.25,
						Text = info.text or "JALANKAN", TextColor3 = G.text,
						Font = Enum.Font.GothamMedium, TextSize = 11, AutoButtonColor = false, BorderSizePixel = 0,
					}, r)
				else
					b = rightButton(r, 0.51, 0.49)
					b.BackgroundColor3 = color
					b.Text = info.text or "JALANKAN"
					b.Font = Enum.Font.GothamMedium
					b.TextSize = 11
					b.TextColor3 = G.text
				end
				if full then
					corner(b, 7)
					stroke(b, 0.85, 1)
					Hub.Conn(b.MouseEnter, function() tw(b, { BackgroundTransparency = 0.05 }) end)
					Hub.Conn(b.MouseLeave, function() tw(b, { BackgroundTransparency = 0.2 }) end)
				end
				local ctrl = { _enabled = true, _text = info.text or "JALANKAN" }
				local confirming, tok = false, nil
				local function paint()
					b.Text = confirming and tostring(info.confirm) or ctrl._text
					b.BackgroundColor3 = confirming and G.red or color
				end
				local function revert()
					confirming = false
					cancel(tok)
					paint()
				end
				Hub.Conn(b.MouseButton1Click, function()
					if not ctrl._enabled then return end
					if info.confirm and not confirming then
						confirming = true
						paint()
						tok = later(4, revert)
						return
					end
					if confirming then
						confirming = false
						cancel(tok)
					end
					paint()
					if type(info.onClick) == "function" then info.onClick() end
				end)
				function ctrl:SetText(t)
					ctrl._text = tostring(t or "")
					paint()
				end
				function ctrl:Get() return ctrl._text end
				function ctrl:SetEnabled(en)
					ctrl._enabled = (en ~= false)
					b.BackgroundTransparency = ctrl._enabled and 0.25 or 0.6
					b.TextTransparency = ctrl._enabled and 0 or 0.4
				end
				return wrapCtrl(ctrl, api, { SetText = function(self, t) ctrl:SetText(t) end })
			end

			-- baris tombol segmen: pemilih kecil berjejer (ala tombol filter ALL / ITEMS / PETS / GEAR)
			-- info: { options = { {label=, value=}, ... }, value=?, onChange=function(v) end, extra = { text=, onClick=function() end } | nil }
			function page:Segment(info)
				info = info or {}
				local options = info.options or {}
				local extra = info.extra
				local hasExtra = (type(extra) == "table")
				local count = #options + (hasExtra and 1 or 0)
				local r = beginRow(36)
				new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 7) }, r)
				local onChange = info.onChange or function() end
				local c = { _v = info.value, _btns = {} }
				for i, o in ipairs(options) do
					local b = new("TextButton", {
						Size = UDim2.new(1 / count, -4, 0, 22), Position = UDim2.new((i - 1) / count, 0, 0, 0),
						BackgroundColor3 = G.glass, BackgroundTransparency = 0.25, Text = tostring(o.label),
						TextColor3 = G.sub, Font = Enum.Font.GothamMedium, TextSize = 10,
						AutoButtonColor = false, BorderSizePixel = 0,
					}, r)
					corner(b, 6)
					local v = o.value
					Hub.Conn(b.MouseButton1Click, function()
						c:Set(v, false)
					end)
					c._btns[i] = b
				end
				if hasExtra then
					local b = new("TextButton", {
						Size = UDim2.new(1 / count, 0, 0, 22), Position = UDim2.new(#options / count, 0, 0, 0),
						BackgroundColor3 = G.glass, BackgroundTransparency = 0.2, Text = tostring(extra.text or ""),
						TextColor3 = G.text, Font = Enum.Font.GothamMedium, TextSize = 10,
						AutoButtonColor = false, BorderSizePixel = 0,
					}, r)
					corner(b, 6)
					stroke(b, 0.86, 1)
					Hub.Conn(b.MouseEnter, function() tw(b, { BackgroundTransparency = 0.05 }) end)
					Hub.Conn(b.MouseLeave, function() tw(b, { BackgroundTransparency = 0.2 }) end)
					Hub.Conn(b.MouseButton1Click, function()
						if type(extra.onClick) == "function" then extra.onClick() end
					end)
				end
				local function paint()
					for i, o in ipairs(options) do
						local act = (o.value == c._v)
						local b = c._btns[i]
						b.BackgroundColor3 = act and G.accent or G.glass
						b.TextColor3 = act and G.text or G.sub
					end
				end
				function c:Set(v, silent)
					local changed = (v ~= self._v)
					self._v = v
					paint()
					if changed and not silent then onChange(v) end
				end
				function c:Get() return self._v end
				paint()
				return c
			end

			-- beberapa kotak angka dalam satu baris (ala Qty / Harga / BuyNow) + tombol opsional di kanan.
			-- info: { fields = { { label=, value=, width=?, min=?, max=?, fmt=bool (titik ribuan), blankZero=bool, onChange=function(n) end }, ... },
			--         button = { text=, width=?, onClick=function(ctrl) end } | nil }
			-- nilai dikirim ke onChange saat selesai ngetik (FocusLost). ctrl:Set(i, nilai, silent?) untuk mengisi dari luar.
			function page:Inputs(info)
				info = info or {}
				local fields = info.fields or {}
				local btn = info.button
				local hasBtn = (type(btn) == "table")
				local r = beginRow(42)
				local c = { _f = {} }
				local btnW = hasBtn and (btn.width or 0.24) or 0
				local auto, used = 0, 0
				for _, f in ipairs(fields) do
					if f.width then used += f.width else auto += 1 end
				end
				local autoW = (auto > 0) and math.max(0.08, (1 - btnW - used) / auto) or 0
				local x = 0
				for i, f in ipairs(fields) do
					local w = f.width or autoW
					local box = new("TextBox", {
						Size = UDim2.new(w, -6, 0, 28), Position = UDim2.new(x, 10, 0.5, -14),
						BackgroundColor3 = G.input, BackgroundTransparency = 0.22, TextColor3 = G.text,
						PlaceholderText = tostring(f.label or ""), PlaceholderColor3 = G.dim,
						Text = "", ClearTextOnFocus = false, Font = Enum.Font.GothamMedium, TextSize = 11,
						BorderSizePixel = 0,
					}, r)
					corner(box, 7)
					stroke(box, 0.85, 1)
					new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, box)
					local fld = {
						box = box, _v = 0, fmt = (f.fmt == true), blankZero = (f.blankZero == true),
						min = f.min, max = f.max, onChange = f.onChange or function() end,
					}
					local function display(v)
						if fld.blankZero and v == 0 then return "" end
						return fld.fmt and Hub.FmtInt(v) or tostring(v)
					end
					-- terima "1000", "1.000.000", "1,5m", "25k" (sama seperti parser hub lama)
					function fld:Set(v, silent)
						local nv = math.floor(tonumber(v) or 0)
						if fld.min then nv = math.max(fld.min, nv) end
						if fld.max then nv = math.min(fld.max, nv) end
						local changed = (nv ~= self._v)
						self._v = nv
						local t = display(nv)
						if self.box.Text ~= t then self.box.Text = t end
						if changed and not silent then self.onChange(nv) end
					end
					Hub.Conn(box.FocusLost, function()
						fld:Set(Hub.ParseNum(box.Text), false)
					end)
					fld:Set(f.value or 0, true)
					c._f[i] = fld
					x += w
				end
				if hasBtn then
					local b = new("TextButton", {
						Size = UDim2.new(btnW, -14, 0, 28), Position = UDim2.new(x, 4, 0.5, -14),
						BackgroundColor3 = G.glass, BackgroundTransparency = 0.2, Text = tostring(btn.text or ""),
						TextColor3 = G.text, Font = Enum.Font.GothamMedium, TextSize = 10,
						AutoButtonColor = false, BorderSizePixel = 0,
					}, r)
					corner(b, 7)
					stroke(b, 0.85, 1)
					Hub.Conn(b.MouseEnter, function() tw(b, { BackgroundTransparency = 0.05 }) end)
					Hub.Conn(b.MouseLeave, function() tw(b, { BackgroundTransparency = 0.2 }) end)
					Hub.Conn(b.MouseButton1Click, function()
						if type(btn.onClick) == "function" then btn.onClick(c) end
					end)
				end
				function c:Set(i, v, silent)
					if self._f[i] then self._f[i]:Set(v, silent) end
				end
				function c:Get(i)
					return self._f[i] and self._f[i]._v or nil
				end
				return c
			end

			-- baris status: teks kecil di dalam kotak, hanya tampil kalau ada isinya
			-- info.mono = font kode di dalam kotak (ala kotak log hub lama), info.color = warna teks
			function page:Status(info)
				info = info or {}
				local mono = (info.mono == true)
				local r = beginRow(0)
				r.AutomaticSize = Enum.AutomaticSize.Y
				r.Visible = false
				new("UIPadding", { PaddingTop = UDim.new(0, mono and 8 or 10), PaddingBottom = UDim.new(0, mono and 8 or 10), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, r)
				if mono then
					r.BackgroundColor3 = G.input
					r.BackgroundTransparency = 0.35
					corner(r, 7)
				end
				local l = new("TextLabel", {
					BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
					Font = mono and Enum.Font.Code or Enum.Font.GothamMedium, TextSize = 11,
					TextColor3 = info.color or (mono and G.sub or G.text), TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
					Text = "", BorderSizePixel = 0,
				}, r)
				local ctrl = { _t = nil }
				function ctrl:Set(text)
					text = tostring(text or "")
					if self._t == text then return end
					self._t = text
					l.Text = text
					r.Visible = (text ~= "")
				end
				function ctrl:Get() return self._t end
				return ctrl
			end

			function page:Note(text)
				local r = beginRow(0)
				r.AutomaticSize = Enum.AutomaticSize.Y
				new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, r)
				local l = new("TextLabel", {
					BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
					Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = G.dim, TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
					Text = tostring(text or ""), BorderSizePixel = 0,
				}, r)
				local ctrl = { _t = tostring(text or "") }
				function ctrl:Set(t)
					t = tostring(t or "")
					if self._t == t then return end
					self._t = t
					l.Text = t
				end
				function ctrl:Get() return self._t end
				return ctrl
			end

			function page:Pad(px)
				beginRow(math.max(0, tonumber(px) or 6))
			end
			function page:Divider()
				beginRow(1)
			end

			-- daftar baris ringkas (item lelang, misi tavern, pahlawan, tawaran trade)
			function page:List(info)
				info = info or {}
				local maxRows = info.max or 60
				local r = beginRow(40)
				new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, r)
				local sf = new("ScrollingFrame", {
					BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 40),
					CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
					ScrollBarThickness = 3, ScrollBarImageColor3 = G.accent,
					ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.Never,
				}, r)
				new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, sf)
				local ctrl = { _rows = {}, _sig = nil }
				local function rebuild()
					local rows = ctrl._rows
					-- tanda tangan isi: jangan bangun ulang kalau isinya sama
					local sig, n = {}, 0
					for i, row in ipairs(rows) do
						if i > maxRows then break end
						n += 1
						sig[#sig + 1] = table.concat({ tostring(row.title or ""), tostring(row.desc or ""), row.selected and "1" or "0", tostring(row.right and row.right.text or ""), row.badge and tostring(row.badge) or "" }, "\1")
					end
					sig = table.concat(sig, "\2")
					if sig == ctrl._sig then return end
					ctrl._sig = sig
					for _, c in ipairs(sf:GetChildren()) do
						if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
					end
					local total = 0
					for i = 1, n do
						local row = rows[i]
						local hasDesc = (not compact) and type(row.desc) == "string" and row.desc ~= ""
						local h = hasDesc and 36 or 24
						total += h + 3
						local right = row.right
						local sel = (row.selected == true)
						local it = new("TextButton", {
							Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = sel and G.accent or G.input,
							BackgroundTransparency = sel and 0.25 or 0.35, Text = "",
							AutoButtonColor = false, LayoutOrder = i, BorderSizePixel = 0,
						}, sf)
						corner(it, 6)
						local x0 = 8
						if row.badge then
							x0 = 18
							local dot = new("Frame", { Size = UDim2.fromOffset(4, 14), Position = UDim2.new(0, 6, 0.5, -7), BackgroundColor3 = row.badge, BorderSizePixel = 0 }, it)
							corner(dot, 2)
						end
						local rightW = 0
						if type(right) == "table" and right.kind == "Button" then
							rightW = 66
							local bb = new("TextButton", {
								Size = UDim2.fromOffset(58, 18), Position = UDim2.new(1, -68, 0.5, -9),
								BackgroundColor3 = G.input, BackgroundTransparency = 0.2, Text = tostring(right.text or "PILIH"),
								TextColor3 = right.color or G.accent, Font = Enum.Font.GothamBold, TextSize = 10,
								AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 3,
							}, it)
							corner(bb, 5)
							stroke(bb, 0.8, 1)
							bb.MouseButton1Click:Connect(function()
								if Hub.IsAlive() and type(right.onClick) == "function" then right.onClick(row) end
							end)
						end
						local ttl = label(it, UDim2.new(1, -(x0 + rightW + 6), 0, hasDesc and 13 or 16), UDim2.fromOffset(x0, hasDesc and 5 or 4), tostring(row.title or ""), sel and G.text or G.sub, sel and Enum.Font.GothamBold or Enum.Font.Gotham, 11)
						ttl.TextTruncate = Enum.TextTruncate.AtEnd
						if hasDesc then
							local d = label(it, UDim2.new(1, -(x0 + rightW + 6), 0, 14), UDim2.fromOffset(x0, 19), row.desc, G.dim, Enum.Font.Gotham, 9)
							d.TextTruncate = Enum.TextTruncate.AtEnd
						end
						it.MouseButton1Click:Connect(function()
							if Hub.IsAlive() and type(row.onClick) == "function" then row.onClick(row) end
						end)
					end
					if n == 0 then
						total = 20
						label(sf, UDim2.new(1, 0, 0, 18), UDim2.new(), "Kosong", G.dim, Enum.Font.Gotham, 10)
					end
					local h = info.height or math.clamp(total, 20, 150) -- info.height: tinggi tetap (ala list item lelang lama)
					sf.Size = UDim2.new(1, 0, 0, h)
					r.Size = UDim2.new(1, 0, 0, h + 14)
				end
				table.insert(reflowers, function()
					ctrl._sig = nil -- tinggi baris list berubah saat mode ringkas
					rebuild()
				end)
				function ctrl:Set(rows)
					self._rows = (type(rows) == "table") and rows or {}
					rebuild()
				end
				function ctrl:Clear()
					self._rows = {}
					rebuild()
				end
				function ctrl:Get() return self._rows end
				rebuild()
				return ctrl
			end

			return page
		end

		function win.Page(id)
			local pg = pages[id]
			if pg then return pg end
			if orderOf[id] == nil then return nil end
			pg = makePage(id)
			pages[id] = pg
			if type(opts.build) == "function" then opts.build(id, pg) end
			return pg
		end

		for i, def in ipairs(pageDefs) do
			orderOf[def.id] = i
			local btn = new("TextButton", {
				Name = def.id, Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = G.glass,
				BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false, Text = "",
				LayoutOrder = i,
			}, sideList)
			corner(btn, 8)
			local dot = new("Frame", { Size = UDim2.fromOffset(4, 16), Position = UDim2.new(0, 6, 0.5, -8), BackgroundColor3 = G.accent, BorderSizePixel = 0, Visible = false }, btn)
			corner(dot, 2)
			local nm = tostring(def.name or def.id)
			local lbl = label(btn, UDim2.new(1, -18, 1, 0), UDim2.fromOffset(16, 0), nm, G.sub, Enum.Font.GothamMedium, 12)
			lbl.TextTruncate = Enum.TextTruncate.AtEnd
			local st = stroke(btn, 1, 1)
			local id = def.id
			Hub.Conn(btn.MouseButton1Click, function() win.Show(id) end)
			Hub.Conn(btn.MouseEnter, function()
				if not (win.current and win.current.id == id) then tw(btn, { BackgroundTransparency = 0.72 }) end
			end)
			Hub.Conn(btn.MouseLeave, function()
				if not (win.current and win.current.id == id) then tw(btn, { BackgroundTransparency = 1 }) end
			end)
			navItems[id] = { btn = btn, dot = dot, lbl = lbl, st = st }
		end

		function win.Show(id)
			local pg = win.Page(id)
			if not pg then
				-- id tidak dikenal (mis. tab lama dari config tersimpan): tampilkan tab pertama
				local first = pageDefs[1]
				if not first then return end
				id = first.id
				pg = win.Page(id)
				if not pg then return end
			end
			closeDropdown()
			if minimized then setMinimized(false) end
			for pid, other in pairs(pages) do
				other.frame.Visible = (pid == id)
			end
			win.current = pg
			styleNav()
			pg.frame.CanvasPosition = Vector2.zero
			if type(opts.onShow) == "function" then opts.onShow(id) end
		end

		-- RightShift / tombol melayang: sembunyikan atau tampilkan seluruh GUI
		function win.Hide()
            if Hub.Perf then Hub.Perf.SetInteractive(false) end
			closeDropdown()
			sg.Enabled = false
			floatBtn.Visible = true
		end
		function win.Open()
            if Hub.Perf then Hub.Perf.SetInteractive(not minimized) end
			sg.Enabled = true
			floatBtn.Visible = false
			relayout()
		end
		function win.IsOpen() return sg.Enabled end
		function win.IsMinimized() return minimized end
		function win.SetMinimized(on) setMinimized(on == true) end
		function win.SetBackdrop(on)
			backdrop.Visible = (on == true)
		end
		function win.Destroy()
			pcall(sg.Destroy, sg)
			pcall(floatSg.Destroy, floatSg)
		end
		floatBtn.MouseButton1Click:Connect(function()
			if Hub.IsAlive() then win.Open() end
		end)

		relayout()
		lastWin = win
		return win
	end

	function UI.SetBackdrop(on)
		if lastWin then lastWin.SetBackdrop(on) end
	end
end

-- ============================================================================
-- 20_perf: mode hemat (Low / Super Low / Brutal)
-- Hanya menyentuh sisi klien (render 3D, VFX, suara, GUI). Semua bisa dikembalikan.
-- Tidak ada loop per-frame: pemindaian instance diiris <= 4 ms per frame.
-- ============================================================================
do
	local RunService = game:GetService("RunService")
	local Lighting = game:GetService("Lighting")
	local Workspace = game:GetService("Workspace")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")

	local Perf = { level = 0 }
	Hub.Perf = Perf
	Hub.DefCfg("perfLevel", 0)

	local NAMES = { [0] = "Mati", [1] = "Low", [2] = "Super Low", [3] = "Brutal" }
	local FPS = { [0] = 0, [1] = 20, [2] = 10, [3] = 5 }
	local WAIT = { [0] = 1, [1] = 1, [2] = 1.5, [3] = 1.5 }

	local LIGHT = {
		GlobalShadows = false,
		EnvironmentDiffuseScale = 0,
		EnvironmentSpecularScale = 0,
		ShadowSoftness = 0,
	}
	local TERRAIN = {
		Decoration = false,
		WaterWaveSize = 0,
		WaterWaveSpeed = 0,
		WaterReflectance = 0,
		WaterTransparency = 1,
	}
	local FX_CLASS = { ParticleEmitter = true, Trail = true, Beam = true, Smoke = true, Fire = true, Sparkles = true }
	local TEX_CLASS = { Decal = true, Texture = true }
	local HUB_GUI = { APL_CustomHub = true, APL_HubFloat = true, APL_Toasts = true }

	local savedProps = setmetatable({}, { __mode = "k" }) -- [instance] = { [prop] = nilai lama }
	local savedGui = setmetatable({}, { __mode = "k" })   -- [ScreenGui] = Enabled lama
	local hookFx, hookGui = nil, nil
	local orig = nil        -- fungsi/opsi modul game yang diganti noop
	local resourceOriginal = nil
    local resourceProps = setmetatable({}, {__mode="k"})
    local resourceConnections = {}
    local resourceImages = setmetatable({}, {__mode="k"})
    local resourcesReady = false
    local resourceAdded = nil
    local oldFps = nil
    local scanGeneration = 0
	local oldQuality = nil
	local can3d = nil
	local noop = function() end

	-- ------------------------------------------------------------------- util
	local function setProp(inst, prop, value)
		local rec = savedProps[inst]
		if not rec then
			rec = {}
			savedProps[inst] = rec
		end
		if rec[prop] == nil then
			local ok, old = pcall(function() return inst[prop] end)
			if not ok then return end
			rec[prop] = old
		end
		pcall(function() inst[prop] = value end)
	end

	local function restoreProps()
		for inst, rec in pairs(savedProps) do
			for prop, old in pairs(rec) do
				pcall(function() inst[prop] = old end)
			end
		end
		table.clear(savedProps)
	end

	-- ------------------------------------------------- modul VFX / suara game
	local function patchModules(on)
		local PE, Field, BA, ugs
		pcall(function() PE = require(ReplicatedStorage.Client.PixelEffects) end)
		Hub.RestoreId()
		pcall(function() Field = require(ReplicatedStorage.Client.Field) end)
		Hub.RestoreId()
		pcall(function() BA = require(ReplicatedStorage.Client.BattleAudio) end)
		Hub.RestoreId()
		pcall(function() ugs = UserSettings():GetService("UserGameSettings") end)
		if on then
			if not orig then
				orig = { pe = {}, field = {}, ba = {} }
				if type(PE) == "table" then
					if type(PE.Opts) == "table" then
						orig.peOpts = {}
						for _, k in ipairs({ "fx", "shake", "nums", "flash" }) do orig.peOpts[k] = PE.Opts[k] end
					end
					for _, k in ipairs({ "Bits", "Flash", "Shake", "Dim" }) do
						if type(PE[k]) == "function" then orig.pe[k] = PE[k] end
					end
				end
				if type(Field) == "table" then
					orig.animFps = Field.AnimFps
					for _, k in ipairs({ "PopNumber", "PText", "ReadyAura" }) do
						if type(Field[k]) == "function" then orig.field[k] = Field[k] end
					end
				end
				if type(BA) == "table" then
					for _, k in ipairs({ "Event", "Theme" }) do
						if type(BA[k]) == "function" then orig.ba[k] = BA[k] end
					end
				end
				if ugs then orig.vol = ugs.MasterVolume end
			end
			if type(PE) == "table" then
				if type(PE.Opts) == "table" and orig.peOpts then
					PE.Opts.fx = 1
					PE.Opts.shake = false
					PE.Opts.nums = false
					PE.Opts.flash = false
				end
				for k in pairs(orig.pe) do PE[k] = noop end
			end
			if type(Field) == "table" then
				Field.AnimFps = 1
				for k in pairs(orig.field) do Field[k] = noop end
			end
			if type(BA) == "table" then
				for k in pairs(orig.ba) do BA[k] = noop end
			end
			if ugs then pcall(function() ugs.MasterVolume = 0 end) end
		elseif orig then
			if type(PE) == "table" then
				if type(PE.Opts) == "table" and orig.peOpts then
					for k, v in pairs(orig.peOpts) do PE.Opts[k] = v end
				end
				for k, fn in pairs(orig.pe) do PE[k] = fn end
			end
			if type(Field) == "table" then
				if orig.animFps ~= nil then Field.AnimFps = orig.animFps end
				for k, fn in pairs(orig.field) do Field[k] = fn end
			end
			if type(BA) == "table" then
				for k, fn in pairs(orig.ba) do BA[k] = fn end
			end
			if ugs and orig.vol ~= nil then pcall(function() ugs.MasterVolume = orig.vol end) end
			orig = nil
		end
	end


    -- Release native GUI asset references and stop only verified cosmetic producers.
    local function resourceSet(inst, prop, value)
        local props = resourceProps[inst]
        if not props then props = {} resourceProps[inst] = props end
        if props[prop] == nil then props[prop] = inst[prop] end
        if inst[prop] ~= value then inst[prop] = value end
    end
    local function clearNativeImage(inst)
        if Perf.level ~= 3 then return end
        if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
            resourceImages[inst] = true
            if inst.Image ~= "" then resourceSet(inst,"Image","") end
        end
    end
    local function restoreResources()
        resourcesReady = false
        if resourceAdded then resourceAdded:Disconnect() resourceAdded = nil end
        for connection in pairs(resourceConnections) do pcall(function() connection:Enable() end) end
        table.clear(resourceConnections)
        if resourceOriginal then
            for _, record in ipairs(resourceOriginal.functions) do record.owner[record.key] = record.fn end
            if resourceOriginal.audio then
                pcall(resourceOriginal.audio.SetLevels,resourceOriginal.music,resourceOriginal.sfx)
            end
        end
        for inst, props in pairs(resourceProps) do
            if inst.Parent then
                for prop, value in pairs(props) do pcall(function() inst[prop] = value end) end
            end
        end
        table.clear(resourceProps)
        table.clear(resourceImages)
        resourceOriginal = nil
        Hub.RestoreId()
    end
    local function applyResources()
        local client = ReplicatedStorage:FindFirstChild("Client")
        if not client then return end
        local function module(name)
            local inst = client:FindFirstChild(name)
            if not inst then return nil end
            local ok, value = pcall(require,inst)
            Hub.RestoreId()
            return ok and value or nil
        end
        local PE, Audio, NativeUI = module("PixelEffects"), module("Audio"), module("UI")
        resourceOriginal = {functions={},audio=Audio}
        local function patch(owner,key,fn)
            if type(owner) == "table" and type(owner[key]) == "function" then
                table.insert(resourceOriginal.functions,{owner=owner,key=key,fn=owner[key]})
                owner[key] = fn
            end
        end
        if PE and type(PE.SetOpts) == "function" then
            local original = PE.SetOpts
            patch(PE,"SetOpts",function(options)
                local light = type(options) == "table" and table.clone(options) or {}
                light.fx, light.shake, light.nums, light.flash = 1, false, false, false
                return original(light)
            end)
            PE.SetOpts(PE.Opts)
        end
        if Audio then
            resourceOriginal.music, resourceOriginal.sfx = Audio.Levels()
            local original = Audio.SetLevels
            patch(Audio,"SetLevels",function() return original(0,0) end)
            Audio.SetLevels(0,0)
            for _, sound in ipairs(game:GetService("SoundService"):GetDescendants()) do
                if sound:IsA("Sound") then
                    pcall(function()
                        resourceSet(sound,"SoundId","")
                        sound:Stop()
                    end)
                end
            end
        end
        -- These callbacks only repaint HUD and windows. Keep player data, battle and trade events running.
        patch(NativeUI,"RefreshCosmeticsIfChanged",noop)
        if NativeUI and type(NativeUI.OnData) == "function" and typeof(getupvalues) == "function" then
            for _, value in pairs(getupvalues(NativeUI.OnData)) do
                if type(value) == "table" and type(rawget(value,"RefreshHud")) == "function" and type(rawget(value,"RedrawWindowsSoon")) == "function" then
                    for _,key in ipairs({"RefreshHud","RefreshDots","RedrawWindowsSoon","AnnounceNewBest"}) do patch(value,key,noop) end
                end
            end
        end
        if typeof(getconnections) == "function" then
            for _, signal in ipairs({RunService.Heartbeat,RunService.RenderStepped}) do
                for _, connection in ipairs(getconnections(signal)) do
                    local readable, callback, enabled = pcall(function() return connection.Function, connection.Enabled end)
                    if readable and callback and enabled then
                        local ok, source = pcall(function() return debug.info(callback,"s") end)
                        if ok and (source == "ReplicatedStorage.Client.Audio" or source == "ReplicatedStorage.Client.PixelEffects") then
                            local disabled = pcall(function() connection:Disable() end)
                            if disabled then resourceConnections[connection] = true end
                        end
                    end
                end
            end
        end
        local pg = Hub.Player:FindFirstChild("PlayerGui")
        if pg then
            for _,gui in ipairs(pg:GetChildren()) do
                if gui:IsA("ScreenGui") and not HUB_GUI[gui.Name] then
                    for _, inst in ipairs(gui:GetDescendants()) do clearNativeImage(inst) end
                end
            end
            resourceAdded = pg.DescendantAdded:Connect(function(inst)
                local screen = inst:FindFirstAncestorOfClass("ScreenGui")
                if screen and not HUB_GUI[screen.Name] then pcall(clearNativeImage,inst) end
            end)
        end
        Hub.RestoreId()
        resourcesReady = true
    end

	-- -------------------------------------------------- partikel / tekstur
	local function muteInstance(inst)
		local cn = inst.ClassName
		if FX_CLASS[cn] then
			setProp(inst, "Enabled", false)
		elseif TEX_CLASS[cn] then
			setProp(inst, "Transparency", 1)
		end
	end

	-- jalankan fn (yang memanggil coroutine.yield()) diiris <= 4 ms per frame
	local function runSliced(fn)
		local co = coroutine.create(fn)
        local generation = scanGeneration
		local function pump()
            if generation ~= scanGeneration or not Hub.IsAlive() then return end
			local deadline = os.clock() + 0.004
			while coroutine.status(co) ~= "dead" and os.clock() < deadline do
				local ok, err = coroutine.resume(co)
				if not ok then
					warn("[APLHub] perf: " .. tostring(err))
					return
				end
			end
			if coroutine.status(co) ~= "dead" then
				Hub.Wait(0)
				if Hub.IsAlive() then pump() end
			end
		end
		Hub.Spawn(pump)
	end

	local function scanWorkspace()
		local list = Workspace:GetDescendants()
		for i = 1, #list do
			if Perf.level < 2 then return end
			muteInstance(list[i])
			if i % 48 == 0 then coroutine.yield() end
		end
	end

	-- ------------------------------------------------------------- GUI game
	local function hideGui(inst)
		local ok, isGui = pcall(function() return inst:IsA("ScreenGui") end)
		if not (ok and isGui) or HUB_GUI[inst.Name] then return end
		if Perf.level < 2 and inst.Name ~= "RollBrawl" then return end
		if savedGui[inst] == nil then
			local okE, en = pcall(function() return inst.Enabled end)
			if not okE then return end
			savedGui[inst] = en
		end
		pcall(function() inst.Enabled = false end)
	end

	local function hideAllGui()
		local pg = Hub.Player:FindFirstChild("PlayerGui")
		if not pg then return nil end
		for _, g in ipairs(pg:GetChildren()) do hideGui(g) end
		return pg.ChildAdded
	end

	-- ------------------------------------------------------------------ API
	local function describe(level)
		if level <= 0 then return "Mati: semuanya normal" end
		local threeD = can3d and "3D mati" or "3D tetap nyala"
		if level == 1 then
			return string.format("Low: %s, HUD game + VFX + suara mati, FPS %d", threeD, FPS[1])
		elseif level == 2 then
			return string.format("Super Low: %s, semua GUI game + partikel + tekstur mati, FPS %d", threeD, FPS[2])
		end
		return string.format("Brutal: semua Super Low (%s) + FPS %d + grafis lvl 1", threeD, FPS[3])
	end
	Perf.Describe = describe

	function Perf.Level()
		return Perf.level
	end

	function Perf.LevelName(level)
		return NAMES[math.clamp(math.floor(tonumber(level) or 0), 0, 3)] or "?"
	end

	function Perf.LevelOptions()
		return {
			{ label = "Mati", value = 0 },
			{ label = "Hemat - 20 FPS", value = 1 },
			{ label = "AFK HP - 10 FPS", value = 2 },
			{ label = "AFK Maksimal - 5 FPS", value = 3 },
		}
	end

	function Perf.WaitScale()
		return WAIT[Perf.level] or 1
	end

	function Perf.IsBrutal()
		return Perf.level >= 3
	end

	-- kembalikan semua yang diubah ke kondisi awal
	function Perf.Revert()
		Perf.level = 0
        restoreResources()
        scanGeneration += 1
		if Hub.UI and Hub.UI.SetBackdrop then Hub.UI.SetBackdrop(false) end
		if hookFx then pcall(function() hookFx:Disconnect() end) hookFx = nil end
		if hookGui then pcall(function() hookGui:Disconnect() end) hookGui = nil end
		if can3d then pcall(function() RunService:Set3dRenderingEnabled(true) end) end
		restoreProps()
		for g, en in pairs(savedGui) do
			pcall(function() g.Enabled = en end)
		end
		table.clear(savedGui)
		patchModules(false)
		if oldFps then pcall(function() setfpscap(oldFps) end) end
		if oldQuality then
			pcall(function()
				local ugs = UserSettings():GetService("UserGameSettings")
				ugs.SavedQualityLevel = oldQuality
			end)
			oldQuality = nil
		end
		Hub.RestoreId()
	end

	function Perf.Apply(level)
		level = math.clamp(math.floor(tonumber(level) or 0), 0, 3)
		if can3d == nil then
			can3d = (typeof(RunService.Set3dRenderingEnabled) == "function")
		end
		Perf.Revert()
		Perf.level = level
		Hub.cfg.perfLevel = level

		if level >= 1 then
			if Hub.UI and Hub.UI.SetBackdrop then Hub.UI.SetBackdrop(true) end
			if oldFps == nil and typeof(getfpscap) == "function" then
				local ok, v = pcall(getfpscap)
				v = tonumber(v)
				if ok and v and v > 0 then oldFps = v end
			end
			if can3d then
                local ok = pcall(function() RunService:Set3dRenderingEnabled(false) end)
                can3d = ok
            end
			if FPS[level] > 0 then pcall(function() setfpscap(FPS[level]) end) end
			pcall(function()
				local ugs = UserSettings():GetService("UserGameSettings")
				oldQuality = ugs.SavedQualityLevel
				ugs.SavedQualityLevel = Enum.SavedQualitySetting.QualityLevel1
			end)
			patchModules(true)
            if level == 3 then applyResources() end
			for _, e in ipairs(Lighting:GetChildren()) do
				if e:IsA("PostEffect") then setProp(e, "Enabled", false) end
			end
			for prop, value in pairs(LIGHT) do setProp(Lighting, prop, value) end
			local guiSig = hideAllGui()
			if level >= 2 then
				local terrain = Workspace:FindFirstChildOfClass("Terrain")
				if terrain then
					for prop, value in pairs(TERRAIN) do setProp(terrain, prop, value) end
				end
				if not can3d then hookFx = Hub.Conn(Workspace.DescendantAdded, muteInstance) end
				if guiSig then hookGui = Hub.Conn(guiSig, hideGui) end
				if not can3d then runSliced(scanWorkspace) end
			end
		end

		if Hub.UI then
            Hub.UI.SetAnimations(level == 0 and Hub.cfg.uiAnim ~= false)
            Hub.UI.SetGlass(level == 0 and Hub.cfg.uiGlass ~= false)
        end
        Hub.SaveCfg()
        Hub.Status("perf", describe(level))
        Hub.RestoreId()
	end

    Hub.Worker({flag=function() return resourcesReady and Perf.level == 3 end,key="perfResources",idleWait=10,step=function()
        local count = 0
        for inst in pairs(resourceImages) do
            if inst.Parent then pcall(clearNativeImage,inst) count += 1 else resourceImages[inst] = nil end
        end
        Hub.Status("perfResources", "AFK aset gambar dilepas - " .. count .. " objek")
        return 15
    end})

	-- Brutal: pantau memori Lua tiap 30 dtk (Roblox tidak mengizinkan collectgarbage("collect"))
	Hub.Worker({
		flag = function() return true end,
		key = "perfMem",
		idleWait = 10,
		step = function(ctx)
			if type(gcinfo) == "function" then
				ctx.Status(string.format("RAM client %.0f MB | Lua %.1f MB", (game:GetService("Stats") :: any):GetTotalMemoryUsageMb(), gcinfo() / 1024))
			end
			return 30
		end,
	})

	-- beban CPU skrip hub (update tiap 30 dtk, tanpa loop per-frame)
	Hub.Worker({
		flag = function() return true end,
		key = "cpu",
		idleWait = 30,
		step = function(ctx)
			local pct = Hub.CpuPct()
			ctx.Status(string.format("Worker Hub %.3f%% perkiraan CPU (%d langkah)", pct, Hub.state.steps or 0))
			return 30
		end,
	})

	function Perf.SetResourcesEnabled(on)
        if on and Perf.level == 3 and not resourcesReady then applyResources() elseif not on then restoreResources() end
    end
    function Perf.SetInteractive(on)
        if Perf.level > 0 and typeof(setfpscap) == "function" then
            pcall(setfpscap, on and 20 or FPS[Perf.level])
        end
    end
    Hub.OnCleanup(Perf.Revert)
end

-- ============================================================================
-- 30_core: roll, free pull, hatch, crest, reforge, ramen, raid, boss rush,
--          pelacak gems, hop server, anti-AFK  (porting hub v1, versi ringan)
-- ============================================================================
do
	local M, cfg, st = Hub.M, Hub.cfg, Hub.state
	local TeleportService = game:GetService("TeleportService")
	local HttpService = game:GetService("HttpService")
	local T = Hub.UI.Theme

	-- config (kunci sama dengan v1 supaya setelan lama tetap terbaca)
	Hub.DefCfg("rollOn", false)
	Hub.DefCfg("rollBanner", "Limited")
	Hub.DefCfg("rollCount", 50)
	Hub.DefCfg("rollTier", "normal")
	Hub.DefCfg("rollStopGems", 25000)
	Hub.DefCfg("rollLogs", {})
	Hub.DefCfg("freePullOn", false)
	Hub.DefCfg("hatchOn", false)
	Hub.DefCfg("hatchKind", "egg")
	Hub.DefCfg("crestOn", false)
	Hub.DefCfg("crestUnitKey", nil)
	Hub.DefCfg("crestMinRarity", 4)
	Hub.DefCfg("reforgeOn", false)
	Hub.DefCfg("reforgeGearId", nil)
	Hub.DefCfg("reforgeTier", "S")
	Hub.DefCfg("ramenCookOn", false)
	Hub.DefCfg("ramenEatOn", false)
	Hub.DefCfg("ramenMealId", "taiyaki")
	Hub.DefCfg("raidOn", false)
	Hub.DefCfg("raidBossKey", "rb_golem")
	Hub.DefCfg("raidDiffIdx", 3)
	Hub.DefCfg("rushOn", false)

	-- -------------------------------------------------------------- util
	-- panggil fungsi modul game dengan aman; nil kalau modul/fungsi tidak ada atau error
	local function callMod(fn, ...)
		if type(fn) ~= "function" then return nil end
		local pack = table.pack(pcall(fn, ...))
		Hub.RestoreId()
		if pack[1] then
			return table.unpack(pack, 2, pack.n)
		end
		return nil
	end

	local function cut(s, n)
		return tostring(s or ""):sub(1, n)
	end

	-- ============================================================== ROLL
	local function tierTable(id)
		for _, t in ipairs((M.Defs and M.Defs.SummonTiers) or {}) do
			if t.id == id then return t end
		end
		return nil
	end

	local function tierOptions()
		local out = {}
		for _, t in ipairs((M.Defs and M.Defs.SummonTiers) or {}) do
			table.insert(out, {
				label = string.format("%s (%d/pull)", tostring(t.name or string.upper(tostring(t.id))), tonumber(t.cost) or 100),
				value = t.id,
			})
		end
		if #out == 0 then
			out = {
				{ label = "Normal (100/pull)", value = "normal" },
				{ label = "Gold (1500/pull)", value = "gold" },
				{ label = "Diamond (7500/pull)", value = "diamond" },
			}
		end
		return out
	end

	-- harga per pull mengikuti banner (banner Limited punya rollCost sendiri)
	local function bannerOptions()
		local Defs = M.Defs
		local std = 100
		local lim = 100
		if type(Defs) == "table" then
			std = tonumber(Defs.Roll10Cost and Defs.Roll10Cost / 10) or 100
			local live = callMod(M.BannerUI and M.BannerUI.Live)
			local b = type(live) == "table" and type(live[1]) == "table" and type(Defs.BannerById) == "table" and Defs.BannerById[live[1].id] or nil
			lim = tonumber(b and b.rollCost) or std
		end
		return {
			{ label = string.format("Limited (%s/pull)", Hub.FmtInt(lim)), value = "Limited" },
			{ label = string.format("Standard (%s/pull)", Hub.FmtInt(std)), value = "Standard" },
		}
	end

	local function recordRoll(results)
		local Defs = M.Defs
		if type(results) ~= "table" or type(Defs) ~= "table" then return end
		local logs = type(cfg.rollLogs) == "table" and cfg.rollLogs or {}
		local changed = false
		for _, item in ipairs(results) do
			local key = type(item) == "table" and item.key or nil
			local ch = key and Defs.Chars and Defs.Chars[key] or nil
			if key and ch then
				local isSecret = (type(Defs.IsSecret) == "function" and Defs.IsSecret(key) == true) or ch.secret == true
				local rarity = tonumber(ch.rarity) or 1
				if ch.divine == true or isSecret or ch.limited == true or rarity >= 4 then
					local tag = (ch.divine == true and "DIVINE") or (isSecret and "SECRET") or (ch.limited == true and "LIMITED") or "MYTHIC"
					table.insert(logs, 1, string.format("[%s] [%s] %s", os.date("%H:%M"), tag, Hub.FighterName(nil, key)))
					while #logs > 6 do logs[#logs] = nil end
					changed = true
				end
			end
		end
		if changed then
			cfg.rollLogs = logs
			Hub.SaveCfg()
			Hub.Status("rollLog", table.concat(logs, "\n"))
		end
	end

	Hub.Status("rollLog", (type(cfg.rollLogs) == "table" and #cfg.rollLogs > 0) and table.concat(cfg.rollLogs, "\n") or "Belum ada pull Mythic / Limited / Secret")

	Hub.Worker({
		flag = "rollOn", key = "roll", idleWait = 2, activeWait = 1,
		step = function(ctx)
			local Defs, BannerUI = M.Defs, M.BannerUI
			if type(Defs) ~= "table" or type(BannerUI) ~= "table" then
				ctx.Off("Modul game belum siap")
				return 1
			end
			local d = ctx.Data()
			local count = math.max(1, math.floor(tonumber(cfg.rollCount) or 50))
			local tierId = cfg.rollTier or "normal"
			local live = callMod(BannerUI.Live) or {}
			local bannerId = (cfg.rollBanner == "Limited" and type(live[1]) == "table" and live[1].id) or nil
			local featured = (not bannerId) and callMod(BannerUI.FeaturedNow) or nil
			-- harga asli: Defs.SummonCost(d, jumlah, nil, tier, banner) -- banner Limited punya rollCost sendiri
			local banner = (bannerId and type(Defs.BannerById) == "table" and Defs.BannerById[bannerId]) or nil
			local cost = tonumber(callMod(Defs.SummonCost, d, count, nil, tierTable(tierId), banner)) or (count * 100)
			local gems = tonumber(d.gems) or 0
			local stopAt = math.max(0, math.floor(tonumber(cfg.rollStopGems) or 0))
			if stopAt > 0 and (gems - cost) < stopAt then
				ctx.Off(string.format("Stop: gems %s (batas %s) | total %d pulls", Hub.FmtInt(gems), Hub.FmtInt(stopAt), st.totalPulls or 0))
				return 1
			end
			local _, res = Hub.Ask("Roll", count, bannerId, nil, featured, tierId)
			if Hub.Ok(res) then
				st.rollBatches = (st.rollBatches or 0) + 1
				st.totalPulls = (st.totalPulls or 0) + count
				recordRoll(res.results)
				ctx.OK()
				ctx.Status(string.format("Roll ke-%d (x%d, -%s gems) | total %d pulls", st.rollBatches, count, Hub.FmtInt(cost), st.totalPulls))
			else
				ctx.Status("Roll ditolak: " .. cut(Hub.Msg(res, "gagal"), 46))
				ctx.Fail(Hub.Msg(res, "gagal"))
				return 3
			end
			return math.max(1, tonumber(callMod(Defs.SummonWait, count)) or 2) + 0.1
		end,
	})

	-- ============================================================== FREE PULL
	-- free 10x pull (tiap Defs.FreeEvery detik) dipakai begitu siap
	Hub.Worker({
		flag = "freePullOn", key = "free", idleWait = 5,
		step = function(ctx)
			local Defs, BannerUI = M.Defs, M.BannerUI
			if type(Defs) ~= "table" or type(BannerUI) ~= "table" then
				ctx.Off("Modul game belum siap")
				return 1
			end
			local d = ctx.Data()
			local now = ctx.Now()
			local left = tonumber(callMod(Defs.FreeLeft, d, now))
			if left == nil then
				left = math.max(0, (tonumber(d.freeAt) or 0) + (tonumber(Defs.FreeEvery) or 86400) - now)
			end
			if left > 0 then
				ctx.Status("Free pull dalam " .. Hub.FmtClock(left))
				return math.min(left, 60) + 0.5
			end
			local featured = callMod(BannerUI.FeaturedNow) or nil
			local _, res = Hub.Ask("Roll", 10, nil, "free", featured, nil)
			if Hub.Ok(res) then
				st.freePulls = (st.freePulls or 0) + 10
				recordRoll(res.results)
				ctx.OK()
				ctx.Status(string.format("Free pull x10 sukses | total %d", st.freePulls))
				return 5
			end
			ctx.Status("Free pull ditolak: " .. cut(Hub.Msg(res, "gagal"), 46))
			ctx.Fail(Hub.Msg(res, "gagal"))
			return 15
		end,
	})

	-- ============================================================== HATCH
	Hub.Worker({
		flag = "hatchOn", key = "hatch", idleWait = 2,
		step = function(ctx)
			local Pets = M.Pets
			if type(Pets) ~= "table" then
				ctx.Off("Modul Pets tidak ada")
				return 1
			end
			local d = ctx.Data()
			local kind = (cfg.hatchKind == "beast") and "beast" or "egg"
			local have = tonumber(callMod(Pets.Eggs, d, kind)) or 0
			local room = tonumber(callMod(Pets.Room, d)) or 0
			local batch = math.min(have, room, tonumber(Pets.HatchMany) or 10)
			if batch < 1 then
				-- tetap nyala: lanjut otomatis begitu egg dibeli / bag ada ruang
				if have < 1 then
					ctx.Status("Egg habis - menunggu")
				else
					ctx.Status("Pet bag penuh - menunggu")
				end
				return 5
			end
			local _, res = Hub.Ask("Pet", kind == "beast" and "beast" or "hatch", batch)
			if Hub.Ok(res) and type(res.results) == "table" then
				st.hatched = (st.hatched or 0) + #res.results
				ctx.OK()
				ctx.Status(string.format("Hatch +%d | total %d", #res.results, st.hatched))
			else
				ctx.Status("Hatch ditolak: " .. cut(Hub.Msg(res, "gagal"), 40))
				ctx.Fail(Hub.Msg(res, "gagal"))
				return 3
			end
			return 0.35
		end,
	})

	-- ============================================================== CREST
	local crestUnitCtrl = nil

	local function refreshCrestUnits()
		if not crestUnitCtrl then return end
		local opts = {}
		for _, row in ipairs(Hub.TeamList(Hub.Data())) do
			table.insert(opts, { label = row.label, value = row.value })
		end
		if #opts == 0 then return end
		crestUnitCtrl:SetOptions(opts, true)
		local found = false
		for _, o in ipairs(opts) do
			if o.value == cfg.crestUnitKey then found = true break end
		end
		if not found then
			crestUnitCtrl:Set(opts[1].value, false)
		end
	end

	Hub.Worker({
		flag = "crestOn", key = "crest", idleWait = 2,
		step = function(ctx)
			local Crests = M.Crests
			if type(Crests) ~= "table" then
				ctx.Off("Modul Crests tidak ada")
				return 1
			end
			local d = ctx.Data()
			local key = cfg.crestUnitKey
			if type(key) ~= "string" or type(d.owned) ~= "table" or d.owned[key] == nil then
				key = (type(d.team) == "table" and d.team[1]) or next(d.owned or {})
				if type(key) ~= "string" then
					ctx.Off("Pilih unit dulu")
					return 1
				end
				cfg.crestUnitKey = key
			end
			local tokens = tonumber(d.crestTokens) or 0
			local cost = tonumber(Crests.RollCost) or 1
			if tokens < cost then
				ctx.Off("Crest token habis")
				return 1
			end
			local target = math.max(1, tonumber(cfg.crestMinRarity) or 4)
			local _, res = Hub.Ask("Crest", "roll", key)
			if not Hub.Ok(res) or type(res.res) ~= "table" then
				ctx.Status("Crest ditolak: " .. cut(Hub.Msg(res, "error"), 44))
				ctx.Fail(Hub.Msg(res, "error"))
				return 2
			end
			local r = res.res
			local def = type(Crests.Defs) == "table" and Crests.Defs[r.crest] or nil
			if type(def) ~= "table" then
				ctx.Status("Crest: hasil tidak dikenal")
				return 1
			end
			st.crestRolls = (st.crestRolls or 0) + 1
			local oldDef = r.old and type(Crests.Defs) == "table" and Crests.Defs[r.old] or nil
			local oldR = tonumber(oldDef and oldDef.r) or 0
			local rar = type(Crests.Rarities) == "table" and Crests.Rarities[def.r] or nil
			local rarName = (rar and rar.name) or ("R" .. tostring(def.r))
			if r.pending then
				Hub.Ask("Crest", (tonumber(def.r) or 0) >= target or (tonumber(def.r) or 0) > oldR and "replace" or "keep")
			end
			ctx.OK()
			if (tonumber(def.r) or 0) >= target then
				ctx.Off(string.format("TARGET HIT #%d | %s (%s)", st.crestRolls, tostring(def.name), rarName))
			else
				ctx.Status(string.format("#%d %s | %s (%s)", st.crestRolls, Hub.FighterName(d, key), tostring(def.name), rarName))
			end
			return 0.25
		end,
	})

	-- ============================================================== REFORGE
	local reforgeGearCtrl = nil

	local function gearOptions()
		local out = {}
		for _, g in ipairs(Hub.GearList(Hub.Data())) do
			table.insert(out, { label = g.label, value = g.value })
		end
		return out
	end

	local function refreshReforgeGear()
		if not reforgeGearCtrl then return end
		local opts = gearOptions()
		if #opts == 0 then return end
		reforgeGearCtrl:SetOptions(opts, true)
		local found = false
		for _, o in ipairs(opts) do
			if o.value == cfg.reforgeGearId then found = true break end
		end
		if not found then
			reforgeGearCtrl:Set(opts[1].value, false)
		end
	end

	Hub.Worker({
		flag = "reforgeOn", key = "reforge", idleWait = 2,
		step = function(ctx)
			local d = ctx.Data()
			local gId = cfg.reforgeGearId
			if type(gId) ~= "string" or type(d.gear) ~= "table" or d.gear[gId] == nil then
				local list = Hub.GearList(d)
				gId = list[1] and list[1].value or nil
				if not gId then
					ctx.Off("Belum ada gear")
					return 1
				end
				cfg.reforgeGearId = gId
			end
			local tier = cfg.reforgeTier or "S"
			local _, res = Hub.Ask("Gear", "autoreforge", { gId, tier })
			local ex = Hub.Ok(res) and type(res.extra) == "table" and res.extra or nil
			if not ex then
				ctx.Status("Reforge ditolak: " .. cut(Hub.Msg(res, "error"), 44))
				ctx.Fail(Hub.Msg(res, "error"))
				return 2
			end
			ctx.OK()
			-- server mengirim hit = tier yang kena (string, mis. "A") dan out = "ore" saat ore habis
			if ex.hit then
				ctx.Off("Target tier " .. tier .. "+ tercapai (" .. cut(tostring(ex.grade or ex.hit), 6) .. ")")
			elseif ex.out then
				ctx.Off("Ore habis")
			else
				ctx.Status(string.format("Reforge jalan | %s | target %s+", cut(tostring(ex.grade or "?"), 6), tier))
			end
			return 0.1
		end,
	})

	-- ============================================================== RAMEN
	local function mealName(id)
		local Ramen = M.Ramen
		local m = nil
		if type(Ramen) == "table" then
			if type(Ramen.MealById) == "table" then m = Ramen.MealById[id] end
			if not m then
				for _, x in ipairs(Ramen.Meals or {}) do
					if x.id == id then m = x break end
				end
			end
		end
		return (m and (m.name or m.id)) or tostring(id or "?")
	end

	local function mealOptions()
		local out = {}
		for _, m in ipairs((M.Ramen and M.Ramen.Meals) or {}) do
			table.insert(out, { label = string.format("%s (%s)", tostring(m.name or m.id), tostring(m.text or "")), value = m.id })
		end
		return out
	end

	Hub.Worker({
		flag = "ramenCookOn", key = "cook", idleWait = 2,
		step = function(ctx)
			local Ramen = M.Ramen
			if type(Ramen) ~= "table" then
				ctx.Off("Modul Ramen tidak ada")
				return 1
			end
			local d = ctx.Data()
			local id = cfg.ramenMealId or "taiyaki"
			local maxCook = tonumber(callMod(Ramen.MaxCook, d, id)) or 0
			local inBag = tonumber(callMod(Ramen.Food, d, id)) or 0
			if maxCook < 1 then
				ctx.Status(string.format("Bahan habis | di bag: %d | dimasak: %d", inBag, st.cooked or 0))
				return 3
			end
			local qty = math.min(maxCook, 50)
			local _, res = Hub.Ask("Ramen", "cook", id, qty)
			if Hub.Ok(res) then
				st.cooked = (st.cooked or 0) + qty
				ctx.OK()
				ctx.Status(string.format("Masak +%d %s | total %d", qty, mealName(id), st.cooked))
			else
				ctx.Status("Masak ditolak: " .. cut(Hub.Msg(res, "error"), 40))
				ctx.Fail(Hub.Msg(res, "error"))
				return 3
			end
			return 0.6
		end,
	})

	Hub.Worker({
		flag = "ramenEatOn", key = "eat", idleWait = 2,
		step = function(ctx)
			local Ramen = M.Ramen
			if type(Ramen) ~= "table" then
				ctx.Off("Modul Ramen tidak ada")
				return 1
			end
			local d = ctx.Data()
			local id = cfg.ramenMealId or "taiyaki"
			local curMeal, left = callMod(Ramen.Meal, d)
			local inBag = tonumber(callMod(Ramen.Food, d, id)) or 0
			left = tonumber(left) or 0
			if type(curMeal) ~= "table" or left <= 60 then
				if inBag < 1 then
					ctx.Status("Makanan habis di bag - nyalakan Auto Masak")
					return 5
				end
				local _, res = Hub.Ask("Ramen", "eat", id, true)
				if Hub.Ok(res) then
					local newLeft = callMod(Ramen.TimeText, res.left or Ramen.Duration or 3600) or "?"
					ctx.OK()
					ctx.Status(string.format("Dipakai: %s (%s)", mealName(id), tostring(newLeft)))
				else
					ctx.Status("Gagal makan: " .. cut(Hub.Msg(res, "error"), 40))
					ctx.Fail(Hub.Msg(res, "error"))
				end
				return 2
			end
			local timeTxt = callMod(Ramen.TimeText, left) or "?"
			ctx.Status(string.format("Aktif: %s (%s) | di bag: %d", mealName(curMeal.id or curMeal.k), tostring(timeTxt), inBag))
			return math.min(30, math.max(2, left - 60))
		end,
	})

	-- ============================================================== RAID
	local function bossName(key)
		local b = M.Raid and M.Raid.Bosses and M.Raid.Bosses[key]
		return (b and b.name) or tostring(key or "?")
	end

	local function diffName(idx)
		local df = M.Raid and M.Raid.Diffs and M.Raid.Diffs[idx]
		return (df and df.name) or ("Level " .. tostring(idx))
	end

	Hub.Worker({
		flag = "raidOn", key = "raid", idleWait = 2,
		step = function(ctx)
			local RaidUI, BossRushUI = M.RaidUI, M.BossRushUI
			if type(RaidUI) ~= "table" then
				ctx.Off("Modul RaidUI tidak ada")
				return 1
			end
			local inRush = callMod(BossRushUI and BossRushUI.InRush) == true
			if st.rushBusy or inRush then
				ctx.Status("Pause: sedang Boss Rush")
				return 4
			end
			local d = ctx.Data()
			local inRaid = callMod(RaidUI.InRaid) == true
			local party = callMod(RaidUI.Party)
			if d.raidAuto ~= true then
				Hub.Fire("Setting", "raidAuto", true)
			end
			local bossKey = cfg.raidBossKey or "rb_golem"
			local diff = math.max(1, math.floor(tonumber(cfg.raidDiffIdx) or 3))
			local bName, dName = bossName(bossKey), diffName(diff)
			if inRaid or (type(party) == "table" and party.state == "fight") then
				ctx.Status(string.format("Sedang raid: %s (%s)", bName, dName))
				return 4
			end
			if type(party) == "table" then
				if party.boss ~= bossKey or party.diff ~= diff then
					Hub.Ask("Raid", "leave")
					return 1.2
				end
				ctx.Status(string.format("Mulai lobby: %s (%s)", bName, dName))
				Hub.Ask("Raid", "start")
				return 2
			end
			local _, res = Hub.Ask("Raid", "create", diff, bossKey)
			if Hub.Ok(res) then
				Hub.Wait(0.25)
				Hub.Ask("Raid", "start")
				st.raidFails = 0
				ctx.OK()
				ctx.Status(string.format("Mulai raid: %s (%s)", bName, dName))
				return 2.5
			end
			st.raidFails = (st.raidFails or 0) + 1
			ctx.Status("Gagal buat raid: " .. cut(Hub.Msg(res, "gagal"), 40))
			return math.min(30, 2.5 * st.raidFails)
		end,
	})

	-- ============================================================== BOSS RUSH
	Hub.Worker({
		flag = "rushOn", key = "rush", idleWait = 2,
		step = function(ctx)
			local BossRush, BossRushUI, RaidUI = M.BossRush, M.BossRushUI, M.RaidUI
			if type(BossRush) ~= "table" or type(BossRushUI) ~= "table" then
				ctx.Off("Modul BossRush tidak ada")
				return 1
			end
			local d = ctx.Data()
			local inRush = callMod(BossRushUI.InRush) == true
			local rest = tonumber(callMod(BossRushUI.RestLeft))
			if rest == nil then
				rest = tonumber(callMod(BossRush.RestLeft, d.rushClearAt, ctx.Now())) or 0
			end
			local inRaid = callMod(RaidUI and RaidUI.InRaid) == true
			local party = callMod(RaidUI and RaidUI.Party)

			if inRush then
				-- di dalam rush: pilih "lanjut" / keluar otomatis lewat GUI game
				st.rushBusy = true
				ctx.Status("Sedang Boss Rush (auto lanjut)...")
				local pg = Hub.Player:FindFirstChild("PlayerGui")
				local rb = pg and pg:FindFirstChild("RollBrawl")
				local hud = rb and rb:FindFirstChild("HUD")
				local choice = hud and hud:FindFirstChild("RushChoice")
				if choice and choice:IsA("GuiObject") and choice.Visible then
					local _, resC = Hub.Ask("Rush", "continue")
					if Hub.Ok(resC) then choice.Visible = false end
				end
				local result = hud and hud:FindFirstChild("RushResult")
				if result and result:IsA("GuiObject") and result.Visible then
					local _, resL = Hub.Ask("Rush", "leave")
					if Hub.Ok(resL) then
						result.Visible = false
						st.rushBusy = false
					end
				end
				return 0.7
			end

			st.rushBusy = false
			if rest > 0 then
				ctx.Status("Cooldown: " .. Hub.FmtClock(rest) .. " (raid jalan dulu)")
				return math.min(10, rest + 0.2)
			end
			local members = (type(party) == "table" and type(party.members) == "table") and #party.members or 0
			if members > 1 then
				ctx.Status(string.format("Tahan Boss Rush: raid party (%d orang)", members))
				return 10
			end

			st.rushBusy = true
			if inRaid or type(party) == "table" then
				if d.raidAuto == true then
					Hub.Fire("Setting", "raidAuto", false)
				end
				Hub.Ask("Raid", "leave")
				ctx.Status("Keluar raid, masuk Boss Rush...")
				return 0.6
			end
			if type(d.opts) == "table" and d.opts.rushAuto == false then
				Hub.Fire("Setting", "opt", { "rushAuto", true })
			end
			local rushId = (type(BossRush.Rushes) == "table" and type(BossRush.Rushes[1]) == "table" and BossRush.Rushes[1].id) or "bijuu"
			local _, resR = Hub.Ask("Rush", "start", rushId)
			if Hub.Ok(resR) then
				st.rushFails = 0
				ctx.OK()
				ctx.Status("Boss Rush dimulai!")
				return 4
			end
			st.rushFails = (st.rushFails or 0) + 1
			ctx.Status("Tunggu Boss Rush: " .. cut(Hub.Msg(resR, "?"), 40))
			st.rushBusy = false
			return math.min(30, 5 * st.rushFails)
		end,
	})

	-- ============================================================== GEMS
	local gem = { t0 = os.clock(), gained = 0, last = nil }

	local function gemText()
		local el = math.max(1, os.clock() - gem.t0)
		local perHour = gem.gained / el * 3600
		return string.format("+%s gems dalam %s | ~%s/jam, ~%s/hari", Hub.FmtInt(gem.gained), Hub.FmtDur(el), Hub.FmtInt(perHour), Hub.FmtInt(perHour * 24))
	end

	local function gemReset()
		gem.t0 = os.clock()
		gem.gained = 0
		gem.last = tonumber(Hub.Data().gems)
		Hub.Status("gems", gemText())
	end

	Hub.Worker({
		flag = function() return true end, key = "gems", idleWait = 10,
		step = function(ctx)
			local cur = tonumber(ctx.Data().gems)
			if cur then
				if gem.last and cur > gem.last then
					gem.gained += cur - gem.last
				end
				gem.last = cur
			end
			ctx.Status(gemText())
			return 10
		end,
	})

	-- ============================================================== HOP SERVER
	local hop = { busy = false, pool = {}, tries = 0 }

	local function tryNextHop()
		if not Hub.IsAlive() then return end
		if #hop.pool > 0 and hop.tries < 3 then
			hop.tries += 1
			local pick = table.remove(hop.pool, math.random(1, #hop.pool))
			Hub.Status("hop", string.format("Teleport (#%d)...", hop.tries))
			local okT, errT = pcall(function()
				TeleportService:TeleportToPlaceInstance(game.PlaceId, pick, Hub.Player)
			end)
			Hub.RestoreId()
			if not okT then
				Hub.Status("hop", "Gagal TP: " .. cut(errT, 50))
				hop.busy = false
			end
		elseif hop.tries < 4 then
			hop.tries = 4
			Hub.Status("hop", "Fallback teleport...")
			local okT, errT = pcall(function()
				TeleportService:Teleport(game.PlaceId, Hub.Player)
			end)
			Hub.RestoreId()
			if not okT then
				Hub.Status("hop", "Gagal TP: " .. cut(errT, 50))
				hop.busy = false
			end
		else
			Hub.Status("hop", "Gagal hop (server penuh). Coba lagi.")
			hop.busy = false
		end
	end

	Hub.Conn(TeleportService.TeleportInitFailed, function()
		if not hop.busy then return end
		Hub.RestoreId()
		Hub.Status("hop", "TP ditolak, coba server lain...")
		Hub.Spawn(function()
			Hub.Wait(0.6)
			if hop.busy then tryNextHop() end
		end)
	end)

	local function startHop()
		if hop.busy then return end
		hop.busy = true
		hop.tries = 0
		table.clear(hop.pool)
		Hub.Status("hop", "Mencari server lain...")
		Hub.Spawn(function()
			local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100", game.PlaceId)
			local okH, raw = pcall(function() return game:HttpGet(url) end)
			Hub.RestoreId()
			if okH and type(raw) == "string" then
				local okJ, data = pcall(function() return HttpService:JSONDecode(raw) end)
				if okJ and type(data) == "table" and type(data.data) == "table" then
					for _, s in ipairs(data.data) do
						local pl = tonumber(s.playing) or 0
						local mx = tonumber(s.maxPlayers) or 0
						if type(s) == "table" and s.id and s.id ~= game.JobId and s.ping ~= nil and pl >= 2 and pl < (mx - 1) then
							table.insert(hop.pool, s.id)
						end
					end
				end
			end
			tryNextHop()
		end)
	end

	-- ============================================================== ANTI-AFK
	-- cegah game auto-relog karena idle + cegah kick idle Roblox (sama seperti v1)
	local afkOrig = nil
	if type(M.Defs) == "table" and type(M.Defs.AfkDue) == "function" then
		afkOrig = M.Defs.AfkDue
		M.Defs.AfkDue = function() return false end
	end
	Hub.OnCleanup(function()
		if afkOrig and type(M.Defs) == "table" then
			M.Defs.AfkDue = afkOrig
		end
	end)
	do
		local okVU, vu = pcall(function() return game:GetService("VirtualUser") end)
		if okVU and vu then
			Hub.Conn(Hub.Player.Idled, function()
				local idleOK, idleError = pcall(function()
					vu:CaptureController()
					vu:ClickButton2(Vector2.new())
                    Hub.Status("afk", "Idle handler aktif")
				end)
				Hub.RestoreId()
                if not idleOK then Hub.Status("afk", "Idle input tidak didukung executor ini") end
			end)
		end
	end

	-- ============================================================== HALAMAN
	local function save(key, v)
		cfg[key] = v
		Hub.SaveCfg()
	end

	Hub.RegisterPage({
		id = "summon", name = "Summon", order = 10,
		build = function(page)
			page:Section("Auto Roll Fighter")
			local rollTg = Hub.BindFlag(page, "rollOn", { title = "Auto Roll (No Animation)", desc = "Berhenti sendiri kalau gems tinggal di bawah batas." })
			page:Choice({
				title = "Banner",
				value = cfg.rollBanner,
				options = bannerOptions(),
				onChange = function(v) save("rollBanner", v) end,
			})
			page:Choice({
				title = "Jumlah per Roll",
				value = tonumber(cfg.rollCount) or 50,
				options = { { label = "x50", value = 50 }, { label = "x10", value = 10 }, { label = "x1", value = 1 } },
				onChange = function(v) save("rollCount", tonumber(v) or 50) end,
			})
			page:Choice({
				title = "Luck Tier",
				value = cfg.rollTier or "normal",
				options = tierOptions(),
				onChange = function(v) save("rollTier", v) end,
			})
			page:Number({
				title = "Stop di Min Gems", desc = "0 = tidak berhenti",
				value = tonumber(cfg.rollStopGems) or 0, min = 0,
				onChange = function(n) save("rollStopGems", n) end,
			})
			Hub.BindStatus("roll", rollTg)
			-- kotak log pull langka (gaya lama: font kode)
			Hub.BindStatus("rollLog", page:Status({ mono = true }))

			page:Section("Free Pull")
			local freeTg = Hub.BindFlag(page, "freePullOn", { title = "Free Pull Otomatis", desc = "Free 10x pull dipakai begitu siap (tiap 24 jam)." })
			Hub.BindStatus("free", freeTg)

			page:Section("Auto Hatch Pet & Beast")
			local hatchTg = Hub.BindFlag(page, "hatchOn", { title = "Auto Hatch (No Animation)", desc = "Tetap nyala dan menunggu walau egg habis atau bag penuh." })
			page:Choice({
				title = "Jenis Egg", value = cfg.hatchKind or "egg",
				options = { { label = "Pet Egg", value = "egg" }, { label = "Beast Egg", value = "beast" } },
				onChange = function(v) save("hatchKind", v) end,
			})
			Hub.BindStatus("hatch", hatchTg)

			page:Section("Battle Visual")
			local d = Hub.Data()
			page:Toggle({
				title = "No Skill Cut-In", desc = "Hilangkan pop-up jurus saat battle.",
				value = type(d.opts) == "table" and d.opts.cutin == false,
				onChange = function(v)
					Hub.Fire("Setting", "opt", { "cutin", not v })
				end,
			})
		end,
	})

	local function rarityOptions()
		local out = {}
		local Rar = (M.Crests and M.Crests.Rarities) or {}
		for _, r in ipairs({ 2, 3, 4, 5 }) do
			local nm = (Rar[r] and Rar[r].name) or ("R" .. r)
			table.insert(out, { label = nm .. (r < 5 and "+" or ""), value = r })
		end
		return out
	end

	Hub.RegisterPage({
		id = "crest", name = "Crest & Gear", order = 30,
		build = function(page)
			page:Section("Auto Roll Crest (Bypass Pass & Animasi)")
			local crestTg = Hub.BindFlag(page, "crestOn", { title = "Auto Roll Crest", desc = "Keep/replace pending otomatis. Berhenti saat target rarity kena." })
			crestUnitCtrl = page:Choice({
				title = "Target Unit", value = cfg.crestUnitKey,
				options = {}, onChange = function(v) save("crestUnitKey", v) end,
			})
			page:Choice({
				title = "Target Rarity", value = tonumber(cfg.crestMinRarity) or 4,
				options = rarityOptions(), onChange = function(v) save("crestMinRarity", tonumber(v) or 4) end,
			})
			Hub.BindStatus("crest", crestTg)

			page:Section("Blacksmith Fast Auto-Reforge")
			local forgeTg = Hub.BindFlag(page, "reforgeOn", { title = "Fast Auto-Reforge", desc = "Tanpa jeda 0,25 dtk. Berhenti saat tier tercapai atau ore habis." })
			reforgeGearCtrl = page:Choice({
				title = "Target Gear", value = cfg.reforgeGearId,
				options = {}, onChange = function(v) save("reforgeGearId", v) end,
			})
			page:Choice({
				title = "Target Tier", value = cfg.reforgeTier or "S",
				options = {
					{ label = "A+", value = "A" }, { label = "S+", value = "S" }, { label = "SS+", value = "SS" },
					{ label = "SSS+", value = "SSS" }, { label = "X", value = "X" },
				},
				onChange = function(v) save("reforgeTier", v) end,
			})
			Hub.BindStatus("reforge", forgeTg)
			refreshCrestUnits()
			refreshReforgeGear()
		end,
	})

	Hub.RegisterPage({
		id = "ramen", name = "Ramen", order = 60,
		build = function(page)
			page:Section("Auto Masak & Makan Otomatis")
			page:Choice({
				title = "Pilih Makanan", value = cfg.ramenMealId or "taiyaki",
				options = mealOptions(), onChange = function(v) save("ramenMealId", v) end,
			})
			local cookTg = Hub.BindFlag(page, "ramenCookOn", { title = "Auto Masak Makanan", desc = "Masak sebanyak mungkin tiap bahan cukup." })
			Hub.BindStatus("cook", cookTg)
			local eatTg = Hub.BindFlag(page, "ramenEatOn", { title = "Auto Pakai / Makan", desc = "Pakai lagi kalau efek tinggal <= 60 detik." })
			Hub.BindStatus("eat", eatTg)
		end,
	})

	Hub.RegisterPage({
		id = "battle", name = "Raid", order = 70,
		build = function(page)
			page:Section("Auto Boss Raid")
			local raidTg = Hub.BindFlag(page, "raidOn", { title = "Auto Boss Raid", desc = "Buat + mulai raid otomatis. Otomatis pause saat Boss Rush jalan." })
			local bosses, seen = {}, {}
			local function addBoss(key)
				if seen[key] then return end
				seen[key] = true
				local b = M.Raid and M.Raid.Bosses and M.Raid.Bosses[key]
				table.insert(bosses, { label = tostring((b and b.name) or key), value = key })
			end
			for _, key in ipairs((M.Raid and M.Raid.List) or {}) do addBoss(key) end
			for key in pairs((M.Raid and M.Raid.Bosses) or {}) do addBoss(key) end
			page:Choice({ title = "Boss Raid", value = cfg.raidBossKey, options = bosses, onChange = function(v) save("raidBossKey", v) end })
			local diffs = {}
			for i, df in ipairs((M.Raid and M.Raid.Diffs) or {}) do
				table.insert(diffs, { label = string.format("%d. %s", i, tostring((df and df.name) or ("Level " .. i))), value = i })
			end
			page:Choice({ title = "Difficulty", value = tonumber(cfg.raidDiffIdx) or 3, options = diffs, onChange = function(v) save("raidDiffIdx", tonumber(v) or 3) end })
			Hub.BindStatus("raid", raidTg)
			local rushTg = Hub.BindFlag(page, "rushOn", { title = "Auto Boss Rush", desc = "Mulai rush + lanjut otomatis begitu cooldown habis." })
			Hub.BindStatus("rush", rushTg)

			page:Section("Perkiraan Gems (DM) Tracker")
			Hub.BindStatus("gems", page:Status({ color = T.green }))
			page:Button({ full = true, text = "Reset Counter Gems", onClick = gemReset })

			page:Section("Hop Server")
			page:Button({ full = true, text = "Hop Server", color = T.accent, confirm = "YAKIN?", onClick = startHop })
			Hub.BindStatus("hop", page:Status())
		end,
	})

	Hub.OnPageOpen(function(id)
		if id == "crest" then
			refreshCrestUnits()
			refreshReforgeGear()
		end
	end)
end

-- ============================================================================
-- 31_quest: claim lengkap, tavern otomatis, dupe bintang
-- Tiga worker (claim / tav / dupe) berbasis task.wait, tanpa loop per-frame.
-- Semua panggilan modul game dibungkus pcall + Hub.RestoreId(); remote hanya
-- lewat Hub.Ask. Worker hanya MEMBACA flag cfg (tidak pernah menyalakan flag).
-- ============================================================================
do
	type Unit = { key: string, stars: number, cls: any? }
	type Search = {
		pool: { Unit }, fitList: { Unit }, fit: { { [string]: boolean? } }, nreq: number,
		needOf: { number }, keys: { string }, inParty: { [string]: boolean }, usedClass: { [any]: number },
		nodes: number, cap: number, found: { string }?, alt: { string }?, distinct: boolean, size: number,
		added: { any }?,
	}

	local STATUS_CLAIM, STATUS_TAV, STATUS_DUPE = "claim", "tav", "dupe"

	Hub.DefCfg("claimOn", false)
	Hub.DefCfg("tavOn", false)
	Hub.DefCfg("tavAllowTeam", false)
	Hub.DefCfg("tavLongest", true)
	Hub.DefCfg("dupeAutoOn", false)
	Hub.DefCfg("dupeTeamOnly", true)

	-- ------------------------------------------------------------------ util
	-- panggil fungsi modul game (gaya titik: fn(...)) dengan aman; nil kalau error
	local function safe(fn: any, ...: any): any
		if type(fn) ~= "function" then return nil end
		local ok, a = pcall(fn, ...)
		Hub.RestoreId()
		if ok then return a end
		return nil
	end

	local function num(v: any, fallback: number): number
		local n = tonumber(v)
		if n then return n end
		return fallback
	end

	local function clip(text: any, max: number): string
		local s = tostring(text or "")
		if #s <= max then return s end
		return string.sub(s, 1, max - 3) .. "..."
	end

	-- Hub.Ask + catat hasilnya ke worker. return okPcall, res, accepted (res.ok == true)
	local function ask(ctx: any, remote: string, ...: any): (boolean, any, boolean)
		local ok, res = Hub.Ask(remote, ...)
		if ok then
			ctx.OK()
		else
			ctx.Fail(res)
			ctx.Status("Error " .. remote .. ": " .. clip(tostring(res), 40))
		end
		return ok, res, ok and Hub.Ok(res) == true
	end

	-- semua key yang dipakai tim aktif / tim tersimpan
	local function teamKeySet(d: any): { [string]: boolean }
		local set: { [string]: boolean } = {}
		local teams = type(d.teams) == "table" and d.teams or {}
		for _, team in ipairs(teams) do
			if type(team) == "table" then
				for _, k in ipairs(team) do
					if type(k) == "string" then set[k] = true end
				end
			end
		end
		if type(d.team) == "table" then
			for _, k in ipairs(d.team) do
				if type(k) == "string" then set[k] = true end
			end
		end
		return set
	end

	local function pageVisible(id: string): boolean
		local w = Hub.win
		if type(w) ~= "table" then return false end
		local cur = w.current
		return cur ~= nil and cur.id == id and type(w.IsOpen) == "function" and w.IsOpen() == true
	end

	-- ================================================================ CLAIM
	local claim: { total: number, offlineAt: number? } = { total = 0 }

	-- jumlah hadiah dari respons "all" (0 kalau tidak ada info hadiah)
	local function countOf(res: any): number
		if type(res) == "table" and type(res.reward) == "table" then
			local n = tonumber(res.reward.count)
			if n then return math.max(0, math.floor(n)) end
			return 1
		end
		return 0
	end

	local function missionsDone(d: any, missions: { any }): boolean
		local quest = type(d) == "table" and d.quest or nil
		local done = type(quest) == "table" and quest.done or nil
		if type(done) ~= "table" or #missions == 0 then return false end
		for _, m in ipairs(missions) do
			if type(m) == "table" and not done[m.id] then return false end
		end
		return true
	end

	local function christmasClaim(ctx: any)
        local sharedFolder = game:GetService("ReplicatedStorage"):FindFirstChild("Shared")
        local instance = sharedFolder and sharedFolder:FindFirstChild("Pixelmas")
        if not instance then return end
        local ok, P = pcall(require, instance)
        Hub.RestoreId()
        if not ok or type(P) ~= "table" then return end
        local now = ctx.Now()
        if not P.Active(now) then Hub.Status("christmas", "Christmas tidak aktif / dijeda") return end
        local d = ctx.Data()
        if type(d) ~= "table" then return end
        local day = math.floor(now / P.SecondsPerDay)
        local rows = P.Rows(d.quest, d.pixelmas, day)
        local remote = Hub.Remote("PixelmasClaim")
        if not remote then Hub.Status("christmas", "PixelmasClaim belum tersedia") return end
        local got = 0
        for i, row in ipairs(rows) do
            if i == P.SlotCount then local latest = ctx.Data() row = P.Rows(latest.quest,latest.pixelmas,day)[i] end
            if not Hub.cfg.claimOn or not Hub.IsAlive() then return end
            if not row.claimed and row.progress >= row.goal then
                local success, accepted, reason = pcall(function() return remote:InvokeServer(day,i) end)
                Hub.RestoreId()
                if not success or accepted ~= true then
                    Hub.Status("christmas", "Christmas tertahan - " .. tostring(reason or accepted))
                    return
                end
                got += 1
                Hub.Wait(2)
            end
        end
        Hub.Status("christmas", got > 0 and ("Christmas +" .. got .. " hadiah") or "Christmas menunggu misi selesai")
    end
    local function claimStep(ctx: any): number
        christmasClaim(ctx)
		local d = ctx.Data()
		local Meta = Hub.M.Meta
		local missions = type(Meta) == "table" and Meta.Missions or nil
		local parts: { string } = {}
		local got = 0

		-- hadiah offline: sekali di siklus pertama, lalu paling banter tiap 10 menit
		local clockNow = os.clock()
		if claim.offlineAt == nil or clockNow - claim.offlineAt >= 600 then
			claim.offlineAt = clockNow
			local _, _, okO = ask(ctx, "Claim", "offline")
			if okO then
				got += 1
				parts[#parts + 1] = "offline"
			end
		end

		-- modul Meta / data tidak ada: seperti skrip lama, "all" tiap 30 detik
		if type(missions) ~= "table" or type(d) ~= "table" or type(d.quest) ~= "table" then
			local _, resA, okA = ask(ctx, "Claim", "all")
			if okA then
				local n = countOf(resA)
				if n > 0 then
					got += n
					parts[#parts + 1] = "+" .. n
				end
			end
			if type(d) == "table" and type(d.daily) == "table" and d.daily.claimed == false then
				local _, _, okD = ask(ctx, "Claim", "daily")
				if okD then
					got += 1
					parts[#parts + 1] = "daily"
				end
			end
			claim.total += got
			if got > 0 then
				ctx.Status(string.format("Claim: %s | total %d", table.concat(parts, " + "), claim.total))
			else
				ctx.Status(string.format("Standby | total %d", claim.total))
			end
			return 30
		end

		-- kesiapan dihitung dari data lokal, tanpa remote
		local quest = d.quest
		local prog, done = quest.prog, quest.done
		local readyM: { any }, readyA: { any } = {}, {}
		for _, m in ipairs(missions) do
			if type(m) == "table" and not (type(done) == "table" and done[m.id]) then
				local p = num(type(prog) == "table" and prog[m.stat] or nil, 0)
				if p >= num(m.goal, math.huge) then
					readyM[#readyM + 1] = m.id
				end
			end
		end
		local ach = Meta.Achievements
		if type(ach) == "table" and type(Meta.MilestoneProgress) == "function" then
			for _, a in ipairs(ach) do
				if type(a) == "table" and not (type(d.ms) == "table" and d.ms[a.id]) then
					local p = num(safe(Meta.MilestoneProgress, d, a), -1)
					if p >= num(a.goal, math.huge) then
						readyA[#readyA + 1] = a.id
					end
				end
			end
		end
		local needDaily = type(d.daily) == "table" and d.daily.claimed == false
		local needBonus = quest.bonus ~= true and missionsDone(d, missions)

		if #readyM == 0 and #readyA == 0 and not needDaily and not needBonus then
			claim.total += got
			if got > 0 then
				ctx.Status(string.format("Claim: %s | total %d", table.concat(parts, " + "), claim.total))
			else
				ctx.Status(string.format("Standby | total %d", claim.total))
			end
			return 30
		end

		-- 1) klaim semua
		local lastMsg = "belum diproses server"
		local _, resA, okA = ask(ctx, "Claim", "all")
		local allWorked = false
		if okA then
			local n = countOf(resA)
			if n > 0 then
				allWorked = true
				got += n
				parts[#parts + 1] = n .. " hadiah"
			end
		else
			lastMsg = Hub.Msg(resA, lastMsg)
		end

		-- 2) "all" gagal / kosong padahal ada yang siap: klaim satu per satu
		if not allWorked and (#readyM > 0 or #readyA > 0) then
			local budget, gotM, gotA, first = 10, 0, 0, true
			local function tryOne(action: string, id: any): boolean
				budget -= 1
				if first then
					first = false
				else
					Hub.Wait(0.25)
				end
				local _, _, accepted = ask(ctx, "Claim", action, id)
				return accepted
			end
			for _, id in ipairs(readyM) do
				if budget <= 0 then break end
				if tryOne("mission", id) then gotM += 1 end
			end
			for _, id in ipairs(readyA) do
				if budget <= 0 then break end
				if tryOne("milestone", id) then gotA += 1 end
			end
			got += gotM + gotA
			if gotM > 0 then parts[#parts + 1] = gotM .. " misi" end
			if gotA > 0 then parts[#parts + 1] = gotA .. " ach" end
		end

		-- 3) daily, lalu bonus (cek ulang data: misi barusan bisa saja lengkap sekarang)
		if needDaily then
			local _, _, okD = ask(ctx, "Claim", "daily")
			if okD then
				got += 1
				parts[#parts + 1] = "daily"
			end
		end
		local d2 = ctx.Data()
		if type(d2) == "table" and type(d2.quest) == "table" and d2.quest.bonus ~= true
			and (needBonus or missionsDone(d2, missions)) then
			local _, _, okB = ask(ctx, "Claim", "bonus")
			if okB then
				got += 1
				parts[#parts + 1] = "bonus"
			end
		end

		claim.total += got
		if got > 0 then
			ctx.Status(string.format("Claim: %s | total %d", table.concat(parts, " + "), claim.total))
			return 2
		end
		ctx.Status(string.format("Claim tertahan: %s | total %d", clip(lastMsg, 34), claim.total))
		return 20
	end

	Hub.Worker({ flag = "claimOn", key = STATUS_CLAIM, idleWait = 5, step = claimStep })

	-- ================================================================ TAVERN
	local tavList: any = nil

	local tav: {
		boardKey: string,
		byIdx: { [number]: any }?,
		fit: { [string]: { [string]: boolean? } },
		info: { [string]: { el: any, cls: any, secret: boolean } },
		skip: { [any]: number },
		refuse: { [any]: number },
		noCollect: { [any]: number },
		lastRefresh: number,
	} = {
		boardKey = "",
		fit = {},
		info = {},
		skip = {},
		refuse = {},
		noCollect = {},
		lastRefresh = 0,
	}

	-- sisa detik sebuah run (entry Tavern.Runs); nil kalau tidak terbaca
	local function runLeft(e: any, now: number): number?
		if type(e) ~= "table" then return nil end
		local left = tonumber(e.left)
		if left == nil and type(e.run) == "table" then
			left = (tonumber(e.run.at) or 0) + (tonumber(e.run.h) or 0) * 3600 - now
		end
		return left
	end

	-- peta misi yang sedang jalan: sentMap[tostring(idx)] ~= nil
	local function sentMapOf(d: any, T: any, now: number): { [string]: any }?
		if type(T.Today) ~= "function" then return nil end
		local ok, packed = pcall(function() return table.pack(T.Today(d, now)) end)
		Hub.RestoreId()
		if not ok or type(packed) ~= "table" then return nil end
		for i = 1, packed.n do
			if type(packed[i]) == "table" then return packed[i] end
		end
		return nil
	end

	local BONUS_KINDS = { sameEl = true, level = true, grade5 = true, awake = true, classes = true }

	-- jenis bonus misi (string jenis, teksnya, atau indeks di Tavern.BonusText); nil kalau tak dikenal
	local function bonusKind(T: any, m: any): string?
		local b = m.bonus
		if type(b) == "string" and BONUS_KINDS[b] then return b end
		local BT = T.BonusText
		if type(BT) ~= "table" then return nil end
		local text: any = nil
		if type(b) == "string" then
			text = b
		elseif type(b) == "number" then
			local v = BT[b]
			if type(v) == "table" then
				for _, f in ipairs({ "k", "kind", "id", "bonus" }) do
					if type(v[f]) == "string" and BONUS_KINDS[v[f]] then return v[f] end
				end
			elseif type(v) == "string" then
				text = v
			end
		end
		if type(text) == "string" then
			for kind, bt in pairs(BT) do
				if BONUS_KINDS[kind] and bt == text then return kind end
			end
		end
		return nil
	end

	local function bonusText(T: any, m: any): string?
		local BT = T.BonusText
		local kind = bonusKind(T, m)
		if type(BT) == "table" and kind ~= nil and type(BT[kind]) == "string" then
			return BT[kind]
		end
		if type(m.bonus) == "string" then return m.bonus end
		return nil
	end

	-- sifat statis seorang unit (di-cache): elemen, class, rahasia
	local function unitInfo(key: string): { el: any, cls: any, secret: boolean }
		local inf = tav.info[key]
		if inf then return inf end
		local E, Defs = Hub.M.Elements, Hub.M.Defs
		local el: any = nil
		local cls: any = nil
		local secret = false
		if type(E) == "table" then el = safe(E.Of, key) end
		if type(Defs) == "table" then
			local ch = type(Defs.Chars) == "table" and Defs.Chars[key] or nil
			if type(ch) == "table" then cls = ch.class end
			secret = safe(Defs.IsSecret, key) == true
		end
		inf = { el = el, cls = cls, secret = secret }
		tav.info[key] = inf
		return inf
	end

	-- papan misi menurut idx; cache per hari + jumlah reroll (murni hitungan lokal)
	local function tavBoard(d: any, T: any, day: number): { [number]: any }?
		local re = num(d.tav.re, 0)
		local bkey = tostring(day) .. "-" .. tostring(re)
		if tav.boardKey ~= bkey then
			tav.boardKey = bkey
			tav.byIdx = nil
			table.clear(tav.skip)
			table.clear(tav.refuse)
			table.clear(tav.noCollect)
		end
		if tav.byIdx then return tav.byIdx end
		local board = safe(T.Board, Hub.Player.UserId, day, re)
		if type(board) ~= "table" then return nil end
		local byIdx: { [number]: any } = {}
		for _, m in ipairs(board) do
			if type(m) == "table" then
				local idx = tonumber(m.idx)
				if idx then byIdx[idx] = m end
			end
		end
		tav.byIdx = byIdx
		return byIdx
	end

	-- kandidat hero: semua yang dimiliki, bukan anggota tim (kecuali diizinkan),
	-- tidak sedang bertualang, belum dipakai siklus ini. Urut bintang naik.
	local function tavPool(d: any, T: any, now: number, used: { [string]: boolean }, allowTeam: boolean): { Unit }
		local pool: { Unit } = {}
		local owned = d.owned
		if type(owned) ~= "table" then return pool end
		local teamKeys = nil
		if not allowTeam then teamKeys = teamKeySet(d) end
		for key, stars in pairs(owned) do
			if type(key) == "string" and not used[key] and not (teamKeys and teamKeys[key])
				and safe(T.IsAway, d, key, now) ~= true then
				pool[#pool + 1] = { key = key, stars = num(stars, 0) }
			end
		end
		table.sort(pool, function(a, b)
			if a.stars ~= b.stars then return a.stars < b.stars end
			return a.key < b.key
		end)
		return pool
	end

	-- -------------------------------------------------------------- cari partai
	-- Cari m.size unit dari pool (urut bintang naik) yang memenuhi semua req misi
	-- (Tavern.Fits). Unit yang cocok req dipilih dulu (bintang terendah), slot sisa
	-- diisi unit bintang terendah. wantBonus: partai harus lulus bonus menurut
	-- Tavern.Met. pre = unit wajib masuk (bonus grade5).
	-- return party (array key) atau nil, dan partai cadangan (req oke, tanpa bonus).
	local function findParty(
		d: any, T: any, m: any, pool: { Unit }, wantBonus: boolean, pre: Unit?, cap: number
	): ({ string }?, { string }?)
		local size = num(m.size, 0)
		if size < 1 or size > 4 or #pool < size or type(T.Fits) ~= "function" then
			return nil, nil
		end
		if wantBonus and type(T.Met) ~= "function" then
			return nil, nil -- bonus hanya bisa dipastikan lewat Met
		end
		local distinct = bonusKind(T, m) == "classes"
		local rqs: { any } = {}
		local fit: { { [string]: boolean? } } = {}
		local need0: { number } = {}
		for _, req in ipairs(type(m.reqs) == "table" and m.reqs or {}) do
			local n = type(req) == "table" and math.floor(num(req.n, 1)) or 0
			if n > 0 then
				local rk = tostring(req.kind) .. "|" .. tostring(req.v)
				local fc = tav.fit[rk]
				if not fc then
					fc = {}
					tav.fit[rk] = fc
				end
				rqs[#rqs + 1] = req
				fit[#fit + 1] = fc
				need0[#need0 + 1] = n
			end
		end
		local nreq = #rqs

		-- isi cache Fits untuk pool ini; unit yang cocok req mana pun masuk fitList
		local fitList: { Unit } = {}
		for i = 1, #pool do
			local u = pool[i]
			local any = false
			for r = 1, nreq do
				local fc = fit[r]
				if fc[u.key] == nil then
					fc[u.key] = safe(T.Fits, rqs[r], u.key) == true
				end
				if fc[u.key] then any = true end
			end
			if any then fitList[#fitList + 1] = u end
			if distinct then u.cls = unitInfo(u.key).cls end
		end

		local P: Search = {
			pool = pool, fitList = fitList, fit = fit, nreq = nreq,
			needOf = table.clone(need0), keys = {}, inParty = {}, usedClass = {},
			nodes = 0, cap = cap, found = nil, alt = nil, distinct = distinct, size = size,
			added = nil,
		}
		if pre then
			P.keys[1] = pre.key
			P.inParty[pre.key] = true
			pre.cls = distinct and unitInfo(pre.key).cls or nil
			if pre.cls ~= nil then P.usedClass[pre.cls] = 1 end
			for r = 1, nreq do
				local fc = fit[r]
				if fc[pre.key] == nil then
					fc[pre.key] = safe(T.Fits, rqs[r], pre.key) == true
				end
				if fc[pre.key] and P.needOf[r] > 0 then
					P.needOf[r] -= 1
				end
			end
		end

		-- isi slot sisa dengan unit bintang terendah (on=false: urungkan)
		local function fillers(P: Search, on: boolean): boolean
			local keys = P.keys
			if not on then
				local added = P.added
				if added then
					for i = #added, 1, -1 do
						local n = #keys
						P.inParty[keys[n]] = nil
						keys[n] = nil
						local ck = added[i]
						if ck ~= nil then P.usedClass[ck] -= 1 end
					end
				end
				P.added = nil
				return true
			end
			local need = P.size - #keys
			if need == 0 then return true end
			local added: { any } = {}
			for i = 1, #P.pool do
				local u = P.pool[i]
				local key = u.key
				if not P.inParty[key] then
					local ck = P.distinct and u.cls or nil
					if not (ck ~= nil and P.usedClass[ck]) then
						keys[#keys + 1] = key
						P.inParty[key] = true
						added[#added + 1] = ck
						if ck ~= nil then P.usedClass[ck] = (P.usedClass[ck] or 0) + 1 end
						need -= 1
						if need == 0 then break end
					end
				end
			end
			P.added = added
			return need == 0
		end

		-- pilih unit yang cocok req sampai semua req terpenuhi, lalu isi slot sisa
		local function expand(P: Search, pos: number, emit: ({ string }) -> boolean): boolean
			if P.nodes >= P.cap then
				return true -- batas langkah habis: berhenti (belum ketemu)
			end
			P.nodes += 1
			local maxNeed = 0
			for r = 1, P.nreq do
				if P.needOf[r] > maxNeed then maxNeed = P.needOf[r] end
			end
			if maxNeed == 0 then
				if not fillers(P, true) then return false end
				local stop = emit(P.keys)
				fillers(P, false)
				return stop
			end
			if #P.keys + maxNeed > P.size then return false end
			if pos == 1 then
				-- cek cepat: unit yang cocok tiap req harus cukup banyak
				for r = 1, P.nreq do
					local needR, fc, have = P.needOf[r], P.fit[r], 0
					if needR > 0 then
						for i = 1, #P.fitList do
							local key = P.fitList[i].key
							if fc[key] and not P.inParty[key] then have += 1 end
						end
						if have < needR then return false end
					end
				end
			end
			for i = pos, #P.fitList do
				local u = P.fitList[i]
				local key = u.key
				local useful = false
				for r = 1, P.nreq do
					if P.needOf[r] > 0 and P.fit[r][key] then
						useful = true
						break
					end
				end
				local ck = P.distinct and u.cls or nil
				if useful and not (ck ~= nil and P.usedClass[ck]) then
					local touched: { number } = {}
					for r = 1, P.nreq do
						if P.needOf[r] > 0 and P.fit[r][key] then
							P.needOf[r] -= 1
							touched[#touched + 1] = r
						end
					end
					P.keys[#P.keys + 1] = key
					P.inParty[key] = true
					if ck ~= nil then P.usedClass[ck] = (P.usedClass[ck] or 0) + 1 end
					local stop = expand(P, i + 1, emit)
					P.keys[#P.keys] = nil
					P.inParty[key] = nil
					if ck ~= nil then P.usedClass[ck] -= 1 end
					for _, r in ipairs(touched) do P.needOf[r] += 1 end
					if stop then return true end
				end
			end
			return false
		end

		local function emit(keys: { string }): boolean
			local met = safe(T.Met, d, m, keys)
			if type(met) ~= "table" then
				return not wantBonus -- Met tidak ada: hanya terima di tahap tanpa bonus
			end
			if met.all ~= true then return false end
			if wantBonus and met.bonus ~= true then
				if not P.alt then P.alt = table.clone(keys) end
				return false
			end
			P.found = table.clone(keys)
			return true
		end
		expand(P, 1, emit)
		return P.found, P.alt
	end

	-- partai terbaik untuk satu misi: semua req + bonus kalau bisa, kalau tidak req saja
	local function pickParty(d: any, T: any, m: any, pool: { Unit }): ({ string }?)
		local size = num(m.size, 0)
		if size < 1 or size > 4 or #pool < size then return nil end
		local kind = bonusKind(T, m)
		local party: { string }? = nil
		local alt: { string }? = nil
		local Defs, lvlAt = Hub.M.Defs, num(T.BonusLevel, 40)

		if kind == "sameEl" then
			-- coba tiap kelompok elemen
			local groups: { { Unit } } = {}
			local byEl: { [string]: { Unit } } = {}
			for i = 1, #pool do
				local u = pool[i]
				local ek = tostring(unitInfo(u.key).el)
				local g = byEl[ek]
				if not g then
					g = {}
					byEl[ek] = g
					groups[#groups + 1] = g
				end
				g[#g + 1] = u
			end
			local cap = math.max(100, math.floor(600 / #groups))
			for _, g in ipairs(groups) do
				if #g >= size then
					party, alt = findParty(d, T, m, g, true, nil, cap)
					if party then return party end
				end
			end
		elseif kind == "awake" or kind == "level" then
			-- hanya unit yang sudah awake / level >= BonusLevel
			local sub: { Unit } = {}
			for i = 1, #pool do
				local u = pool[i]
				local okU = false
				if kind == "awake" then
					okU = (type(d.evo) == "table" and d.evo[u.key] == true) or unitInfo(u.key).secret
				elseif type(Defs) == "table" then
					okU = num(safe(Defs.LevelOf, d, u.key), 0) >= lvlAt
				end
				if okU then sub[#sub + 1] = u end
			end
			if #sub >= size then
				party, alt = findParty(d, T, m, sub, true, nil, 600)
			end
		elseif kind == "classes" then
			party, alt = findParty(d, T, m, pool, true, nil, 600)
		elseif kind == "grade5" then
			-- wajib ada satu unit bintang maksimal
			local maxS = num(type(Defs) == "table" and Defs.MaxStars or nil, 5)
			local tries = 0
			for i = 1, #pool do
				if pool[i].stars >= maxS then
					tries += 1
					if tries > 6 then break end
					local sub: { Unit } = {}
					for j = 1, #pool do
						if j ~= i then sub[#sub + 1] = pool[j] end
					end
					local p2, a2 = findParty(d, T, m, sub, true, pool[i], 100)
					if p2 then return p2 end
					if not alt then alt = a2 end
				end
			end
		else
			party, alt = findParty(d, T, m, pool, true, nil, 600)
		end

		if party then return party end
		if alt then return alt end
		return (findParty(d, T, m, pool, false, nil, 600))
	end

	-- urutan kirim misi terbuka: terlama dulu (tavLongest) atau terpendek dulu
	local function sortMissions(list: { any })
		local longest = Hub.cfg.tavLongest == true
		table.sort(list, function(a, b)
			local ha, hb = num(a.hours, 0), num(b.hours, 0)
			if ha ~= hb then
				if longest then return ha > hb end
				return ha < hb
			end
			return num(a.idx, 0) < num(b.idx, 0)
		end)
	end

	-- daftar misi di halaman Tavern (dipanggil waktu halaman dibuka + tiap siklus worker)
	local function tavRefresh(force: boolean)
		if not tavList then return end
		local clockNow = os.clock()
		if not force and (clockNow - tav.lastRefresh < 20 or not pageVisible("tavern")) then return end
		tav.lastRefresh = clockNow

		local T, Theme = Hub.M.Tavern, Hub.UI.Theme
		local rows: { any } = {}
		if type(T) ~= "table" then
			rows[1] = { title = "Modul Tavern game tidak ada", badge = Theme.dim }
		else
			local d, now = Hub.Data(), Hub.Now()
			if type(d) ~= "table" or type(d.tav) ~= "table" then
				rows[1] = { title = "Data pemain belum ada", badge = Theme.dim }
			else
				local byIdx = tavBoard(d, T, num(safe(T.Day, now), math.floor(now / 86400)))
				local runs = safe(T.Runs, d, now)
				local sentMap = sentMapOf(d, T, now)
				local count = num(safe(T.Count, d), 0)
				if count <= 0 and byIdx then count = #byIdx end

				-- status tiap idx: hitung urut seperti worker supaya gambaran sama
				local state: { [number]: { running: boolean?, left: number?, ok: boolean? } } = {}
				local open: { any } = {}
				local leftByIdx: { [number]: number } = {}
				for _, e in ipairs(type(runs) == "table" and runs or {}) do
					if type(e) == "table" and type(e.i) == "number" then
						local left = runLeft(e, now)
						if left and left > 0 then leftByIdx[e.i] = left end
					end
				end
				for idx = 1, count do
					local m = byIdx and byIdx[idx] or nil
					if m ~= nil then
						if type(sentMap) == "table" and sentMap[tostring(idx)] ~= nil then
							state[idx] = { running = true, left = leftByIdx[idx] }
						else
							open[#open + 1] = m
						end
					end
				end
				sortMissions(open)
				local allowTeam = Hub.cfg.tavAllowTeam == true
				local used: { [string]: boolean } = {}
				for _, m in ipairs(open) do
					local party = pickParty(d, T, m, tavPool(d, T, now, used, allowTeam))
					state[num(m.idx, 0)] = { ok = party ~= nil }
					if party then
						for _, k in ipairs(party) do used[k] = true end
					end
				end

				for idx = 1, count do
					local m, st = byIdx and byIdx[idx] or nil, state[idx]
					if m ~= nil and st then
						local parts: { string } = {}
						for _, req in ipairs(type(m.reqs) == "table" and m.reqs or {}) do
							local t = safe(T.ReqText, req)
							if type(t) == "string" and t ~= "" then parts[#parts + 1] = t end
						end
						local desc = (#parts > 0) and table.concat(parts, " + ") or "Tanpa syarat"
						local bt = bonusText(T, m)
						if bt then desc = desc .. " | bonus: " .. bt end
						if st.running then
							desc = desc .. " | sisa " .. Hub.FmtClock(st.left or 0)
						elseif st.ok then
							desc = desc .. " | siap dikirim"
						else
							desc = desc .. " | tidak ada hero cocok"
						end
						rows[#rows + 1] = {
							title = string.format("%sH · %s", tostring(math.floor(num(m.hours, 0))), tostring(m.name or "?")),
							desc = desc,
							badge = st.running and Theme.green or (st.ok and Theme.orange or Theme.dim),
						}
					end
				end
			end
		end
		tavList:Set(rows)
	end

	local function tavStep(ctx: any): number
		local T = Hub.M.Tavern
		if type(T) ~= "table" then
			ctx.Off("BERHENTI: modul Tavern game tidak ada")
			return 5
		end
		local d = ctx.Data()
		if type(d) ~= "table" or type(d.tav) ~= "table" then
			ctx.Status("Tavern: data pemain belum ada")
			return 10
		end
		local now = ctx.Now()
		local allowTeam = Hub.cfg.tavAllowTeam == true
		local clockNow = os.clock()

		-- 1) tarik hasil misi yang sudah selesai
		local runs = safe(T.Runs, d, now)
		runs = type(runs) == "table" and runs or {}
		local collected = 0
		for _, e in ipairs(runs) do
			if type(e) == "table" and e.i ~= nil then
				local left = runLeft(e, now)
				local noC = tav.noCollect[e.i]
				if left and left <= 0 and (noC == nil or noC <= clockNow) then
					local _, _, accepted = ask(ctx, "Tavern", "collect", e.i)
					if accepted then
						collected += 1
					else
						tav.noCollect[e.i] = clockNow + 30 -- ditolak: jangan diulang tiap siklus
					end
				end
			end
		end
		if collected > 0 then
			ctx.Status("Tavern: +" .. collected .. " misi selesai")
			d = ctx.Data()
			if type(d) ~= "table" or type(d.tav) ~= "table" then
				return 5 -- data belum tersalin ulang: cek lagi siklus berikutnya
			end
		end

		-- 2) kirim hero ke misi yang slotnya kosong
		local byIdx = tavBoard(d, T, num(safe(T.Day, now), math.floor(now / 86400)))
		local sentMap = sentMapOf(d, T, now)
		if type(sentMap) ~= "table" then
			ctx.Status("Tavern: data slot belum terbaca")
			return 15
		end
		local count = num(safe(T.Count, d), 0)
		if count <= 0 and byIdx then count = #byIdx end

		local open: { any } = {}
		local running, nearest = 0, nil
		for _, e in ipairs(runs) do
			local left = runLeft(e, now)
			if left and left > 0 and (nearest == nil or left < nearest) then nearest = left end
		end
		for _ in pairs(sentMap) do running += 1 end
		for idx = 1, count do
			local m = byIdx and byIdx[idx] or nil
			if m ~= nil and sentMap[tostring(idx)] == nil then
				open[#open + 1] = m
			end
		end
		if #open == 0 then
			if running > 0 and nearest then
				ctx.Status(string.format("Tavern: %d jalan, selesai terdekat %s", running, Hub.FmtClock(nearest)))
				return math.max(1, math.min(nearest + 1, 60))
			end
			ctx.Status("Tavern: papan misi kosong")
			return 30
		end
		sortMissions(open)

		local used: { [string]: boolean } = {}
		local sent, skipped = 0, 0
		local hoursList: { string } = {}
		local sizes: { number } = {}
		for _, m in ipairs(open) do
			local untilC = tav.skip[m.idx]
			if untilC and untilC > clockNow then
				skipped += 1 -- baru saja dikirim / ditolak: beri waktu data server
			else
				local party = pickParty(d, T, m, tavPool(d, T, now, used, allowTeam))
				if party then
					for _, k in ipairs(party) do used[k] = true end
					local okS, res, accepted = ask(ctx, "Tavern", "send", m.idx, party)
						if not accepted then
							if okS then
								-- tanpa guild papan misi tidak bisa dipakai: tidak ada gunanya mencoba terus
								if string.find(string.lower(Hub.Msg(res, "")), "guild", 1, true) then
									ctx.Off("Tavern butuh guild - join guild dulu di game, lalu nyalakan lagi")
									return 5
								end
								-- ditolak server: tahan idx ini makin lama tiap kali diulang
							local n = (tav.refuse[m.idx] or 0) + 1
							tav.refuse[m.idx] = n
							tav.skip[m.idx] = clockNow + math.min(300, 30 * n)
							ctx.Status("Tavern ditolak: " .. clip(Hub.Msg(res, "gagal"), 44))
						end
						return 15 -- error remote sudah dicatat ask
					end
					tav.refuse[m.idx] = nil
					tav.skip[m.idx] = clockNow + 8
					sent += 1
					hoursList[#hoursList + 1] = math.floor(num(m.hours, 0)) .. "H"
					sizes[#sizes + 1] = #party
				end
			end
		end

		if sent > 0 then
			if sent == 1 then
				ctx.Status(string.format("Tavern: kirim %d pahlawan (%s)", sizes[1], hoursList[1]))
			else
				ctx.Status(string.format("Tavern: kirim %d misi (%s)", sent, table.concat(hoursList, " + ")))
			end
			return 3
		end
		if skipped > 0 then
			return 5 -- semua slot terbuka baru saja diproses: tunggu data
		end
		ctx.Status(allowTeam and "Tidak ada hero cocok untuk misi tavern" or "Tidak ada hero cocok yang tidak dipakai tim")
		return 90
	end

	Hub.Worker({
		flag = "tavOn",
		key = STATUS_TAV,
		idleWait = 5,
		step = function(ctx)
			local wait = tavStep(ctx)
			tavRefresh(false)
			return wait
		end,
	})

	-- ================================================================ DUPE
	local heroList: any = nil
	local dupeBusy = false
	local dupeFail = 0

	local function maxStarsOf(): number
		local Defs = Hub.M.Defs
		return num(type(Defs) == "table" and Defs.MaxStars or nil, 5)
	end

	-- (dupes sisa, bintang) seorang pahlawan; stars nil kalau tidak dimiliki
	local function dupeState(d: any, key: string): (number, number?)
		local spare = 0
		local stars: number? = nil
		if type(d) == "table" then
			if type(d.dupes) == "table" then spare = math.floor(num(d.dupes[key], 0)) end
			if type(d.owned) == "table" then stars = tonumber(d.owned[key]) end
		end
		return spare, stars
	end

	local heroRefresh: () -> () -- didefinisikan di bawah (dipanggil useAll setelah selesai)

	-- pakai SEMUA dupes satu pahlawan (tombol PAKAI): 1 panggilan / 0,35 detik, maks 200
	local function useAll(key: any)
		if dupeBusy or type(key) ~= "string" then return end
		local spare, stars = dupeState(Hub.Data(), key)
		local maxStars = maxStarsOf()
		if spare < 1 or stars == nil or stars >= maxStars then
			Hub.Status(STATUS_DUPE, "Dupe: tidak ada dupes atau bintang sudah penuh")
			return
		end
		local stars0 = stars
		dupeBusy = true
		Hub.Spawn(function()
			local gained, msg = 0, nil
			-- batas lokal: walau data belum tersalin, tidak melebihi dupes yang ada
			local budget = math.min(200, spare, maxStars - stars0)
			local ok, err = pcall(function()
				local name = Hub.FighterName(Hub.Data(), key)
				local cur = stars0
				while Hub.IsAlive() and gained < budget do
					local okCall, res = Hub.Ask("Level", "dupe", key)
					if not okCall or not Hub.Ok(res) then
						msg = okCall and Hub.Msg(res, "gagal") or tostring(res)
						break
					end
					local after = type(res) == "table" and tonumber(res.stars) or nil
					cur = after or (cur + 1)
					gained = math.max(gained + 1, math.min(budget, cur - stars0))
					Hub.Status(STATUS_DUPE, string.format("%s -> +%d bintang", name, gained))
					if gained < budget then Hub.Wait(0.35) end
				end
			end)
			dupeBusy = false
			if not ok then
				Hub.Status(STATUS_DUPE, "Dupe error: " .. clip(err, 50))
			elseif gained > 0 then
				Hub.Status(STATUS_DUPE, string.format("%s -> +%d bintang%s", Hub.FighterName(Hub.Data(), key), gained,
					msg and (" | " .. clip(msg, 28)) or ", selesai"))
			else
				Hub.Status(STATUS_DUPE, "Dupe gagal: " .. clip(msg or err, 50))
			end
			heroRefresh()
		end)
	end

	function heroRefresh()
		if not heroList then return end
		local d, maxStars = Hub.Data(), maxStarsOf()
		local list: { { key: string, n: number, stars: number } } = {}
		if type(d) == "table" and type(d.dupes) == "table" and type(d.owned) == "table" then
			for key, spare in pairs(d.dupes) do
				local n = math.floor(num(spare, 0))
				local stars = tonumber(d.owned[key])
				if type(key) == "string" and n >= 1 and stars then
					list[#list + 1] = { key = key, n = n, stars = stars }
				end
			end
		end
		table.sort(list, function(a, b)
			if a.n ~= b.n then return a.n > b.n end
			if a.stars ~= b.stars then return a.stars > b.stars end
			return a.key < b.key
		end)
		local rows: { any } = {}
		for i, e in ipairs(list) do
			local full = e.stars >= maxStars
			rows[i] = {
				key = e.key,
				title = string.format("%s %d bintang", Hub.FighterName(d, e.key), math.floor(e.stars)),
				desc = full and string.format("dupes: %d | bintang sudah penuh", e.n) or string.format("dupes: %d", e.n),
				right = (not full) and { kind = "Button", text = "PAKAI", onClick = function(row: any) useAll(row.key) end } or nil,
			}
		end
		heroList:Set(rows)
	end

	local function dupeStep(ctx: any): number
		local d = ctx.Data()
		if type(d) ~= "table" or type(d.dupes) ~= "table" or type(d.owned) ~= "table" then
			ctx.Status("Dupe: data pemain belum ada")
			return 5
		end
		local maxStars = maxStarsOf()
		local teamOnly = Hub.cfg.dupeTeamOnly == true
		local inTeam = teamOnly and teamKeySet(d) or nil

		-- pilih satu pahlawan: anggota tim dulu, lalu dupes terbanyak
		local bestKey: string? = nil
		local bestRank, bestN = 0, -1
		for key, spare in pairs(d.dupes) do
			local n = math.floor(num(spare, 0))
			local stars = tonumber(d.owned[key])
			if type(key) == "string" and n >= 1 and stars and stars < maxStars then
				local rank = (inTeam and inTeam[key]) and 2 or 1
				if not teamOnly or rank == 2 then
					if rank > bestRank or (rank == bestRank and n > bestN) then
						bestKey, bestRank, bestN = key, rank, n
					end
				end
			end
		end
		local key = bestKey
		if not key then
			ctx.Status("Semua dupes terpakai / bintang penuh")
			return 5
		end

		local starsBefore = tonumber(d.owned[key]) :: number
		local okL, res, accepted = ask(ctx, "Level", "dupe", key)
		if not accepted then
			if okL then
				-- ditolak server: jeda makin lama tiap kali terulang
				dupeFail += 1
				ctx.Status("Dupe ditolak: " .. clip(Hub.Msg(res, "gagal"), 44))
				return math.min(30, 3 * dupeFail)
			end
			return 3 -- error remote sudah dicatat ask
		end
		dupeFail = 0
		local after = type(res) == "table" and tonumber(res.stars) or nil
		local gained = (after and after > starsBefore) and (after - starsBefore) or 1
		ctx.Status(string.format("%s -> +%d bintang", Hub.FighterName(d, key), gained))
		return 0.4
	end

	Hub.Worker({ flag = "dupeAutoOn", key = STATUS_DUPE, idleWait = 1, step = dupeStep })

	-- ================================================================ HALAMAN
	-- Claim tampil di tab Raid (tab yang sama dibangun 30_core dulu, lalu dilanjutkan di sini)
	Hub.RegisterPage({
		id = "battle",
		build = function(page)
			page:Section("Auto Claim Rewards")
			local claimTg = Hub.BindFlag(page, "claimOn", {
				title = "Auto Claim Rewards",
				desc = "Klaim otomatis: misi harian, bonus, achievement, daily gift, hadiah offline.",
			})
			Hub.BindStatus(STATUS_CLAIM, claimTg)
            Hub.BindStatus("christmas", page:Status())
			page:Note("Kesiapan dicek dari data lokal (tanpa remote); kalau klaim semua gagal, tiap hadiah diklaim satu per satu."
				.. " Hadiah offline dicoba tiap 10 menit.")
		end,
	})

	Hub.RegisterPage({
		id = "tavern",
		name = "Tavern",
		order = 85,
		build = function(page)
			local tavTg = Hub.BindFlag(page, "tavOn", {
				title = "Tavern Otomatis",
				desc = "Tarik misi selesai, lalu kirim hero yang cocok syarat dan tidak dipakai tim tersimpan.",
			})
			page:Toggle({
				title = "Boleh Pakai Anggota Tim",
				desc = "Aktif: anggota tim (aktif / tersimpan) boleh ikut dikirim.",
				value = Hub.cfg.tavAllowTeam == true,
				onChange = function(v)
					Hub.cfg.tavAllowTeam = v
					Hub.SaveCfg()
				end,
			})
			page:Toggle({
				title = "Misi Terlama Dulu",
				desc = "Urutan kirim 24H ke 1H. Matikan untuk kirim misi terpendek dulu.",
				value = Hub.cfg.tavLongest == true,
				onChange = function(v)
					Hub.cfg.tavLongest = v
					Hub.SaveCfg()
				end,
			})
			Hub.BindStatus(STATUS_TAV, tavTg)
			page:Note("Harus sudah tergabung di guild - papan misi tavern ditolak server kalau belum punya guild."
				.. " Hijau: sedang jalan. Oranye: siap dikirim. Abu-abu: tidak ada hero cocok."
				.. " Bonus diprioritaskan, lalu hero bintang terendah.")
			page:Section("Papan Misi")
			tavList = page:List({ max = 6 })
		end,
	})

	Hub.RegisterPage({
		id = "hero",
		name = "Hero",
		order = 86,
		build = function(page)
			local dupeTg = Hub.BindFlag(page, "dupeAutoOn", {
				title = "Auto Dupe Bintang",
				desc = "Pakai dupes satu per satu untuk menaikkan bintang pahlawan (tombol +bintang bawaan game).",
			})
			page:Toggle({
				title = "Hanya Anggota Tim",
				desc = "Aktif: dupes hanya untuk pahlawan di tim aktif / tersimpan.",
				value = Hub.cfg.dupeTeamOnly == true,
				onChange = function(v)
					Hub.cfg.dupeTeamOnly = v
					Hub.SaveCfg()
				end,
			})
			Hub.BindStatus(STATUS_DUPE, dupeTg)
			page:Note("PAKAI: gunakan semua dupes pahlawan itu (1 panggilan / 0,35 detik, maks 200)."
				.. " Berhenti kalau server menolak.")
			page:Section("Pakai Semua Dupes")
			heroList = page:List({ max = 40 })
		end,
	})

	Hub.OnPageOpen(function(id)
		if id == "tavern" then
			tavRefresh(true)
		elseif id == "hero" then
			heroRefresh()
		end
	end)
end

-- ============================================================================
-- 32_ah: Auto Lelang - ritme & tampilan sama seperti hub lama.
-- Aturan game (Shared.Auction): 1 slot lelang + cooldown 15 menit tiap listing,
-- dan tiap listing berbiaya (ListFee). Item yang "mental" langsung dimasukkan lagi
-- setelah jeda ListGap game (tanpa jeda mundur). Setelah MASUK fitur tetap nyala dan
-- lanjut ke item berikutnya begitu slot + cooldown game mengizinkan.
-- Item gear/pet yang mental kembali ke bag dengan ID baru -> dilacak lewat kunci stabil.
-- ============================================================================
do
	local M, cfg, st = Hub.M, Hub.cfg, Hub.state
	local T = Hub.UI.Theme

	Hub.DefCfg("ahOn", false)
	Hub.DefCfg("ahFilter", "All")
	Hub.DefCfg("ahQty", 1)
	Hub.DefCfg("ahPrice", 110)
	Hub.DefCfg("ahBuyNow", 0)
	Hub.DefCfg("ahHoursIdx", 1)
	Hub.DefCfg("ahMode", "queue")
	Hub.DefCfg("ahSelectedKey", nil)
	Hub.DefCfg("ahMaxFee", 0)

	st.ahSkipUntil = st.ahSkipUntil or {}   -- [kunci stabil] = waktu server boleh dicoba lagi
	st.ahBounces = st.ahBounces or {}       -- [kunci stabil] = jumlah mental

	local HOURS = { 0.25, 0.5, 1, 2 }
	local HOUR_LABEL = { "15M", "30M", "1H", "2H" }
	local GRADE_ORDER = { X = 7, SSS = 6, SS = 5, S = 4, A = 3, B = 2, C = 1, D = 0 }
	local SETTLE_MAX = 12  -- detik: paling lama menunggu hasil satu listing (hub lama ± 10 dtk); lebih lama ditangani cek "hold"
	local REFUSE_GAP = 1.2 -- detik antar percobaan kalau server menolak (lelang global penuh); hub lama ± 1 dtk
	local MAX_SAME = 12    -- batas mental beruntun untuk item yang sama di mode antrean, setelah itu item lain dulu

	local function callMod(fn, ...)
		if type(fn) ~= "function" then return nil end
		local pack = table.pack(pcall(fn, ...))
		Hub.RestoreId()
		if pack[1] then
			return table.unpack(pack, 2, pack.n)
		end
		return nil
	end

	local function cut(s, n)
		return tostring(s or ""):sub(1, n)
	end

	local function save(key, v)
		cfg[key] = v
		Hub.SaveCfg()
	end

	-- semua item di bag yang boleh di lelang (aturan dari Auction.Pick)
	local function scanSellables(filter)
		local Auction, Equip, Meta, Pets = M.Auction, M.Equip, M.Meta, M.Pets
		if type(Auction) ~= "table" or type(Pets) ~= "table" then return {} end
		local d = Hub.Data()
		local rows = {}
		local function pick(ref)
			return callMod(Auction.Pick, d, ref)
		end
		if filter == "All" or filter == "Items" then
			for _, s in ipairs(Pets.Stacks or {}) do
				local have = tonumber(callMod(Pets.Eggs, d, s.key)) or 0
				if have >= 1 and pick({ k = "stack", n = 1, id = s.key }) then
					table.insert(rows, {
						order = 0, score = have, k = "stack", id = s.key, max = have,
						key = "stack:" .. tostring(s.key),
						label = string.format("%s (x%d)", tostring(s.name or s.key), have),
					})
				end
			end
		end
		if filter == "All" or filter == "Gear" then
			for id, g in pairs(d.gear or {}) do
				if type(g) == "table" and callMod(Equip and Equip.Is, g) then
					local picked = pick({ k = "gear", id = id })
					if picked then
						local gr = callMod(Equip and Equip.Grade, g)
						local gid = (type(gr) == "table" and gr.id) or "?"
						local rInfo = Meta and type(Meta.GearRarities) == "table" and Meta.GearRarities[g.r] or nil
						table.insert(rows, {
							order = 1, k = "gear", id = id, max = 1,
							score = (tonumber(g.r) or 0) * 100 + (GRADE_ORDER[gid] or 0),
							key = string.format("gear:%s:%s:%s", tostring(g.t), tostring(g.r), tostring(g.l)),
							label = string.format("%s [%s] (%s)", tostring(callMod(Auction.Name, picked) or "?"), gid, (rInfo and rInfo.name) or "?"),
						})
					end
				end
			end
		end
		if filter == "All" or filter == "Pets" then
			for id, p in pairs(d.petBag or {}) do
				local picked = pick({ k = "pet", id = id })
				if picked then
					local gr = callMod(Pets.Grade, p)
					local gid = (type(gr) == "table" and gr.id) or "?"
					local stars = tonumber(p.st) or 0
					table.insert(rows, {
						order = 2, k = "pet", id = id, max = 1,
						score = (GRADE_ORDER[gid] or 0) * 100 + stars * 10,
						key = string.format("pet:%s:%d", tostring(p.k), stars),
						label = string.format("%s [%s]%s", tostring(callMod(Auction.Name, picked) or "?"), gid, stars > 0 and (" " .. string.rep("*", stars)) or ""),
					})
				end
			end
		end
		table.sort(rows, function(a, b)
			if a.order ~= b.order then return a.order < b.order end
			if a.score ~= b.score then return a.score > b.score end
			return a.key < b.key
		end)
		return rows
	end

	-- biaya pasang + rentang harga sah untuk satu kandidat
	local function feeInfo(cand)
		local Auction = M.Auction
		if type(Auction) ~= "table" then return 0, 1, nil end
		local ref = (cand.k == "stack") and { k = "stack", n = 1, id = cand.id } or { k = cand.k, id = cand.id }
		local picked = callMod(Auction.Pick, Hub.Data(), ref)
		if not picked then return 0, 1, nil end
		local fee = tonumber(callMod(Auction.ListFee, picked)) or 0
		local lo, hi = callMod(Auction.Range, picked)
		return fee, tonumber(lo) or 1, tonumber(hi) or nil
	end

	local function matches(r)
		-- mode "single": hanya item yang dipilih (belum memilih = semua boleh)
		if (cfg.ahMode or "queue") == "single" and cfg.ahSelectedKey and r.key ~= cfg.ahSelectedKey then return false end
		return true
	end

	-- kandidat berikutnya yang boleh dicoba sekarang
	local function nextCandidate(rows, now)
		local maxFee = math.max(0, math.floor(tonumber(cfg.ahMaxFee) or 0))
		local pick, ready, delayed = nil, 0, 0
		for _, r in ipairs(rows) do
			if matches(r) then
				if (st.ahSkipUntil[r.key] or 0) > now then
					delayed += 1
				elseif maxFee > 0 and (feeInfo(r)) > maxFee then
					-- terlalu mahal buat dipasang: dilewati
				else
					ready += 1
					if not pick then pick = r end
				end
			end
		end
		return pick, ready, delayed
	end

	local function logStamp(log)
		local top = type(log) == "table" and log[1] or nil
		if type(top) ~= "table" then return "0" end
		return tostring(top.at) .. ":" .. tostring(top.k) .. ":" .. tostring(top.p) .. ":" .. tostring(#log)
	end

	-- ------------------------------------------------------------------ worker
	local function findByKey(rows, key)
		if key == nil then return nil end
		for _, r in ipairs(rows) do
			if r.key == key then return r end
		end
		return nil
	end

	Hub.Worker({
		flag = "ahOn", key = "ah", idleWait = 2, activeWait = 1, maxErrors = 12,
		step = function(ctx)
			local Auction = M.Auction
			if type(Auction) ~= "table" then
				ctx.Off("Modul lelang tidak ada")
				return 1
			end
			local d = ctx.Data()
			local ah = type(d.ah) == "table" and d.ah or {}
			local outN, holdN = Hub.Count(ah.out), Hub.Count(ah.hold)
			local slots = tonumber(callMod(Auction.Slots, d)) or 1
			local now = ctx.Now()
			local gap = (tonumber(Auction.ListGap) or 2) + 0.1 -- jeda game sendiri antar dua listing

			-- 1) slot penuh: tunggu sampai lelang selesai (fitur tetap nyala)
			if outN >= slots then
				ctx.Status(string.format("Di lelang: %d item (slot penuh) | cek lagi 60 dtk", outN))
				return 60
			end
			-- 2) masih diproses server
			if holdN > 0 then
				ctx.Status("Menunggu proses lelang...")
				return 0.5
			end
			-- 3) cooldown listing dari game
			local cd = tonumber(callMod(Auction.CooldownLeft, d, now)) or 0
			if cd > 0 then
				ctx.Status("Cooldown lelang: " .. Hub.FmtClock(cd))
				return math.min(cd, 30) + 0.2
			end
			-- 4) item yang mau dipasang.
			--    Baru saja ditolak server (lelang global penuh): item yang sama dicoba lagi tanpa memindai bag ulang.
			local single = ((cfg.ahMode or "queue") == "single")
			local cand, ready
			if st.ahCand and st.ahLast == "refused" and (os.clock() - (st.ahCandAt or 0)) < 10 then
				cand = st.ahCand
			else
				local rows = scanSellables(single and "All" or (cfg.ahFilter or "All"))
				if single then
					cand = findByKey(rows, cfg.ahSelectedKey)
					if not cand then
						if cfg.ahSelectedKey == nil and rows[1] then
							-- belum pernah memilih: pakai item pertama (seperti hub lama)
							cfg.ahSelectedKey = rows[1].key
							cand = rows[1]
						else
							-- item pilihan sudah terjual / tidak ada di bag: matikan (seperti hub lama)
							ctx.Off("Item pilihan sudah masuk / tidak ada di bag")
							return 5
						end
					end
				else
					-- item yang baru mental dimasukkan lagi duluan (ala hub lama), selama belum terlalu sering berturut-turut
					local rk, rn = st.ahRetryKey, (st.ahRetryN or 0)
					if rk and rn < MAX_SAME and (st.ahSkipUntil[rk] or 0) <= now then
						cand = findByKey(rows, rk)
					end
					local delayed
					if not cand then
						cand, ready, delayed = nextCandidate(rows, now)
					end
					if not cand then
						if #rows == 0 or (ready == 0 and delayed == 0) then
							ctx.Status("Tidak ada item yang bisa di lelang")
						else
							ctx.Status("Semua item ditunda (mental) | cek lagi 30 dtk")
						end
						return 30
					end
				end
			end

			local idx = math.clamp(math.floor(tonumber(cfg.ahHoursIdx) or 1), 1, 4)
			local qty = math.clamp(math.floor(tonumber(cfg.ahQty) or 1), 1, cand.max or 1)
			local _, lo, hi = feeInfo(cand)
			local price = math.max(tonumber(lo) or 1, math.floor(tonumber(cfg.ahPrice) or 110))
			if hi and price > hi then price = hi end
			local buyout = math.floor(tonumber(cfg.ahBuyNow) or 0)
			if buyout < 1 then buyout = nil end

			ctx.Status(string.format("Mengirim...  |  %s (x%d) @ %s", cut(cand.label, 26), qty, Hub.FmtInt(price)))
			local before = { out = outN, log = logStamp(ah.log) }
			st.ahCand, st.ahCandAt, st.ahLast = cand, os.clock(), "sent"
			local _, res = Hub.Ask("Auction", "list", { k = cand.k, id = cand.id, n = qty }, { p = price, h = HOURS[idx], b = buyout })
			if not Hub.Ok(res) then
				-- ditolak server (lelang global penuh dll): sama seperti hub lama, langsung dicoba lagi tanpa jeda mundur
				local msg = Hub.Msg(res, "gagal")
				st.ahLast = "refused"
				if string.find(string.lower(msg), "full", 1, true) then
					ctx.Status("Lelang global penuh | masukin lagi otomatis...")
				else
					ctx.Status("Ditolak: " .. cut(msg, 40) .. " | coba lagi")
				end
				return REFUSE_GAP
			end

			-- 5) tunggu hasil (dicek cepat seperti hub lama): masuk lelang, atau mental (kembali ke bag)
			local t0 = os.clock()
			local listed, seenHold = false, false
			while Hub.IsAlive() and (os.clock() - t0) < SETTLE_MAX do
				Hub.Wait(0.25)
				d = ctx.Data()
				ah = type(d.ah) == "table" and d.ah or {}
				if Hub.Count(ah.out) > before.out then
					listed = true
					break
				end
				local top = type(ah.log) == "table" and ah.log[1] or nil
				local bounced = type(top) == "table" and top.k == "back" and logStamp(ah.log) ~= before.log
				local holdNow = Hub.Count(ah.hold)
				if holdNow > 0 then seenHold = true end
				if bounced or (seenHold and holdNow == 0) then break end
			end

			if listed then
				st.ahListed = (st.ahListed or 0) + 1
				st.ahBounces[cand.key] = nil
				st.ahSkipUntil[cand.key] = nil
				st.ahRetryKey, st.ahRetryN = nil, 0
				st.ahBounceTotal = 0
				st.ahLast = nil
				ctx.OK()
				ctx.Status(string.format("MASUK #%d  |  %s @ %s (%s)", st.ahListed, cut(cand.label, 22), Hub.FmtInt(price), HOUR_LABEL[idx]))
				return 3
			end

			-- mental: sama seperti hub lama - item ini langsung dimasukkan lagi setelah jeda ListGap game
			local k = cand.key
			local n = (st.ahBounces[k] or 0) + 1
			st.ahBounces[k] = n
			st.ahBounceTotal = (st.ahBounceTotal or 0) + 1
			st.ahRetryN = (st.ahRetryKey == k) and (st.ahRetryN + 1) or 1
			st.ahRetryKey = k
			st.ahLast = nil
			ctx.OK()
			if (not single) and st.ahRetryN >= MAX_SAME then
				-- terlalu sering mental berturut-turut: beri jalan item lain dulu, item ini dicoba lagi nanti
				st.ahSkipUntil[k] = now + 300
				st.ahRetryKey, st.ahRetryN = nil, 0
				ctx.Status(string.format("Mental x%d: %s | item lain dulu", n, cut(cand.label, 20)))
			else
				ctx.Status(string.format("Mental #%d  |  masukin lagi otomatis...", st.ahBounceTotal))
			end
			return gap
		end,
	})

	-- ------------------------------------------------------------------ halaman
	-- Susunannya sama persis dengan hub lama: tombol filter + list item, lalu Qty/Harga/BuyNow + Max/Min.
	local listCtrl, refreshList, inputsCtrl = nil, nil, nil

	local function tagOf(k)
		return (k == "stack" and "ITEM") or (k == "gear" and "GEAR") or "PET"
	end

	local function selectedRow(rows)
		return findByKey(rows or {}, cfg.ahSelectedKey)
	end

	local function pickItem(row)
		save("ahSelectedKey", row.key)
		-- qty nggak boleh melebihi jumlah item yang dimiliki (sama seperti hub lama)
		local qty = math.clamp(math.floor(tonumber(cfg.ahQty) or 1), 1, math.max(1, tonumber(row.max) or 1))
		if qty ~= math.floor(tonumber(cfg.ahQty) or 1) then
			save("ahQty", qty)
			if inputsCtrl then inputsCtrl:Set(1, qty, true) end
		end
		refreshList()
		Hub.Status("ahQueue", "Dipilih: " .. cut(row.label, 40))
	end

	refreshList = function()
		if not listCtrl then return end
		local rows = scanSellables(cfg.ahFilter or "All")
		-- aturan pilihan seperti hub lama: belum pernah memilih -> item pertama; pilihan lama tidak ada di daftar -> kosong
		local sel = selectedRow(rows)
		if not sel then
			if cfg.ahSelectedKey then
				cfg.ahSelectedKey = nil
			elseif rows[1] then
				cfg.ahSelectedKey = rows[1].key
				sel = rows[1]
			end
		end
		local out = {}
		for _, r in ipairs(rows) do
			if #out < 60 then
				table.insert(out, {
					key = r.key, max = r.max,
					title = string.format("[%s]  %s", tagOf(r.k), r.label),
					selected = (r.key == cfg.ahSelectedKey),
					onClick = pickItem,
				})
			end
		end
		listCtrl:Set(out)
		Hub.Status("ahQueue", string.format("%d item siap (%s)", #out, tostring(cfg.ahFilter or "All")))
	end

	-- harga start terendah untuk satu item: saran minimum per-rarity dari game (UnitRange),
	-- lalu batasan generik (PriceRange), terakhir fallback feeInfo
	local function minPriceOf(sel, qty)
		local Auction = M.Auction
		if type(Auction) ~= "table" then return 100 end
		local ref = (sel.k == "stack") and { k = "stack", t = sel.id, n = qty }
			or callMod(Auction.Pick, Hub.Data(), { k = sel.k, id = sel.id })
		if type(ref) ~= "table" then
			local _, lo2 = feeInfo(sel)
			return math.max(1, math.floor(tonumber(lo2) or 100))
		end
		local lo = tonumber((callMod(Auction.UnitRange, ref)))
		if not lo then lo = tonumber((callMod(Auction.PriceRange, ref, qty))) end
		if not lo then
			local _, lo2 = feeInfo(sel)
			lo = tonumber(lo2)
		end
		return math.max(1, math.floor(lo or 100))
	end

	-- Max/Min (ala hub lama): Qty = jumlah maksimal item terpilih, Harga = harga start terendah yang diterima game
	local function maxMin()
		local sel = selectedRow(scanSellables(cfg.ahFilter or "All"))
		if not sel then return end
		local qty = math.clamp(math.floor(tonumber(sel.max) or 1), 1, 100)
		save("ahQty", qty)
		save("ahPrice", minPriceOf(sel, qty))
		if inputsCtrl then
			inputsCtrl:Set(1, cfg.ahQty, true)
			inputsCtrl:Set(2, cfg.ahPrice, true)
		end
		Hub.Status("ahQueue", string.format("Set Qty %d  |  Min %s gems", cfg.ahQty, Hub.FmtInt(cfg.ahPrice)))
	end

	Hub.RegisterPage({
		id = "auction", name = "Auto Lelang", order = 50,
		build = function(page)
			page:Section("Pilih Item dari Bag")
			page:Segment({
				options = {
					{ label = "All", value = "All" }, { label = "Items", value = "Items" },
					{ label = "Pets", value = "Pets" }, { label = "Gear", value = "Gear" },
				},
				value = cfg.ahFilter or "All",
				onChange = function(v)
					save("ahFilter", v)
					refreshList()
				end,
				extra = { text = "Refresh", onClick = function() refreshList() end },
			})
			listCtrl = page:List({ max = 60, height = 108 })

			page:Section("Pengaturan & Jalankan Lelang")
			inputsCtrl = page:Inputs({
				fields = {
					{ label = "Qty", width = 0.19, value = cfg.ahQty, min = 1, max = 100, onChange = function(n) save("ahQty", n) end },
					{ label = "Harga", width = 0.30, value = cfg.ahPrice, min = 1, fmt = true, onChange = function(n) save("ahPrice", n) end },
					{ label = "BuyNow", width = 0.27, value = cfg.ahBuyNow, min = 0, fmt = true, blankZero = true, onChange = function(n) save("ahBuyNow", n) end },
				},
				button = { text = "Max/Min", onClick = maxMin },
			})
			page:Choice({
				title = "Durasi Lelang", value = math.clamp(math.floor(tonumber(cfg.ahHoursIdx) or 1), 1, 4),
				options = {
					{ label = "15M", value = 1 }, { label = "30M", value = 2 }, { label = "1H", value = 3 }, { label = "2H", value = 4 },
				},
				onChange = function(v) save("ahHoursIdx", math.floor(tonumber(v) or 1)) end,
			})
			page:Choice({
				title = "Setelah Masuk", value = cfg.ahMode or "queue",
				options = {
					{ label = "Lanjut item lain", value = "queue" },
					{ label = "Item pilihan saja", value = "single" },
				},
				onChange = function(v) save("ahMode", v) end,
			})
			local ahTg = Hub.BindFlag(page, "ahOn", { title = "Auto Lelang (Anti-Mental)", desc = "Pilih item lalu nyalakan. Yang mental dimasukin lagi otomatis." })
			Hub.BindStatus("ah", ahTg)
			Hub.BindStatus("ahQueue", ahTg)
			refreshList()
		end,
	})

	Hub.OnPageOpen(function(id)
		if id == "auction" then
			refreshList()
		end
	end)
end

-- Trade with grouped selection and receive-only automation. Event driven.
do
	local MAX_TOTAL = math.huge
    local TRADE_SLOTS = 8
    local nextAsk = 0
	local VALID_KIND = { gear = true, pet = true, char = true, egg = true }
	local KIND_OPTS = {
		{ label = "Gear", value = "gear" },
		{ label = "Pet", value = "pet" },
		{ label = "Fighter (dupe)", value = "char" },
		{ label = "Item / egg", value = "egg" },
	}
	-- makin kecil = makin murah (dipakai untuk urutan pet)
	local GRADE_ORDER = { D = 0, C = 1, B = 2, A = 3, S = 4, SS = 5, SSS = 6, X = 7 }
	local NO_TRADE = "Tidak ada trade terbuka - mulai trade lewat game dulu"

	Hub.DefCfg("tradeKind", "gear") -- "gear" | "pet" | "char" | "egg"
	Hub.DefCfg("tradePick", "none") -- "all" | "gear:<t>:<r>" | "pet:<k>" | "char:<key>" | "egg:<stackKey>"
	Hub.DefCfg("tradeReceiveOnly", false)
    Hub.DefCfg("tradeSendOn", false)
    Hub.DefCfg("tradeTarget", "none")
	-- Hub.DefCfg("tradeTotal", 10) -- jumlah piece (gear / pet / char)
	-- Hub.DefCfg("tradeQty", 10) -- jumlah qty (egg / stack)

	-- state trade terakhir dari TradeEv (bukan polling)
	local st = {
		open = false, you = {}, partner = "?", ready = false,
		serial = 0, them = nil, known = false, autoBusy = false, readySent = false,
		failSeq = 0, failMsg = "", stopAt = 0, -- stopAt: waktu bulk add terakhir berhenti
	}
	local addSucceededSerial = -1
    local busy, hold, lastSig = false, 0, "" -- busy: bulk add sedang jalan; hold: status sementara ditahan
	-- kontrol halaman (baru ada setelah halaman dibangun): kind, item, total, qty, btn, list
	local ui: { [string]: any } = {}

	-- ------------------------------------------------------------ util kecil
	local function short(text, max)
		local s = tostring(text or "")
		if #s <= max then return s end
		return s:sub(1, max - 3) .. "..."
	end

	local function validKind(v)
		if type(v) == "string" and VALID_KIND[v] then return v end
		return "gear"
	end

	
	local function theme(color)
		local UI = Hub.UI
		return UI and UI.Theme and UI.Theme[color] or nil
	end

	local function toast(text, color, secs)
		local UI = Hub.UI
		if UI and UI.Toast then UI.Toast(text, color, secs) end
	end

	-- ------------------------------------------------- modul game (bisa nil)
	-- panggil Pets.<fn>(a, b, c) dengan aman; nil kalau modul / fungsinya tidak ada atau error
	local function petsCall(fn, a, b, c)
		local Pets = Hub.M.Pets
		if type(Pets) ~= "table" then return nil end
		local ok, res = pcall(function()
			local f = Pets[fn]
			if type(f) ~= "function" then return nil end
			return f(a, b, c)
		end)
		Hub.RestoreId()
		if ok then return res end
		return nil
	end

	-- syarat persis seperti filter TradeUI; kalau modul error -> tidak layak (tutup)
	local function eligibleGear(d, id, g)
		local Meta = Hub.M.Meta
		if type(Meta) ~= "table" then return false end
		local ok, res = pcall(function()
			if Meta.Wearer(d, id) then return false end
			local sp = d.smithPending
			if type(sp) == "table" and sp.id == id then return false end
			return Meta.GearTradeable(g) and true or false
		end)
		Hub.RestoreId()
		return ok and res == true
	end

	local function petDef(k)
		local Pets = Hub.M.Pets
		if type(Pets) ~= "table" then return nil end
		local ok, def = pcall(function() return Pets.Def(k) end)
		Hub.RestoreId()
		if ok and def ~= nil then return def end
		return nil
	end

	local function petName(def, k)
		if type(def) == "table" then
			local n = def.name or def.Name
			if n ~= nil then return tostring(n) end
		end
		return tostring(k)
	end

	-- nilai makin kecil = makin murah: grade, lalu bintang, lalu shiny
	local function petScore(p)
		local gr = petsCall("Grade", p)
		local gid = nil
		if type(gr) == "table" then gid = gr.id end
		local stars = math.floor(tonumber(p.st) or 0)
		return (GRADE_ORDER[gid] or 0) * 100000 + stars * 10 + ((p.sh == true) and 5 or 0)
	end

	local function charTradeable(key)
		local Defs = Hub.M.Defs
		if type(Defs) ~= "table" then return false end
		local ok, res = pcall(function() return Defs.CharTradeable(key) end)
		Hub.RestoreId()
		return (ok and res) and true or false
	end

	local function eggCount(d, key)
		local n = tonumber(petsCall("Eggs", d, key)) or 0
		return math.max(0, math.floor(n))
	end

	local function stacks()
		local Pets = Hub.M.Pets
		if type(Pets) == "table" and type(Pets.Stacks) == "table" then return Pets.Stacks end
		return {}
	end

	-- "Nama [Grade] (id)" -> "Nama [Grade]"
	local function stripId(label, id)
		label = tostring(label or "")
		local suffix = " (" .. tostring(id) .. ")"
		if #label > #suffix and label:sub(-#suffix) == suffix then
			return label:sub(1, #label - #suffix)
		end
		return label
	end

	-- ----------------------------------------------------- daftar kandidat
	-- satu baris kandidat: { key, n, pick, base, s1, s2, copy }
	--   key  = yang dikirim ke remote, n = maksimal yang bisa ditambah,
	--   pick = kunci pilihan dropdown, base = nama tanpa jumlah,
	--   s1/s2 = kunci urutan (termurah dulu), copy = kopi ke-i utk fighter
	local function push(out, key, n, pick, base, s1, s2, copy)
		table.insert(out, {
			key = key, n = n, pick = pick, base = base,
			s1 = s1 or 0, s2 = s2 or "", copy = copy or 0,
		})
	end

	local function cheapestFirst(a, b)
		if a.s1 ~= b.s1 then return a.s1 < b.s1 end
		return a.s2 < b.s2
	end

	-- semua item yang layak trade untuk satu jenis, urut termurah dulu
	local function scan(d, kind)
		local out = {}
		if type(d) ~= "table" then return out end
		if kind == "gear" then
			local bag = (type(d.gear) == "table") and d.gear or {}
			for _, row in ipairs(Hub.GearList(d)) do
				local id = row.value
				local g = bag[id]
				if type(g) == "table" and eligibleGear(d, id, g) then
					push(out, id, 1,
						"gear:" .. tostring(g.t),
						stripId(row.label, id):gsub("%s*%[[^%]]+%]$", ""),
						tonumber(g.r) or 0, tostring(id))
				end
			end
			table.sort(out, cheapestFirst)
		elseif kind == "pet" then
			local bag = (type(d.petBag) == "table") and d.petBag or {}
			for id, p in pairs(bag) do
				if type(p) == "table" and id ~= d.petId then
					local def = petDef(p.k)
					if def ~= nil then
						push(out, id, 1, "pet:" .. tostring(p.k), petName(def, p.k), petScore(p), tostring(id))
					end
				end
			end
			table.sort(out, cheapestFirst)
		elseif kind == "char" then
			local owned = (type(d.owned) == "table") and d.owned or {}
			local dupes = (type(d.dupes) == "table") and d.dupes or {}
			for key in pairs(owned) do
				-- d.owned[key] = bintang; d.dupes[key] = jumlah kopi cadangan (kopi utama tetap dimiliki)
				local spare = math.min(math.floor(tonumber(dupes[key]) or 0), MAX_TOTAL)
				if spare >= 1 and charTradeable(key) then
					local name = Hub.FighterName(d, key)
					for i = 1, spare do
						push(out, key, 1, "char:" .. tostring(key), name, i, tostring(key), i)
					end
				end
			end
			table.sort(out, cheapestFirst)
		else -- egg / stack
			for _, s in ipairs(stacks()) do
				if type(s) == "table" and s.key ~= nil and not s.bound then
					local cnt = eggCount(d, s.key)
					if cnt >= 1 then
						push(out, s.key, cnt, "egg:" .. tostring(s.key), tostring(s.name or s.key))
					end
				end
			end
		end
		return out
	end

	-- opsi dropdown "Item": Semua + satu baris per jenis item, label "Nama xjumlah"
	local function buildOptions(list)
		local opts = { { label = "Pilih item / rarity", value = "none" }, { label = "Semua yang bisa ditrade", value = "all" } }
		local byPick = {}
        local rarities = {}
        for _, e in ipairs(list) do
            if e.pick:sub(1, 5) == "gear:" then
                rarities[e.s1] = (rarities[e.s1] or 0) + e.n
            end
        end
        local names = { "Common", "Rare", "Epic", "Legendary", "Mythic", "Limited", "Secret", "Divine" }
        for r, name in ipairs(names) do
            if rarities[r] then
                table.insert(opts, { label = name .. " - semua gear", value = "rarity:" .. r, n = rarities[r] })
            end
        end
		for _, e in ipairs(list) do
			local o = byPick[e.pick]
			if not o then
				o = { label = e.base, value = e.pick, n = 0 }
				byPick[e.pick] = o
				table.insert(opts, o)
			end
			o.n += e.n
		end
		for i = 3, #opts do
			local o = opts[i]
			o.label = short(o.label, 26) .. " x" .. o.n
		end
		return opts
	end

	-- --------------------------------------------- isi tawaran (data.you)
	-- daftar { id, n, ord } dari bentuk apa pun: array {id=..}, array {k=,n=},
	-- array string (fighter), atau dict [id] = true / jumlah
	local function entries(list)
		local out = {}
		if type(list) ~= "table" then return out end
		local len = #list
		for k, v in pairs(list) do
			local id, n, ord = k, 1, math.huge
			if type(v) == "table" then
				id = (v.id ~= nil and v.id) or (v.k ~= nil and v.k) or k
				n = tonumber(v.n or v.qty) or 1
				if type(k) == "number" then ord = k end
			elseif type(v) == "string" then
				id = v
				if type(k) == "number" then ord = k end
			elseif type(v) == "number" and type(k) == "number" and k >= 1 and k <= len then
				id, ord = v, k
			end
			table.insert(out, { id = id, n = n, ord = ord })
		end
		table.sort(out, function(a, b) return a.ord < b.ord end)
		return out
	end

	-- [tostring(id)] = sudah ditawarkan (jumlah utk egg / kopi utk fighter)
	local function countOf(list)
		local out = {}
		for _, x in ipairs(entries(list)) do
			local k = tostring(x.id)
			out[k] = (out[k] or 0) + x.n
		end
		return out
	end

	-- --------------------------------------------------------- status + list
	local function stateText()
		if not st.open then return NO_TRADE end
		local you = st.you
		local parts = {}
		if type(you) == "table" then
			local eg, ep, ec, ee = entries(you.gear), entries(you.pets), entries(you.chars), entries(you.eggs)
			local ne = 0
			for _, x in ipairs(ee) do ne += x.n end
			if #eg > 0 then table.insert(parts, #eg .. " gear") end
			if #ep > 0 then table.insert(parts, #ep .. " pet") end
			if #ec > 0 then table.insert(parts, #ec .. " fighter") end
			if ne > 0 then table.insert(parts, ne .. " item") end
		end
		local offer = (#parts > 0) and ("tawaranmu: " .. table.concat(parts, ", ")) or "tawaranmu kosong"
		local text = "Trade terbuka dengan " .. st.partner .. " | " .. offer
		if st.ready then text = text .. " | READY" end
		return text
	end

	local function refreshList()
		if not ui.list then return end
		local rows, sig = {}, {}
		local you = st.you
		if st.open and type(you) == "table" then
			local eg, ep = entries(you.gear), entries(you.pets)
			local ec, ee = entries(you.chars), entries(you.eggs)
			if #eg + #ep + #ec + #ee > 0 then
				local d = Hub.Data()
				local gearNames, petNames, eggNames = {}, nil, nil
				for _, row in ipairs(Hub.GearList(d)) do
					gearNames[tostring(row.value)] = stripId(row.label, row.value)
				end
				if type(d) == "table" and type(d.petBag) == "table" then
					petNames = {}
					for id, p in pairs(d.petBag) do
						if type(p) == "table" then petNames[tostring(id)] = petName(petDef(p.k), p.k) end
					end
				end
				eggNames = {}
				for _, s in ipairs(stacks()) do
					if type(s) == "table" then eggNames[tostring(s.key)] = tostring(s.name or s.key) end
				end
				local function addRow(tag, x, title)
					table.insert(rows, { title = short(title, 44), desc = tag })
					table.insert(sig, tag .. ":" .. tostring(x.id) .. ":" .. x.n)
				end
				for _, x in ipairs(eg) do
					addRow("Gear", x, gearNames[tostring(x.id)] or ("Gear " .. tostring(x.id)))
				end
				for _, x in ipairs(ep) do
					addRow("Pet", x, (petNames and petNames[tostring(x.id)]) or ("Pet " .. tostring(x.id)))
				end
				for _, x in ipairs(ec) do
					addRow("Fighter", x, Hub.FighterName(d, x.id))
				end
				for _, x in ipairs(ee) do
					addRow("Item", x, (eggNames[tostring(x.id)] or tostring(x.id)) .. " x" .. x.n)
				end
			end
		end
		local s = table.concat(sig, "|")
		if s == lastSig then return end
		lastSig = s
		ui.list:Set(rows)
	end

	-- baris status + list hanya ditulis saat berubah; dilewati saat bulk add jalan
	local function render()
		if busy then return end
        if Hub.win and (not Hub.win.IsOpen() or Hub.win.IsMinimized()) then return end
		refreshList()
		if hold > 0 then return end
		Hub.Status("trade", stateText())
	end

	-- status sementara (hasil bulk add); beberapa detik kemudian kembali ke baris state
	local function flash(text, secs, color)
		Hub.Status("trade", text)
		refreshList()
		if color then toast(text, color, 3.5) end
		hold += 1
		local my = hold
		Hub.Spawn(function()
			Hub.Wait(secs or 3)
			if my == hold and Hub.IsAlive() then
				hold = 0
				render()
			end
		end)
	end

	-- ------------------------------------------------------------- bulk add
	local function runAdd()
		if busy or Hub.state.automationPaused then return end
		if Hub.cfg.tradeReceiveOnly then flash("Matikan Terima saja untuk menambah item", 3)
            return
        end
		if st.ready then flash("Batalkan READY di game sebelum menambah item", 3)
            return
        end
		if not st.open then
			flash(NO_TRADE, 2.5, theme("orange"))
			return
		end
		local d = Hub.Data()
		if type(d) == "table" and d.tradeOk == false then
			flash("Trade tidak tersedia untuk akun ini", 3, theme("orange"))
			return
		end
		local kind = validKind(Hub.cfg.tradeKind)
		local pick = Hub.cfg.tradePick
		if type(pick) ~= "string" then pick = "all" end
		local isEgg = (kind == "egg")
		local limit = math.huge
		local you = st.you
        local slotsUsed = #entries(you.gear) + #entries(you.pets) + #entries(you.chars) + #entries(you.eggs)
        if slotsUsed >= TRADE_SLOTS then
            addSucceededSerial = st.serial
            flash("Batch penuh - 8 item siap READY", 2)
            return
        end
		local offG, offP = countOf(you.gear), countOf(you.pets)
		local offC, offE = countOf(you.chars), countOf(you.eggs)

		-- rencana: kandidat layak (filter pilihan) dikurangi yang sudah ditawarkan, ambil N
		local plan, total = {}, 0
		for _, e in ipairs(scan(d, kind)) do
			if pick == "all" or e.pick == pick or (kind == "gear" and pick == "rarity:" .. tostring(e.s1)) then
				local k = tostring(e.key)
				local take = 0
				if isEgg then
					take = math.min(e.n - (offE[k] or 0), limit - total)
				elseif kind == "gear" then
					if not offG[k] then take = 1 end
				elseif kind == "pet" then
					if not offP[k] then take = 1 end
				elseif (offC[k] or 0) < e.copy then
					take = 1
				end
				if take > 0 then
					table.insert(plan, { key = e.key, take = take, name = isEgg and (e.base .. " x" .. take) or e.base })
					total += take
				end
			end
			if #plan >= TRADE_SLOTS - slotsUsed then break end
		end
		if #plan == 0 then
            if slotsUsed > 0 then addSucceededSerial = st.serial end
			flash("Tidak ada item yang bisa ditambahkan", 3, theme("orange"))
			return
		end

		busy = true
		if ui.btn then ui.btn:SetEnabled(false) end
		local failSeq = st.failSeq
		local serial = st.serial
		local n = #plan
		Hub.Spawn(function()
			local added, stop = 0, nil
			for i, e in ipairs(plan) do
				if not Hub.IsAlive() then
					busy = false
					return
				end
				if not st.open or st.serial ~= serial or st.ready or Hub.cfg.tradeReceiveOnly or Hub.state.automationPaused
                    or Hub.cfg.tradePick ~= pick or validKind(Hub.cfg.tradeKind) ~= kind then
					stop = "Trade sudah tertutup"
					break
				end
				if st.failSeq ~= failSeq then
					stop = "Trade gagal: " .. st.failMsg
					break
				end
				Hub.Status("trade", string.format("Menambah %d/%d: %s", i, n, short(e.name, 32)))
				-- hanya "add" (aksi manual di jendela trade); qty hanya untuk egg
				local okP, res
				if isEgg then
					okP, res = Hub.Ask("Trade", "add", "egg", e.key, e.take)
				else
					okP, res = Hub.Ask("Trade", "add", kind, e.key)
				end
				if not okP then
					stop = "Gagal kirim: " .. short(res, 44)
					break
				end
				if type(res) == "table" then
					if res.ok == false then
						stop = "Server menolak: " .. short(Hub.Msg(res, "gagal"), 44)
						break
					end
				elseif type(res) == "string" then
					stop = "Server menolak: " .. short(res, 44)
					break
				elseif res == false then
					stop = "Server menolak tanpa pesan"
					break
				end
				added += e.take
				if st.failSeq ~= failSeq then
                    stop = st.failMsg
                    break
                end
				if i < n then Hub.Wait(0.1) end
			end
			busy = false
			if ui.btn then ui.btn:SetEnabled(not Hub.cfg.tradeReceiveOnly) end
			if stop then
				-- berhenti di penolakan pertama, tanpa retry otomatis
				st.stopAt = os.clock() -- event "failed" utk penolakan ini sudah ditampilkan di sini
				local prefix = (added > 0) and ("Berhenti (" .. added .. " masuk): ") or ""
				flash(prefix .. stop, 5, theme("red"))
			else
				addSucceededSerial = serial
                flash("Selesai: " .. added .. " item masuk tawaran", 3, theme("green"))
			end
		end)
	end

	-- bangun ulang opsi "Item" utk jenis sekarang; reset pilihan kalau sudah tidak ada
	local function refresh()
		if not (ui.item and ui.kind) then return end
		local kind = validKind(Hub.cfg.tradeKind)
		local opts = buildOptions(scan(Hub.Data(), kind))
		local pick = Hub.cfg.tradePick
		if type(pick) ~= "string" then pick = "all" end
		local found = false
		for _, o in ipairs(opts) do
			if o.value == pick then
				found = true
				break
			end
		end
		if not found then
			pick = "none"
			if Hub.cfg.tradePick ~= "none" then
				Hub.cfg.tradePick = "none"
				Hub.SaveCfg()
			end
		end
		ui.item:SetOptions(opts, false)
		ui.item:Set(pick, true)
		ui.kind:Set(kind, true)
		local isEgg = (kind == "egg")
		if ui.total then ui.total:SetEnabled(not isEgg) end
		if ui.qty then ui.qty:SetEnabled(isEgg) end
	end

	-- ---------------------------------------------------------- event TradeEv
	local function msgOf(data)
		if type(data) == "table" then
			local m = data.msg or data.reason or data.err
			return tostring((m ~= nil and m ~= "") and m or "tidak diketahui")
		end
		return tostring((data ~= nil and data ~= "") and data or "tidak diketahui")
	end


    -- Auto receive uses the normal request and ready actions. No add action here.
    local function offerCount(offer)
        if type(offer) ~= "table" then return nil end
        local total = 0
        for key, value in pairs(offer) do
            if key == "gear" or key == "pets" or key == "chars" or key == "eggs" then
                if type(value) ~= "table" then return nil end
                total += #entries(value)
            elseif value ~= false and value ~= nil and value ~= 0 and value ~= "" then
                return nil -- Unrecognized assets must never be accepted automatically.
            end
        end
        return total
    end

    local function autoReady()
        if not Hub.cfg.tradeReceiveOnly or not st.open or not st.known or busy
            or st.autoBusy or st.ready or st.readySent then return end
        local outgoing, incoming = offerCount(st.you), offerCount(st.them)
        if outgoing ~= 0 or not incoming or incoming < 1 then return end
        st.autoBusy, st.readySent = true, true
        local serial = st.serial
        Hub.Spawn(function()
            if Hub.IsAlive() and st.serial == serial and st.open and Hub.cfg.tradeReceiveOnly
                and offerCount(st.you) == 0 and not st.ready then
                local ok, res = Hub.Ask("Trade", "ready", true)
                if not ok or res == false or (type(res) == "table" and res.ok == false) then
                    flash("READY gagal, periksa jendela trade", 4, theme("orange"))
                end
            end
            if st.serial == serial then st.autoBusy = false end
        end)
    end

	local function onTradeEv(kind, data)
		local isTbl = (type(data) == "table")
        if kind == "open" or kind == "closed" or kind == "done" then
            st.serial += 1
            st.failSeq, st.stopAt = 0, 0
            if kind == "done" then nextAsk = os.clock() + 2 end
            st.known, st.them, st.autoBusy, st.readySent = false, nil, false, false
        end
		if kind == "open" or kind == "update" then
			-- bentuk normal: data.you; fallback kalau isinya tawaran langsung di data
			local got, you = false, {}
			if isTbl then
				if type(data.you) == "table" then
					you, got = data.you, true
				elseif type(data.gear) == "table" or type(data.pets) == "table"
					or type(data.chars) == "table" or type(data.eggs) == "table" then
					you, got = data, true
				end
			end
			if kind == "update" and st.ready and isTbl and data.youReady == false then st.readySent = false end
            st.open = true
            if isTbl and type(data.you) == "table" then st.known = true end
            if isTbl and type(data.them) == "table" then st.them = data.them end
			if got or kind == "open" then st.you = you end -- update tanpa isi: simpan isi lama
			st.ready = isTbl and data.youReady == true
			if isTbl and data.partner ~= nil then st.partner = tostring(data.partner) end
            if isTbl and data.partnerId ~= nil then st.partnerId = tonumber(data.partnerId) end
		elseif kind == "closed" or kind == "done" then
			st.open = false
			st.you = {}
			st.ready = false
			if ui.item then refresh() end -- stok bisa berubah setelah trade selesai
		elseif kind == "failed" then
			st.failSeq += 1
			st.failMsg = short(msgOf(data), 60)
            if st.failMsg:lower():find("room",1,true) and st.failMsg:lower():find("bag",1,true) then
                if Hub.cfg.tradeSendOn then Hub.SetFlag("tradeSendOn",false) end
                Hub.Status("tradeSend", "Tas penerima tidak muat batch ini - kosongkan ruang lalu nyalakan Auto kirim")
            end
			-- bulk add sendiri sudah menampilkan penolakannya; jangan dobel
			if not busy and os.clock() - st.stopAt > 1.5 then
				toast("Trade gagal: " .. st.failMsg, theme("red"), 3.5)
			end
		elseif kind == "request" then
            if Hub.cfg.tradeReceiveOnly and not st.open and not busy and not st.autoBusy
                and isTbl and type(data.fromId) == "number" then
                st.autoBusy = true
                local serial = st.serial
                Hub.Spawn(function()
                    if Hub.IsAlive() and st.serial == serial and Hub.cfg.tradeReceiveOnly and not st.open then
                        local ok, res = Hub.Ask("Trade", "yes", data.fromId)
                        if not ok or res == false or (type(res) == "table" and res.ok == false) then
                            flash("Tidak bisa menerima permintaan trade", 3, theme("orange"))
                        end
                    end
                    if st.serial == serial then st.autoBusy = false end
                end)
            elseif not busy then
				local from = (isTbl and data.from ~= nil) and tostring(data.from) or "?"
				toast("Mintaan trade dari " .. short(from, 20) .. " - jawab di jendela game", theme("cyan"), 4)
			end
		end
		autoReady()
		render()
	end

	Hub.Worker({flag="tradeReceiveOnly",key="tradeReceive",idleWait=5,step=function() autoReady() return 2 end})
    Hub.TradeSync = function(view) onTradeEv("open",view) end
    Hub.TradeState = st

	local function connectEv(ev)
		Hub.Conn(ev.OnClientEvent, onTradeEv)
	end

	local function isRemoteEvent(inst)
		local ok, yes = pcall(function() return inst ~= nil and inst:IsA("RemoteEvent") end)
		return ok and yes == true
	end

	local function findEv()
		local folder = Hub.RemotesFolder -- ReplicatedStorage.Remotes
		if not folder then return nil end
		local ok, inst = pcall(function() return folder:FindFirstChild("TradeEv") end)
		if ok and isRemoteEvent(inst) then return inst end
		return nil
	end

	local ev = findEv()
	if ev then
		connectEv(ev)
	else
		-- belum ada: tunggu di thread lain (tidak menahan load)
		Hub.Spawn(function()
			local folder = Hub.RemotesFolder
			if not folder then return end
			local ok, inst = pcall(function() return folder:WaitForChild("TradeEv", 20) end)
			if ok and isRemoteEvent(inst) then connectEv(inst) end
		end)
	end

	-- Destination list follows server membership and keeps the selected UserId.
    local function targetOptions()
        local opts = {{label="Pilih player tujuan",value="none"}}
        for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
            if p ~= Hub.Player then table.insert(opts,{label=p.DisplayName .. " (@" .. p.Name .. ")",value=tostring(p.UserId)}) end
        end
        if ui.target then
            ui.target:SetOptions(opts,false)
            ui.target:Set(Hub.cfg.tradeTarget,true)
        end
        return opts
    end
    Hub.Conn(game:GetService("Players").PlayerAdded,targetOptions)
    Hub.Conn(game:GetService("Players").PlayerRemoving,function() task.defer(targetOptions) end)
    local sentSerial = -1
    Hub.Worker({flag="tradeSendOn",key="tradeSend",idleWait=5,step=function(ctx)
        if Hub.cfg.tradeReceiveOnly then ctx.Off("Matikan Terima saja sebelum mengirim") return 5 end
        local id = tonumber(Hub.cfg.tradeTarget)
        local target = id and game:GetService("Players"):GetPlayerByUserId(id)
        if not target or target == Hub.Player then ctx.Status("Player tujuan tidak ada di server") return 10 end
        if Hub.cfg.tradePick == "none" then ctx.Off("Pilih nama item / rarity dulu") return 5 end
        if not st.open then
            local available = false
            for _, e in ipairs(scan(Hub.Data(),validKind(Hub.cfg.tradeKind))) do
                if Hub.cfg.tradePick == "all" or e.pick == Hub.cfg.tradePick
                    or (Hub.cfg.tradeKind == "gear" and Hub.cfg.tradePick == "rarity:" .. tostring(e.s1)) then available = true break end
            end
            if not available then ctx.Off("Selesai - semua item pilihan sudah dikirim") return 5 end
            if os.clock() < nextAsk then return 3 end
            nextAsk = os.clock() + 30
            local ok, res = Hub.Ask("Trade","ask",target.UserId)
            ctx.Status(ok and Hub.Ok(res) and ("Menunggu " .. target.Name) or ("Undangan tertahan - " .. Hub.Msg(res,"gagal")))
            return 3
        end
        if (st.partnerId and st.partnerId ~= target.UserId) or (not st.partnerId and st.partner ~= target.Name) then
            ctx.Status("Trade terbuka dengan player lain, auto kirim ditahan")
            return 3
        end
        if sentSerial ~= st.serial then
            sentSerial = st.serial
            runAdd()
            return 2
        end
        if busy or st.ready then return 2 end
        -- Verify every outgoing asset still belongs to the selected group before READY.
        local selected = {}
        local kind = validKind(Hub.cfg.tradeKind)
        local pick = Hub.cfg.tradePick
        for _, e in ipairs(scan(Hub.Data(),kind)) do
            if pick == "all" or e.pick == pick or (kind == "gear" and pick == "rarity:" .. tostring(e.s1)) then selected[tostring(e.key)] = true end
        end
        local expected = ({gear="gear",pet="pets",char="chars",egg="eggs"})[kind]
        for _, group in ipairs({"gear","pets","chars","eggs"}) do
            for _, e in ipairs(entries(st.you[group])) do
                if group ~= expected or not selected[tostring(e.id)] then ctx.Off("Tawaran berisi item di luar pilihan, periksa dulu") return 5 end
            end
        end
        if addSucceededSerial ~= st.serial then ctx.Off("Penambahan belum berhasil, auto kirim ditahan") return 5 end
        local group = ({gear="gear",pet="pets",char="chars",egg="eggs"})[validKind(Hub.cfg.tradeKind)]
        if #entries(st.you[group]) == 0 then ctx.Off("Tidak ada item cocok dalam tawaran") return 5 end
        if st.failSeq > 0 and st.stopAt > 0 then ctx.Off("Auto kirim berhenti setelah penolakan server") return 5 end
        if not st.readySent then
            st.readySent = true
            local ok, res = Hub.Ask("Trade","ready",true)
            if not ok or not Hub.Ok(res) then
                ctx.Off("READY ditolak - " .. Hub.Msg(res,"gagal"))
            else
                ctx.Status("READY - menunggu player tujuan")
            end
        end
        return 2
    end})
    -- -------------------------------------------------------------- halaman
	Hub.RegisterPage({
		id = "trade",
		name = "Trade",
		order = 87,
		build = function(page)
			page:Section("Terima otomatis")
            page:Toggle({
                title = "Terima saja",
                desc = "Terima undangan dan READY otomatis saat tawaranmu kosong dan lawan memasukkan item.",
                value = Hub.cfg.tradeReceiveOnly == true,
                onChange = function(v)
                    Hub.cfg.tradeReceiveOnly = v == true
                    Hub.SaveCfg()
                    if ui.btn then ui.btn:SetEnabled(not v and not busy) end
                    autoReady()
                end,
            })
            page:Section("Kirim otomatis")
            ui.target = page:Choice({title="Player tujuan",desc="Tetap ke UserId yang dipilih. Jika keluar server, pengiriman menunggu.",options=targetOptions(),value=Hub.cfg.tradeTarget,onChange=function(v)
                if st.open or busy then
                    ui.target:Set(Hub.cfg.tradeTarget,true)
                    toast("Tutup trade dulu sebelum mengganti tujuan",theme("orange"),3)
                    return
                end
                Hub.cfg.tradeTarget=v
                Hub.SetFlag("tradeSendOn",false)
                nextAsk=0
                Hub.SaveCfg()
            end})
            Hub.BindFlag(page,"tradeSendOn",{title="Auto kirim",desc="Undang player tujuan, tambah semua item sesuai pilihan, lalu READY. Pilih tujuan dan item sebelum menyalakan."})
            Hub.BindStatus("tradeSend",page:Status())
            page:Section("Tambah item ke trade")
			Hub.BindStatus("trade", page:Status())
			ui.kind = page:Choice({
				title = "Jenis Item",
				desc = "Jenis yang mau dikirim lewat trade.",
				options = KIND_OPTS,
				value = validKind(Hub.cfg.tradeKind),
				onChange = function(v)
					Hub.SetFlag("tradeSendOn",false)
                    Hub.cfg.tradeKind = validKind(v)
					Hub.SaveCfg()
					refresh()
				end,
			})
			ui.item = page:Choice({
				title = "Nama item / rarity",
				desc = "Pilih nama gear untuk semua rating, atau rarity untuk seluruh gear rarity itu.",
				options = { { label = "Semua", value = "all" } },
				value = "all",
				onChange = function(v)
					Hub.SetFlag("tradeSendOn",false)
                    Hub.cfg.tradePick = (type(v) == "string") and v or "all"
					Hub.SaveCfg()
				end,
			})
			ui.btn = page:Button({
				title = "Tambah ke Trade",
				desc = "Masukkan pilihan di atas ke tawaran trade yang sedang terbuka.",
				text = "TAMBAH KE TRADE",
				color = theme("green"),
				onClick = runAdd,
			})
			page:Note("Tambah memasukkan semua stok yang cocok ke tawaran. Gear terpakai dan item terikat dilewati. Mode Terima saja mengunci penambahan item. Hitung mundur selesai mengikuti game.")
			ui.btn:SetEnabled(not Hub.cfg.tradeReceiveOnly)
			page:Section("Tawaranmu Saat Ini")
			ui.list = page:List({ max = 30 })
			refresh()
			render()
		end,
	})

	Hub.OnPageOpen(function(id)
		if id == "trade" then
			refresh()
			render()
		end
	end)

	Hub.Status("trade", NO_TRADE)
    if type(shared.APLPendingTradeView) == "table" then
        Hub.TradeSync(shared.APLPendingTradeView)
        shared.APLPendingTradeView = nil
    end
end

-- Mobile AFK controls
do
    Hub.DefCfg("lastPage", "summon")
    Hub.DefCfg("uiAnim", true)
    Hub.DefCfg("uiCompact", false)
    Hub.DefCfg("uiScaleMul", 1)
    Hub.DefCfg("uiGlass", true)
    Hub.LoadCfg()
    local keys = {"rollOn","freePullOn","hatchOn","crestOn","reforgeOn","ahOn","ramenCookOn","ramenEatOn","raidOn","rushOn","claimOn","tavOn","dupeAutoOn","tradeSendOn","tradeReceiveOnly"}
    local paused = nil
    function Hub.ToggleAutomation()
        if paused then
            Hub.state.automationPaused = false
            for k in pairs(paused) do Hub.SetFlag(k, true, true) end
            paused = nil
        else
            paused = {}
            Hub.state.automationPaused = true
            for _,k in ipairs(keys) do
                if Hub.cfg[k] then paused[k] = true end
                Hub.SetFlag(k, false, true)
            end
        end
        Hub.SaveCfg()
        return paused == nil
    end
    function Hub.StopAll()
        Hub.state.automationPaused = true
        paused = nil
        for _,k in ipairs(keys) do Hub.SetFlag(k,false,true) end
        Hub.SaveCfg()
    end
    Hub.Conn(game:GetService("UserInputService").InputBegan,function(input,processed)
        if not processed and Hub.win and input.KeyCode == Enum.KeyCode.RightShift then
            if Hub.win.IsOpen() then Hub.win.Hide() else Hub.win.Open() end
        end
    end)
    Hub.RegisterPage({id="performance",name="Performa",order=95,build=function(page)
        page:Section("AFK HP")
        page:Choice({title="Mode Performa",desc="Batas FPS berlaku saat minimize. Saat menu dibuka, 20 FPS agar tombol nyaman dipakai.",value=Hub.cfg.perfLevel,options=Hub.Perf.LevelOptions(),onChange=function(v)
            Hub.Perf.Apply(v)
            if Hub.win then Hub.Perf.SetInteractive(Hub.win.IsOpen() and not Hub.win.IsMinimized()) end
        end})
        page:Choice({title="Ukuran Menu",value=Hub.cfg.uiScaleMul,options={{label="Otomatis",value=1},{label="Besar",value=1.2}},onChange=function(v)
            Hub.cfg.uiScaleMul=v
            Hub.UI.SetScaleMul(v)
            Hub.SaveCfg()
        end})
        Hub.BindStatus("perf",page:Status())
        Hub.BindStatus("perfMem",page:Status())
        Hub.BindStatus("perfResources",page:Status())
        Hub.BindStatus("afk",page:Status())
        page:Button({title="Hentikan Semua",text="STOP",onClick=Hub.StopAll})
        page:Note("AFK Maksimal menghentikan pembaruan kosmetik, audio, dan melepas referensi gambar HUD. Matikan mode untuk memulihkan gambar. Cache engine masih dapat bertahan. Dukungan batas FPS dan idle bergantung executor perangkat. Tombol ON/PAUSE di bilah kecil menjeda dan melanjutkan fitur yang aktif.")
    end})
end

do
	local UI, Perf = Hub.UI, Hub.Perf
	local win = UI.CreateWindow({
		title = "Anime Pixel Legends",
		pages = Hub.PageList(),
		build = function(id, page)
			local def = Hub._pages[id]
			if not (def and def.builds) then return end
			-- satu tab bisa dibangun beberapa bagian skrip, berurutan menurut pendaftaran
			for _, fn in ipairs(def.builds) do
				local ok, err = xpcall(fn, debug.traceback, page)
				if not ok then
					warn("[APLHub] halaman " .. tostring(id) .. ": " .. tostring(err))
					page:Note("Bagian halaman gagal dibangun: " .. tostring(err):sub(1, 120))
				end
			end
		end,
		onShow = function(id)
			Hub.cfg.lastPage = id
			for _, fn in ipairs(Hub._pageOpen) do
				pcall(fn, id)
			end
		end,
		onClose = function()
			Hub.SaveCfg()
			Hub.Cleanup()
		end,
	})
	Hub.win = win
	shared.APLHub = Hub -- handle diagnosis (baca cfg/state/log dari luar)

	UI.SetAnimations(Hub.cfg.uiAnim ~= false)
	UI.SetCompact(Hub.cfg.uiCompact == true)
	UI.SetScaleMul(tonumber(Hub.cfg.uiScaleMul) or 1)
	UI.SetGlass(Hub.cfg.uiGlass ~= false)
	Perf.Apply(math.floor(tonumber(Hub.cfg.perfLevel) or 0))
	win.Show(Hub.cfg.lastPage or "summon")
    Perf.SetInteractive(true)

	print(string.format("[APLHub] v%s loaded token=%d", Hub.VERSION, Hub.TOKEN))
end
