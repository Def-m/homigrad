include("../../playermodelmanager_sv.lua")

function hideandseek.StartRoundSV(data)
	if hg.SendExitPoints then hg.SendExitPoints() end
    tdm.RemoveItems()

	tdm.DirectOtherTeam(1,2)

	roundTimeStart = CurTime()
	roundTime = 60 * (2 + math.min(#player.GetAll() / 16,2))
	roundTimeLoot = 30

    local players = team.GetPlayers(2)

    for i,ply in pairs(players) do
		ply.exit = false

		if ply.hideandseekForceT then
			ply.hideandseekForceT = nil

			ply:SetTeam(1)
		end
    end

	players = team.GetPlayers(2)

	-- 1 seeker per 4 hiders, but always at least one seeker (unless someone already
	-- forced themselves onto seekers) and always at least one hider left over.
	-- (this used to be math.min(math.floor(x,1)) which gave 0 seekers with under 4 players,
	-- so the round ended the instant it started)
	local count = math.max(1, math.floor(#players / 4))
	if #team.GetPlayers(1) > 0 then count = math.floor(#players / 4) end
	count = math.min(count, #players - 1)

    for i = 1,count do
        local ply,key = table.Random(players)
        if not ply then break end
		players[key] = nil

        ply:SetTeam(1)
    end

	-- hide and seek points, falling back to the normal team spawns on maps that don't have them
	local spawnsT = ReadDataMap("spawnpoints_ss_school")
	local spawnsCT = ReadDataMap("spawnpointshiders")
	local fallbackT, fallbackCT = tdm.SpawnsTwoCommand()
	if not spawnsT or #spawnsT == 0 then spawnsT = fallbackT end
	if not spawnsCT or #spawnsCT == 0 then spawnsCT = fallbackCT end

	tdm.SpawnCommand(team.GetPlayers(1),spawnsT)
	tdm.SpawnCommand(team.GetPlayers(2),spawnsCT)

	-- one random seeker gets the radar
    local team1Players = team.GetPlayers(1)
    if #team1Players > 0 then
        local firstPlayer = team1Players[math.random(#team1Players)]
        if IsValid(firstPlayer) and firstPlayer:IsPlayer() then
            firstPlayer:Give("weapon_radar")
            --print("[Server] Gave weapon_radar to player: " .. firstPlayer:Nick())
        end
    end

	hideandseek.police = false

	tdm.CenterInit()

	return {roundTimeLoot = roundTimeLoot}
end

function hideandseek.RoundEndCheck()
    if roundTimeStart + roundTime < CurTime() then
		if not hideandseek.police then
			hideandseek.police = true
			PrintMessage(3,"Special Forces have arrived! Hiders can now escape through select points on the map.")

			local aviable = ReadDataMap("spawnpointsct") or {}

			-- dead players come back as Special Forces. Team first, then spawn, so they get the
			-- Special Forces loadout (before, they spawned as hiders and only then changed team)
			for i,ply in pairs(tdm.GetListMul(player.GetAll(),1,function(ply) return not ply:Alive() and ply:Team() ~= 1002 end)) do
				ply:SetTeam(3)
				ply:Spawn()
				ply:SetPlayerClass("contr")

				if #aviable > 0 then
					local key = math.random(#aviable)
					local point = ReadPoint(aviable[key])
					if point then ply:SetPos(point[1]) end
					if #aviable > 1 then table.remove(aviable,key) end
				end
			end
		end
	end

	local TAlive = tdm.GetCountLive(team.GetPlayers(1))
	local CTAlive,CTExit = 0,0
	local OAlive = 0

	CTAlive = tdm.GetCountLive(team.GetPlayers(2),function(ply)
		if ply.exit then CTExit = CTExit + 1 return false end
	end)

	local list = hg.ExitPoints or {} -- map exits, or the National Guard / Special Forces spawns

	if hideandseek.police then
		for i,ply in pairs(team.GetPlayers(2)) do
			if not ply:Alive() or ply.exit then continue end

			for i,point in pairs(list) do
				if ply:GetPos():Distance(point[1]) < (point[3] or 250) then
					ply.exit = true
					ply:KillSilent()

					CTExit = CTExit + 1

					PrintMessage(3,ply:GetName().." has escaped! "..(CTAlive - 1) .. " hiders remain.")
				end
			end
		end
	end

	OAlive = tdm.GetCountLive(team.GetPlayers(3))

	if CTExit > 0 and CTAlive == 0 then EndRound(2) return end
	if OAlive == 0 and TAlive == 0 and CTAlive == 0 then EndRound() return end

	if OAlive == 0 and TAlive == 0 then EndRound(2) return end
	if CTAlive == 0 then EndRound(1) return end
	if TAlive == 0 then EndRound(2) return end
end

function hideandseek.EndRound(winner) tdm.EndRoundMessage(winner) end

function hideandseek.PlayerSpawn(ply,teamID)
	local teamTbl = hideandseek[hideandseek.teamEncoder[teamID] or ""]
	if not teamTbl then return end
	local color = teamTbl[2]
    
    ply:SetColor(color_white) -- tint from a previous seeker life

    if teamID == 1 then
        -- Seekers: one red uniform look instead of everyone's own clothes
        local models = teamTbl.models or tdm.models
        ply:SetModel(models[math.random(#models)])
        ply:SetSubMaterial()
        ply:SetSkin(0)
        ply:SetBodyGroups("000000000")
        if hg.Appearance and hg.Appearance.Clear then hg.Appearance.Clear(ply) end
        -- plain citizen clothes take the player color, so the clothes come out red (not the skin)
    else
        -- Forcing this over anything and everything else
        EasyAppearance.SetAppearance(ply) -- Force this first
    end

    ply:SetPlayerColor(color:ToVector())

	for i,weapon in pairs(teamTbl.weapons) do ply:Give(weapon) end

	if teamID == 1 then
		-- Seekers: AR + Beretta with 3 spare mags each, and a grenade
		for _, class in ipairs({"weapon_ar15", "weapon_beretta"}) do
			local wep = ply:Give(class)
			if IsValid(wep) then
				wep:SetClip1(wep:GetMaxClip1())
				ply:GiveAmmo(wep:GetMaxClip1() * 3, wep:GetPrimaryAmmoType(), true)
			end
		end
		ply:Give("weapon_hg_f1")
	else
		tdm.GiveSwep(ply,teamTbl.main_weapon,4)
		tdm.GiveSwep(ply,teamTbl.secondary_weapon,2)
	end

	if math.random(1,4) == 4 then ply:Give("weapon_per4ik") end
	if math.random(1,8) == 8 then ply:Give("adrenaline") end
	if math.random(1,7) == 7 then ply:Give("painkiller") end
	if math.random(1,6) == 6 then ply:Give("medkit") end
	if math.random(1,5) == 5 then ply:Give("med_band_big") end
	if math.random(1,8) == 8 then ply:Give("morphine") end

	if hg.GiveVape then hg.GiveVape(ply) end -- sponsors get the Juicy (fruity) vape

	local r = math.random(1,3)
	ply:Give(r == 1 and "food_fishcan" or r == 2 and "food_spongebob_home" or r == 3 and "food_lays")

	if math.random(1,3) == 3 then ply:Give("food_monster") end
	if math.random(1,5) == 5 then ply:Give("weapon_bat") end

    if teamID == 1 then
        local red = Color(200,30,30)
        JMod.EZ_Equip_Armor(ply,"Medium-Helmet",red)
        JMod.EZ_Equip_Armor(ply,"Light-Vest",red)

        -- keep the red clothes if something resets the player color right after spawning
        timer.Simple(0.5, function()
            if IsValid(ply) and ply:Team() == 1 then ply:SetPlayerColor(color:ToVector()) end
        end)
	elseif teamID == 2 then
		ply:SetPlayerColor(Color(math.random(160),math.random(160),math.random(160)):ToVector())
    end
	ply.allowFlashlights = false
end

function hideandseek.PlayerInitialSpawn(ply) ply:SetTeam(2) end

function hideandseek.PlayerCanJoinTeam(ply,teamID)
	ply.hideandseekForceT = nil

	if teamID == 3 then
		if ply:IsAdmin() then
			ply:ChatPrint("Joining Special Forces.")
			-- spawn once the team change has gone through
			timer.Simple(0, function() if IsValid(ply) and ply:Team() == 3 then ply:Spawn() ply:SetPlayerClass("contr") end end)

			return true
		else
			ply:ChatPrint("Not now.")

			return false
		end
	end

    if teamID == 1 then
		if ply:IsAdmin() then
			ply.hideandseekForceT = true

			ply:ChatPrint("You will be a seeker next round.")

			return true
		else
			ply:ChatPrint("Please wait until next round to join!")

			return false
		end
	end

	if teamID == 2 then
		if ply:Team() == 1 then
			if ply:IsAdmin() then
				ply:ChatPrint("Switched to hiders.")

				return true
			else
				ply:ChatPrint("Please wait until next round to join!")

				return false
			end
		end

		return true
	end
end

local common = {"food_lays","weapon_pipe","weapon_bat","med_band_big","med_band_small","medkit","food_monster","food_fishcan","food_spongebob_home"}
local uncommon = {"medkit","weapon_molotok","painkiller"}
local rare = {"weapon_fiveseven","weapon_gurkha","weapon_t","weapon_per4ik"}

function hideandseek.ShouldSpawnLoot()
   	if roundTimeStart + roundTimeLoot - CurTime() > 0 then return false end

	local chance = math.random(100)
	if chance < 5 then
		return true,rare[math.random(#rare)]
	elseif chance < 30 then
		return true,uncommon[math.random(#uncommon)]
	elseif chance < 70 then
		return true,common[math.random(#common)]
	else
		return false
	end
end

function hideandseek.PlayerDeath(ply,inf,att) return false end

function hideandseek.GuiltLogic(ply,att,dmgInfo)
	if att.isContr and ply:Team() == 2 then return dmgInfo:GetDamage() * 3 end
end