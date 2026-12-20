-- Karma system (modelled on Chudmorse / Z-City's guilt + karma)
-- Karma: 0..120, starts at 100, saved per player. Wrongful damage (as decided by homigrad's
-- GuiltLogic) costs karma, victims get some back, players can forgive, karma slowly regenerates,
-- and hitting 0 karma gets you a random guilt kill (guiltkills_sv.lua).
-- Karma IS guilt: the scoreboard "Guilt" column shows this number.

hg = hg or {}
hg.Karma = hg.Karma or {}
local K = hg.Karma

K.Max = 120
K.Default = 100
K.MaxLossPerVictim = 20       -- killing an innocent costs 20 karma
K.MaxLossPerVictimForce = 40  -- police/SWAT killing an innocent costs 40 karma
K.MaxVictimCompensation = 30  -- most karma a victim can get back per round
K.RegenInterval = 120         -- seconds between passive karma regen ticks
K.PunishBanCount = 3          -- guilt punishments on one map before a ban
K.PunishBanMinutes = 60       -- ban length

-- guilt punishments per SteamID on the current map (Lua reloads on map change, which resets this)
K.MapPunishments = K.MapPunishments or {}

local cvEnabled = CreateConVar("hg_karma_enabled", "1", FCVAR_ARCHIVE, "Enable the karma system", 0, 1)
local cvBan = CreateConVar("hg_karma_ban", "1", FCVAR_ARCHIVE, "Guilt-kill players whose karma drops to 0", 0, 1)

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

local PDATA_KEY = "hg_karma"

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
	ply.KarmaGain = 0.75
end)

hook.Add("PlayerDisconnected", "hg_karma_save", function(ply)
	K.Save(ply)
end)

hook.Add("ShutDown", "hg_karma_save", function()
	for _, ply in player.Iterator() do K.Save(ply) end
end)

-------------------------------------------------------------------------------
-- Karma loss
-------------------------------------------------------------------------------

-- Hitting 0: instead of a kick/ban you die with a random guilt kill (guiltkills_sv.lua)
local cvReset = CreateConVar("hg_karma_punish_reset", "50", FCVAR_ARCHIVE, "Karma you get back after the guilt kill at 0", 1, 120)
local cvPunishAdmins = CreateConVar("hg_karma_punish_admins", "1", FCVAR_ARCHIVE, "Also guilt-kill admins when they hit 0", 0, 1)

local function KarmaBan(ply)
	if not cvBan:GetBool() then
		ply:ChatPrint("Your guilt hit 0. (Not punished: hg_karma_ban is 0.)")
		return
	end

	if IsAdm(ply) and not cvPunishAdmins:GetBool() then
		ply:ChatPrint("Your guilt hit 0. (Not punished: you're an admin and hg_karma_punish_admins is 0.)")
		return
	end

	-- Back up a bit so the next hit doesn't instantly kill them again
	K.Set(ply, cvReset:GetFloat(), true)
	K.UpdateScoreboard(ply)

	local name = ply:Name()

	-- 3 guilt punishments on the same map (until the map changes after the map vote) = 1 hour ban.
	-- Counted by SteamID so reconnecting doesn't reset it.
	local sid = ply:SteamID()
	K.MapPunishments[sid] = (K.MapPunishments[sid] or 0) + 1
	local count = K.MapPunishments[sid]

	if count >= K.PunishBanCount then
		K.MapPunishments[sid] = 0
		local reason = "Guilt punished " .. count .. " times this map"

		timer.Simple(0, function()
			local msg = "[GUILT] " .. name .. " was punished by guilt " .. count .. " times this map and has been banned for " .. K.PunishBanMinutes .. " minutes."
			if ULib then
				RunConsoleCommand("ulx","tsay",":<clr:red>" .. msg)
			else
				PrintMessage(HUD_PRINTTALK, msg)
			end

			if ULib and ULib.addBan then
				ULib.addBan(sid, K.PunishBanMinutes, reason, name, "Guilt")
			elseif IsValid(ply) then
				ply:Ban(K.PunishBanMinutes, false)
				ply:Kick(reason)
			end
		end)

		return
	end

	ply:ChatPrint("Guilt punishment " .. count .. "/" .. K.PunishBanCount .. " this map. At " .. K.PunishBanCount .. " you get banned for " .. K.PunishBanMinutes .. " minutes.")

	-- Next tick so we're not killing them in the middle of a damage hook
	timer.Simple(0, function()
		if not IsValid(ply) or not ply:Alive() or ply.GuiltPunishing then return end

		local killName = hg.GuiltPunish and hg.GuiltPunish(ply)
		if not killName then
			ply:Kill()
			killName = "Slay"
		end

		if ULib then
			RunConsoleCommand("ulx","tsay",":<clr:red>[GUILT] " .. name .. " hit 0 guilt. Punishment: " .. killName)
		else
			PrintMessage(HUD_PRINTTALK, "[GUILT] " .. name .. " hit 0 guilt. Punishment: " .. killName)
		end
	end)
