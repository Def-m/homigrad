-- Z-City appearance editor, in Chudigrad's menu style (same layout as the old
-- homigrad appearance menu: categories on the left, options in the middle,
-- your waving character on the right). Opened from the pause menu.

hg.Appearance = hg.Appearance or {}
local APmodule = hg.Appearance

--------------------------------------------------------------------------------
-- Presets (data/zcity/appearances/presets/*.json)
--------------------------------------------------------------------------------

local presetsDir = "zcity/appearances/presets/"

local function SavePreset(strName, tblAppearance)
    file.CreateDir(presetsDir)
    file.Write(presetsDir .. strName .. ".json", util.TableToJSON(tblAppearance, true))
end

local function LoadPreset(strName)
    if not file.Exists(presetsDir .. strName .. ".json", "DATA") then return nil end
    return util.JSONToTable(file.Read(presetsDir .. strName .. ".json", "DATA"))
end

local function GetPresetList()
    file.CreateDir(presetsDir)
    local files = file.Find(presetsDir .. "*.json", "DATA")
    local presets = {}
    for _, f in ipairs(files or {}) do
        table.insert(presets, string.StripExtension(f))
    end
    table.sort(presets)
    return presets
end

local function DeletePreset(strName)
    if file.Exists(presetsDir .. strName .. ".json", "DATA") then
        file.Delete(presetsDir .. strName .. ".json")
        return true
    end
    return false
end

APmodule.SavePreset = SavePreset
APmodule.LoadPreset = LoadPreset
APmodule.GetPresetList = GetPresetList
APmodule.DeletePreset = DeletePreset

local modelsPrecached = false
local function PrecacheAccessoryModels()
    if modelsPrecached then return end
    modelsPrecached = true

    timer.Simple(0.1, function()
        for _, sexModels in pairs(APmodule.PlayerModels or {}) do
            for _, modelData in pairs(sexModels) do
                local mdl = APmodule.ResolveModel(modelData)
                if mdl then util.PrecacheModel(mdl) end
            end
        end

        for _, accessory in pairs(hg.Accessories or {}) do
            if accessory.model and file.Exists(accessory.model, "GAME") then
                util.PrecacheModel(accessory.model)
            end
        end
    end)
end

hook.Add("InitPostEntity", "HG_PrecacheAppearanceModels", function()
    timer.Simple(5, PrecacheAccessoryModels)
end)

APmodule.PrecacheModels = PrecacheAccessoryModels

--------------------------------------------------------------------------------
-- Preview character (from the old homigrad appearance menu)
--------------------------------------------------------------------------------

local function SortedKeys(t)
    local keys = table.GetKeys(t)
    table.sort(keys)
    return keys
end

-- quaternion helpers for smooth rotation blending ------------------------------

local function AngToQuat(a)
    local p, y, r = math.rad(a.p) / 2, math.rad(a.y) / 2, math.rad(a.r) / 2
    local sp, cp = math.sin(p), math.cos(p)
    local sy, cy = math.sin(y), math.cos(y)
    local sr, cr = math.sin(r), math.cos(r)
    return {
        sr * cp * cy - cr * sp * sy,
        cr * sp * cy + sr * cp * sy,
        cr * cp * sy - sr * sp * cy,
        cr * cp * cy + sr * sp * sy,
    }
end

local function QuatToAng(q)
    local x, y, z, w = q[1], q[2], q[3], q[4]
    local fwd = Vector(1 - 2 * y * y - 2 * z * z, 2 * x * y + 2 * w * z, 2 * x * z - 2 * w * y)
    local up = Vector(2 * x * z + 2 * w * y, 2 * y * z - 2 * w * x, 1 - 2 * x * x - 2 * y * y)
    return fwd:AngleEx(up)
end

local function Slerp(a, b, t)
    local dot = a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4]
    if dot < 0 then b = {-b[1], -b[2], -b[3], -b[4]} dot = -dot end
    local q
    if dot > 0.9995 then
        q = {Lerp(t, a[1], b[1]), Lerp(t, a[2], b[2]), Lerp(t, a[3], b[3]), Lerp(t, a[4], b[4])}
    else
        local th = math.acos(dot)
        local s = math.sin(th)
        local wa, wb = math.sin((1 - t) * th) / s, math.sin(t * th) / s
        q = {a[1] * wa + b[1] * wb, a[2] * wa + b[2] * wb, a[3] * wa + b[3] * wb, a[4] * wa + b[4] * wb}
    end
    local len = math.sqrt(q[1] ^ 2 + q[2] ^ 2 + q[3] ^ 2 + q[4] ^ 2)
    return {q[1] / len, q[2] / len, q[3] / len, q[4] / len}
end

local function BlendMatrix(a, b, t)
    local m = Matrix()
    m:SetTranslation(LerpVector(t, a:GetTranslation(), b:GetTranslation()))
    m:SetAngles(QuatToAng(Slerp(AngToQuat(a:GetAngles()), AngToQuat(b:GetAngles()), t)))
    return m
end

-- wave layering ------------------------------------------------------------------

local WAVE_ROOT = "ValveBiped.Bip01_R_Clavicle" -- the arm that waves
local WAVE_FADE_IN, WAVE_FADE_OUT = 0.3, 0.45   -- seconds

-- bones under the waving arm, in parent-first order
local function ArmBones(ent)
    local root = ent:LookupBone(WAVE_ROOT)
    if not root then return {} end

    local set, list = {[root] = true}, {root}
    for i = 0, ent:GetBoneCount() - 1 do
        local p = ent:GetBoneParent(i)
        if p >= 0 and set[p] and not set[i] then
            set[i] = true
            list[#list + 1] = i
        end
    end
    table.sort(list)
    return list, set
end

local function SetupPreview(view, dress)
    local function Cleanup()
        if IsValid(view.waveEnt) then view.waveEnt:Remove() end
        view.waveEnt = nil
    end
    view.OnRemove = Cleanup

    -- always faces the camera
    local function FaceAngle()
        local cam = view:GetCamPos()
        return Angle(0, math.deg(math.atan2(cam.y, cam.x)), 0)
    end

    function view:LayoutEntity(ent)
        if self.animEnt ~= ent then
            -- new model: idle on the main model, wave plays on a hidden copy
            self.animEnt = ent
            Cleanup()

            local idle = ent:LookupSequence("idle_all_01")
            if idle < 0 then idle = ent:LookupSequence("idle_subtle") end
            ent:ResetSequence(idle)

            local wave = ent:LookupSequence("gesture_wave")
            if wave < 0 then wave = ent:SelectWeightedSequence(ACT_GMOD_GESTURE_WAVE) end

            if wave and wave >= 0 then
                local w = ClientsideModel(ent:GetModel(), RENDERGROUP_OTHER)
                w:SetNoDraw(true)
                w:SetPos(ent:GetPos())
                w:ResetSequence(wave)
                self.waveEnt = w
                self.waveSeq = wave
                self.waveLen = math.max(w:SequenceDuration(wave), 0.1)
                self.waveStart = RealTime() + 0.4
            end

            self.armBones = ArmBones(ent)
            self.waveWeight = 0
            self.waveLocal = {}

            ent:AddCallback("BuildBonePositions", function(e)
                local weight = self.waveWeight or 0
                if weight <= 0.001 or not self.waveLocal then return end

                local idleWorld, final = {}, {}
                for _, i in ipairs(self.armBones) do
                    local p = e:GetBoneParent(i)
                    idleWorld[i] = e:GetBoneMatrix(i)
                    idleWorld[p] = idleWorld[p] or e:GetBoneMatrix(p)
                end

                for _, i in ipairs(self.armBones) do
                    local p = e:GetBoneParent(i)
                    local waveLocal = self.waveLocal[i]
                    local idleW, parentIdle = idleWorld[i], idleWorld[p]

                    if waveLocal and idleW and parentIdle then
                        local idleLocal = parentIdle:GetInverseTR() * idleW
                        local parentFinal = final[p] or parentIdle
                        final[i] = parentFinal * BlendMatrix(idleLocal, waveLocal, weight)
                        e:SetBoneMatrix(i, final[i])
                    end
                end
            end)
        end

        -- wave once, fading in and out on the arm
        local w = self.waveEnt
        if IsValid(w) and self.waveStart then
            local t = RealTime() - self.waveStart
            if t < 0 then
                self.waveWeight = 0
            elseif t >= self.waveLen then
                self.waveWeight = 0
                Cleanup()
            else
                local fadeIn = math.Clamp(t / WAVE_FADE_IN, 0, 1)
                local fadeOut = math.Clamp((self.waveLen - t) / WAVE_FADE_OUT, 0, 1)
                self.waveWeight = math.ease.InOutSine(math.min(fadeIn, fadeOut))

                w:SetCycle(t / self.waveLen)
                w:SetAngles(ent:GetAngles())
                w:InvalidateBoneCache()
                w:SetupBones()

                for _, i in ipairs(self.armBones) do
                    local m, pm = w:GetBoneMatrix(i), w:GetBoneMatrix(w:GetBoneParent(i))
                    if m and pm then self.waveLocal[i] = pm:GetInverseTR() * m end
                end
            end
        end

        ent:SetAngles(FaceAngle())
        ent:SetEyeTarget(self:GetCamPos())
        ent:InvalidateBoneCache()

        -- clothes, face, gloves, color
        if dress then dress(ent) end

        self:RunAnimation()
    end
end


--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

local function SortedKeys(t)
    local keys = table.GetKeys(t or {})
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    return keys
end

-- fills in anything missing so the editor never trips over an old/partial file
local function Normalize(tbl)
    tbl = istable(tbl) and table.Copy(tbl) or APmodule.GetRandomAppearance()

    if not (APmodule.PlayerModels[1][tbl.AModel or ""] or APmodule.PlayerModels[2][tbl.AModel or ""]) then
        tbl.AModel = APmodule.SkeletonAppearanceTable.AModel
    end

    tbl.AClothes = istable(tbl.AClothes) and tbl.AClothes or {}
    tbl.ABodygroups = istable(tbl.ABodygroups) and tbl.ABodygroups or {}
    tbl.AAttachments = istable(tbl.AAttachments) and tbl.AAttachments or {}
    for i = 1, 3 do tbl.AAttachments[i] = tbl.AAttachments[i] or "none" end
    tbl.AFacemap = isstring(tbl.AFacemap) and tbl.AFacemap or "Default"

    local c = istable(tbl.AColor) and tbl.AColor or {}
    tbl.AColor = Color(c.r or 180, c.g or 0, c.b or 0)

    return tbl
end

local function NiceName(key, data)
    if data and data.name then return data.name end
    return string.NiceName(tostring(key))
end

-- hides outfits whose texture isn't installed
local matOK = {}
local function ClothesAvailable(path)
    if not isstring(path) then return false end
    if matOK[path] == nil then matOK[path] = file.Exists("materials/" .. path .. ".vmt", "GAME") end
    return matOK[path]
end

local function CanUse(key, data)
    local lp = LocalPlayer()
    if data and data.bPointShop and not lp:PS_HasItem(key) and not APmodule.GetAccessToAll(lp) then return false end
    if data and data.disallowinappearance then return false end
    if data and data.model and not APmodule.IsValidAccessoryModel(data.model) then return false end
    return true
end

--------------------------------------------------------------------------------
-- Editor
--------------------------------------------------------------------------------

-- Builds the editor inside `parent` (the pause menu's content panel).
-- onClose is called by Back and after Apply.
function hg.CreateApperanceMenu(parent, onClose)
    PrecacheAccessoryModels()

    local Appearance = Normalize(APmodule.LoadAppearanceFile(APmodule.SelectedAppearance:GetString()))

    local function ModelData()
        return APmodule.PlayerModels[1][Appearance.AModel] or APmodule.PlayerModels[2][Appearance.AModel]
    end
    local function SexIndex()
        local m = ModelData()
        return m and m.sex and 2 or 1
    end

    local S = HGUI.Scale

    local win = vgui.Create("EditablePanel", parent)
    win:Dock(FILL)
    local winW = parent:GetWide()

    -- tab
    local userIcon = Material("icon16/user.png")
    local tab = vgui.Create("DPanel", win)
    tab:Dock(TOP)
    tab:SetTall(S(24))
    tab.Paint = function(s, pw, ph)
        surface.SetFont("HGUI_Text")
        local tw = surface.GetTextSize("Appearance")
        local is = S(16)
        draw.RoundedBoxEx(4, 0, 0, tw + is + S(20), ph, HGUI.FRAME, true, true, false, false)
        surface.SetMaterial(userIcon)
        surface.SetDrawColor(255, 255, 255)
        surface.DrawTexturedRect(S(6), ph / 2 - is / 2, is, is)
        draw.SimpleText("Appearance", "HGUI_Text", S(10) + is, ph / 2, HGUI.TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local frame = vgui.Create("DPanel", win)
    frame:Dock(FILL)
    frame:DockPadding(S(6), S(6), S(6), S(6))
    frame.Paint = function(s, pw, ph)
        draw.RoundedBoxEx(4, 0, 0, pw, ph, HGUI.FRAME, false, true, true, true)
    end

    local function Column(dock, wide)
        local col = vgui.Create("DPanel", frame)
        col:Dock(dock)
        if wide then col:SetWide(wide) end
        if dock ~= FILL then col:DockMargin(dock == RIGHT and S(6) or 0, 0, dock == LEFT and S(6) or 0, 0) end
        col.Paint = function(s, pw, ph) HGUI.Inset(pw, ph) end
        return col
    end

    local left = Column(LEFT, math.Round(winW * 0.17))
    local right = Column(RIGHT, math.Round(winW * 0.34))
    local middle = Column(FILL)

    local function TitleBar(parent, getText)
        local bar = vgui.Create("DPanel", parent)
        bar:Dock(TOP)
        bar:DockMargin(1, 1, 1, 0)
        bar:SetTall(S(20))
        bar.Paint = function(s, pw, ph)
            HGUI.BlueBar(0, 0, pw, ph)
            draw.SimpleText(getText(), "HGUI_Bold", S(6), ph / 2, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        return bar
    end

    local function Label(parent, text, dim)
        local l = vgui.Create("DLabel", parent)
        l:Dock(TOP)
        l:DockMargin(S(8), S(6), S(8), 0)
        l:SetFont("HGUI_Text")
        l:SetTextColor(dim and HGUI.TEXT_DIM or HGUI.TEXT)
        l:SetText(text)
        l:SetWrap(true)
        l:SetAutoStretchVertical(true)
        return l
    end

    local function TextEntry(parent)
        local e = vgui.Create("DTextEntry", parent)
        e:SetFont("HGUI_Text")
        e:SetTall(S(26))
        e.Paint = function(s, pw, ph)
            surface.SetDrawColor(HGUI.BORDER)
            surface.DrawRect(0, 0, pw, ph)
            surface.SetDrawColor(s:HasFocus() and HGUI.ROW_HOV or HGUI.ROW)
            surface.DrawRect(1, 1, pw - 2, ph - 2)
            s:DrawTextEntryText(HGUI.TEXT, HGUI.BLUE_TOP, HGUI.TEXT)
        end
        return e
    end

    ------------------------------------------------------------------------
    -- Right: preview + buttons
    ------------------------------------------------------------------------

    TitleBar(right, function() return "Preview" end)

    local footer = vgui.Create("DPanel", right)
    footer:Dock(BOTTOM)
    footer:SetTall(S(40))
    footer:DockPadding(S(8), S(6), S(8), S(8))
    footer.Paint = nil

    local view = vgui.Create("DModelPanel", right)
    view:Dock(FILL)
    view:DockMargin(1, 0, 1, 0)
    view:SetFOV(30)
    view:SetCamPos(Vector(115, 0, 46))
    view:SetLookAt(Vector(0, 0, 37))

    -- camera zooms in on the head for head/face categories
    -- {fov, height to look at} per part of the body
    local CamTargets = {
        body = {30, 37},
        head = {11, 63},
        pants = {17, 26},
        boots = {11, 6},
        hands = {20, 36},
    }
    local camFocus = "body"
    local camFOV, camZ = 30, 37
    function view:Think()
        local target = CamTargets[camFocus] or CamTargets.body
        camFOV = Lerp(RealFrameTime() * 8, camFOV, target[1])
        camZ = Lerp(RealFrameTime() * 8, camZ, target[2])
        self:SetFOV(camFOV)
        self:SetLookAt(Vector(0, 0, camZ))
    end

    -- Sponsor/staff playermodel (Playermodel tab). Kept apart from the citizen look above:
    -- when one is picked you spawn as it, pick Default to go back to the citizen look.
    local CanPM = hg.CanUsePlayermodel and hg.CanUsePlayermodel(LocalPlayer()) or false
    local PM = {}
    if CanPM and EasyAppearance and EasyAppearance.GetData then
        local _, saved = EasyAppearance.GetData()
        if istable(saved) and isstring(saved.strPlayermodel) and saved.strPlayermodel ~= "" then
            PM.model = saved.strPlayermodel
            PM.skin = tonumber(saved.iPlayermodelSkin) or 0
            PM.bg = isstring(saved.strPlayermodelBodygroups) and saved.strPlayermodelBodygroups or ""
        end
    end
    local showPM = false -- preview the playermodel while the Playermodel tab is open

    local function SetPreviewModel()
        local mdl = (showPM and PM.model) or APmodule.ResolveModel(ModelData())
        if mdl and view:GetModel() ~= mdl then view:SetModel(mdl) end
    end

    local function Dress(ent)
        if showPM and PM.model then
            ent:SetSubMaterial()
            ent:SetSkin(PM.skin or 0)
            ent:SetBodyGroups(PM.bg or "")
            return
        end

        local tMdl = ModelData()
        if not tMdl then return end
        local sex = SexIndex()

        local clr = Appearance.AColor
        local vec = Vector(clr.r / 255, clr.g / 255, clr.b / 255)
        ent.GetPlayerColor = function() return vec end
        ent:SetNWVector("PlayerColor", vec)

        ent:SetSubMaterial()
        local mats = ent:GetMaterials()
        for k, v in pairs(tMdl.submatSlots) do
            local slot = APmodule.FindMaterialSlot(mats, v)
            local clothes = APmodule.Clothes[sex][Appearance.AClothes[k]] or APmodule.Clothes[sex]["normal"]
            if slot and ClothesAvailable(clothes) then ent:SetSubMaterial(slot, clothes) end
        end

        for i = 1, #mats do
            local face = APmodule.FacemapsSlots[mats[i]] and APmodule.FacemapsSlots[mats[i]][Appearance.AFacemap]
            if face then ent:SetSubMaterial(i - 1, face) end
        end

        ent:SetBodyGroups("00000000000000000000")
        for k, v in ipairs(ent:GetBodyGroups()) do
            local want = Appearance.ABodygroups[v.name]
            local groups = want and APmodule.Bodygroups[v.name] and APmodule.Bodygroups[v.name][sex]
            local data = groups and groups[want]
            if not data then continue end
            for i = 0, #v.submodels do
                if v.submodels[i] == data[1] then ent:SetBodygroup(k - 1, i) end
            end
        end
    end

    SetPreviewModel()
    SetupPreview(view, Dress)

    function view:PostDrawModel(ent)
        if showPM and PM.model then return end
        for _, key in ipairs(Appearance.AAttachments) do
            local data = hg.Accessories[key]
            if data and data.model then
                DrawAccesories(ent, ent, key, data, false, true)
            end
        end
    end

    ------------------------------------------------------------------------
    -- Middle: options for the selected category
    ------------------------------------------------------------------------

    local current
    TitleBar(middle, function() return current and current.name or "" end)

    local desc = Label(middle, "")
    desc:DockMargin(S(8), S(6), S(8), S(6))

    local body = vgui.Create("DPanel", middle)
    body:Dock(FILL)
    body:DockMargin(S(8), 0, S(8), S(8))
    body.Paint = nil

    -- a striped list of choices; entries = {{label, value, tooltip}, ...}
    local function OptionList(getValue, setValue, entries)
        local list = vgui.Create("DScrollPanel", body)
        list:Dock(FILL)
        list.Paint = function(s, pw, ph)
            surface.SetDrawColor(HGUI.BORDER)
            surface.DrawOutlinedRect(0, 0, pw, ph, 1)
        end
        HGUI.StyleScroll(list)

        for i, entry in ipairs(entries) do
            local label, value = entry[1], entry[2]

            local row = list:Add("DButton")
            row:Dock(TOP)
            row:DockMargin(1, 0, 1, 0)
            row:SetTall(S(26))
            row:SetText("")
            if entry[3] then row:SetTooltip(entry[3]) end
            row.OnCursorEntered = HGUI.Hover
            row.DoClick = function()
                HGUI.Click()
                setValue(value)
            end
            row.Paint = function(s, pw, ph)
                local selected = getValue() == value
                HGUI.PaintRow(s, pw, ph, i, selected and HGUI.YELLOW or nil)
                draw.SimpleText(label, "HGUI_Text", S(8), ph / 2, selected and color_black or HGUI.TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                return true
            end
        end

        if #entries == 0 then
            Label(list, "Nothing available here.", true)
        end

        return list
    end

    local function AccessoryEntries(slot, placements)
        local t = {{"None", "none"}}
        for _, k in ipairs(SortedKeys(hg.Accessories)) do
            local v = hg.Accessories[k]
            if k == "none" or not istable(v) then continue end
            local place = v.placement or ""
            if placements == "other" then
                if place == "head" or place == "ears" or place == "face" then continue end
            elseif not placements[place] then continue end
            if not CanUse(k, v) then continue end
            t[#t + 1] = {NiceName(k, v), k}
        end
        return t
    end

    -- does the preview model have this clothes slot?
    local function HasSlot(slotKey)
        local tMdl = ModelData()
        local ent = view.Entity
        if not tMdl or not tMdl.submatSlots[slotKey] or not IsValid(ent) then return false end
        return APmodule.FindMaterialSlot(ent:GetMaterials(), tMdl.submatSlots[slotKey]) ~= nil
    end

    local function Unsupported(what)
        Label(body, "This model can't change " .. what .. " separately. That needs the Z-City player models (Workshop 3257937532).", true)
    end

    local function ClothesCategory(name, slotKey, text, what)
        return {
            name = name, desc = text, focus = slotKey == "main" and "body" or slotKey,
            build = function()
                if not HasSlot(slotKey) then return Unsupported(what) end

                -- Z-City outfits first, then homigrad's, each alphabetical
                local names = APmodule.ClothesNames or {}
                local keys = table.GetKeys(APmodule.Clothes[SexIndex()])
                table.sort(keys, function(a, b)
                    local ha, hb = names[a] ~= nil, names[b] ~= nil
                    if ha ~= hb then return hb end
                    return string.lower(names[a] or a) < string.lower(names[b] or b)
                end)

                local t = {}
                for _, k in ipairs(keys) do
                    if not ClothesAvailable(APmodule.Clothes[SexIndex()][k]) then continue end
                    local d = APmodule.ClothesDesc[k]
                    t[#t + 1] = {names[k] or NiceName(k), k, d and d.desc}
                end
                OptionList(function() return Appearance.AClothes[slotKey] or "normal" end,
                    function(v) Appearance.AClothes[slotKey] = v end, t)
            end,
        }
    end

    local function AccessoryCategory(name, slot, placements, text, focus)
        return {
            name = name, desc = text, focus = focus,
            build = function()
                OptionList(function() return Appearance.AAttachments[slot] end,
                    function(v) Appearance.AAttachments[slot] = v end, AccessoryEntries(slot, placements))
            end,
        }
    end

    local RebuildLeft

    local Categories = {
        {name = "Model", desc = "Pick who you play as.", build = function()
            local t = {}
            for sex = 1, 2 do
                for _, k in ipairs(SortedKeys(APmodule.PlayerModels[sex])) do t[#t + 1] = {k, k} end
            end
            OptionList(function() return Appearance.AModel end, function(v)
                if Appearance.AModel == v then return end
                Appearance.AModel = v
                Appearance.AFacemap = "Default" -- faces are per model
                SetPreviewModel()
                timer.Simple(0, function() if RebuildLeft then RebuildLeft() end end)
            end, t)
        end},

        {name = "Color", desc = "The color of your clothes' accents.", build = function()
            local mixer = vgui.Create("DColorMixer", body)
            mixer:Dock(FILL)
            mixer:SetPalette(true)
            mixer:SetAlphaBar(false)
            mixer:SetWangs(true)
            mixer:SetColor(Appearance.AColor)
            mixer.ValueChanged = function(s, col)
                Appearance.AColor = Color(col.r, col.g, col.b)
            end
        end},

        ClothesCategory("Shirt", "main", "Your top half. Each outfit only changes this slot, so you can mix and match.", "the shirt"),
        ClothesCategory("Pants", "pants", "Your pants. Pick any outfit to use its pants.", "pants"),
        ClothesCategory("Shoes", "boots", "Your shoes. Pick any outfit to use its shoes.", "shoes"),

        {name = "Face", desc = "Face texture. Faces depend on the model.", focus = "head", build = function()
            local tMdl = ModelData()
            local slots = tMdl and APmodule.FacemapsSlots[APmodule.FacemapsModels[tMdl.mdl] or ""] or {}
            local t = {}
            for _, k in ipairs(SortedKeys(slots)) do t[#t + 1] = {k, k} end
            OptionList(function() return Appearance.AFacemap end, function(v) Appearance.AFacemap = v end, t)
        end},

        {name = "Gloves", desc = "Gloves, fingerless gloves and mittens.", focus = "hands", build = function()
            local ent = view.Entity
            if not IsValid(ent) or ent:FindBodygroupByName("HANDS") < 0 then return Unsupported("gloves") end
            local groups = APmodule.Bodygroups["HANDS"] and APmodule.Bodygroups["HANDS"][SexIndex()] or {}
            local t = {{"None", nil}}
            for _, k in ipairs(SortedKeys(groups)) do
                if k == "None" then continue end
                local v = groups[k]
                if v[2] and v.ID and not LocalPlayer():PS_HasItem(v.ID) and not APmodule.GetAccessToAll(LocalPlayer()) then continue end
                t[#t + 1] = {k, k}
            end
            OptionList(function() return Appearance.ABodygroups["HANDS"] end,
                function(v) Appearance.ABodygroups["HANDS"] = v end, t)
        end},

        AccessoryCategory("Hat", 1, {head = true, ears = true}, "Hats, caps, hoods and headphones.", "head"),
        AccessoryCategory("Glasses & Masks", 2, {face = true}, "Anything worn on the face.", "head"),
        AccessoryCategory("Body", 3, "other", "Vests, bags, backpacks and anything else worn on the body."),

        {name = "Presets", desc = "Save looks and switch between them. Loading a preset still needs Apply.", build = function()
            local row = vgui.Create("DPanel", body)
            row:Dock(TOP)
            row:SetTall(S(26))
            row:DockMargin(0, 0, 0, S(6))
            row.Paint = nil

            local save = HGUI.Button(row, "Save", "primary")
            save:Dock(RIGHT)
            save:DockMargin(S(6), 0, 0, 0)
            save:SetWide(S(80))

            local entry = TextEntry(row)
            entry:Dock(FILL)
            entry:SetPlaceholderText("Preset name")

            local list = vgui.Create("DScrollPanel", body)
            list:Dock(FILL)
            list.Paint = function(s, pw, ph)
                surface.SetDrawColor(HGUI.BORDER)
                surface.DrawOutlinedRect(0, 0, pw, ph, 1)
            end
            HGUI.StyleScroll(list)

            local function Fill()
                list:Clear()
                local presets = GetPresetList()
                if #presets == 0 then Label(list, "No presets yet.", true) end

                for i, name in ipairs(presets) do
                    local p = list:Add("DButton")
                    p:Dock(TOP)
                    p:DockMargin(1, 0, 1, 0)
                    p:SetTall(S(26))
                    p:SetText("")
                    p:SetTooltip("Click to load")
                    p.OnCursorEntered = HGUI.Hover
                    p.DoClick = function()
                        HGUI.Click()
                        local loaded = LoadPreset(name)
                        if not loaded then return end
                        Appearance = Normalize(loaded)
                        SetPreviewModel()
                        RebuildLeft()
                    end
                    p.Paint = function(s, pw, ph)
                        HGUI.PaintRow(s, pw, ph, i)
                        draw.SimpleText(name, "HGUI_Text", S(8), ph / 2, HGUI.TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                        return true
                    end

                    local del = HGUI.Button(p, "Delete", "danger")
                    del:Dock(RIGHT)
                    del:DockMargin(0, S(3), S(4), S(3))
                    del:SetWide(S(60))
                    del.DoClick = function()
                        HGUI.Click()
                        DeletePreset(name)
                        Fill()
                    end
                end
            end
            Fill()

            save.DoClick = function()
                local name = string.Trim(entry:GetValue() or "")
                name = string.gsub(name, "[^%w _%-]", "")
                if name == "" then
                    LocalPlayer():ChatPrint("Type a preset name first.")
                    return
                end
                HGUI.Click()
                SavePreset(name, Appearance)
                entry:SetText("")
                Fill()
            end
        end},
    }

    --------------------------------------------------------------------
    -- Playermodel tab (sponsors & staff): the playermodel selector
    --------------------------------------------------------------------

    local function PMLabel(parent, text, bold)
        local l = vgui.Create("DLabel", parent)
        l:Dock(TOP)
        l:DockMargin(S(6), S(6), S(6), S(2))
        l:SetFont(bold and "HGUI_Bold" or "HGUI_Text")
        l:SetTextColor(bold and HGUI.TEXT or HGUI.TEXT_DIM)
        l:SetText(text)
        l:SizeToContentsY()
        return l
    end

    local function PMSlider(parent, text, max, value, onChange)
        local sl = vgui.Create("DNumSlider", parent)
        sl:Dock(TOP)
        sl:DockMargin(S(6), 0, S(6), 0)
        sl:SetTall(S(22))
        sl:SetText(text)
        sl:SetMinMax(0, max)
        sl:SetDecimals(0)
        sl:SetValue(value)
        if sl.Label then sl.Label:SetTextColor(HGUI.TEXT) sl.Label:SetFont("HGUI_Text") end
        sl.OnValueChanged = function(_, v) onChange(math.Round(v)) end
        return sl
    end

    local function BuildPlayermodelTab()
        local scroll = vgui.Create("DScrollPanel", body)
        scroll:Dock(FILL)
        scroll.Paint = function(s2, pw, ph)
            surface.SetDrawColor(HGUI.BORDER)
            surface.DrawOutlinedRect(0, 0, pw, ph, 1)
        end
        HGUI.StyleScroll(scroll)

        -- Default = no playermodel, use the citizen look from the other tabs
        local default = scroll:Add("DButton")
        default:Dock(TOP)
        default:DockMargin(1, 1, 1, 0)
        default:SetTall(S(26))
        default:SetText("")
        default.OnCursorEntered = HGUI.Hover

        local customize = scroll:Add("DPanel")
        customize:Dock(TOP)
        customize.Paint = nil

        local function BuildCustomize()
            if not IsValid(customize) then return end
            customize:Clear()

            local ent = view.Entity
            if not PM.model or not IsValid(ent) or ent:GetModel() ~= PM.model then
                customize:SetTall(0)
                return
            end

            local height = S(26)
            PMLabel(customize, "Customize", true)

            local groups = {}
            for i = 0, ent:GetNumBodyGroups() - 1 do
                groups[i] = tonumber(string.sub(PM.bg or "", i + 1, i + 1)) or 0
            end
            local function SaveGroups()
                local str = ""
                for i = 0, ent:GetNumBodyGroups() - 1 do str = str .. tostring(math.min(groups[i] or 0, 9)) end
                PM.bg = str
            end

            local skins = ent:SkinCount() - 1
            if skins > 0 then
                PMSlider(customize, "Skin", skins, PM.skin or 0, function(v) PM.skin = v end)
                height = height + S(22)
            end

            for i = 0, ent:GetNumBodyGroups() - 1 do
                local count = ent:GetBodygroupCount(i) - 1
                if count > 0 then
                    local name = ent:GetBodygroupName(i)
                    PMSlider(customize, name ~= "" and name or ("Bodygroup " .. i), math.min(count, 9), groups[i], function(v) groups[i] = v SaveGroups() end)
                    height = height + S(22)
                end
            end

            if height == S(26) then
                PMLabel(customize, "This model has no skins or bodygroups.")
                height = height + S(24)
            end

            customize:SetTall(height + S(6))
        end

        local function Pick(path)
            PM.model = path
            PM.skin = 0
            PM.bg = ""
            SetPreviewModel()
            timer.Simple(0, BuildCustomize)
        end

        default.DoClick = function() HGUI.Click() Pick(nil) end
        default.Paint = function(s2, pw, ph)
            local selected = PM.model == nil
            HGUI.PaintRow(s2, pw, ph, 1, selected and HGUI.YELLOW or nil)
            draw.SimpleText("Default (use the citizen look from the other tabs)", "HGUI_Text", S(8), ph / 2, selected and color_black or HGUI.TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            return true
        end

        timer.Simple(0, BuildCustomize)

        PMLabel(scroll:GetCanvas(), "Models", true)

        local search = TextEntry(scroll:GetCanvas())
        search:Dock(TOP)
        search:DockMargin(S(6), 0, S(6), S(6))
        search:SetPlaceholderText("Search models...")

        local grid = scroll:Add("DIconLayout")
        grid:Dock(TOP)
        grid:DockMargin(S(6), 0, S(6), S(6))
        grid:SetSpaceX(S(4))
        grid:SetSpaceY(S(4))

        local function Populate()
            grid:Clear()
            local filter = string.lower(string.Trim(search:GetValue() or ""))
            local seen = {}

            for name, path in SortedPairs(player_manager.AllValidModels()) do
                local lpath = string.lower(path)
                if seen[lpath] then continue end
                if hg.IsPlayermodelBlacklisted and hg.IsPlayermodelBlacklisted(name, nil, LocalPlayer()) then continue end
                if filter ~= "" and not string.find(string.lower(name), filter, 1, true) and not string.find(lpath, filter, 1, true) then continue end
                seen[lpath] = true

                local icon = grid:Add("SpawnIcon")
                icon:SetSize(S(64), S(64))
                icon:SetModel(path)
                icon:SetTooltip(name)
                icon.DoClick = function() HGUI.Click() Pick(lpath) end
                icon.PaintOver = function(s2, pw, ph)
                    if PM.model == lpath then
                        surface.SetDrawColor(HGUI.YELLOW)
                        surface.DrawOutlinedRect(0, 0, pw, ph, 2)
                    end
                end
            end

            grid:Layout()
        end

        search.OnChange = function()
            timer.Create("hg_pm_search", 0.25, 1, function() if IsValid(grid) then Populate() end end)
        end

        Populate()
    end

    if CanPM then
        Categories[#Categories + 1] = {
            name = "Playermodel",
            isPM = true,
            desc = "Sponsor & staff: play as any playermodel. While one is picked you spawn as it instead of your citizen look. Press Apply to put it on.",
            visible = function() return CanPM end,
            build = BuildPlayermodelTab,
        }
    end

    local function ShowCategory(cat)
        current = cat
        showPM = cat.isPM == true
        SetPreviewModel()
        camFocus = cat.focus or "body"
        desc:SetText(cat.desc or "")
        body:Clear()
        cat.build()
    end

    ------------------------------------------------------------------------
    -- Left: categories
    ------------------------------------------------------------------------

    TitleBar(left, function() return "Character" end)

    local catList = vgui.Create("DScrollPanel", left)
    catList:Dock(FILL)
    catList:DockMargin(1, 0, 1, 1)
    HGUI.StyleScroll(catList)

    RebuildLeft = function()
        catList:Clear()
        local shown = {}
        for _, cat in ipairs(Categories) do
            if not cat.visible or cat.visible() then shown[#shown + 1] = cat end
        end

        for i, cat in ipairs(shown) do
            local btn = catList:Add("DButton")
            btn:Dock(TOP)
            btn:SetTall(S(20))
            btn:SetText("")
            btn.OnCursorEntered = HGUI.Hover
            btn.DoClick = function() HGUI.Click() ShowCategory(cat) end
            btn.Paint = function(s, pw, ph)
                local selected = current == cat
                HGUI.PaintRow(s, pw, ph, i, selected and HGUI.YELLOW or nil)
                draw.SimpleText(cat.name, "HGUI_Text", S(6), ph / 2, selected and color_black or HGUI.TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                return true
            end
        end

        if not table.HasValue(shown, current) then
            ShowCategory(shown[1])
        elseif current then
            ShowCategory(current) -- refresh lists that depend on the model
        end
    end

    -- opened straight to a tab (e.g. the C menu "Player Model" button)
    local openTab = EasyAppearance and EasyAppearance.OpenTab
    if EasyAppearance then EasyAppearance.OpenTab = nil end
    local first = Categories[1]
    for _, cat in ipairs(Categories) do
        if cat.name == openTab and (not cat.visible or cat.visible()) then first = cat end
    end

    ShowCategory(first)
    timer.Simple(0, function() if IsValid(catList) then RebuildLeft() end end) -- after the preview model exists

    ------------------------------------------------------------------------
    -- Buttons
    ------------------------------------------------------------------------

    local back = HGUI.Button(footer, "Back")
    back:Dock(LEFT)
    back:SetWide(S(80))
    back.DoClick = function() HGUI.Click() if onClose then onClose() end end

    local apply = HGUI.Button(footer, "Apply", "primary")
    apply:Dock(RIGHT)
    apply:SetWide(S(80))
    apply.DoClick = function()
        HGUI.Click()

        APmodule.CreateAppearanceFile(APmodule.SelectedAppearance:GetString(), Appearance)
        net.Start("OnlyGet_Appearance")
            net.WriteTable(Appearance)
        net.SendToServer()

        if CanPM and EasyAppearance and EasyAppearance.SaveData then
            -- playermodel pick (sent separately, the server answers in chat)
            local _, data = EasyAppearance.GetData()
            data = istable(data) and data or {}
            data.strPlayermodel = PM.model
            data.iPlayermodelSkin = PM.model and (PM.skin or 0) or nil
            data.strPlayermodelBodygroups = PM.model and (PM.bg or "") or nil
            EasyAppearance.SaveData(data)

            net.Start("hg_playermodel_apply")
            net.SendToServer()
        else
            LocalPlayer():ChatPrint("Appearance saved. It applies next time you spawn.")
        end
        if onClose then onClose() end
    end

    local random = HGUI.Button(footer, "Randomize")
    random:Dock(FILL)
    random:DockMargin(S(6), 0, S(6), 0)
    random.DoClick = function()
        HGUI.Click()
        Appearance = Normalize(APmodule.GetRandomAppearance())
        SetPreviewModel()
        RebuildLeft()
    end

    return win
end

concommand.Add("hg_appearance_menu", function()
    if HG_OpenPauseMenuPage then HG_OpenPauseMenuPage("Appearance") end
end)
