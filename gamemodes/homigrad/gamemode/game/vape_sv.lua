-- Vapes for supporters (uses the Vape SWEP addon, Workshop 673698301).
--   sponsors (sponsor / sponser / vip, or a group that inherits from them) -> Juicy Vape (fruity flavors)
--   supporterplus -> regular vape

hg = hg or {}

-- make players download the vape model/textures/sounds, otherwise the vape is invisible in hands
resource.AddWorkshop("673698301")

local sponsorGroups = {sponsor = true, sponser = true, vip = true}

function hg.IsSponsor(ply)
	if not IsValid(ply) then return false end
	if sponsorGroups[ply:GetUserGroup()] then return true end
	if ply.CheckGroup then
		for g in pairs(sponsorGroups) do
			if ply:CheckGroup(g) then return true end
		end
	end
	return false
end

local function Has(class)
	return weapons.GetStored(class) ~= nil
end

function hg.GiveVape(ply)
	if not IsValid(ply) then return end

	local class
	if hg.IsSponsor(ply) then
		class = Has("weapon_vape_juicy") and "weapon_vape_juicy" or "weapon_vape"
	elseif ply:IsUserGroup("supporterplus") then
		class = "weapon_vape"
	end

	if class and Has(class) and not ply:HasWeapon(class) then ply:Give(class) end
end
