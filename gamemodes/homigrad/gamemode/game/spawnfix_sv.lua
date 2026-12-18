-- Stops players spawning inside each other (and dying from it) at round start.
--  * after anyone spawns, if they're overlapping another player they get moved to the
--    nearest free spot (reachable from where they were, with ground under it)
--  * crush / prop / fall damage is ignored for the first few seconds after spawning

hg = hg or {}

local SPAWN_PROTECT = 3

local function HullOf(ply)
	local mins, maxs = ply:GetHull()
	if ply:Crouching() then mins, maxs = ply:GetHullDuck() end
	return mins, maxs
end

local function SpotIsFree(ply, pos, mins, maxs)
	local tr = util.TraceHull({
		start = pos,
		endpos = pos,
		mins = mins,
		maxs = maxs,
		mask = MASK_PLAYERSOLID,
		filter = ply,
	})
	return not tr.Hit and not tr.StartSolid
end

local function OverlapsPlayer(ply, pos, mins, maxs)
	for _, ent in ipairs(ents.FindInBox(pos + mins, pos + maxs)) do
		if ent ~= ply and ent:IsPlayer() and ent:Alive() then return true end
	end
	return false
end

local function HasGround(pos)
	local tr = util.TraceLine({start = pos + Vector(0, 0, 4), endpos = pos - Vector(0, 0, 96), mask = MASK_PLAYERSOLID_BRUSHONLY})
	return tr.Hit, tr.HitPos
end

function hg.FindFreeSpot(ply, origin)
	local mins, maxs = HullOf(ply)
	if SpotIsFree(ply, origin, mins, maxs) and not OverlapsPlayer(ply, origin, mins, maxs) then return origin end

	local eye = origin + Vector(0, 0, 36)

	for radius = 40, 480, 40 do
		local steps = math.max(8, math.floor(radius / 10))
		for i = 0, steps - 1 do
			local a = (i / steps) * math.pi * 2
			local candidate = origin + Vector(math.cos(a) * radius, math.sin(a) * radius, 0)

			-- stay on the same side of walls
			local los = util.TraceLine({start = eye, endpos = candidate + Vector(0, 0, 36), mask = MASK_PLAYERSOLID_BRUSHONLY})
			if not los.Hit then
				local ground, groundPos = HasGround(candidate)
				if ground then
					candidate = groundPos + Vector(0, 0, 2)
					if SpotIsFree(ply, candidate, mins, maxs) and not OverlapsPlayer(ply, candidate, mins, maxs) then
						return candidate
					end
				end
			end
		end
	end
end

function hg.UnstuckPlayer(ply)
	if not IsValid(ply) or not ply:Alive() then return end
	if ply:Team() == 1002 or ply:GetMoveType() == MOVETYPE_NOCLIP then return end
	if IsValid(ply.FakeRagdoll) then return end

	local pos = ply:GetPos()
	local mins, maxs = HullOf(ply)
	if SpotIsFree(ply, pos, mins, maxs) then return end

	local spot = hg.FindFreeSpot(ply, pos)
	if spot then
		ply:SetPos(spot)
		ply:SetLocalVelocity(vector_origin)
	end
end

hook.Add("PlayerSpawn", "hg_spawnfix", function(ply)
	-- getting up from a ragdoll also "spawns" the player: leave that alone
	if PLYSPAWN_OVERRIDE then return end

	ply.hg_SpawnTime = CurTime()

	-- round code sets the spawn position right after Spawn(), so check a moment later.
	-- Spread the checks out a little so people sharing a spot get moved one by one.
	local delay = 0.05 + (ply:EntIndex() % 8) * 0.02
	timer.Simple(delay, function() hg.UnstuckPlayer(ply) end)
	timer.Simple(delay + 0.4, function() hg.UnstuckPlayer(ply) end)
end)

hook.Add("EntityTakeDamage", "hg_spawnfix", function(ent, dmg)
	if not ent:IsPlayer() then return end
	if not ent.hg_SpawnTime or CurTime() - ent.hg_SpawnTime > SPAWN_PROTECT then return end

	local attacker = dmg:GetAttacker()
	local fromWorld = not IsValid(attacker) or attacker:IsWorld() or attacker == ent
	local fromBody = IsValid(attacker) and (attacker:IsPlayer() or attacker:GetClass() == "prop_ragdoll") and dmg:IsDamageType(DMG_CRUSH)

	if dmg:IsDamageType(DMG_CRUSH) and (fromWorld or fromBody) or dmg:IsFallDamage() then
		return true
	end
end)
