-- Chudigrad leaning
-- Hold the lean keys (Settings > Keybinds) to lean around corners.
-- The client sends the lean as IN_WEAPON1 / IN_WEAPON2 in the usercmd, the server bends the
-- spine bones. Because the camera and hg.eyeTrace follow the head bone, your view and your
-- shots move with the lean, and the existing hull check stops you leaning through walls.

local LEAN_SPEED = 5 -- how fast you go into / out of a lean (1 / seconds)
local LEAN_ANGLE = 9 -- degrees per spine bone (3 bones)
local LEAN_ROLL = 8 -- camera tilt in degrees
local LEAN_FLIP = 1 -- set to -1 if the body leans the wrong way

local LEAN_BONES = {
	"ValveBiped.Bip01_Spine",
	"ValveBiped.Bip01_Spine1",
	"ValveBiped.Bip01_Spine2",
}

local function CanLean(ply)
	return ply:Alive()
		and not IsValid(ply:GetNWEntity("Ragdoll"))
		and not ply:InVehicle()
		and ply:GetMoveType() == MOVETYPE_WALK
end

-- -1 left, 0 none, 1 right
local function LeanTarget(left, right)
	return (right and 1 or 0) - (left and 1 or 0)
end

if CLIENT then
	hook.Add("CreateMove", "HG_Lean", function(cmd)
		if not HG_KeyDown or not HG_CanUseKeys() then return end

		if HG_KeyDown("leanleft") then cmd:AddKey(IN_WEAPON1) end
		if HG_KeyDown("leanright") then cmd:AddKey(IN_WEAPON2) end
	end)

	-- camera tilt (cl_view.lua resets ADDROLL and runs this hook every frame)
	local lean = 0
	hook.Add("CalcAddFOV", "HG_Lean", function(ply)
		local target = 0

		if CanLean(ply) and HG_KeyDown and HG_CanUseKeys() then
			target = LeanTarget(HG_KeyDown("leanleft"), HG_KeyDown("leanright"))
		end

		lean = math.Approach(lean, target, RealFrameTime() * LEAN_SPEED)
		ADDROLL = (ADDROLL or 0) + lean * LEAN_ROLL
	end)

	return
end

-- SERVER

hook.Add("SetupMove", "HG_Lean", function(ply, mv)
	ply.hg_leanTarget = LeanTarget(mv:KeyDown(IN_WEAPON1), mv:KeyDown(IN_WEAPON2))
end)

local function ApplyLean(ply, lean)
	local ang = Angle(lean * LEAN_ANGLE * LEAN_FLIP, 0, 0)

	for _, name in ipairs(LEAN_BONES) do
		local bone = ply:LookupBone(name)
		if bone then ply:ManipulateBoneAngles(bone, ang) end
	end
end

hook.Add("Think", "HG_Lean", function()
	local ft = FrameTime()

	for _, ply in ipairs(player.GetAll()) do
		local old = ply.hg_lean or 0
		local target = CanLean(ply) and (ply.hg_leanTarget or 0) or 0
		local lean = math.Approach(old, target, ft * LEAN_SPEED)

		if lean ~= old then
			ply.hg_lean = lean
			ApplyLean(ply, lean)
		end
	end
end)

hook.Add("PlayerSpawn", "HG_Lean", function(ply)
	ply.hg_lean = 0
	ply.hg_leanTarget = 0
	ApplyLean(ply, 0)
end)
