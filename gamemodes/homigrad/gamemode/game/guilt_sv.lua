
hg.GuiltTable = hg.GuiltTable or {}

-- GuiltLogic below only decides what counts as wrongful damage. The number players see and
-- get punished by is karma (karma_sv.lua), shown as "Guilt" on the scoreboard. This internal
-- guilt value isn't shown or punished anymore.
local GUILT_MAX = 100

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


hook.Add("HomigradStartRound","Guilt",function()
	hg.GuiltTable = {}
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

-- Old separate 100% guilt slay is gone; punishment happens when karma hits 0 (karma_sv.lua).
-- Kept as a no-op because game modes still call it.
function GuiltCheck(att,ply)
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
	hg.GuiltSet(ply, 0)
end)

-- !guilt: same as !karma
COMMANDS.guilt = {function(ply,args)
	if COMMANDS.karma then return COMMANDS.karma[1](ply,args) end
end,0}
