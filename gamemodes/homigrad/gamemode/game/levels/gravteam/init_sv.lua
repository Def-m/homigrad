function gravteam.StartRoundSV()
	if hg.UnfreezeMapProps then hg.UnfreezeMapProps() end -- loose props for the gravity gun
	tdm.RemoveItems()

	roundTimeStart = CurTime()
	roundTime = 60 * (2 + math.min(#player.GetAll() / 8,2))

	tdm.DirectOtherTeam(3,1,2)

	OpposingAllTeam()
	AutoBalanceTwoTeam()

	local spawnsT,spawnsCT = tdm.SpawnsTwoCommand()
	tdm.SpawnCommand(team.GetPlayers(1),spawnsT)
	tdm.SpawnCommand(team.GetPlayers(2),spawnsCT)

	tdm.CenterInit()
end

function gravteam.RoundEndCheck()

	if roundTimeStart + roundTime - CurTime() <= 0 then EndRound() return end

	local TAlive = tdm.GetCountLive(team.GetPlayers(1))
	local CTAlive = tdm.GetCountLive(team.GetPlayers(2))

	if TAlive == 0 and CTAlive == 0 then EndRound() return end

	if TAlive == 0 then EndRound(2) return end
	if CTAlive == 0 then EndRound(1) return end

	tdm.Center()
end

function gravteam.EndRound(winner) tdm.EndRoundMessage(winner) end

function gravteam.PlayerInitialSpawn(ply) ply:SetTeam(math.random(1,2)) end

function gravteam.PlayerSpawn2(ply,teamID)
	local teamTbl = gravteam[gravteam.teamEncoder[teamID] or ""]
	if not teamTbl then return end
	local color = teamTbl[2]
	ply:SetModel(teamTbl.models[math.random(#teamTbl.models)])
	ply:SetSubMaterial() -- no leftover citizen clothes on the team models
	ply:SetSkin(0)
	ply:SetBodyGroups("000000000")

    ply:SetPlayerColor(color:ToVector())

	for i,weapon in pairs(teamTbl.weapons) do ply:Give(weapon) end

	tdm.GiveSwep(ply,teamTbl.main_weapon)
	tdm.GiveSwep(ply,teamTbl.secondary_weapon)
	
	if teamID == 2 then
		-- not the combine player class: it hands out a gun and 150 health, which breaks a
		-- gravity-gun-only mode. Just the look + combine footsteps.
		ply.isCombine = true
		--if math.random(1,2) == 2 then ply:Give("weapon_hg_hl2") end
		--JMod.EZ_Equip_Armor(ply,"Medium-Helmet",Color(0,0,0,0))
		--JMod.EZ_Equip_Armor(ply,"Light-Vest",Color(0,0,0,0))
	end

	if teamID == 1 then
		--if math.random(1,4) == 4 then ply:Give("adrenaline") end
		--if math.random(1,4) == 4 then ply:Give("morphine") end
		--if math.random(1,3) == 3 then ply:Give("weapon_hg_hl2") end

		--JMod.EZ_Equip_Armor(ply,"Medium-Helmet",color)
		local r = math.random(1,2)
		--JMod.EZ_Equip_Armor(ply,"Light-Vest",Color(0,0,0,0))
	end

end

function gravteam.PlayerCanJoinTeam(ply,teamID)
    if teamID == 3 then ply:ChatPrint("Go fuck") return false end
end

function gravteam.ShouldSpawnLoot() return false end
function gravteam.PlayerDeath(ply,inf,att) return false end

-------------------------------------------------------------------------------
-- R spawns a prop to throw (max 3 per player at a time, the oldest goes away)
-------------------------------------------------------------------------------

gravteam.MaxProps = 3
gravteam.PropCooldown = 2 -- seconds between prop spawns

local PROPS = {
	"models/props_c17/oildrum001.mdl",
	"models/props_junk/wood_crate001a.mdl",
	"models/props_c17/FurnitureChair001a.mdl",
	"models/props_junk/sawblade001a.mdl",
	"models/props_c17/furnitureradiator001a.mdl",
	"models/props_junk/cinderblock01a.mdl",
	"models/props_c17/FurnitureDrawer001a.mdl",
	"models/props_junk/metal_paintcan001a.mdl",
	"models/props_c17/metalPot001a.mdl",
	"models/props_junk/TrashBin01a.mdl",
	"models/props_interiors/radiator01a.mdl",
	"models/props_c17/consolebox01a.mdl",
	"models/props_junk/watermelon01.mdl",
	"models/props_c17/FurnitureWashingmachine001a.mdl",
	"models/props_junk/TrafficCone001a.mdl",
}

local function ValidProps()
	if gravteam.ValidProps then return gravteam.ValidProps end
	local list = {}
	for _, mdl in ipairs(PROPS) do
		if util.IsValidModel(mdl) then list[#list + 1] = mdl end
	end
	gravteam.ValidProps = list
	return list
end

function gravteam.SpawnProp(ply)
	local models = ValidProps()
	if #models == 0 then return end

	-- forget props that are gone
	ply.gg_Props = ply.gg_Props or {}
	for i = #ply.gg_Props, 1, -1 do
		if not IsValid(ply.gg_Props[i]) then table.remove(ply.gg_Props, i) end
	end

	-- only 3 at a time: the oldest one disappears
	while #ply.gg_Props >= gravteam.MaxProps do
		local old = table.remove(ply.gg_Props, 1)
		if IsValid(old) then old:Remove() end
	end

	local eye = ply:EyePos()
	local tr = util.TraceLine({start = eye, endpos = eye + ply:GetAimVector() * 90, filter = ply, mask = MASK_SOLID})
	local pos = tr.HitPos + tr.HitNormal * 20

	local prop = ents.Create("prop_physics")
	if not IsValid(prop) then return end

	prop:SetModel(models[math.random(#models)])
	prop:SetPos(pos)
	prop:SetAngles(Angle(0, ply:EyeAngles().y, 0))
	prop:Spawn()
	prop:Activate()
	prop:SetPhysicsAttacker(ply, 10)
	prop.gg_Owner = ply

	local phys = prop:GetPhysicsObject()
	if IsValid(phys) then phys:Wake() end

	ply.gg_Props[#ply.gg_Props + 1] = prop
	ply:EmitSound("buttons/button9.wav", 60, 110, 0.5)
end

hook.Add("KeyPress", "gravteam_spawnprop", function(ply, key)
	if key ~= IN_RELOAD then return end
	if roundActiveName ~= "gravteam" or not roundActive then return end
	if not ply:Alive() or ply:Team() == 1002 or IsValid(ply.FakeRagdoll) then return end
	if (ply.gg_NextProp or 0) > CurTime() then return end
	ply.gg_NextProp = CurTime() + gravteam.PropCooldown

	gravteam.SpawnProp(ply)
end)

-- props go away with their owner
hook.Add("PlayerDisconnected", "gravteam_spawnprop", function(ply)
	for _, prop in ipairs(ply.gg_Props or {}) do
		if IsValid(prop) then prop:Remove() end
	end
end)
