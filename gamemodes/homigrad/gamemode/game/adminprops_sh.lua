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

	t:SetHealth(t:GetMaxHealth())
	t:SetDSP(0)
	t:ConCommand("soundfade 0 1")

	if util.NetworkStringToID("info_blood") ~= 0 then
		net.Start("info_blood")
		net.WriteFloat(t.Blood)
		net.Send(t)
	end
end

-- Respawn a player into a body: same spot, same look, body removed
local function RespawnIntoBody(ply, body)
	if not IsValid(ply) or not IsValid(body) then return end

	local pos, ang = body:GetPos(), body:GetAngles()
	local model, skin = body:GetModel(), body:GetSkin()
	local bodygroups = {}
	for i = 0, body:GetNumBodyGroups() - 1 do bodygroups[i] = body:GetBodygroup(i) end
	local color = body.hg_PlayerColor

	if ply:Alive() then ply:KillSilent() end

	timer.Simple(0.1, function()
		if not IsValid(ply) then return end
		if IsValid(body) then body:Remove() end

		ply:Spawn()

		timer.Simple(0.1, function()
			if not IsValid(ply) or not ply:Alive() then return end

			ply:SetPos(pos + Vector(0, 0, 8))
			ply:SetEyeAngles(Angle(0, ang.y, 0))

			if model and util.IsValidModel(model) then
				ply:SetModel(model)
				ply:SetSubMaterial()
				ply:SetSkin(skin or 0)
				for i, v in pairs(bodygroups) do ply:SetBodygroup(i, v) end
			end

			if color then ply:SetPlayerColor(color) end

			ply:Give("weapon_hands")
		end)
	end)
end

hg.RespawnIntoBody = RespawnIntoBody

if SERVER then
	-- Remember who a dead body belonged to (homigrad clears RagdollController on death)
	hook.Add("PostPlayerDeath", "hg_adminprops_deadowner", function(ply)
		local rag = ply:GetNWEntity("Ragdoll")
		if not IsValid(rag) then return end

		rag:SetNWEntity("hg_DeadOwner", ply)
		rag.hg_PlayerColor = ply:GetPlayerColor()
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

	Filter = check,
	Action = function(self, ent)
		Confirm("The player will be pulled to where you are looking.", function() SimpleSend(self, ent) end)
	end,
	Receive = function(self, length, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end
		ent = RagdollOwner(ent)

		local tr = ply:GetEyeTrace()
		local pos = tr.HitPos + tr.HitNormal * 16

		ForceGetUp(ent)

		timer.Simple(0, function()
			if not IsValid(ent) then return end

			if IsValid(ent.FakeRagdoll) then
				ent.FakeRagdoll:SetPos(pos)
			else
				ent:SetPos(pos)
				ent:SetLocalVelocity(vector_origin)
			end
		end)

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
		ent:KillSilent()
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

		for _, limb in ipairs(limbs) do
			submenu:AddOption(limb[2], function() self:BreakLimb(ent, limb[1]) end)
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
