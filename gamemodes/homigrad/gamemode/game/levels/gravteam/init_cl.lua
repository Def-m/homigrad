gravteam.GetTeamName = tdm.GetTeamName

local playsound = false
function gravteam.StartRoundCL()
    playsound = true
end

function gravteam.HUDPaint_RoundLeft(white)
    local lply = LocalPlayer()
	local name,color = gravteam.GetTeamName(lply)

	local startRound = roundTimeStart + 5 - CurTime()
    if startRound > 0 and lply:Alive() then
        if playsound then
            playsound = false
            surface.PlaySound("snd_jack_hmcd_deathmatch.mp3")
        end
        if hg.RoundIntroFade then hg.RoundIntroFade(lply) end

        draw.DrawText( "You are on team: " .. name, "HomigradFontBig", ScrW() / 2, ScrH() / 2, Color( color.r,color.g,color.b,math.Clamp(startRound,0,1) * 255 ), TEXT_ALIGN_CENTER )
        draw.DrawText( "Gravity Gun Gambit (TDM)", "HomigradFontBig", ScrW() / 2, ScrH() / 8, Color( 155,155,55,math.Clamp(startRound,0,1) * 255 ), TEXT_ALIGN_CENTER )
        draw.DrawText( "You only have a shovel & gravity gun. Use the environment to take out the enemy team!", "HomigradFontBig", ScrW() / 2, ScrH() / 1.2, Color( 200,200,200,math.Clamp(startRound,0,1) * 255 ), TEXT_ALIGN_CENTER )
        draw.DrawText( "Press R to spawn a prop (3 at a time).", "HomigradFontBig", ScrW() / 2, ScrH() / 1.2 + 40, Color( 155,155,55,math.Clamp(startRound,0,1) * 255 ), TEXT_ALIGN_CENTER )
        return
    end
end

-- reminder while playing
hook.Add("HUDPaint", "gravteam_prophint", function()
    if roundActiveName ~= "gravteam" then return end
    local lply = LocalPlayer()
    if not lply:Alive() or lply:Team() == 1002 then return end
    draw.SimpleText("[R] Spawn prop (max 3)", "HomigradFont", ScrW() - 20, ScrH() - 60, Color(200,200,200,180), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end)
