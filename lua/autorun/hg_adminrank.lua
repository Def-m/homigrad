-- One shared "is this an admin or above" check, used by the spawn menu, the context menu
-- and the admin right-click options.
-- ULX's IsAdmin() only counts groups that inherit from "admin"; custom ranks like
-- "Admin", "headadmin" or "owner" that were set up some other way were left out.

hg = hg or {}

local adminRanks = {
	admin = true, superadmin = true, owner = true, coowner = true, ["co-owner"] = true,
	servermanager = true, manager = true, headadmin = true, senioradmin = true,
	developer = true, dev = true, communitymanager = true,
}

function hg.IsAdminPlus(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return false end
	if ply:IsAdmin() or ply:IsSuperAdmin() then return true end

	local group = string.lower(ply:GetUserGroup() or "")
	if adminRanks[group] or string.find(group, "admin", 1, true) then return true end

	if ply.CheckGroup and (ply:CheckGroup("admin") or ply:CheckGroup("superadmin")) then return true end

	return false
end

-- type hg_admin_debug in console to see what the game thinks your rank is
if CLIENT then
	concommand.Add("hg_admin_debug", function()
		local ply = LocalPlayer()
		print("[homigrad] group: " .. tostring(ply:GetUserGroup())
			.. " | IsAdmin: " .. tostring(ply:IsAdmin())
			.. " | IsSuperAdmin: " .. tostring(ply:IsSuperAdmin())
			.. " | counts as admin+: " .. tostring(hg.IsAdminPlus(ply))
			.. " | context menu built: " .. tostring(IsValid(g_ContextMenu))
			.. " | spawn menu built: " .. tostring(IsValid(g_SpawnMenu)))
	end)
end
