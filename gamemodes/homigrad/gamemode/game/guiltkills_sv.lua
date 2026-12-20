-- Guilt punishments (ported from Findya's "Killbinds PLUS")
-- When a player's guilt hits 100%, guilt_sv.lua calls hg.GuiltPunish(ply) and they die
-- with one of these, picked at random.

hg = hg or {}

local SND = {
	vent     = "chudigrad/guilt/air_vent.wav",
	fart     = "chudigrad/guilt/epicfart.wav",
	skull    = "chudigrad/guilt/skelet.wav",
	kys      = "chudigrad/guilt/kys.wav",
	kys2     = "chudigrad/guilt/lighting.wav",
	slap     = "chudigrad/guilt/slap.wav",
	junk     = "doors/vent_open3.wav", -- stock HL2 sound
}

for _, path in pairs(SND) do
	if string.StartWith(path, "chudigrad/") then resource.AddFile("sound/" .. path) end
end

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------

-- Where the player actually is (their fake ragdoll if they're ragdolled)
local function BodyPos(ply)
	local rag = ply.FakeRagdoll
	if IsValid(rag) then return rag:GetPos() end
	return ply:GetPos()
end

-- The homigrad death ragdoll (made in DoPlayerDeath)
local function DeathBody(ply)
	local rag = ply:GetNWEntity("Ragdoll")
	return IsValid(rag) and rag or nil
end

local function RemoveBody(ply)
	local rag = DeathBody(ply)
	if rag then rag:Remove() end
end

local function TimerName(ply)
	return "hg_guiltkill_" .. ply:EntIndex()
end

-- Combine ball style dissolve: body goes weightless, floats up and burns away in blue energy
local function Dissolve(ent)
	for i = 0, ent:GetPhysicsObjectCount() - 1 do
		local phys = ent:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			phys:EnableGravity(false)
			phys:Wake()
			phys:SetVelocity(Vector(0, 0, 60) + VectorRand() * 20)
			phys:AddAngleVelocity(VectorRand() * 60)
		end
	end

	-- Fire next tick so the freshly made death ragdoll is fully set up
	timer.Simple(0, function()
		if not IsValid(ent) then return end

		local name = "hg_guilt_dissolve_" .. ent:EntIndex()
		ent:SetName(name)

		local d = ents.Create("env_entity_dissolver")
		if not IsValid(d) then ent:Remove() return end

		d:SetKeyValue("dissolvetype", "0") -- 0 = combine ball energy
		d:SetKeyValue("magnitude", "0")
		d:SetKeyValue("target", name)
		d:SetPos(ent:GetPos())
		d:Spawn()
		d:Fire("Dissolve", name, 0)
		d:Fire("Kill", "", 0.5)

		-- Backup: if the dissolver didn't take, still get rid of the body
		SafeRemoveEntityDelayed(ent, 4)
	end)
end

-- Gore: blood mist, blood particles, decals, sounds and bone gibs flying everywhere
local GibModels = {
	{"models/Gibs/HGIBS.mdl", 1},
	{"models/Gibs/HGIBS_spine.mdl", 2},
	{"models/Gibs/HGIBS_scapula.mdl", 2},
	{"models/Gibs/HGIBS_rib.mdl", 5},
}

local GoreSounds = {
	"physics/flesh/flesh_bloody_break.wav",
	"physics/body/body_medium_break3.wav",
	"physics/flesh/flesh_squishy_impact_hard2.wav",
	"physics/flesh/flesh_squishy_impact_hard4.wav",
}

local function GoreExplode(pos, push)
	push = push or vector_origin

	-- JMod blood mist + flecks (lua/effects/eff_jack_gmod_bloodsplosion.lua)
	local ed = EffectData()
	ed:SetOrigin(pos)
	util.Effect("eff_jack_gmod_bloodsplosion", ed, true, true)

	-- Stock blood sprays
	for i = 1, 6 do
		local spray = EffectData()
		spray:SetOrigin(pos + VectorRand() * 10)
		spray:SetNormal((VectorRand() + Vector(0, 0, 0.5)):GetNormalized())
		spray:SetMagnitude(4)
		spray:SetScale(12)
		spray:SetFlags(3)
		spray:SetColor(0)
		util.Effect("bloodspray", spray, true, true)
		util.Effect("BloodImpact", spray, true, true)
	end

	-- homigrad's own blood particles (gib/blood_sv.lua)
	if BloodParticleExplode then
		for i = 1, 4 do BloodParticleExplode(pos, VectorRand() * 350 + push) end
	end
	if BloodParticleMore then
		for i = 1, 8 do BloodParticleMore(pos, VectorRand() * 400 + Vector(0, 0, 250) + push) end
	end

	for _, snd in ipairs(GoreSounds) do sound.Play(snd, pos, 85, math.random(85, 105), 1) end

	-- Blood splats on the floor and walls around
	for i = 1, 16 do
		local dir = (VectorRand() + Vector(0, 0, -0.6)):GetNormalized()
		local tr = util.TraceLine({start = pos, endpos = pos + dir * 250, mask = MASK_SOLID_BRUSHONLY})
		if tr.Hit then util.Decal("Blood", tr.HitPos + tr.HitNormal, tr.HitPos - tr.HitNormal) end
	end

	-- Gibs
	for _, v in ipairs(GibModels) do
		if not util.IsValidModel(v[1]) then continue end

		for i = 1, v[2] do
			local gib = ents.Create("prop_physics")
			if not IsValid(gib) then continue end

			gib:SetModel(v[1])
			gib:SetPos(pos + VectorRand() * 12)
			gib:SetAngles(AngleRand())
			gib:Spawn()
			gib:SetCollisionGroup(COLLISION_GROUP_DEBRIS) -- don't hit players

			local phys = gib:GetPhysicsObject()
			if IsValid(phys) then
				phys:Wake()
				phys:SetVelocity(VectorRand() * 450 + Vector(0, 0, 300) + push)
				phys:AddAngleVelocity(VectorRand() * 800)
			end

			SafeRemoveEntityDelayed(gib, 15)
		end
	end
end

hg.GoreExplode = GoreExplode

local function CenterPos(ply)
	local rag = ply.FakeRagdoll
	if IsValid(rag) then return rag:WorldSpaceCenter() end
	return ply:WorldSpaceCenter()
end

local JunkProps = {
	"models/props_junk/watermelon01.mdl",
	"models/props_junk/TrafficCone001a.mdl",
	"models/props_junk/terracotta01.mdl",
	"models/props_interiors/pot01a.mdl",
	"models/props_junk/garbage_metalcan002a.mdl",
	"models/Gibs/HGIBS.mdl",
	"models/props_c17/doll01.mdl",
	"models/props_c17/oildrum001.mdl",
	"models/props_junk/TrashBin01a.mdl",
	"models/props/cs_italy/bananna_bunch.mdl", -- CSS; skipped if not mounted
	"models/props_junk/wood_pallet001a.mdl",
}

-------------------------------------------------------------------------------
-- The kills
-------------------------------------------------------------------------------

hg.GuiltKills = {}
local KILLS = hg.GuiltKills

KILLS.dissolve = {
	name = "Dissolve",
	func = function(ply)
		local pos = CenterPos(ply)

		sound.Play(SND.vent, pos, 80, 100, 0.4)
		sound.Play("weapons/physcannon/energy_disintegrate" .. math.random(4, 5) .. ".wav", pos, 90, 100, 1)
		sound.Play("weapons/physcannon/energy_sing_explosion2.wav", pos, 85, 100, 1)

		local ed = EffectData()
		ed:SetOrigin(pos)
		util.Effect("cball_explode", ed, true, true)

		ply:SetArmor(0)
		ply:Kill()

		local rag = DeathBody(ply)
		if rag then Dissolve(rag) end
	end
}

KILLS.fart = {
	name = "Fart",
	func = function(ply)
		local pos = CenterPos(ply)

		ply:Kill()
		RemoveBody(ply)

		sound.Play(SND.fart, pos, 90, 110, 1)

		local effectdata = EffectData()
		effectdata:SetOrigin(pos)
		util.Effect("HelicopterMegaBomb", effectdata, true, true)

		GoreExplode(pos)
		util.ScreenShake(pos, 8, 40, 0.6, 600)
	end
}

KILLS.skull = {
	name = "Skull",
	func = function(ply)
		if IsValid(ply.FakeRagdoll) then
			-- Ragdolled: can't do the zombie walk, just burn
			ply.FakeRagdoll:Ignite(3)
		else
			ply:SetModel("models/player/skeleton.mdl")
			ply:ConCommand("act zombie")
			ply:Ignite(3)
		end

		ply:EmitSound(SND.skull, 80, 100, 1)

		timer.Create(TimerName(ply), 1.4, 1, function()
			if IsValid(ply) and ply:Alive() then ply:Kill() end
		end)
	end
}

KILLS.kys = {
	name = "You Should *Keep Yourself Safe*",
	func = function(ply)
		ply:SetWalkSpeed(50)
		ply:SetRunSpeed(100)
		ply:EmitSound(SND.kys, 80, 100, 1)

		timer.Create(TimerName(ply), 2, 1, function()
			if not IsValid(ply) or not ply:Alive() then return end

			local pos = CenterPos(ply)

			local effectdata = EffectData()
			effectdata:SetOrigin(pos)
			effectdata:SetScale(15)
			effectdata:SetMagnitude(5)
			effectdata:SetRadius(5)
			util.Effect("Sparks", effectdata, true, true)

			sound.Play(SND.kys2, pos, 90, 100, 1)

			ply:Kill()
			RemoveBody(ply)

			GoreExplode(pos)
			util.ScreenShake(pos, 8, 40, 0.6, 600)
		end)
	end
}

KILLS.junk = {
	name = "Become Junk",
	func = function(ply)
		local pos = BodyPos(ply)

		ply:Kill()
		RemoveBody(ply)

		sound.Play(SND.junk, pos, 80, 100, 1)

		local models = {}
		for _, mdl in ipairs(JunkProps) do
			if util.IsValidModel(mdl) then models[#models + 1] = mdl end
		end
		if #models == 0 then return end

		local prop = ents.Create("prop_physics")
		if not IsValid(prop) then return end

		prop:SetModel(models[math.random(#models)])
		prop:SetPos(pos + Vector(0, 0, 25))
		prop:Spawn()
		prop:SetOwner(ply)
		prop:SetCollisionGroup(COLLISION_GROUP_WEAPON) -- don't let the junk hurt anyone

		local phys = prop:GetPhysicsObject()
		if IsValid(phys) then phys:SetVelocity(Vector(0, 255, 0)) end

		SafeRemoveEntityDelayed(prop, 4)
	end
}

local function Launch(rag, vel, spin)
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			phys:EnableDrag(false)
			phys:SetDamping(0, 0)
			phys:Wake()
			phys:SetVelocity(vel)
			if spin then phys:AddAngleVelocity(spin) end
		end
	end
end

KILLS.slap = {
	name = "Slap",
	func = function(ply)
		local pos = CenterPos(ply)
		local back = -Angle(0, ply:EyeAngles().y, 0):Forward()

		ply:Kill()

		sound.Play(SND.slap, pos, 100, 100, 1)
		sound.Play("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", pos, 90, 90, 1)
		util.ScreenShake(pos, 10, 40, 0.5, 500)

		-- Send the real body FLYING (keeps clothes/loot)
		local rag = DeathBody(ply)
		if not rag then return end

		-- Mostly up and back so it doesn't just faceplant into the nearest wall.
		-- ~3900 u/s is right at Source's physics speed cap.
		local vel = back * 2600 + Vector(0, 0, 2900)
		local spin = VectorRand() * 3000

		util.SpriteTrail(rag, 0, Color(255, 255, 255, 180), false, 30, 0, 1.5, 1 / 30 * 0.5, "trails/smoke")

		-- Re-apply for a few ticks: the death ragdoll is brand new this tick and
		-- homigrad's ragdoll setup can eat the first push
		Launch(rag, vel, spin)
		for _, delay in ipairs({0, 0.03, 0.06, 0.1}) do
			timer.Simple(delay, function()
				if IsValid(rag) then Launch(rag, vel) end
			end)
		end
	end
}

local KillIDs = table.GetKeys(KILLS)

-------------------------------------------------------------------------------
-- API
-------------------------------------------------------------------------------

-- Kill ply with a guilt punishment. id is optional (random if nil). Returns the kill's display name.
function hg.GuiltPunish(ply, id)
	if not IsValid(ply) or not ply:Alive() or ply.GuiltPunishing then return end

	local kill = KILLS[id or KillIDs[math.random(#KillIDs)]]
	if not kill then return end

	ply.GuiltPunishing = true

	local ok, err = pcall(kill.func, ply)
	if not ok then
		ErrorNoHalt("[homigrad] guilt kill failed: " .. tostring(err) .. "\n")
		if ply:Alive() then ply:Kill() end
	end

	return kill.name
end

hook.Add("PlayerDeath", "hg_guiltkills", function(ply)
	timer.Remove(TimerName(ply))
	ply.GuiltPunishing = nil
end)

hook.Add("PlayerSilentDeath", "hg_guiltkills", function(ply)
	timer.Remove(TimerName(ply))
	ply.GuiltPunishing = nil
end)

hook.Add("PlayerSpawn", "hg_guiltkills", function(ply)
	timer.Remove(TimerName(ply))
	ply.GuiltPunishing = nil
end)

-- Superadmin test: hg_guiltkill [dissolve|fart|skull|kys|junk|slap] [player name]
concommand.Add("hg_guiltkill", function(ply, cmd, args)
	if IsValid(ply) and not ply:IsSuperAdmin() then return end

	local id = args[1]
	if id and not KILLS[id] then
		local msg = "Kills: " .. table.concat(KillIDs, ", ")
		if IsValid(ply) then ply:ChatPrint(msg) else print(msg) end
		return
	end

	local target = args[2] and player.GetListByName(args[2])[1] or ply
	if not IsValid(target) then return end

	hg.GuiltPunish(target, id)
end)
