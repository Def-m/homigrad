
hg.GuiltTable = hg.GuiltTable or {}

-- Guilt %: 0..100, resets every round. Hurting your own side (as decided by GuiltLogic below)
-- adds guilt; at 100% you die with a random guilt kill (guiltkills_sv.lua).
-- 3 guilt kills on one map = 1 hour ban.
-- Karma (karma_sv.lua) is separate: 1000 points carried across rounds, 0 = kick.
local GUILT_MAX = 100
local PUNISH_BAN_COUNT = 3     -- guilt kills on one map before a ban
local PUNISH_BAN_MINUTES = 60

-- guilt kills per SteamID on the current map (Lua reloads on map change, which resets this)
hg.GuiltMapPunishments = hg.GuiltMapPunishments or {}

local cvGuiltKill = CreateConVar("hg_guilt_kill", "1", FCVAR_ARCHIVE, "Guilt-kill players who reach 100% guilt", 0, 1)
local cvGuiltAdmins = CreateConVar("hg_guilt_punish_admins", "1", FCVAR_ARCHIVE, "Also guilt-kill admins at 100% guilt", 0, 1)

function hg.GuiltGet(ply)
	return math.Clamp(tonumber(ply.Guilt) or 0, 0, GUILT_MAX)
end

function hg.GuiltSet(ply, value)
	value = math.Clamp(tonumber(value) or 0, 0, GUILT_MAX)
	ply.Guilt = value
	ply:SetNWFloat("Guilt", value)
end


function GuiltLogic(ply, att, dmgInfo, dontApply)
	--if ply.RoundGuilt > 10 then return end
	if att == ply then return end
	if not roundActive then return end

	local resultGame = TableRound().GuiltLogic
	resultGame = resultGame and resultGame(ply,att,dmgInfo)
	if resultGame == false then return end

	local resultClass = ply:PlayerClassEvent("GuiltLogic",att,dmgInfo)
	if resultClass == false then return end
	
	local plyTeam = ply:Team()
	local attTeam = att:Team()

	if resultGame or resultClass or plyTeam == attTeam then
		if ply.DontGuiltProtect then
			if not dontApply then
				--att.Guilt = math.max(att.Guilt - dmgInfo:GetDamage(),0)
			end

			return false,true
		end

		if not dontApply then
			local customGuiltAdd = (type(resultGame) == "number" and resultGame or (resultGame == false and 0 or 1)) * (type(resultClass) == "number" and resultClass or (resultClass == false and 0 or 1))
			hg.GuiltTable[att] = hg.GuiltTable[att] or {}
			hg.GuiltTable[att][ply] = hg.GuiltTable[att][ply] or 0

			local oldguilt = hg.GuiltTable[att][ply]
			local add = customGuiltAdd * dmgInfo:GetDamage() / (3)

			hg.GuiltTable[att][ply] = math.Clamp(hg.GuiltTable[att][ply] + add, 0, 50)

			local add_final = hg.GuiltTable[att][ply] - oldguilt

			hg.GuiltSet(att, hg.GuiltGet(att) + add_final)

			-- Karma system (karma_sv.lua) listens for this
			hook.Run("HG_GuiltAdded", att, ply, add_final, dmgInfo, hg.GuiltIsShove == true)

			GuiltCheck(att,ply)
		end
		
		return true
	end

	return false
end


-- Guilt resets every round
hook.Add("HomigradStartRound","Guilt",function()
	hg.GuiltTable = {}

	for _, ply in player.Iterator() do
		hg.GuiltSet(ply, 0)
	end
end)


COMMANDS.noguilt = {function(ply,args)
	if not ply:IsAdmin() then return end
	local value = tonumber(args[2]) > 0

	for i,ply in pairs(player.GetListByName(args[1]) or {ply}) do
		ply.noguilt = value
		--ply:ChatPrint("Your Guilt is currently: " .. tostring(value) .. "% out of 100%")
	end
end,1}

COMMANDS.fake = {function(ply,args)
	if not ply:IsAdmin() then return end

	for i,ply in pairs(player.GetListByName(args[1]) or {ply}) do
		Faking(ply)
	end
end,1}

