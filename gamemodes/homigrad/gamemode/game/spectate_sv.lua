-- Spectator mode toggle.
-- Spectators are team 1002: every round check (PlayersInGame, team.GetPlayers(1..3), police spawns)
-- ignores that team, so a spectator never counts towards a round, alive or dead, until they rejoin.

local SPEC = 1002

local function Cooldown(ply)
	if (ply.hg_SpecNext or 0) > CurTime() then
		ply:ChatPrint("Wait a moment before switching again.")
		return true
	end
	ply.hg_SpecNext = CurTime() + 3
end

function hg.GoSpectate(ply)
	if ply:Team() == SPEC then return end
	if Cooldown(ply) then return end

	-- Leaving mid-round counts as dying in that round
	if ply:Alive() then ply:KillSilent() end

	ply:SetTeam(SPEC)
	ply.roleT, ply.roleCT = nil, nil

	ply:ChatPrint("You are now spectating. You won't take part in rounds until you join again (!join).")
	PrintMessage(HUD_PRINTTALK, ply:Name() .. " is now spectating.")
end

function hg.JoinGame(ply)
	if ply:Team() ~= SPEC then return end
	if Cooldown(ply) then return end

	-- Leave the spectator (gman) body
	if ply:Alive() then ply:KillSilent() end

	local func = TableRound().PlayerInitialSpawn
	if func then func(ply) end
	if ply:Team() == SPEC or ply:Team() > 3 or ply:Team() < 1 then ply:SetTeam(1) end

	ply:ChatPrint(roundActive and "You will join the game next round." or "You joined the game.")
	PrintMessage(HUD_PRINTTALK, ply:Name() .. " joined the game.")
end

concommand.Add("hg_spectate", function(ply)
	if not IsValid(ply) then return end

	if ply:Team() == SPEC then hg.JoinGame(ply) else hg.GoSpectate(ply) end
end)

COMMANDS.spectate = {function(ply) hg.GoSpectate(ply) end, 0}
COMMANDS.spec = {function(ply) hg.GoSpectate(ply) end, 0}
COMMANDS.join = {function(ply) hg.JoinGame(ply) end, 0}
