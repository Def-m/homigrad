-- Gravity gun (weapon_physcannon) fixes.
--  * homigrad's "PlayerUse" hook refused anything heavier than 14 kg, which also stopped the
--    gravity gun from picking up most props (see sv_fake.lua, it now skips that for the grav gun)
--  * the gravity gun is allowed to grab any loose physics prop
--  * it can carry heavier things (physcannon_maxmass)
--  * in the gravity gun modes, map props that start frozen are unfrozen so there's stuff to grab

hg = hg or {}

local physClasses = {
	prop_physics = true,
	prop_physics_multiplayer = true,
	prop_physics_respawnable = true,
	func_physbox = true,
}

hook.Add("Initialize", "hg_gravgun_convars", function()
	RunConsoleCommand("physcannon_maxmass", "500")
end)

hook.Add("GravGunPickupAllowed", "hg_gravgun", function(ply, ent)
	if not IsValid(ent) then return end
	if physClasses[ent:GetClass()] then
		local phys = ent:GetPhysicsObject()
		if IsValid(phys) and phys:IsMoveable() then return true end
	end
end)

-- unfreeze map props so the gravity gun can use them
function hg.UnfreezeMapProps()
	timer.Simple(0.5, function()
		for class in pairs(physClasses) do
			for _, ent in ipairs(ents.FindByClass(class)) do
				local phys = ent:GetPhysicsObject()
				if IsValid(phys) and phys:GetMass() <= 500 then
					phys:EnableMotion(true)
					phys:Wake()
				end
			end
		end
	end)
end
