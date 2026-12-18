-- Port of Z-City's bot_fear (admin "Snatch") for homigrad.
-- An invisible thing grabs the victim's body, works out a path to somewhere no one can see,
-- drags them there by the feet (opening and closing doors on the way) and, once nobody
-- can see them anymore, they're gone.
AddCSLuaFile()

ENT.Type = "anim"
ENT.Spawnable = false
ENT.AdminOnly = true

if not SERVER then return end

ENT.TimeBetweenStep = 0.5

local function GetCurrentCharacter(ply)
	if IsValid(ply.FakeRagdoll) then return ply.FakeRagdoll end
	return ply
end

local function StunPlayer(ply, time)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
	if not IsValid(ply.FakeRagdoll) and Faking then Faking(ply) end
	timer.Create("StunTime" .. ply:EntIndex(), time or 3, 1, function() end)
end

local function AlivePlayers()
	local list = {}
	for _, ply in player.Iterator() do
		if ply:Alive() and ply:Team() ~= 1002 and ply:Team() ~= TEAM_SPECTATOR then list[#list + 1] = ply end
	end
	return list
end

local function isVisible(from, to, filter, mask)
	if not from or not to then return false end
	return not util.TraceLine({start = from, endpos = to, filter = filter, mask = mask}).Hit
end

local function hgIsDoor(ent)
	if not IsValid(ent) then return false end
	local class = ent:GetClass()
	return class == "prop_door_rotating" or class == "func_door" or class == "func_door_rotating"
end

local function DoorIsOpen(door)
	if door:GetClass() == "prop_door_rotating" then
		return door:GetInternalVariable("m_eDoorState") ~= 0
	end
	return door:GetInternalVariable("m_toggle_state") == 0
end

local function fastUseDoor(door, victim)
	local old = door:GetInternalVariable("Speed")
	door:SetSaveValue("Speed", 1000)
	door:Use(victim, victim)
	if old then door:SetSaveValue("Speed", old) end
end

local function ShadowControl(ent, physBone, secondsToArrive, pos, maxSpeed, maxSpeedDamp)
	local phys = ent:GetPhysicsObjectNum(physBone)
	if not IsValid(phys) then return end

	phys:Wake()
	phys:ComputeShadowControl({
		secondstoarrive = secondsToArrive,
		pos = pos,
		angle = phys:GetAngles(),
		maxangular = 0,
		maxangulardamp = 0,
		maxspeed = maxSpeed,
		maxspeeddamp = maxSpeedDamp,
		dampfactor = 0.8,
		teleportdistance = 0,
		deltatime = FrameTime()
	})
end

local function not_visible_to_players(vec, victim)
	for _, ply in ipairs(AlivePlayers()) do
		if ply == victim then continue end
		if isVisible(ply:EyePos(), vec, {ply, victim, victim.FakeRagdoll}, MASK_SOLID_BRUSHONLY) then
			return false
		end
	end
	return true
end

function ENT:Initialize()
	self:SetModel("models/props_junk/PropaneCanister001a.mdl")
	self:SetCollisionGroup(COLLISION_GROUP_VEHICLE_CLIP)
	self:SetNoDraw(true)

	self.CreationTime = CurTime()
	self.Path = {}
	self.PathIndex = 1
	self.OpenDoorIds = {}
	self.TotalLen = 0
	self.Stuck = 0

	if IsValid(self.Victim) then
		StunPlayer(self.Victim, 3)
		local ent = GetCurrentCharacter(self.Victim)
		self:SetPos(ent:GetPos() + vector_up * 32)
	end
end

function ENT:FindGeneralDirection()
	local pos = self:GetPos()
	local sum = Vector(pos)

	for _, ply in ipairs(AlivePlayers()) do
		if ply == self.Victim then continue end
		sum:Add((pos - ply:GetPos()) * math.max(1, 100 - pos:Distance(ply:GetPos())))
	end

	return (sum - pos):GetNormalized()
end

local hull = Vector(1, 1, 1)

function ENT:FindHidingSpot()
	if (self.NextTimeFind or 0) > CurTime() then return end
	self.NextTimeFind = CurTime() + 0.25

	local tr = {
		mins = -hull,
		maxs = hull,
		collisiongroup = COLLISION_GROUP_WEAPON,
		filter = ents.GetAll(),
	}

	local paths = {}
	self.PathIndex = 1
	self.StartMoveTime = CurTime()

	local general_direction = self:FindGeneralDirection()
	general_direction[3] = 0

	local found = false

	for k = 1, 30 do
		paths[k] = paths[k] or {self:GetPos()}
		local path = paths[k]

		for i = 1, 20 do
			if found then break end

			local maxa = 8
			for j = 1, maxa do
				tr.start = path[#path]
				local ang = j * math.pi / maxa * 2 + math.atan2(general_direction[1], general_direction[2])
				tr.endpos = tr.start + Vector(math.sin(ang) * 250, math.cos(ang) * 250, 0)

				local vec = util.TraceHull(tr).HitPos

				if not_visible_to_players(vec, self.Victim) then
					path[#path + 1] = vec
					found = k
					break
				end
			end

			tr.start = path[#path]
			tr.endpos = tr.start + LerpVector(math.Rand(0.25, 0.75), Vector(math.random(-5, 5) * 50, math.random(-5, 5) * 50, (k - 15)), general_direction * math.random(0, 5) * 50)

			path[#path + 1] = util.TraceHull(tr).HitPos
		end
	end

	local path = found and paths[found] or table.Random(paths)

	-- simplify path
	self.Path = {}
	for i = 1, #path do
		local last = self.Path[#self.Path]
		if not last or not path[i + 1] or not isVisible(last, path[i + 1], {self.Victim}, MASK_SOLID_BRUSHONLY) then
			self.Path[#self.Path + 1] = path[i]
		end
	end

	self.OpenDoorIds = {}

	for i = 1, #self.Path - 1 do
		local a, b = self.Path[i], self.Path[i + 1]
		local t = util.QuickTrace(a, b - a, {self, self.Victim})

		if not hgIsDoor(t.Entity) then
			t = util.QuickTrace(a + (b - a) * 0.5, (b - a):Angle():Right() * 1000, {self, self.Victim})
		end
		if not hgIsDoor(t.Entity) then
			t = util.QuickTrace(a + (b - a) * 0.5, (b - a):Angle():Right() * -1000, {self, self.Victim})
		end

		if hgIsDoor(t.Entity) and not DoorIsOpen(t.Entity) then
			self.OpenDoorIds[i] = t.Entity
		end
	end

	if #self.Path <= 2 then
		self.Stuck = self.Stuck + 1

		if self.Stuck > 5 then
			self:Remove()
			return
		else
			self:SetPos(self.Victim:GetPos())
		end
	end

	self.TotalLen = self.TotalLen + (self.Path[1] - self.Path[math.Clamp(2, 1, #self.Path)]):Length()
	self.HidingSpot = self.Path[#self.Path]
	self.IsHidingSpotCovered = found
end

function ENT:GetAnimpos()
	local i = self.PathIndex
	local p1, p2 = self.Path[i], self.Path[math.min(i + 1, #self.Path)]
	if not p2 or not p1 then return 0 end
	local time = math.max(self.TimeBetweenStep * (p2 - p1):Length() * 0.01, 0.01)
	return (time - math.Clamp(self.StartMoveTime + time - CurTime(), 0, time)) / time
end

function ENT:MovingToPos()
	local len = #self.Path
	if len == 0 then return end
	if self.PathIndex > len then return self.Path[len] end

	local i = self.PathIndex
	return LerpVector(self:GetAnimpos(), self.Path[i], self.Path[math.min(i + 1, len)])
end

local dragBones = {"ValveBiped.Bip01_L_Foot", "ValveBiped.Bip01_R_Foot"}

function ENT:Think()
	local victim = self.Victim
	if not IsValid(victim) or not victim:Alive() then self:Remove() return end

	self:NextThink(CurTime())

	if self.CreationTime + 1 > CurTime() then return true end

	if not self.HidingSpot then self:FindHidingSpot() end
	if not IsValid(self) then return end

	local i = self.PathIndex
	local p1, p2 = self.Path[i], self.Path[math.min(i + 1, #self.Path)]
	if not p1 or not p2 then return true end

	if self:GetAnimpos() >= 1 then
		self.PathIndex = i + 1
		self.StartMoveTime = CurTime()
	end

	if self.PathIndex > #self.Path then
		self:FindHidingSpot()
		if not IsValid(self) then return end
	end

	local movingpos = self:MovingToPos()
	if movingpos then
		movingpos[3] = victim:GetPos()[3] + 32
		self:SetPos(movingpos)
	end

	StunPlayer(victim, 3)
	local ent = GetCurrentCharacter(victim)

	if (self.NextTryKill or 0) < CurTime() then
		self.NextTryKill = CurTime() + 1

		local head = ent:LookupBone("ValveBiped.Bip01_Head1")
		local headPos = head and ent:GetBonePosition(head) or ent:WorldSpaceCenter()

		-- head is the last part to leave sight since we're dragging by the feet
		if not_visible_to_players(headPos, victim) then
			if hg.RemoveWithoutTrace then hg.RemoveWithoutTrace(victim) else victim:KillSilent() end
			self:Remove()
			return
		end
	end

	if ent ~= victim and ent:IsRagdoll() then
		local fwd = (p2 - p1):Angle()

		local dirs = {fwd:Forward() * 500, fwd:Forward() * -500, fwd:Right() * 125 + fwd:Forward() * -500, fwd:Right() * -125 + fwd:Forward() * -500}
		for k, dir in ipairs(dirs) do
			local t = util.QuickTrace(ent:GetPos(), dir, {self, ent})
			local door = t.Entity
			if hgIsDoor(door) and not door:GetNoDraw() then
				local open = DoorIsOpen(door)
				-- open doors ahead, close them behind
				if (k == 1 and not open) or (k > 1 and open) then
					fastUseDoor(door, victim)
				end
			end
		end

		local pos = self:GetPos() - vector_up * 16
		for _, name in ipairs(dragBones) do
			local bone = ent:LookupBone(name)
			if bone then ShadowControl(ent, ent:TranslateBoneToPhysBone(bone), 0.01, pos, 150000, 150) end
		end
	end

	return true
end

function ENT:OnRemove()
	if IsValid(self.Victim) then self.Victim.hg_Snatched = nil end
end