-- At 100% guilt: random guilt kill, and a ban after PUNISH_BAN_COUNT of them on one map
function GuiltCheck(att,ply)
	if not IsValid(att) or not att:IsPlayer() then return end
	if hg.GuiltGet(att) < GUILT_MAX then return end
	if att.noguilt or att.GuiltPunishing then return end

	if not cvGuiltKill:GetBool() then return end

	if att:IsAdmin() and not cvGuiltAdmins:GetBool() then
		att:ChatPrint("Your guilt hit 100%. (Not punished: you're an admin and hg_guilt_punish_admins is 0.)")
		hg.GuiltSet(att, 0)
		return
	end

	hg.GuiltSet(att, 0)

	local name = att:Name()
	local sid = att:SteamID()
	hg.GuiltMapPunishments[sid] = (hg.GuiltMapPunishments[sid] or 0) + 1
	local count = hg.GuiltMapPunishments[sid]

	if count >= PUNISH_BAN_COUNT then
		hg.GuiltMapPunishments[sid] = 0
		local reason = "Guilt killed " .. count .. " times this map"

		timer.Simple(0, function()
			local msg = "[GUILT] " .. name .. " hit 100% guilt " .. count .. " times this map and has been banned for " .. PUNISH_BAN_MINUTES .. " minutes."
			if ULib then
				RunConsoleCommand("ulx","tsay",":<clr:red>" .. msg)
			else
				PrintMessage(HUD_PRINTTALK, msg)
			end

			if ULib and ULib.addBan then
				ULib.addBan(sid, PUNISH_BAN_MINUTES, reason, name, "Guilt")
			elseif IsValid(att) then
				att:Ban(PUNISH_BAN_MINUTES, false)
				att:Kick(reason)
			end
		end)

		return
	end

	att:ChatPrint("Guilt kill " .. count .. "/" .. PUNISH_BAN_COUNT .. " this map. At " .. PUNISH_BAN_COUNT .. " you get banned for " .. PUNISH_BAN_MINUTES .. " minutes.")

	-- Next tick so we're not killing them in the middle of a damage hook
	timer.Simple(0, function()
		if not IsValid(att) or not att:Alive() or att.GuiltPunishing then return end

		local killName = hg.GuiltPunish and hg.GuiltPunish(att)
		if not killName then
			att:Kill()
			killName = "Slay"
		end

		local msg = "[GUILT] " .. name .. " hit 100% guilt. Punishment: " .. killName
		if ULib then
			RunConsoleCommand("ulx","tsay",":<clr:red>" .. msg)
		else
			PrintMessage(HUD_PRINTTALK, msg)
		end
	end)
end

-- Forgiving someone (karma_sv.lua forgive menu) also takes back the guilt they got for hurting you
function hg.GuiltForgive(att, victim)
	local given = hg.GuiltTable[att] and hg.GuiltTable[att][victim]
	if not given or given <= 0 then return end

	hg.GuiltTable[att][victim] = 0
	hg.GuiltSet(att, hg.GuiltGet(att) - given)
end

-- HOOK_MONITOR_HIGH (ULib) runs this before every other HomigradDamage hook, so another
-- hook returning a value or erroring can't stop guilt from being counted.
hook.Add("HomigradDamage","guilt-logic",function(ply,hitGroup,dmgInfo,rag)
	local att = ply.LastAttacker

	if IsValid(ply) and IsValid(att) and att:IsPlayer() then
		local ok, err = pcall(GuiltLogic,ply,att,dmgInfo)
		if not ok then ErrorNoHalt("[homigrad] guilt error: " .. tostring(err) .. "\n") end
	end
end, HOOK_MONITOR_HIGH)

hook.Add("Should Fake Collide","guilt",function(ply,hitEnt,data)
	if hitEnt == game.GetWorld() then return end
	hitEnt = RagdollOwner(hitEnt) or hitEnt
	if not hitEnt:IsPlayer() then return end

	local dmgInfo = DamageInfo()
	dmgInfo:SetAttacker(hitEnt)
	dmgInfo:SetDamage(10)
	dmgInfo:SetDamageType(DMG_CRUSH)

	hg.GuiltIsShove = true
	GuiltLogic(ply,hitEnt,dmgInfo)
	hg.GuiltIsShove = nil
end)

hook.Add("Player Spawn","guiltasdd",function(ply)
	ply.RoundGuilt = 0
end)

hook.Add("PlayerSpawn","guilt",function(ply)
	if PLYSPAWN_OVERRIDE then return end
	ply.DontGuiltProtect = nil
	ply.Seizure = false
	hg.GuiltSet(ply, hg.GuiltGet(ply))
end)

hook.Add("PlayerInitialSpawn","guilt",function(ply)
	hg.GuiltSet(ply, 0)
end)

-- !guilt: your guilt this round
COMMANDS.guilt = {function(ply,args)
	if args[1] and ply:IsAdmin() then
		for _, p in pairs(player.GetListByName(args[1]) or {}) do
			ply:ChatPrint(p:Name() .. "'s guilt this round is " .. math.Round(hg.GuiltGet(p)) .. "%")
		end
		return
	end

	ply:ChatPrint("Your guilt this round is " .. math.Round(hg.GuiltGet(ply)) .. "% (100% = guilt kill)")
end,0}

-- hg_setguilt <name> <value>   or   hg_setguilt <value> (yourself)
concommand.Add("hg_setguilt",function(ply,cmd,args)
	if IsValid(ply) and not ply:IsAdmin() then return end

	local target = #args > 1 and player.GetListByName(args[1])[1] or ply
	local value = tonumber(#args > 1 and args[2] or args[1])
	if not IsValid(target) or not value then return end

	hg.GuiltSet(target, value)
	GuiltCheck(target)

	local msg = "Set " .. target:Name() .. "'s guilt to " .. math.Round(hg.GuiltGet(target)) .. "%"
	if IsValid(ply) then ply:ChatPrint(msg) else print(msg) end
end)
