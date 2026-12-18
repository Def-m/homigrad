-- Admin game mode queue + random rotation toggles (ZCity-style)

util.AddNetworkString("hg_mq_request")
util.AddNetworkString("hg_mq_open")
util.AddNetworkString("hg_mq_apply")
util.AddNetworkString("hg_mq_rotation")
util.AddNetworkString("hg_admin_open")
util.AddNetworkString("hg_admin_endround")

hg = hg or {}
hg.ModeQueue = hg.ModeQueue or {}

local ROT_FILE = "homigrad_moderotation.json"
hg.ModeRotation = hg.ModeRotation or util.JSONToTable(file.Read(ROT_FILE, "DATA") or "") or {}

local MAX_QUEUE = 64

local function IsAdm(ply)
	return IsValid(ply) and ply:IsPlayer() and ply:IsAdmin()
end

local function IsMode(name)
	local t = _G[name]
	return istable(t) and t.Name ~= nil
end

-- Every playable mode: LevelList first, then any other mode folder that registered a table (e.g. riot)
local allModesCache
function hg.GetAllModes()
	if allModesCache then return allModesCache end

	local seen, list, extra = {}, {}, {}

	for _, name in ipairs(LevelList or {}) do
		if not seen[name] and IsMode(name) then
			seen[name] = true
			list[#list + 1] = name
		end
	end

	local _, dirs = file.Find("homigrad/gamemode/game/levels/*", "LUA")
	for _, dir in ipairs(dirs or {}) do
		if not seen[dir] and IsMode(dir) then
			seen[dir] = true
			extra[#extra + 1] = dir
		end
	end

	table.sort(extra)
	for _, name in ipairs(extra) do list[#list + 1] = name end

	allModesCache = list
	return list
end

function hg.IsModeInRotation(name)
	local v = hg.ModeRotation[name]
	if v ~= nil then return v end

	return table.HasValue(LevelList or {}, name)
end

function hg.GetRandomPool()
	local pool = {}

	for _, name in ipairs(hg.GetAllModes()) do
		if hg.IsModeInRotation(name) then pool[#pool + 1] = name end
	end

	return pool
end

-- Called from StartRound. Returns true if the queue decided the next mode.
function hg.ModeQueueAdvance()
	local q = hg.ModeQueue

	if q[1] and q[1] == roundActiveName then table.remove(q, 1) end
	while q[1] and not IsMode(q[1]) do table.remove(q, 1) end

	if q[1] then
		SetActiveNextRound(q[1])
		return true
	end

	return false
end

local function SendOpen(ply)
	local modes = hg.GetAllModes()

	net.Start("hg_mq_open")
		net.WriteUInt(#modes, 8)
		for _, name in ipairs(modes) do
			net.WriteString(name)
			net.WriteString(tostring(_G[name].Name))
			net.WriteBool(hg.IsModeInRotation(name))
		end

		net.WriteUInt(#hg.ModeQueue, 8)
		for _, name in ipairs(hg.ModeQueue) do net.WriteString(name) end

		net.WriteString(roundActiveName or "")
		net.WriteString(roundActiveNameNext or "")
	net.Send(ply)
end

hg.ModeQueueSendOpen = SendOpen

net.Receive("hg_mq_request", function(len, ply)
	if not IsAdm(ply) then return end
	SendOpen(ply)
end)

net.Receive("hg_mq_apply", function(len, ply)
	if not IsAdm(ply) then return end
	if (ply.hg_mqNext or 0) > CurTime() then return end
	ply.hg_mqNext = CurTime() + 0.5

	local count = math.min(net.ReadUInt(8), MAX_QUEUE)
	local queue = {}

	for i = 1, count do
		local name = net.ReadString()
		if IsMode(name) then queue[#queue + 1] = name end
	end

	hg.ModeQueue = queue

	if queue[1] then
		SetActiveNextRound(queue[1])
		PrintMessage(HUD_PRINTTALK, ply:Nick() .. " set the game mode queue (" .. #queue .. " rounds). Next: " .. tostring(_G[queue[1]].Name))
	else
		PrintMessage(HUD_PRINTTALK, ply:Nick() .. " cleared the game mode queue.")
	end

	SendOpen(ply)
end)

net.Receive("hg_mq_rotation", function(len, ply)
	if not IsAdm(ply) then return end

	local name = net.ReadString()
	local enabled = net.ReadBool()
	if not IsMode(name) then return end

	hg.ModeRotation[name] = enabled
	file.Write(ROT_FILE, util.TableToJSON(hg.ModeRotation))

	print("[HG Admin] " .. ply:Nick() .. " " .. (enabled and "added " or "removed ") .. name .. (enabled and " to" or " from") .. " random rotation")
end)

net.Receive("hg_admin_endround", function(len, ply)
	if not IsAdm(ply) then return end
	if (ply.hg_endNext or 0) > CurTime() then return end
	ply.hg_endNext = CurTime() + 3

	PrintMessage(HUD_PRINTTALK, ply:Nick() .. " ended the round.")
	EndRound()
end)

COMMANDS.modequeue = {function(ply)
	if IsAdm(ply) then SendOpen(ply) end
end, 2}

COMMANDS.adminpanel = {function(ply)
	if not IsAdm(ply) then return end

	net.Start("hg_admin_open")
	net.Send(ply)
end, 2}
