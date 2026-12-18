-- Admin context-menu (hold C, right click) actions.
-- Mirrors Chudmorse / Z-City's admintools/sh_player_properties.lua, adapted to homigrad's systems.

hg = hg or {}

if not properties then require("properties") end

local plyMeta = FindMetaTable("Player")

function plyMeta:ZCTools_GetAccess(bSAdmin)
	if bSAdmin then return self:IsSuperAdmin() end
	return self:IsAdmin()
end

-- Living player behind an entity (the player, or their fake ragdoll)
local function RagdollOwner(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end

	if ent:IsRagdoll() then
		local c = ent:GetNWEntity("RagdollController")
		if IsValid(c) and c:IsPlayer() then return c end
	end
end

local function TargetName(ent)
	local ply = RagdollOwner(ent)
	return IsValid(ply) and ply:Nick() or "player"
end

local function check(self, ent, ply)
	if not IsValid(ply) or not ply:ZCTools_GetAccess() then return false end
	if not IsValid(ent) then return false end
	if ent:IsPlayer() then return true end

	local pEnt = RagdollOwner(ent)
	if ent:IsRagdoll() and pEnt and pEnt:Alive() then return true end

	return false
end

-- Any body that isn't a living player's fake ragdoll
local function bodyCheck(self, ent, ply)
	if not IsValid(ply) or not ply:ZCTools_GetAccess() then return false end
	if not IsValid(ent) or not ent:IsRagdoll() then return false end

	local pEnt = RagdollOwner(ent)
	if pEnt and pEnt:Alive() then return false end

	return true
end

local function DeadOwner(body)
	local o = body:GetNWEntity("hg_DeadOwner")
	if IsValid(o) and o:IsPlayer() then return o end
end

local function Confirm(text, onYes)
	Derma_Query(text, "Are you sure?", "Yes", onYes, "No")
end

local function Log(admin, text)
	print(tostring(IsValid(admin) and admin:Nick() or admin) .. " " .. text)
end

-------------------------------------------------------------------------------
-- Server helpers
-------------------------------------------------------------------------------

local function ForceGetUp(t)
	local idx = t:EntIndex()
	timer.Remove("StunTime" .. idx)
	timer.Remove("StunEffect" .. idx)
	timer.Remove("faketimer" .. idx)

	if IsValid(t.FakeRagdoll) and Faking then Faking(t) end
end

local function ResetOrganism(t)
	t.Blood = 5000
	t.Bloodlosing = 0
	t.IsBleeding = false
	t.arterybleeding = nil
	t.arterybloodlosing = 0

	t.InternalBleeding = nil
	t.InternalBleeding2 = nil
	t.InternalBleeding3 = nil
	t.InternalBleeding4 = nil
	t.InternalBleeding5 = nil

	t.pain = 0
	t.painlosing = 1
	t.dmgimpulse = 0
	t.stamina = 100
	t.o2 = 1

	t.LeftLeg = 1
	t.RightLeg = 1
	t.LeftArm = 1
	t.RightArm = 1

	t.brokenspine = false
	t.heartstop = false
	t.unconscious = false
	t.poisoned = false
	t.poisoned2 = false

	if isnumber(t.adrenaline) then t.adrenaline = 0 end

	t.hg_Brain = 0
	t:SetNWFloat("hg_Brain", 0)

	t:SetHealth(t:GetMaxHealth())
	t:SetDSP(0)
	t:ConCommand("soundfade 0 1")

	if util.NetworkStringToID("info_blood") ~= 0 then
		net.Start("info_blood")
		net.WriteFloat(t.Blood)
		net.Send(t)
	end
end

-- Respawn a player into a body (Z-City style): they wake up lying exactly where the body was,
-- with the body's look and gear, briefly stunned before they can get up.
local function SnapshotPose(body)
	local pose = {}
	for i = 0, body:GetPhysicsObjectCount() - 1 do
		local phys = body:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			pose[body:GetBoneName(body:TranslatePhysBoneToBone(i))] = {phys:GetPos(), phys:GetAngles()}
		end
	end
	return pose
end

local function ApplyPose(rag, pose)
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		local p = IsValid(phys) and pose[rag:GetBoneName(rag:TranslatePhysBoneToBone(i))]
		if p then
			phys:SetPos(p[1])
			phys:SetAngles(p[2])
			phys:SetVelocity(vector_origin)
			phys:Wake()
		end
	end
end

local function RespawnIntoBody(ply, body)
	if not IsValid(ply) or not IsValid(body) then return end

	local pos, ang = body:GetPos(), body:GetAngles()
	local model, skin = body:GetModel(), body:GetSkin()
	local bodygroups = {}
	for i = 0, body:GetNumBodyGroups() - 1 do bodygroups[i] = body:GetBodygroup(i) end
	local color = body.hg_PlayerColor
	local pose = SnapshotPose(body)
	local info = body.Info

	if ply:Alive() then ply:KillSilent() end

	timer.Simple(0.1, function()
		if not IsValid(ply) then return end
		if IsValid(body) then body:Remove() end

		ply:Spawn()

		timer.Simple(0.1, function()
			if not IsValid(ply) or not ply:Alive() then return end

			ply:SetPos(pos + Vector(0, 0, 8))
			ply:SetEyeAngles(Angle(0, ang.y, 0))

			if model and model ~= "" then
				ply:SetModel(model)
				ply:SetSubMaterial()
				ply:SetSkin(skin or 0)
				for i, v in pairs(bodygroups) do ply:SetBodygroup(i, v) end
			end

			if color then ply:SetPlayerColor(color) end

			-- carry over what the body had on it
			ply:Give("weapon_hands")
			if istable(info) then
				if istable(info.Weapons) then
					for class in pairs(info.Weapons) do
						if isstring(class) and class ~= "weapon_hands" then ply:Give(class) end
					end
				end
				if istable(info.Ammo) then
					for ammo, count in pairs(info.Ammo) do ply:SetAmmo(count, ammo) end
				end
			end
			ply:SelectWeapon("weapon_hands")

			-- lie down in the body's pose, then a short stun
			if Faking and not IsValid(ply.FakeRagdoll) then Faking(ply) end

			timer.Simple(0, function()
				if not IsValid(ply) then return end
				local rag = ply.FakeRagdoll
				if IsValid(rag) then ApplyPose(rag, pose) end
				timer.Create("StunTime" .. ply:EntIndex(), 3, 1, function() end)
			end)
		end)
	end)
end

hg.RespawnIntoBody = RespawnIntoBody

if SERVER then
	local function BodyOf(ply)
		return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	end

	local function HeadPos(ent)
		local bone = ent:LookupBone("ValveBiped.Bip01_Head1")
		local pos = bone and ent:GetBonePosition(bone)
		return pos or (ent:GetPos() + ent:OBBCenter())
	end

	-- Kill + get rid of the body entirely
	function hg.RemoveWithoutTrace(ply)
		if not IsValid(ply) then return end
		ply.hg_Snatched = nil

		local rag = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply:GetNWEntity("Ragdoll")

		if ply:Alive() then ply:KillSilent() end
		if IsValid(rag) then rag:Remove() end

		timer.Simple(0, function()
			if not IsValid(ply) then return end
			local r = ply:GetNWEntity("Ragdoll")
			if IsValid(r) then r:Remove() end
		end)
	end

	---------------------------------------------------------------------------
	-- Vomit (homigrad has no stomach, so this is visual + a stamina/pain hit)
	---------------------------------------------------------------------------

	function hg.Vomit(ply)
		if not IsValid(ply) or not ply:Alive() then return end

		local body = BodyOf(ply)
		ply:ChatPrint("You throw up.")
		ply:ViewPunch(Angle(12, 0, 0))
		ply.stamina = math.max((ply.stamina or 100) - 30, 0)
		ply.pain = (ply.pain or 0) + 10

		body:EmitSound("npc/barnacle/barnacle_digesting" .. math.random(1, 2) .. ".wav", 70, 110)

		local n = 0
		timer.Create("hg_vomit" .. ply:EntIndex(), 0.12, 14, function()
			if not IsValid(ply) then return end
			n = n + 1
			local b = BodyOf(ply)
			local origin = HeadPos(b)
			local fwd = b == ply and ply:EyeAngles():Forward() or b:GetAngles():Forward()

			local ed = EffectData()
			ed:SetOrigin(origin + fwd * 4)
			ed:SetNormal((fwd + Vector(0, 0, -0.6)):GetNormalized())
			ed:SetColor(BLOOD_COLOR_YELLOW)
			ed:SetScale(6)
			ed:SetMagnitude(4)
			ed:SetFlags(3)
			util.Effect("bloodspray", ed, true, true)

			if n % 3 == 0 then
				local tr = util.TraceLine({
					start = origin,
					endpos = origin + fwd * 40 + Vector(math.Rand(-8, 8), math.Rand(-8, 8), -120),
					filter = {ply, b}
				})
				if tr.Hit then util.Decal("BeerSplash", tr.HitPos + tr.HitNormal, tr.HitPos - tr.HitNormal) end
				b:EmitSound("ambient/water/water_spray" .. math.random(1, 3) .. ".wav", 60, math.random(90, 110), 0.5)
			end
		end)
	end

	---------------------------------------------------------------------------
	-- Amputation (uses homigrad's own gib system on the fake ragdoll)
	---------------------------------------------------------------------------

	local ampBones = {
		[1] = {"ValveBiped.Bip01_Head1"},
		[2] = {"ValveBiped.Bip01_L_UpperArm", "LeftArm"},
		[3] = {"ValveBiped.Bip01_R_UpperArm", "RightArm"},
		[4] = {"ValveBiped.Bip01_L_Thigh", "LeftLeg"},
		[5] = {"ValveBiped.Bip01_R_Thigh", "RightLeg"},
	}

	function hg.Amputate(ply, limb)
		local data = ampBones[limb]
		if not data or not IsValid(ply) or not ply:Alive() then return end
		if not Gib_Input then return end

		if not IsValid(ply.FakeRagdoll) and Faking then Faking(ply) end

		timer.Simple(0, function()
			if not IsValid(ply) then return end
			local rag = ply.FakeRagdoll
			if not IsValid(rag) then return end

			local bone = rag:LookupBone(data[1])
			if not bone then return end
			local pos = rag:GetBonePosition(bone) or rag:GetPos()

			local dmg = DamageInfo()
			dmg:SetDamage(100)
			dmg:SetDamageType(DMG_SLASH)
			dmg:SetDamagePosition(pos)
			dmg:SetDamageForce(VectorRand() * 50)
			dmg:SetAttacker(game.GetWorld())
			dmg:SetInflictor(game.GetWorld())

			Gib_Input(rag, bone, dmg)

			if limb == 1 then
				ply:Kill()
			else
				ply[data[2]] = 0
				ply.pain = (ply.pain or 0) + 150
			end
		end)
	end

	---------------------------------------------------------------------------
	-- Snatch (like Z-City's bot_fear): the victim is knocked down and dragged
	-- away from everyone; once no living player can see them, they vanish.
	---------------------------------------------------------------------------

	local snatched = {}

	function hg.Snatch(ply)
		if not IsValid(ply) or not ply:Alive() then return end

		if not IsValid(ply.FakeRagdoll) and Faking then Faking(ply) end

		ply.hg_Snatched = {start = CurTime(), dir = VectorRand(), nextCheck = CurTime() + 2}
		ply.hg_Snatched.dir.z = 0
		ply.hg_Snatched.dir:Normalize()
		snatched[ply] = true

		BodyOf(ply):EmitSound("npc/stalker/go_alert2a.wav", 75, 70)
	end

	hook.Add("Fake Up", "hg_adminprops_snatch", function(ply)
		if ply.hg_Snatched then return false end
	end)

	local function AwayDirection(ply, pos)
		local dir = Vector(0, 0, 0)
		for _, other in player.Iterator() do
			if other == ply or not other:Alive() or other:Team() == 1002 then continue end
			local diff = pos - other:GetPos()
			local dist = math.max(diff:Length(), 50)
			diff.z = 0
			dir:Add(diff:GetNormalized() * (1000 / dist))
		end
		dir.z = 0
		return dir:IsZero() and nil or dir:GetNormalized()
	end

	local function VisibleToAnyone(ply, pos, rag)
		for _, other in player.Iterator() do
			if other == ply or not other:Alive() or other:Team() == 1002 then continue end
			local eye = other:EyePos()
			if eye:DistToSqr(pos) > 4000 * 4000 then continue end

			local tr = util.TraceLine({start = eye, endpos = pos, mask = MASK_SOLID_BRUSHONLY})
			if not tr.Hit then return true end
		end
		return false
	end

	hook.Add("Think", "hg_adminprops_snatch", function()
		for ply in pairs(snatched) do
			local data = IsValid(ply) and ply.hg_Snatched
			if not data or not ply:Alive() then
				snatched[ply] = nil
				if IsValid(ply) then ply.hg_Snatched = nil end
				continue
			end

			local rag = ply.FakeRagdoll
			if not IsValid(rag) then
				if CurTime() - data.start > 5 then
					snatched[ply] = nil
					hg.RemoveWithoutTrace(ply)
				elseif Faking and (data.nextFake or 0) < CurTime() then
					data.nextFake = CurTime() + 0.5
					Faking(ply)
				end
				continue
			end

			local headBone = rag:LookupBone("ValveBiped.Bip01_Head1")
			local headPhys = headBone and rag:GetPhysicsObjectNum(rag:TranslateBoneToPhysBone(headBone))
			if not IsValid(headPhys) then headPhys = rag:GetPhysicsObject() end
			if not IsValid(headPhys) then continue end

			local pos = headPhys:GetPos()

			local away = AwayDirection(ply, pos)
			if away then data.dir = LerpVector(0.05, data.dir, away):GetNormalized() end

			-- steer around walls
			local tr = util.TraceHull({
				start = pos, endpos = pos + data.dir * 48,
				mins = Vector(-6, -6, -6), maxs = Vector(6, 6, 6),
				filter = {ply, rag}, mask = MASK_SOLID_BRUSHONLY
			})
			if tr.Hit then
				local a = data.dir:Angle()
				a:RotateAroundAxis(Vector(0, 0, 1), math.random(0, 1) == 1 and 90 or -90)
				data.dir = a:Forward()
				data.dir.z = 0
			end

			local vel = data.dir * 220
			vel.z = 40
			headPhys:SetVelocity(vel)
			local pelvis = rag:GetPhysicsObjectNum(0)
			if IsValid(pelvis) then pelvis:AddVelocity(data.dir * 15) end

			ply.pain = math.max(ply.pain or 0, 60)

			if CurTime() >= data.nextCheck then
				data.nextCheck = CurTime() + 1

				if not VisibleToAnyone(ply, pos, rag) or CurTime() - data.start > 30 then
					snatched[ply] = nil
					hg.RemoveWithoutTrace(ply)
				end
			end
		end
	end)

	---------------------------------------------------------------------------
	-- Lobotomy effects + limb state for the Break Limb menu
	---------------------------------------------------------------------------

	local nextLimb = 0
	hook.Add("Think", "hg_adminprops_status", function()
		local time = CurTime()
		if time < nextLimb then return end
		nextLimb = time + 0.5

		for _, ply in player.Iterator() do
			if not ply:Alive() then continue end

			local bits = 0
			if (ply.LeftArm or 1) < 1 then bits = bits + 2 end
			if (ply.RightArm or 1) < 1 then bits = bits + 4 end
			if (ply.LeftLeg or 1) < 1 then bits = bits + 8 end
			if (ply.RightLeg or 1) < 1 then bits = bits + 16 end
			if ply.brokenspine then bits = bits + 32 end
			if ply:GetNWInt("hg_BrokenLimbs", 0) ~= bits then ply:SetNWInt("hg_BrokenLimbs", bits) end

			local brain = ply.hg_Brain or 0
			if brain > 0 then
				if math.random() < brain * 0.6 then
					ply:ViewPunch(Angle(math.Rand(-1, 1), math.Rand(-1, 1), math.Rand(-1, 1)) * brain * 12)
				end
				if brain >= 0.5 and math.random() < (brain - 0.4) * 0.04 and not IsValid(ply.FakeRagdoll) and Faking then
					ply:ChatPrint("Your legs stop listening to you.")
					Faking(ply)
				end
			end
		end
	end)

	hook.Add("PlayerSpawn", "hg_adminprops_reset", function(ply)
		if PLYSPAWN_OVERRIDE then return end
		ply.hg_Brain = 0
		ply:SetNWFloat("hg_Brain", 0)
		ply.hg_Snatched = nil
		snatched[ply] = nil
	end)

	-- Remember who a dead body belonged to (homigrad clears RagdollController on death)
	hook.Add("PostPlayerDeath", "hg_adminprops_deadowner", function(ply)
		local rag = ply:GetNWEntity("Ragdoll")
		if not IsValid(rag) then return end

		rag:SetNWEntity("hg_DeadOwner", ply)
		rag.hg_PlayerColor = ply:GetPlayerColor()
	end)

end

if CLIENT then
	hook.Add("RenderScreenspaceEffects", "hg_adminprops_brain", function()
		local ply = LocalPlayer()
		if not IsValid(ply) or not ply:Alive() then return end
		local brain = ply:GetNWFloat("hg_Brain", 0)
		if brain <= 0 then return end

		DrawMotionBlur(0.1, math.min(brain * 1.2, 0.9), 0.01)
		DrawColorModify({
			["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
			["$pp_colour_brightness"] = 0,
			["$pp_colour_contrast"] = 1,
			["$pp_colour_colour"] = 1 - brain * 0.7,
			["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0
		})
	end)
end


-------------------------------------------------------------------------------
-- Client: player picker (Z-City's hg.DermaPlayerQuery)
-------------------------------------------------------------------------------

if CLIENT then
	function hg.DermaPlayerQuery(fSelected, strName, strDesc)
		local query = vgui.Create("DFrame")
		query:SetSize(300, 150)
		query:SetTitle(strName or "Player Query")

		local lbl = vgui.Create("DLabel", query)
		lbl:SetText(strDesc or "Select player")
		lbl:SetContentAlignment(5)
		lbl:DockMargin(5, 5, 5, 5)
		lbl:SizeToContents()
		lbl:Dock(TOP)

		local comboBox = vgui.Create("DComboBox", query)
		comboBox:Dock(TOP)
		comboBox:DockMargin(15, 5, 15, 5)
		comboBox:SetSize(200, 30)
		comboBox:SetValue("Select a player")
		comboBox.OnSelect = function(_, _, _, value) query.Selected = value end

		for _, v in player.Iterator() do
			comboBox:AddChoice(v:Name(), v)
		end

		local button = vgui.Create("DButton", query)
		button:SetText("Select")
		button:Dock(BOTTOM)
		button:DockMargin(15, 5, 15, 5)
		button:SetSize(200, 30)
		button.DoClick = function()
			if IsValid(query.Selected) then fSelected(query.Selected) end
			query:Close()
		end

		query:Center()
		query:MakePopup()

		return query
	end
end

-------------------------------------------------------------------------------
-- Player properties
-------------------------------------------------------------------------------

local function SimpleSend(self, ent)
	self:MsgStart()
		net.WriteEntity(ent)
	self:MsgEnd()
end

properties.Add("notify", {
	MenuLabel = "Notify",
	Order = 1,
	MenuIcon = "icon16/note_add.png",

	Filter = check,
	Action = function(self, ent)
		Derma_StringRequest("Notify " .. TargetName(ent), "Write a message", "", function(text)
			self:MsgStart()
				net.WriteEntity(ent)
				net.WriteString(string.sub(text, 1, 256))
			self:MsgEnd()
		end)
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		local text = net.ReadString()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		ent:ChatPrint(text)
		ent:PrintMessage(HUD_PRINTCENTER, text)
		ent:SendLua("surface.PlaySound('buttons/button15.wav')")
		Log(ply, "has notified " .. ent:Nick() .. " with the following message; " .. text)
	end
})

properties.Add("givegun", {
	MenuLabel = "Give",
	Order = 2,
	MenuIcon = "icon16/gun.png",

	Filter = check,
	Action = function(self, ent)
		Derma_StringRequest("Give " .. TargetName(ent), "Write a entity class name", "", function(text)
			self:MsgStart()
				net.WriteEntity(ent)
				net.WriteString(string.sub(string.Trim(text), 1, 64))
			self:MsgEnd()
		end)
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		local text = net.ReadString()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		local spawned = ent:Give(text)
		if not IsValid(spawned) then return end
		ent:SelectWeapon(text)
		Log(ply, "has given " .. ent:Nick() .. " a SWEP; " .. text)
	end
})

properties.Add("strip", {
	MenuLabel = "Strip",
	Order = 3,
	MenuIcon = "icon16/basket_delete.png",

	Filter = check,
	Action = function(self, ent)
		Confirm("The player will be stripped down to only their fists.", function() SimpleSend(self, ent) end)
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		ent:StripWeapons()
		ent.SlotBig, ent.SlotSmall = nil, nil
		ent:Give("weapon_hands")
		Log(ply, "has stripped " .. ent:Nick() .. " of their weapons.")
	end
})

properties.Add("fullstrip", {
	MenuLabel = "Full Strip",
	Order = 4,
	MenuIcon = "icon16/lorry_delete.png",

	Filter = check,
	Action = function(self, ent)
		Confirm("All weapons, including fists, will be stripped.", function() SimpleSend(self, ent) end)
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		ent:StripWeapons()
		ent:StripAmmo()
		ent.SlotBig, ent.SlotSmall = nil, nil
		Log(ply, "has full stripped " .. ent:Nick() .. " of their weapons and fist.")
	end
})

properties.Add("reset_org", {
	MenuLabel = "Reset organism",
	Order = 5,
	MenuIcon = "icon16/heart_add.png",

	Filter = check,
	Action = function(self, ent)
		Confirm("Organism will be new like a respawn", function() SimpleSend(self, ent) end)
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		ResetOrganism(ent)
		Log(ply, "reset the health of " .. ent:Nick())
	end
})

properties.Add("freeze", {
	MenuLabel = "Freeze",
	Order = 6,
	MenuIcon = "icon16/control_pause_blue.png",

	Filter = function(self, ent, ply)
		if not check(self, ent, ply) then return false end

		local pEnt = RagdollOwner(ent)
		local frozen = IsValid(pEnt) and pEnt:IsFrozen()
		self.MenuLabel = frozen and "Unfreeze" or "Freeze"
		self.MenuIcon = frozen and "icon16/control_pause.png" or "icon16/control_pause_blue.png"

		return true
	end,
	Action = SimpleSend,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		local freeze = not ent:IsFrozen()
		ent:Freeze(freeze)

		local rag = ent.FakeRagdoll
		if IsValid(rag) then
			for i = 0, rag:GetPhysicsObjectCount() - 1 do
				local phys = rag:GetPhysicsObjectNum(i)
				if IsValid(phys) then phys:EnableMotion(not freeze) end
			end
		end

		Log(ply, (freeze and "has frozen " or "has unfrozen ") .. ent:Nick())
	end
})

properties.Add("snatch", {
	MenuLabel = "Snatch",
	Order = 7,
	MenuIcon = "icon16/cross.png",

	Filter = function(self, ent, ply)
		if not check(self, ent, ply) then return false end
		local pEnt = RagdollOwner(ent)
		return IsValid(pEnt) and not pEnt.hg_Snatched
	end,
	Action = function(self, ent)
		Confirm("Something will drag the player away. Once no one can see them, they're gone.", function() SimpleSend(self, ent) end)
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		if hg.Snatch then hg.Snatch(ent) end
		Log(ply, "has snatched " .. ent:Nick())
	end
})

properties.Add("ragdollize", {
	MenuLabel = "Stun/Get up",
	Order = 8,
	MenuIcon = "icon16/anchor.png",

	Filter = check,
	Action = SimpleSend,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		if not IsValid(ent.FakeRagdoll) then
			Log(ply, "has stunned " .. ent:Nick())
			if Stun then Stun(ent) end
		else
			Log(ply, "has unstunned " .. ent:Nick())
			ForceGetUp(ent)
		end
	end
})

properties.Add("killsilent", {
	MenuLabel = "Kill (Silent)",
	Order = 11,
	MenuIcon = "icon16/cross.png",

	Filter = check,
	Action = SimpleSend,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		Log(ply, "has silently killed " .. ent:Nick())
		ent:Kill()
	end
})

properties.Add("vomit", {
	MenuLabel = "Make vomit",
	Order = 9,
	MenuIcon = "icon16/emoticon_tongue.png",

	Filter = check,
	Action = SimpleSend,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		if hg.Vomit then hg.Vomit(ent) end
		Log(ply, "made " .. ent:Nick() .. " vomit")
	end
})

properties.Add("lobotomize", {
	MenuLabel = "Lobotomize",
	Order = 10,
	MenuIcon = "icon16/brick.png",

	Filter = check,
	Action = SimpleSend,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		local brain = math.min((ent.hg_Brain or 0) + 0.05, 1)
		ent.hg_Brain = brain
		ent:SetNWFloat("hg_Brain", brain)

		local bodyEnt = IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent
		bodyEnt:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 60, 90)
		ent:ViewPunch(Angle(math.Rand(-6, 6), math.Rand(-6, 6), math.Rand(-10, 10)))

		ply:ChatPrint(ent:Nick() .. "'s brain damage is now " .. math.Round(brain * 100) .. "%")
		Log(ply, "lobotomized " .. ent:Nick() .. " (" .. math.Round(brain * 100) .. "%)")

		if brain >= 1 then ent:Kill() end
	end
})

properties.Add("removeply", {
	MenuLabel = "Remove",
	Order = 12,
	MenuIcon = "icon16/delete.png",

	Filter = check,
	Action = function(self, ent)
		Confirm("The player will be killed and their body removed without a trace.", function() SimpleSend(self, ent) end)
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		Log(ply, "has removed " .. ent:Nick())
		hg.RemoveWithoutTrace(ent)
	end
})

properties.Add("break_limb", {
	MenuLabel = "Break Limb",
	Order = 13,
	MenuIcon = "icon16/bullet_error.png",

	Filter = check,
	MenuOpen = function(self, option, ent, tr)
		local submenu = option:AddSubMenu()

		local limbs = {
			{0, "Neck"},
			{1, "Left Arm"},
			{2, "Right Arm"},
			{3, "Left Leg"},
			{4, "Right Leg"},
			{5, "Spine"},
		}

		local target = RagdollOwner(ent)
		local broken = IsValid(target) and target:GetNWInt("hg_BrokenLimbs", 0) or 0

		for _, limb in ipairs(limbs) do
			local opt = submenu:AddOption(limb[2], function() self:BreakLimb(ent, limb[1]) end)
			if limb[1] > 0 and bit.band(broken, bit.lshift(1, limb[1])) ~= 0 then
				opt:SetIcon("icon16/tick.png")
			end
		end
	end,
	Action = function() end,
	BreakLimb = function(self, ent, id)
		self:MsgStart()
			net.WriteEntity(ent)
			net.WriteUInt(id, 8)
		self:MsgEnd()
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		local limb = net.ReadUInt(8)
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)
		if limb > 5 then return end

		local bodyEnt = IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent

		if limb == 0 then
			ent:ChatPrint("You feel your neck snap.")
			bodyEnt:EmitSound("NPC_Barnacle.BreakNeck", 511, 200, 1, CHAN_ITEM)
			ent:Kill()
		elseif limb == 5 then
			ent.brokenspine = true
			ent:ChatPrint("You feel your spine snap.")
			bodyEnt:EmitSound("NPC_Barnacle.BreakNeck", 70, 65, 0.4, CHAN_ITEM)
			if not IsValid(ent.FakeRagdoll) and Faking then Faking(ent) end
		else
			local key = ({"LeftArm", "RightArm", "LeftLeg", "RightLeg"})[limb]
			local names = {"left arm", "right arm", "left leg", "right leg"}
			ent[key] = 0.6
			ent:ChatPrint("Your " .. names[limb] .. " is now broken.")
			bodyEnt:EmitSound("NPC_Barnacle.BreakNeck", 70, 65, 0.4, CHAN_ITEM)
		end

		Log(ply, "broke a limb (" .. limb .. ") of " .. ent:Nick())
	end
})

properties.Add("amputate_limb", {
	MenuLabel = "Amputate Limb",
	Order = 14,
	MenuIcon = "icon16/cut_red.png",

	Filter = check,
	MenuOpen = function(self, option, ent, tr)
		local submenu = option:AddSubMenu()

		local limbs = {
			{1, "Head"},
			{2, "Left Arm"},
			{3, "Right Arm"},
			{4, "Left Leg"},
			{5, "Right Leg"},
		}

		for _, limb in ipairs(limbs) do
			submenu:AddOption(limb[2], function()
				self:MsgStart()
					net.WriteEntity(ent)
					net.WriteUInt(limb[1], 8)
				self:MsgEnd()
			end)
		end
	end,
	Action = function() end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		local limb = net.ReadUInt(8)
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)
		if limb < 1 or limb > 5 then return end

		if hg.Amputate then hg.Amputate(ent, limb) end
		Log(ply, "amputated a limb (" .. limb .. ") of " .. ent:Nick())
	end
})

properties.Add("setplayerclass", {
	MenuLabel = "Set player class",
	Order = 15,
	MenuIcon = "icon16/user_edit.png",

	Filter = check,
	Action = function() end,
	PlayerClass = function(self, ent, name)
		self:MsgStart()
			net.WriteEntity(ent)
			net.WriteString(name)
		self:MsgEnd()
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		local class = net.ReadString()

		ent = RagdollOwner(ent)
		if not IsValid(ent) then return end

		if class == "none" then
			ent:SetPlayerClass()
		elseif player.classList[class] then
			ent:SetPlayerClass(class)
		else
			return
		end

		Log(ply, "set " .. ent:Nick() .. "'s class to " .. class)
	end,
	MenuOpen = function(self, option, ent, tr)
		local submenu = option:AddSubMenu()
		local target = RagdollOwner(ent)
		local current = IsValid(target) and target.PlayerClassName or nil

		local none = submenu:AddOption("none")
		none:SetRadio(true)
		none:SetChecked(current == nil or current == "none")
		none:SetIsCheckable(true)
		none.OnChecked = function() self:PlayerClass(ent, "none") end

		for name in SortedPairs(player.classList) do
			local opt = submenu:AddOption(name)
			opt:SetRadio(true)
			opt:SetChecked(current == name)
			opt:SetIsCheckable(true)
			opt.OnChecked = function() self:PlayerClass(ent, name) end
		end
	end
})

-------------------------------------------------------------------------------
-- Doors
-------------------------------------------------------------------------------

local function doorCheck(self, ent, ply)
	if not IsValid(ply) or not ply:IsAdmin() then return false end
	if not IsValid(ent) then return false end
	return string.find(ent:GetClass():lower(), "door", 1, true) ~= nil
end

local function AddDoorProp(id, label, order, icon, input)
	properties.Add(id, {
		MenuLabel = label,
		Order = order,
		MenuIcon = icon,
		Filter = doorCheck,
		Action = SimpleSend,
		Receive = function(self, length, ply)
			local ent = net.ReadEntity()
			if not self:Filter(ent, ply) then return end
			ent:Fire(input)
		end
	})
end

AddDoorProp("door_toggle", "Toggle Door", 7, "icon16/door.png", "toggle")
AddDoorProp("door_lock", "Lock Door", 8, "icon16/lock.png", "lock")
AddDoorProp("door_unlock", "Unlock Door", 9, "icon16/lock_open.png", "unlock")

-------------------------------------------------------------------------------
-- Dead bodies
-------------------------------------------------------------------------------

properties.Add("respawn_ply_in_rag", {
	MenuLabel = "Respawn Player",
	Order = 1,
	MenuIcon = "icon16/heart.png",

	Filter = bodyCheck,
	Action = function(self, ent)
		hg.DermaPlayerQuery(function(ply)
			self:MsgStart()
				net.WriteEntity(ent)
				net.WriteEntity(ply)
			self:MsgEnd()
		end)
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		local sPly = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		if not IsValid(sPly) or not sPly:IsPlayer() then return end

		Log(ply, "respawned " .. sPly:Nick() .. " into a body")
		RespawnIntoBody(sPly, ent)
	end
})

properties.Add("respawn_lply_in_rag", {
	MenuLabel = "Spawn Self",
	Order = 2,
	MenuIcon = "icon16/heart.png",

	Filter = bodyCheck,
	Action = function(self, ent)
		Confirm("You will take over this body, and respawn as this character.", function() SimpleSend(self, ent) end)
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end

		Log(ply, "spawned into a body")
		RespawnIntoBody(ply, ent)
	end
})

properties.Add("respawn_ragply_in_rag", {
	MenuLabel = "Spawn RagOwner",
	Order = 3,
	MenuIcon = "icon16/heart.png",

	Filter = function(self, ent, ply)
		return bodyCheck(self, ent, ply) and DeadOwner(ent) ~= nil
	end,
	Action = function(self, ent)
		Confirm("The Player of this ragdoll will be respawned into his body", function() SimpleSend(self, ent) end)
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end

		local sPly = DeadOwner(ent)
		if not sPly then return end

		Log(ply, "respawned " .. sPly:Nick() .. " into their body")
		RespawnIntoBody(sPly, ent)
	end
})
