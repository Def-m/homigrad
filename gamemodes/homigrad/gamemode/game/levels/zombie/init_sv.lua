include("../../playermodelmanager_sv.lua")

function zombie.StartRoundSV(data)
	if hg.SendExitPoints then hg.SendExitPoints() end
    tdm.RemoveItems()

	tdm.DirectOtherTeam(2,1)

	roundTimeStart = CurTime()
	roundTime = 60 * (2 + math.min(#player.GetAll() / 4,2))
	roundTimeLoot = 10

    local players = team.GetPlayers(1)

	-- survivor spawns, falling back to the normal team spawns on maps without hider points
	local spawnsT = ReadDataMap("spawnpointshiders")
	if not spawnsT or #spawnsT == 0 then spawnsT = ReadDataMap("spawnpointst") end
	if (not spawnsT or #spawnsT == 0) and homicide and homicide.Spawns then spawnsT = homicide.Spawns() end

	tdm.SpawnCommand(team.GetPlayers(1),spawnsT)

	zombie.police = false
	zombie.SpawnZombieTime = nil
	zombie.ZombieSpawns = nil -- re-read for this map/round

	return {roundTimeLoot = roundTimeLoot}
end

local zombies = {
	"npc_zombie",
	"npc_fastzombie",
	"npc_headcrab",
	"npc_zombie_torso",
	"npc_headcrab_fast",
	"npc_fastzombie_torso",
	--"npc_headcrab_black",--racism
}

zombie.MaxZombiesBase = 8      -- zombies alive at once with 1 survivor
zombie.MaxZombiesPerPlayer = 3 -- extra per living survivor
zombie.MaxZombiesCap = 40      -- never more than this
zombie.ZombieMinDist = 500     -- don't spawn zombies right on top of someone

local function CountZombies()
	local n = 0
	for _, class in ipairs(zombies) do n = n + #ents.FindByClass(class) end
	return n
end

local function TooCloseToSurvivor(pos)
	for _, ply in ipairs(PlayersAlive()) do
		if ply:GetPos():DistToSqr(pos) < zombie.ZombieMinDist * zombie.ZombieMinDist then return true end
	end
	return false
end

-- Places zombies can come from. (This used to call hg.RandomSpawns, which doesn't exist in
-- homigrad - it's a Z-City function - so the mode errored every tick and no zombies spawned.)
local function GetZombieSpawns()
	local list = {}

	-- best: random spots on the navmesh (zombies need it to walk around anyway)
	if navmesh and navmesh.IsLoaded and navmesh.IsLoaded() then
		local areas = navmesh.GetAllNavAreas()
		for i = 1, math.min(#areas, 300) do
			local area = areas[math.random(#areas)]
			if IsValid(area) and not area:IsUnderwater() and area:GetSizeX() > 24 and area:GetSizeY() > 24 then
				list[#list + 1] = area:GetRandomPoint()
			end
		end
	end

	-- otherwise: every spawn point the map / homigrad knows about
	if #list < 10 then
		for _, name in ipairs({"spawnpointst", "spawnpointsct", "dm", "spawnpointshiders", "spawnpoints_ss_school"}) do
			for _, p in ipairs(ReadDataMap(name) or {}) do
				local point = ReadPoint(p)
				if point and point[1] then list[#list + 1] = point[1] end
			end
		end

		for _, class in ipairs({"info_player_start", "info_player_deathmatch", "info_player_combine", "info_player_rebel", "info_player_counterterrorist", "info_player_terrorist"}) do
			for _, ent in ipairs(ents.FindByClass(class)) do list[#list + 1] = ent:GetPos() end
		end
	end

	return list
end

local function SpawnZombie()
	local players = PlayersAlive()
	if #players == 0 then return end

	if not zombie.ZombieSpawns or #zombie.ZombieSpawns == 0 then zombie.ZombieSpawns = GetZombieSpawns() end
	local spots = zombie.ZombieSpawns
	if #spots == 0 then return end

	-- a few tries to find a spot away from survivors
	-- a few tries to find a spot away from survivors; on small maps take the farthest one tried
	local pos, bestPos, bestDist = nil, nil, -1
	for i = 1, 8 do
		local p = spots[math.random(#spots)]
		p = isvector(p) and p or (istable(p) and p[1]) or nil
		if p then
			if not TooCloseToSurvivor(p) then pos = p break end
			local near = math.huge
			for _, ply in ipairs(players) do near = math.min(near, ply:GetPos():DistToSqr(p)) end
			if near > bestDist then bestDist, bestPos = near, p end
		end
	end
	pos = pos or (bestDist > 200 * 200 and bestPos) or nil
	if not pos then return end

	local npc = ents.Create(zombies[math.random(#zombies)])
	if not IsValid(npc) then return end

	npc:SetPos(pos + Vector(0, 0, 8))

	local tr = util.TraceHull({start = pos + Vector(0, 0, 8), endpos = pos + Vector(0, 0, 8), mins = Vector(-16, -16, 0), maxs = Vector(16, 16, 72), mask = MASK_NPCSOLID})
	if tr.StartSolid or tr.Hit then npc:Remove() return end

	npc:Spawn()
	npc:Activate()

	local ply = players[math.random(#players)]
	npc:SetEnemy(ply)
	npc:UpdateEnemyMemory(ply, ply:GetPos())
end

function zombie.RoundEndCheck()
    if roundTimeStart + roundTime < CurTime() then
		if not zombie.police then
			zombie.police = true
			PrintMessage(3,"National Guards have arrived! Survivors can now escape through select points on the map.")

			local aviable = ReadDataMap("spawnpointsct") or {}

			-- dead players come back as National Guards: team first, then spawn, so they get the
			-- National Guard loadout (before, they spawned as survivors and only then switched)
			for i,ply in pairs(tdm.GetListMul(player.GetAll(),1,function(ply) return not ply:Alive() and ply:Team() ~= 1002 end)) do
				ply:SetTeam(2)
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

	-- zombies: one every 0.5s after the first 10 seconds, up to a cap based on survivors alive
	-- (before there was no cap, so they piled up forever and lagged the server)
	zombie.SpawnZombieTime = zombie.SpawnZombieTime or CurTime()

	if ((roundTimeStart + 10) < CurTime()) and (zombie.SpawnZombieTime < CurTime()) then
		zombie.SpawnZombieTime = CurTime() + 0.5

		local alive = tdm.GetCountLive(team.GetPlayers(1))
		local cap = math.min(zombie.MaxZombiesBase + zombie.MaxZombiesPerPlayer * math.max(alive - 1, 0), zombie.MaxZombiesCap)

		if alive > 0 and CountZombies() < cap then SpawnZombie() end
	end

	local CTAlive,CTExit = 0,0

	local OAlive = 0

	CTAlive = tdm.GetCountLive(team.GetPlayers(1),function(ply)
		if ply.exit then CTExit = CTExit + 1 return false end
	end)

	local list = hg.ExitPoints or {} -- map exits, or the National Guard / Special Forces spawns

	if zombie.police then
		for i,ply in pairs(team.GetPlayers(1)) do
			if not ply:Alive() or ply.exit then continue end

			for i,point in pairs(list) do
				if ply:GetPos():Distance(point[1]) < (point[3] or 250) then
					ply.exit = true
					ply:KillSilent()

					CTExit = CTExit + 1

					PrintMessage(3,ply:GetName().." has escaped! "..(CTAlive - 1) .. " survivors remain.")
				end
			end
		end
	end

	if CTExit > 0 and CTAlive == 0 then EndRound(1) return end
	if CTAlive == 0 then EndRound() return end
end

function zombie.EndRound(winner)
	if winner == 1 then
		PrintMessage(3,"Survivors managed to extract!")
	else
		PrintMessage(3,"No one survived.")
	end
end

function zombie.PlayerSpawn2(ply,teamID)
	local teamTbl = zombie[zombie.teamEncoder[teamID] or ""]
	if not teamTbl then return end
	local color = teamTbl[2]
	ply.exit = false

	-- Set the player's model to the custom model if available, otherwise use a random team model
    local customModel = GetPlayerModelBySteamID(ply:SteamID())

    if customModel then
        ply:SetModel(customModel)
    else
        EasyAppearance.SetAppearance( ply )
    end

    ply:SetPlayerColor(color:ToVector())

	for i,weapon in pairs(teamTbl.weapons) do ply:Give(weapon) end

	tdm.GiveSwep(ply,teamTbl.main_weapon,teamID == 1 and 16 or 4)
	tdm.GiveSwep(ply,teamTbl.secondary_weapon,teamID == 1 and 8 or 2)

	if math.random(1,8) == 8 then ply:Give("adrenaline") end
	if math.random(1,7) == 7 then ply:Give("painkiller") end
	if math.random(1,6) == 6 then ply:Give("medkit") end
	if math.random(1,5) == 5 then ply:Give("med_band_big") end
	if math.random(1,8) == 8 then ply:Give("morphine") end

	if hg.GiveVape then hg.GiveVape(ply) end -- sponsors get the Juicy (fruity) vape
	
	if math.random(1,5) == 5 then ply:Give("weapon_bat") end

	ply:SetPlayerColor(Color(math.random(160),math.random(160),math.random(160)):ToVector())

	ply.allowFlashlights = false
end

function zombie.PlayerInitialSpawn(ply) ply:SetTeam(2) end

function zombie.PlayerCanJoinTeam(ply,teamID)
	if teamID == 2 then
		if ply:IsAdmin() then
			-- spawn once the team change has gone through
			timer.Simple(0, function() if IsValid(ply) and ply:Team() == 2 then ply:Spawn() ply:SetPlayerClass("contr") end end)

			return true
		else
			ply:ChatPrint("Not now.")

			return false
		end
	end

    if teamID == 1 then
		if ply:IsAdmin() then
			return true
		else
			ply:ChatPrint("Please wait until next round to join!")

			return false
		end
	end
end

local common = {  "weapon_t", "weapon_hg_molotov", "*ammo*", "weapon_hg_sleagehammer", "weapon_hg_fireaxe", "ent_jack_gmod_ezarmor_gasmask", "ent_jack_gmod_ezarmor_mltorso" }
local uncommon = { "weapon_m3super", "weapon_ar15", "weapon_beretta", "ent_jack_gmod_ezarmor_mtorso", "ent_jack_gmod_ezarmor_mhead" }
local rare = { "weapon_xm1014", "weapon_m4a1", "weapon_xm8_lmg", "weapon_hk416", "weapon_civil_famas", "weapon_glock", "weapon_remington870", "weapon_akm", "weapon_rpk", "weapon_p90", "weapon_asval"}

function zombie.ShouldSpawnLoot()
   	if roundTimeStart + roundTimeLoot - CurTime() > 0 then return false end

	local chance = math.random(100)
	if chance < 25 then
		return true,rare[math.random(#rare)]
	elseif chance < 60 then
		return true,uncommon[math.random(#uncommon)]
	elseif chance < 100 then
		return true,common[math.random(#common)]
	else
		return false
	end
end

function zombie.PlayerDeath(ply,inf,att) return false end

function zombie.GuiltLogic(ply,att,dmgInfo)
	if att.isContr and ply:Team() == 1 then return dmgInfo:GetDamage() * 3 end
end

zombie.NoSelectRandom = false -- in the random mode pool

hook.Add( "Think", "NPCAutoSeekPlayer", function()
	if roundActiveName ~= "zombie" then return end

	if (zombie.CooldownThink or 0) > CurTime() then return end
	zombie.CooldownThink = CurTime() + 5
	
	local npcs = ents.FindByClass("npc_*")
	local plys = player.GetAll()
	local plyCount = #plys

	if ( plyCount == 0 ) then
		return
	end

	for i = 1, #npcs do
		local npc = npcs[ i ]

		if ( npc:IsNPC() && !IsValid( npc:GetEnemy() ) ) then
			local curPly = nil
			local curPlyPos = nil
			local curDist = math.huge
			
			local npcPos = npc:GetPos()

			for i = 1, plyCount do
				local ply = plys[ i ]

				if ( npc:Disposition( ply ) == D_HT ) then
					local plyPos = ply:GetPos()
					
					local dist = npcPos:DistToSqr( plyPos )

					if ( dist < curDist ) then
						curPly = ply
						curPlyPos = plyPos
						curDist = dist
					end
				end
			end

			if curPly and curPlyPos then
				npc:SetEnemy( curPly )
				npc:UpdateEnemyMemory( curPly, curPlyPos )
			end
		end
	end
end )