end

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

	if new <= 0 then KarmaBan(att) end
end)

-------------------------------------------------------------------------------
-- Rounds, regen, messages
-------------------------------------------------------------------------------

hook.Add("HomigradStartRound", "hg_karma", function()
	for _, ply in player.Iterator() do
		-- Clean round (no karma lost) speeds up regen, like Z-City
		if (K.RoundHarm[ply] or 0) <= 0 then
			ply.KarmaGain = math.Clamp((ply.KarmaGain or 0.75) + 0.25, 0.75, 1.5)
		else
			ply.KarmaGain = 0.75
		end

		K.UpdateScoreboard(ply)
		K.Save(ply)
	end

	K.Done = {}
	K.Returned = {}
	K.Received = {}
	K.RoundHarm = {}
end)

hook.Add("Player Think", "hg_karma_regen", function(ply)
	if (ply.KarmaRegenNext or 0) > CurTime() then return end
	ply.KarmaRegenNext = CurTime() + K.RegenInterval

	if not cvEnabled:GetBool() or not ply.Karma then return end

	local k = K.Get(ply)
	K.Set(ply, k + (k >= 100 and 0.1 or (ply.KarmaGain or 0.75)))
end)

hook.Add("PlayerSpawn", "hg_karma_msg", function(ply)
	if PLYSPAWN_OVERRIDE or not cvEnabled:GetBool() or not ply.Karma then return end

	local k = math.Round(K.Get(ply))
	ply:ChatPrint("Your current karma is " .. k)

	if k < 35 then
		ply:ChatPrint("Your karma is low. Stop hurting innocent players or you will be killed at 0.")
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

	att:ChatPrint(ply:Name() .. " has forgiven you. You got back " .. math.Round(amount, 1) .. " karma.")
	ply:ChatPrint("You forgave " .. att:Name() .. ".")

	SendForgiveMenu(ply)
end)

-------------------------------------------------------------------------------
-- Admin
-------------------------------------------------------------------------------

net.Receive("hg_karma_get", function(len, ply)
	if not IsAdm(ply) then return end

	local list = {}
	for _, p in player.Iterator() do list[#list + 1] = {p:Name(), K.Get(p)} end

	net.Start("hg_karma_get")
		net.WriteUInt(#list, 8)
		for _, v in ipairs(list) do
			net.WriteString(v[1])
			net.WriteFloat(v[2])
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
			ply:ChatPrint(p:Name() .. "'s karma is " .. math.Round(K.Get(p), 1))
		end
		return
	end

	ply:ChatPrint("Your karma is " .. math.Round(K.Get(ply), 1))
end, 0}

-- !addkarma / !setkarma are ULX commands (karma_ulx_sh.lua), so they show up in the ULX menu
