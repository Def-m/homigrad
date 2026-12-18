-- Admin context-menu (C menu -> right click) actions, ported from ZCity and adapted to homigrad's systems.
-- Only players with IsAdmin() see or can run these. Server re-checks every request.

hg = hg or {}

if not properties then require("properties") end

local function IsAdm(ply)
	return IsValid(ply) and ply:IsPlayer() and ply:IsAdmin()
end

-- Living player, either standing or ragdolled (fake)
local function TargetPly(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end

	if ent:IsRagdoll() then
		local c = ent:GetNWEntity("RagdollController")
		if IsValid(c) and c:IsPlayer() and c:Alive() then return c end
	end
end

-- Owner of a dead body
local function DeadOwner(ent)
	if not IsValid(ent) or not ent:IsRagdoll() then return end

	local c = ent:GetNWEntity("RagdollController")
	if IsValid(c) and c:IsPlayer() and c:Alive() then return end

	local o = ent:GetNWEntity("hg_DeadOwner")
	if IsValid(o) and o:IsPlayer() and not o:Alive() then return o end
end

hg.AdminTargetPly = TargetPly
hg.AdminDeadOwner = DeadOwner

local function Log(admin, text)
	local msg = "[HG Admin] " .. admin:Nick() .. " " .. text
	print(msg)
	if SERVER then ServerLog(msg .. "\n") end
	admin:ChatPrint(msg)
end

local order = 10
local function NextOrder() order = order + 1 return order end

-- Generic "do something to the targeted player" property
local function AddPlyProp(id, label, icon, action, opts)
	opts = opts or {}

	properties.Add("hg_" .. id, {
		MenuLabel = label,
		Order = NextOrder(),
		MenuIcon = icon,
		PrependSpacer = opts.spacer,

		Filter = function(self, ent, ply)
			if not IsAdm(ply) then return false end
			local t = opts.dead and DeadOwner(ent) or (not opts.dead and TargetPly(ent))
			if not t then return false end
			if opts.filter and not opts.filter(t, ent) then return false end
			return true
		end,

		Action = function(self, ent)
			if opts.prompt then
				Derma_StringRequest(label, opts.prompt, opts.default or "", function(text)
					self:MsgStart()
						net.WriteEntity(ent)
						net.WriteString(string.sub(text, 1, 256))
					self:MsgEnd()
				end)
				return
			end

			self:MsgStart()
				net.WriteEntity(ent)
				net.WriteString("")
			self:MsgEnd()
		end,

		Receive = function(self, len, ply)
			local ent = net.ReadEntity()
			local arg = net.ReadString()
			if not self:Filter(ent, ply) then return end

			local t = opts.dead and DeadOwner(ent) or TargetPly(ent)
			action(t, ply, ent, arg)
		end
	})
end

-- Property with a submenu of choices
local function AddSubProp(id, label, icon, getChoices, action, opts)
	opts = opts or {}

	properties.Add("hg_" .. id, {
		MenuLabel = label,
		Order = NextOrder(),
		MenuIcon = icon,
		PrependSpacer = opts.spacer,

		Filter = function(self, ent, ply)
			return IsAdm(ply) and TargetPly(ent) ~= nil
		end,

		MenuOpen = function(self, option, ent, tr)
			local sub = option:AddSubMenu()

			for _, choice in ipairs(getChoices()) do
				sub:AddOption(choice[2], function()
					self:MsgStart()
						net.WriteEntity(ent)
						net.WriteString(choice[1])
					self:MsgEnd()
				end)
			end
		end,

		Action = function() end,

		Receive = function(self, len, ply)
			local ent = net.ReadEntity()
			local key = net.ReadString()
			if not self:Filter(ent, ply) then return end

			action(TargetPly(ent), ply, ent, key)
		end
	})
end

-------------------------------------------------------------------------------
-- Server helpers
-------------------------------------------------------------------------------

local function IsFaking(t)
	return IsValid(t.FakeRagdoll)
end

local function ForceGetUp(t)
	local idx = t:EntIndex()
	timer.Remove("StunTime" .. idx)
	timer.Remove("StunEffect" .. idx)
	timer.Remove("faketimer" .. idx)

	if IsFaking(t) and Faking then Faking(t) end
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

local function RespawnAtBody(t, rag)
	if not IsValid(t) or not IsValid(rag) then return end

	local pos, ang = rag:GetPos(), rag:GetAngles()
	rag:Remove()

	t:Spawn()

	timer.Simple(0, function()
		if not IsValid(t) then return end
		t:SetPos(pos + Vector(0, 0, 8))
		t:SetEyeAngles(Angle(0, ang.y, 0))
	end)
end

if SERVER then
	-- Remember who a dead body belonged to (homigrad clears RagdollController on death)
	hook.Add("PostPlayerDeath", "hg_adminprops_deadowner", function(ply)
		local rag = ply:GetNWEntity("Ragdoll")
		if IsValid(rag) then rag:SetNWEntity("hg_DeadOwner", ply) end
	end)
end

-------------------------------------------------------------------------------
-- Living player actions
-------------------------------------------------------------------------------

AddPlyProp("notify", "Notify", "icon16/bell.png", function(t, admin, ent, text)
	if text == "" then return end
	t:ChatPrint("[ADMIN] " .. text)
	t:PrintMessage(HUD_PRINTCENTER, text)
	Log(admin, "notified " .. t:Nick() .. ": " .. text)
end, {prompt = "Message to send:"})

AddPlyProp("give", "Give", "icon16/add.png", function(t, admin, ent, class)
	class = string.Trim(class)
	if class == "" or #class > 64 then return end

	local wep = t:Give(class)
	if IsValid(wep) then
		Log(admin, "gave " .. t:Nick() .. " " .. class)
	else
		admin:ChatPrint("Couldn't give '" .. class .. "' (invalid class or already has it).")
	end
end, {prompt = "Weapon class:", default = "weapon_"})

AddPlyProp("strip", "Strip", "icon16/delete.png", function(t, admin)
	t:StripWeapons()
	t.SlotBig, t.SlotSmall = nil, nil
	t:Give("weapon_hands")
	Log(admin, "stripped " .. t:Nick())
end)

AddPlyProp("fullstrip", "Full Strip", "icon16/cross.png", function(t, admin)
	t:StripWeapons()
	t:StripAmmo()
	t:SetArmor(0)
	t.SlotBig, t.SlotSmall = nil, nil
	t:Give("weapon_hands")
	Log(admin, "fully stripped " .. t:Nick())
end)

AddPlyProp("resetorganism", "Reset organism", "icon16/heart.png", function(t, admin)
	ResetOrganism(t)
	Log(admin, "reset the organism of " .. t:Nick())
end)

AddPlyProp("freeze", "Freeze / Unfreeze", "icon16/lock.png", function(t, admin)
	local freeze = not t:IsFrozen()
	t:Freeze(freeze)

	local rag = t.FakeRagdoll
	if IsValid(rag) then
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local phys = rag:GetPhysicsObjectNum(i)
			if IsValid(phys) then phys:EnableMotion(not freeze) end
		end
	end

	Log(admin, (freeze and "froze " or "unfroze ") .. t:Nick())
end)

AddPlyProp("snatch", "Snatch", "icon16/arrow_in.png", function(t, admin)
	local tr = admin:GetEyeTrace()
	local pos = tr.HitPos + tr.HitNormal * 16

	ForceGetUp(t)

	timer.Simple(0, function()
		if not IsValid(t) then return end

		if IsValid(t.FakeRagdoll) then
			t.FakeRagdoll:SetPos(pos)
		else
			t:SetPos(pos)
			t:SetLocalVelocity(vector_origin)
		end
	end)

	Log(admin, "snatched " .. t:Nick())
end)

AddPlyProp("stun", "Stun / Get up", "icon16/lightning.png", function(t, admin)
	if IsFaking(t) then
		ForceGetUp(t)
		Log(admin, "got " .. t:Nick() .. " up")
	elseif Stun then
		Stun(t)
		Log(admin, "stunned " .. t:Nick())
	end
end)

AddPlyProp("kill", "Kill", "icon16/cancel.png", function(t, admin)
	t:Kill()
	Log(admin, "killed " .. t:Nick())
end, {spacer = true})

AddPlyProp("killsilent", "Kill (Silent)", "icon16/cancel.png", function(t, admin)
	t:KillSilent()
	Log(admin, "silently killed " .. t:Nick())
end)

local limbs = {
	{"LeftArm", "Left Arm"},
	{"RightArm", "Right Arm"},
	{"LeftLeg", "Left Leg"},
	{"RightLeg", "Right Leg"},
	{"all", "All Limbs"},
}

AddSubProp("breaklimb", "Break Limb", "icon16/error.png", function() return limbs end, function(t, admin, ent, key)
	local list = key == "all" and {"LeftArm", "RightArm", "LeftLeg", "RightLeg"} or {key}

	for _, limb in ipairs(list) do
		if limb ~= "LeftArm" and limb ~= "RightArm" and limb ~= "LeftLeg" and limb ~= "RightLeg" then return end
		t[limb] = 0.6
	end

	t:EmitSound("NPC_Barnacle.BreakNeck", 70, 65, 0.4, CHAN_ITEM)
	t:ChatPrint("You feel something snap.")
	Log(admin, "broke " .. key .. " of " .. t:Nick())
end, {spacer = true})

AddSubProp("setclass", "Set player class", "icon16/user_edit.png", function()
	local list = {{"none", "None (default)"}}

	for name in SortedPairs(player.classList or {}) do
		list[#list + 1] = {name, name}
	end

	return list
end, function(t, admin, ent, key)
	if key ~= "none" and not (player.classList or {})[key] then return end

	t:SetPlayerClass(key)
	Log(admin, "set " .. t:Nick() .. "'s class to " .. key)
end)

-------------------------------------------------------------------------------
-- Dead body actions
-------------------------------------------------------------------------------

order = 5

AddPlyProp("respawnply", "Respawn Player", "icon16/heart_add.png", function(t, admin, rag)
	RespawnAtBody(t, rag)
	Log(admin, "respawned " .. t:Nick() .. " at their body")
end, {dead = true})

properties.Add("hg_spawnself", {
	MenuLabel = "Spawn Self",
	Order = NextOrder(),
	MenuIcon = "icon16/user_go.png",

	Filter = function(self, ent, ply)
		return IsAdm(ply) and IsValid(ent) and ent:IsRagdoll() and not TargetPly(ent)
	end,

	Action = function(self, ent)
		self:MsgStart()
			net.WriteEntity(ent)
		self:MsgEnd()
	end,

	Receive = function(self, len, ply)
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end

		local pos, ang = ent:GetPos(), ent:GetAngles()
		ent:Remove()

		if not ply:Alive() then ply:Spawn() end

		timer.Simple(0, function()
			if not IsValid(ply) then return end
			ply:SetPos(pos + Vector(0, 0, 8))
			ply:SetEyeAngles(Angle(0, ang.y, 0))
		end)

		Log(ply, "spawned at a body")
	end
})
