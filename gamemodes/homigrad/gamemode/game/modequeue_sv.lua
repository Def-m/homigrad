-- Admin game mode queue + force mode (Z-City F6 menu style)

util.AddNetworkString("hg_mq_request")
util.AddNetworkString("hg_mq_open")
util.AddNetworkString("hg_mq_apply")
util.AddNetworkString("hg_mq_force")
util.AddNetworkString("hg_mq_changed")
util.AddNetworkString("hg_admin_open")
util.AddNetworkString("hg_admin_endround")

hg = hg or {}
hg.ModeQueue = hg.ModeQueue or {}
hg.ForceMode = hg.ForceMode or ""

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

-- Kept for the round system's random pick: random rounds only use LevelList modes
function hg.IsModeInRotation(name)
	return table.HasValue(LevelList or {}, name)
end

function hg.GetRandomPool()
	return LevelList
end

-- Called from StartRound. Returns true if the force mode / queue decided the next mode.
function hg.ModeQueueAdvance()
	if hg.ForceMode ~= "" and IsMode(hg.ForceMode) then
		SetActiveNextRound(hg.ForceMode)
		return true
	end

	local q = hg.ModeQueue

	if q[1] and q[1] == roundActiveName then table.remove(q, 1) end
	while q[1] and not IsMode(q[1]) do table.remove(q, 1) end

	if q[1] then
		SetActiveNextRound(q[1])
		return true
	end

	return false
end

local function SendState(ply, open)
	local modes = hg.GetAllModes()

	net.Start("hg_mq_open")
		net.WriteBool(open == true)

		net.WriteUInt(#modes, 8)
		for _, name in ipairs(modes) do
			net.WriteString(name)
			net.WriteString(tostring(_G[name].Name))
		end

		net.WriteUInt(#hg.ModeQueue, 8)
		for _, name in ipairs(hg.ModeQueue) do net.WriteString(name) end

		net.WriteString(hg.ForceMode or "")
		net.WriteString(roundActiveName or "")
		net.WriteString(roundActiveNameNext or "")
	net.Send(ply)
end

hg.ModeQueueSendOpen = function(ply) SendState(ply, true) end

local function NotifyAdmins(changer)
	local admins = {}
	for _, p in player.Iterator() do
		if IsAdm(p) and p ~= changer then admins[#admins + 1] = p end
	end
	if #admins == 0 then return end

	net.Start("hg_mq_changed")
		net.WriteString(changer:Nick())
	net.Send(admins)
end

net.Receive("hg_mq_request", function(len, ply)
	if not IsAdm(ply) then return end
	SendState(ply, net.ReadBool())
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

	if hg.ForceMode == "" and queue[1] then
		SetActiveNextRound(queue[1])
	end

	print("[HG Admin] " .. ply:Nick() .. " set the game mode queue: " .. (#queue > 0 and table.concat(queue, ", ") or "(empty)"))

	NotifyAdmins(ply)
	SendState(ply, false)
end)

net.Receive("hg_mq_force", function(len, ply)
	if not IsAdm(ply) then return end

	local name = net.ReadString()
	if name ~= "" and not IsMode(name) then return end

	hg.ForceMode = name

	if name ~= "" then
		SetActiveNextRound(name)
		print("[HG Admin] " .. ply:Nick() .. " forced game mode: " .. name)
	else
		if hg.ModeQueue[1] then SetActiveNextRound(hg.ModeQueue[1]) end
		print("[HG Admin] " .. ply:Nick() .. " removed the forced game mode")
	end

	NotifyAdmins(ply)
	SendState(ply, false)
end)

net.Receive("hg_admin_endround", function(len, ply)
	if not IsAdm(ply) then return end
	if (ply.hg_endNext or 0) > CurTime() then return end
	ply.hg_endNext = CurTime() + 3

	print("[HG Admin] " .. ply:Nick() .. " ended the round")
	EndRound()
end)

COMMANDS.modequeue = {function(ply)
	if IsAdm(ply) then SendState(ply, true) end
end, 2}

COMMANDS.adminpanel = {function(ply)
	if not IsAdm(ply) then return end

	net.Start("hg_admin_open")
	net.Send(ply)
end, 2}
