-- Police models ship with homigrad itself (models/monolithservers/mpd), so the server always has
-- them: that's what gives police working bones for guns, hitboxes and ragdolls.

hg = hg or {}

hg.PoliceModels = {
	"models/monolithservers/mpd/male_01.mdl",
	"models/monolithservers/mpd/male_03.mdl",
	"models/monolithservers/mpd/male_04_2.mdl",
	"models/monolithservers/mpd/male_05.mdl",
	"models/monolithservers/mpd/male_07_2.mdl",
	"models/monolithservers/mpd/male_08.mdl",
	"models/monolithservers/mpd/male_09_2.mdl",
}

if SERVER then
	-- Players who don't have them get them sent on join (AddFile also sends the .vvd/.vtx/.phy)
	for _, mdl in ipairs(hg.PoliceModels) do
		resource.AddFile(mdl)
	end

	function hg.SetClassModel(ply, mdl)
		ply:SetModel(mdl)
	end

	function hg.ClearClassModel(ply) end
end
