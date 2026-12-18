-- Include the player model manager script (adjust the path as necessary)
include("../../playermodelmanager_sv.lua")

local function GetFriends(play)
    local names = {}

    for i, ply in pairs(homicide.t or {}) do
        if play == ply or not IsValid(ply) then continue end
        names[#names + 1] = ply:Name()
    end

    return table.concat(names, ", ")
end

-- All traitor names, skipping anyone who disconnected
local function TraitorNames()
    local names = {}

    for i, ply in pairs(homicide.t or {}) do
        if IsValid(ply) then names[#names + 1] = ply:Name() end
    end

    return names
end

COMMANDS.homicide_get = {function(ply,args)
    if not (ply:IsAdmin() or (ply:GetUserGroup() == "operator") or (ply:GetUserGroup() == "tmod")) then return end
    if ply:Alive() then return end
    if not ply:Team() == TEAM_SPECTATOR then return end

    local role = {{},{}}

    for i,ply in pairs(team.GetPlayers(1)) do
        if ply.roleT then table.insert(role[1],ply) end
        if ply.roleCT then table.insert(role[2],ply) end
    end

    net.Start("homicide_roleget")
    net.WriteTable(role)
    net.Send(ply)
end}

local function makeT(ply)
    if not IsValid(ply) then return end
    ply.roleT = true --Игрока не существует. Выдаёт из-за этого ошибку в первый раз.
    table.insert(homicide.t,ply)

    if homicide.roundType == 1 or homicide.roundType == 2 then
        local wep = ply:Give("weapon_hk_usps")
        wep:SetClip1(wep:GetMaxClip1())
        ply:Give("weapon_kabar")
        ply:Give("weapon_hg_t_vxpoison")
        ply:Give("weapon_hidebomb")
        ply:Give("weapon_hg_rgd5")
        ply:Give("weapon_radar")
        ply:GiveAmmo(wep:GetMaxClip1(),wep:GetPrimaryAmmoType())
    elseif homicide.roundType == 3 then
        local wep = ply:Give("weapon_hg_crossbow")
        ply:GiveAmmo(8, "XBowBolt", true) -- slots = bolts.
        wep:SetClip1(wep:GetMaxClip1())
        ply:Give("weapon_kabar")
        ply:Give("weapon_hg_rgd5")
        ply:Give("weapon_hidebomb")
        ply:Give("weapon_hg_t_vxpoison")
        ply:Give("weapon_radar")
    elseif homicide.roundType == 5 then
        local wep
        if math.random(1,2) == 1 then wep = ply:Give("weapon_scout") else wep = ply:Give("weapon_barret") end
        ply:GiveAmmo(20, "XBowBolt", true) -- slots = bolts.
        wep:SetClip1(wep:GetMaxClip1())
        ply:Give("weapon_kabar")
        ply:Give("weapon_hg_rgd5")
        ply:Give("weapon_hidebomb")
        ply:Give("weapon_hg_t_vxpoison")
        ply:Give("weapon_radar")
        print(player.GetCount())
    else
        local wep = ply:Give("weapon_mateba")
        ply:GiveAmmo(3*8, ".44 Remington Magnum", true) -- slots = bullets.
        wep:SetClip1(wep:GetMaxClip1())
        ply:Give("weapon_kabar")
        ply:Give("weapon_hg_t_vxpoison")
        ply:Give("weapon_hidebomb")
        ply:Give("weapon_hg_rgd5")
        ply:Give("weapon_radar")
        ply:GiveAmmo(12,5)
    end

    timer.Simple(5,function() ply.allowFlashlights = true end)

    AddNotificate( ply,"You are a traitor.")

    timer.Simple(1,function()
        if not IsValid(ply) then return end
        local friends = GetFriends(ply)
        if #friends >= 1 then AddNotificate( ply,"Your Traitor Buddies are: " .. friends) end
    end)
end

local function makeCT(ply)
    if not IsValid(ply) then return end
    ply.roleCT = true
    table.insert(homicide.ct,ply)
    if homicide.roundType == 1 or homicide.roundType == 5 then
        local wep = ply:Give("weapon_remington870")
        wep:SetClip1(wep:GetMaxClip1())
        ply:GiveAmmo(wep:GetMaxClip1(),wep:GetPrimaryAmmoType())
        --AddNotificate( ply,"#rounds.innocentShotgun")
    elseif homicide.roundType == 2 then
        local wep = ply:Give("weapon_beretta")
        wep:SetClip1(wep:GetMaxClip1())
        ply:GiveAmmo(wep:GetMaxClip1(),wep:GetPrimaryAmmoType())
        --AddNotificate( ply,"#rounds.innocentBerreta")
    elseif homicide.roundType == 3 then
        local wep = ply:Give("weapon_taser")
        ply:Give("weapon_police_bat")
        wep:SetClip1(wep:GetMaxClip1())
        ply:GiveAmmo(3,wep:GetPrimaryAmmoType())
        --AddNotificate( ply,"#rounds.innocentTaser")
    elseif homicide.roundType == 4 then
        homicide.GiveRevolver(ply)
        --AddNotificate( ply,"#rounds.innocentWildWest")
    else
    end
end

-- Wild West: everyone who isn't a traitor gets a loaded revolver
function homicide.GiveRevolver(ply)
    if not IsValid(ply) or not ply:Alive() then return end

    local wep = ply:GetWeapon("weapon_mateba")
    if not IsValid(wep) then wep = ply:Give("weapon_mateba") end
    if not IsValid(wep) then return end

    wep:SetClip1(wep:GetMaxClip1())
    ply:GiveAmmo(3,wep:GetPrimaryAmmoType(),true)
end

COMMANDS.russian_roulette = {function(ply,args)
    if not ply:IsAdmin() then return end

	for i,plya in pairs(player.GetListByName(args[1]) or {ply}) do
		local wep = plya:Give("weapon_mateba",true)
        wep:SetClip1(1)
        wep:RollDrum()
	end
end}

function homicide.Spawns()
    local aviable = {}

    for i,point in pairs(ReadDataMap("spawnpointshiders")) do
        table.insert(aviable,point)
    end

    --[[
    for i,point in pairs(ReadDataMap("spawnpointst")) do
        table.insert(aviable,point)
    end

    for i,point in pairs(ReadDataMap("spawnpointsct")) do
        table.insert(aviable,point)
    end
    ]]
    return aviable
end

sound.Add({
	name = "police_arrive",
	channel = CHAN_STATIC,
	volume = 1.0,
	level = 80,
	pitch = 100,
	sound = "snd_jack_hmcd_policesiren.wav"
})

local prePolicePlayers = {}

util.AddNetworkString("homicide_support_arrival")

function NotifySupportArrival(ply, arrivalTime)
    net.Start("homicide_support_arrival")
    net.WriteFloat(arrivalTime)
    net.Send(ply)
end

function TryAssignPolice(ply)
    local maxPolice = homicide.roundType == 1 and 5 or 12
    if #prePolicePlayers >= maxPolice then return end
    if homicide.police then return end
    if ply.roleT then return end
    if math.random() > 0.60 then return end
    if not ply:Alive() and ply:Team() ~= TEAM_SPECTATOR then
        table.insert(prePolicePlayers, ply)
        --PrintMessage(3, ply:Name() .. " has been chosen to become a police officer.")
        NotifySupportArrival(ply, roundTimeStart + roundTime)
    end
end

function SpawnPolicePlayers()
    local aviable = table.Copy(ReadDataMap("spawnpointsct") or {})

    -- Dead, non-traitor players who are actually in the game (not spectators)
    local list = {}
    for i, ply in pairs(PlayersDead(true)) do
        if IsValid(ply) and ply:Team() ~= 1002 and not ply.roleT then list[#list + 1] = ply end
    end

    if #list == 0 then return end

    homicide.police = true

    if homicide.roundType == 1 then
        PrintMessage(3, "A SWAT Team has arrived.")
    else
        PrintMessage(3, "The Police have Arrived")
    end

    -- Siren for everyone, not just at one dead player's position
    BroadcastLua('surface.PlaySound("snd_jack_hmcd_policesiren.wav")')

    net.Start("homicide_support_arrival")
    net.WriteFloat(0)
    net.Broadcast()

    local className = homicide.roundType == 1 and "contr" or "police"

    tdm.SpawnCommand(list, aviable, function(ply)
        timer.Simple(0, function()
            if not IsValid(ply) or not ply:Alive() then return end

            ply:SetPlayerClass(className)

            local names = TraitorNames()
            if #names > 1 then
                ply:ChatPrint("The traitors are: " .. table.concat(names, ", "))
            elseif #names == 1 then
                ply:ChatPrint("The traitor is: " .. names[1])
            end

            ply:ChatPrint("<clr:red>WARNING: <clr:white>Killing friendlies will result in a punishment determined by staff.")
        end)
    end)
end

hook.Add("Player Spawn","bruhwtf",function(ply)
    net.Start("homicide_roleget")
    net.WriteTable({{}, {}})
    net.Send(ply)
end)

function homicide.StartRoundSV()
    tdm.RemoveItems()
    tdm.DirectOtherTeam(2,1,1)

    homicide.police = false

    net.Start("homicide_support_arrival")
    net.WriteFloat(0)
    net.Broadcast()

	roundTimeStart = CurTime()
	roundTime = math.min(math.max(math.ceil(#player.GetAll() / 2), 1) * 45, 330)

    -- Bullshit check.
    if game.GetMap() == "gm_freeway_spacetunnel" then
        RunConsoleCommand("sv_gravity", "300")
    else
        RunConsoleCommand("sv_gravity", "600")
    end

    if homicide.roundType == 3 then
        roundTime = roundTime * 1.25
    end

    roundTimeLoot = 5

    for i,ply in pairs(team.GetPlayers(2)) do ply:SetTeam(1) end
    --for i,ply in pairs(team.GetPlayers(2)) do ply:SetTeam(1) end

    homicide.ct = {}
    homicide.t = {}

    local countT = 0
    local countCT = 0

    local aviable = homicide.Spawns()
    
    tdm.SpawnCommand(PlayersInGame(),aviable,function(ply)
        ply.roleT = false
        ply.roleCT = false

        if ply.forceT then
            ply.forceT = nil
            countT = countT + 1

            makeT(ply)
        end

        if ply.forceCT then
            ply.forceCT = nil
            countCT = countCT + 1

            makeCT(ply)
        end

        if ply:IsUserGroup("sponsor") or ply:IsUserGroup("supporterplus") then
            ply:Give("weapon_vape")
        end
    end)

    local players = PlayersInGame()
    local count = math.max(math.ceil(#players / 10), 1) - countT
    for i = 1,count do
        local ply = table.Random(players)
        table.RemoveByValue(players,ply)

        makeT(ply)
    end

    local count = math.max(math.ceil(#players / 10), 1) - countCT

    for i = 1,count do
        local ply = table.Random(players)
        table.RemoveByValue(players,ply)

        if homicide.roundType <= 5 then
            makeCT(ply)
        end
    end

    -- Wild West: arm every innocent, not just the 10% "gunmen". Done a moment later too,
    -- so nothing that strips/sets up weapons right after spawning can eat the revolver.
    if homicide.roundType == 4 then
        local function armInnocents()
            if homicide.roundType ~= 4 then return end
            for _,ply in pairs(PlayersInGame()) do
                if not ply.roleT then homicide.GiveRevolver(ply) end
            end
        end

        armInnocents()
        timer.Simple(0.5,armInnocents)
        timer.Simple(2,armInnocents)
    end

    timer.Simple(0,function()
        for i,ply in pairs(homicide.t) do
            if not IsValid(ply) then table.remove(homicide.t,i) continue end

            homicide.SyncRole(ply,1)
        end

        for i,ply in pairs(homicide.ct) do
            if not IsValid(ply) then table.remove(homicide.ct,i) continue end

            homicide.SyncRole(ply,2)
        end
    end)

    tdm.CenterInit()

    prePolicePlayers = {}

    return {roundTimeLoot = roundTimeLoot}
end

function homicide.RoundEndCheck()
    tdm.Center()

	local TAlive = tdm.GetCountLive(homicide.t)
	-- Police don't count as innocents
	local Alive = tdm.GetCountLive(team.GetPlayers(1),function(ply) if ply.roleT or ply.isContr then return false end end)

    local policeTime = roundTimeStart + roundTime

    if CurTime() > policeTime and not homicide.police then
        SpawnPolicePlayers()
    end

    -- Hard time limit: 3 minutes after the police were due
    if CurTime() > policeTime + 180 then
        EndRound()
        return
	end

	if TAlive == 0 and Alive == 0 then EndRound(1) return end

	if TAlive == 0 then EndRound(2) end
	if Alive == 0 then EndRound(1) end
end

function homicide.PlayerInitialSpawn(ply)
    ply:SetTeam(1)
    --TryAssignPolice(ply)
end

local aviable = ReadDataMap("spawnpointsct")

COMMANDS.forcepolice = {function(ply)
    if not ply:IsAdmin() then PrintMessage(3,"nope") return end

    homicide.police = false
    roundTime = 0
end}

function homicide.EndRound(winner)
    PrintMessage(3,(winner == 1 and "Traitors Win!" or winner == 2 and "Innocents Win!" or "Nobody Wins..."))
    local names = TraitorNames()
    if #names > 1 then
        PrintMessage(3,"The Traitors were: " .. table.concat(names, ", "))
    elseif #names == 1 then
        PrintMessage(3,"The Traitor was: " .. names[1])
    end
end

local empty = {}

function homicide.PlayerSpawn2(ply,teamID)
    local teamTbl = homicide[homicide.teamEncoder[teamID]]
    local color = teamID == 1 and Color(math.random(55,165),math.random(55,165),math.random(55,165)) or teamTbl[2]

	-- Set the player's model to the custom model if available, otherwise use a random team model
    local customModel = GetPlayerModelBySteamID(ply:SteamID())

    if customModel then
        ply:SetSubMaterial()
        ply:SetModel(customModel)
    else
        EasyAppearance.SetAppearance( ply )
    end
    
    ply:SetPlayerColor(color:ToVector())

	ply:Give("weapon_hands")
    timer.Simple(0,function() ply.allowFlashlights = false end)
end

function homicide.PlayerCanJoinTeam(ply,teamID)
    if ply:IsAdmin() then
        if teamID == 2 then ply.forceCT = nil ply.forceT = true ply:ChatPrint("ты будешь за дбгшера некст раунд") return false end
        if teamID == 3 then ply.forceT = nil ply.forceCT = true ply:ChatPrint("ты будешь за хомисайдера некст раунд") return false end
    else
        if teamID == 2 or teamID == 3 then ply:ChatPrint("Иди нахуй") return false end
    end

    return true
end

util.AddNetworkString("homicide_roleget")

function homicide.SyncRole(ply,teamID)
    local role = {{},{}}

    for i,ply in pairs(team.GetPlayers(1)) do
        if teamID ~= 2 and ply.roleT then table.insert(role[1],ply) end
        if teamID ~= 1 and ply.roleCT then table.insert(role[2],ply) end
    end

    net.Start("homicide_roleget")
    net.WriteTable(role)
    net.Send(ply)
end

function homicide.PlayerDeath(ply,inf,att)
    if (ply:IsAdmin() or (ply:GetUserGroup() == "operator") or (ply:GetUserGroup() == "tmod")) and ply:GetInfoNum("homicide_get",0) == 1 then
        local role = {{},{}}

        for i,ply in pairs(team.GetPlayers(1)) do
            if ply.roleT then table.insert(role[1],ply) end
            if ply.roleCT then table.insert(role[2],ply) end
        end
    
        net.Start("homicide_roleget")
        net.WriteTable(role)
        net.Send(ply)
    end
    return false
end

local common = {"food_lays","weapon_pipe","weapon_bat","med_band_big","med_band_small","medkit","food_monster","food_fishcan","food_spongebob_home"}
local uncommon = {"medkit","weapon_hammer","weapon_pepperspray","painkiller"}
local rare = {"weapon_fiveseven","weapon_gurkha","weapon_t","weapon_mateba","weapon_m590"}

function homicide.ShouldSpawnLoot()
    if roundTimeStart + roundTimeLoot - CurTime() > 0 then return false end
    local chance = math.random(100)
    if chance < 2 and not homicide.roundType == 3 then
        return true,rare[math.random(#rare)],"legend"
    elseif chance < 20 then
        return true,uncommon[math.random(#uncommon)],"veryrare"
    elseif chance < 60 then
        return true,common[math.random(#common)],"common"
    else
        return false
    end
    --else
        --return true
end

function homicide.ShouldDiscordOutput(ply,text)
    if ply:Team() ~= 1002 and ply:Alive() then return false end
end

function homicide.ShouldDiscordInput(ply,text)
    if not ply:IsAdmin() then return false end
end

function homicide.GuiltLogic(ply,att,dmgInfo)
    -- roleT can be nil or false for innocents, so compare as booleans
    -- (nil == false is false in Lua, which used to make civ-on-civ damage give 0 guilt)
    return (ply.roleT and true or false) == (att.roleT and true or false) and 1 or 0
end

