-- Karma system (modelled on Chudmorse / Z-City's karma)
-- Karma: 0..1000, everyone starts at 1000, saved per player and carried across rounds and maps.
-- Wrongful damage (as decided by homigrad's GuiltLogic in guilt_sv.lua) costs karma, victims get
-- some back, players can forgive, karma slowly regenerates, and hitting 0 karma KICKS you.
--
-- Guilt % is separate (guilt_sv.lua): it resets every round and gives a guilt kill at 100%.

hg = hg or {}
hg.Karma = hg.Karma or {}
local K = hg.Karma

K.Max = 1000
K.Default = 1000
K.MaxLossPerVictim = 100       -- killing an innocent costs 100 karma
K.MaxLossPerVictimForce = 200  -- police/SWAT killing an innocent costs 200 karma
K.MaxVictimCompensation = 150  -- most karma a victim can get back per round
K.RegenInterval = 120          -- seconds between passive karma regen ticks
K.RegenBase = 5                -- karma per regen tick (clean rounds raise it up to 2x)
K.LowWarning = 350             -- warn on spawn below this

local cvEnabled = CreateConVar("hg_karma_enabled", "1", FCVAR_ARCHIVE, "Enable the karma system", 0, 1)
local cvKick = CreateConVar("hg_karma_kick", "1", FCVAR_ARCHIVE, "Kick players whose karma drops to 0", 0, 1)
local cvKickReset = CreateConVar("hg_karma_kick_reset", "500", FCVAR_ARCHIVE, "Karma a kicked player comes back with", 1, 1000)
local cvKickAdmins = CreateConVar("hg_karma_kick_admins", "0", FCVAR_ARCHIVE, "Also kick admins when they hit 0 karma", 0, 1)

util.AddNetworkString("hg_karma_forgive_menu")
util.AddNetworkString("hg_karma_forgive")
util.AddNetworkString("hg_karma_get")

K.Done = K.Done or {}          -- K.Done[victim][attacker] = karma attacker lost for hurting victim this round
K.Returned = K.Returned or {}  -- self-defence karma already given back
K.Received = K.Received or {}  -- compensation each victim got this round
K.RoundHarm = K.RoundHarm or {} -- karma each player lost this round (marks RDMers)

local function IsAdm(ply) return IsValid(ply) and ply:IsAdmin() end

-------------------------------------------------------------------------------
-- Storage
-------------------------------------------------------------------------------

-- New key for the 1000 scale, so everyone starts fresh at 1000
-- (the old 0-120 values under "hg_karma" are ignored)
local PDATA_KEY = "hg_karma1000"

function K.Get(ply)
	return ply.Karma or K.Default
end

function K.Set(ply, value, save)
	value = math.Clamp(tonumber(value) or K.Default, 0, K.Max)
	ply.Karma = value
	ply:SetNWFloat("Karma", value)

	if save then ply:SetPData(PDATA_KEY, value) end
end

function K.Save(ply)
	if ply.Karma then ply:SetPData(PDATA_KEY, ply.Karma) end
end

function K.UpdateScoreboard(ply)
	ply:SetNWInt("ScoreboardKarma", math.Round(K.Get(ply)))
end

hook.Add("PlayerInitialSpawn", "hg_karma_load", function(ply)
	local saved = tonumber(ply:GetPData(PDATA_KEY, K.Default)) or K.Default
	K.Set(ply, saved)
	K.UpdateScoreboard(ply)
	ply.KarmaGain = 1
end)

hook.Add("PlayerDisconnected", "hg_karma_save", function(ply)
	K.Save(ply)
end)

hook.Add("ShutDown", "hg_karma_save", function()
	for _, ply in player.Iterator() do K.Save(ply) end
end)

-------------------------------------------------------------------------------
-- Hitting 0: kick
-------------------------------------------------------------------------------

local function KarmaKick(ply)
	if not cvKick:GetBool() then
		ply:ChatPrint("Your karma hit 0. (Not kicked: hg_karma_kick is 0.)")
		return
	end

	if IsAdm(ply) and not cvKickAdmins:GetBool() then
		ply:ChatPrint("Your karma hit 0. (Not kicked: you're an admin and hg_karma_kick_admins is 0.)")
		return
	end

	-- Come back with some karma so they don't get kicked again on their first mistake
	K.Set(ply, cvKickReset:GetFloat(), true)
	K.UpdateScoreboard(ply)

	local name = ply:Name()

	-- Next tick so we're not kicking them in the middle of a damage hook
	timer.Simple(0, function()
		local msg = "[KARMA] " .. name .. " was kicked for having 0 karma."
		if ULib then
			RunConsoleCommand("ulx","tsay",":<clr:red>" .. msg)
		else
			PrintMessage(HUD_PRINTTALK, msg)
		end

		if IsValid(ply) then ply:Kick("Your karma hit 0. Stop hurting innocent players.") end
	end)
end

-------------------------------------------------------------------------------
-- Karma loss
-------------------------------------------------------------------------------

-- Called from GuiltLogic whenever damage counts as wrongful
hook.Add("HG_GuiltAdded", "hg_karma", function(att, victim, guiltAdd, dmgInfo, isShove)
	if not cvEnabled:GetBool() then return end
	if not IsValid(att) or not att:IsPlayer() or not IsValid(victim) or not victim:IsPlayer() then return end
	if att == victim or guiltAdd <= 0 then return end

	-- Hurting someone who has been RDMing this round is fair game
	if (K.RoundHarm[victim] or 0) > 0 and not att.isContr then return end

	-- Shoving/ragdoll bumps add guilt but never cost karma
	if isShove then return end

	K.Done[victim] = K.Done[victim] or {}
	K.Returned[att] = K.Returned[att] or {}

	local maxLoss = att.isContr and K.MaxLossPerVictimForce or K.MaxLossPerVictim
	local done = K.Done[victim][att] or 0

	-- guilt per victim caps at 50 (a full kill), so scale it onto the karma cap:
	-- a kill costs exactly maxLoss, partial damage costs a share of it
	local loss = math.Clamp(guiltAdd / 50 * maxLoss, 0, math.max(maxLoss - done, 0))

	-- Self-defence: if the victim had already hurt the attacker, give back half of that
	local hurtByVictim = K.Done[att] and K.Done[att][victim] or 0
	local ret = math.max(hurtByVictim * 0.5 - (K.Returned[att][victim] or 0), 0)
	K.Returned[att][victim] = (K.Returned[att][victim] or 0) + ret

	if loss <= 0 and ret <= 0 then return end

	K.Done[victim][att] = done + loss
	K.RoundHarm[att] = (K.RoundHarm[att] or 0) + loss

	-- Victim compensation
	if loss > 0 then
		local got = K.Received[victim] or 0
		local comp = math.Clamp(loss * 0.5, 0, math.max(K.MaxVictimCompensation - got, 0))
		K.Received[victim] = got + comp
		K.Set(victim, K.Get(victim) + comp)
	end

	local new = K.Get(att) - loss + ret
	K.Set(att, new)

	if new <= 0 then KarmaKick(att) end
end)

-------------------------------------------------------------------------------
-- Rounds, regen, messages
-------------------------------------------------------------------------------

hook.Add("HomigradStartRound", "hg_karma", function()
	for _, ply in player.Iterator() do
		-- Clean round (no karma lost) speeds up regen, like Z-City
		if (K.RoundHarm[ply] or 0) <= 0 then
			ply.KarmaGain = math.Clamp((ply.KarmaGain or 1) + 0.25, 1, 2)
		else
			ply.KarmaGain = 1
		end

		K.UpdateScoreboard(ply)
		K.Save(ply)
	end

	K.Done = {}
	K.Returned = {}
	K.Received = {}
	K.RoundHarm = {}
end)

-- Own timer (not the shared "Player Think" hook) so other hooks erroring can't stop regen
timer.Create("hg_karma_regen", K.RegenInterval, 0, function()
	if not cvEnabled:GetBool() then return end

	for _, ply in player.Iterator() do
		if ply.Karma and ply.Karma < K.Max then
			K.Set(ply, ply.Karma + K.RegenBase * (ply.KarmaGain or 1))
		end
	end
end)

hook.Add("PlayerSpawn", "hg_karma_msg", function(ply)
	if PLYSPAWN_OVERRIDE or not cvEnabled:GetBool() or not ply.Karma then return end

	local k = math.Round(K.Get(ply))
	ply:ChatPrint("Your karma is " .. k .. "/" .. K.Max)

	if k < K.LowWarning then
		ply:ChatPrint("Your karma is low. Stop hurting innocent players or you will be kicked at 0.")
	end
end)

-------------------------------------------------------------------------------
-- Forgiveness (dead players press F)
-------------------------------------------------------------------------------

local function SendForgiveMenu(ply)
	local list = {}
	for att, amount in pairs(K.Done[ply] or {}) do
		if IsValid(att) and amount > 0.01 then list[#list + 1] = {att, amount} end
	end

	net.Start("hg_karma_forgive_menu")
		net.WriteUInt(#list, 8)
		for _, v in ipairs(list) do
			net.WriteEntity(v[1])
			net.WriteFloat(v[2])
		end
	net.Send(ply)
end

net.Receive("hg_karma_forgive_menu", function(len, ply)
	if ply:Alive() and ply:Team() ~= 1002 then return end
	SendForgiveMenu(ply)
end)

net.Receive("hg_karma_forgive", function(len, ply)
	local att = net.ReadEntity()
	if not IsValid(att) or not att:IsPlayer() then return end

	local amount = K.Done[ply] and K.Done[ply][att]
	if not amount or amount <= 0 then return end

	K.Set(att, K.Get(att) + amount)
	K.Done[ply][att] = 0
	K.RoundHarm[att] = math.max((K.RoundHarm[att] or 0) - amount, 0)

	-- Forgiving also takes back the guilt % they got for hurting you (guilt_sv.lua)
	if hg.GuiltForgive then hg.GuiltForgive(att, ply) end

	att:ChatPrint(ply:Name() .. " has forgiven you. You got back " .. math.Round(amount) .. " karma and the guilt for it.")
	ply:ChatPrint("You forgave " .. att:Name() .. ".")

	SendForgiveMenu(ply)
end)

-------------------------------------------------------------------------------
-- Admin
-------------------------------------------------------------------------------

net.Receive("hg_karma_get", function(len, ply)
	if not IsAdm(ply) then return end

	local list = {}
	for _, p in player.Iterator() do list[#list + 1] = {p:Name(), K.Get(p), hg.GuiltGet and hg.GuiltGet(p) or 0} end

	net.Start("hg_karma_get")
		net.WriteUInt(#list, 8)
		for _, v in ipairs(list) do
			net.WriteString(v[1])
			net.WriteFloat(v[2])
			net.WriteFloat(v[3])
		end
	net.Send(ply)
end)

-- hg_setkarma <name> <value>   or   hg_setkarma <value> (yourself)
concommand.Add("hg_setkarma", function(ply, cmd, args)
	if IsValid(ply) and not ply:IsAdmin() then return end

	local target = #args > 1 and player.GetListByName(args[1])[1] or ply
	local value = tonumber(#args > 1 and args[2] or args[1])
	if not IsValid(target) or not value then return end

	K.Set(target, value, true)
	K.UpdateScoreboard(target)

	local msg = "Set " .. target:Name() .. "'s karma to " .. math.Round(K.Get(target))
	if IsValid(ply) then ply:ChatPrint(msg) else print(msg) end
end)

COMMANDS.karma = {function(ply, args)
	if args[1] and ply:IsAdmin() then
		for _, p in pairs(player.GetListByName(args[1]) or {}) do
			ply:ChatPrint(p:Name() .. "'s karma is " .. math.Round(K.Get(p)) .. "/" .. K.Max)
		end
		return
	end

	ply:ChatPrint("Your karma is " .. math.Round(K.Get(ply)) .. "/" .. K.Max)
end, 0}

-- !addkarma / !setkarma are ULX commands (karma_ulx_sh.lua), so they show up in the ULX menu
