-- Staff-only "gib bind": like the kill bind, but you explode into gibs.
--   console: gibme        chat: !gibme        bind it: bind g gibme

hg = hg or {}

local staffGroups = {
	operator = true, tmod = true, trialmod = true, mod = true, moderator = true,
	admin = true, senioradmin = true, headadmin = true, superadmin = true,
	servermanager = true, owner = true, staff = true,
}

function hg.IsStaff(ply)
	if not IsValid(ply) then return false end
	if ply:IsAdmin() or staffGroups[ply:GetUserGroup()] then return true end
	if ply.CheckGroup and ply:CheckGroup("operator") then return true end
	return false
end

local function GibMe(ply)
	if not IsValid(ply) then return end

	if not hg.IsStaff(ply) then
		ply:ChatPrint("Only staff can use the gib bind.")
		return
	end

	if not ply:Alive() or ply:Team() == 1002 then return end
	if (ply.hg_NextGib or 0) > CurTime() then return end
	ply.hg_NextGib = CurTime() + 1

	local body = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	local pos = body:WorldSpaceCenter()

	ply:Kill()

	-- no body left, it's all over the floor
	local rag = ply:GetNWEntity("Ragdoll")
	if IsValid(rag) then rag:Remove() end

	if hg.GoreExplode then
		hg.GoreExplode(pos)
	else
		local ed = EffectData()
		ed:SetOrigin(pos)
		util.Effect("BloodImpact", ed, true, true)
	end

	util.ScreenShake(pos, 6, 40, 0.5, 500)
end

concommand.Add("gibme", function(ply) GibMe(ply) end)

COMMANDS = COMMANDS or {}
COMMANDS.gibme = {function(ply) GibMe(ply) end, 0}
