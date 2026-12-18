-- Noclip is admin-only.
-- Homigrad derives from sandbox, whose PlayerNoClip just follows the sbox_noclip convar
-- (on by default), so any regular user could press V and fly.

function GM:PlayerNoClip(ply, desired)
	-- always allow turning noclip off
	if not desired then return true end

	return IsValid(ply) and ply:IsAdmin()
end

-- Also block it as a hook, so no other addon's PlayerNoClip hook can let a user through.
hook.Add("PlayerNoClip", "hg_noclip_adminonly", function(ply, desired)
	if desired and not (IsValid(ply) and ply:IsAdmin()) then return false end
end)
