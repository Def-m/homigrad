-- Round start extras on the client:
--  * hg.RoundIntroFade: the see-through dark fade the other modes use during the round intro
--  * modes that have no start sound of their own play the Deathmatch start sound

hg = hg or {}

function hg.RoundIntroFade(lply)
	lply = lply or LocalPlayer()
	if not IsValid(lply) then return end
	lply:ScreenFade(SCREENFADE.IN, Color(0,0,0,220), 0.5, 4)
end

-- modes that don't play a start sound themselves
local NoSoundModes = {
	tdm = true, css = true, ctp = true, hl2dm = true, hideandseek = true,
	construct = true, riot = true, zombie = true,
}

local lastStart
hook.Add("Think", "hg_roundstart_sound", function()
	if not roundActive or not roundTimeStart then return end
	if roundTimeStart == lastStart then return end
	if CurTime() - roundTimeStart > 5 then lastStart = roundTimeStart return end -- joined mid-round
	if CurTime() < roundTimeStart then return end

	lastStart = roundTimeStart
	if not NoSoundModes[roundActiveName] then return end

	local lply = LocalPlayer()
	if IsValid(lply) and lply:Alive() then
		surface.PlaySound("snd_jack_hmcd_deathmatch.mp3")
	end
end)
