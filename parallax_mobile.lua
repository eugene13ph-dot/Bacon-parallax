if typeof(getgenv) == "function" then
    local g = getgenv()
    if g and typeof(g._parallaxUnload) == "function" then
        pcall(g._parallaxUnload)
    end
    if g then g._parallaxLoaded = true end
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Teams = game:GetService("Teams")
local Stats = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
local Mouse = LocalPlayer:GetMouse()

local Parallax = {
    Version = "1.0.0",
    Accent = Color3.fromHex("#6b328f"),
    Accent2 = Color3.fromHex("#b06ad4"),
    Dark = Color3.fromRGB(8, 6, 12),
    Dark2 = Color3.fromRGB(14, 10, 20),
    Dark3 = Color3.fromRGB(20, 14, 28),
    Stroke = Color3.fromRGB(52, 34, 72),
    Text = Color3.fromRGB(236, 230, 245),
    TextDim = Color3.fromRGB(140, 124, 165),
    Connections = {},
    Drawings = {},
    ESP = {},
    Flags = {},
    UI = {},
    Loaded = false,
    Target = nil,
    SilentTarget = nil,
    TargetPart = nil,
    SilentTargetPart = nil,
    LastTargetRefresh = 0,
    TargetAcquiredAt = 0,
    ConfigFolder = "parallax",
    ConfigFile = "parallax/config.json",
    RNG = Random.new(),
    Trigger = {Active = false, Toggle = false, LastFire = 0, LastRelease = 0},
}
Parallax.IsTouch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

local function isSilentActive()
    if not Parallax.Flags.SilentEnabled then
        return false
    end
    if Parallax.IsTouch then
        return true
    end
    local mode = Parallax.Flags.SilentKeyMode or "Always"
    if mode == "Always" then
        return true
    end
    if mode == "Toggle" then
        return Parallax.Flags._SilentToggleState == true
    end
    return Parallax.Flags._SilentHoldState == true
end

local function isMarkedTarget(ent)
    if Parallax.Target == ent then
        return true
    end
    return isSilentActive() and Parallax.SilentTarget == ent
end

local function universalColor(base, t, frac)
    if Parallax.Flags.ColorMode == nil or Parallax.Flags.ColorMode == "Off" or Parallax.Flags.ColorMode == "Static" then
        return base
    end
    local secondary = Parallax.Flags.ColorSecondary or Color3.fromRGB(255, 80, 180)
    local speed = Parallax.Flags.ColorSpeed or 1
    local p = t * speed
    local mode = Parallax.Flags.ColorMode
    if mode == "Switch" then
        local period = math.max(0.1, Parallax.Flags.ColorSwitchTime or 2)
        return ((t % period) / period) < 0.5 and base or secondary
    elseif mode == "Gradient" then
        return base:Lerp(secondary, math.clamp(frac or 0, 0, 1))
    elseif mode == "Rainbow" then
        return Color3.fromHSV((p * 0.25) % 1, 0.85, 1)
    elseif mode == "Pulse" then
        return base:Lerp(secondary, 0.5 + 0.5 * math.sin(p * 6))
    elseif mode == "Lightning" then
        return base:Lerp(Color3.fromRGB(200, 230, 255), (0.5 + 0.5 * math.sin(p * 14)) * 0.6)
    elseif mode == "Cosmic" then
        return Color3.fromHSV((p * 0.12) % 1, 0.7, 1)
    elseif mode == "Galaxy" then
        return Color3.fromHSV((0.72 + math.sin(p * 0.7) * 0.08) % 1, 0.75, 1)
    elseif mode == "Matrix" then
        local pulse = 0.5 + 0.5 * math.sin(p * 6)
        return Color3.fromRGB(20, 255, 90):Lerp(Color3.fromRGB(0, 120, 40), pulse * 0.4)
    end
    return base
end

local expandedHeads = setmetatable({}, {__mode = "k"})
local expandedHRPs = setmetatable({}, {__mode = "k"})

local function restoreExpandedHitboxes()
    for head, rec in pairs(expandedHeads) do
        pcall(function()
            if head and head.Parent and typeof(rec.size) == "Vector3" then
                head.Size = rec.size
                head.Transparency = rec.transparency
            end
            if rec.replica and rec.replica.Parent then rec.replica:Destroy() end
        end)
        expandedHeads[head] = nil
    end
    for hrp, size in pairs(expandedHRPs) do
        if hrp and hrp.Parent and typeof(size) == "Vector3" then
            pcall(function() hrp.Size = size end)
        end
        expandedHRPs[hrp] = nil
    end
end

local function expandHitbox(pos, part)
    if not Parallax.Flags.HitboxExpander or not part then return pos end
    local factor = math.clamp(Parallax.Flags.HitboxExpandSize or 1.5, 0, 10)
    local char = part.Parent
    if factor > 1 and char then
        if Parallax.Flags.HitboxExpandTarget == "HumanoidRootPart" then
            local hrp = char:FindFirstChild("HumanoidRootPart")
            if hrp and hrp:IsA("BasePart") and hrp.Parent then
                if expandedHRPs[hrp] == nil then
                    local ok, size = pcall(function() return hrp.Size end)
                    if ok and typeof(size) == "Vector3" then expandedHRPs[hrp] = size end
                end
                local base = expandedHRPs[hrp]
                if base then pcall(function() hrp.Size = base * factor end) end
            end
        else
            local head = char:FindFirstChild("Head")
            if head and head:IsA("BasePart") and head.Parent then
                local rec = expandedHeads[head]
                if not rec then
                    local ok, size, transparency = pcall(function() return head.Size, head.Transparency end)
                    if ok and typeof(size) == "Vector3" then
                        local replica = head:Clone()
                        for _, child in ipairs(replica:GetDescendants()) do
                            if child:IsA("JointInstance") or child:IsA("Constraint") or child:IsA("Attachment") then
                                pcall(function() child:Destroy() end)
                            end
                        end
                        replica.Name = "ParallaxHeadReplica"
                        replica.Anchored = true
                        replica.Massless = true
                        replica.CanCollide = false
                        replica.CanTouch = false
                        replica.CanQuery = false
                        replica.Size = size
                        replica.CFrame = head.CFrame
                        replica.Parent = char
                        rec = {size = size, transparency = transparency or 0, replica = replica}
                        expandedHeads[head] = rec
                    end
                end
                if rec then
                    pcall(function()
                        head.Transparency = 1
                        head.Size = rec.size * factor
                        if rec.replica and rec.replica.Parent then
                            rec.replica.CFrame = head.CFrame
                        end
                    end)
                end
            end
        end
    end
    local jitter = math.clamp(Parallax.Flags.HitboxJitter or 0.5, 0, 1) * 0.5
    local size = part.Size
    local t = os.clock()
    local seed = (part.Position.X + part.Position.Y * 1.7 + part.Position.Z * 2.3) * 0.1
    return pos + Vector3.new(
        math.sin(t * 1.3 + seed) * size.X * jitter,
        math.sin(t * 1.7 + seed * 1.3) * size.Y * jitter,
        math.sin(t * 1.1 + seed * 0.7) * size.Z * jitter
    )
end

local function gethuiParent()
    local ok, res = pcall(function()
        if gethui then
            return gethui()
        end
        return nil
    end)
    if ok and res then
        return res
    end
    local ok2, cg = pcall(function()
        return game:GetService("CoreGui")
    end)
    if ok2 and cg then
        return cg
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local function protectGui(gui)
    local parent = gethuiParent()
    gui.Name = "Parallax_" .. HttpService:GenerateGUID(false):gsub("-", "")
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.DisplayOrder = 999999
    pcall(function()
        if syn and syn.protect_gui then
            syn.protect_gui(gui)
            gui.Parent = parent
            return
        end
    end)
    if not gui.Parent then
        gui.Parent = parent
    end
end

local function connect(sig, fn)
    local c = sig:Connect(fn)
    table.insert(Parallax.Connections, c)
    return c
end

local function disconnectAll()
    for i = #Parallax.Connections, 1, -1 do
        pcall(function()
            Parallax.Connections[i]:Disconnect()
        end)
        Parallax.Connections[i] = nil
    end
    for _, v in pairs(Parallax.Drawings) do
        pcall(function()
            v:Remove()
        end)
    end
    table.clear(Parallax.Drawings)
end

local function safeSetHiddenProperty(inst, prop, value)
    local ok = pcall(function()
        sethiddenproperty(inst, prop, value)
    end)
    return ok
end

local function safeGetHiddenProperty(inst, prop)
    local ok, val = pcall(function()
        return gethiddenproperty(inst, prop)
    end)
    if ok then
        return val
    end
    return nil
end

local refHolder = Instance.new("Part")
refHolder.Anchored = true
refHolder.CanCollide = false
refHolder.Transparency = 1
refHolder.Size = Vector3.new(1, 1, 1)

local NIL_REF
do
    local v = safeGetHiddenProperty(refHolder, "PhysicsRepRootRef")
    if typeof(v) == "InstanceHandle" then
        NIL_REF = v
    end
end

local function mintRef(inst)
    if not inst then
        return nil
    end
    local ok, h = pcall(function()
        refHolder:SetAttribute("r", inst)
        return refHolder:GetAttribute("r")
    end)
    if ok and typeof(h) == "InstanceHandle" then
        return h
    end
    return nil
end

local attachState = {
    Active = false,
    Target = nil,
    Handle = nil,
    LastCFrame = nil,
    ReturnOnRespawn = false,
    HumAutoRotate = nil,
    NoclipOrig = {},
}

local function attachNoclipPart(d)
    if d:IsA("BasePart") then
        if attachState.NoclipOrig[d] == nil then attachState.NoclipOrig[d] = d.CanCollide end
        if d.CanCollide then d.CanCollide = false end
    end
end

local function enableAttachNoclip()
    local char = LocalPlayer.Character
    if not char then return end
    for _, d in ipairs(char:GetDescendants()) do
        attachNoclipPart(d)
    end
end

local function keepAttachNoclip()
    for part in pairs(attachState.NoclipOrig) do
        if part.Parent and part.CanCollide then part.CanCollide = false end
    end
end

local function disableAttachNoclip()
    for part, val in pairs(attachState.NoclipOrig) do
        if part and part.Parent then
            pcall(function() part.CanCollide = val end)
        end
    end
    local char = LocalPlayer.Character
    if char then
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("BasePart") then
                pcall(function()
                    d.CanCollide = attachState.NoclipOrig[d] ~= nil and attachState.NoclipOrig[d] or true
                end)
            end
        end
    end
    attachState.NoclipOrig = {}
end

local function setAttachFallState(blocked)
    pcall(function()
        local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if not hum then return end
        if blocked then
            if attachState.HumAutoRotate == nil then
                attachState.HumAutoRotate = hum.AutoRotate
            end
            hum.AutoRotate = false
            hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
        else
            if attachState.HumAutoRotate ~= nil then
                hum.AutoRotate = attachState.HumAutoRotate
                attachState.HumAutoRotate = nil
            end
            hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
            hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
            hum:ChangeState(Enum.HumanoidStateType.Landed)
        end
    end)
end

pcall(function() workspace.FallenPartsDestroyHeight = 0/0 end)

local function attachPhysicsRef(targetPart)
    if not targetPart then
        return false
    end
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return false
    end
    local tChar = targetPart.Parent
    local tHrp = (tChar and tChar:FindFirstChild("HumanoidRootPart")) or targetPart
    if not attachState.Active or attachState.Target ~= tHrp then
        attachState.LastCFrame = hrp.CFrame
        attachState.Target = tHrp
        attachState.Handle = mintRef(tHrp)
        attachState.Active = true
        enableAttachNoclip()
        setAttachFallState(true)
        pcall(function()
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
    end
    if not attachState.Handle then
        attachState.Handle = mintRef(tHrp)
    end
    safeSetHiddenProperty(hrp, "PhysicsRepRootRef", attachState.Handle)
    safeSetHiddenProperty(hrp, "PhysicsRepRootPart", tHrp)
    safeSetHiddenProperty(hrp, "NetworkIsSleeping", false)
    safeSetHiddenProperty(tHrp, "NetworkIsSleeping", false)
    return true
end

local function detachPhysicsRef(tpBack)
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if hrp then
        pcall(function() safeSetHiddenProperty(hrp, "PhysicsRepRootRef", NIL_REF) end)
        pcall(function() safeSetHiddenProperty(hrp, "PhysicsRepRootPart", nil) end)
        if tpBack ~= false and attachState.LastCFrame then
            pcall(function() hrp.CFrame = attachState.LastCFrame end)
        end
    end
    if attachState.Active then
        setAttachFallState(false)
        disableAttachNoclip()
    end
    attachState.Active = false
    attachState.Target = nil
    attachState.Handle = nil
    attachState.LastCFrame = nil
end

connect(RunService.PreSimulation, function()
    if not attachState.Active then return end
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    local tHrp = attachState.Target
    if not hrp or not tHrp or not tHrp.Parent then
        detachPhysicsRef()
        return
    end
    if not attachState.Handle then
        attachState.Handle = mintRef(tHrp)
    end
    keepAttachNoclip()
    setAttachFallState(true)
    safeSetHiddenProperty(hrp, "PhysicsRepRootRef", attachState.Handle)
    safeSetHiddenProperty(hrp, "PhysicsRepRootPart", tHrp)
    safeSetHiddenProperty(hrp, "NetworkIsSleeping", false)
    pcall(function()
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
    end)
    safeSetHiddenProperty(tHrp, "NetworkIsSleeping", false)
    local pos = tHrp.Position + tHrp.CFrame:VectorToWorldSpace(Vector3.new(
        Parallax.Flags.AttachOffsetX or 0,
        Parallax.Flags.AttachOffsetY or 0,
        Parallax.Flags.AttachOffsetZ or 0
    ))
    local dir = tHrp.Position - pos
    local wantCf
    if dir.Magnitude > 0.001 then
        local up = tHrp.CFrame.UpVector
        if math.abs(dir.Unit:Dot(up)) > 0.99 then
            up = tHrp.CFrame.RightVector
        end
        wantCf = CFrame.lookAt(pos, tHrp.Position, up)
    else
        wantCf = CFrame.new(pos) * (tHrp.CFrame - tHrp.CFrame.Position)
    end
    local cur = hrp.CFrame
    if (cur.Position - wantCf.Position).Magnitude > 0.05
        or cur.LookVector:Dot(wantCf.LookVector) < 0.9994
        or cur.UpVector:Dot(wantCf.UpVector) < 0.9994 then
        pcall(function()
            hrp.CFrame = wantCf
        end)
    end
end)

local function isPlayerEntity(ent)
    return typeof(ent) == "Instance" and ent:IsA("Player")
end

local function getEntityChar(ent)
    if not ent then return nil end
    if isPlayerEntity(ent) then return ent.Character end
    if typeof(ent) == "Instance" and ent:IsA("Model") then return ent end
    return nil
end

local function getEntityName(ent)
    if not ent then return "Unknown" end
    if isPlayerEntity(ent) then
        local display = ent.DisplayName
        if typeof(display) == "string" and display ~= "" then return display end
        return ent.Name or "Unknown"
    end
    if typeof(ent) == "Instance" then return ent.Name end
    return "Unknown"
end

local function isAlive(ent)
    if not ent or not ent.Parent then
        return false
    end
    local char = getEntityChar(ent)
    if not char then
        return false
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hum or not hrp then
        return false
    end
    if hum.Health <= 0 then
        return false
    end
    return true
end

local function isEnemy(ent)
    if isPlayerEntity(ent) then
        if ent == LocalPlayer then
            return false
        end
        if not Parallax.Flags.TeamCheck then
            return true
        end
        if LocalPlayer.Team and ent.Team and LocalPlayer.Team == ent.Team then
            return false
        end
        return true
    end
    return true
end

local npcCache = {List = {}, Last = 0}
local function refreshNPCs()
    local now = os.clock()
    if now - (npcCache.Last or 0) < 1 then return end
    npcCache.Last = now
    local list = {}
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("Model") then
            local hum = d:FindFirstChildOfClass("Humanoid")
            local hrp = d:FindFirstChild("HumanoidRootPart")
            if hum and hrp and hum.Health > 0 then
                local plr = Players:GetPlayerFromCharacter(d)
                if not plr and d ~= LocalPlayer.Character then
                    table.insert(list, d)
                end
            end
        end
    end
    npcCache.List = list
end

local function getCharacter(plr)
    return plr and plr.Character
end

local function getPart(char, name)
    if not char then
        return nil
    end
    local p = char:FindFirstChild(name)
    if p and p:IsA("BasePart") then
        return p
    end
    return nil
end

local function resolveAimPart(char)
    local pref = Parallax.Flags.AimPart or "Head"
    local candidates = {
        Head = {"Head"},
        HumanoidRootPart = {"HumanoidRootPart", "UpperTorso", "Torso"},
        UpperTorso = {"UpperTorso", "Torso", "HumanoidRootPart"},
        Torso = {"Torso", "UpperTorso", "HumanoidRootPart"},
        Closest = {"Head", "UpperTorso", "HumanoidRootPart", "Torso"},
        Random = {"Head", "UpperTorso", "HumanoidRootPart", "Torso", "LeftUpperArm", "RightUpperArm"},
    }
    local list = candidates[pref] or candidates.Head
    if pref == "Closest" then
        local best, bestDist = nil, math.huge
        local mousePos = Parallax.IsTouch and Camera.ViewportSize / 2 or UserInputService:GetMouseLocation()
        for _, n in ipairs(list) do
            local part = getPart(char, n)
            if part then
                local sp, on = Camera:WorldToViewportPoint(part.Position)
                if on then
                    local d = (Vector2.new(sp.X, sp.Y) - mousePos).Magnitude
                    if d < bestDist then
                        bestDist = d
                        best = part
                    end
                end
            end
        end
        if best then
            return best
        end
    end
    if pref == "Random" then
        local pool = {}
        for _, n in ipairs(list) do
            local part = getPart(char, n)
            if part then
                table.insert(pool, part)
            end
        end
        if #pool > 0 then
            return pool[Parallax.RNG:NextInteger(1, #pool)]
        end
    end
    for _, n in ipairs(list) do
        local part = getPart(char, n)
        if part then
            return part
        end
    end
    return char:FindFirstChild("HumanoidRootPart")
end

local function worldToScreen(pos)
    local sp, on = Camera:WorldToViewportPoint(pos)
    return Vector2.new(sp.X, sp.Y), on, sp.Z
end

local function getMousePos()
    if Parallax.IsTouch then
        return Camera.ViewportSize / 2
    end
    local p = UserInputService:GetMouseLocation()
    return Vector2.new(p.X, p.Y)
end

local velocityHistory = setmetatable({}, {__mode = "k"})

local function predictPosition(part, silent)
    if not part then
        return nil
    end
    local pred = silent and (Parallax.Flags.SilentPrediction or 0) or (Parallax.Flags.Prediction or 0)
    local mode = silent and (Parallax.Flags.SilentPredictionMode or Parallax.Flags.PredictionMode or "Velocity")
        or (Parallax.Flags.PredictionMode or "Velocity")
    local pos = part.Position
    if pred <= 0 then
        return pos
    end
    if mode == "Velocity" then
        return pos + (part.AssemblyLinearVelocity * pred)
    elseif mode == "Horizontal" then
        local v = part.AssemblyLinearVelocity
        return pos + Vector3.new(v.X, 0, v.Z) * pred
    elseif mode == "Accelerated" then
        local v = part.AssemblyLinearVelocity
        local last = velocityHistory[part]
        local a = last and (v - last) or Vector3.zero
        velocityHistory[part] = v
        return pos + v * pred + 0.5 * a * pred * pred
    end
    return pos + (part.AssemblyLinearVelocity * pred)
end

local function shouldIgnorePlayer(ent)
    if not ent then
        return true
    end
    if isPlayerEntity(ent) then
        if Parallax.Flags.IgnoreFriends then
            local ok, friend = pcall(function()
                return LocalPlayer:IsFriendsWith(ent.UserId)
            end)
            if ok and friend then
                return true
            end
        end
    end
    local wl = Parallax.Flags.WhitelistPlayers or ""
    if wl ~= "" then
        local n1 = string.lower(getEntityName(ent))
        local n2 = isPlayerEntity(ent) and string.lower(ent.Name) or n1
        for token in string.gmatch(string.lower(wl), "[^,]+") do
            token = token:gsub("^%s*(.-)%s*$", "%1")
            if token ~= "" and (n1 == token or n2 == token) then
                return true
            end
        end
    end
    return false
end

local transparentCache = {List = {}, Last = 0, Threshold = 0.8}

local function refreshTransparentParts()
    local threshold = Parallax.Flags.TransparencyThreshold or 0.8
    local now = os.clock()
    if now - transparentCache.Last < 1 and threshold == transparentCache.Threshold then return end
    transparentCache.Last = now
    transparentCache.Threshold = threshold
    local list = {}
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("BasePart") and d.Transparency >= threshold then
            list[#list + 1] = d
        end
    end
    transparentCache.List = list
end

local function isVisible(targetPart, targetChar, force)
    if not force and not Parallax.Flags.WallCheck then
        return true
    end
    local origin = Camera.CFrame.Position
    local dest = targetPart.Position
    local direction = dest - origin
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local filter = {LocalPlayer.Character, Camera}
    if Parallax.Flags.IgnoreTransparent or (isSilentActive() and Parallax.Flags.SilentIgnoreTransparent) then
        refreshTransparentParts()
        for _, d in ipairs(transparentCache.List) do
            if d.Parent then table.insert(filter, d) end
        end
    end
    params.FilterDescendantsInstances = filter
    params.IgnoreWater = Parallax.Flags.IgnoreWater == true
    local method = Parallax.Flags.WallCheckMethod or "Raycast"
    if method == "CanQuery" then
        local hit = Workspace:Raycast(origin, direction, params)
        if not hit then
            return true
        end
        if hit.Instance:IsDescendantOf(targetChar) then
            return true
        end
        local q = true
        pcall(function()
            q = hit.Instance.CanQuery
        end)
        if not q then
            local p2 = RaycastParams.new()
            p2.FilterType = Enum.RaycastFilterType.Exclude
            local f2 = {LocalPlayer.Character, Camera, hit.Instance}
            p2.FilterDescendantsInstances = f2
            local h2 = Workspace:Raycast(hit.Position + direction.Unit * 0.1, direction - (hit.Position - origin), p2)
            if not h2 then
                return true
            end
            return h2.Instance:IsDescendantOf(targetChar)
        end
        return false
    end
    local result = Workspace:Raycast(origin, direction, params)
    if not result then
        return true
    end
    if result.Instance:IsDescendantOf(targetChar) then
        return true
    end
    if Parallax.Flags.WallbangEnabled == true then
        local thickness = Parallax.Flags.WallbangThickness or 8
        local step = 0.25 + math.clamp(thickness, 0, 40) * 0.05
        local unit = direction.Unit
        local p2 = RaycastParams.new()
        p2.FilterType = Enum.RaycastFilterType.Exclude
        p2.IgnoreWater = params.IgnoreWater
        local excluded = {LocalPlayer.Character, Camera}
        if Parallax.Flags.IgnoreTransparent then
            for _, d in ipairs(transparentCache.List) do
                if d.Parent then excluded[#excluded + 1] = d end
            end
        end
        p2.FilterDescendantsInstances = excluded
        local from = origin
        local remaining = direction
        local hit = result
        for _ = 1, 12 do
            if not hit then return true end
            if hit.Instance:IsDescendantOf(targetChar) then return true end
            local distToTarget = (dest - hit.Position).Magnitude
            if distToTarget <= 0.5 then return true end
            table.insert(excluded, hit.Instance)
            p2.FilterDescendantsInstances = excluded
            local advance = math.min(step, distToTarget * 0.5)
            from = hit.Position + unit * advance
            remaining = dest - from
            if remaining.Magnitude <= 0.01 then return true end
            hit = Workspace:Raycast(from, remaining, p2)
        end
        return false
    end
    return false
end

local function getHealth(ent)
    local char = getEntityChar(ent)
    if not char then
        return 0
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then
        return 0
    end
    return hum.Health
end

local function getDistanceFromCharacter(part)
    local myChar = LocalPlayer.Character
    local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
    if not myHrp or not part then
        return math.huge
    end
    return (myHrp.Position - part.Position).Magnitude
end

local function getPriorityScore(plr, part, isSilent)
    local mode = isSilent and (Parallax.Flags.SilentPriority or "Crosshair") or (Parallax.Flags.Priority or "Crosshair")
    local mousePos = getMousePos()
    if Parallax.Flags.AimMode == "Camera" then
        local vp = Camera.ViewportSize
        mousePos = Vector2.new(vp.X / 2, vp.Y / 2)
    elseif Parallax.Flags.FovCenter == "Screen Center" then
        local vp = Camera.ViewportSize
        mousePos = Vector2.new(vp.X / 2, vp.Y / 2)
    end
    local sp, on = worldToScreen(part.Position)
    if mode == "Crosshair" then
        if not on then
            return math.huge
        end
        return (sp - mousePos).Magnitude
    elseif mode == "Distance" then
        return getDistanceFromCharacter(part)
    elseif mode == "LowestHealth" then
        return getHealth(plr)
    elseif mode == "HighestHealth" then
        return -getHealth(plr)
    elseif mode == "Threat" then
        local d = getDistanceFromCharacter(part)
        local h = math.max(getHealth(plr), 1)
        return d / h
    end
    if not on then
        return math.huge
    end
    return (sp - mousePos).Magnitude
end

local function getTarget(isSilent)
    local bestPlr, bestPart, bestScore = nil, nil, math.huge
    local mousePos = getMousePos()
    if Parallax.Flags.AimMode == "Camera" and not isSilent then
        local vp = Camera.ViewportSize
        mousePos = Vector2.new(vp.X / 2, vp.Y / 2)
    elseif Parallax.Flags.FovCenter == "Screen Center" then
        local vp = Camera.ViewportSize
        mousePos = Vector2.new(vp.X / 2, vp.Y / 2)
    end
    local fov = isSilent and (Parallax.Flags.SilentFOV or 200) or (Parallax.Flags.FOV or 180)
    local maxDist = isSilent and (Parallax.Flags.SilentMaxDistance or 1000) or (Parallax.Flags.MaxDistance or 1000)
    local useFOV = isSilent and (Parallax.Flags.SilentUseFOV ~= false) or (not isSilent and Parallax.Flags.UseFOV ~= false)
    local visibleOnly = isSilent and (Parallax.Flags.SilentWallCheck == true) or (not isSilent and Parallax.Flags.WallCheck == true)
    local needVisible = visibleOnly
    local function flag(name, default)
        if isSilent then
            local sv = Parallax.Flags["Silent" .. name]
            if sv ~= nil then return sv end
        end
        local v = Parallax.Flags[name]
        if v == nil then return default end
        return v
    end
    local function canUse(plr, part, char, sticky)
        if not plr or not part or not char then return false end
        if flag("IgnoreForcefield", false) and char:FindFirstChildOfClass("ForceField") then return false end
        if flag("CheckHumanoid", false) then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if not hum or hum.Health <= 0 then return false end
        end
        if flag("IgnoreSeated", false) then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum and hum.SeatPart then return false end
        end
        if flag("IgnoreAnchored", false) and part.Anchored then return false end
        local minH = flag("MinHealth", 0) or 0
        local maxH = flag("MaxHealthCheck", 0) or 0
        if minH > 0 and getHealth(plr) < minH then return false end
        if maxH > 0 and getHealth(plr) > maxH then return false end
        local dist = getDistanceFromCharacter(part)
        local dynFov = fov
        if Parallax.Flags.DynamicFOV or (not isSilent and Parallax.Flags.AimDynamicFOV) then
            local mn = (not isSilent and Parallax.Flags.AimDynamicFOVMin) or Parallax.Flags.DynamicFOVMin or 60
            local mx = (not isSilent and Parallax.Flags.AimDynamicFOVMax) or Parallax.Flags.DynamicFOVMax or 220
            local t = math.clamp(dist / math.max(maxDist, 1), 0, 1)
            dynFov = mx - (mx - mn) * t
        end
        if dist > maxDist then return false end
        local predicted = predictPosition(part)
        local sp, on, depth = worldToScreen(predicted)
        if not sticky then
            if not on or depth <= 0 then return false end
            local screenDist = (sp - mousePos).Magnitude
            if useFOV and screenDist > dynFov then return false end
        end
        if needVisible and not isVisible(part, char) then return false end
        local score = getPriorityScore(plr, part, isSilent)
        if isSilent and Parallax.Flags.SilentPriority == "Crosshair" then score = sticky and 0 or (on and (sp - mousePos).Magnitude or math.huge) end
        return true, sticky and 0 or score
    end

    if Parallax.Flags.StickyTarget and not isSilent and Parallax.Target and isAlive(Parallax.Target) and isEnemy(Parallax.Target) and not shouldIgnorePlayer(Parallax.Target) then
        local char = getEntityChar(Parallax.Target)
        local part = char and resolveAimPart(char)
        if part then
            Parallax.TargetAcquiredAt = os.clock()
            return Parallax.Target, part
        end
    end

    if not isSilent and not Parallax.Flags.StickyTarget and (Parallax.Flags.RetargetDelay or 0) > 0
        and Parallax.Target and isAlive(Parallax.Target) and isEnemy(Parallax.Target) and not shouldIgnorePlayer(Parallax.Target) then
        if os.clock() - (Parallax.TargetAcquiredAt or 0) <= Parallax.Flags.RetargetDelay then
            local char = getEntityChar(Parallax.Target)
            local part = resolveAimPart(char)
            if part then
                local okUse = canUse(Parallax.Target, part, char, true)
                if okUse then
                    return Parallax.Target, part
                end
            end
        end
    end

    local players = Players:GetPlayers()
    for i = 1, #players do
        local plr = players[i]
        local skipFriend = false
        if isSilent and Parallax.Flags.SilentIgnoreFriends then
            local okF, friend = pcall(function() return LocalPlayer:IsFriendsWith(plr.UserId) end)
            skipFriend = okF and friend == true
        end
        if plr ~= LocalPlayer and not skipFriend and (not isSilent or not Parallax.Flags.SilentTeamCheck or isEnemy(plr)) and isAlive(plr) and not shouldIgnorePlayer(plr) then
            local char = plr.Character
            local part = resolveAimPart(char)
            if part then
                local okUse, score = canUse(plr, part, char)
                if okUse and score < bestScore then
                    bestScore = score
                    bestPlr = plr
                    bestPart = part
                end
            end
        end
    end
    local wantNPC = (isSilent and Parallax.Flags.SilentNPCs) or ((not isSilent) and Parallax.Flags.AimbotNPCs)
    if wantNPC then
        refreshNPCs()
        for i = 1, #npcCache.List do
            local npc = npcCache.List[i]
            if npc and npc.Parent and isAlive(npc) then
                local char = npc
                local part = resolveAimPart(char)
                if part then
                    local okUse, score = canUse(npc, part, char)
                    if okUse and score < bestScore then
                        bestScore = score
                        bestPlr = npc
                        bestPart = part
                    end
                end
            end
        end
    end
    if not isSilent and bestPlr and bestPlr ~= Parallax.Target then
        Parallax.TargetAcquiredAt = os.clock()
    end
    return bestPlr, bestPart
end

local function makeDrawing(class, props)
    local obj = Drawing.new(class)
    for k, v in pairs(props or {}) do
        obj[k] = v
    end
    table.insert(Parallax.Drawings, obj)
    return obj
end

local function createESP(plr)
    if Parallax.ESP[plr] then
        return
    end
    local e = {}
    e.BoxOutline = makeDrawing("Square", {Thickness = 3, Filled = false, Color = Color3.new(0,0,0), Transparency = 1, Visible = false, ZIndex = 1})
    e.Box = makeDrawing("Square", {Thickness = 1, Filled = false, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 2})
    e.BoxFill = makeDrawing("Square", {Thickness = 1, Filled = true, Color = Parallax.Accent, Transparency = 0.15, Visible = false, ZIndex = 0})
    e.TracerOutline = makeDrawing("Line", {Thickness = 3, Color = Color3.new(0,0,0), Transparency = 1, Visible = false, ZIndex = 1})
    e.Tracer = makeDrawing("Line", {Thickness = 1, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 2})
    e.Name = makeDrawing("Text", {Size = 13, Center = true, Outline = true, Color = Color3.new(1,1,1), Visible = false, ZIndex = 3})
    e.Distance = makeDrawing("Text", {Size = 12, Center = true, Outline = true, Color = Color3.new(1,1,1), Visible = false, ZIndex = 3})
    e.HealthText = makeDrawing("Text", {Size = 12, Center = false, Outline = true, Color = Color3.new(1,1,1), Visible = false, ZIndex = 3})
    e.HealthBarOutline = makeDrawing("Square", {Thickness = 1, Filled = true, Color = Color3.new(0,0,0), Transparency = 1, Visible = false, ZIndex = 1})
    e.HealthBar = makeDrawing("Square", {Thickness = 1, Filled = true, Color = Color3.fromRGB(0,255,0), Transparency = 1, Visible = false, ZIndex = 2})
    e.HeadDot = makeDrawing("Circle", {Thickness = 1, Filled = true, Radius = 3, Color = Parallax.Accent, Visible = false, ZIndex = 2})
    e.Marker = makeDrawing("Triangle", {Thickness = 1, Filled = true, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 5})
    e.Skeleton = {}
    for i = 1, 12 do
        e.Skeleton[i] = makeDrawing("Line", {Thickness = 1, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 2})
    end
    e.TracerFx = {}
    for i = 1, 8 do
        e.TracerFx[i] = makeDrawing("Line", {Thickness = 1, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 3})
    end
    e.Arrow = makeDrawing("Triangle", {Thickness = 1, Filled = true, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 4})
    e.BoxCorners = {}
    for i = 1, 8 do
        e.BoxCorners[i] = makeDrawing("Line", {Thickness = 1, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 3})
    end
    e.Joints = {}
    for i = 1, 12 do
        e.Joints[i] = makeDrawing("Circle", {Thickness = 1, Filled = true, Radius = 2, Color = Parallax.Accent, Visible = false, ZIndex = 3})
    end
    e.SpiritRing = {}
    for i = 1, 12 do
        e.SpiritRing[i] = makeDrawing("Line", {Thickness = 1, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 2})
    end
    e.HoverDiamond = {}
    for i = 1, 2 do
        e.HoverDiamond[i] = makeDrawing("Triangle", {Thickness = 1, Filled = true, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 4})
    end
    Parallax.ESP[plr] = e
end

local function dropDrawing(d)
    pcall(function() d:Remove() end)
    local idx = table.find(Parallax.Drawings, d)
    if idx then table.remove(Parallax.Drawings, idx) end
end

local function removeESP(plr)
    local e = Parallax.ESP[plr]
    if not e then
        return
    end
    for k, v in pairs(e) do
        if k == "Skeleton" or k == "TracerFx" or k == "ChamParts" or k == "BoxCorners" or k == "Joints" or k == "SpiritRing" or k == "HoverDiamond" then
            for _, l in ipairs(v) do
                dropDrawing(l)
            end
        else
            dropDrawing(v)
        end
    end
    Parallax.ESP[plr] = nil
end

local function clearESP()
    for plr, _ in pairs(Parallax.ESP) do
        removeESP(plr)
    end
end

local function hideESPEntry(e)
    e.BoxOutline.Visible = false
    e.Box.Visible = false
    e.BoxFill.Visible = false
    e.Tracer.Visible = false
    e.TracerOutline.Visible = false
    e.Name.Visible = false
    e.Distance.Visible = false
    e.HealthText.Visible = false
    e.HealthBarOutline.Visible = false
    e.HealthBar.Visible = false
    e.HeadDot.Visible = false
    if e.Marker then e.Marker.Visible = false end
    if e.Arrow then e.Arrow.Visible = false end
    for _, l in ipairs(e.Skeleton) do
        l.Visible = false
    end
    if e.TracerFx then
        for _, l in ipairs(e.TracerFx) do
            l.Visible = false
        end
    end
    if e.ChamParts then
        for _, d in ipairs(e.ChamParts) do
            d.Visible = false
        end
    end
    if e.BoxCorners then
        for _, d in ipairs(e.BoxCorners) do
            d.Visible = false
        end
    end
    if e.Joints then
        for _, d in ipairs(e.Joints) do
            d.Visible = false
        end
    end
    if e.SpiritRing then
        for _, d in ipairs(e.SpiritRing) do
            d.Visible = false
        end
    end
    if e.HoverDiamond then
        for _, d in ipairs(e.HoverDiamond) do
            d.Visible = false
        end
    end
end
local FOVCircle = makeDrawing("Circle", {Thickness = 1, Filled = false, Radius = 150, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 210, NumSides = 64})
local FOVCircleOutline = makeDrawing("Circle", {Thickness = 3, Filled = false, Radius = 150, Color = Color3.new(0,0,0), Transparency = 0.7, Visible = false, ZIndex = 209, NumSides = 64})
local SilentFOVCircle = makeDrawing("Circle", {Thickness = 1, Filled = false, Radius = 100, Color = Color3.fromRGB(255, 100, 255), Transparency = 1, Visible = false, ZIndex = 210, NumSides = 64})
local TargetReticle = makeDrawing("Circle", {Thickness = 1, Filled = false, Radius = 16, Color = Color3.fromHex("#6b328f"), Transparency = 1, Visible = false, ZIndex = 215, NumSides = 32})
local CrosshairLines = {}
for i = 1, 4 do
    CrosshairLines[i] = makeDrawing("Line", {Thickness = 2, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 220})
end
local CrosshairDot = makeDrawing("Circle", {Thickness = 1, Filled = true, Radius = 2, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 222})
local CrosshairCircle = makeDrawing("Circle", {Thickness = 1, Filled = false, Radius = 16, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 221, NumSides = 48})
local CrosshairOutlineLines = {}
for i = 1, 4 do
    CrosshairOutlineLines[i] = makeDrawing("Line", {Thickness = 4, Color = Color3.new(0,0,0), Transparency = 1, Visible = false, ZIndex = 219})
end

local AimTargetLine = makeDrawing("Line", {Thickness = 1, Color = Color3.fromHex("#6b328f"), Transparency = 1, Visible = false, ZIndex = 224})
local SilentTargetLine = makeDrawing("Line", {Thickness = 1, Color = Color3.fromRGB(255, 120, 255), Transparency = 1, Visible = false, ZIndex = 225})

local MATH_CROSS_SEGMENTS = 128
local MathCrossLines = {}
local MathCrossOutline = {}
for i = 1, MATH_CROSS_SEGMENTS do
    MathCrossLines[i] = makeDrawing("Line", {Thickness = 1, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 223})
    MathCrossOutline[i] = makeDrawing("Line", {Thickness = 3, Color = Color3.new(0,0,0), Transparency = 1, Visible = false, ZIndex = 222})
end

local function mathCrossPoint(style, u, t, radius)
    local a = u * math.pi * 2 + t * 0.4
    if style == "Fold" then
        local bx = math.sin(3 * a) + 0.5 * math.sin(a)
        local bz = math.cos(3 * a) - 0.5 * math.cos(a)
        local c, s = 0.70710678, 0.70710678
        return Vector2.new((bx * c - bz * s) * radius, (bx * s + bz * c) * radius)
    elseif style == "Rose" then
        local r = radius * math.cos(5 * a)
        return Vector2.new(math.cos(a) * r, math.sin(a) * r)
    elseif style == "Eight" then
        return Vector2.new(math.cos(a) * radius, math.sin(a) * math.cos(a) * radius)
    elseif style == "Gear" then
        local r = radius * (0.84 + 0.16 * math.cos(8 * a + t * 0.5))
        return Vector2.new(math.cos(a) * r, math.sin(a) * r)
    elseif style == "Star" then
        local r = radius * (0.58 + 0.42 * math.abs(math.cos(2.5 * a)))
        return Vector2.new(math.cos(a) * r, math.sin(a) * r)
    elseif style == "Butterfly" then
        local r = (math.exp(math.cos(a)) - 2 * math.cos(4 * a) + math.sin(a / 12) ^ 5) * radius * 0.26
        return Vector2.new(math.sin(a) * r, math.cos(a) * r)
    elseif style == "Snowflake" then
        local r = radius * (0.52 + 0.36 * math.abs(math.cos(3 * a)) + 0.1 * math.cos(18 * a + t * 0.3))
        return Vector2.new(math.cos(a) * r, math.sin(a) * r)
    end
    local th = u * math.pi * 4 + t * 1.1
    local ph = u * math.pi * 14 + t * 2.6
    local rr = (0.62 + math.cos(ph) * 0.24) * radius
    return Vector2.new(math.cos(th) * rr, math.sin(th) * rr)
end

local function drawMathCrosshair(style, center, col, t, radius, thickness, outline)
    for i = 1, MATH_CROSS_SEGMENTS do
        local a = mathCrossPoint(style, (i - 1) / MATH_CROSS_SEGMENTS, t, radius) + center
        local b = mathCrossPoint(style, i / MATH_CROSS_SEGMENTS, t, radius) + center
        local line = MathCrossLines[i]
        line.From = a
        line.To = b
        line.Color = col
        line.Thickness = thickness
        line.Visible = true
        local o = MathCrossOutline[i]
        o.From = a
        o.To = b
        o.Thickness = thickness + 2
        o.Color = Color3.new(0, 0, 0)
        o.Visible = outline
    end
end

local function hideMathCrosshair()
    for i = 1, MATH_CROSS_SEGMENTS do
        MathCrossLines[i].Visible = false
        MathCrossOutline[i].Visible = false
    end
end

local function getTracerOrigin()
    local mode = Parallax.Flags.TracerOrigin or "Bottom"
    local vp = Camera.ViewportSize
    if mode == "Bottom" then
        return Vector2.new(vp.X / 2, vp.Y - 2)
    elseif mode == "Top" then
        return Vector2.new(vp.X / 2, 2)
    elseif mode == "Center" then
        return Vector2.new(vp.X / 2, vp.Y / 2)
    elseif mode == "Mouse" then
        return getMousePos()
    end
    return Vector2.new(vp.X / 2, vp.Y - 2)
end

local function getBoxPoints(char)
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local head = char:FindFirstChild("Head")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp then
        return nil
    end
    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    local any = false
    local points = {
        hrp.Position + Vector3.new(2, 3, 0), hrp.Position + Vector3.new(-2, 3, 0),
        hrp.Position + Vector3.new(2, -3, 0), hrp.Position + Vector3.new(-2, -3, 0),
        hrp.Position + Vector3.new(0, 3.5, 0), hrp.Position + Vector3.new(0, -3.5, 0),
    }
    if head then
        table.insert(points, head.Position + Vector3.new(0, 0.5, 0))
        table.insert(points, head.Position + Vector3.new(1, 0, 0))
        table.insert(points, head.Position + Vector3.new(-1, 0, 0))
    end
    for _, p in ipairs(points) do
        local sp, on = worldToScreen(p)
        if on then
            minX = math.min(minX, sp.X)
            minY = math.min(minY, sp.Y)
            maxX = math.max(maxX, sp.X)
            maxY = math.max(maxY, sp.Y)
            any = true
        end
    end
    if not any then
        return nil
    end
    if (maxX - minX) < 2 or (maxY - minY) < 2 then
        return nil
    end
    return {Min = Vector2.new(minX, minY), Max = Vector2.new(maxX, maxY)}
end

local function shouldShowESP(ent)
    if not Parallax.Flags.ESPEnabled then
        return false
    end
    if not ent or ent == LocalPlayer then
        return false
    end
    local isNpc = not isPlayerEntity(ent)
    if isNpc and not Parallax.Flags.ESPNPCs then
        return false
    end
    if not isNpc then
        if not Parallax.Flags.ESPShowTeam and not isEnemy(ent) then
            return false
        end
    end
    if Parallax.Flags.ESPAliveCheck and not isAlive(ent) then
        return false
    end
    local char = getEntityChar(ent)
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return false
    end
    local maxD = Parallax.Flags.ESPMaxDistance or 2000
    if getDistanceFromCharacter(hrp) > maxD then
        return false
    end
    if Parallax.Flags.ESPVisibleOnly and not isVisible(hrp, char, true) then
        return false
    end
    return true
end

local function shouldShowChams(ent)
    if not ent or ent == LocalPlayer then
        return false
    end
    local isNpc = not isPlayerEntity(ent)
    if isNpc and Parallax.Flags.ChamNPCs ~= true then
        return false
    end
    if not isNpc and Parallax.Flags.ChamTeamCheck and not isEnemy(ent) then
        return false
    end
    if not isAlive(ent) then
        return false
    end
    if Parallax.Flags.ChamTargetOnly and not isMarkedTarget(ent) then
        return false
    end
    local char = getEntityChar(ent)
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return false
    end
    if getDistanceFromCharacter(hrp) > (Parallax.Flags.ChamMaxDistance or Parallax.Flags.ESPMaxDistance or 2000) then
        return false
    end
    if Parallax.Flags.ChamVisibleOnly and not isVisible(hrp, char, true) then
        return false
    end
    return true
end

local CHAM_CORNERS = {
    {-1,-1,-1}, {-1,-1,1}, {-1,1,-1}, {-1,1,1},
    {1,-1,-1}, {1,-1,1}, {1,1,-1}, {1,1,1},
    {-1,0,-1}, {-1,0,1}, {1,0,-1}, {1,0,1},
}

local function projectChamBox(part)
    local cf = part.CFrame
    local sx, sy, sz = part.Size.X / 2, part.Size.Y / 2, part.Size.Z / 2
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    for i = 1, #CHAM_CORNERS do
        local o = CHAM_CORNERS[i]
        local sp, on = worldToScreen(cf * Vector3.new(o[1] * sx, o[2] * sy, o[3] * sz))
        if not on or sp.X ~= sp.X or sp.Y ~= sp.Y then
            return nil
        end
        minX = math.min(minX, sp.X)
        minY = math.min(minY, sp.Y)
        maxX = math.max(maxX, sp.X)
        maxY = math.max(maxY, sp.Y)
    end
    if (maxX - minX) < 1 or (maxY - minY) < 1 then
        return nil
    end
    return Vector2.new(minX, minY), Vector2.new(maxX, maxY)
end

local function getChamColors(t, ent, char, visible, frac)
    local color = Parallax.Flags.UseHiddenColor ~= false and not visible
        and (Parallax.Flags.ChamHiddenColor or Color3.fromRGB(180, 60, 60))
        or (Parallax.Flags.ChamVisibleColor or Parallax.Accent)
    local outline = (not visible and Parallax.Flags.ChamHiddenOutlineColor)
        or Parallax.Flags.ChamOutlineColor or Color3.new(1, 1, 1)
    if Parallax.Flags.ChamRainbow then
        color = Color3.fromHSV((t * (Parallax.Flags.ChamEffectSpeed or 1) * 0.25) % 1, 0.85, 1)
        outline = Color3.fromHSV((t * (Parallax.Flags.ChamEffectSpeed or 1) * 0.25 + 0.15) % 1, 0.6, 1)
    elseif Parallax.Flags.ChamTeamColor and isPlayerEntity(ent) and ent.Team and ent.Team.TeamColor then
        color = ent.Team.TeamColor.Color
    end
    local fx = Parallax.Flags.ChamEffect or "None"
    local ct = t * (Parallax.Flags.ChamEffectSpeed or 1)
    if fx == "Lightning" then
        local pulse = 0.5 + 0.5 * math.sin(ct * 10)
        color = Color3.fromRGB(120, 180, 255):Lerp(Color3.new(1, 1, 1), pulse * 0.5)
        outline = Color3.fromRGB(200, 230, 255)
    elseif fx == "Cosmic" then
        local hcol = (ct * 0.12) % 1
        color = Color3.fromHSV(hcol, 0.7, 1)
        outline = Color3.fromHSV((hcol + 0.2) % 1, 0.5, 1)
    elseif fx == "Galaxy" then
        local hcol = (0.72 + math.sin(ct * 0.7) * 0.08) % 1
        color = Color3.fromHSV(hcol, 0.75, 1)
        outline = Color3.fromRGB(255, 200, 255)
    elseif fx == "Matrix" then
        local pulse = 0.5 + 0.5 * math.sin(ct * 6)
        color = Color3.fromRGB(20, 255, 90):Lerp(Color3.fromRGB(0, 120, 40), pulse * 0.4)
        outline = Color3.fromRGB(140, 255, 170)
    elseif fx == "Rainbow" then
        color = Color3.fromHSV((ct * 0.25) % 1, 0.85, 1)
        outline = Color3.fromHSV((ct * 0.25 + 0.15) % 1, 0.6, 1)
    elseif fx == "Pulse" then
        local pulse = 0.5 + 0.5 * math.sin(ct * 8)
        color = color:Lerp(Color3.new(1, 1, 1), pulse * 0.5)
        outline = Color3.new(1, 1, 1)
    end
    if isMarkedTarget(ent) then
        color = Parallax.Flags.ChamTargetColor or Parallax.Flags.ESPTargetColor or Color3.fromRGB(255, 220, 80)
    end
    if Parallax.Flags.ColorMode and Parallax.Flags.ColorMode ~= "Off" then
        color = universalColor(color, t, frac)
        if Parallax.Flags.ColorMode ~= "Gradient" then
            outline = universalColor(outline, t, frac)
        end
    end
    return color, outline
end

local CHAM_PART_NAMES = {
    "Head", "UpperTorso", "Torso", "LowerTorso", "HumanoidRootPart",
    "LeftUpperArm", "Left Arm", "RightUpperArm", "Right Arm",
    "LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand",
    "LeftUpperLeg", "Left Leg", "RightUpperLeg", "Right Leg",
    "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot",
}

local function updateDrawingChams(entities, t)
    for _, ent in ipairs(entities) do
        if not Parallax.ESP[ent] then
            createESP(ent)
        end
        local e = Parallax.ESP[ent]
        if not shouldShowChams(ent) then
            if e.ChamParts then
                for _, d in ipairs(e.ChamParts) do
                    d.Visible = false
                end
            end
        else
            if not e.ChamParts then
                e.ChamParts = {}
                for i = 1, 40 do
                    local isOutline = i % 2 == 0
                    e.ChamParts[i] = makeDrawing("Square", {
                        Thickness = Parallax.Flags.ChamBoxThickness or 1,
                        Filled = not isOutline,
                        Color = Parallax.Accent,
                        Transparency = 1,
                        Visible = false,
                        ZIndex = isOutline and 4 or 3,
                    })
                end
            end
            local char = getEntityChar(ent)
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local visible = hrp and isVisible(hrp, char, true)
            local fillTrans = math.clamp((not visible and Parallax.Flags.ChamHiddenFill) or Parallax.Flags.ChamFill or 0.5, 0, 1)
            local outlineTrans = math.clamp(Parallax.Flags.ChamOutline or 0, 0, 1)
            local thickness = Parallax.Flags.ChamBoxThickness or 1
            local pulse = Parallax.Flags.ChamPulse and (0.75 + 0.25 * math.sin(t * (Parallax.Flags.ChamEffectSpeed or 1) * 8)) or 1
            local slot = 0
            local seen = {}
            for _, name in ipairs(CHAM_PART_NAMES) do
                local part = getPart(char, name)
                if part and not seen[part] then
                    seen[part] = true
                    slot = slot + 1
                    if slot > 20 then break end
                    local minP, maxP = projectChamBox(part)
                    local fill = e.ChamParts[(slot - 1) * 2 + 1]
                    local edge = e.ChamParts[(slot - 1) * 2 + 2]
                    if minP then
                        local size = maxP - minP
                        local color, outline = getChamColors(t, ent, char, visible, slot / 20)
                        fill.Position = minP
                        fill.Size = size
                        fill.Color = color
                        fill.Transparency = math.clamp(fillTrans * pulse, 0, 1)
                        fill.Thickness = thickness
                        fill.Visible = true
                        edge.Position = minP
                        edge.Size = size
                        edge.Color = outline
                        edge.Transparency = math.clamp(outlineTrans * pulse, 0, 1)
                        edge.Thickness = thickness
                        edge.Visible = true
                    else
                        fill.Visible = false
                        edge.Visible = false
                    end
                end
            end
            for i = slot * 2 + 1, #e.ChamParts do
                e.ChamParts[i].Visible = false
            end
        end
    end
end

local function getSkeletonPairs(char)
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local head = char:FindFirstChild("Head")
    local uTorso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
    local lTorso = char:FindFirstChild("LowerTorso") or uTorso
    local lArm = char:FindFirstChild("LeftUpperArm") or char:FindFirstChild("Left Arm")
    local rArm = char:FindFirstChild("RightUpperArm") or char:FindFirstChild("Right Arm")
    local lLeg = char:FindFirstChild("LeftUpperLeg") or char:FindFirstChild("Left Leg")
    local rLeg = char:FindFirstChild("RightUpperLeg") or char:FindFirstChild("Right Leg")
    local lFoot = char:FindFirstChild("LeftFoot") or char:FindFirstChild("LeftLowerLeg") or lLeg
    local rFoot = char:FindFirstChild("RightFoot") or char:FindFirstChild("RightLowerLeg") or rLeg
    local lHand = char:FindFirstChild("LeftHand") or char:FindFirstChild("LeftLowerArm") or lArm
    local rHand = char:FindFirstChild("RightHand") or char:FindFirstChild("RightLowerArm") or rArm
    local pairsList = {}
    local function add(a,b)
        if a and b and a:IsA("BasePart") and b:IsA("BasePart") then table.insert(pairsList, {a,b}) end
    end
    add(head, uTorso)
    add(uTorso, lTorso)
    add(uTorso, lArm)
    add(uTorso, rArm)
    add(lTorso, lLeg)
    add(lTorso, rLeg)
    add(lArm, lHand)
    add(rArm, rHand)
    add(lLeg, lFoot)
    add(rLeg, rFoot)
    if not char:FindFirstChild("UpperTorso") and hrp then
        add(hrp, lArm)
        add(hrp, rArm)
    end
    return pairsList
end

local function updateESP()
    local entities = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then table.insert(entities, p) end
    end
    if Parallax.Flags.ESPNPCs then
        refreshNPCs()
        for _, n in ipairs(npcCache.List) do
            if n and n.Parent then table.insert(entities, n) end
        end
    end
    for _, ent in ipairs(entities) do
        if not Parallax.ESP[ent] then
            createESP(ent)
        end
        local e = Parallax.ESP[ent]
        if not shouldShowESP(ent) then
            hideESPEntry(e)
        else
            local char = getEntityChar(ent)
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local head = char and char:FindFirstChild("Head")
            local box = getBoxPoints(char)
            if Parallax.Flags.ESPTargetOnly and Parallax.Target ~= ent then
                hideESPEntry(e)
            else
            local visible = hrp and isVisible(hrp, char, true) or false
            local color = Parallax.Flags.UseHiddenColor ~= false and not visible
                and (Parallax.Flags.ESPHiddenColor or Color3.fromRGB(200, 80, 80))
                or (Parallax.Flags.ESPVisibleColor or Parallax.Accent)
            if Parallax.Flags.ESPHealthColor and hum then
                local hpFrac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
                color = Color3.fromHSV(hpFrac * 0.33, 1, 1)
            end
            if isPlayerEntity(ent) and Parallax.Flags.ESPTeamColor and ent.Team and ent.Team.TeamColor then
                color = ent.Team.TeamColor.Color
            end
            if isMarkedTarget(ent) then
                color = Parallax.Flags.ESPTargetColor or Color3.fromRGB(255, 220, 80)
            end
            if Parallax.Flags.ColorMode and Parallax.Flags.ColorMode ~= "Off" then
                local vp = Camera.ViewportSize
                local f = box and ((box.Min.Y + box.Max.Y) * 0.5) / math.max(vp.Y, 1) or 0
                color = universalColor(color, os.clock(), f)
            elseif Parallax.Flags.RainbowESP then
                color = Color3.fromHSV((os.clock() * 0.15) % 1, 0.85, 1)
            end
                if box then
                    local pos = box.Min
                    local size = box.Max - box.Min
                    e.BoxOutline.Size = size
                    e.BoxOutline.Position = pos
                    e.BoxOutline.Thickness = Parallax.Flags.ESPBoxOutlineThickness or 3
                    e.BoxOutline.Visible = Parallax.Flags.ESPBoxes and Parallax.Flags.ESPBoxOutline ~= false
                    e.Box.Size = size
                    e.Box.Position = pos
                    e.Box.Color = (Parallax.Flags.ESPCustomColors and Parallax.Flags.ESPBoxColor) or color
                    e.Box.Thickness = Parallax.Flags.ESPBoxThickness or 1
                    e.Box.Transparency = Parallax.Flags.ESPBoxTransparency or 1
                    e.Box.Visible = Parallax.Flags.ESPBoxes == true
                    e.BoxFill.Size = size
                    e.BoxFill.Position = pos
                    e.BoxFill.Color = (Parallax.Flags.ESPCustomColors and Parallax.Flags.ESPFillColor) or color
                    e.BoxFill.Transparency = Parallax.Flags.ESPPulse
                        and math.clamp((Parallax.Flags.ESPFillTransparency or 0.15) * (0.6 + 0.4 * math.sin(os.clock() * 6)), 0, 1)
                        or Parallax.Flags.ESPFillTransparency or 0.15
                    e.BoxFill.Visible = Parallax.Flags.ESPFill == true

                    if Parallax.Flags.ESPBoxStyle == "Corners" then
                        e.BoxOutline.Visible = false
                        e.Box.Visible = false
                        e.BoxFill.Visible = false
                        local cl = math.min(Parallax.Flags.ESPCornerLength or 7, size.X * 0.45, size.Y * 0.45)
                        local cc = (Parallax.Flags.ESPCustomColors and Parallax.Flags.ESPBoxColor) or color
                        local th = Parallax.Flags.ESPBoxThickness or 1
                        local x0, y0 = pos.X, pos.Y
                        local x1, y1 = pos.X + size.X, pos.Y + size.Y
                        local l = e.BoxCorners
                        l[1].From = Vector2.new(x0, y0); l[1].To = Vector2.new(x0 + cl, y0)
                        l[2].From = Vector2.new(x0, y0); l[2].To = Vector2.new(x0, y0 + cl)
                        l[3].From = Vector2.new(x1, y0); l[3].To = Vector2.new(x1 - cl, y0)
                        l[4].From = Vector2.new(x1, y0); l[4].To = Vector2.new(x1, y0 + cl)
                        l[5].From = Vector2.new(x0, y1); l[5].To = Vector2.new(x0 + cl, y1)
                        l[6].From = Vector2.new(x0, y1); l[6].To = Vector2.new(x0, y1 - cl)
                        l[7].From = Vector2.new(x1, y1); l[7].To = Vector2.new(x1 - cl, y1)
                        l[8].From = Vector2.new(x1, y1); l[8].To = Vector2.new(x1, y1 - cl)
                        for i = 1, 8 do
                            l[i].Color = cc
                            l[i].Thickness = th
                            l[i].Visible = Parallax.Flags.ESPBoxes == true
                        end
                    else
                        for _, line in ipairs(e.BoxCorners) do line.Visible = false end
                    end

                    local barW = Parallax.Flags.ESPHealthBarWidth or 2
                    local barX = Parallax.Flags.ESPHealthBarSide == "Right" and (pos.X + size.X + 5) or (pos.X - 5)
                    local health = hum and hum.Health or 0
                    local maxHealth = hum and hum.MaxHealth or 100
                    local hpFrac = math.clamp(health / math.max(maxHealth, 1), 0, 1)
                    e.HealthBarOutline.Size = Vector2.new(barW + 1, size.Y)
                    e.HealthBarOutline.Position = Vector2.new(barX, pos.Y)
                    e.HealthBarOutline.Visible = Parallax.Flags.ESPHealthBar == true
                    e.HealthBar.Size = Vector2.new(barW, size.Y * hpFrac)
                    e.HealthBar.Position = Vector2.new(barX + 0.5, pos.Y + size.Y * (1 - hpFrac))
                    if Parallax.Flags.ESPBarColorMode == "Static" and Parallax.Flags.ESPCustomColors then
                        e.HealthBar.Color = Parallax.Flags.ESPBarColor or color
                    elseif Parallax.Flags.ESPBarColorMode == "Team" and isPlayerEntity(ent) and ent.Team and ent.Team.TeamColor then
                        e.HealthBar.Color = ent.Team.TeamColor.Color
                    else
                        e.HealthBar.Color = Color3.fromHSV(hpFrac * 0.33, 1, 1)
                    end
                    e.HealthBar.Visible = Parallax.Flags.ESPHealthBar == true

                    local nameText = getEntityName(ent)
                    local nameMax = Parallax.Flags.ESPNameMax or 0
                    if nameMax > 0 and #nameText > nameMax then nameText = nameText:sub(1, nameMax - 1) .. "…" end
                    e.Name.Text = nameText
                    e.Name.Position = Vector2.new(pos.X + size.X / 2, pos.Y - 15)
                    e.Name.Color = (Parallax.Flags.ESPCustomColors and Parallax.Flags.ESPNameColor) or color
                    e.Name.Size = Parallax.Flags.ESPNameSize or 13
                    e.Name.Outline = Parallax.Flags.ESPNameOutline ~= false
                    e.Name.Visible = Parallax.Flags.ESPNames == true

                    local d = math.floor(getDistanceFromCharacter(hrp))
                    local unit = Parallax.Flags.ESPDistanceUnit or "m"
                    e.Distance.Text = tostring(d) .. unit
                    local distY = Parallax.Flags.ESPDistancePos == "Top" and (pos.Y - 30) or (pos.Y + size.Y + 2)
                    e.Distance.Position = Vector2.new(pos.X + size.X / 2, distY)
                    e.Distance.Color = Parallax.Flags.ESPDistanceColor or Color3.new(1,1,1)
                    e.Distance.Size = Parallax.Flags.ESPDistanceSize or 12
                    e.Distance.Outline = Parallax.Flags.ESPDistanceOutline ~= false
                    e.Distance.Visible = Parallax.Flags.ESPDistance == true

                    e.HealthText.Text = tostring(math.floor(health))
                    e.HealthText.Position = Vector2.new(Parallax.Flags.ESPHealthBarSide == "Right" and (barX + barW + 6) or (barX - 16), pos.Y + size.Y * (1 - hpFrac) - 6)
                    e.HealthText.Color = Color3.fromRGB(255,255,255)
                    e.HealthText.Outline = Parallax.Flags.ESPHealthTextOutline ~= false
                    e.HealthText.Visible = Parallax.Flags.ESPHealthText == true

                    local headPos, headOn = worldToScreen(head and head.Position or (hrp.Position + Vector3.new(0,2.5,0)))
                    e.HeadDot.Position = headPos
                    e.HeadDot.Color = (Parallax.Flags.ESPCustomColors and Parallax.Flags.ESPHeadDotColor) or color
                    e.HeadDot.Radius = Parallax.Flags.ESPHeadDotRadius or 3
                    e.HeadDot.Visible = Parallax.Flags.ESPHeadDot == true and headOn
                    if e.Marker then
                        if Parallax.Flags.ESPMarker == true and headOn then
                            local mSize = Parallax.Flags.MarkerSize or 10
                            local mOff = Parallax.Flags.MarkerOffset or 18
                            local pulse = Parallax.Flags.MarkerPulse and (1 + 0.15 * math.sin(os.clock() * 6)) or 1
                            local mOffP = mOff * pulse
                            local mSizeP = mSize * pulse
                            e.Marker.PointA = Vector2.new(headPos.X, headPos.Y - mOffP)
                            e.Marker.PointB = Vector2.new(headPos.X - mSizeP / 2, headPos.Y - mOffP - mSizeP)
                            e.Marker.PointC = Vector2.new(headPos.X + mSizeP / 2, headPos.Y - mOffP - mSizeP)
                            e.Marker.Color = Parallax.Flags.MarkerColor or color
                            e.Marker.Thickness = Parallax.Flags.MarkerThickness or 1
                            e.Marker.Visible = true
                        else
                            e.Marker.Visible = false
                        end
                    end

                    if Parallax.Flags.ESPSkeleton then
                        local pairsList = getSkeletonPairs(char)
                        for i = 1, #e.Skeleton do
                            local pair = pairsList[i]
                            if pair then
                                local a, onA = worldToScreen(pair[1].Position)
                                local b, onB = worldToScreen(pair[2].Position)
                                e.Skeleton[i].From = a
                                e.Skeleton[i].To = b
                                e.Skeleton[i].Color = (Parallax.Flags.ESPCustomColors and Parallax.Flags.ESPSkeletonColor) or color
                                e.Skeleton[i].Thickness = Parallax.Flags.ESPSkeletonThickness or 1
                                e.Skeleton[i].Visible = onA and onB
                            else
                                e.Skeleton[i].Visible = false
                            end
                        end
                    else
                        for _, l in ipairs(e.Skeleton) do l.Visible = false end
                    end

                    if Parallax.Flags.ESPJointDots then
                        local jp = getSkeletonPairs(char)
                        local j = 0
                        local jr = Parallax.Flags.ESPJointRadius or 2
                        local jc = (Parallax.Flags.ESPCustomColors and Parallax.Flags.ESPSkeletonColor) or color
                        for i = 1, #jp do
                            for k = 1, 2 do
                                j = j + 1
                                if j <= #e.Joints then
                                    local sp, on = worldToScreen(jp[i][k].Position)
                                    e.Joints[j].Position = sp
                                    e.Joints[j].Radius = jr
                                    e.Joints[j].Color = jc
                                    e.Joints[j].Visible = on
                                end
                            end
                        end
                        for i = j + 1, #e.Joints do e.Joints[i].Visible = false end
                    else
                        for _, dot in ipairs(e.Joints) do dot.Visible = false end
                    end

                    local origin = getTracerOrigin()
                    local bottom = Vector2.new(pos.X + size.X / 2, pos.Y + size.Y)
                    local tracerVisible = Parallax.Flags.ESPTracers == true
                    e.TracerOutline.From = origin
                    e.TracerOutline.To = bottom
                    e.TracerOutline.Visible = tracerVisible
                    e.Tracer.From = origin
                    e.Tracer.To = bottom
                    e.Tracer.Color = (Parallax.Flags.ESPCustomColors and Parallax.Flags.ESPTracerColor) or color
                    e.Tracer.Thickness = Parallax.Flags.TracerThickness or 1.5
                    e.TracerOutline.Thickness = (Parallax.Flags.TracerThickness or 1.5) + 2
                    e.Tracer.Visible = tracerVisible
                    if e.TracerFx then
                        local fx = Parallax.Flags.TracerEffect or "None"
                        local t = os.clock() * (Parallax.Flags.TracerSpeed or 1)
                        local segCount = math.clamp(math.floor(Parallax.Flags.TracerSegments or 8), 1, #e.TracerFx)
                        for i = 1, #e.TracerFx do
                            local seg = e.TracerFx[i]
                            if not tracerVisible or fx == "None" or i > segCount then
                                seg.Visible = false
                            else
                                local a = (i - 1) / segCount
                                local b = i / segCount
                                local p1 = origin:Lerp(bottom, a)
                                local p2 = origin:Lerp(bottom, b)
                                local dir = (bottom - origin)
                                local len = dir.Magnitude
                                local perp = len > 0 and Vector2.new(-dir.Y, dir.X).Unit or Vector2.new(0,1)
                                local jitter = 0
                                local segColor = color
                                if fx == "Lightning" then
                                    jitter = math.sin(t * 18 + i * 2.1) * 6
                                    segColor = Color3.fromRGB(170, 210, 255):Lerp(color, 0.4)
                                elseif fx == "Cosmic" then
                                    jitter = math.sin(t * 4 + i * 0.9) * 3
                                    local h = (t * 0.15 + i * 0.08) % 1
                                    segColor = Color3.fromHSV(h, 0.8, 1)
                                elseif fx == "Galaxy" then
                                    jitter = math.cos(t * 3 + i * 1.2) * 4
                                    local h = (0.72 + math.sin(t * 0.8 + i * 0.2) * 0.08) % 1
                                    segColor = Color3.fromHSV(h, 0.7, 1)
                                elseif fx == "Matrix" then
                                    jitter = math.sin(t * 10 + i * 1.7) * 2
                                    segColor = Color3.fromRGB(60, 255, 120):Lerp(color, 0.2)
                                elseif fx == "Rainbow" then
                                    jitter = math.sin(t * 8 + i * 1.3) * 3
                                    segColor = Color3.fromHSV((t * 0.25 + i * 0.05) % 1, 0.9, 1)
                                elseif fx == "Pulse" then
                                    local pulse = 0.5 + 0.5 * math.sin(t * 9 - i * 0.4)
                                    jitter = pulse * 4
                                    segColor = color:Lerp(Color3.new(1, 1, 1), pulse * 0.6)
                                end
                                seg.From = p1 + perp * jitter
                                seg.To = p2 + perp * (jitter * 0.6)
                                seg.Color = segColor
                                seg.Thickness = math.max(1, (Parallax.Flags.TracerThickness or 1.5) - 0.2)
                                seg.Visible = true
                            end
                        end
                    end
                    if Parallax.Flags.ESPSpiritRing and hrp then
                        local feet = hrp.Position - Vector3.new(0, (hrp.Size.Y or 2) * 0.5, 0)
                        local sr = Parallax.Flags.ESPSpiritRadius or 1.6
                        local segs = #e.SpiritRing
                        local speed = os.clock() * (Parallax.Flags.ESPSpiritSpin or 0.6)
                        local prev = worldToScreen(feet + Vector3.new(math.cos(speed) * sr, 0, math.sin(speed) * sr))
                        local sc = Parallax.Flags.ESPSpiritColor or color
                        local st = Parallax.Flags.ESPSpiritThickness or 1.5
                        for i = 1, segs do
                            local ang = speed + i / segs * math.pi * 2
                            local cur = worldToScreen(feet + Vector3.new(math.cos(ang) * sr, 0, math.sin(ang) * sr))
                            local line = e.SpiritRing[i]
                            line.From = prev
                            line.To = cur
                            line.Color = sc
                            line.Thickness = st
                            line.Visible = true
                            prev = cur
                        end
                    else
                        for _, line in ipairs(e.SpiritRing) do line.Visible = false end
                    end
                    if Parallax.Flags.ESPHoverDiamond then
                        local anchor = head and head.Position or (hrp and (hrp.Position + Vector3.new(0, 2.5, 0)))
                        if anchor then
                            local sp, on = worldToScreen(anchor + Vector3.new(0, Parallax.Flags.ESPDiamondOffset or 1.4, 0))
                            local ds = Parallax.Flags.ESPDiamondSize or 7
                            local ang = os.clock() * (Parallax.Flags.ESPDiamondSpin or 2)
                            local c, s = math.cos(ang), math.sin(ang)
                            local top = sp + Vector2.new(ds * s, -ds * c)
                            local bot = sp + Vector2.new(-ds * s, ds * c)
                            local lft = sp + Vector2.new(-ds * 0.7 * c, -ds * 0.7 * s)
                            local rgt = sp + Vector2.new(ds * 0.7 * c, ds * 0.7 * s)
                            e.HoverDiamond[1].PointA = top
                            e.HoverDiamond[1].PointB = lft
                            e.HoverDiamond[1].PointC = rgt
                            e.HoverDiamond[2].PointA = bot
                            e.HoverDiamond[2].PointB = lft
                            e.HoverDiamond[2].PointC = rgt
                            for i = 1, 2 do
                                e.HoverDiamond[i].Color = Parallax.Flags.ESPDiamondColor or color
                                e.HoverDiamond[i].Thickness = Parallax.Flags.ESPDiamondThickness or 1
                                e.HoverDiamond[i].Visible = on
                            end
                        else
                            for i = 1, 2 do e.HoverDiamond[i].Visible = false end
                        end
                    else
                        for i = 1, 2 do e.HoverDiamond[i].Visible = false end
                    end
                    if e.Arrow then e.Arrow.Visible = false end
                else
                    hideESPEntry(e)
                    if Parallax.Flags.ESPArrows and e.Arrow then
                        local hrpPos, onScreen = worldToScreen(hrp.Position)
                        if not onScreen then
                            local vp = Camera.ViewportSize
                            local center = Vector2.new(vp.X / 2, vp.Y / 2)
                            local dir = (hrpPos - center)
                            if dir.Magnitude < 1 then dir = Vector2.new(0, -1) end
                            dir = dir.Unit
                            local radius = Parallax.Flags.ESPArrowRadius or 140
                            local posA = center + dir * radius
                            local sizeA = (Parallax.Flags.ESPArrowSize or 16) * (Parallax.Flags.ESPArrowPulse and (1 + 0.15 * math.sin(os.clock() * 5)) or 1)
                            local perp = Vector2.new(-dir.Y, dir.X)
                            e.Arrow.PointA = posA + dir * sizeA
                            e.Arrow.PointB = posA - dir * (sizeA * 0.5) + perp * (sizeA * 0.5)
                            e.Arrow.PointC = posA - dir * (sizeA * 0.5) - perp * (sizeA * 0.5)
                            e.Arrow.Color = color
                            e.Arrow.Thickness = Parallax.Flags.ESPArrowThickness or 1
                            e.Arrow.Visible = true
                        end
                    end
                end
                end
            end
        end
    for plr, _ in pairs(Parallax.ESP) do
        if not plr.Parent then
            removeESP(plr)
        end
    end
end
local highlights = {}
local highlightMeta = {}

local function randomHighlightName()
    local ok, guid = pcall(function() return HttpService:GenerateGUID(false) end)
    return "C" .. (ok and tostring(guid):gsub("-", "") or tostring(math.floor(os.clock() * 100000)))
end

local function clearHighlight(plr)
    local h = highlights[plr]
    if h then
        pcall(function() h:Destroy() end)
        highlights[plr] = nil
        highlightMeta[plr] = nil
    end
end

local function createHighlight(ent)
    local h = Instance.new("Highlight")
    h.DepthMode = Parallax.Flags.ChamDepth == "Occluded"
        and Enum.HighlightDepthMode.Occluded or Enum.HighlightDepthMode.AlwaysOnTop
    h.FillTransparency = Parallax.Flags.ChamFill or 0.5
    h.OutlineTransparency = Parallax.Flags.ChamOutline or 0
    if Parallax.Flags.ChamOpsec ~= false then
        h.Name = randomHighlightName()
        highlightMeta[ent] = {RotateAt = os.clock() + Parallax.RNG:NextNumber(2, 6)}
    else
        h.Name = "Highlight"
        highlightMeta[ent] = nil
    end
    h.Parent = gethuiParent()
    highlights[ent] = h
    return h
end

local function updateChams()
    local entities = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then table.insert(entities, p) end
    end
    if Parallax.Flags.ChamNPCs == true then
        refreshNPCs()
        for _, n in ipairs(npcCache.List) do
            if n and n.Parent then table.insert(entities, n) end
        end
    end
    local t = os.clock()
    local useDrawing = Parallax.Flags.ChamMode ~= "Instance"
    if useDrawing then
        for ent, _ in pairs(highlights) do
            clearHighlight(ent)
        end
        if Parallax.Flags.ChamsEnabled then
            updateDrawingChams(entities, t)
        else
            for _, ent in ipairs(entities) do
                local e = Parallax.ESP[ent]
                if e and e.ChamParts then
                    for _, d in ipairs(e.ChamParts) do
                        d.Visible = false
                    end
                end
            end
        end
        return
    end
    for _, ent in ipairs(entities) do
        local e = Parallax.ESP[ent]
        if e and e.ChamParts then
            for _, d in ipairs(e.ChamParts) do
                d.Visible = false
            end
        end
        local show = Parallax.Flags.ChamsEnabled and shouldShowChams(ent)
        local h = highlights[ent]
        if show then
            local meta = highlightMeta[ent]
            if Parallax.Flags.ChamOpsec ~= false and meta and os.clock() >= meta.RotateAt then
                clearHighlight(ent)
                h = nil
            end
            if not h or not h.Parent then
                h = createHighlight(ent)
            end
            local char = getEntityChar(ent)
            h.Adornee = char
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local visible = hrp and isVisible(hrp, char, true)
            local color, outline = getChamColors(t, ent, char, visible)
            h.FillColor = color
            h.OutlineColor = outline
            h.FillTransparency = math.clamp((not visible and Parallax.Flags.ChamHiddenFill) or Parallax.Flags.ChamFill or 0.5, 0, 1)
            h.OutlineTransparency = Parallax.Flags.ChamOutline or 0
            h.DepthMode = Parallax.Flags.ChamDepth == "Occluded"
                and Enum.HighlightDepthMode.Occluded or Enum.HighlightDepthMode.AlwaysOnTop
        else
            clearHighlight(ent)
        end
    end
    for ent, _ in pairs(highlights) do
        if not ent or not ent.Parent then
            clearHighlight(ent)
        end
    end
end

local aimState = {
    Active = false,
    Toggle = false,
    Point = nil,
    PointPart = nil,
    PointAt = 0,
    MouseAcc = Vector2.zero,
}

local function isAimActive()
    if not Parallax.Flags.AimbotEnabled then
        return false
    end
    if Parallax.IsTouch then
        return true
    end
    local mode = Parallax.Flags.AimKeyMode or "Hold"
    if mode == "Always" then
        return true
    end
    if mode == "Toggle" then
        return aimState.Toggle
    end
    return aimState.Active
end

local function smoothAim(targetPos, frameDt)
    local cam = Camera
    local targetCf = CFrame.lookAt(cam.CFrame.Position, targetPos, cam.CFrame.UpVector)
    local smooth = Parallax.Flags.Smoothness or 0.2
    local cap = Parallax.Flags.AimSpeedCap or 0
    if cap > 0 then
        local curDir = cam.CFrame.LookVector
        local wantDir = targetCf.LookVector
        local dot = math.clamp(curDir:Dot(wantDir), -1, 1)
        local ang = math.acos(dot)
        local maxRad = math.rad(cap)
        if ang > maxRad and ang > 1e-6 then
            targetCf = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + curDir:Lerp(wantDir, maxRad / ang))
        end
    end
    if Parallax.Flags.AimMode == "Mouse" and not Parallax.IsTouch and mousemoverel then
        local sp, onScreen = cam:WorldToViewportPoint(targetPos)
        if sp.Z <= 0 then
            return
        end
        local aimX, aimY = sp.X, sp.Y
        if not onScreen then
            local vp = cam.ViewportSize
            local margin = 24
            aimX = math.clamp(aimX, margin, vp.X - margin)
            aimY = math.clamp(aimY, margin, vp.Y - margin)
        end
        local m = getMousePos()
        local errX = aimX - m.X
        local errY = aimY - m.Y
        local err = math.sqrt(errX * errX + errY * errY)
        if err < 1 then
            aimState.MouseAcc = Vector2.zero
            return
        end
        local raw = (1 - smooth) * math.clamp(Parallax.Flags.AimSpeedMultiplier or 1, 0.01, 5)
        local factor = math.clamp(raw, 0.02, 0.25)
        if Parallax.Flags.SnapStrength and Parallax.Flags.SnapStrength > 0 then
            factor = math.max(factor, math.clamp(Parallax.Flags.SnapStrength, 0.02, 0.4))
        end
        local stepK = math.min(factor * math.clamp((frameDt or (1 / 60)) * 60, 0.5, 1.5), 0.35)
        local acc = (aimState.MouseAcc or Vector2.zero) + Vector2.new(errX * stepK, errY * stepK)
        local stepX = math.clamp(math.floor(acc.X + 0.5), -35, 35)
        local stepY = math.clamp(math.floor(acc.Y + 0.5), -35, 35)
        aimState.MouseAcc = Vector2.new(acc.X - stepX, acc.Y - stepY)
        if stepX ~= 0 or stepY ~= 0 then
            pcall(function()
                mousemoverel(stepX, stepY)
            end)
        end
        return
    end
    local s = math.clamp((1 - smooth) * math.clamp(Parallax.Flags.AimSpeedMultiplier or 1, 0.01, 5), 0.01, 1)
    if Parallax.Flags.SnapStrength and Parallax.Flags.SnapStrength > 0 then
        s = math.max(s, math.clamp(Parallax.Flags.SnapStrength, 0.01, 1))
    end
    if Parallax.Flags.SmoothingStyle == "Linear" then
        cam.CFrame = cam.CFrame:Lerp(targetCf, s)
    elseif Parallax.Flags.SmoothingStyle == "Ease" then
        cam.CFrame = cam.CFrame:Lerp(targetCf, s * s)
    else
        cam.CFrame = cam.CFrame:Lerp(targetCf, s)
    end
end

local function syncFirstPersonBody()
    if not Parallax.Flags.FPBodySync then return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local head = char:FindFirstChild("Head")
    local camPos = Camera.CFrame.Position
    local ref = head and head.Position or hrp.Position
    local near = (camPos - ref).Magnitude < 2.5
    local locked = false
    pcall(function()
        locked = LocalPlayer.CameraMode == Enum.CameraMode.LockFirstPerson
    end)
    if not near and not locked then return end
    local look = Camera.CFrame.LookVector
    local flat = Vector3.new(look.X, 0, look.Z)
    if flat.Magnitude < 0.01 then return end
    flat = flat.Unit
    local hrpLook = hrp.CFrame.LookVector
    local hrpFlat = Vector3.new(hrpLook.X, 0, hrpLook.Z)
    if hrpFlat.Magnitude > 0.01 and hrpFlat.Unit:Dot(flat) > 0.9994 then return end
    pcall(function()
        hrp.CFrame = CFrame.new(hrp.Position, hrp.Position + flat)
    end)
end

local function applyAim(frameDt)
    if not isAimActive() then
        aimState.Point = nil
        aimState.PointPart = nil
        aimState.PointAt = 0
        aimState.MouseAcc = Vector2.zero
        Parallax.Target = nil
        Parallax.TargetPart = nil
        Parallax.TargetAcquiredAt = 0
        if Parallax.Flags.AttachOnAim and Parallax.Flags.AttachActive then
            Parallax.Flags.AttachActive = false
            detachPhysicsRef()
        end
        return
    end
    local plr, part = getTarget(false)
    Parallax.Target = plr
    Parallax.TargetPart = part
    if not plr or not part then
        if Parallax.Flags.AttachOnAim and Parallax.Flags.AttachActive then
            Parallax.Flags.AttachActive = false
            detachPhysicsRef()
        end
        return
    end
    if Parallax.Flags.AttachOnAim then
        Parallax.Flags.AttachActive = true
        attachPhysicsRef(part)
    end
    local predPos = predictPosition(part)
    if not predPos then
        return
    end
    local stab = Parallax.Flags.AimStabilizer or 0
    if stab > 0 then
        local nowT = os.clock()
        local dt = nowT - (aimState.PointAt or 0)
        if not aimState.Point or aimState.PointPart ~= part or dt < 0 or dt > 0.25 then
            aimState.Point = predPos
            aimState.PointPart = part
        else
            local rate = 20 - 17 * math.clamp(stab, 0, 1)
            aimState.Point = aimState.Point:Lerp(predPos, 1 - math.exp(-rate * math.min(dt, 0.1)))
        end
        aimState.PointAt = nowT
        predPos = aimState.Point
    end
    local sp, on = worldToScreen(predPos)
    if on and (Parallax.Flags.AimDeadzone or 0) > 0 then
        local d = (sp - getMousePos()).Magnitude
        if d <= (Parallax.Flags.AimDeadzone or 0) then
            return
        end
    end
    if Parallax.Flags.AimOffsetX or Parallax.Flags.AimOffsetY or Parallax.Flags.AimOffsetZ then
        predPos = predPos + Vector3.new(Parallax.Flags.AimOffsetX or 0, Parallax.Flags.AimOffsetY or 0, Parallax.Flags.AimOffsetZ or 0)
    end
    if Parallax.Flags.Humanize then
        local amt = math.clamp(Parallax.Flags.HumanizeAmount or 0.05, 0, Parallax.Flags.HumanizeMax or 2)
        predPos = predPos + Vector3.new(Parallax.RNG:NextNumber(-amt, amt), Parallax.RNG:NextNumber(-amt, amt), Parallax.RNG:NextNumber(-amt, amt))
    end
    predPos = expandHitbox(predPos, part)
    smoothAim(predPos, frameDt)
    syncFirstPersonBody()
end
local silentState = {
    Hooked = false,
    Namecall = nil,
    Index = nil,
    Busy = false,
}

local function getSilentAimPoint()
    if not isSilentActive() then
        return nil
    end
    if Parallax.Flags.SilentCache and silentState.CachePos
        and os.clock() - (silentState.CacheAt or 0) <= (Parallax.Flags.SilentCacheTime or 0.5) then
        return silentState.CachePos, silentState.CachePart
    end
    if Parallax.Flags.SilentHitChance and Parallax.Flags.SilentHitChance < 100 then
        if Parallax.RNG:NextNumber(0, 100) > Parallax.Flags.SilentHitChance then
            return nil
        end
    end
    local plr, part = getTarget(true)
    Parallax.SilentTarget = plr
    Parallax.SilentTargetPart = part
    if not plr or not part then
        return nil
    end
    if Parallax.Flags.SilentAimPartMode ~= "RandomPart" then
        local hs = Parallax.Flags.SilentHeadshotChance or 50
        if Parallax.RNG:NextNumber(0, 100) <= hs then
            local head = plr.Character and plr.Character:FindFirstChild("Head")
            if head then part = head end
        else
            local wanted = Parallax.Flags.SilentBodyPart or "UpperTorso"
            local body = plr.Character and (plr.Character:FindFirstChild(wanted)
                or plr.Character:FindFirstChild("UpperTorso")
                or plr.Character:FindFirstChild("HumanoidRootPart"))
            if body then part = body end
        end
        Parallax.SilentTargetPart = part
    end
    local pos = predictPosition(part, true)
    if Parallax.Flags.SilentAimPartMode == "ClosestPoint" then
        local m = getMousePos()
        local ray = Camera:ViewportPointToRay(m.X, m.Y)
        local toPart = part.Position - ray.Origin
        local proj = ray.Origin + ray.Direction * toPart:Dot(ray.Direction)
        local rel = proj - part.Position
        if rel.Magnitude > (part.Size.Magnitude * 0.5) then
            rel = rel.Unit * (part.Size.Magnitude * 0.5)
        end
        pos = part.Position + rel
    elseif Parallax.Flags.SilentAimPartMode == "RandomPart" then
        local char = plr.Character
        local parts = {}
        for _, n in ipairs({"Head","UpperTorso","HumanoidRootPart","LowerTorso","LeftUpperArm","RightUpperArm"}) do
            local p = getPart(char, n)
            if p then table.insert(parts, p) end
        end
        if #parts > 0 then
            pos = predictPosition(parts[Parallax.RNG:NextInteger(1, #parts)], true)
        end
    end
    pos = expandHitbox(pos, part)
    local spread = math.clamp(Parallax.Flags.SilentSpread or 0, 0, 20)
    if spread > 0 then
        pos = pos + Vector3.new(
            Parallax.RNG:NextNumber(-spread, spread),
            Parallax.RNG:NextNumber(-spread, spread),
            Parallax.RNG:NextNumber(-spread, spread))
    end
    if Parallax.Flags.SilentCache then
        silentState.CachePos = pos
        silentState.CachePart = part
        silentState.CacheAt = os.clock()
    end
    return pos, part
end

local function directionTo(targetPos, origin)
    local dir = (targetPos - origin)
    if dir.Magnitude < 1e-6 then
        return dir
    end
    return dir.Unit
end

local function setupSilentAim()
    if silentState.Hooked then
        return
    end
    local okHook = pcall(function() return hookmetamethod and getnamecallmethod end)
    if not okHook or not hookmetamethod or not getnamecallmethod then
        return
    end
    local oldNc
    local function forward(self, method, args, argCount)
        if setnamecallmethod then
            setnamecallmethod(method)
            return oldNc(self, table.unpack(args, 1, argCount))
        end
        return self[method](self, table.unpack(args, 1, argCount))
    end
    oldNc = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        local args = {...}
        local argCount = select("#", ...)
        local isOurCall = false
        pcall(function()
            if checkcaller then isOurCall = checkcaller() end
        end)
        if Parallax.Flags.SilentEnabled and isSilentActive() and not isOurCall and not silentState.Busy then
            local wantRay = method == "Raycast" and Parallax.Flags.SilentMethodRaycast ~= false
            local wantFPR = (method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRayWithWhitelist" or method == "FindPartOnRay") and Parallax.Flags.SilentMethodFindPartOnRay ~= false
            local wantScreenRay = (method == "ScreenPointToRay" or method == "ViewportPointToRay") and Parallax.Flags.SilentMethodScreenRay ~= false
            if wantRay or wantFPR or wantScreenRay then
            silentState.Busy = true
            local okAim, aimPos = pcall(getSilentAimPoint)
            silentState.Busy = false
            if setnamecallmethod then
                setnamecallmethod(method)
            else
                if not (okAim and aimPos) then
                    return self[method](self, table.unpack(args, 1, argCount))
                end
            end
            if okAim and aimPos then
                if wantRay then
                    local origin = args[1]
                    local direction = args[2]
                    if typeof(origin) == "Vector3" and typeof(direction) == "Vector3" then
                        local fromCam = (origin - Camera.CFrame.Position).Magnitude < 5
                        local fromChar = false
                        local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                        if hrp then
                            fromChar = (origin - hrp.Position).Magnitude < 8
                        end
                        if fromCam or fromChar or Parallax.Flags.SilentRaycastAll then
                            local want = directionTo(aimPos, origin)
                            if want.Magnitude > 1e-6 then
                                args[2] = want * direction.Magnitude
                            end
                            return forward(self, method, args, argCount)
                        end
                    end
                elseif wantFPR then
                    local ray = args[1]
                    if typeof(ray) == "Ray" then
                        local origin = ray.Origin
                        local dir = ray.Direction
                        local fromCam = (origin - Camera.CFrame.Position).Magnitude < 5
                        local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                        local fromChar = hrp and (origin - hrp.Position).Magnitude < 8
                        if fromCam or fromChar or Parallax.Flags.SilentRaycastAll then
                            local want = directionTo(aimPos, origin)
                            if want.Magnitude > 1e-6 then
                                args[1] = Ray.new(origin, want * dir.Magnitude)
                            end
                            return forward(self, method, args, argCount)
                        end
                    end
                elseif wantScreenRay then
                    local px, py = args[1], args[2]
                    if typeof(px) == "Vector2" then
                        px, py = px.X, px.Y
                    end
                    if typeof(px) == "number" and typeof(py) == "number" then
                        local insetX, insetY = 0, 0
                        pcall(function()
                            local inset = UserInputService:GetGuiInset()
                            insetX, insetY = inset.X, inset.Y
                        end)
                        local mp = getMousePos()
                        local nearMouse = (math.abs(px - mp.X) <= 24 and math.abs(py - mp.Y) <= 24)
                            or (math.abs(px - (mp.X - insetX)) <= 24 and math.abs(py - (mp.Y - insetY)) <= 24)
                        if nearMouse or (Parallax.IsTouch and Parallax.TapPoint and (Vector2.new(px, py) - Parallax.TapPoint).Magnitude <= 40) then
                            local sp, on = Camera:WorldToViewportPoint(aimPos)
                            if on then
                                args[1] = sp.X + (method == "ScreenPointToRay" and insetX or 0)
                                args[2] = sp.Y + (method == "ScreenPointToRay" and insetY or 0)
                                return forward(self, method, args, argCount)
                            end
                        end
                    end
                end
            end
            end
        end
        return forward(self, method, args, argCount)
    end)
    local oldIdx
    local okIdx = pcall(function()
        oldIdx = hookmetamethod(game, "__index", function(self, key)
            if Parallax.Flags.SilentEnabled and isSilentActive() and not silentState.Busy then
                local k = key
                if self == Mouse or (typeof(self) == "Instance" and self:IsA("Mouse")) then
                    local wantMouseRay = k == "Origin" or k == "Direction"
                    if (k == "Hit" and Parallax.Flags.SilentMethodMouseHit ~= false) or (k == "Target" and Parallax.Flags.SilentMethodMouseTarget ~= false) or (wantMouseRay and Parallax.Flags.SilentMethodMouseRay == true) then
                        silentState.Busy = true
                        local okAim, aimPos, aimPart = pcall(getSilentAimPoint)
                        silentState.Busy = false
                        if okAim and aimPos then
                            if k == "Hit" then
                                return CFrame.new(aimPos)
                            elseif k == "Target" and aimPart then
                                return aimPart
                            elseif k == "Origin" then
                                return Camera.CFrame.Position
                            elseif k == "Direction" then
                                return directionTo(aimPos, Camera.CFrame.Position)
                            end
                        end
                    end
                end
            end
            return oldIdx(self, key)
        end)
    end)
    silentState.Hooked = true
    silentState.Namecall = oldNc
    silentState.Index = oldIdx
end

local function restoreSilentHooks()
    if not silentState.Hooked then return end
    pcall(function()
        if hookmetamethod and silentState.Namecall then
            hookmetamethod(game, "__namecall", silentState.Namecall)
        end
    end)
    pcall(function()
        if hookmetamethod and silentState.Index then
            hookmetamethod(game, "__index", silentState.Index)
        end
    end)
    silentState.Hooked = false
    silentState.Namecall = nil
    silentState.Index = nil
end

local Library
do
    local ok, lib = pcall(function()
        return loadstring([=[

-- // Lib \\ --
--[[
    local UI = loadstring(game:HttpGet("https://abyss.best/assets/files/gayasf.ui2?key=5y1lxXSfWKhlQkSqhUuFyB8kPp8hsCau"))()
]]
-- // Library Init \\ --
local Start = tick()
local LoadTime = tick()
local Secure = setmetatable({}, {
    __index = function(Idx, Val)
        return game:GetService(Val)
    end
})
--
local UserInput = Secure.UserInputService
local RunService = Secure.RunService
local CoreGui = Secure.CoreGui
local Players = Secure.Players
local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
local HttpService = Secure.HttpService
local Mouse = LocalPlayer:GetMouse()
local InputGUI = Instance.new("ScreenGui", CoreGui)

local IsTouch = UserInput.TouchEnabled and not UserInput.MouseEnabled
local Scale = 1
local Drawing = Drawing
local TouchConns = {}
local Bridge = {}
if IsTouch then
    local RealInput, RealDrawing, RealCamera = UserInput, Drawing, Camera
    local TextService = game:GetService("TextService")
    local screen = Instance.new("ScreenGui")
    screen.Name = "ParallaxMenu"
    screen.ResetOnSpawn = false
    screen.DisplayOrder = 999998
    screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screen.Parent = (gethui and gethui()) or CoreGui
    local root = Instance.new("Frame")
    root.BackgroundTransparency = 1
    root.Size = UDim2.fromScale(1, 1)
    root.Parent = screen
    Bridge.root = root
    table.insert(TouchConns, {Disconnect = function() screen:Destroy() end})

    local area = root.AbsoluteSize
    if area.X < 100 or area.Y < 100 then
        area = RealCamera.ViewportSize - Vector2.new(0, 58)
    end
    Scale = math.clamp(math.min((area.Y - 8) / 420, (area.X - 8) / 480), 0.75, 1)
    Bridge.area_size = area / Scale

    local imageFiles = {}
    local imageCount = 0
    local function imageAsset(data)
        if type(data) ~= "string" or data == "" then return "" end
        if string.sub(data, 1, 3) == "rbx" then return data end
        if imageFiles[data] then return imageFiles[data] end
        local ok, asset = pcall(function()
            imageCount += 1
            local path = "parallax_menu_image" .. imageCount .. ".png"
            writefile(path, data)
            return getcustomasset(path)
        end)
        imageFiles[data] = ok and asset or ""
        return imageFiles[data]
    end

    Drawing = {Fonts = RealDrawing.Fonts, new = function(class)
        local props = {
            Visible = false, Transparency = 1, ZIndex = 1, Color = Color3.new(1, 1, 1),
            Position = Vector2.zero, Size = class == "Text" and 13 or Vector2.zero,
            Filled = false, Thickness = 1, Text = "", Center = false, Outline = false,
            PointA = Vector2.zero, PointB = Vector2.zero, PointC = Vector2.zero,
        }
        local kind = class == "Text" and "TextLabel" or class == "Image" and "ImageLabel" or "Frame"
        local gui = Instance.new(kind)
        gui.BorderSizePixel = 0
        gui.BackgroundTransparency = 1
        gui.Visible = false
        local stroke
        if class == "Square" then
            stroke = Instance.new("UIStroke")
            stroke.LineJoinMode = Enum.LineJoinMode.Miter
            stroke.Enabled = false
            stroke.Parent = gui
        elseif class == "Text" then
            gui.Font = Enum.Font.Code
            gui.TextXAlignment = Enum.TextXAlignment.Left
            gui.TextYAlignment = Enum.TextYAlignment.Top
        end
        gui.Parent = root

        local function textBounds()
            return TextService:GetTextSize(tostring(props.Text), math.max(1, math.floor(props.Size * Scale + 0.5)), Enum.Font.Code, Vector2.new(10000, 10000))
        end
        local function render()
            local alpha = 1 - math.clamp(props.Transparency, 0, 1)
            gui.Visible = props.Visible == true
            gui.ZIndex = props.ZIndex
            local position, size = props.Position * Scale, props.Size
            if class == "Text" then
                local bounds = textBounds()
                if props.Center then position -= Vector2.new(bounds.X / 2, 0) end
                gui.Text = tostring(props.Text)
                gui.TextSize = math.max(1, math.floor(size * Scale + 0.5))
                gui.TextColor3 = props.Color
                gui.TextTransparency = alpha
                gui.TextStrokeTransparency = props.Outline and alpha or 1
                gui.Size = UDim2.fromOffset(bounds.X + 2, bounds.Y)
            elseif class == "Triangle" then
                local a, b, c = props.PointA * Scale, props.PointB * Scale, props.PointC * Scale
                position = Vector2.new(math.min(a.X, b.X, c.X), math.min(a.Y, b.Y, c.Y))
                local far = Vector2.new(math.max(a.X, b.X, c.X), math.max(a.Y, b.Y, c.Y))
                gui.Size = UDim2.fromOffset(far.X - position.X, far.Y - position.Y)
                gui.BackgroundColor3 = props.Color
                gui.BackgroundTransparency = math.max(alpha, 0.4)
            else
                size = size * Scale
                gui.Size = UDim2.fromOffset(size.X, size.Y)
                if class == "Image" then
                    gui.Image = imageAsset(props.Data)
                    gui.ImageTransparency = alpha
                elseif class == "Square" then
                    gui.BackgroundColor3 = props.Color
                    gui.BackgroundTransparency = props.Filled and alpha or 1
                    stroke.Enabled = not props.Filled
                    stroke.Color = props.Color
                    stroke.Thickness = math.max(1, props.Thickness)
                    stroke.Transparency = alpha
                end
            end
            gui.Position = UDim2.fromOffset(position.X, position.Y)
        end

        return setmetatable({}, {
            __index = function(_, key)
                if key == "Remove" or key == "Destroy" then
                    return function() gui:Destroy() end
                end
                if key == "TextBounds" then return textBounds() / Scale end
                return props[key]
            end,
            __newindex = function(_, key, value)
                props[key] = value
                render()
            end,
        })
    end}
    Camera = setmetatable({}, {__index = function(_, key)
        if key == "ViewportSize" then
            local size = root.AbsoluteSize
            if size.X < 100 or size.Y < 100 then size = area end
            return size / Scale
        end
        return RealCamera[key]
    end})

    local point = Vector2.zero
    local active = nil
    local lists = {InputBegan = {}, InputChanged = {}, InputEnded = {}}
    local function emit(name, data)
        for _, fn in ipairs(table.clone(lists[name])) do
            task.spawn(fn, data, false)
        end
    end
    local function signal(name)
        return {Connect = function(_, fn)
            table.insert(lists[name], fn)
            return {Disconnect = function()
                local i = table.find(lists[name], fn)
                if i then table.remove(lists[name], i) end
            end}
        end}
    end
    local function toVirtual(p)
        local origin = root.AbsolutePosition
        return Vector2.new(p.X - origin.X, p.Y - origin.Y) / Scale
    end
    local function fake(kind)
        return {UserInputType = kind, KeyCode = Enum.KeyCode.Unknown, Position = Vector3.new(point.X, point.Y, 0)}
    end
    local function press(g)
        g.mode = "press"
        point = g.start
        emit("InputBegan", fake(Enum.UserInputType.MouseButton1))
    end

    table.insert(TouchConns, RealInput.InputBegan:Connect(function(input, gp)
        if input.UserInputType ~= Enum.UserInputType.Touch then
            for _, fn in ipairs(table.clone(lists.InputBegan)) do task.spawn(fn, input, gp) end
            return
        end
        if not Bridge.visible() then return end
        local mb = Bridge.menuButton
        if mb then
            local at, size, q = mb.AbsolutePosition, mb.AbsoluteSize, input.Position
            if q.X >= at.X and q.X <= at.X + size.X and q.Y >= at.Y and q.Y <= at.Y + size.Y then return end
        end
        local p = toVirtual(input.Position)
        local inside = Bridge.inside(p)
        if not inside and (gp or active) then return end
        if active and (active.inside or not inside) then return end
        local g = {input = input, start = p, last = p, inside = inside}
        active = g
        point = p
        task.delay(0.2, function()
            if active == g and g.mode == nil then press(g) end
        end)
    end))
    table.insert(TouchConns, RealInput.InputChanged:Connect(function(input, gp)
        if input.UserInputType ~= Enum.UserInputType.Touch then
            for _, fn in ipairs(table.clone(lists.InputChanged)) do task.spawn(fn, input, gp) end
            return
        end
        local g = active
        if not g or g.input ~= input then return end
        local p = toVirtual(input.Position)
        if g.mode == nil then
            local d = p - g.start
            if d.Magnitude < 8 then return end
            local area = Bridge.area(g.start)
            if area == "content" and math.abs(d.Y) > math.abs(d.X) * 1.2 then
                g.mode = "scroll"
            elseif area == "tabs" and math.abs(d.X) > math.abs(d.Y) then
                g.mode = "tabs"
            else
                press(g)
            end
        end
        if g.mode == "scroll" then
            Bridge.scroll(p.Y - g.last.Y)
        elseif g.mode == "tabs" then
            Bridge.tabs(p.X - g.last.X)
        else
            point = p
            emit("InputChanged", fake(Enum.UserInputType.MouseMovement))
        end
        g.last = p
    end))
    table.insert(TouchConns, RealInput.InputEnded:Connect(function(input, gp)
        if input.UserInputType ~= Enum.UserInputType.Touch then
            for _, fn in ipairs(table.clone(lists.InputEnded)) do task.spawn(fn, input, gp) end
            return
        end
        local g = active
        if not g or g.input ~= input then return end
        active = nil
        if g.mode == nil then press(g) end
        if g.mode == "press" then
            emit("InputEnded", fake(Enum.UserInputType.MouseButton1))
        end
    end))

    local began, changed, ended = signal("InputBegan"), signal("InputChanged"), signal("InputEnded")
    UserInput = setmetatable({}, {
        __index = function(_, key)
            if key == "InputBegan" then return began end
            if key == "InputChanged" then return changed end
            if key == "InputEnded" then return ended end
            if key == "GetMouseLocation" then return function() return point end end
            local value = RealInput[key]
            if type(value) == "function" then
                return function(_, ...) return value(RealInput, ...) end
            end
            return value
        end,
        __newindex = function(_, key, value) RealInput[key] = value end,
    })
    Mouse = setmetatable({}, {__index = function(_, key)
        if key == "X" then return point.X end
        if key == "Y" then return point.Y end
        return nil
    end})
end
-- local Stats = Secure.Stats.Network.ServerStatsItem["Data Ping"] 
--
-- Aimware = {6, [[{"Outline":"000005","Accent":"c82828","LightText":"e8e8e8","DarkText":"afafaf","LightContrast":"2b2b2b","CursorOutline":"191919","DarkContrast":"191919","TextBorder":"0a0a0a","Inline":"373737"}]]},
--
local Library = {
    Theme = {
        Accent = {
            Color3.fromHex("#6b328f"),
            Color3.fromRGB(176, 106, 212),
            Color3.fromRGB(114, 0, 198),
            Color3.fromRGB(139, 130, 185),
            Color3.fromHex("#a83299")
        },
        Notification = {
            Error = Color3.fromHex("#c82828"),
            Warning = Color3.fromHex("#fc9803")
        },
        Hitbox = Color3.fromRGB(69, 69, 69),
        Outside = Color3.fromHex("#241b2e"),
        Friend = Color3.fromRGB(0, 200, 0),
        Outline = Color3.fromHex("#050308"),
        Inline = Color3.fromHex("#1a1422"),
        LightContrast = Color3.fromHex("#120d18"),
        LighterContrast = Color3.fromHex("#07040b"),
        DarkContrast = Color3.fromHex("#0b0810"),
        Text = Color3.fromHex("#ece6f5"),
        TextInactive = Color3.fromHex("#8c7ca5"),
        Font = Drawing.Fonts.Plex,
        TextSize = 13,
        UseOutline = false
    },
    Icons = {},
    Flags = {},
    Items = {},
    Drawings = {},
    Ignores = {},
    Keybind = {},
    Watermark = {},
    Connections = {},
    _textboxes = {},
    TooltipTexts = {},
    KeybindWidgets = {},
    Keys = {
        KeyBoard = {["Q"] = "Q", ["W"] = "W", ["E"] = "E", ["R"] = "R", ["T"] = "T", ["Y"] = "Y", ["U"] = "U", ["I"] = "I", ["O"] = "O", ["P"] = "P", ["A"] = "A", ["S"] = "S", ["D"] = "D", ["F"] = "F", ["G"] = "G", ["H"] = "H", ["J"] = "J", ["K"] = "K", ["L"] = "L", ["Z"] = "Z", ["X"] = "X", ["C"] = "C", ["V"] = "V", ["B"] = "B", ["N"] = "N", ["M"] = "M", ["One"] = {"1", "!"}, ["Two"] = {"2", "\""}, ["Three"] = {"3", "£"}, ["Four"] = {"4", "$"}, ["Five"] = {"5", "%"}, ["Six"] = {"6", "^"}, ["Seven"] = {"7", "&"}, ["Eight"] = {"8", "*"}, ["Nine"] = {"9", "("}, ["Zero"] = {"0", ")"}, ["Space"] = " ", ["Slash"] = {"/", "?"}, ["BackSlash"] = {"\\", "|"}, ["Minus"] = {"-", "_"}, ["Equals"] = {"=", "+"}, ["RightBracket"] = {"]", "}"}, ["LeftBracket"] = {"[", "{"}, ["Semicolon"] = {";", ":"}, ["Quote"] = {"'", "@"}, ["Comma"] = {",", "<"}, ["Period"] = {".", ">"}},
        Letters = {"Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "A", "S", "D", "F", "G", "H", "J", "K", "L", "Z", "X", "C", "V", "B", "N", "M"},
        KeyCodes = {"Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "A", "S", "D", "F", "G", "H", "J", "K", "L", "Z", "X", "C", "V", "B", "N", "M", "One", "Two", "Three", "Four", "Five", "Six", "Seveen", "Eight", "Nine", "Zero", "Insert", "Tab", "Home", "End", "LeftAlt", "LeftControl", "LeftShift", "RightAlt", "RightControl", "RightShift", "CapsLock"},
        Inputs = {"MouseButton1", "MouseButton2", "MouseButton3"},
        Shortened = {["MouseButton1"] = "M1", ["MouseButton2"] = "M2", ["MouseButton3"] = "M3", ["Insert"] = "INS", ["LeftAlt"] = "LA", ["LeftControl"] = "LC", ["LeftShift"] = "LS", ["RightAlt"] = "RA", ["RightControl"] = "RC", ["RightShift"] = "RS", ["CapsLock"] = "CL"}
    },
    Input = {
        Caplock = false,
        LeftShift = false
    },
    Images = {},
    WindowVisible = true,
    CursorHidden = false,
    Communication = Instance.new("BindableEvent")
}
Library.IsTouch = IsTouch
Library.Scale = Scale
Library.Bridge = Bridge
for _, c in ipairs(TouchConns) do table.insert(Library.Connections, c) end
--
local Utility = {}
--
pcall(function()
    local old = getgenv and getgenv().Library
    if old and old ~= Library and type(old.SelfDestruct) == "function" then
        old.SelfDestruct()
    end
end)
getgenv().Library = Library
getgenv().Utility = Utility
-----------------------------------------------------------------
do
    Utility.AddInstance = function(NewInstance, Properties)
        local NewInstance = Instance.new(NewInstance)
        --
        for Index, Value in pairs(Properties) do
            NewInstance[Index] = Value
        end
        --
        return NewInstance
    end
    --
    Utility.CLCheck = function()
        repeat task.wait() until iswindowactive()
        do
            local InputHandle = Utility.AddInstance("TextBox", {
                Position = UDim2.new(0, 0, 0, 0)
            })
            --
            InputHandle:CaptureFocus() task.wait() keypress(0x4E) task.wait() keyrelease(0x4E) InputHandle:ReleaseFocus()
            Library.Input.Caplock = InputHandle.Text == "N" and true or false
            InputHandle:Destroy()
        end
    end
    --
    Utility.Loop = function(Delay, Call)
        local Callback = typeof(Call) == "function" and Call or function() end
        --
        task.spawn(function()
            while task.wait(Delay) do
                local Success, Error = pcall(function()
                    Callback()
                end)
                --
                if Error then 
                    return 
                end
            end
        end)
    end
    --
    Utility.RemoveDrawing = function(Instance, Location)
        local SpecificDrawing = 0
        --
        Location = Location or Library.Drawings
        --
        for Index, Value in pairs(Location) do 
            if Value[1] == Instance then
                if Value[1] then
                    Value[1]:Remove()
                end
                if Value[2] then
                    Value[2] = nil
                end
                SpecificDrawing = Index
            end
        end
        --
        table.remove(Location, table.find(Location, Location[SpecificDrawing]))
    end
    --
    Utility.AddConnection = function(Type, Callback)
        local Connection = Type:Connect(Callback)
        --
        Library.Connections[#Library.Connections + 1] = Connection
        --
        return Connection
    end
    --
    Utility.SetTooltip = function(Flag, Title, Text)
        if Flag and Title and Text then
            Library.TooltipTexts[Flag] = {Title = Title, Text = Text}
            Library._tipPending = Library._tipPending or {}
            Library._tipPending[#Library._tipPending + 1] = {Flag = Flag, Title = Title}
        end
    end
    Library.SetTooltip = Utility.SetTooltip
    Utility.TagKeybind = function(Inline, Gradient, Title, Obj, Flag)
        if not Inline or not Gradient or not Title or not Obj then return end
        Library.KeybindWidgets[#Library.KeybindWidgets + 1] = {
            Inline = Inline, Gradient = Gradient, Title = Title, Obj = Obj, Flag = Flag,
            Conflict = false, BaseTip = Library.TooltipTexts[Flag],
        }
    end
    Utility.Round = function(Num, Float)
        local Bracket = 1 / Float;
        return math.floor(Num * Bracket) / Bracket;
    end
    --
    Utility.AddDrawing = function(Instance, Properties, Location)
        local InstanceType = Instance
        local Instance = Drawing.new(Instance)
        --
        for Index, Value in pairs(Properties) do
            Instance[Index] = Value
            if InstanceType == "Text" then
                if Index == "Font" then
                    Instance.Font = Library.Theme.Font
                end
                if Index == "Size" then
                    Instance.Size = Library.Theme.TextSize
                end
            end
        end
        --
        if Properties.ZIndex ~= nil then
            Instance.ZIndex = Properties.ZIndex + 20
        else
            Instance.ZIndex = 20
        end
        --
        Location = Location or Library.Drawings
        if InstanceType == "Image" then
            Location[#Location + 1] = {Instance, true}
        else
            Location[#Location + 1] = {Instance}
        end
        --
        if InstanceType == "Text" then
            Library._tipPending = Library._tipPending or {}
            for i = #Library._tipPending, 1, -1 do
                local q = Library._tipPending[i]
                if q.Title == Instance.Text then
                    local rec = Library.TooltipTexts[q.Flag]
                    if rec then rec.Drawing = Instance end
                    table.remove(Library._tipPending, i)
                end
            end
        end
        --
        return Instance
    end
    --
    Utility.OnMouse = function(Instance)
        local Mouse = UserInput:GetMouseLocation()
        if Instance.Visible and (Mouse.X > Instance.Position.X) and (Mouse.X < Instance.Position.X + Instance.Size.X) and (Mouse.Y > Instance.Position.Y) and (Mouse.Y < Instance.Position.Y + Instance.Size.Y) then
            if Library.WindowVisible then
                return true
            end
        end
    end
    --
    Utility.Rounding = function(Num, DecimalPlaces)
        return tonumber(string.format("%." .. (DecimalPlaces or 0) .. "f", Num))
    end
    --
    Utility.AddDrag = function(Sensor, List)
        local DragUtility = {
            MouseStart = Vector2.new(), MouseEnd = Vector2.new(), Dragging = false
        }
        --
        Utility.AddConnection(UserInput.InputBegan, function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                if Utility.OnMouse(Sensor) then
                    DragUtility.Dragging = true
                    DragUtility.MouseEnd = UserInput:GetMouseLocation()
                end
            end
        end)
        --
        Utility.AddConnection(UserInput.InputEnded, function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                DragUtility.Dragging = false
            end
        end)
        --
        Utility.AddConnection(RunService.RenderStepped, function()
            DragUtility.MouseStart = UserInput:GetMouseLocation()
            --
            for Index, Value in pairs(List) do
                if Index ~= nil and Value ~= nil then
                    if DragUtility.Dragging then
                        Value[1].Position = Vector2.new(
                            Value[1].Position.X + (DragUtility.MouseStart.X - DragUtility.MouseEnd.X), 
                            Value[1].Position.Y + (DragUtility.MouseStart.Y - DragUtility.MouseEnd.Y)
                        )
                    end
                end
            end
            --
            DragUtility.MouseEnd = UserInput:GetMouseLocation()
        end)
    end
    --
    Utility.AddCursor = function(Instance)
        local CursorOutline = Utility.AddDrawing("Triangle", {
            Color = Library.Theme.Accent[1],
            Thickness = 1,
            Filled = false,
            ZIndex = 5
        }, Library.Ignores)
        --
        local Cursor = Utility.AddDrawing("Triangle", {
            Color = Library.Theme.Accent[1],
            Thickness = 3,
            Filled = true,
            Transparency = 1,
            ZIndex = 5
        }, Library.Ignores)
        --
        Utility.AddConnection(Library.Communication.Event, function(Type, Color)
            if Type == "Accent" then
                Cursor.Color = Color
                CursorOutline.Color = Color
            end
        end)
        --
        Utility.AddConnection(RunService.RenderStepped, function()
            local Mouse = UserInput:GetMouseLocation()
            --
            if Library.WindowVisible and not Library.CursorHidden and not Library.IsTouch then
                CursorOutline.Visible = true
                CursorOutline.PointA = Vector2.new(Mouse.X, Mouse.Y)
                CursorOutline.PointB = Vector2.new(Mouse.X + 15, Mouse.Y + 5)
                CursorOutline.PointC = Vector2.new(Mouse.X + 5, Mouse.Y + 15)

                Cursor.Visible = true
                Cursor.PointA = Vector2.new(Mouse.X, Mouse.Y)
                Cursor.PointB = Vector2.new(Mouse.X + 15, Mouse.Y + 5)
                Cursor.PointC = Vector2.new(Mouse.X + 5, Mouse.Y + 15)
            else
                CursorOutline.Visible = false
                Cursor.Visible = false
            end
        end)
    end
    --
    Utility.MiddlePos = function(Instance)
        return Vector2.new(
            (Camera.ViewportSize.X / 2) - (Instance.Size.X / 2), 
            (Camera.ViewportSize.Y / 2) - (Instance.Size.Y / 2)
        )
    end
    --
    Utility.SaveConfig = function(Config)
        local ok = pcall(function()
            writefile(
                "Abyss/Configs/" .. tostring(game.PlaceId) .. "/" .. Config .. ".json",
                HttpService:JSONEncode(Library.Flags)
            )
        end)
        return ok
    end
    --
    Utility.DeleteConfig = function(Config)
        delfile(
            "Abyss/Configs/" .. tostring(game.PlaceId) .. "/" .. Config .. ".json"
        )
    end
    --
    Utility.LoadConfig = function(Config)
        local ok, data = pcall(function()
            return HttpService:JSONDecode(readfile("Abyss/Configs/" .. tostring(game.PlaceId) .. "/" .. Config .. ".json"))
        end)
        if not ok or type(data) ~= "table" then return false end
        Library.Flags = data
        --
        for Index, Value in pairs(Library.Flags) do
            local item = Library.Items and Library.Items[Index]
            if item then
                if item.TypeOf == "Keybind" then
                    item:Set(Value[1], Value[2], Value[3], true)
                elseif item.TypeOf == "Colorpicker" then
                    item:SetHue(Value[1])
                    item:SetSaturationX(Value[2])
                    item:SetSaturationY(Value[3])
                else
                    item:Set(Value)
                end
            end
        end
        --
        rconsoleinfo("Debug: Loaded a config! 0 error.")
    end
    --
    Utility.AddFolder = function(GetFolder)
        local Folder = isfolder(GetFolder)
        --
        if Folder then
            return
        else
            makefolder(GetFolder)
            return true
        end
    end
    --
    Utility.AddImage = function(Image, Url, UI)
        local ImageFile = nil
        --
        if isfile(Image) then
            ImageFile = readfile(Image)
        else
            ImageFile = game:HttpGet(Url)
            writefile(Image, ImageFile)
        end
        --
        return ImageFile
    end
end
--
do
    function Library.CreateLoader(Title, WindowSize)
        local Window = {
            Max = 2, Current = 0
        }
        --
        Library.Theme.Logo = Utility.AddImage("Abyss/Assets/UI/Logo2.png", "https://i.imgur.com/HI4UTmZ.png")
        --
        local WindowOutline = Utility.AddDrawing("Square", {
            Size = WindowSize,
            Thickness = 0,
            Color = Library.Theme.Outline,
            Visible = true,
            Filled = true
        })
        --
        WindowOutline.Position = Utility.MiddlePos(WindowOutline)
        --
        local WindowOutlineBorder = Utility.AddDrawing("Square", {
            Size = Vector2.new(WindowOutline.Size.X - 2, WindowOutline.Size.Y - 2),
            Position = Vector2.new(WindowOutline.Position.X + 1, WindowOutline.Position.Y + 1),
            Thickness = 0,
            Color = Library.Theme.Accent[1],
            Visible = true,
            Filled = true
        })
        --
        local WindowFrame = Utility.AddDrawing("Square", {
            Size = Vector2.new(WindowOutlineBorder.Size.X - 2, WindowOutlineBorder.Size.Y - 2),
            Position = Vector2.new(WindowOutlineBorder.Position.X + 1, WindowOutlineBorder.Position.Y + 1),
            Thickness = 0,
            Transparency = 1,
            Color = Library.Theme.DarkContrast,
            Visible = true,
            Filled = true
        })
        --
        local WindowTopline = Utility.AddDrawing("Square", {
            Size = Vector2.new(WindowOutline.Size.X - 2, 2),
            Position = Vector2.new(WindowOutlineBorder.Position.X, WindowOutlineBorder.Position.Y),
            Thickness = 0,
            Color = Library.Theme.Accent[1],
            Visible = false,
            Filled = true
        })
        --
        local WindowImage = Utility.AddDrawing("Image", {
            Size = WindowFrame.Size,
            Position = WindowFrame.Position,
            Transparency = 1, 
            Visible = true,
            Data = Library.Theme.Gradient
        })
        --
        local WindowTitle = Utility.AddDrawing("Text", {
            Font = Library.Theme.Font,
            Size = Library.Theme.TextSize,
            Color = Library.Theme.Text,
            Text = Title,
            Position = Vector2.new(WindowFrame.Position.X + (WindowFrame.Size.X / 2), WindowOutlineBorder.Position.Y + 8),
            Visible = true,
            Center = true,
            Outline = false
        })
        --
        local WindowText = Utility.AddDrawing("Text", {
            Font = Library.Theme.Font,
            Size = Library.Theme.TextSize,
            Color = Library.Theme.Text,
            Visible = true,
            Center = true,
            Outline = false
        })
        --
        local SliderInline = Utility.AddDrawing("Square", {
            Size = Vector2.new(205, 15),
            Color = Library.Theme.Inline,
            Position = Vector2.new(WindowFrame.Position.X + (WindowFrame.Size.X / 2), WindowOutlineBorder.Position.Y + 8),
            Transparency = 0.75,
            Thickness = 0,
            Visible = true,
            Filled = true
        })
        --
        local SliderOutline = Utility.AddDrawing("Square", {
            Size = Vector2.new(SliderInline.Size.X - 2, SliderInline.Size.Y - 2),
            Color = Library.Theme.Outline,
            Transparency = 0.5,
            Thickness = 0,
            Visible = true,
            Filled = true
        })
        --
        local SliderFrame = Utility.AddDrawing("Square", {
            Size = Vector2.new(((SliderInline.Size.X - 2) / (Window.Max / math.clamp(Window.Current, 0, Window.Max))), SliderInline.Size.Y - 2),
            Color = Library.Theme.Accent[1],
            Transparency = 0.75,
            Thickness = 0,
            Visible = true,
            Filled = true
        })
        --
        local SliderFrameShader = Utility.AddDrawing("Image", {
            Size = Vector2.new(SliderInline.Size.X - 2, SliderInline.Size.Y - 2),
            Transparency = 1, 
            Visible = true,
            Data = Library.Theme.Gradient
        })
        --
        local MiddleIcon = Utility.AddDrawing("Image", {
            Size = Vector2.new(175, 175),
            Rounding = 5,
            Transparency = 1, 
            Visible = true,
            Data = Library.Theme.Logo
        })
        --
        MiddleIcon.Position = Vector2.new(WindowOutline.Position.X + (WindowOutline.Size.X / 2) - (MiddleIcon.Size.X / 2), WindowOutline.Position.Y + (WindowOutline.Size.Y / 2) - (MiddleIcon.Size.Y / 2) - 15)
        --
        Window.SetText = function(Val, Txt)
            SliderFrame.Size = Vector2.new(((SliderInline.Size.X - 2) / (Window.Max / math.clamp(Val, 0, Window.Max))), SliderInline.Size.Y - 2)
            WindowText.Text = Txt
        end
        --
        SliderInline.Position = Vector2.new(WindowOutline.Position.X + (WindowOutline.Size.X / 2) - (SliderOutline.Size.X / 2), (WindowOutline.Position.Y + WindowOutline.Size.Y) - 30)
        SliderOutline.Position = Vector2.new(SliderInline.Position.X + 1, SliderInline.Position.Y + 1)
        SliderFrame.Position = Vector2.new(SliderInline.Position.X + 1, SliderInline.Position.Y + 1)
        SliderFrameShader.Position = Vector2.new(SliderInline.Position.X + 1, SliderInline.Position.Y + 1)
        WindowText.Position = Vector2.new(WindowFrame.Position.X + (WindowFrame.Size.X / 2), SliderInline.Position.Y - 16)
        --
        Window.SetText(0, "UI Initialization [ Downloading ]")
        --
        Utility.AddFolder("Abyss")
        Utility.AddFolder("Abyss/Caches")
        Utility.AddFolder("Abyss/Assets")
        Utility.AddFolder("Abyss/Assets/UI")
        Utility.AddFolder("Abyss/Configs")
        Utility.AddFolder("Abyss/Scripts")
        --
        Library.Theme.Gradient = Utility.AddImage("Abyss/Assets/UI/Gradient.png", "https://raw.githubusercontent.com/mvonwalk/Exterium/main/Gradient.png")
        -- Library.Theme.SecondIcon = Utility.AddImage("Abyss/Assets/UI/Gradient.png", "https://raw.githubusercontent.com/mvonwalk/Exterium/main/Gradient.png")
        Library.Theme.Hue = Utility.AddImage("Abyss/Assets/UI/Hue.png", "https://raw.githubusercontent.com/mvonwalk/Exterium/main/HuePicker.png")
        Library.Theme.Saturation = Utility.AddImage("Abyss/Assets/UI/Saturation.png", "https://raw.githubusercontent.com/mvonwalk/Exterium/main/SaturationPicker.png")
        Library.Theme.SaturationCursor = Utility.AddImage("Abyss/Assets/UI/HueCursor.png", "https://raw.githubusercontent.com/mvonwalk/splix-assets/main/Images-cursor.png")
        --
        Library.Theme.Astolfo = Utility.AddImage("Abyss/Assets/UI/Astolfo.png", "https://i.imgur.com/T20cWY9.png")
        Library.Theme.Aiko = Utility.AddImage("Abyss/Assets/UI/Aiko.png", "https://i.imgur.com/1gRIdko.png")
        Library.Theme.Rem = Utility.AddImage("Abyss/Assets/UI/Rem.png", "https://i.imgur.com/ykbRkhJ.png")
        Library.Theme.Violet = Utility.AddImage("Abyss/Assets/UI/Violet.png", "https://i.imgur.com/7B56w4a.png")
        Library.Theme.Asuka = Utility.AddImage("Abyss/Assets/UI/Asuka.png", "https://i.imgur.com/3hwztNM.png")
        --
        Window.SetText(1, "Checking Assets")
        --
        Window.SetText(1, "Checking Input")
        Utility.CLCheck(Window)
        --
        Window.SetText(2, "Finished")
        --
        Utility.RemoveDrawing(WindowOutline)
        Utility.RemoveDrawing(WindowOutlineBorder)
        Utility.RemoveDrawing(WindowTopline)
        Utility.RemoveDrawing(WindowFrame)
        Utility.RemoveDrawing(WindowTitle)
        Utility.RemoveDrawing(WindowText)
        Utility.RemoveDrawing(SliderOutline)
        Utility.RemoveDrawing(SliderInline)
        Utility.RemoveDrawing(SliderFrame)
        Utility.RemoveDrawing(SliderFrameShader)
        Utility.RemoveDrawing(MiddleIcon)
        Utility.RemoveDrawing(WindowImage)
        --
        UserInput.MouseIconEnabled = false
        --
        return Window
    end
end
--
do
    --
    function Library:ChangeVisible(State)
        Library.WindowVisible = State
        UserInput.MouseIconEnabled = not Library.WindowVisible
        Library._baseTransparency = Library._baseTransparency or setmetatable({}, {__mode = "k"})
        for _, list in ipairs({Library.Drawings, Library.Keybind, Library.Watermark, Library.Ignores}) do
            for _, Val in pairs(list) do
                local d = Val[1]
                if d and typeof(d.Transparency) == "number" then
                    if Library._baseTransparency[d] == nil then
                        Library._baseTransparency[d] = d.Transparency
                    end
                    d.Transparency = State and Library._baseTransparency[d] or 0
                end
            end
        end
        if State and Library._onVisible then
            pcall(function() Library._onVisible() end)
        end
    end
    --
    function Library:UpdateTheme(Config)
        if Config.Accent ~= nil then
            Library.Theme.Accent[1] = Config.Accent
            Library.Communication:Fire("Accent", Config.Accent)
        end
        if Config.Outline ~= nil then
            Library.Theme.Outline = Config.Outline
            Library.Communication:Fire("Outline", Config.Outline)
        end
        if Config.Inline ~= nil then
            Library.Theme.Inline = Config.Inline
            Library.Communication:Fire("Inline", Config.Inline)
        end
        if Config.LightContrast ~= nil then
            Library.Theme.LightContrast = Config.LightContrast
            Library.Communication:Fire("LightContrast", Config.LightContrast)
        end
        if Config.LighterContrast ~= nil then
            Library.Theme.LighterContrast = Config.LighterContrast
            Library.Communication:Fire("LighterContrast", Config.LighterContrast)
        end
        if Config.DarkContrast ~= nil then
            Library.Theme.DarkContrast = Config.DarkContrast
            Library.Communication:Fire("DarkContrast", Config.DarkContrast)
        end
        if Config.Text ~= nil then
            Library.Theme.Text = Config.Text
            Library.Communication:Fire("Text", Config.Text)
        end
        if Config.TextInactive ~= nil then
            Library.Theme.TextInactive = Config.TextInactive
            Library.Communication:Fire("TextInactive", Config.TextInactive)
        end
        if Config.Hitbox ~= nil then
            Library.Theme.Hitbox = Config.Hitbox
            Library.Communication:Fire("Hitbox", Config.Hitbox)
        end
        if Config.Outside ~= nil then
            Library.Theme.Outside = Config.Outside
            Library.Communication:Fire("Outside", Config.Outside)
        end
        if Config.Friend ~= nil then
            Library.Theme.Friend = Config.Friend
            Library.Communication:Fire("Friend", Config.Friend)
        end
        if Config.NotificationError ~= nil then
            Library.Theme.Notification.Error = Config.NotificationError
            Library.Communication:Fire("NotificationError", Config.NotificationError)
        end
        if Config.NotificationWarning ~= nil then
            Library.Theme.Notification.Warning = Config.NotificationWarning
            Library.Communication:Fire("NotificationWarning", Config.NotificationWarning)
        end
    end
    --
    function Library.SelfDestruct()
        --
        UserInput.MouseIconEnabled = true
        pcall(function()
            game:GetService("ContextActionService"):UnbindAction("ParallaxTabWheel")
        end)
        Library._blockBtnsRunning = false
        pcall(function() if Library._uiBlock then Library._uiBlock:Destroy() end end)
        pcall(function()
            for _, tb in ipairs(Library._textboxes or {}) do
                if tb.Parent then tb:Destroy() end
            end
            Library._textboxes = {}
        end)
        pcall(function()
            for btn, orig in pairs(Library._blockedBtns or {}) do
                if btn.Parent then btn.Active = orig end
            end
        end)
        --
        for Index, Value in pairs(Library.Connections) do
            Value:Disconnect()
        end
        --
        for Index, Value in pairs(Library.Drawings) do
            if Value[1] then    
                Value[1]:Remove()
            end
        end
        --
        for Index, Value in pairs(Library.Watermark) do
            if Value[1] then
                Value[1]:Remove()
            end
        end
        --
        for Index, Value in pairs(Library.Keybind) do
            if Value[1] then
                Value[1]:Remove()
            end
        end
        --
        for Index, Value in pairs(Library.Ignores) do
            if Value[1] then
                Value[1]:Remove()
            end
        end
        --
        Library.Drawings = {}
        Library.Watermark = {}
        Library.Keybind = {}
        Library.Ignores = {}
        Library.TooltipTexts = {}
        Library.KeybindWidgets = {}
        --
    end
    --
    function Library.Window(Title, Size)
        Library.Utility = Utility
        pcall(function()
            if (not Library.Theme.Saturation or Library.Theme.Saturation == "") and Utility.AddImage then
                if isfolder and makefolder then
                    if not isfolder("Abyss") then makefolder("Abyss") end
                    if not isfolder("Abyss/Assets") then makefolder("Abyss/Assets") end
                    if not isfolder("Abyss/Assets/UI") then makefolder("Abyss/Assets/UI") end
                end
                Library.Theme.Gradient = Utility.AddImage("Abyss/Assets/UI/Gradient.png", "https://raw.githubusercontent.com/mvonwalk/Exterium/main/Gradient.png")
                Library.Theme.Hue = Utility.AddImage("Abyss/Assets/UI/Hue.png", "https://raw.githubusercontent.com/mvonwalk/Exterium/main/HuePicker.png")
                Library.Theme.Saturation = Utility.AddImage("Abyss/Assets/UI/Saturation.png", "https://raw.githubusercontent.com/mvonwalk/Exterium/main/SaturationPicker.png")
                Library.Theme.SaturationCursor = Utility.AddImage("Abyss/Assets/UI/HueCursor.png", "https://raw.githubusercontent.com/mvonwalk/splix-assets/main/Images-cursor.png")
            end
        end)
        local Window = {
            Notification = 0,
            Tabs = {},
            LastTab = nil,
            SelectedTab = 0,
            BindList = "",
            TabScroll = 0,
            TabScrollTarget = 0,
            TabButtons = {},
            Popups = {},
            ResizeBase = {},
            ResizeTabAxes = {},
            ResizeInit = nil,
            ResizeOrigin = nil,
            ResizeCaptured = false,
            ResizeScale = {x = 1, y = 1},
            NonContent = setmetatable({}, {__mode = "k"}),
            PristineLayout = {},
            PristineSectionAxis = {},
            DynamicSize = setmetatable({}, {__mode = "k"}),
            ContentBase = setmetatable({}, {__mode = "k"}),
            ContentScroll = 0,
            ContentScrollTarget = 0
        }
        --
        local Blur = Utility.AddDrawing("Image", {
            Position = Vector2.new(0, 0),
            Size = Vector2.new(1920, 1080),
            Transparency = 0,
            Visible = true,
        }, Library.Ignores)
        --
        do
            local WindowOutline = Utility.AddDrawing("Square", {
                Size = Vector2.new(120, 20),
                Thickness = 0,  
                Color = Library.Theme.Outline,
                Visible = true,
                Filled = true
            }, Library.Keybind)
            --
            WindowOutline.Position = Vector2.new(10, (Camera.ViewportSize.Y / 2) - (WindowOutline.Size.Y / 2))
            --
            local WindowOutlineBorder = Utility.AddDrawing("Square", {
                Size = Vector2.new(WindowOutline.Size.X - 2, WindowOutline.Size.Y - 2),
                Position = Vector2.new(WindowOutline.Position.X + 1, WindowOutline.Position.Y + 1),
                Thickness = 0,
                Color = Library.Theme.Accent[1],
                Visible = false,
                Filled = true
            }, Library.Keybind)
            --
            local WindowFrame = Utility.AddDrawing("Square", {
                Size = Vector2.new(WindowOutlineBorder.Size.X - 2, WindowOutlineBorder.Size.Y - 2),
                Position = Vector2.new(WindowOutlineBorder.Position.X + 1, WindowOutlineBorder.Position.Y + 1),
                Thickness = 0,
                Transparency = 0,
                Color = Library.Theme.DarkContrast,
                Visible = true,
                Filled = true
            }, Library.Keybind)
            --
            local WindowTopline = Utility.AddDrawing("Square", {
                Size = Vector2.new(WindowOutlineBorder.Size.X, 1),
                Position = Vector2.new(WindowOutlineBorder.Position.X, WindowOutlineBorder.Position.Y),
                Thickness = 0,
                Color = Library.Theme.Accent[1],
                Visible = true,
                Filled = true
            }, Library.Keybind)
            --
            local WindowImage = Utility.AddDrawing("Image", {
                Size = WindowFrame.Size,
                Position = WindowFrame.Position,
                Transparency = 1, 
                Visible = false,
                Data = Library.Theme.Gradient
            }, Library.Keybind)
            --
            local WindowText = Utility.AddDrawing("Text", {
                Font = Library.Theme.Font,
                Size = Library.Theme.TextSize,
                Color = Library.Theme.Text,
                Text = "Keybinds",
                Position = Vector2.new(WindowOutlineBorder.Position.X + (WindowOutlineBorder.Size.X / 2), WindowOutlineBorder.Position.Y + 2),
                Visible = true,
                Center = true,
                Outline = false
            }, Library.Keybind)
            --
            local CurrentBinds = Utility.AddDrawing("Text", {
                Font = Library.Theme.Font,
                Size = Library.Theme.TextSize,
                Color = Library.Theme.Text,
                Text = "",
                Position = Vector2.new(WindowOutlineBorder.Position.X + 3, WindowOutlineBorder.Position.Y + 8),
                Visible = true,
                Center = false,
                Outline = false
            }, Library.Keybind)
            --
            Utility.AddConnection(RunService.RenderStepped, function(Type, Color)
                CurrentBinds.Text = Window.BindList

                local CalcuationSize = CurrentBinds.Text ~= "" and Vector2.new(CurrentBinds.TextBounds.X >= 120 and CurrentBinds.TextBounds.X + 6 or 120, 20 + CurrentBinds.TextBounds.Y - 6) or Vector2.new(120, 20)
                WindowOutline.Size = CalcuationSize
                
                WindowOutlineBorder.Size = Vector2.new(WindowOutline.Size.X - 2, WindowOutline.Size.Y - 2)
                WindowOutlineBorder.Position = Vector2.new(WindowOutline.Position.X + 1, WindowOutline.Position.Y + 1)

                WindowFrame.Size = Vector2.new(WindowOutlineBorder.Size.X - 2, WindowOutlineBorder.Size.Y - 2)
                WindowFrame.Position = Vector2.new(WindowOutlineBorder.Position.X + 1, WindowOutlineBorder.Position.Y + 1)

                WindowTopline.Size = Vector2.new(WindowOutlineBorder.Size.X, 1)
                WindowTopline.Position = Vector2.new(WindowOutlineBorder.Position.X, WindowOutlineBorder.Position.Y)

                WindowImage.Size = WindowFrame.Size
                WindowImage.Position = WindowFrame.Position

                WindowText.Position = Vector2.new(WindowOutlineBorder.Position.X + (WindowOutlineBorder.Size.X / 2), WindowOutlineBorder.Position.Y + 2)
            end)
            --
            Utility.AddDrag(WindowOutline, Library.Keybind)
            --
            Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                if Type == "Accent" then
                    WindowOutlineBorder.Color = Color
                    WindowTopline.Color = Color
                elseif Type == "Outline" then
                    WindowOutline.Color = Color
                elseif Type == "DarkContrast" then
                    WindowFrame.Color = Color
                elseif Type == "Text" then
                    WindowText.Color = Color
                end
            end)
        end
        --
        local Anime = Utility.AddDrawing("Image", {
            Transparency = 0.5, 
            Visible = false
        }, Library.Ignores)
        --
        local WindowOutline = Utility.AddDrawing("Square", {
            Size = Size,
            Thickness = 0,
            Color = Library.Theme.Outline,
            Visible = true,
            Filled = true
        })
        --
        WindowOutline.Position = Utility.MiddlePos(WindowOutline)
        --
        local WindowOutlineBorder = Utility.AddDrawing("Square", {
            Size = Vector2.new(WindowOutline.Size.X - 2, WindowOutline.Size.Y - 2),
            Position = Vector2.new(WindowOutline.Position.X + 1, WindowOutline.Position.Y + 1),
            Thickness = 0,
            Color = Library.Theme.Accent[1],
            Visible = true,
            Filled = true
        })
        --
        local WindowFrame = Utility.AddDrawing("Square", {
            Size = Vector2.new(WindowOutlineBorder.Size.X - 2, WindowOutlineBorder.Size.Y - 2),
            Position = Vector2.new(WindowOutlineBorder.Position.X + 1, WindowOutlineBorder.Position.Y + 1),
            Thickness = 0,
            Transparency = 1,
            Color = Library.Theme.DarkContrast,
            Visible = true,
            Filled = true
        })
        --
        local WatermarkIcon = Utility.AddDrawing("Image", {
            Size = Vector2.new(70, 70),
            Position = Vector2.new(WindowFrame.Position.X + (WindowFrame.Size.X / 2) - 35, WindowFrame.Position.Y - 4),
            Transparency = 1,
            ZIndex = 3,
            Visible = false,
            Data = Library.Theme.Logo
        })
        --
        Utility.AddCursor(WindowFrame)
        --
        local WindowHeader = Utility.AddDrawing("Square", {
            Size = Vector2.new(WindowOutlineBorder.Size.X - 2, 70),
            Position = Vector2.new(WindowOutlineBorder.Position.X + 1, WindowOutlineBorder.Position.Y + 1),
            Thickness = 0,
            Transparency = 0,
            Color = Library.Theme.Outside,
            Visible = true,
            Filled = true
        })
        --
        Utility.AddDrag(WindowHeader, Library.Drawings)
        --
        local WindowTopline = Utility.AddDrawing("Square", {
            Size = Vector2.new(WindowOutlineBorder.Size.X, 1),
            Position = Vector2.new(WindowOutlineBorder.Position.X, WindowOutlineBorder.Position.Y),
            Thickness = 0,
            Color = Library.Theme.Accent[1],
            Visible = false,
            Filled = true
        })
        --
        local WindowImage = Utility.AddDrawing("Image", {
            Size = WindowFrame.Size,
            Position = WindowFrame.Position,
            Transparency = 1, 
            Visible = false,
            Data = Library.Theme.Gradient
        })
        --
        local WindowTitleBase = Library.Theme.Text
        local WindowTitle = {}
        local WindowTitleIndex = {}
        do
            local text = tostring(Title)
            local x = WindowOutlineBorder.Position.X + 8
            for i = 1, #text do
                local d = Utility.AddDrawing("Text", {
                    Font = Library.Theme.Font,
                    Size = Library.Theme.TextSize,
                    Color = WindowTitleBase,
                    Text = text:sub(i, i),
                    Position = Vector2.new(x, WindowOutlineBorder.Position.Y + 6),
                    Visible = true,
                    Center = false,
                    Outline = false
                })
                WindowTitle[i] = d
                WindowTitleIndex[d] = true
                local w = d.TextBounds.X
                if w ~= w or w <= 0 then w = 7 end
                x = x + w
            end
        end
        --
        local SecondBorderInline = Utility.AddDrawing("Square", {
            Size = Vector2.new(Size.X - 17, Size.Y - 50),
            Position = Vector2.new(WindowOutlineBorder.Position.X + 8, WindowOutlineBorder.Position.Y + 42),
            Thickness = 0,
            Color = Library.Theme.Inline,
            Visible = true,
            Filled = true
        })
        --
        local SecondBorderOutline = Utility.AddDrawing("Square", {
            Size = Vector2.new(SecondBorderInline.Size.X - 2, SecondBorderInline.Size.Y - 2),
            Position = Vector2.new(SecondBorderInline.Position.X + 1, SecondBorderInline.Position.Y + 1),
            Thickness = 0,
            Color = Library.Theme.LightContrast,
            Visible = true,
            Filled = true
        })
        --
        local TabLine = Utility.AddDrawing("Square", {
            Thickness = 0,
            Color = Library.Theme.Accent[1], --Library.Theme.Outline,
            Visible = false,
            Filled = true,
            ZIndex = 2
        })
        --
        local DisableLine = Utility.AddDrawing("Square", {
            Thickness = 0,
            Color = Library.Theme.LightContrast, --Library.Theme.Outline,
            Visible = false,
            Filled = true,
            ZIndex = 3
        })
        Window.NonContent[TabLine] = true
        Window.NonContent[DisableLine] = true
        --
        --
        function Window:RefreshTabs()
            local left = SecondBorderInline.Position.X
            local right = SecondBorderInline.Position.X + SecondBorderInline.Size.X
            local y = SecondBorderOutline.Position.Y - 20
            local totalW = 0
            for i, tb in ipairs(self.TabButtons) do
                totalW = totalW + tb.W + (i > 1 and 5 or 0)
            end
            local maxScroll = math.max(0, totalW - (right - left))
            if maxScroll ~= maxScroll then maxScroll = 0 end
            if self.TabScroll ~= self.TabScroll then self.TabScroll = 0 end
            if self.TabScroll < 0 then self.TabScroll = 0 elseif self.TabScroll > maxScroll then self.TabScroll = maxScroll end
            local x = left - self.TabScroll
            local selectedBtn = nil
            for _, tb in ipairs(self.TabButtons) do
                local w = tb.W
                local visL = math.max(x, left)
                local visR = math.min(x + w, right)
                local cw = visR - visL
                if cw <= 0 then
                    tb.Inline.Visible = false
                    tb.Outline.Visible = false
                    tb.Title.Visible = false
                else
                    tb.Inline.Position = Vector2.new(visL, y)
                    tb.Inline.Size = Vector2.new(cw, 20)
                    tb.Inline.Visible = true
                    tb.Outline.Position = Vector2.new(visL + 1, y + 1)
                    tb.Outline.Size = Vector2.new(math.max(0, cw - 2), 18)
                    tb.Outline.Visible = cw > 2
                    local textW = tb.Title.TextBounds.X
                    if textW ~= textW then textW = 0 end
                    local half = textW / 2
                    local titleVisible = cw >= textW + 4
                    local tLo = visL + half + 2
                    local tHi = visR - half - 2
                    local tMin = math.min(tLo, tHi)
                    local tMax = math.max(tLo, tHi)
                    local tMid = x + w / 2
                    if tMid ~= tMid then tMid = (visL + visR) / 2 end
                    if tMid < tMin then tMid = tMin elseif tMid > tMax then tMid = tMax end
                    local tcx = titleVisible and tMid or 0
                    tb.Title.Position = Vector2.new(tcx, y + 3)
                    tb.Title.Visible = titleVisible
                end
                if self.SelectedTab == tb.CurrentTab then
                    selectedBtn = {x = x, w = w}
                    local lw = math.max(0, cw - 2)
                    TabLine.Size = Vector2.new(lw, 1)
                    TabLine.Position = Vector2.new(visL + 1, y + 1)
                    DisableLine.Size = Vector2.new(lw, 1)
                    DisableLine.Position = Vector2.new(visL + 1, y + 19)
                    local lineVis = cw > 2
                    TabLine.Visible = lineVis
                    DisableLine.Visible = lineVis
                end
                x = x + w + 5
            end
            if selectedBtn and self._doTabFix then
                self._doTabFix = false
                local want = self.TabScrollTarget
                if selectedBtn.x < left then
                    want = self.TabScroll - (left - selectedBtn.x)
                elseif (selectedBtn.x + selectedBtn.w) > right then
                    want = self.TabScroll + ((selectedBtn.x + selectedBtn.w) - right)
                end
                if want ~= want then want = self.TabScrollTarget end
                if want ~= want then want = 0 end
                if want < 0 then want = 0 elseif want > maxScroll then want = maxScroll end
                if math.abs(want - self.TabScrollTarget) > 0.5 then
                    self.TabScrollTarget = want
                end
            end
        end
        Utility.AddConnection(UserInput.InputChanged, function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseWheel then
                local m = UserInput:GetMouseLocation()
                local left = SecondBorderInline.Position.X
                local right = SecondBorderInline.Position.X + SecondBorderInline.Size.X
                local top = SecondBorderOutline.Position.Y - 24
                local bottom = SecondBorderOutline.Position.Y + 2
                if m.X >= left and m.X <= right and m.Y >= top and m.Y <= bottom then
                    Window.TabScrollTarget = Window.TabScrollTarget - (math.clamp(Input.Position.Z, -1, 1) * 45)
                elseif Library.WindowVisible and m.X >= left and m.X <= right
                    and m.Y >= SecondBorderOutline.Position.Y and m.Y <= SecondBorderOutline.Position.Y + SecondBorderOutline.Size.Y then
                    Window.ContentScrollTarget = Window.ContentScrollTarget - (math.clamp(Input.Position.Z, -1, 1) * 45)
                end
            end
        end)
        pcall(function()
            game:GetService("ContextActionService"):BindAction("ParallaxTabWheel", function(_, State)
                if State ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Pass end
                local m = UserInput:GetMouseLocation()
                local left = SecondBorderInline.Position.X
                local right = SecondBorderInline.Position.X + SecondBorderInline.Size.X
                local top = SecondBorderOutline.Position.Y - 24
                local bottom = SecondBorderOutline.Position.Y + 2
                local overTab = m.X >= left and m.X <= right and m.Y >= top and m.Y <= bottom
                local overContent = m.X >= left and m.X <= right and m.Y >= SecondBorderOutline.Position.Y
                    and m.Y <= SecondBorderOutline.Position.Y + SecondBorderOutline.Size.Y
                if Library.WindowVisible and (overTab or overContent) then
                    return Enum.ContextActionResult.Sink
                end
                return Enum.ContextActionResult.Pass
            end, false, Enum.UserInputType.MouseWheel)
        end)
        Bridge.visible = function() return Library.WindowVisible end
        Bridge.inside = function(m)
            local p, s = WindowFrame.Position, WindowFrame.Size
            return m.X >= p.X and m.X <= p.X + s.X and m.Y >= p.Y and m.Y <= p.Y + s.Y
        end
        Bridge.area = function(m)
            if m.X < SecondBorderInline.Position.X or m.X > SecondBorderInline.Position.X + SecondBorderInline.Size.X then
                return nil
            end
            local y = SecondBorderOutline.Position.Y
            if m.Y >= y - 24 and m.Y <= y + 2 then return "tabs" end
            if m.Y > y and m.Y <= y + SecondBorderOutline.Size.Y then return "content" end
            return nil
        end
        Bridge.scroll = function(dy) Window.ContentScrollTarget = Window.ContentScrollTarget - dy end
        Bridge.tabs = function(dx) Window.TabScrollTarget = Window.TabScrollTarget - dx end
        local UIBlock = Instance.new("TextButton")
        UIBlock.Name = "ParallaxUIBlock"
        UIBlock.BackgroundTransparency = 1
        UIBlock.Text = ""
        UIBlock.BorderSizePixel = 0
        UIBlock.ZIndex = 1000
        UIBlock.Parent = Bridge.root or InputGUI
        Library._uiBlock = UIBlock
        InputGUI.DisplayOrder = 999999
        InputGUI.IgnoreGuiInset = not IsTouch
        InputGUI.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        local blockedBtns = {}
        Library._blockedBtns = blockedBtns
        local function refreshBlockedBtns()
            pcall(function()
                local pl = game:GetService("CoreGui"):FindFirstChild("PlayerList")
                if pl then
                    for _, c in ipairs(pl:GetDescendants()) do
                        if c:IsA("GuiButton") and blockedBtns[c] == nil then
                            blockedBtns[c] = c.Active
                        end
                    end
                end
            end)
        end
        refreshBlockedBtns()
        Library._blockBtnsRunning = true
        task.spawn(function()
            while Library._blockBtnsRunning do
                task.wait(2.5)
                if not Library._blockBtnsRunning then break end
                refreshBlockedBtns()
            end
        end)
        Utility.AddConnection(RunService.RenderStepped, function()
            local m = UserInput:GetMouseLocation()
            local p, s = WindowFrame.Position, WindowFrame.Size
            local over = Library.WindowVisible and m.X >= p.X and m.X <= p.X + s.X and m.Y >= p.Y and m.Y <= p.Y + s.Y
            UIBlock.Position = UDim2.new(0, WindowFrame.Position.X * Scale, 0, WindowFrame.Position.Y * Scale)
            UIBlock.Size = UDim2.new(0, WindowFrame.Size.X * Scale, 0, WindowFrame.Size.Y * Scale)
            UIBlock.Visible = Library.WindowVisible
            for btn, orig in pairs(blockedBtns) do
                if btn.Parent then btn.Active = over and false or orig end
            end
        end)
        local ResizeHandle = Utility.AddDrawing("Triangle", {
            Color = Library.Theme.Accent[1],
            Thickness = 1,
            Filled = true,
            Visible = true,
            ZIndex = 6
        }, Library.Ignores)
        local resizing = false
        local function captureResizeBase()
            if Window.ResizeCaptured then return end
            Window.ResizeCaptured = true
            Window.ResizeOrigin = Vector2.new(WindowFrame.Position.X, WindowFrame.Position.Y)
            Window.ResizeInit = Vector2.new(WindowFrame.Size.X, WindowFrame.Size.Y)
            Window.ResizeBase = {}
            for d, b in pairs(Window.PristineLayout) do
                if d and d ~= ResizeHandle then Window.ResizeBase[d] = b end
            end
        end
        local function applyResize(scaleX, scaleY)
            local frame = WindowFrame.Position
            Window.ResizeScale.x = scaleX
            Window.ResizeScale.y = scaleY
            for d, b in pairs(Window.ResizeBase) do
                if d ~= ResizeHandle then
                    d.Position = Vector2.new(frame.X + b.x * scaleX, frame.Y + b.y * scaleY)
                    if b.sx > 0 then
                        local sh = b.sy * scaleY
                        if b.sy > 0 and sh < 1 then sh = 1 end
                        d.Size = Vector2.new(b.sx * scaleX, sh)
                    elseif b.fs then
                        d.Size = b.fs
                    end
                end
            end
            for _, tab in ipairs(Window.Tabs) do
                if tab ~= Window.Tabs[Window.SelectedTab + 1] then
                    for _, d in pairs(tab["Render"] or {}) do
                        if typeof(d.Visible) == "boolean" then d.Visible = false end
                    end
                end
                local axes = Window.PristineSectionAxis[tab]
                if axes then
                    tab.SectionAxis[1] = SecondBorderOutline.Position.Y + axes[1] * scaleY
                    tab.SectionAxis[2] = SecondBorderOutline.Position.Y + axes[2] * scaleY
                end
            end
            Window.ContentBaseReady = false
            table.clear(Window.ContentBase)
            local selectedTab = Window.Tabs[Window.SelectedTab + 1]
            if selectedTab then Window:ApplyContentScroll(selectedTab) end
        end
        Utility.AddConnection(UserInput.InputBegan, function(Input)
            if Input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
            local m = UserInput:GetMouseLocation()
            local p, s = WindowFrame.Position, WindowFrame.Size
            if Library.WindowVisible and m.X >= p.X + s.X - (IsTouch and 36 or 20) and m.X <= p.X + s.X + 4 and m.Y >= p.Y + s.Y - (IsTouch and 36 or 20) and m.Y <= p.Y + s.Y + 4 then
                resizing = true
                Window.ContentScroll = 0
                Window.ContentScrollTarget = 0
                for _, tab in ipairs(Window.Tabs) do
                    Window:RestoreTabContent(tab)
                end
                local selected = Window.Tabs[Window.SelectedTab + 1]
                if selected then Window:ApplyContentScroll(selected) end
                captureResizeBase()
            end
        end)
        Utility.AddConnection(UserInput.InputEnded, function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                if resizing then
                    resizing = false
                    Window.ContentBaseReady = false
                    table.clear(Window.ContentBase)
                    local selected = Window.Tabs[Window.SelectedTab + 1]
                    if selected then
                        for _, tab in ipairs(Window.Tabs) do
                            if tab ~= selected then
                                for _, d in pairs(tab["Render"] or {}) do
                                    if typeof(d.Visible) == "boolean" then d.Visible = false end
                                end
                            end
                        end
                        Window:ApplyContentScroll(selected)
                    end
                    Window:RefreshTabs()
                end
            end
        end)
        Utility.AddConnection(RunService.RenderStepped, function()
            local p, s = WindowFrame.Position, WindowFrame.Size
            local x, y = p.X + s.X - 14, p.Y + s.Y - 14
            ResizeHandle.Visible = Library.WindowVisible
            ResizeHandle.PointA = Vector2.new(x + 14, y)
            ResizeHandle.PointB = Vector2.new(x, y + 14)
            ResizeHandle.PointC = Vector2.new(x + 14, y + 14)
            if resizing and Window.ResizeInit then
                local m = UserInput:GetMouseLocation()
                local w = math.clamp(m.X - p.X, 380, math.max(380, Camera.ViewportSize.X - p.X - 8))
                local h = math.clamp(m.Y - p.Y, 260, math.max(260, Camera.ViewportSize.Y - p.Y - 8))
                applyResize(w / Window.ResizeInit.X, h / Window.ResizeInit.Y)
            end
        end)
        Utility.AddConnection(RunService.RenderStepped, function(dt)
            local totalW = 0
            for i, tb in ipairs(Window.TabButtons) do
                totalW = totalW + tb.W + (i > 1 and 5 or 0)
            end
            local left = SecondBorderInline.Position.X
            local right = SecondBorderInline.Position.X + SecondBorderInline.Size.X
            local maxScroll = math.max(0, totalW - (right - left))
            Window.TabScrollTarget = math.clamp(Window.TabScrollTarget, 0, maxScroll)
            local diff = Window.TabScrollTarget - Window.TabScroll
            if math.abs(diff) > 0.5 then
                Window.TabScroll = Window.TabScroll + diff * math.clamp(dt * 14, 0, 1)
                Window:RefreshTabs()
            elseif diff ~= 0 then
                Window.TabScroll = Window.TabScrollTarget
                Window:RefreshTabs()
            end
            local selected = Window.Tabs[Window.SelectedTab + 1]
            if selected then
                local cdiff = Window.ContentScrollTarget - Window.ContentScroll
                if math.abs(cdiff) > 0.5 then
                    Window.ContentScroll = Window.ContentScroll + cdiff * math.clamp(dt * 14, 0, 1)
                    Window:ApplyContentScroll(selected)
                elseif cdiff ~= 0 then
                    Window.ContentScroll = Window.ContentScrollTarget
                    Window:ApplyContentScroll(selected)
                end
            end
        end)
        local tipBox, tipText
        local lastMX, lastMY = -1, -1
        Utility.AddConnection(RunService.RenderStepped, function()
            local m = UserInput:GetMouseLocation()
            local moved = m.X ~= lastMX or m.Y ~= lastMY
            lastMX, lastMY = m.X, m.Y
            for _, rec in ipairs(Library.KeybindWidgets) do
                local keyName = rec.Obj and rec.Obj.Key and rec.Obj.Key.Name or ""
                local other = nil
                if keyName ~= "" then
                    for _, o in ipairs(Library.KeybindWidgets) do
                        if o ~= rec and o.Obj and o.Obj.Key and o.Obj.Key.Name == keyName then
                            other = o.Title
                            break
                        end
                    end
                end
                local conflict = other ~= nil
                if conflict ~= rec.Conflict then
                    rec.Conflict = conflict
                    pcall(function()
                        rec.Gradient.Color = conflict and Color3.fromRGB(255, 60, 60) or Library.Theme.Accent[1]
                        rec.Inline.Color = conflict and Color3.fromRGB(90, 15, 15) or Library.Theme.Inline
                    end)
                end
                if rec.Flag then
                    local base = Library.TooltipTexts[rec.Flag] or rec.BaseTip
                    rec.BaseTip = base
                    Library.TooltipTexts[rec.Flag] = conflict
                        and {Title = rec.Title, Text = ("Key conflict: [%s] is also bound to %s"):format(keyName, other), Drawing = base and base.Drawing}
                        or base
                end
            end
            if not moved then return end
            local found = nil
            if Library.WindowVisible then
                for _, rec in pairs(Library.TooltipTexts) do
                    local d = rec and rec.Drawing
                    if d and d.Visible and typeof(d.Position) == "Vector2" then
                        local tw, th = d.TextBounds.X, d.TextBounds.Y
                        local x0 = d.Center and (d.Position.X - tw * 0.5) or d.Position.X
                        local y0 = d.Center and (d.Position.Y - th * 0.5) or d.Position.Y
                        if m.X >= x0 - 2 and m.X <= x0 + tw + 2 and m.Y >= y0 - 2 and m.Y <= y0 + th + 2 then
                            found = rec.Text
                            break
                        end
                    end
                end
            end
            if found then
                if not tipBox then
                    tipBox = Utility.AddDrawing("Square", {Size = Vector2.new(10, 10), Thickness = 1, Filled = true, Color = Library.Theme.LightContrast, Visible = false, ZIndex = 1000}, Library.Ignores)
                    tipText = Utility.AddDrawing("Text", {Size = 12, Center = false, Outline = false, Color = Library.Theme.Text, Visible = false, ZIndex = 1001}, Library.Ignores)
                end
                tipText.Text = found
                tipText.Position = Vector2.new(m.X + 14, m.Y + 14)
                tipBox.Position = Vector2.new(tipText.Position.X - 5, tipText.Position.Y - 3)
                tipBox.Size = Vector2.new(tipText.TextBounds.X + 10, tipText.TextBounds.Y + 6)
                tipText.Visible = true
                tipBox.Visible = true
            elseif tipBox then
                tipText.Visible = false
                tipBox.Visible = false
            end
        end)
        --
        Utility.AddConnection(Library.Communication.Event, function(Type, Color)
            if Type == "Accent" then
                WindowOutlineBorder.Color = Color
                WindowTopline.Color = Color
                TabLine.Color = Color
            elseif Type == "Outline" then
                WindowOutline.Color = Color
            elseif Type == "LightContrast" then
                DisableLine.Color = Color
                SecondBorderOutline.Color = Color
            elseif Type == "DarkContrast" then
                WindowFrame.Color = Color
            elseif Type == "Outside" then
                WindowHeader.Color = Color
            elseif Type == "Text" then
                WindowTitleBase = Color
            elseif Type == "Inline" then
                SecondBorderInline.Color = Color
            end
        end)
        Utility.AddConnection(RunService.RenderStepped, function()
            local n = #WindowTitle
            if n == 0 then return end
            local phase = (tick() * 0.4) % 1.35 - 0.175
            for i, d in ipairs(WindowTitle) do
                local u = n > 1 and (i - 1) / (n - 1) or 0
                local k = math.clamp(1 - math.abs(u - phase) * 2.6, 0, 1)
                d.Color = WindowTitleBase:Lerp(Color3.new(1, 1, 1), k * k * 0.9)
            end
        end)
        --
        Window["PageCover"] = SecondBorderInline
        --
        function Window.ChangeAnime(Name)
            Anime.Data = (
                Name == "Astolfo" and Library.Theme.Astolfo or
                Name == "Aiko" and Library.Theme.Aiko or
                Name == "Rem" and Library.Theme.Rem or
                Name == "Violet" and Library.Theme.Violet or
                Name == "Asuka" and Library.Theme.Asuka
            )

            Anime.Size = (
                Name == "Astolfo" and Vector2.new(412, 605) or
                Name == "Aiko" and Vector2.new(390, 630) or
                Name == "Rem" and Vector2.new(390, 639) or
                Name == "Violet" and Vector2.new(1029 / 3, 1497 / 3) or
                Name == "Asuka" and Vector2.new(415, 601)
            )

            Anime.Position = Vector2.new(Camera.ViewportSize.X - 400, Camera.ViewportSize.Y - Anime.Size.Y)
        end
        --
        function Window.ToggleAnime(State)
            Anime.Visible = State
        end
        --
        function Window.SendNotification(Type, Title, Duration)
            local Notification, Removed = Window.Notification, false
            --
            local NotificationInline = Utility.AddDrawing("Square", {
                Size = Vector2.new(0, 21),
                Position = Vector2.new(0, (Window.Notification * 25) + 100),
                Thickness = 0,
                Color = Library.Theme.Inline,
                Visible = true,
                Filled = true
            }, Library.Ignores)
            --
            local NotificationOutline = Utility.AddDrawing("Square", {
                Size = Vector2.new(0, NotificationInline.Size.Y - 1),
                Position = Vector2.new(NotificationInline.Position.X + 2, NotificationInline.Position.Y + 2),
                Thickness = 0,
                Color = Library.Theme.DarkContrast,
                Visible = true,
                Filled = true
            }, Library.Ignores)
            --
            local NotificationOutlineBorder = Utility.AddDrawing("Square", {
                Size = Vector2.new(NotificationOutline.Size.X - 2, NotificationOutline.Size.Y + 5),
                Position = Vector2.new(NotificationOutline.Position.X + 1, NotificationOutline.Position.Y + 1),
                Thickness = 0,
                Color = Library.Theme.Accent[1],
                Visible = false,
                Filled = true
            }, Library.Ignores)
            --
            local NotificationTopline = Utility.AddDrawing("Square", {
                Size = Vector2.new(NotificationOutline.Size.X, 1),
                Position = Vector2.new(NotificationOutline.Position.X, NotificationOutline.Position.Y),
                Thickness = 0,
                Color = Type == "Warning" and Library.Theme.Notification.Warning or Type == "Error" and Library.Theme.Notification.Error or Library.Theme.DarkContrast,
                Visible = Type == "Warning" or Type == "Error",
                Filled = true
            }, Library.Ignores)
            --
            local NotificationLeftline = Utility.AddDrawing("Square", {
                Size = Vector2.new(1, NotificationOutline.Size.Y),
                Position = Vector2.new(NotificationOutline.Position.X, NotificationOutline.Position.Y),
                Thickness = 0,
                Color = Type == "Normal" and Library.Theme.Accent[1] or Library.Theme.DarkContrast,
                Visible = Type == "Normal",
                Filled = true
            }, Library.Ignores)
            --
            local NotificationImage = Utility.AddDrawing("Image", {
                Size = NotificationOutlineBorder.Size,
                Position = NotificationOutlineBorder.Position,
                Transparency = 1, 
                Visible = true,
                Data = Library.Theme.Gradient
            }, Library.Ignores)
            --
            local NotificationText = Utility.AddDrawing("Text", {
                Font = Library.Theme.Font,
                Size = Library.Theme.TextSize,
                Color = Library.Theme.Text,
                Text = Title,
                Position = Vector2.new(NotificationOutlineBorder.Position.X + 6, NotificationOutlineBorder.Position.Y + 3),
                Visible = true,
                Center = false,
                Outline = false
            }, Library.Ignores)
            --
            NotificationInline.Size = Vector2.new(NotificationText.TextBounds.X + 15, 21)
            --
            NotificationOutline.Size = Vector2.new(NotificationInline.Size.X - 1, NotificationInline.Size.Y - 1)
            NotificationOutline.Position = Vector2.new(NotificationInline.Position.X + 2, NotificationInline.Position.Y + 2)
            --
            NotificationOutlineBorder.Size = Vector2.new(NotificationOutline.Size.X - 2, NotificationOutline.Size.Y - 2)
            NotificationOutlineBorder.Position = Vector2.new(NotificationOutline.Position.X + 1, NotificationOutline.Position.Y + 1)
            --
            NotificationLeftline.Size = Vector2.new(2, NotificationOutline.Size.Y)
            --
            NotificationTopline.Size = Vector2.new(NotificationOutline.Size.X, 1)
            --
            NotificationImage.Size = NotificationOutline.Size
            NotificationImage.Position = NotificationOutline.Position
            --
            task.spawn(function()
                for Index = -100, 0, 2 do
                    pcall(function()
                        NotificationInline.Position = Vector2.new(Index, (Notification * 25) + 100)
                        NotificationOutline.Position = Vector2.new(NotificationInline.Position.X + 2, NotificationInline.Position.Y + 2)
                        NotificationOutlineBorder.Position = Vector2.new(NotificationOutline.Position.X + 2, NotificationOutline.Position.Y + 2)
                        NotificationText.Position = Vector2.new(NotificationOutline.Position.X + 6, NotificationOutline.Position.Y + 3)
                        NotificationTopline.Position = Vector2.new(NotificationOutline.Position.X, NotificationOutline.Position.Y)
                        NotificationImage.Position = NotificationOutline.Position
                        NotificationLeftline.Position = Vector2.new(NotificationOutline.Position.X, NotificationOutline.Position.Y)
                    end)
                    task.wait()
                end
            end)
            --
            Utility.AddConnection(Library.Communication.Event, function(Type)
                if Type == "UpdateNotification" then
                    Notification -= 1
                    pcall(function()
                        NotificationInline.Size = Vector2.new(Index, (Notification * 25) + 100)
                        NotificationOutline.Position = Vector2.new(NotificationInline.Position.X + 2, NotificationInline.Position.Y + 2)
                        NotificationText.Position = Vector2.new(NotificationOutline.Position.X + 6, NotificationOutline.Position.Y + 3)
                        NotificationTopline.Position = Vector2.new(NotificationOutline.Position.X, NotificationOutline.Position.Y)
                        NotificationImage.Position = NotificationOutline.Position
                        NotificationLeftline.Position = Vector2.new(NotificationOutline.Position.X, NotificationOutline.Position.Y)
                    end)
                end
            end)
            --
            Window.Notification += 1
            --
            task.spawn(function()
                task.wait(Duration)
                --
                pcall(function()
                    Utility.RemoveDrawing(NotificationInline, Library.Ignores)
                    Utility.RemoveDrawing(NotificationLeftline, Library.Ignores)
                    Utility.RemoveDrawing(NotificationOutline, Library.Ignores)
                    Utility.RemoveDrawing(NotificationOutlineBorder, Library.Ignores)
                    Utility.RemoveDrawing(NotificationText, Library.Ignores)
                    Utility.RemoveDrawing(NotificationTopline, Library.Ignores)
                    Utility.RemoveDrawing(NotificationImage, Library.Ignores)
                end)
                --
                Library.Communication:Fire("UpdateNotification")
                --
                Window.Notification -= 1
            end)
        end
        --
        function Window:RefreshPages()
            for Index, Value in pairs(Window.Tabs) do
                Value:Resize(Index)
            end
        end
        --
        function Window:RestoreTabContent(Tab)
            for _, d in pairs(Tab["Render"] or {}) do
                if typeof(d.Position) == "Vector2" then
                    local base = Window.ContentBase[d]
                    if base then
                        if d.Position.Y ~= base.Y then
                            d.Position = Vector2.new(d.Position.X, base.Y)
                        end
                        if base.H and typeof(d.Size) == "Vector2" and d.Size.Y ~= base.H then
                            d.Size = Vector2.new(d.Size.X, base.H)
                        end
                        if d.Visible and d.Visible ~= base.Visible then
                            d.Visible = base.Visible
                        end
                    end
                end
            end
        end
        function Window:ApplyContentScroll(Tab)
            local top = SecondBorderOutline.Position.Y
            local bottom = top + SecondBorderOutline.Size.Y
            local maxBottom = top
            local firstY = math.huge
            for _, d in pairs(Tab["Render"] or {}) do
                local base = Window.ContentBase[d]
                if base and base.Y < firstY then firstY = base.Y end
            end
            if Window.ContentScroll <= 0 and firstY ~= math.huge and math.abs(firstY - (top + 6)) > 12 then
                local shift = top + 6 - firstY
                for _, d in pairs(Tab["Render"] or {}) do
                    local base = Window.ContentBase[d]
                    if base then base.Y = base.Y + shift end
                end
            end
            for _, d in pairs(Tab["Render"] or {}) do
                local base = Window.ContentBase[d]
                if base and base.Y > maxBottom then
                    maxBottom = base.Y + (base.H or 16)
                end
            end
            local maxScroll = math.max(0, maxBottom - bottom + 18)
            if maxScroll ~= maxScroll then maxScroll = 0 end
            local scrollTarget = Window.ContentScrollTarget
            if scrollTarget ~= scrollTarget then scrollTarget = 0 end
            if scrollTarget < 0 then scrollTarget = 0 elseif scrollTarget > maxScroll then scrollTarget = maxScroll end
            Window.ContentScrollTarget = scrollTarget
            local scrollNow = Window.ContentScroll
            if scrollNow ~= scrollNow then scrollNow = 0 end
            if scrollNow < 0 then scrollNow = 0 elseif scrollNow > maxScroll then scrollNow = maxScroll end
            Window.ContentScroll = scrollNow
            for _, d in pairs(Tab["Render"] or {}) do
                if typeof(d.Position) == "Vector2" and not Window.NonContent[d] then
                    local base = Window.ContentBase[d]
                    if not base then
                        base = {
                            Y = d.Position.Y + Window.ContentScroll,
                            Visible = d.Visible,
                            H = (typeof(d.Size) == "Vector2" and d.Size.Y) or nil,
                        }
                        Window.ContentBase[d] = base
                    end
                    local y = base.Y - Window.ContentScroll
                    if d.Position.Y ~= y then
                        d.Position = Vector2.new(d.Position.X, y)
                    end
                    if Tab.SectionBounds and Tab.SectionBounds[d] then
                        local h = base.H or (typeof(d.Size) == "Vector2" and d.Size.Y) or 16
                        local clipTop = math.max(y, top)
                        local clipBottom = math.min(y + h, bottom)
                        if clipBottom <= clipTop then
                            if d.Visible then d.Visible = false end
                        else
                            if d.Position.Y ~= clipTop then
                                d.Position = Vector2.new(d.Position.X, clipTop)
                            end
                            if typeof(d.Size) == "Vector2" and d.Size.Y ~= clipBottom - clipTop then
                                d.Size = Vector2.new(d.Size.X, clipBottom - clipTop)
                            end
                            if not d.Visible then d.Visible = true end
                        end
                    else
                        local popup = Window.PopupDrawings and Window.PopupDrawings[d]
                        local vis = (y >= top) and (y < bottom) and (not popup or popup.Get())
                        if d.Visible ~= vis then d.Visible = vis end
                    end
                end
            end
        end
        Library._onVisible = function()
            local selected = Window.Tabs[Window.SelectedTab + 1]
            if selected then
                Window:ApplyContentScroll(selected)
            end
        end
        function Window:SwitchTab(Tab)
            local prev = self.Tabs[self.SelectedTab + 1]
            if prev and prev ~= Tab and next(Window.PristineLayout) then
                local sx, sy = Window.ResizeScale.x, Window.ResizeScale.y
                local fx, fy = WindowFrame.Position.X, WindowFrame.Position.Y
                local prevSet = {}
                for _, d in pairs(prev["Render"] or {}) do prevSet[d] = true end
                for d, b in pairs(Window.PristineLayout) do
                    if prevSet[d] and typeof(d.Position) == "Vector2" then
                        local nx, ny = fx + b.x * sx, fy + b.y * sy
                        if d.Position.X ~= nx or d.Position.Y ~= ny then
                            d.Position = Vector2.new(nx, ny)
                        end
                        if not Window.DynamicSize[d] then
                            if b.sx > 0 then
                                local sh = b.sy * sy
                                if b.sy > 0 and sh < 1 then sh = 1 end
                                local sw = b.sx * sx
                                if d.Size.X ~= sw or d.Size.Y ~= sh then
                                    d.Size = Vector2.new(sw, sh)
                                end
                            elseif b.fs then
                                if d.Size ~= b.fs then
                                    d.Size = b.fs
                                end
                            end
                        end
                    end
                end
            end
            if not Window.ContentBaseReady then
                Window.ContentBaseReady = true
                local scrollBase = Window.ContentScroll or 0
                if scrollBase ~= scrollBase then scrollBase = 0 end
                for Index, Value in pairs(self.Tabs) do
                    for _, Render in pairs(Value["Render"] or {}) do
                        if typeof(Render.Position) == "Vector2" and not Window.ContentBase[Render] then
                            Window.ContentBase[Render] = {
                                Y = Render.Position.Y + scrollBase,
                                Visible = true,
                                H = (typeof(Render.Size) == "Vector2" and Render.Size.Y) or nil,
                            }
                        end
                    end
                end
            end
            for Index, Value in pairs(self.Tabs) do
                Value["TabTitle"].Color = Library.Theme.TextInactive
                Value["TabOutline"].Color = Library.Theme.DarkContrast
            end
            if not Window._tabsPrimed then
                Window._tabsPrimed = true
                for Index, Value in pairs(self.Tabs) do
                    if Value ~= Tab then
                        for _, Render in pairs(Value["Render"]) do
                            if Render.Visible then
                                Render.Visible = false
                            end
                        end
                    end
                end
            elseif prev and prev ~= Tab then
                for _, Render in pairs(prev["Render"]) do
                    if Render.Visible then
                        Render.Visible = false
                    end
                end
            end

            Tab["TabOutline"].Color = Library.Theme.LightContrast
            Tab["TabTitle"].Color = Library.Theme.Text

            Window.SelectedTab = Tab.CurrentTab
            Window.ContentScroll = 0
            Window.ContentScrollTarget = 0
            Window._doTabFix = true
            Window:RefreshTabs()

            Window:RestoreTabContent(Tab)
            for _, Render in pairs(Tab["Render"]) do
                if Window.NonContent[Render] and not Render.Visible then
                    Render.Visible = true
                end
            end
            for _, popup in ipairs(Window.Popups) do
                local show = popup.Tab == Tab and popup.Get()
                for _, d in ipairs(popup.Drawings) do
                    if d.Visible ~= show then
                        d.Visible = show
                    end
                end
            end
            Window:ApplyContentScroll(Tab)
        end
        --
        function Window:Tab(Title)
            local Tab = {
                Visible = {},
                SectionAxis = {0, 0},
                Sections = {},
                SectionHeaders = {},
                SectionBounds = {},
                Dropdowns = {
                    ["Left"] = {}, 
                    ["Right"] = {}
                },
                CurrentTab = #self.Tabs
            }
            --
            local TabInline = Utility.AddDrawing("Square", {
                Position = Vector2.new(SecondBorderInline.Position.X, SecondBorderOutline.Position.Y - 20),
                Size = Vector2.new(0, 20),
                Thickness = 0,
                Color = Library.Theme.Inline,
                Visible = true,
                Filled = true
            })
            --
            local TabOutline = Utility.AddDrawing("Square", {
                Size = Vector2.new(TabInline.Size.X - 2, TabInline.Size.Y - 2),
                Position = Vector2.new(TabInline.Position.X + 1, TabInline.Position.Y + 1),
                Thickness = 0,
                Color = Library.Theme.DarkContrast, --Library.Theme.Outline,
                Visible = true,
                Filled = true
            })
            --
            local TabTitle = Utility.AddDrawing("Text", {
                Text = Title,
                Center = true,
                Outline = false,
                Font = Library.Theme.Font,
                Size = Library.Theme.TextSize,
                Color = Library.Theme.Text,
                Visible = true,
                ZIndex = 2
            })
            --
            Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                if Type == "DarkContrast" and Window.SelectedTab == Tab.CurrentTab then
                    TabOutline.Color = Color
                elseif Type == "LightContrast" and Window.SelectedTab ~= Tab.CurrentTab then
                    TabOutline.Color = Color
                elseif Type == "Text" or Type == "TextInactive" then
                    TabTitle.Color = Window.SelectedTab == Tab.CurrentTab and Library.Theme.Text or Library.Theme.TextInactive
                elseif Type == "Inline" then
                    TabInline.Color = Color
                end
            end)
            --
            function Tab:Install()
                local w = ((typeof(TabTitle.TextBounds) == "Vector2" and TabTitle.TextBounds.X) or (#Title * 8)) + 30
                TabInline.Size = Vector2.new(w, 20)
                TabOutline.Size = Vector2.new(w - 2, TabInline.Size.Y - 2)
                local btn = {Inline = TabInline, Outline = TabOutline, Title = TabTitle, CurrentTab = Tab.CurrentTab, W = w}
                Window.TabButtons[#Window.TabButtons + 1] = btn
                Tab._btn = btn
                if Window.LastTab == nil then
                    Window.SelectedTab = Tab.CurrentTab
                end
                Window:RefreshTabs()
            end
            --
            function Tab:RemoveDrawing(Instance)
                local SpecificDrawing = 0
                for Index, Value in pairs(Tab["Render"]) do 
                    if Value == Instance then
                        SpecificDrawing = Index
                    end
                end
                table.remove(Tab["Render"], table.find(Tab["Render"], Tab["Render"][SpecificDrawing]))
                --
                local SpecificDrawing2 = 0
                for Index, Value in pairs(Library.Drawings) do 
                    if Value[1] == Instance then
                        if Value[1] then
                            Value[1]:Remove()
                        end
                        if Value[2] then
                            Value[2] = nil
                        end
                        SpecificDrawing2 = Index
                    end
                end
                table.remove(Library.Drawings, table.find(Library.Drawings, Library.Drawings[SpecificDrawing2]))
            end
            --
            function Tab:Section(Title, Side)
                local Section = {
                    ContentAxis = 0
                }
                --
                local AxisX = Side == "Left" and SecondBorderOutline.Position.X + 6 or SecondBorderOutline.Position.X + ((SecondBorderOutline.Size.X / 2) - 10) + 12
                local SectionInline = Utility.AddDrawing("Square", {
                    Position = Vector2.new(AxisX, (Tab.SectionAxis[Side == "Left" and 1 or 2] == 0 and TabOutline.Position.Y + TabOutline.Size.Y + 6 or 6 + Tab.SectionAxis[Side == "Left" and 1 or 2])),
                    Size = Vector2.new((SecondBorderOutline.Size.X / 2) - 8, 24),
                    Thickness = 0,
                    Color = Library.Theme.Inline,
                    Visible = true,
                    Filled = true
                })
                --
                local SectionOutline = Utility.AddDrawing("Square", {
                    Size = Vector2.new(SectionInline.Size.X - 2, SectionInline.Size.Y - 2),
                    Position = Vector2.new(SectionInline.Position.X + 1, SectionInline.Position.Y + 1),
                    Thickness = 0,
                    Color = Library.Theme.DarkContrast, --Library.Theme.Outline,
                    Visible = true,
                    Filled = true
                })
                --
                local SectionTopline = Utility.AddDrawing("Square", {
                    Size = Vector2.new(SectionOutline.Size.X, 1),
                    Position = Vector2.new(SectionOutline.Position.X, SectionOutline.Position.Y),
                    Thickness = 0,
                    Color = Library.Theme.Accent[1],
                    Visible = true,
                    Filled = true
                })
                --
                local SectionTitle = Utility.AddDrawing("Text", {
                    Text = Title,
                    Position = Vector2.new(SectionOutline.Position.X + 4, SectionOutline.Position.Y + 4),
                    Center = false,
                    Outline = false,
                    Font = Library.Theme.Font,
                    Size = Library.Theme.TextSize,
                    Color = Library.Theme.Text,
                    Visible = true,
                    ZIndex = 2
                })
                --
                Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                    if Type == "Accent" then
                        SectionTopline.Color = Color
                    elseif Type == "DarkContrast" then
                        SectionOutline.Color = Color
                    elseif Type == "Text" then
                        SectionTitle.Color = Color
                    elseif Type == "Inline" then
                        SectionInline.Color = Color
                    end
                end)
                --
                function Section:UpdateSizeY(SizeY)
                    SectionInline.Size = Vector2.new(SectionInline.Size.X, SizeY + 10)

                    SectionOutline.Size = Vector2.new(SectionInline.Size.X - 2, SectionInline.Size.Y - 2)
                    SectionOutline.Position = Vector2.new(SectionInline.Position.X + 1, SectionInline.Position.Y + 1)
                end
                --
                Tab.SectionAxis = {
                    Side == "Left" and SectionInline.Position.Y + SectionInline.Size.Y or Tab.SectionAxis[1], 
                    Side == "Right" and SectionInline.Position.Y + SectionInline.Size.Y or Tab.SectionAxis[2]
                }
                --
                Tab.SectionBounds[SectionInline] = true
                Tab.SectionBounds[SectionOutline] = true
                do local _r = SectionInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                do local _r = SectionOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                do local _r = SectionTopline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                Tab.SectionHeaders[SectionTitle] = true
                do local _r = SectionTitle; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                --
                function Section:Toggle(Options)
                    local Toggle = {
                        Axis = Section.ContentAxis,
                        Toggled = Options.State,
                        Drop = false,
                        Callback = typeof(Options.Callback) == "function" and Options.Callback or function() end
                    }
                    --
                    Options.Flag = Options.Flag or "AWGWJIjgAWJIGIJAWG"
                    Library.Flags[Options.Flag] = false
                    --
                    local ToggleInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new(SectionInline.Position.X + 8, SectionInline.Position.Y + 23 + Toggle.Axis),
                        Size = Vector2.new(13, 13),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local ToggleOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(ToggleInline.Size.X - 2, ToggleInline.Size.Y - 2),
                        Position = Vector2.new(ToggleInline.Position.X + 1, ToggleInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local ToggleHitbox = Utility.AddDrawing("Square", {
                        Size = Vector2.new(SectionOutline.Size.X - 60, ToggleInline.Size.Y - 2),
                        Position = Vector2.new(ToggleInline.Position.X + 1, ToggleInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.Hitbox, --Library.Theme.Outline,
                        Transparency = 0,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local ToggleGradient = Utility.AddDrawing("Image", {
                        Size = Vector2.new(ToggleInline.Size.X - 2, ToggleInline.Size.Y - 2),
                        Position = Vector2.new(ToggleInline.Position.X + 1, ToggleInline.Position.Y + 1),
                        Data = Library.Theme.Gradient,
                        Transparency = 0.5,
                        Visible = true
                    })
                    --
                    local ToggleTitle = Utility.AddDrawing("Text", {
                        Text = Options.Title,
                        Position = Vector2.new(ToggleInline.Position.X + ToggleInline.Size.X + 8, ToggleInline.Position.Y),
                        Center = false,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Options.Type ~= nil and Options.Type == "Dangerous" and Library.Theme.Accent[1] or Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    function Toggle:Set(State)
                        Toggle.Toggled = State
                        ToggleOutline.Color = Toggle.Toggled and Library.Theme.Accent[1] or Library.Theme.DarkContrast
                        Library.Flags[Options.Flag] = Toggle.Toggled
                        Toggle.Callback(Toggle.Toggled)
                    end
                    --
                    Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                        
                        for Index, Value in pairs(Tab.Dropdowns[Side]) do
                            if Value then
                                return
                            end
                        end
                        if Input.UserInputType == Enum.UserInputType.MouseButton1 and Utility.OnMouse(ToggleHitbox) then
                            Toggle.Toggled = not Toggle.Toggled
                            Toggle:Set(Toggle.Toggled)
                        end
                    end)
                    --
                    Utility.AddConnection(UserInput.InputChanged, function(Input, Useless)
                        if Input.UserInputType == Enum.UserInputType.MouseMovement then
                            if Utility.OnMouse(ToggleHitbox) then
                                ToggleInline.Color = Library.Theme.Accent[1]
                            else
                                ToggleInline.Color = Library.Theme.Inline
                            end
                        end
                    end)
                    --
                    Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                        if Type == "Accent" and Toggle.Toggled then
                            ToggleOutline.Color = Color
                            if Options.Type == "Dangerous" then
                                ToggleTitle.Color = Color
                            end
                        elseif Type == "LightContrast" and not Toggle.Toggled then
                            ToggleOutline.Color = Color
                        elseif Type == "Text" then
                            ToggleTitle.Color = Color
                        elseif Type == "Inline" then
                            ToggleInline.Color = Color
                        end
                    end)
                    --
                    Section.ContentAxis = Section.ContentAxis + ToggleOutline.Size.Y + 8
                    Tab.SectionAxis = {
                        Side == "Left" and Tab.SectionAxis[1] + ToggleOutline.Size.Y + 8 or Tab.SectionAxis[1], 
                        Side == "Right" and Tab.SectionAxis[2] + ToggleOutline.Size.Y + 8 or Tab.SectionAxis[2]
                    }
                    --
                    self:UpdateSizeY(Section.ContentAxis + ToggleOutline.Size.Y)
                    --
                    do local _r = ToggleInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = ToggleOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = ToggleTitle; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = ToggleGradient; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = ToggleHitbox; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    --
                    function Toggle:Colorpicker(Options)
                        local Colorpicker = {
                            Axis = Section.ContentAxis,
                            Color = Options.Color,
                            HexColor = Options.Color:ToHex(),
                            Dropped = false,
                            Offsets = {
                                X = 0,
                                Y = 0
                            },
                            Colors = {
                                HSV = {1, 1, 1}
                            },
                            SaturationDragging = false,
                            HueDragging = false,
                            Decimals = 50,
                            Rainbow = false,
                            Flag = Options.Flag,
                            Callback = typeof(Options.Callback) == "function" and Options.Callback or function() end
                        }
                        --
                        Colorpicker.Flag = Colorpicker.Flag or "AWIJGHUIWGHuAW"
                        Library.Flags[Colorpicker.Flag] = Colorpicker.HexColor
                        --
                        local H, S, V = Colorpicker.Color:ToHSV()
                        Colorpicker.Colors.HSV[1] = H
                        Colorpicker.Colors.HSV[2] = S
                        Colorpicker.Colors.HSV[3] = V
                        --
                        local ColorpickerInline = Utility.AddDrawing("Square", {
                            Position = Vector2.new((SectionInline.Position.X + SectionInline.Size.X) - 38, ToggleInline.Position.Y + 1),
                            Size = Vector2.new(30, 12),
                            Thickness = 0,
                            Color = Library.Theme.Inline,
                            Visible = true,
                            Filled = true
                        })
                        --
                        local ColorpickerOutline = Utility.AddDrawing("Square", {
                            Size = Vector2.new(ColorpickerInline.Size.X - 2, ColorpickerInline.Size.Y - 2),
                            Position = Vector2.new(ColorpickerInline.Position.X + 1, ColorpickerInline.Position.Y + 1),
                            Thickness = 0,
                            Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true
                        })
                        --
                        local ColorpickerBase = Utility.AddDrawing("Square", {
                            Size = Vector2.new(ColorpickerInline.Size.X - 2, ColorpickerInline.Size.Y - 2),
                            Position = Vector2.new(ColorpickerInline.Position.X + 1, ColorpickerInline.Position.Y + 1),
                            Thickness = 0,
                            Color = Colorpicker.Color, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true
                        })
                        --
                        local ColorpickerGradient = Utility.AddDrawing("Image", {
                            Size = Vector2.new(ColorpickerInline.Size.X - 2, ColorpickerInline.Size.Y - 2),
                            Position = Vector2.new(ColorpickerInline.Position.X + 1, ColorpickerInline.Position.Y + 1),
                            Data = Library.Theme.Gradient,
                            Transparency = 0.5,
                            Visible = true
                        })
                        --
                        local InternalInline = Utility.AddDrawing("Square", {
                            Position = Vector2.new((ColorpickerInline.Position.X - 225) + ColorpickerInline.Size.X, ToggleInline.Position.Y + 18),
                            Size = Vector2.new(225, 250),
                            Thickness = 0,
                            Color = Library.Theme.Inline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local InternalOutline = Utility.AddDrawing("Square", {
                            Size = Vector2.new(InternalInline.Size.X - 2, InternalInline.Size.Y - 2),
                            Position = Vector2.new(InternalInline.Position.X + 1, InternalInline.Position.Y + 1),
                            Thickness = 0,
                            Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local InternalTopline = Utility.AddDrawing("Square", {
                            Size = Vector2.new(InternalOutline.Size.X, 1),
                            Position = Vector2.new(InternalOutline.Position.X, InternalOutline.Position.Y),
                            Thickness = 0,
                            Color = Library.Theme.Accent[1],
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                            if Type == "Accent" then
                                InternalTopline.Color = Color
                            end
                        end)
                        --
                        local InternalTitle = Utility.AddDrawing("Text", {
                            Text = ToggleTitle.Text,
                            Position = Vector2.new(InternalOutline.Position.X + 8, InternalOutline.Position.Y + 6),
                            Center = false,
                            Outline = false,
                            Font = Library.Theme.Font,
                            Size = Library.Theme.TextSize,
                            Color = Library.Theme.Text,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        local InternalBaseInline = Utility.AddDrawing("Square", {
                            Position = Vector2.new(InternalOutline.Position.X + 8, InternalOutline.Position.Y + 25),
                            Size = Vector2.new(192, 192),
                            Thickness = 0,
                            Color = Library.Theme.Inline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local InternalBase = Utility.AddDrawing("Square", {
                            Size = Vector2.new(192 - 4, 192 - 4),
                            Position = Vector2.new(InternalBaseInline.Position.X + 2, InternalBaseInline.Position.Y + 2),
                            Thickness = 0,
                            Color = Options.Color, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local InternalSaturation = Utility.AddDrawing("Image", {
                            Size = Vector2.new(196 - 2, 196 - 2),
                            Position = Vector2.new(InternalOutline.Position.X + 8 + 1, InternalOutline.Position.Y + 25 + 1),
                            Data = Library.Theme.Saturation,
                            Transparency = 1,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        local InternalHueInline = Utility.AddDrawing("Square", {
                            Position = Vector2.new(InternalOutline.Position.X + InternalBase.Size.X + 14, InternalOutline.Position.Y + 26),
                            Size = Vector2.new(16, 196),
                            Thickness = 0,
                            Color = Library.Theme.Inline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local InternalHue = Utility.AddDrawing("Image", {
                            Size = Vector2.new(InternalHueInline.Size.X - 2, InternalHueInline.Size.Y - 2),
                            Position = Vector2.new(InternalHueInline.Position.X + 1, InternalHueInline.Position.Y + 1),
                            Data = Library.Theme.Hue,
                            Transparency = 1,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        local InternalOutlineHuePicker = Utility.AddDrawing("Square", {
                            Position = Vector2.new(InternalOutline.Position.X + InternalBase.Size.X + 12, InternalOutline.Position.Y + 26),
                            Size = Vector2.new(InternalHueInline.Size.X + 2, 6),
                            Thickness = 2,
                            Color = Library.Theme.Outline,
                            Visible = true,
                            Filled = false,
                            ZIndex = 3
                        })
                        --
                        local InternalHuePicker = Utility.AddDrawing("Square", {
                            Position = Vector2.new(InternalOutlineHuePicker.Position.X + 1, InternalOutlineHuePicker.Position.Y + 1),
                            Size = Vector2.new(InternalOutlineHuePicker.Size.X - 2, InternalOutlineHuePicker.Size.Y - 2),
                            Thickness = 2,
                            Color = Library.Theme.Text,
                            Visible = true,
                            Filled = false,
                            ZIndex = 3
                        })
                        --
                        local Cursor = Utility.AddDrawing("Image", {
                            Size = Vector2.new(6, 6),
                            Data = Library.Theme.SaturationCursor,
                            Transparency = 1,
                            Visible = true,
                            ZIndex = 6
                        })
                        --
                        local InternalInlineHex = Utility.AddDrawing("Square", {
                            Size = Vector2.new(80 - 2, 18 - 2),
                            Position = Vector2.new(InternalOutline.Position.X + 8 + 1, InternalOutline.Position.Y + InternalSaturation.Size.Y + 30 + 1),
                            Thickness = 0,
                            Color = Library.Theme.Inline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local InternalOutlineHex = Utility.AddDrawing("Square", {
                            Size = Vector2.new(InternalInlineHex.Size.X - 2, InternalInlineHex.Size.Y - 2),
                            Position = Vector2.new(InternalInlineHex.Position.X + 1, InternalInlineHex.Position.Y + 1),
                            Thickness = 0,
                            Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local InternalHex = Utility.AddDrawing("Text", {
                            Text = ("#%s"):format(tostring(Colorpicker.HexColor)),
                            Position = Vector2.new(InternalOutlineHex.Position.X + (InternalOutlineHex.Size.X / 2), InternalOutlineHex.Position.Y),
                            Center = true,
                            Outline = false,
                            Font = Library.Theme.Font,
                            Size = Library.Theme.TextSize,
                            Color = Library.Theme.Text,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        local InternalInlineRGB = Utility.AddDrawing("Square", {
                            Size = Vector2.new(130 - 2, 18 - 2),
                            Position = Vector2.new(InternalOutline.Position.X + 90 + 1, InternalOutline.Position.Y + InternalSaturation.Size.Y + 30 + 1),
                            Thickness = 0,
                            Color = Library.Theme.Inline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local InternalOutlineRGB = Utility.AddDrawing("Square", {
                            Size = Vector2.new(InternalInlineRGB.Size.X - 2, InternalInlineRGB.Size.Y - 2),
                            Position = Vector2.new(InternalInlineRGB.Position.X + 1, InternalInlineRGB.Position.Y + 1),
                            Thickness = 0,
                            Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local InternalRGB = Utility.AddDrawing("Text", {
                            Text = ("%s, %s, %s"):format(math.floor(Colorpicker.Color.R * 255), math.floor(Colorpicker.Color.G * 255), math.floor(Colorpicker.Color.B * 255)),
                            Position = Vector2.new(InternalOutlineRGB.Position.X + (InternalOutlineRGB.Size.X / 2), InternalOutlineRGB.Position.Y),
                            Center = true,
                            Outline = false,
                            Font = Library.Theme.Font,
                            Size = Library.Theme.TextSize,
                            Color = Library.Theme.Text,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        local InternalInlineRainbow = Utility.AddDrawing("Square", {
                            Size = Vector2.new(100 - 2, 18 - 2),
                            Position = Vector2.new((InternalOutline.Position.X + InternalOutline.Size.X) - 100 - 2 + 1, InternalOutline.Position.Y + 4 + 1),
                            Thickness = 0,
                            Color = Library.Theme.Inline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local InternalOutlineRainbow = Utility.AddDrawing("Square", {
                            Size = Vector2.new(InternalInlineRainbow.Size.X - 2, InternalInlineRainbow.Size.Y - 2),
                            Position = Vector2.new(InternalInlineRainbow.Position.X + 1, InternalInlineRainbow.Position.Y + 1),
                            Thickness = 0,
                            Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local InternalRainbow = Utility.AddDrawing("Text", {
                            Text = "Rainbow",
                            Position = Vector2.new(InternalOutlineRainbow.Position.X + (InternalOutlineRainbow.Size.X / 2), InternalOutlineRainbow.Position.Y),
                            Center = true,
                            Outline = false,
                            Font = Library.Theme.Font,
                            Size = Library.Theme.TextSize,
                            Color = Library.Theme.Text,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        function Colorpicker:Drop(State)
                            InternalInline.Visible = State
                            InternalOutline.Visible = State
                            InternalTitle.Visible = State
                            InternalBaseInline.Visible = State
                            InternalBase.Visible = State
                            InternalSaturation.Visible = State
                            InternalHueInline.Visible = State
                            InternalHue.Visible = State
                            InternalOutlineHex.Visible = State
                            InternalInlineHex.Visible = State
                            InternalHex.Visible = State
                            InternalInlineRGB.Visible = State
                            InternalOutlineRGB.Visible = State
                            InternalRGB.Visible = State
                            InternalInlineRainbow.Visible = State
                            InternalOutlineRainbow.Visible = State
                            InternalRainbow.Visible = State
                            InternalTopline.Visible = State
                            Cursor.Visible = State
                            InternalOutlineHuePicker.Visible = State
                            InternalHuePicker.Visible = State
                            Tab.Dropdowns[Side][ToggleTitle.Text] = State
                        end
                        --
                        Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                            if Type == "Accent" then
                                
                            elseif Type == "LightContrast" then
                                
                            elseif Type == "Text" then
                                InternalTitle.Color = Color
                            elseif Type == "Inline" then
                                InternalInline.Color = Color
                                InternalBaseInline.Color = Color
                                InternalHueInline.Color = Color
                                InternalInlineHex.Color = Color
                            elseif Type == "Outline" then
                                InternalOutline.Color = Color
                                InternalOutlineHex.Color = Color
                                InternalInline.Color = Color
                            end
                        end)
                        --
                        Colorpicker.Offsets.X = InternalBase.Position.X
                        Colorpicker.Offsets.Y = InternalBase.Position.Y
                        --
                        function Colorpicker:SetHue(Options)
                            local Percent = Options.Percent or Options.Value
        
                            Colorpicker.Colors.HSV[1] = Options.Value

                            local HSVColor = Color3.fromHSV(Colorpicker.Colors.HSV[1], Colorpicker.Colors.HSV[2], Colorpicker.Colors.HSV[3])
                            
                            InternalOutlineHuePicker.Position = Vector2.new(InternalOutline.Position.X + InternalBase.Size.X + 12, InternalHue.Position.Y + (InternalHue.Size.Y * Percent) - 4)
                            InternalHuePicker.Position = Vector2.new(InternalOutlineHuePicker.Position.X + 1, InternalOutlineHuePicker.Position.Y + 1)

                            InternalBase.Color = Color3.fromHSV(Colorpicker.Colors.HSV[1], 1, 1)

                            InternalHex.Text = ("#%s"):format(tostring(HSVColor:ToHex()))
                            
                            local CalculateRGB = Color3.fromRGB(math.floor((HSVColor.R * 255)), math.floor((HSVColor.G * 255)), math.floor((HSVColor.B * 255)))
                            InternalRGB.Text = ("%s, %s, %s"):format(math.floor(CalculateRGB.R * 255), math.floor(CalculateRGB.G * 255), math.floor(CalculateRGB.B * 255))

                            ColorpickerBase.Color = HSVColor

                            if not Options.Visual then
                                Library.Flags[Colorpicker.Flag] = HSVColor
                                Colorpicker.Callback(HSVColor)
                            end
                        end
                        --
                        function Colorpicker:RefreshHue()
                            local PercentHue = math.clamp((UserInput:GetMouseLocation().Y - InternalHue.Position.Y) / (InternalHue.Size.Y), 0, 1)
                            local ValueHue = math.floor((0 + (1 - 0) * PercentHue) * Colorpicker.Decimals) / Colorpicker.Decimals
                            ValueHue = math.clamp(ValueHue, 0, 1)
                            self:SetHue({
                                Value = ValueHue, 
                                Percent = PercentHue
                            })
                        end
                        --
                        function Colorpicker:SetSaturationX(Options)
                            local PercentX = Options.Percent or Options.Value

                            local HSVColor = Color3.fromHSV(Colorpicker.Colors.HSV[1], Colorpicker.Colors.HSV[2], Colorpicker.Colors.HSV[3])
                            Colorpicker.Colors.HSV[2] = Options.Value

                            Cursor.Position = Vector2.new(InternalBase.Position.X + (InternalBase.Size.X * PercentX) - 4, Colorpicker.Offsets.Y)
                            Colorpicker.Offsets.X = Cursor.Position.X

                            InternalHex.Text = ("#%s"):format(tostring(HSVColor:ToHex()))

                            local CalculateRGB = Color3.fromRGB(math.floor((HSVColor.R * 255)), math.floor((HSVColor.G * 255)), math.floor((HSVColor.B * 255)))
                            InternalRGB.Text = ("%s, %s, %s"):format(math.floor(CalculateRGB.R * 255), math.floor(CalculateRGB.G * 255), math.floor(CalculateRGB.B * 255))

                            ColorpickerBase.Color = HSVColor

                            if not Options.Visual then
                                Library.Flags[Colorpicker.Flag] = HSVColor
                                Colorpicker.Callback(HSVColor)
                            end
                        end
                        --
                        function Colorpicker:SetSaturationY(Options)
                            local PercentY = Options.Percent or 1 - Options.Value

                            local HSVColor = Color3.fromHSV(Colorpicker.Colors.HSV[1], Colorpicker.Colors.HSV[2], Colorpicker.Colors.HSV[3])
                            Colorpicker.Colors.HSV[3] = Options.Value
        
                            Cursor.Position = Vector2.new(Colorpicker.Offsets.X, InternalBase.Position.Y + (InternalBase.Size.Y * PercentY) - 4)
                            Colorpicker.Offsets.Y = Cursor.Position.Y

                            InternalHex.Text = ("#%s"):format(tostring(HSVColor:ToHex()))

                            local CalculateRGB = Color3.fromRGB(math.floor((HSVColor.R * 255)), math.floor((HSVColor.G * 255)), math.floor((HSVColor.B * 255)))
                            InternalRGB.Text = ("%s, %s, %s"):format(math.floor(CalculateRGB.R * 255), math.floor(CalculateRGB.G * 255), math.floor(CalculateRGB.B * 255))

                            ColorpickerBase.Color = HSVColor

                            if not Options.Visual then
                                Library.Flags[Colorpicker.Flag] = HSVColor
                                Colorpicker.Callback(HSVColor)
                            end
                        end
                        --
                        function Colorpicker:RefreshSaturation()
                            local PercentX = math.clamp((UserInput:GetMouseLocation().X - InternalSaturation.Position.X) / (InternalSaturation.Size.X), 0, 1)
                            local ValueX = math.floor((1 * PercentX) * Colorpicker.Decimals) / Colorpicker.Decimals
                            ValueX = math.clamp(ValueX, 0, 1)
                            self:SetSaturationX({
                                Value = ValueX, 
                                Percent = PercentX
                            })
                            --
                            local PercentY = math.clamp((UserInput:GetMouseLocation().Y - InternalSaturation.Position.Y) / (InternalSaturation.Size.Y), 0, 1)
                            local ValueY = 1 - math.floor((1 * PercentY) * Colorpicker.Decimals) / Colorpicker.Decimals
                            ValueY = math.clamp(ValueY, 0, 1)
                            self:SetSaturationY({
                                Value = ValueY, 
                                Percent = PercentY
                            })
                        end
                        --
                        Utility.AddConnection(UserInput.InputEnded, function(Input, Useless)
                            for Index, Value in pairs(Tab.Dropdowns[Side]) do
                                if Index ~= ToggleTitle.Text and Value then
                                    return
                                end
                            end
                            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                                Colorpicker.HueDragging = false
                                Colorpicker.SaturationDragging = false
                            end
                        end)
        
                        Utility.AddConnection(UserInput.InputChanged, function(Input, Useless)
                            if Input.UserInputType == Enum.UserInputType.MouseMovement then
                                for Index, Value in pairs(Tab.Dropdowns[Side]) do
                                    if Index ~= ToggleTitle.Text and Value then
                                        return
                                    end
                                end
                                if Colorpicker.HueDragging then
                                    Colorpicker:RefreshHue()
                                elseif Colorpicker.SaturationDragging then
                                    Colorpicker:RefreshSaturation()
                                end
                            end
                        end)
                        --
                        Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                                for Index, Value in pairs(Tab.Dropdowns[Side]) do
                                    if Index ~= ToggleTitle.Text and Value then
                                        return
                                    end
                                end
                                if Utility.OnMouse(ColorpickerInline) then
                                    Colorpicker.Dropped = not Colorpicker.Dropped
                                    Tab.Dropdowns[Side][ToggleTitle.Text] = Colorpicker.Dropped
                                    Colorpicker:Drop(Colorpicker.Dropped)
                                elseif Utility.OnMouse(InternalSaturation) then
                                    Colorpicker:RefreshSaturation()
                                    Colorpicker.SaturationDragging = true
                                elseif Utility.OnMouse(InternalHue) then
                                    Colorpicker:RefreshHue()
                                    Colorpicker.HueDragging = true
                                elseif Utility.OnMouse(InternalInlineRainbow) then
                                    Colorpicker.Rainbow = not Colorpicker.Rainbow
                                    InternalRainbow.Color = Colorpicker.Rainbow and Library.Theme.Accent[1] or Library.Theme.Text
                                    if not Colorpicker.Rainbow then
                                        Colorpicker:SetHue({Value = Colorpicker.Colors.HSV[1]})
                                        Colorpicker:SetSaturationX({Value = Colorpicker.Colors.HSV[2]})
                                        Colorpicker:SetSaturationY({Value = Colorpicker.Colors.HSV[3]})
                                    end
                                else
                                    Colorpicker.Dropped = false
                                    Tab.Dropdowns[Side][ToggleTitle.Text] = Colorpicker.Dropped
                                    Colorpicker:Drop(Colorpicker.Dropped)
                                end
                            end
                        end)
                        --
                        Utility.AddConnection(RunService.RenderStepped, function(Input, Useless)
                            if Colorpicker.Rainbow then
                                -- Colorpicker:SetHue({Value = tick() % 2 / 2, Visual = true})
                                -- Colorpicker:SetSaturationX({Value = 0.5, Visual = true})
                                -- Colorpicker:SetSaturationY({Value = 1, Visual = true})
                                Library.Flags[Colorpicker.Flag] = Color3.fromHSV(tick() % 2 / 2, 0.5, 1)
                                Colorpicker.Callback(Color3.fromHSV(tick() % 2 / 2, 0.5, 1))
                            end
                        end)
                        --
                        Colorpicker:SetHue({Value = Colorpicker.Colors.HSV[1]})
                        Colorpicker:SetSaturationX({Value = Colorpicker.Colors.HSV[2]})
                        Colorpicker:SetSaturationY({Value = Colorpicker.Colors.HSV[3]})
                        --
                        do local _r = ColorpickerInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                        do local _r = ColorpickerOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                        do local _r = ColorpickerBase; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                        do local _r = ColorpickerGradient; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                        --
                        Colorpicker:Drop(false)
                        --
                        return Colorpicker
                    end
                    --
                    function Toggle:Keybind(Options)
                        local Keybind = {
                            Axis = Section.ContentAxis,
                            Title = Options.Title or "LOL",
                            EnumType = Options.Key.EnumType == Enum.KeyCode and "KeyCode" or "UserInputType",
                            Key = Options.Key or Enum.UserInputType.MouseButton2,
                            StateType = Options.StateType or "Hold",
                            State = false,
                            Shorten = "",
                            Binding = false,
                            Dropped = false,
                            Callback = typeof(Options.Callback) == "function" and Options.Callback or function() end,
                            ShowRender = "",
                            AddN = false
                        }
                        --
                        local KeybindTitle = Utility.AddDrawing("Text", {
                            Text = Options.Title,
                            Position = Vector2.new(SectionInline.Position.X + 6, SectionInline.Position.Y + 23 + Keybind.Axis),
                            Center = false,
                            Outline = false,
                            Font = Library.Theme.Font,
                            Size = Library.Theme.TextSize,
                            Color = Library.Theme.Text,
                            Visible = true,
                            ZIndex = 2
                        })
                        --
                        Options.Flag = Options.Flag or "AWGWJIjgAWJIGIJAWG"
                        Library.Flags[Options.Flag] = Keybind.State
                        --
                        if Keybind.StateType == "Always" then
                            Keybind.Callback(Keybind.State, Keybind.Key)
                            Library.Flags[Options.Flag] = true
                        end
                        --
                        Keybind.Shorten = Library.Keys.Shortened[Keybind.Key.Name] or Keybind.Key.Name
                        --
                        Keybind.ShowRender = ("[%s] %s"):format(Keybind.Shorten, Options.Title)
                        --
                        local KeybindInline = Utility.AddDrawing("Square", {
                            Position = Vector2.new(SectionInline.Position.X + SectionInline.Size.X - 40 - 6, SectionInline.Position.Y + Keybind.Axis + 2),
                            Size = Vector2.new(40, 14),
                            Thickness = 0,
                            Color = Library.Theme.Inline,
                            Visible = true,
                            Filled = true
                        })
                        --
                        local KeybindOutline = Utility.AddDrawing("Square", {
                            Size = Vector2.new(KeybindInline.Size.X - 2, KeybindInline.Size.Y - 2),
                            Position = Vector2.new(KeybindInline.Position.X + 1, KeybindInline.Position.Y + 1),
                            Thickness = 0,
                            Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true
                        })
                        --
                        local KeybindGradient = Utility.AddDrawing("Image", {
                            Size = Vector2.new(KeybindInline.Size.X - 2, KeybindInline.Size.Y - 2),
                            Position = Vector2.new(KeybindInline.Position.X + 1, KeybindInline.Position.Y + 1),
                            Data = Library.Theme.Gradient,
                            Transparency = 1,
                            Visible = true
                        })
                        Utility.TagKeybind(KeybindInline, KeybindGradient, Options.Title, Keybind, Options.Flag)
                        --
                        local KeybindValue = Utility.AddDrawing("Text", {
                            Text = Keybind.Shorten,
                            Position = Vector2.new(KeybindInline.Position.X + (KeybindInline.Size.X / 2), KeybindInline.Position.Y),
                            Center = true,
                            Outline = false,
                            Font = Library.Theme.Font,
                            Size = Library.Theme.TextSize,
                            Color = Library.Theme.Text,
                            Visible = true,
                            ZIndex = 2
                        })
                        --
                        local KeybindHoldInline = Utility.AddDrawing("Square", {
                            Position = Vector2.new(SectionInline.Position.X + SectionInline.Size.X + 2 - 6, SectionInline.Position.Y + Keybind.Axis + 2),
                            Size = Vector2.new(60, 16),
                            Thickness = 0,
                            Color = Library.Theme.Inline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local KeybindHoldOutline = Utility.AddDrawing("Square", {
                            Size = Vector2.new(KeybindHoldInline.Size.X - 2, KeybindHoldInline.Size.Y - 2),
                            Position = Vector2.new(KeybindHoldInline.Position.X + 1, KeybindHoldInline.Position.Y + 1),
                            Thickness = 0,
                            Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local KeybindHoldGradient = Utility.AddDrawing("Image", {
                            Size = Vector2.new(KeybindHoldInline.Size.X - 2, KeybindHoldInline.Size.Y - 2),
                            Position = Vector2.new(KeybindHoldInline.Position.X + 1, KeybindHoldInline.Position.Y + 1),
                            Data = Library.Theme.Gradient,
                            Transparency = 1,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        local KeybindHoldValue = Utility.AddDrawing("Text", {
                            Text = "Hold",
                            Position = Vector2.new(KeybindHoldInline.Position.X + (KeybindHoldInline.Size.X / 2), KeybindHoldInline.Position.Y),
                            Center = true,
                            Outline = false,
                            Font = Library.Theme.Font,
                            Size = Library.Theme.TextSize,
                            Color = Library.Theme.Text,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        local KeybindToggleInline = Utility.AddDrawing("Square", {
                            Position = Vector2.new(SectionInline.Position.X + SectionInline.Size.X + 2 - 6, SectionInline.Position.Y + Keybind.Axis + 18),
                            Size = Vector2.new(60, 16),
                            Thickness = 0,
                            Color = Library.Theme.Inline,
                            Visible = true,
                            Filled = true
                        })
                        --
                        local KeybindToggleOutline = Utility.AddDrawing("Square", {
                            Size = Vector2.new(KeybindToggleInline.Size.X - 2, KeybindToggleInline.Size.Y - 2),
                            Position = Vector2.new(KeybindToggleInline.Position.X + 1, KeybindToggleInline.Position.Y + 1),
                            Thickness = 0,
                            Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local KeybindToggleGradient = Utility.AddDrawing("Image", {
                            Size = Vector2.new(KeybindToggleInline.Size.X - 2, KeybindToggleInline.Size.Y - 2),
                            Position = Vector2.new(KeybindToggleInline.Position.X + 1, KeybindToggleInline.Position.Y + 1),
                            Data = Library.Theme.Gradient,
                            Transparency = 1,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        local KeybindToggleValue = Utility.AddDrawing("Text", {
                            Text = "Toggle",
                            Position = Vector2.new(KeybindToggleInline.Position.X + (KeybindToggleInline.Size.X / 2), KeybindToggleInline.Position.Y),
                            Center = true,
                            Outline = false,
                            Font = Library.Theme.Font,
                            Size = Library.Theme.TextSize,
                            Color = Library.Theme.Text,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        local KeybindAlwaysInline = Utility.AddDrawing("Square", {
                            Position = Vector2.new(SectionInline.Position.X + SectionInline.Size.X + 2 - 6, SectionInline.Position.Y + Keybind.Axis + 34),
                            Size = Vector2.new(60, 16),
                            Thickness = 0,
                            Color = Library.Theme.Inline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local KeybindAlwaysOutline = Utility.AddDrawing("Square", {
                            Size = Vector2.new(KeybindAlwaysInline.Size.X - 2, KeybindAlwaysInline.Size.Y - 2),
                            Position = Vector2.new(KeybindAlwaysInline.Position.X + 1, KeybindAlwaysInline.Position.Y + 1),
                            Thickness = 0,
                            Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local KeybindAlwaysGradient = Utility.AddDrawing("Image", {
                            Size = Vector2.new(KeybindAlwaysInline.Size.X - 2, KeybindAlwaysInline.Size.Y - 2),
                            Position = Vector2.new(KeybindAlwaysInline.Position.X + 1, KeybindAlwaysInline.Position.Y + 1),
                            Data = Library.Theme.Gradient,
                            Transparency = 1,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        local KeybindAlwaysValue = Utility.AddDrawing("Text", {
                            Text = "Always",
                            Position = Vector2.new(KeybindAlwaysInline.Position.X + (KeybindAlwaysInline.Size.X / 2), KeybindAlwaysInline.Position.Y),
                            Center = true,
                            Outline = false,
                            Font = Library.Theme.Font,
                            Size = Library.Theme.TextSize,
                            Color = Library.Theme.Text,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        function Keybind:Drop(State)
                            KeybindHoldInline.Visible = State
                            KeybindHoldOutline.Visible = State
                            KeybindHoldGradient.Visible = State
                            KeybindHoldValue.Visible = State
    
                            KeybindToggleInline.Visible = State
                            KeybindToggleOutline.Visible = State
                            KeybindToggleGradient.Visible = State
                            KeybindToggleValue.Visible = State
    
                            KeybindAlwaysInline.Visible = State
                            KeybindAlwaysOutline.Visible = State
                            KeybindAlwaysGradient.Visible = State
                            KeybindAlwaysValue.Visible = State
                        end
                        --
                        function Keybind:SetStateType(State)
                            if State == "Hold" then
                                Keybind.StateType = "Hold"
    
                                KeybindAlwaysValue.Color = Library.Theme.Text
                                KeybindToggleValue.Color = Library.Theme.Text
                                KeybindHoldValue.Color = Library.Theme.Accent[1]
                            elseif State == "Toggle" then
                                Keybind.StateType = "Toggle"
    
                                KeybindAlwaysValue.Color = Library.Theme.Text
                                KeybindToggleValue.Color = Library.Theme.Accent[1]
                                KeybindHoldValue.Color = Library.Theme.Text
                            else
                                Keybind.StateType = "Always"
    
                                KeybindAlwaysValue.Color = Library.Theme.Accent[1]
                                KeybindToggleValue.Color = Library.Theme.Text
                                KeybindHoldValue.Color = Library.Theme.Text
                            end
                            Library.Flags[Options.Flag .. "Mode"] = Keybind.StateType
                        end
                        --
                        Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                                if Keybind.Binding then
                                    Keybind.Binding = false
                                    Keybind.Key = Enum.UserInputType.MouseButton1
                                    Keybind.EnumType = "UserInputType"
                                    local Old = Keybind.Shorten
                                    Keybind.Shorten = Library.Keys.Shortened[Keybind.Key.Name] or Keybind.Key.Name
                                    Window.BindList = string.gsub(Window.BindList, "\n%[" .. Old .. "%] " .. Options.Title, ("\n[%s] %s"):format(Keybind.Shorten, Options.Title))
                                    KeybindValue.Text = Keybind.Binding and "[...]" or Keybind.Shorten
                                end
                                if Utility.OnMouse(KeybindHoldInline) then
                                    Keybind:SetStateType("Hold")
                                end
                                if Utility.OnMouse(KeybindToggleInline) then
                                    Keybind:SetStateType("Toggle")
                                end
                                if Utility.OnMouse(KeybindAlwaysInline) then
                                    Keybind:SetStateType("Always")
                                end
                                if Utility.OnMouse(KeybindInline) then
                                    for Index, Value in pairs(Tab.Dropdowns[Side]) do
                                        if Value then
                                            return
                                        end
                                    end
                                    if Keybind.Binding then
                                        Keybind.Binding = false
                                        KeybindValue.Text = Keybind.Shorten
                                        Keybind.ShowRender = ("[%s] %s"):format(Keybind.Shorten, Options.Title)
                                    else
                                        Keybind.Binding = true
                                        KeybindValue.Text = Keybind.Binding and "[...]" or Keybind.Shorten
                                    end
                                else
                                    if Utility.OnMouse(KeybindHoldInline) or Utility.OnMouse(KeybindToggleInline) or Utility.OnMouse(KeybindAlwaysInline) then
                                        return
                                    end
                                    Keybind.Dropped = false
                                    Keybind:Drop(Keybind.Dropped)
                                    Tab.Dropdowns["Left"][ToggleTitle.Text] = Keybind.Dropped
                                    Tab.Dropdowns["Right"][ToggleTitle.Text] = Keybind.Dropped
                                end
                            elseif Input.UserInputType == Enum.UserInputType.Keyboard then
                                if Keybind.Binding then
                                    Keybind.Binding = false
                                    Keybind.Key = Input.KeyCode
                                    Keybind.EnumType = "KeyCode"
                                    local Old = Keybind.Shorten
                                    Keybind.Shorten = Library.Keys.Shortened[Keybind.Key.Name] or Keybind.Key.Name
                                    KeybindValue.Text = Keybind.Shorten
                                    Window.BindList = string.gsub(Window.BindList, "\n%[" .. Old .. "%] " .. Options.Title, ("\n[%s] %s"):format(Keybind.Shorten, Options.Title))
                                    Keybind.ShowRender = ("[%s] %s"):format(Keybind.Shorten, Options.Title)
                                end
                            elseif Input.UserInputType == Enum.UserInputType.MouseButton2 then
                                if Keybind.Binding then
                                    Keybind.Binding = false
                                    Keybind.Key = Enum.UserInputType.MouseButton2
                                    Keybind.EnumType = "UserInputType"
                                    local Old = Keybind.Shorten
                                    Keybind.Shorten = Library.Keys.Shortened[Keybind.Key.Name] or Keybind.Key.Name
                                    KeybindValue.Text = Keybind.Shorten
                                    Window.BindList = string.gsub(Window.BindList, "\n%[" .. Old .. "%] " .. Options.Title, ("\n[%s] %s"):format(Keybind.Shorten, Options.Title))
                                    Keybind.ShowRender = ("[%s] %s"):format(Keybind.Shorten, Options.Title)
                                end
                                if Utility.OnMouse(KeybindInline) then
                                    Keybind.Dropped = not Keybind.Dropped
                                    Keybind:Drop(Keybind.Dropped)
                                    Tab.Dropdowns["Left"][ToggleTitle.Text] = Keybind.Dropped
                                    Tab.Dropdowns["Right"][ToggleTitle.Text] = Keybind.Dropped
                                end
                            end
                        end)
                        --
                        Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                            if (Keybind.EnumType == "KeyCode" and Input.KeyCode == Keybind.Key) or (Keybind.EnumType == "UserInputType" and Input.UserInputType == Keybind.Key) then
                                if Keybind.StateType ~= "Always" then
                                    if Keybind.StateType == "Toggle" then
                                        Keybind.State = not Keybind.State
                                    elseif Keybind.StateType == "Hold" then
                                        Keybind.State = true
                                    end
                                    if Keybind.State then
                                        if not string.find(Window.BindList, "\n%[" .. Keybind.Shorten .. "%] " .. Options.Title) then
                                            Window.BindList = Window.BindList .. "\n" .. Keybind.ShowRender
                                        end
                                    else
                                        Keybind:RemoveFromKeyBindGui()
                                    end
                                    Keybind.Callback(Keybind.State, Keybind.Key)
                                    Library.Flags[Options.Flag] = Keybind.State
                                end
                            end
                        end)
                        --
                        Utility.AddConnection(RunService.Stepped, function(Input, Useless)
                            if Keybind.StateType == "Always" then
                                Keybind.State = true
                                Keybind.Callback(Keybind.State, Keybind.Key)
                                Library.Flags[Options.Flag] = Keybind.State
                                if not string.find(Window.BindList, "\n%[" .. Keybind.Shorten .. "%] " .. Options.Title) then
                                    Window.BindList = Window.BindList .. "\n" .. Keybind.ShowRender
                                end
                            end
                        end)
                        --
                        Keybind:SetStateType(Keybind.StateType)
                        --
                        function Keybind:RemoveFromKeyBindGui()
                            Window.BindList = string.gsub(Window.BindList, "\n%[" .. Keybind.Shorten .. "%] " .. Options.Title, "")
                        end
                        --
                        Utility.AddConnection(UserInput.InputEnded, function(Input, Useless)
                            if (Keybind.EnumType == "KeyCode" and Input.KeyCode == Keybind.Key) or (Keybind.EnumType == "UserInputType" and Input.UserInputType == Keybind.Key) then
                                if Keybind.StateType ~= "Always" then
                                    if Keybind.StateType == "Hold" then
                                        Keybind.State = false
                                        Keybind:RemoveFromKeyBindGui()
                                        Keybind.Callback(Keybind.State, Keybind.Key)
                                        Library.Flags[Options.Flag] = Keybind.State
                                    end
                                end
                            end
                        end)
                        --
                        Keybind:Drop(false)
                        --
                        do local _r = KeybindTitle; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                        do local _r = KeybindGradient; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                        do local _r = KeybindInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                        do local _r = KeybindOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                        do local _r = KeybindValue; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                        --
                        return Keybind
                    end
                    --
                    return Toggle
                end
                --
                function Section:Slider(Options)
                    local Slider = {
                        TypeOf = "Slider",
                        Default = Options.Default or 100,
                        Decimals = Options.Decimals or 1,
                        Axis = Section.ContentAxis,
                        Max = Options.Max or 200,
                        Min = Options.Min or 0,
                        Dragging = false,
                        Symbol = Options.Symbol or "",
                        Current = Options.Default,
                        Callback = typeof(Options.Callback) == "function" and Options.Callback or function() end
                    }
                    --
                    Options.Flag = Options.Flag or "AWGWJIjgAWJIGIJAWG"
                    Library.Flags[Options.Flag] = Slider.Default
                    --
                    if Slider.Min > Slider.Max then 
                        Slider.Min = Slider.Max - 1 
                    end
                    if Slider.Default < Slider.Min then 
                        Slider.Default = Slider.Min 
                    end
                    if Slider.Default > Slider.Max then 
                        Slider.Default = Slider.Max 
                    end
                    --
                    local SliderInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new(SectionInline.Position.X + 8, SectionInline.Position.Y + 23 + Slider.Axis + 15),
                        Size = Vector2.new(SectionOutline.Size.X - 12, 13),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local SliderOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(SliderInline.Size.X - 2, SliderInline.Size.Y - 2),
                        Position = Vector2.new(SliderInline.Position.X + 1, SliderInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local SliderBar = Utility.AddDrawing("Square", {
                        Size = Vector2.new(SliderOutline.Size.X / 2, SliderOutline.Size.Y),
                        Position = Vector2.new(SliderOutline.Position.X, SliderOutline.Position.Y),
                        Thickness = 0,
                        Transparency = 0.75,
                        Color = Library.Theme.Accent[1], --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    Window.DynamicSize[SliderBar] = true
                    --
                    local SliderGradient = Utility.AddDrawing("Image", {
                        Size = Vector2.new(SliderInline.Size.X - 2, SliderInline.Size.Y - 2),
                        Position = Vector2.new(SliderInline.Position.X + 1, SliderInline.Position.Y + 1),
                        Data = Library.Theme.Gradient,
                        Transparency = 0.5,
                        Visible = false
                    })
                    --
                    local SliderTitle = Utility.AddDrawing("Text", {
                        Text = Options.Title,
                        Position = Vector2.new(SliderInline.Position.X, SliderInline.Position.Y - 17),
                        Center = false,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    local SliderValue = Utility.AddDrawing("Text", {
                        Position = Vector2.new(SliderInline.Position.X + (SliderInline.Size.X / 2), SliderInline.Position.Y),
                        Center = true,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    SliderValue.Outline = true
                    --
                    Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                        if Type == "Accent" then
                            SliderBar.Color = Color
                        elseif Type == "LightContrast" then
                            SliderOutline.Color = Color
                        elseif Type == "Text" then
                            SliderTitle.Color = Color
                            SliderValue.Color = Color
                        elseif Type == "Inline" then
                            SliderInline.Color = Color
                        end
                    end)
                    --
                    function Slider:SetText(Text)
                        SliderValue.Text = tostring(Text or "")
                    end
    
                    function Slider:Set(GetValue, ConvertToMin)
                        if GetValue > Slider.Max then return end
                        if GetValue < Slider.Min then return end
                        
                        local Bracket = 1 / Slider.Decimals
                        local DecimalsCon = math.clamp(math.round(GetValue * Bracket) / Bracket, Slider.Min, Slider.Max)
                        local Percent = 1 - ((Slider.Max - DecimalsCon) / (Slider.Max - Slider.Min))
                        SliderBar.Size = Vector2.new(SliderOutline.Size.X * Percent, SliderOutline.Size.Y)
                        SliderValue.Text = ("%s%s/%s%s"):format(DecimalsCon, Slider.Symbol, Slider.Max, Slider.Symbol)
                        Library.Flags[Options.Flag] = GetValue
                        Slider.Callback(GetValue)
                    end
    
                    function Slider:SetMax(NewMax)
                        if NewMax < Slider.Current then Slider.Current = NewMax end
                        if Slider.Current < Slider.Min then return end
    
                        Slider.Max = NewMax
                        local DecimalsCon = math.clamp(math.round(Slider.Current * Slider.Decimals) / Slider.Decimals, Slider.Min, Slider.Max)
                        local Percent = 1 - ((Slider.Max - DecimalsCon) / (Slider.Max - Slider.Min))
                        SliderBar.Size = Vector2.new(SliderOutline.Size.X * Percent, SliderOutline.Size.Y)
                        SliderValue.Text = ("%s%s/%s%s"):format(DecimalsCon, Slider.Symbol, Slider.Max, Slider.Symbol)
                        Library.Flags[Options.Flag] = Slider.Current
                        Slider.Callback(Slider.Current)
                    end
    
                    function Slider:SetMin(NewMin)
                        Slider.Min = NewMin
                        if Slider.Current > Slider.Max then return end
                        if Slider.Current < Slider.Min then return end
    
                        local DecimalsCon = math.clamp(math.round(Slider.Current * Slider.Decimals) / Slider.Decimals, Slider.Min, Slider.Max)
                        local Percent = 1 - ((Slider.Max - DecimalsCon) / (Slider.Max - Slider.Min))
                        SliderBar.Size = Vector2.new(SliderOutline.Size.X * Percent, SliderOutline.Size.Y)
                        SliderValue.Text = ("%s%s/%s%s"):format(DecimalsCon, Slider.Symbol, Slider.Max, Slider.Symbol)
                        Library.Flags[Options.Flag] = Slider.Current
                        Slider.Callback(Slider.Current)
                    end
    
                    function Slider:Refresh()
                        local Percent = math.clamp((Mouse.X - SliderOutline.Position.X) / (SliderOutline.Size.X), 0, 1)
                        local Bracket = 1 / Slider.Decimals
                        local Value = math.floor((Slider.Min + (Slider.Max - Slider.Min) * Percent) * Bracket) / Bracket
                        Value = math.clamp(Value, Slider.Min, Slider.Max)
                        Slider:Set(Value)
                    end
    
                    Slider:Set(Slider.Default)
                
                    --
                    Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                        
                        for Index, Value in pairs(Tab.Dropdowns[Side]) do
                            if Value then
                                return
                            end
                        end
                        if Input.UserInputType == Enum.UserInputType.MouseButton1 and Utility.OnMouse(SliderOutline) then
                            Slider:Refresh()
                            Slider.Dragging = true
                        end
                    end)
                    --
                    Utility.AddConnection(UserInput.InputEnded, function(Input, Useless)
                        
                        for Index, Value in pairs(Tab.Dropdowns[Side]) do
                            if Value then
                                return
                            end
                        end
                        if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                            Slider.Dragging = false
                        end
                    end)
                    --
                    Utility.AddConnection(UserInput.InputChanged, function(Input, Useless)
                        if Utility.OnMouse(SliderInline) then
                            SliderInline.Color = Library.Theme.Accent[1]
                        else
                            SliderInline.Color = Library.Theme.Inline
                        end
                        
                        for Index, Value in pairs(Tab.Dropdowns[Side]) do
                            if Value then
                                return
                            end
                        end
                        if Input.UserInputType == Enum.UserInputType.MouseMovement and Slider.Dragging then
                            Slider:Refresh()
                        end
                    end)
                    --
                    Section.ContentAxis = Section.ContentAxis + SliderOutline.Size.Y + 24
                    Tab.SectionAxis = {
                        Side == "Left" and Tab.SectionAxis[1] + SliderOutline.Size.Y + 24 or Tab.SectionAxis[1], 
                        Side == "Right" and Tab.SectionAxis[2] + SliderOutline.Size.Y + 24 or Tab.SectionAxis[2]
                    }
                    --
                    self:UpdateSizeY(Section.ContentAxis + SliderOutline.Size.Y)
                    --
                    do local _r = SliderInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = SliderOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = SliderTitle; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = SliderGradient; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = SliderBar; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = SliderValue; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    --
                    return Slider
                end
                --
                function Section:Button(Options)
                    local FixedColor = typeof(Options.Color) == "Color3" and Options.Color or nil
                    local Button = {
                        Title = Options.Title or "LMAO",
                        Axis = Section.ContentAxis,
                        Callback = typeof(Options.Callback) == "function" and Options.Callback or function() end
                    }
                    --
                    local ButtonInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new(SectionInline.Position.X + 8, SectionInline.Position.Y + 24 + Button.Axis),
                        Size = Vector2.new(SectionOutline.Size.X - 12, 18),
                        Thickness = 0,
                        Color = FixedColor or Library.Theme.Inline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local ButtonOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(ButtonInline.Size.X - 2, ButtonInline.Size.Y - 2),
                        Position = Vector2.new(ButtonInline.Position.X + 1, ButtonInline.Position.Y + 1),
                        Thickness = 0,
                        Color = FixedColor or Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local ButtonGradient = Utility.AddDrawing("Image", {
                        Size = ButtonOutline.Size,
                        Position = ButtonOutline.Position,
                        Data = Library.Theme.Gradient,
                        Transparency = FixedColor and 1 or 0.5,
                        Visible = true
                    })
                    --
                    local ButtonTitle = Utility.AddDrawing("Text", {
                        Text = Options.Title,
                        Position = Vector2.new(ButtonInline.Position.X + (ButtonInline.Size.X / 2), ButtonInline.Position.Y + 2),
                        Center = true,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                        if Type == "LightContrast" then
                            ButtonOutline.Color = FixedColor or Color
                        elseif Type == "Text" then
                            ButtonTitle.Color = Color
                        elseif Type == "Inline" then
                            ButtonInline.Color = FixedColor or Color
                        end
                    end)
                    --
                    Utility.AddConnection(UserInput.InputChanged, function(Input, Useless)
                        if FixedColor then return end
                        if Utility.OnMouse(ButtonInline) then
                            ButtonInline.Color = Library.Theme.Accent[1]
                        else
                            ButtonInline.Color = Library.Theme.Inline
                        end
                    end)
                    --
                    function Button:EmitEffect()
                        if FixedColor then return end
                        ButtonOutline.Color = Library.Theme.LightContrast
                        delay(0.1, function()
                            pcall(function()
                                ButtonOutline.Color = Library.Theme.DarkContrast
                            end)
                        end)
                    end
                    --
                    Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                        
                        if Input.UserInputType == Enum.UserInputType.MouseButton1 and Utility.OnMouse(ButtonOutline) then
                            for Index, Value in pairs(Tab.Dropdowns[Side]) do
                                if Value then
                                    return
                                end
                            end
                            Button:EmitEffect()
                            Button.Callback()
                        end
                    end)
                    --
                    Section.ContentAxis = Section.ContentAxis + ButtonOutline.Size.Y + 6
                    Tab.SectionAxis = {
                        Side == "Left" and Tab.SectionAxis[1] + ButtonOutline.Size.Y + 6 or Tab.SectionAxis[1], 
                        Side == "Right" and Tab.SectionAxis[2] + ButtonOutline.Size.Y + 6 or Tab.SectionAxis[2]
                    }
                    --
                    self:UpdateSizeY(Section.ContentAxis + ButtonOutline.Size.Y)
                    --
                    do local _r = ButtonInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = ButtonGradient; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = ButtonOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = ButtonTitle; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    --
                    return Button
                end
                --
                function Section:Colorpicker(Options)
                    local Colorpicker = {
                        Axis = Section.ContentAxis,
                        Color = Options.Color,
                        HexColor = Options.Color:ToHex(),
                        Dropped = false,
                        Offsets = {
                            X = 0,
                            Y = 0
                        },
                        Colors = {
                            HSV = {1, 1, 1}
                        },
                        SaturationDragging = false,
                        HueDragging = false,
                        Decimals = 50,
                        Rainbow = false,
                        Flag = Options.Flag,
                        Title = Options.Title or "Color Picker",
                        Callback = typeof(Options.Callback) == "function" and Options.Callback or function() end
                    }
                    --
                    Library.Flags[Colorpicker.Flag] = Colorpicker.HexColor
                    --
                    local H, S, V = Colorpicker.Color:ToHSV()
                    Colorpicker.Colors.HSV[1] = H
                    Colorpicker.Colors.HSV[2] = S
                    Colorpicker.Colors.HSV[3] = V
                    --
                    local ColorpickerTitle = Utility.AddDrawing("Text", {
                        Text = Options.Title,
                        Position = Vector2.new(SectionInline.Position.X + 8, SectionInline.Position.Y + 23 + Colorpicker.Axis),
                        Center = false,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    local ColorpickerInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new((SectionInline.Position.X + SectionInline.Size.X) - 38, SectionInline.Position.Y + 23 + Colorpicker.Axis),
                        Size = Vector2.new(30, 12),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local ColorpickerOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(ColorpickerInline.Size.X - 2, ColorpickerInline.Size.Y - 2),
                        Position = Vector2.new(ColorpickerInline.Position.X + 1, ColorpickerInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local ColorpickerBase = Utility.AddDrawing("Square", {
                        Size = Vector2.new(ColorpickerInline.Size.X - 2, ColorpickerInline.Size.Y - 2),
                        Position = Vector2.new(ColorpickerInline.Position.X + 1, ColorpickerInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Colorpicker.Color, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local ColorpickerGradient = Utility.AddDrawing("Image", {
                        Size = Vector2.new(ColorpickerInline.Size.X - 2, ColorpickerInline.Size.Y - 2),
                        Position = Vector2.new(ColorpickerInline.Position.X + 1, ColorpickerInline.Position.Y + 1),
                        Data = Library.Theme.Gradient,
                        Transparency = 0.5,
                        Visible = true
                    })
                    --
                    local InternalInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new((ColorpickerInline.Position.X - 225) + ColorpickerInline.Size.X, ColorpickerInline.Position.Y + 18),
                        Size = Vector2.new(225, 250),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    local InternalOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(InternalInline.Size.X - 2, InternalInline.Size.Y - 2),
                        Position = Vector2.new(InternalInline.Position.X + 1, InternalInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    local InternalTopline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(InternalOutline.Size.X, 1),
                        Position = Vector2.new(InternalOutline.Position.X, InternalOutline.Position.Y),
                        Thickness = 0,
                        Color = Library.Theme.Accent[1],
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                        if Type == "Accent" then
                            InternalTopline.Color = Color
                        end
                    end)
                    --
                    local InternalTitle = Utility.AddDrawing("Text", {
                        Text = Options.Title,
                        Position = Vector2.new(InternalOutline.Position.X + 8, InternalOutline.Position.Y + 6),
                        Center = false,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 3
                    })
                    --
                    local InternalBaseInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new(InternalOutline.Position.X + 8, InternalOutline.Position.Y + 25),
                        Size = Vector2.new(192, 192),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    local InternalBase = Utility.AddDrawing("Square", {
                        Size = Vector2.new(192 - 4, 192 - 4),
                        Position = Vector2.new(InternalBaseInline.Position.X + 2, InternalBaseInline.Position.Y + 2),
                        Thickness = 0,
                        Color = Options.Color, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    local InternalSaturation = Utility.AddDrawing("Image", {
                        Size = Vector2.new(196 - 2, 196 - 2),
                        Position = Vector2.new(InternalOutline.Position.X + 8 + 1, InternalOutline.Position.Y + 25 + 1),
                        Data = Library.Theme.Saturation,
                        Transparency = 1,
                        Visible = true,
                        ZIndex = 3
                    })
                    --
                    local InternalHueInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new(InternalOutline.Position.X + InternalBase.Size.X + 14, InternalOutline.Position.Y + 26),
                        Size = Vector2.new(16, 196),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    local InternalHue = Utility.AddDrawing("Image", {
                        Size = Vector2.new(InternalHueInline.Size.X - 2, InternalHueInline.Size.Y - 2),
                        Position = Vector2.new(InternalHueInline.Position.X + 1, InternalHueInline.Position.Y + 1),
                        Data = Library.Theme.Hue,
                        Transparency = 1,
                        Visible = true,
                        ZIndex = 3
                    })
                    --
                    local InternalOutlineHuePicker = Utility.AddDrawing("Square", {
                        Position = Vector2.new(InternalOutline.Position.X + InternalBase.Size.X + 12, InternalOutline.Position.Y + 26),
                        Size = Vector2.new(InternalHueInline.Size.X + 2, 6),
                        Thickness = 2,
                        Color = Library.Theme.Outline,
                        Visible = true,
                        Filled = false,
                        ZIndex = 3
                    })
                    --
                    local InternalHuePicker = Utility.AddDrawing("Square", {
                        Position = Vector2.new(InternalOutlineHuePicker.Position.X + 1, InternalOutlineHuePicker.Position.Y + 1),
                        Size = Vector2.new(InternalOutlineHuePicker.Size.X - 2, InternalOutlineHuePicker.Size.Y - 2),
                        Thickness = 2,
                        Color = Library.Theme.Text,
                        Visible = true,
                        Filled = false,
                        ZIndex = 3
                    })
                    --
                    
                    --
                    local Cursor = Utility.AddDrawing("Square", {
                        Size = Vector2.new(8, 8),
                        Color = Color3.new(1, 1, 1),
                        Thickness = 1,
                        Filled = false,
                        Visible = true,
                        ZIndex = 6
                    })
                    --
                    local InternalInlineHex = Utility.AddDrawing("Square", {
                        Size = Vector2.new(80 - 2, 18 - 2),
                        Position = Vector2.new(InternalOutline.Position.X + 8 + 1, InternalOutline.Position.Y + InternalSaturation.Size.Y + 30 + 1),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    local InternalOutlineHex = Utility.AddDrawing("Square", {
                        Size = Vector2.new(InternalInlineHex.Size.X - 2, InternalInlineHex.Size.Y - 2),
                        Position = Vector2.new(InternalInlineHex.Position.X + 1, InternalInlineHex.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    local InternalHex = Utility.AddDrawing("Text", {
                        Text = ("#%s"):format(tostring(Colorpicker.HexColor)),
                        Position = Vector2.new(InternalOutlineHex.Position.X + (InternalOutlineHex.Size.X / 2), InternalOutlineHex.Position.Y),
                        Center = true,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 3
                    })
                    --
                    local InternalInlineRGB = Utility.AddDrawing("Square", {
                        Size = Vector2.new(130 - 2, 18 - 2),
                        Position = Vector2.new(InternalOutline.Position.X + 90 + 1, InternalOutline.Position.Y + InternalSaturation.Size.Y + 30 + 1),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    local InternalOutlineRGB = Utility.AddDrawing("Square", {
                        Size = Vector2.new(InternalInlineRGB.Size.X - 2, InternalInlineRGB.Size.Y - 2),
                        Position = Vector2.new(InternalInlineRGB.Position.X + 1, InternalInlineRGB.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    local InternalRGB = Utility.AddDrawing("Text", {
                        Text = ("%s, %s, %s"):format(math.floor(Colorpicker.Color.R * 255), math.floor(Colorpicker.Color.G * 255), math.floor(Colorpicker.Color.B * 255)),
                        Position = Vector2.new(InternalOutlineRGB.Position.X + (InternalOutlineRGB.Size.X / 2), InternalOutlineRGB.Position.Y),
                        Center = true,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 3
                    })
                    --
                    local hexCapture = Instance.new("TextBox")
                    hexCapture.Name = "ParallaxHexCapture"
                    hexCapture.ClearTextOnFocus = false
                    hexCapture.Size = UDim2.new(0, InternalOutlineHex.Size.X, 0, InternalOutlineHex.Size.Y)
                    hexCapture.Position = UDim2.new(0, InternalOutlineHex.Position.X, 0, InternalOutlineHex.Position.Y)
                    hexCapture.BackgroundColor3 = Library.Theme.DarkContrast
                    hexCapture.BackgroundTransparency = 0.2
                    hexCapture.TextColor3 = Library.Theme.Text
                    hexCapture.TextSize = Library.Theme.TextSize
                    hexCapture.TextXAlignment = Enum.TextXAlignment.Center
                    hexCapture.BorderSizePixel = 0
                    hexCapture.ZIndex = 100
                    hexCapture.Visible = false
                    hexCapture.Parent = InputGUI
                    local rgbCapture = Instance.new("TextBox")
                    rgbCapture.Name = "ParallaxRgbCapture"
                    rgbCapture.ClearTextOnFocus = false
                    rgbCapture.Size = UDim2.new(0, InternalOutlineRGB.Size.X, 0, InternalOutlineRGB.Size.Y)
                    rgbCapture.Position = UDim2.new(0, InternalOutlineRGB.Position.X, 0, InternalOutlineRGB.Position.Y)
                    rgbCapture.BackgroundColor3 = Library.Theme.DarkContrast
                    rgbCapture.BackgroundTransparency = 0.2
                    rgbCapture.TextColor3 = Library.Theme.Text
                    rgbCapture.TextSize = Library.Theme.TextSize
                    rgbCapture.TextXAlignment = Enum.TextXAlignment.Center
                    rgbCapture.BorderSizePixel = 0
                    rgbCapture.ZIndex = 100
                    rgbCapture.Visible = false
                    rgbCapture.Parent = InputGUI
                    Library._textboxes[#Library._textboxes + 1] = hexCapture
                    Library._textboxes[#Library._textboxes + 1] = rgbCapture
                    local function copyColorText(text)
                        pcall(function()
                            if setclipboard then setclipboard(text)
                            elseif toclipboard then toclipboard(text)
                            elseif Clipboard and Clipboard.set then Clipboard.set(text) end
                        end)
                    end
                    local function applyColorText(color)
                        local h, s, v = color:ToHSV()
                        Colorpicker:SetHue({Value = h, Percent = h, Visual = true})
                        Colorpicker:SetSaturationX({Value = s, Percent = s, Visual = true})
                        Colorpicker:SetSaturationY({Value = v, Percent = 1 - v, Visual = true})
                        InternalHex.Text = ("#%s"):format(color:ToHex())
                        InternalRGB.Text = ("%s, %s, %s"):format(math.floor(color.R * 255), math.floor(color.G * 255), math.floor(color.B * 255))
                        ColorpickerBase.Color = color
                        Library.Flags[Colorpicker.Flag] = color
                        Colorpicker.Callback(color)
                    end
                    hexCapture.Focused:Connect(function() Library._focusedTextBox = hexCapture end)
                    hexCapture.FocusLost:Connect(function()
                        if Library._focusedTextBox == hexCapture then Library._focusedTextBox = nil end
                        hexCapture.Visible = false
                        local raw = tostring(hexCapture.Text):gsub("#", "")
                        if #raw == 6 and raw:match("^%x%x%x%x%x%x$") then
                            applyColorText(Color3.fromHex("#" .. raw))
                        end
                    end)
                    rgbCapture.Focused:Connect(function() Library._focusedTextBox = rgbCapture end)
                    rgbCapture.FocusLost:Connect(function()
                        if Library._focusedTextBox == rgbCapture then Library._focusedTextBox = nil end
                        rgbCapture.Visible = false
                        local r, g, b = tostring(rgbCapture.Text):match("^(%d+)%s*,%s*(%d+)%s*,%s*(%d+)$")
                        if r then
                            applyColorText(Color3.new(
                                math.clamp(tonumber(r) or 0, 0, 255) / 255,
                                math.clamp(tonumber(g) or 0, 0, 255) / 255,
                                math.clamp(tonumber(b) or 0, 0, 255) / 255))
                        end
                    end)
                    --
                    local InternalInlineRainbow = Utility.AddDrawing("Square", {
                        Size = Vector2.new(100 - 2, 18 - 2),
                        Position = Vector2.new((InternalOutline.Position.X + InternalOutline.Size.X) - 100 - 2 + 1, InternalOutline.Position.Y + 4 + 1),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    local InternalOutlineRainbow = Utility.AddDrawing("Square", {
                        Size = Vector2.new(InternalInlineRainbow.Size.X - 2, InternalInlineRainbow.Size.Y - 2),
                        Position = Vector2.new(InternalInlineRainbow.Position.X + 1, InternalInlineRainbow.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true,
                        ZIndex = 3
                    })
                    --
                    local InternalRainbow = Utility.AddDrawing("Text", {
                        Text = "Rainbow",
                        Position = Vector2.new(InternalOutlineRainbow.Position.X + (InternalOutlineRainbow.Size.X / 2), InternalOutlineRainbow.Position.Y),
                        Center = true,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 3
                    })
                    --
                    local GRAD_N = 64
                    local satStrips, valueStrips, hueStrips = {}, {}, {}
                    local gradBuilt = false
                    local pickerPopup = nil
                    local function buildGradient()
                        if gradBuilt then return end
                        gradBuilt = true
                        local bw = InternalBase.Size.X / GRAD_N
                        for i = 0, GRAD_N - 1 do
                            satStrips[#satStrips + 1] = Utility.AddDrawing("Square", {
                                Position = Vector2.new(InternalBase.Position.X + i * bw, InternalBase.Position.Y),
                                Size = Vector2.new(bw + 1, InternalBase.Size.Y),
                                Color = Color3.fromHSV(Colorpicker.Colors.HSV[1], i / (GRAD_N - 1), 1),
                                Thickness = 0, Filled = true, Visible = true, ZIndex = 4
                            })
                        end
                        local bh = InternalBase.Size.Y / GRAD_N
                        for i = 0, GRAD_N - 1 do
                            valueStrips[#valueStrips + 1] = Utility.AddDrawing("Square", {
                                Position = Vector2.new(InternalBase.Position.X, InternalBase.Position.Y + i * bh),
                                Size = Vector2.new(InternalBase.Size.X, bh + 1),
                                Color = Color3.new(0, 0, 0),
                                Transparency = i / (GRAD_N - 1),
                                Thickness = 0, Filled = true, Visible = true, ZIndex = 5
                            })
                        end
                        local hh = InternalHue.Size.Y / GRAD_N
                        for i = 0, GRAD_N - 1 do
                            hueStrips[#hueStrips + 1] = Utility.AddDrawing("Square", {
                                Position = Vector2.new(InternalHue.Position.X, InternalHue.Position.Y + i * hh),
                                Size = Vector2.new(InternalHue.Size.X, hh + 1),
                                Color = Color3.fromHSV(i / (GRAD_N - 1), 1, 1),
                                Thickness = 0, Filled = true, Visible = true, ZIndex = 4
                            })
                        end
                        if pickerPopup then
                            for _, s in ipairs(satStrips) do
                                pickerPopup.Drawings[#pickerPopup.Drawings + 1] = s
                            end
                            for _, s in ipairs(valueStrips) do
                                pickerPopup.Drawings[#pickerPopup.Drawings + 1] = s
                            end
                            for _, s in ipairs(hueStrips) do
                                pickerPopup.Drawings[#pickerPopup.Drawings + 1] = s
                            end
                            Window.PopupDrawings = Window.PopupDrawings or setmetatable({}, {__mode = "k"})
                            for _, list in ipairs({satStrips, valueStrips, hueStrips}) do
                                for _, s in ipairs(list) do
                                    Window.PopupDrawings[s] = pickerPopup
                                    Tab["Render"][#Tab["Render"] + 1] = s
                                end
                            end
                            Window:ApplyContentScroll(Tab)
                        end
                    end
                    function Colorpicker:Drop(State)
                        if State then
                            buildGradient()
                            for i, s in ipairs(valueStrips) do
                                s.Transparency = (i - 1) / (GRAD_N - 1)
                            end
                        end
                        for _, s in ipairs(satStrips) do s.Visible = State end
                        for _, s in ipairs(valueStrips) do s.Visible = State end
                        for _, s in ipairs(hueStrips) do s.Visible = State end
                        InternalInline.Visible = State
                        InternalOutline.Visible = State
                        InternalTitle.Visible = State
                        InternalBaseInline.Visible = State
                        InternalBase.Visible = State
                        InternalSaturation.Visible = State
                        InternalHueInline.Visible = State
                        InternalHue.Visible = State
                        InternalOutlineHex.Visible = State
                        InternalInlineHex.Visible = State
                        InternalHex.Visible = State
                        InternalInlineRGB.Visible = State
                        InternalOutlineRGB.Visible = State
                        InternalRGB.Visible = State
                        InternalInlineRainbow.Visible = State
                        InternalOutlineRainbow.Visible = State
                        InternalRainbow.Visible = State
                        InternalTopline.Visible = State
                        Cursor.Visible = State
                        InternalOutlineHuePicker.Visible = State
                        InternalHuePicker.Visible = State
                        Tab.Dropdowns[Side][ColorpickerTitle.Text] = State
                    end
                    --
                    Colorpicker.Offsets.X = InternalBase.Position.X
                    Colorpicker.Offsets.Y = InternalBase.Position.Y
                    --
                    function Colorpicker:SetHue(Options)
                        local Percent = Options.Percent or Options.Value
    
                        Colorpicker.Colors.HSV[1] = Options.Value
                        if gradBuilt then
                            for i, s in ipairs(satStrips) do
                                s.Color = Color3.fromHSV(Colorpicker.Colors.HSV[1], (i - 1) / (GRAD_N - 1), 1)
                            end
                        end

                        local HSVColor = Color3.fromHSV(Colorpicker.Colors.HSV[1], Colorpicker.Colors.HSV[2], Colorpicker.Colors.HSV[3])
                        
                        InternalOutlineHuePicker.Position = Vector2.new(InternalOutline.Position.X + InternalBase.Size.X + 12, InternalHue.Position.Y + (InternalHue.Size.Y * Percent) - 4)
                        InternalHuePicker.Position = Vector2.new(InternalOutlineHuePicker.Position.X + 1, InternalOutlineHuePicker.Position.Y + 1)

                        InternalBase.Color = Color3.fromHSV(Colorpicker.Colors.HSV[1], 1, 1)

                        InternalHex.Text = ("#%s"):format(tostring(HSVColor:ToHex()))
                        
                        local CalculateRGB = Color3.fromRGB(math.floor((HSVColor.R * 255)), math.floor((HSVColor.G * 255)), math.floor((HSVColor.B * 255)))
                        InternalRGB.Text = ("%s, %s, %s"):format(math.floor(CalculateRGB.R * 255), math.floor(CalculateRGB.G * 255), math.floor(CalculateRGB.B * 255))

                        ColorpickerBase.Color = HSVColor

                        if not Options.Visual then
                            Library.Flags[Colorpicker.Flag] = HSVColor
                            Colorpicker.Callback(HSVColor)
                        end
                    end
                    --
                    function Colorpicker:RefreshHue()
                        local PercentHue = math.clamp((UserInput:GetMouseLocation().Y - InternalHue.Position.Y) / (InternalHue.Size.Y), 0, 1)
                        local ValueHue = math.floor((0 + (1 - 0) * PercentHue) * Colorpicker.Decimals) / Colorpicker.Decimals
                        ValueHue = math.clamp(ValueHue, 0, 1)
                        self:SetHue({
                            Value = ValueHue, 
                            Percent = PercentHue
                        })
                    end
                    --
                    function Colorpicker:SetSaturationX(Options)
                        local PercentX = Options.Percent or Options.Value

                        local HSVColor = Color3.fromHSV(Colorpicker.Colors.HSV[1], Colorpicker.Colors.HSV[2], Colorpicker.Colors.HSV[3])
                        Colorpicker.Colors.HSV[2] = Options.Value

                        Cursor.Position = Vector2.new(InternalBase.Position.X + (InternalBase.Size.X * PercentX) - 4, Colorpicker.Offsets.Y)
                        Colorpicker.Offsets.X = Cursor.Position.X

                        InternalHex.Text = ("#%s"):format(tostring(HSVColor:ToHex()))

                        local CalculateRGB = Color3.fromRGB(math.floor((HSVColor.R * 255)), math.floor((HSVColor.G * 255)), math.floor((HSVColor.B * 255)))
                        InternalRGB.Text = ("%s, %s, %s"):format(math.floor(CalculateRGB.R * 255), math.floor(CalculateRGB.G * 255), math.floor(CalculateRGB.B * 255))

                        ColorpickerBase.Color = HSVColor

                        if not Options.Visual then
                            Library.Flags[Colorpicker.Flag] = HSVColor
                            Colorpicker.Callback(HSVColor)
                        end
                    end
                    --
                    function Colorpicker:SetSaturationY(Options)
                        local PercentY = Options.Percent or 1 - Options.Value

                        local HSVColor = Color3.fromHSV(Colorpicker.Colors.HSV[1], Colorpicker.Colors.HSV[2], Colorpicker.Colors.HSV[3])
                        Colorpicker.Colors.HSV[3] = Options.Value
    
                        Cursor.Position = Vector2.new(Colorpicker.Offsets.X, InternalBase.Position.Y + (InternalBase.Size.Y * PercentY) - 4)
                        Colorpicker.Offsets.Y = Cursor.Position.Y

                        InternalHex.Text = ("#%s"):format(tostring(HSVColor:ToHex()))

                        local CalculateRGB = Color3.fromRGB(math.floor((HSVColor.R * 255)), math.floor((HSVColor.G * 255)), math.floor((HSVColor.B * 255)))
                        InternalRGB.Text = ("%s, %s, %s"):format(math.floor(CalculateRGB.R * 255), math.floor(CalculateRGB.G * 255), math.floor(CalculateRGB.B * 255))

                        ColorpickerBase.Color = HSVColor

                        if not Options.Visual then
                            Library.Flags[Colorpicker.Flag] = HSVColor
                            Colorpicker.Callback(HSVColor)
                        end
                    end
                    --
                    function Colorpicker:RefreshSaturation()
                        local PercentX = math.clamp((UserInput:GetMouseLocation().X - InternalSaturation.Position.X) / (InternalSaturation.Size.X), 0, 1)
                        local ValueX = math.floor((1 * PercentX) * Colorpicker.Decimals) / Colorpicker.Decimals
                        ValueX = math.clamp(ValueX, 0, 1)
                        self:SetSaturationX({
                            Value = ValueX, 
                            Percent = PercentX
                        })
                        --
                        local PercentY = math.clamp((UserInput:GetMouseLocation().Y - InternalSaturation.Position.Y) / (InternalSaturation.Size.Y), 0, 1)
                        local ValueY = 1 - math.floor((1 * PercentY) * Colorpicker.Decimals) / Colorpicker.Decimals
                        ValueY = math.clamp(ValueY, 0, 1)
                        self:SetSaturationY({
                            Value = ValueY, 
                            Percent = PercentY
                        })
                    end
                    --
                    Utility.AddConnection(UserInput.InputEnded, function(Input, Useless)
                        
                        for Index, Value in pairs(Tab.Dropdowns[Side]) do
                            if Index ~= ColorpickerTitle.Text and Value then
                                return
                            end
                        end
                        if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                            Colorpicker.HueDragging = false
                            Colorpicker.SaturationDragging = false
                        end
                    end)
    
                    Utility.AddConnection(UserInput.InputChanged, function(Input, Useless)
                        if Utility.OnMouse(ColorpickerInline) then
                            ColorpickerInline.Color = Library.Theme.Accent[1]
                        else
                            ColorpickerInline.Color = Library.Theme.Inline
                        end
                        if Utility.OnMouse(ColorpickerInline) then
                            ColorpickerInline.Color = Library.Theme.Accent[1]
                        else
                            ColorpickerInline.Color = Library.Theme.Inline
                        end
                        
                        if Input.UserInputType == Enum.UserInputType.MouseMovement then
                            for Index, Value in pairs(Tab.Dropdowns[Side]) do
                                if Index ~= ColorpickerTitle.Text and Value then
                                    return
                                end
                            end
                            if Colorpicker.HueDragging then
                                Colorpicker:RefreshHue()
                            elseif Colorpicker.SaturationDragging then
                                Colorpicker:RefreshSaturation()
                            end
                        end
                    end)
                    --
                    Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                        
                        if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                            for Index, Value in pairs(Tab.Dropdowns[Side]) do
                                if Index ~= ColorpickerTitle.Text and Value then
                                    return
                                end
                            end
                            if Utility.OnMouse(ColorpickerInline) then
                                Colorpicker.Dropped = not Colorpicker.Dropped
                                Tab.Dropdowns[Side][ColorpickerTitle.Text] = Colorpicker.Dropped
                                Colorpicker:Drop(Colorpicker.Dropped)
                            elseif Utility.OnMouse(InternalSaturation) then
                                Colorpicker:RefreshSaturation()
                                Colorpicker.SaturationDragging = true
                            elseif Utility.OnMouse(InternalHue) then
                                Colorpicker:RefreshHue()
                                Colorpicker.HueDragging = true
                            elseif Utility.OnMouse(InternalInlineRainbow) then
                                Colorpicker.Rainbow = not Colorpicker.Rainbow
                                InternalRainbow.Color = Colorpicker.Rainbow and Library.Theme.Accent[1] or Library.Theme.Text
                                if not Colorpicker.Rainbow then
                                    Colorpicker:SetHue({Value = Colorpicker.Colors.HSV[1]})
                                    Colorpicker:SetSaturationX({Value = Colorpicker.Colors.HSV[2]})
                                    Colorpicker:SetSaturationY({Value = Colorpicker.Colors.HSV[3]})
                                end
                            elseif Utility.OnMouse(InternalOutlineHex) then
                                hexCapture.Text = InternalHex.Text:gsub("^#", "")
                                hexCapture.Size = UDim2.new(0, InternalOutlineHex.Size.X, 0, InternalOutlineHex.Size.Y)
                                hexCapture.Position = UDim2.new(0, InternalOutlineHex.Position.X, 0, InternalOutlineHex.Position.Y)
                                hexCapture.Visible = true
                                hexCapture:CaptureFocus()
                            elseif Utility.OnMouse(InternalOutlineRGB) then
                                rgbCapture.Text = InternalRGB.Text
                                rgbCapture.Size = UDim2.new(0, InternalOutlineRGB.Size.X, 0, InternalOutlineRGB.Size.Y)
                                rgbCapture.Position = UDim2.new(0, InternalOutlineRGB.Position.X, 0, InternalOutlineRGB.Position.Y)
                                rgbCapture.Visible = true
                                rgbCapture:CaptureFocus()
                            else
                                Colorpicker.Dropped = false
                                Tab.Dropdowns[Side][ColorpickerTitle.Text] = Colorpicker.Dropped
                                Colorpicker:Drop(Colorpicker.Dropped)
                            end
                        end
                    end)
                    Utility.AddConnection(UserInput.InputBegan, function(Input)
                        if Input.KeyCode == Enum.KeyCode.Return then
                            if Library._focusedTextBox == hexCapture then
                                hexCapture:ReleaseFocus()
                            elseif Library._focusedTextBox == rgbCapture then
                                rgbCapture:ReleaseFocus()
                            end
                            return
                        end
                        if Input.UserInputType ~= Enum.UserInputType.MouseButton2 then return end
                        if not Colorpicker.Dropped then return end
                        if Utility.OnMouse(InternalOutlineHex) then
                            copyColorText(InternalHex.Text)
                        elseif Utility.OnMouse(InternalOutlineRGB) then
                            copyColorText(InternalRGB.Text)
                        end
                    end)
                    --
                    Utility.AddConnection(RunService.RenderStepped, function(Input, Useless)
                        if Colorpicker.Rainbow then
                            -- Colorpicker:SetHue({Value = tick() % 2 / 2, Visual = true})
                            -- Colorpicker:SetSaturationX({Value = 0.5, Visual = true})
                            -- Colorpicker:SetSaturationY({Value = 1, Visual = true})
                            Library.Flags[Colorpicker.Flag] = Color3.fromHSV(tick() % 2 / 2, 0.5, 1)
                            Colorpicker.Callback(Color3.fromHSV(tick() % 2 / 2, 0.5, 1))
                        end
                    end)
                    --
                    Colorpicker:SetHue({Value = Colorpicker.Colors.HSV[1]})
                    Colorpicker:SetSaturationX({Value = Colorpicker.Colors.HSV[2]})
                    Colorpicker:SetSaturationY({Value = Colorpicker.Colors.HSV[3]})
                    --
                    Section.ContentAxis = Section.ContentAxis + ColorpickerBase.Size.Y + 10
                    Tab.SectionAxis = {
                        Side == "Left" and Tab.SectionAxis[1] +  ColorpickerBase.Size.Y + 10 or Tab.SectionAxis[1], 
                        Side == "Right" and Tab.SectionAxis[2] +  ColorpickerBase.Size.Y + 10 or Tab.SectionAxis[2]
                    }
                    --
                    self:UpdateSizeY(Section.ContentAxis + ColorpickerBase.Size.Y)
                    --
                    do local _r = ColorpickerTitle; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = ColorpickerInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = ColorpickerOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = ColorpickerBase; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = ColorpickerGradient; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    --
                    local popupDrawings = {
                        InternalInline, InternalOutline, InternalTopline, InternalTitle,
                        InternalBaseInline, InternalBase, InternalSaturation,
                        InternalHueInline, InternalHue, InternalOutlineHuePicker, InternalHuePicker,
                        InternalInlineHex, InternalOutlineHex, InternalHex,
                        InternalInlineRGB, InternalOutlineRGB, InternalRGB,
                        InternalInlineRainbow, InternalOutlineRainbow, InternalRainbow,
                        Cursor,
                    }
                    for _, d in ipairs(satStrips) do popupDrawings[#popupDrawings + 1] = d end
                    for _, d in ipairs(valueStrips) do popupDrawings[#popupDrawings + 1] = d end
                    for _, d in ipairs(hueStrips) do popupDrawings[#popupDrawings + 1] = d end
                    pickerPopup = {
                        Tab = Tab,
                        Get = function() return Colorpicker.Dropped end,
                        Drawings = popupDrawings,
                    }
                    Window.Popups[#Window.Popups + 1] = pickerPopup
                    Window.PopupDrawings = Window.PopupDrawings or setmetatable({}, {__mode = "k"})
                    for _, d in ipairs(popupDrawings) do
                        Window.PopupDrawings[d] = pickerPopup
                        Tab["Render"][#Tab["Render"] + 1] = d
                    end
                    Colorpicker:Drop(false)
                    --
                    return Colorpicker
                end
                --
                function Section:Dropdown(Options)
                    local Dropdown = {
                        TypeOf = "Dropdown",
                        Axis = Section.ContentAxis,
                        List = Options.List or {""},
                        ListRender = {
                            Texts = {},
                            Objects = {}
                        }, 
                        Show = true,
                        Selected = Options.Default or Options.List[1],
                        BaseSize = 16,
                        Callback = typeof(Options.Callback) == "function" and Options.Callback or function() end
                    }
                    --
                    Options.Flag = Options.Flag or "AWGWJIjgAWJIGIJAWG"
                    Library.Flags[Options.Flag] = Dropdown.Selected
                    --
                    local DropdownInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new(SectionInline.Position.X + 8, SectionInline.Position.Y + 23 + Dropdown.Axis + 16),
                        Size = Vector2.new(SectionOutline.Size.X - 12, Dropdown.BaseSize),
                        Thickness = 0,
                        Color = Library.Theme.LighterContrast,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local DropdownOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(DropdownInline.Size.X - 2, DropdownInline.Size.Y - 2),
                        Position = Vector2.new(DropdownInline.Position.X + 1, DropdownInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LighterContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local DropdownGradient = Utility.AddDrawing("Image", {
                        Size = Vector2.new(DropdownInline.Size.X - 2, DropdownInline.Size.Y - 2),
                        Position = Vector2.new(DropdownInline.Position.X + 1, DropdownInline.Position.Y + 1),
                        Data = Library.Theme.Gradient,
                        Transparency = 0.15,
                        Visible = false
                    })
                    --
                    local DropdownTitle = Utility.AddDrawing("Text", {
                        Text = Options.Title,
                        Position = Vector2.new(DropdownInline.Position.X + 2, DropdownInline.Position.Y - 16),
                        Center = false,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    local DropdownValue = Utility.AddDrawing("Text", {
                        Text = Options.Default,
                        Position = Vector2.new(DropdownOutline.Position.X + 4, DropdownOutline.Position.Y),
                        Center = false,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    local DropdownSymbol = Utility.AddDrawing("Text", {
                        Text = "+",
                        Position = Vector2.new(DropdownOutline.Position.X + DropdownOutline.Size.X - 12, DropdownOutline.Position.Y),
                        Center = false,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    local DropdownDetect = Utility.AddDrawing("Square", {
                        Thickness = 0,
                        Transparency = 0,
                        Color = Library.Theme.Hitbox, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    function Dropdown:Set(Selected)
                        for Index, Value in pairs(Dropdown.ListRender.Texts) do
                            Value.Color = Library.Theme.Text
                        end
                        Dropdown.ListRender.Texts[Selected].Color = Library.Theme.Accent[1]
                        Dropdown.Selected = Selected
                        DropdownValue.Text = Selected
                        Dropdown.Callback(Dropdown.Selected)
                        Library.Flags[Options.Flag] = Dropdown.Selected
                    end
                    --
                    function Dropdown:ShowList(State)
                        local top = SecondBorderOutline.Position.Y
                        local bottom = top + SecondBorderOutline.Size.Y
                        for Index, Value in pairs(Dropdown.ListRender.Objects) do
                            Value.Visible = State and Value.Position.Y >= top and Value.Position.Y < bottom
                        end
                        --
                        for Index, Value in pairs(Dropdown.ListRender.Texts) do
                            Value.Visible = State and Value.Position.Y >= top and Value.Position.Y < bottom
                        end
                        --
                        Tab.Dropdowns[Side][DropdownTitle.Text] = State
                    end
                    --
                    Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                        if Type == "Accent" then
                            Dropdown.ListRender.Texts[Dropdown.Selected].Color = Color
                        elseif Type == "LighterContrast" then
                            DropdownOutline.Color = Color
                            DropdownInline.Color = Color
                        elseif Type == "Text" then
                            DropdownTitle.Color = Color
                            DropdownSymbol.Color = Color
                            DropdownValue.Color = Color
                        end
                    end)
                    --
                    for Index, Value in pairs(Options.List) do
                        local SelectionInline = Utility.AddDrawing("Square", {
                            Position = Vector2.new(DropdownInline.Position.X, (DropdownInline.Position.Y + (Index * (18)))),
                            Size = Vector2.new(SectionOutline.Size.X - 12, 18),
                            Thickness = 0,
                            Color = Library.Theme.LighterContrast,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local SelectionOutline = Utility.AddDrawing("Square", {
                            Size = Vector2.new(SelectionInline.Size.X - 2, SelectionInline.Size.Y - 2),
                            Position = Vector2.new(SelectionInline.Position.X + 1, SelectionInline.Position.Y + 1),
                            Thickness = 0,
                            Color = Library.Theme.LighterContrast, --Library.Theme.Outline,
                            Visible = true,
                            Filled = true,
                            ZIndex = 3
                        })
                        --
                        local SelectionGradient = Utility.AddDrawing("Image", {
                            Size = Vector2.new(SelectionInline.Size.X - 2, SelectionInline.Size.Y - 2),
                            Position = Vector2.new(SelectionInline.Position.X + 1, SelectionInline.Position.Y + 1),
                            Data = Library.Theme.Gradient,
                            Transparency = 0.15,
                            Visible = false,
                            ZIndex = 3
                        })
                        --
                        local SelectionTitle = Utility.AddDrawing("Text", {
                            Text = Value,
                            Position = Vector2.new(SelectionInline.Position.X + 6, SelectionInline.Position.Y + 3),
                            Center = false,
                            Outline = false,
                            Font = Library.Theme.Font,
                            Size = Library.Theme.TextSize,
                            Color = Library.Theme.Text,
                            Visible = true,
                            ZIndex = 3
                        })
                        --
                        Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                            if Type == "LighterContrast" then
                                SelectionOutline.Color = Color
                                SelectionInline.Color = Color
                            elseif Type == "Text" then
                                SelectionTitle.Color = Color
                            end
                        end)
                        --
                        Utility.AddConnection(UserInput.InputChanged, function(Input, Useless)
                            if Input.UserInputType == Enum.UserInputType.MouseMovement then
                                if Utility.OnMouse(SelectionInline) then
                                    SelectionInline.Color = Library.Theme.Accent[1]
                                else
                                    SelectionInline.Color = Library.Theme.LighterContrast
                                end
                            end
                        end)
                        --
                        Dropdown.ListRender.Objects[#Dropdown.ListRender.Objects + 1] = SelectionInline
                        Dropdown.ListRender.Objects[#Dropdown.ListRender.Objects + 1] = SelectionOutline
                        Dropdown.ListRender.Objects[#Dropdown.ListRender.Objects + 1] = SelectionGradient
                        Dropdown.ListRender.Texts[Value] = SelectionTitle
                        --
                        Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                            for Index, Value in pairs(Tab.Dropdowns[Side]) do
                                if Index ~= DropdownTitle.Text and Value then
                                    return
                                end
                            end
                            if Input.UserInputType == Enum.UserInputType.MouseButton1 and Utility.OnMouse(SelectionInline) then
                                Dropdown:Set(Value)
                                Dropdown.Show = false
                                Tab.Dropdowns[Side][DropdownTitle.Text] = false
                                DropdownSymbol.Text = "+"
                                Dropdown:ShowList(false)
                            end
                        end)
                        --
                    end
                    --
                    local popupDrawings = {}
                    for _, d in ipairs(Dropdown.ListRender.Objects) do
                        popupDrawings[#popupDrawings + 1] = d
                    end
                    for _, d in pairs(Dropdown.ListRender.Texts) do
                        popupDrawings[#popupDrawings + 1] = d
                    end
                    local dropdownPopup = {
                        Tab = Tab,
                        Get = function() return Dropdown.Show end,
                        Drawings = popupDrawings,
                    }
                    Window.Popups[#Window.Popups + 1] = dropdownPopup
                    Window.PopupDrawings = Window.PopupDrawings or setmetatable({}, {__mode = "k"})
                    for _, d in ipairs(popupDrawings) do
                        Window.PopupDrawings[d] = dropdownPopup
                    end
                    --
                    DropdownDetect.Position = Vector2.new(DropdownInline.Position.X, DropdownInline.Position.Y + DropdownInline.Size.Y)
                    DropdownDetect.Size = Vector2.new(SectionOutline.Size.X - 12, (#Options.List * Dropdown.BaseSize) + Dropdown.BaseSize)
                    --
                    Dropdown:Set(Dropdown.Selected)
                    Dropdown.Show = false
                    Dropdown:ShowList(false)
                    --
                    Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                        
                        if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                            if Utility.OnMouse(DropdownInline) then
                                for Index, Value in pairs(Tab.Dropdowns[Side]) do
                                    if Index ~= DropdownTitle.Text and Value then
                                        return
                                    end
                                end
                                Dropdown.Show = not Dropdown.Show
                                Tab.Dropdowns[Side][DropdownTitle.Text] = Dropdown.Show
                                DropdownSymbol.Text = Dropdown.Show and "-" or "+"
                                Dropdown:ShowList(Dropdown.Show)
                            elseif not Utility.OnMouse(DropdownDetect) then
                                Dropdown.Show = false
                                Tab.Dropdowns[Side][DropdownTitle.Text] = Dropdown.Show
                                DropdownSymbol.Text = "+"
                                Dropdown:ShowList(false)
                            end
                        end
                    end)
                    --
                    Utility.AddConnection(UserInput.InputChanged, function(Input, Useless)
                        if Input.UserInputType == Enum.UserInputType.MouseMovement then
                            if Utility.OnMouse(DropdownInline) then
                                DropdownInline.Color = Library.Theme.Accent[1]
                            else
                                DropdownInline.Color = Library.Theme.Inline
                            end
                        end
                    end)
                    --
                    Section.ContentAxis = Section.ContentAxis + DropdownOutline.Size.Y + 20
                    Tab.SectionAxis = {
                        Side == "Left" and Tab.SectionAxis[1] + DropdownOutline.Size.Y + 20 or Tab.SectionAxis[1], 
                        Side == "Right" and Tab.SectionAxis[2] + DropdownOutline.Size.Y + 20 or Tab.SectionAxis[2]
                    }
                    --
                    self:UpdateSizeY(Section.ContentAxis + DropdownOutline.Size.Y)
                    --
                    do local _r = DropdownInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = DropdownOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = DropdownTitle; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = DropdownGradient; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = DropdownSymbol; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = DropdownValue; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    for _, d in ipairs(popupDrawings) do
                        d.Visible = false
                        Tab["Render"][#Tab["Render"] + 1] = d
                    end
                    do local _r = DropdownDetect; Tab["Render"][#Tab["Render"] + 1] = _r end
                    --
                    return Dropdown
                end
                --
                function Section:Label(Title)
                    local Label = {
                        Axis = Section.ContentAxis
                    }
                    --
                    local LabelTitle = Utility.AddDrawing("Text", {
                        Text = Title,
                        Position = Vector2.new(SectionInline.Position.X + 6, SectionInline.Position.Y + 23 + Label.Axis),
                        Center = false,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    function Label:Set(Txt)
                        LabelTitle.Text = Txt
                    end
                    --
                    Section.ContentAxis = Section.ContentAxis + LabelTitle.Size + 8
                    Tab.SectionAxis = {
                        Side == "Left" and Tab.SectionAxis[1] +  LabelTitle.Size + 8 or Tab.SectionAxis[1], 
                        Side == "Right" and Tab.SectionAxis[2] +  LabelTitle.Size + 8 or Tab.SectionAxis[2]
                    }
                    --
                    self:UpdateSizeY(Section.ContentAxis + LabelTitle.Size)
                    --
                    do local _r = LabelTitle; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    --
                    return Label
                end
                --
                function Section:TextBox(Options)
                    local Box = {
                        Axis = Section.ContentAxis,
                        Value = Options.Default or "",
                        Callback = typeof(Options.Callback) == "function" and Options.Callback or function() end,
                        Editing = false,
                    }
                    Options.Flag = Options.Flag or "PXTBOX"
                    Library.Flags[Options.Flag] = Box.Value
                    local BoxTitle = Utility.AddDrawing("Text", {
                        Text = Options.Title or "Text",
                        Position = Vector2.new(SectionInline.Position.X + 6, SectionInline.Position.Y + 23 + Box.Axis),
                        Center = false,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    local BoxInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new(SectionInline.Position.X + 8, SectionInline.Position.Y + 23 + Box.Axis + 16),
                        Size = Vector2.new(SectionOutline.Size.X - 12, 18),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true
                    })
                    local BoxOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(BoxInline.Size.X - 2, BoxInline.Size.Y - 2),
                        Position = Vector2.new(BoxInline.Position.X + 1, BoxInline.Position.Y + 1),
                        Thickness = 1,
                        Color = Library.Theme.LightContrast,
                        Visible = true,
                        Filled = false
                    })
                    local BoxValue = Utility.AddDrawing("Text", {
                        Text = tostring(Box.Value),
                        Position = Vector2.new(BoxOutline.Position.X + 4, BoxOutline.Position.Y + 1),
                        Center = false,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    local Capture = Instance.new("TextBox")
                    Capture.Name = "ParallaxTextBoxCapture"
                    Capture.ClearTextOnFocus = false
                    Capture.Text = Box.Value
                    Capture.Size = UDim2.new(0, 1, 0, 1)
                    Capture.Position = UDim2.new(0, -10, 0, -10)
                    Capture.BackgroundTransparency = 1
                    Capture.TextTransparency = 1
                    Capture.BorderSizePixel = 0
                    Capture.Parent = InputGUI
                    Library._textboxes[#Library._textboxes + 1] = Capture
                    local function refresh()
                        BoxValue.Text = tostring(Box.Value) .. (Box.Editing and "|" or "")
                    end
                    function Box:Set(val)
                        Box.Value = tostring(val or "")
                        Library.Flags[Options.Flag] = Box.Value
                        if Capture.Text ~= Box.Value then Capture.Text = Box.Value end
                        refresh()
                        Box.Callback(Box.Value)
                    end
                    refresh()
                    Capture.Focused:Connect(function()
                        Box.Editing = true
                        Library._focusedTextBox = Capture
                        if Capture.Text ~= Box.Value then Capture.Text = Box.Value end
                        refresh()
                    end)
                    Capture.FocusLost:Connect(function()
                        Box.Editing = false
                        if Library._focusedTextBox == Capture then Library._focusedTextBox = nil end
                        Box:Set(Capture.Text)
                    end)
                    Utility.AddConnection(UserInput.InputBegan, function(Input)
                        if Input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
                        if not BoxInline.Visible or not Utility.OnMouse(BoxInline) then return end
                        for Index, Value in pairs(Tab.Dropdowns[Side]) do
                            if Value then return end
                        end
                        Capture:CaptureFocus()
                    end)
                    Utility.AddConnection(RunService.RenderStepped, function()
                        if Box.Editing and Capture.Text ~= Box.Value then
                            Box.Value = Capture.Text
                            Library.Flags[Options.Flag] = Box.Value
                            refresh()
                            Box.Callback(Box.Value)
                        end
                        BoxInline.Color = Library.Theme.Inline
                        BoxOutline.Color = Library.Theme.LightContrast
                        BoxValue.Color = Library.Theme.Text
                        BoxValue.Position = Vector2.new(BoxOutline.Position.X + 4, BoxOutline.Position.Y + 1)
                    end)
                    Section.ContentAxis = Section.ContentAxis + BoxInline.Size.Y + 22
                    Tab.SectionAxis = {
                        Side == "Left" and Tab.SectionAxis[1] + BoxInline.Size.Y + 22 or Tab.SectionAxis[1],
                        Side == "Right" and Tab.SectionAxis[2] + BoxInline.Size.Y + 22 or Tab.SectionAxis[2]
                    }
                    self:UpdateSizeY(Section.ContentAxis + BoxInline.Size.Y)
                    do local _r = BoxTitle; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = BoxInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = BoxOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = BoxValue; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    return Box
                end
                --
                function Section:Keybind(Options)
                    local Keybind = {
                        Axis = Section.ContentAxis,
                        Title = Options.Title and Options.Title or "LOL",
                        EnumType = Options.Key.EnumType == Enum.KeyCode and "KeyCode" or "UserInputType",
                        Key = Options.Key or Enum.UserInputType.MouseButton2,
                        StateType = Options.StateType or "Hold",
                        State = false,
                        Shorten = "",
                        Binding = false,
                        Dropped = false,
                        Callback = typeof(Options.Callback) == "function" and Options.Callback or function() end
                    }
                    Options.Flag = Options.Flag or ("PXK_" .. Keybind.Title)
                    Library.Flags[Options.Flag] = Keybind.Key.Name
                    Library.Flags[Options.Flag .. "Mode"] = Keybind.StateType
                    --
                    if Keybind.StateType == "Always" then
                        Keybind.Callback(Keybind.State, Keybind.Key)
                    end
                    --
                    Keybind.Shorten = Library.Keys.Shortened[Keybind.Key.Name] or Keybind.Key.Name
                    Keybind.ShowRender = ("[%s] %s"):format(Keybind.Shorten, Options.Title)
                    local function addBind()
                        local line = "\n" .. Keybind.ShowRender
                        if not string.find(Window.BindList, line, 1, true) then
                            Window.BindList = Window.BindList .. line
                        end
                    end
                    local function removeBind()
                        Window.BindList = string.gsub(Window.BindList, "\n%[" .. Keybind.Shorten .. "%] " .. Options.Title, "")
                    end
                    --
                    local KeybindTitle = Utility.AddDrawing("Text", {
                        Text = Options.Title,
                        Position = Vector2.new(SectionInline.Position.X + 6, SectionInline.Position.Y + 26 + Keybind.Axis),
                        Center = false,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    local KeybindInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new(SectionInline.Position.X + SectionInline.Size.X - 40 - 6, SectionInline.Position.Y + 23 + Keybind.Axis + 2),
                        Size = Vector2.new(40, 14),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local KeybindOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(KeybindInline.Size.X - 2, KeybindInline.Size.Y - 2),
                        Position = Vector2.new(KeybindInline.Position.X + 1, KeybindInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local KeybindGradient = Utility.AddDrawing("Image", {
                        Size = Vector2.new(KeybindInline.Size.X - 2, KeybindInline.Size.Y - 2),
                        Position = Vector2.new(KeybindInline.Position.X + 1, KeybindInline.Position.Y + 1),
                        Data = Library.Theme.Gradient,
                        Transparency = 1,
                        Visible = true
                    })
                    Utility.TagKeybind(KeybindInline, KeybindGradient, Options.Title, Keybind, Options.Flag)
                    --
                    local KeybindValue = Utility.AddDrawing("Text", {
                        Text = Keybind.Shorten,
                        Position = Vector2.new(KeybindInline.Position.X + (KeybindInline.Size.X / 2), KeybindInline.Position.Y),
                        Center = true,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    local KeybindHoldInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new(SectionInline.Position.X + SectionInline.Size.X + 2 - 6, SectionInline.Position.Y + 23 + Keybind.Axis + 2),
                        Size = Vector2.new(60, 16),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local KeybindHoldOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(KeybindHoldInline.Size.X - 2, KeybindHoldInline.Size.Y - 2),
                        Position = Vector2.new(KeybindHoldInline.Position.X + 1, KeybindHoldInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local KeybindHoldGradient = Utility.AddDrawing("Image", {
                        Size = Vector2.new(KeybindHoldInline.Size.X - 2, KeybindHoldInline.Size.Y - 2),
                        Position = Vector2.new(KeybindHoldInline.Position.X + 1, KeybindHoldInline.Position.Y + 1),
                        Data = Library.Theme.Gradient,
                        Transparency = 1,
                        Visible = true
                    })
                    --
                    local KeybindHoldValue = Utility.AddDrawing("Text", {
                        Text = "Hold",
                        Position = Vector2.new(KeybindHoldInline.Position.X + (KeybindHoldInline.Size.X / 2), KeybindHoldInline.Position.Y),
                        Center = true,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    local KeybindToggleInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new(SectionInline.Position.X + SectionInline.Size.X + 2 - 6, SectionInline.Position.Y + 23 + Keybind.Axis + 2 + 18),
                        Size = Vector2.new(60, 16),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local KeybindToggleOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(KeybindToggleInline.Size.X - 2, KeybindToggleInline.Size.Y - 2),
                        Position = Vector2.new(KeybindToggleInline.Position.X + 1, KeybindToggleInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local KeybindToggleGradient = Utility.AddDrawing("Image", {
                        Size = Vector2.new(KeybindToggleInline.Size.X - 2, KeybindToggleInline.Size.Y - 2),
                        Position = Vector2.new(KeybindToggleInline.Position.X + 1, KeybindToggleInline.Position.Y + 1),
                        Data = Library.Theme.Gradient,
                        Transparency = 1,
                        Visible = true
                    })
                    --
                    local KeybindToggleValue = Utility.AddDrawing("Text", {
                        Text = "Toggle",
                        Position = Vector2.new(KeybindToggleInline.Position.X + (KeybindToggleInline.Size.X / 2), KeybindToggleInline.Position.Y),
                        Center = true,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    local KeybindAlwaysInline = Utility.AddDrawing("Square", {
                        Position = Vector2.new(SectionInline.Position.X + SectionInline.Size.X + 2 - 6, SectionInline.Position.Y + 23 + Keybind.Axis + 2 + 34),
                        Size = Vector2.new(60, 16),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local KeybindAlwaysOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(KeybindAlwaysInline.Size.X - 2, KeybindAlwaysInline.Size.Y - 2),
                        Position = Vector2.new(KeybindAlwaysInline.Position.X + 1, KeybindAlwaysInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.LightContrast, --Library.Theme.Outline,
                        Visible = true,
                        Filled = true
                    })
                    --
                    local KeybindAlwaysGradient = Utility.AddDrawing("Image", {
                        Size = Vector2.new(KeybindAlwaysInline.Size.X - 2, KeybindAlwaysInline.Size.Y - 2),
                        Position = Vector2.new(KeybindAlwaysInline.Position.X + 1, KeybindAlwaysInline.Position.Y + 1),
                        Data = Library.Theme.Gradient,
                        Transparency = 1,
                        Visible = true
                    })
                    --
                    local KeybindAlwaysValue = Utility.AddDrawing("Text", {
                        Text = "Always",
                        Position = Vector2.new(KeybindAlwaysInline.Position.X + (KeybindAlwaysInline.Size.X / 2), KeybindAlwaysInline.Position.Y),
                        Center = true,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Color = Library.Theme.Text,
                        Visible = true,
                        ZIndex = 2
                    })
                    --
                    for _, d in ipairs({KeybindHoldInline, KeybindHoldOutline, KeybindHoldGradient, KeybindHoldValue, KeybindToggleInline, KeybindToggleOutline, KeybindToggleGradient, KeybindToggleValue, KeybindAlwaysInline, KeybindAlwaysOutline, KeybindAlwaysGradient, KeybindAlwaysValue}) do
                        d.ZIndex = d.ZIndex + 8
                    end
                    function Keybind:Drop(State)
                        KeybindHoldInline.Visible = State
                        KeybindHoldOutline.Visible = State
                        KeybindHoldGradient.Visible = State
                        KeybindHoldValue.Visible = State

                        KeybindToggleInline.Visible = State
                        KeybindToggleOutline.Visible = State
                        KeybindToggleGradient.Visible = State
                        KeybindToggleValue.Visible = State

                        KeybindAlwaysInline.Visible = State
                        KeybindAlwaysOutline.Visible = State
                        KeybindAlwaysGradient.Visible = State
                        KeybindAlwaysValue.Visible = State
                    end
                    --
                    function Keybind:SetStateType(State)
                        if State == "Hold" then
                            Keybind.StateType = "Hold"

                            KeybindAlwaysValue.Color = Library.Theme.Text
                            KeybindToggleValue.Color = Library.Theme.Text
                            KeybindHoldValue.Color = Library.Theme.Accent[1]
                        elseif State == "Toggle" then
                            Keybind.StateType = "Toggle"

                            KeybindAlwaysValue.Color = Library.Theme.Text
                            KeybindToggleValue.Color = Library.Theme.Accent[1]
                            KeybindHoldValue.Color = Library.Theme.Text
                        else
                            Keybind.StateType = "Always"

                            KeybindAlwaysValue.Color = Library.Theme.Accent[1]
                            KeybindToggleValue.Color = Library.Theme.Text
                            KeybindHoldValue.Color = Library.Theme.Text

                            Keybind.State = true
                            Keybind.Callback(Keybind.State, Keybind.Key)
                        end
                        Library.Flags[Options.Flag .. "Mode"] = Keybind.StateType
                    end
                    --
                    Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                        
                        if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                            if Keybind.Binding then
                                removeBind()
                                Keybind.Binding = false
                                Keybind._skipNext = true
                                Keybind.Key = Enum.UserInputType.MouseButton1
                                Keybind.EnumType = "UserInputType"
                                Keybind.Shorten = Library.Keys.Shortened[Keybind.Key.Name] or Keybind.Key.Name
                                Keybind.ShowRender = ("[%s] %s"):format(Keybind.Shorten, Options.Title)
                                addBind()
                                Library.Flags[Options.Flag] = Keybind.Key.Name
                                KeybindValue.Text = Keybind.Binding and "[...]" or Keybind.Shorten
                            end
                            if Utility.OnMouse(KeybindInline) then
                                for Index, Value in pairs(Tab.Dropdowns[Side]) do
                                    if Index ~= KeybindTitle.Text and Value then
                                        return
                                    end
                                end
                                if Keybind.Binding then
                                    Keybind.Binding = false
                                    KeybindValue.Text = Keybind.Shorten
                                else
                                    Keybind.Binding = true
                                    KeybindValue.Text = Keybind.Binding and "[...]" or Keybind.Shorten
                                end
                            end
                            if Utility.OnMouse(KeybindHoldInline) then
                                Keybind:SetStateType("Hold")
                            end
                            if Utility.OnMouse(KeybindToggleInline) then
                                Keybind:SetStateType("Toggle")
                            end
                            if Utility.OnMouse(KeybindAlwaysInline) then
                                Keybind:SetStateType("Always")
                            end
                        elseif Input.UserInputType == Enum.UserInputType.Keyboard then
                            if Keybind.Binding then
                                removeBind()
                                Keybind.Binding = false
                                Keybind._skipNext = true
                                Keybind.Key = Input.KeyCode
                                Keybind.EnumType = "KeyCode"
                                Keybind.Shorten = Library.Keys.Shortened[Keybind.Key.Name] or Keybind.Key.Name
                                Keybind.ShowRender = ("[%s] %s"):format(Keybind.Shorten, Options.Title)
                                addBind()
                                Library.Flags[Options.Flag] = Keybind.Key.Name
                                KeybindValue.Text = Keybind.Binding and "[...]" or Keybind.Shorten
                            end
                        elseif Input.UserInputType == Enum.UserInputType.MouseButton2 then
                            if Keybind.Binding then
                                removeBind()
                                Keybind.Binding = false
                                Keybind._skipNext = true
                                Keybind.Key = Enum.UserInputType.MouseButton2
                                Keybind.EnumType = "UserInputType"
                                Keybind.Shorten = Library.Keys.Shortened[Keybind.Key.Name] or Keybind.Key.Name
                                Keybind.ShowRender = ("[%s] %s"):format(Keybind.Shorten, Options.Title)
                                addBind()
                                Library.Flags[Options.Flag] = Keybind.Key.Name
                                KeybindValue.Text = Keybind.Binding and "[...]" or Keybind.Shorten
                            end
                            if Utility.OnMouse(KeybindInline) then
                                Keybind.Dropped = not Keybind.Dropped
                                Keybind:Drop(Keybind.Dropped)
                            end
                        end
                    end)
                    --
                    Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                        if Library._focusedTextBox or Useless then return end
                        if Keybind._skipNext then Keybind._skipNext = false return end
                        if (Keybind.EnumType == "KeyCode" and Input.KeyCode == Keybind.Key) or (Keybind.EnumType == "UserInputType" and Input.UserInputType == Keybind.Key) then
                            if Keybind.StateType == "Toggle" then
                                Keybind.State = not Keybind.State
                            elseif Keybind.StateType == "Hold" then
                                Keybind.State = true
                            end
                            Keybind.Callback(Keybind.State, Keybind.Key)
                        end
                    end)
                    --
                    Keybind:SetStateType(Keybind.StateType)
                    addBind()
                    --
                    Utility.AddConnection(UserInput.InputEnded, function(Input, Useless)
                        if Library._focusedTextBox then return end
                        if (Keybind.EnumType == "KeyCode" and Input.KeyCode == Keybind.Key) or (Keybind.EnumType == "UserInputType" and Input.UserInputType == Keybind.Key) then
                            if Keybind.StateType == "Hold" then
                                Keybind.State = false
                                Keybind.Callback(Keybind.State, Keybind.Key)
                            end
                        end
                    end)
                    --
                    Keybind:Drop(false)
                    Utility.AddConnection(RunService.RenderStepped, function()
                        if Keybind.Dropped and Window.SelectedTab ~= Tab.CurrentTab then
                            Keybind.Dropped = false
                            Keybind:Drop(false)
                            Tab.Dropdowns["Left"][KeybindTitle.Text] = false
                            Tab.Dropdowns["Right"][KeybindTitle.Text] = false
                        end
                    end)
                    --
                    Section.ContentAxis = Section.ContentAxis + KeybindInline.Size.Y + 8
                    Tab.SectionAxis = {
                        Side == "Left" and Tab.SectionAxis[1] +  KeybindInline.Size.Y + 8 or Tab.SectionAxis[1], 
                        Side == "Right" and Tab.SectionAxis[2] +  KeybindInline.Size.Y + 8 or Tab.SectionAxis[2]
                    }
                    --
                    self:UpdateSizeY(Section.ContentAxis + KeybindInline.Size.Y)
                    --
                    do local _r = KeybindTitle; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = KeybindInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = KeybindOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = KeybindValue; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = KeybindGradient; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    --
                    return Keybind
                end
                --
                return Section
            end
            --
            Utility.AddConnection(UserInput.InputBegan, function(Input, Useless)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 and Utility.OnMouse(TabInline) then
                    task.spawn(function()
                        --[[
                            local Speed = 4
                            local Distance = (TabLine.Position.X - TabOutline.Position.X < 0) and 1 + (Tab.CurrentTab + (#self.Tabs - self.SelectedTab)) * Speed or 1 + ((#self.Tabs - Tab.CurrentTab) + self.SelectedTab) * Speed
                            local Calculation = (TabLine.Position.X - TabOutline.Position.X < 0) and Distance or -Distance
                            for Index = TabLine.Position.X, TabOutline.Position.X, Calculation do
                                TabLine.Position = Vector2.new(Index, TabLine.Position.Y)
                                task.wait()
                            end
                            TabLine.Size = Vector2.new(TabOutline.Size.X, 1)
                            TabLine.Position = Vector2.new(TabOutline.Position.X, TabLine.Position.Y)
                        ]]
                        
                        self:SwitchTab(Tab)
                    end)
                end
            end)
            --
            function Tab:AddPlayerlist()
                local PlayerList = {
                    PlayersInList = 0
                }
                --
                local PlayerListTabInline = Utility.AddDrawing("Square", {
                    Size = Vector2.new(SecondBorderOutline.Size.X - 16, 40),
                    Position = Vector2.new(SecondBorderOutline.Position.X + 8, SecondBorderOutline.Position.Y + 6),
                    Thickness = 0,
                    Color = Library.Theme.Inline,
                    Visible = true,
                    Filled = true
                })
                --
                local PlayerListTabOutline = Utility.AddDrawing("Square", {
                    Size = Vector2.new(PlayerListTabInline.Size.X - 2, PlayerListTabInline.Size.Y - 2),
                    Position = Vector2.new(PlayerListTabInline.Position.X + 1, PlayerListTabInline.Position.Y + 1),
                    Thickness = 0,
                    Color = Library.Theme.Outline,
                    Visible = true,
                    Filled = true
                })
                --
                local PlayerListPage = Utility.AddDrawing("Square", {
                    Size = Vector2.new(PlayerListTabOutline.Size.X - 4, PlayerListTabOutline.Size.Y - 4),
                    Position = Vector2.new(PlayerListTabOutline.Position.X + 2, PlayerListTabOutline.Position.Y + 2),
                    Thickness = 0,
                    Color = Library.Theme.DarkContrast,
                    Visible = true,
                    Filled = true
                })
                --
                local PlayerListTopline = Utility.AddDrawing("Square", {
                    Size = Vector2.new(PlayerListTabOutline.Size.X, 1),
                    Position = Vector2.new(PlayerListTabOutline.Position.X, PlayerListTabOutline.Position.Y),
                    Thickness = 0,
                    Color = Library.Theme.Accent[1],
                    Visible = true,
                    Filled = true
                })
                --
                local PlayerListTitle = Utility.AddDrawing("Text", {
                    Text = "Player List",
                    Outline = false,
                    Font = Library.Theme.Font,
                    Size = Library.Theme.TextSize,
                    Position = Vector2.new(PlayerListTabInline.Position.X + 4, PlayerListTabInline.Position.Y + 4),
                    Color = Library.Theme.Text,
                    Visible = true
                })
                --
                local PlayerListName = Utility.AddDrawing("Text", {
                    Text = "Name",
                    Outline = false,
                    Font = Library.Theme.Font,
                    Size = Library.Theme.TextSize,
                    Position = Vector2.new(PlayerListTabInline.Position.X + 6, PlayerListTabInline.Position.Y + 20),
                    Color = Library.Theme.Text,
                    Visible = true
                })
                --
                local PlayerListTeam = Utility.AddDrawing("Text", {
                    Text = "Team",
                    Outline = false,
                    Font = Library.Theme.Font,
                    Size = Library.Theme.TextSize,
                    Position = Vector2.new(PlayerListTabInline.Position.X + 182, PlayerListTabInline.Position.Y + 20),
                    Color = Library.Theme.Text,
                    Visible = true
                })
                --
                local PlayerListStatus = Utility.AddDrawing("Text", {
                    Text = "Status",
                    Outline = false,
                    Font = Library.Theme.Font,
                    Size = Library.Theme.TextSize,
                    Position = Vector2.new(PlayerListTabInline.Position.X + 334, PlayerListTabInline.Position.Y + 20),
                    Color = Library.Theme.Text,
                    Visible = true
                })
                --
                function PlayerList:RefreshList(Int)
                    PlayerListTabInline.Size = Vector2.new(SecondBorderOutline.Size.X - 16, (22 * Int) + 37)
                    --
                    PlayerListTabOutline.Size = Vector2.new(PlayerListTabInline.Size.X - 2, PlayerListTabInline.Size.Y - 2)
                    PlayerListTabOutline.Position = Vector2.new(PlayerListTabInline.Position.X + 1, PlayerListTabInline.Position.Y + 1)
                    --
                    PlayerListPage.Size = Vector2.new(PlayerListTabOutline.Size.X - 4, PlayerListTabOutline.Size.Y - 4)
                    PlayerListPage.Position = Vector2.new(PlayerListTabOutline.Position.X + 2, PlayerListTabOutline.Position.Y + 2)
                end
                --
                function PlayerList:AddPlayer(Player)
                    PlayerList.PlayersInList += 1
                    local CurrentList, Removed = PlayerList.PlayersInList, false
                    --
                    local PlayerTabInline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(PlayerListTabInline.Size.X - 2, 22),
                        Position = Vector2.new(PlayerListTabInline.Position.X + 1, (PlayerListTabInline.Position.Y + 15) + (PlayerList.PlayersInList * 22)),
                        Thickness = 0,
                        Color = Library.Theme.Inline,
                        Visible = Window.SelectedTab == "Settings",
                        Filled = true
                    })
                    --
                    local PlayerTabOutline = Utility.AddDrawing("Square", {
                        Size = Vector2.new(PlayerTabInline.Size.X - 2, PlayerTabInline.Size.Y - 2),
                        Position = Vector2.new(PlayerTabInline.Position.X + 1, PlayerTabInline.Position.Y + 1),
                        Thickness = 0,
                        Color = Library.Theme.Outline,
                        Visible = Window.SelectedTab == "Settings",
                        Filled = true
                    })
                    --
                    local PlayerName = Utility.AddDrawing("Text", {
                        Text = Player.Name,
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Position = Vector2.new(PlayerTabInline.Position.X + 4, PlayerTabInline.Position.Y + 4),
                        Color = Library.Theme.Text,
                        Visible = Window.SelectedTab == "Settings"
                    })
                    --
                    local PlayerTeam = Utility.AddDrawing("Text", {
                        Text = Player.Team ~= nil and Player.Team.Name or "Neutral",
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Position = Vector2.new(PlayerTabInline.Position.X + 180, PlayerTabInline.Position.Y + 4),
                        Color = Player.Team ~= nil and Player.TeamColor.Color or Library.Theme.TextInactive,
                        Visible = Window.SelectedTab == "Settings"
                    })
                    --
                    local PlayerStatus = Utility.AddDrawing("Text", {
                        Text = Player == LocalPlayer and "Client" or "None",
                        Outline = false,
                        Font = Library.Theme.Font,
                        Size = Library.Theme.TextSize,
                        Position = Vector2.new(PlayerTabInline.Position.X + 330, PlayerTabInline.Position.Y + 4),
                        Color = Player == LocalPlayer and Library.Theme.Accent[1] or Library.Theme.Text,
                        Visible = Window.SelectedTab == "Settings"
                    })
                    --
                    do local _r = PlayerTabInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = PlayerTabOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = PlayerName; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = PlayerTeam; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    do local _r = PlayerStatus; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                    --
                    self:RefreshList(CurrentList)
                    --
                    Utility.AddConnection(Library.Communication.Event, function(Type, User)
                        if Type == "RemovePlayer" then
                            if User == Player.Name then
                                Tab:RemoveDrawing(PlayerTabInline)
                                Tab:RemoveDrawing(PlayerTabOutline)
                                Tab:RemoveDrawing(PlayerName)
                                Tab:RemoveDrawing(PlayerTeam)
                                Tab:RemoveDrawing(PlayerStatus)
                                --
                                --[[
                                    Utility.RemoveDrawing(PlayerTabInline)
                                    Utility.RemoveDrawing(PlayerTabOutline)
                                    Utility.RemoveDrawing(PlayerName)
                                    Utility.RemoveDrawing(PlayerTeam)
                                    Utility.RemoveDrawing(PlayerStatus)
                                ]]
                            end
                            CurrentList -= 1
                            self:RefreshList(CurrentList)
                        end
                    end)
                end
                --
                function PlayerList:RemovePlayer(Player)
                    PlayerList[Player.Name] = {}
                    --
                    Library.Communication:Fire("RemovePlayer", Player.Name)
                    --
                    PlayerList.PlayersInList -= 1
                    self:RefreshList(PlayerList.PlayersInList)
                end
                --
                do local _r = PlayerListTabInline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                do local _r = PlayerListTabOutline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                do local _r = PlayerListTopline; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                do local _r = PlayerListName; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                do local _r = PlayerListTeam; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                do local _r = PlayerListStatus; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                do local _r = PlayerListPage; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                do local _r = PlayerListTitle; _r.Visible = (Window.SelectedTab == Tab.CurrentTab); Tab["Render"][#Tab["Render"] + 1] = _r end
                --
                return PlayerList
            end
            --
            Tab["TabInline"] = TabInline
            Tab["TabOutline"] = TabOutline
            Tab["TabTitle"] = TabTitle
            Window.NonContent[TabInline] = true
            Window.NonContent[TabOutline] = true
            Window.NonContent[TabTitle] = true
            --
            Tab:Install()
            --
            Window.LastTab = TabInline
            self.Tabs[#self.Tabs + 1] = Tab
            -- self:RefreshPages()
            Tab["Render"] = {}
            return Tab
        end
        --
        function Window:AddSettingsTab(Additional)
            Additional = typeof(Additional) == "function" and Additional or function() end

            local LocalTheme = {
                Accent = Library.Theme.Accent[1],
                Outline = Color3.fromHex("#000005"),
                Inline = Color3.fromHex("#323232"),
                LightContrast = Color3.fromHex("#202020"),
                DarkContrast = Color3.fromHex("#191919"),
                Text = Color3.fromHex("#e8e8e8"),
                TextInactive = Color3.fromHex("#aaaaaa")
            }

            local Settings = Window:Tab("Settings")

            local Theme = Settings:Section("Theme", "Left")
            
            Theme:Colorpicker({Title = "Accent", Color = LocalTheme.Accent, Flag = "UIAccent", Callback = function(Color)
                Library:UpdateTheme({
                    Accent = Color
                })
                LocalTheme.Accent = Color
            end})
            
            Theme:Colorpicker({Title = "Outline", Color = LocalTheme.Outline, Flag = "UIOutline", Callback = function(Color)
                Library:UpdateTheme({
                    Outline = Color
                })
                LocalTheme.Outline = Color
            end})
            
            Theme:Colorpicker({Title = "Inline", Color = LocalTheme.Inline, Flag = "UIInline", Callback = function(Color)
                Library:UpdateTheme({
                    Inline = Color
                })
                LocalTheme.Inline = Color
            end})
            
            Theme:Colorpicker({Title = "Inline Contrast", Color = LocalTheme.LightContrast, Flag = "UILightContrast", Callback = function(Color)
                Library:UpdateTheme({
                    LightContrast = Color
                })
                LocalTheme.LightContrast = Color
            end})
            
            Theme:Colorpicker({Title = "Dark Contrast", Color = LocalTheme.DarkContrast, Flag = "UIDarkContrast", Callback = function(Color)
                Library:UpdateTheme({
                    DarkContrast = Color
                })
                LocalTheme.DarkContrast = Color
            end})
            
            Theme:Colorpicker({Title = "Text", Color = LocalTheme.Text, Flag = "UIText", Callback = function(Color)
                Library:UpdateTheme({
                    Text = Color
                })
                LocalTheme.Text = Color
            end})
            
            Theme:Colorpicker({Title = "Text Inactive", Color = LocalTheme.TextInactive, Flag = "UITextInactive", Callback = function(Color)
                Library:UpdateTheme({
                    TextInactive = Color
                })
                LocalTheme.TextInactive = Color
            end})
            
            Theme:Dropdown({
                Title = "Theme",
                List = {"Default", "Neverlose", "Fatality", "Aimware", "Onetap", "Vape", "Gamesesne", "OldAbyss"},
                Default = "Default",
                Callback = function(Choosen)
                    if Choosen == "Default" then
                        Library:UpdateTheme({
                            Accent = Color3.fromHex("#7583fa"),
                            Outline = Color3.fromHex("#000005"),
                            Inline = Color3.fromHex("#323232"),
                            LightContrast = Color3.fromHex("#202020"),
                            DarkContrast = Color3.fromHex("#191919"),
                            Text = Color3.fromHex("#e8e8e8"),
                            TextInactive = Color3.fromHex("#aaaaaa")
                        })
                    elseif Choosen == "Neverlose" then
                        Library:UpdateTheme({
                            Outline = Color3.fromHex("#000005"),
                            Inline = Color3.fromHex("#0a1e28"),
                            Accent = Color3.fromHex("#00b4f0"),
                            Text = Color3.fromHex("#ffffff"),
                            TextInactive = Color3.fromHex("#afafaf"),
                            LightContrast = Color3.fromHex("#000f1e"),
                            DarkContrast = Color3.fromHex("#050514"),
                        })
                    elseif Choosen == "Octohook" then
                        Library:UpdateTheme({
                            Outline = Color3.fromHex("#000000"),
                            Inline = Color3.fromHex("#3c3c3c"),
                            Accent = Color3.fromHex("#8f4b67"),
                            Text = Color3.fromHex("#ffffff"),
                            TextInactive = Color3.fromHex("#afafaf"),
                            LightContrast = Color3.fromHex("#171717"),
                            DarkContrast = Color3.fromHex("#121112"),
                        })
                    elseif Choosen == "Fatality" then
                        Library:UpdateTheme({
                            Outline = Color3.fromHex("#322850"),
                            Inline = Color3.fromHex("#3c3c3c"),
                            Accent = Color3.fromHex("#f00f50"),
                            Text = Color3.fromHex("#c8c8ff"),
                            TextInactive = Color3.fromHex("#afafaf"),
                            LightContrast = Color3.fromHex("#231946"),
                            DarkContrast = Color3.fromHex("#191432"),
                        })
                    elseif Choosen == "Aimware" then
                        Library:UpdateTheme({
                            Outline = Color3.fromHex("#000005"),
                            Inline = Color3.fromHex("#373737"),
                            Accent = Color3.fromHex("#c82828"),
                            Text = Color3.fromHex("#e8e8e8"),
                            TextInactive = Color3.fromHex("#afafaf"),
                            LightContrast = Color3.fromHex("#2b2b2b"),
                            DarkContrast = Color3.fromHex("#191919"),
                        })
                    elseif Choosen == "Onetap" then
                        Library:UpdateTheme({
                            Outline = Color3.fromHex("#000000"),
                            Inline = Color3.fromHex("#4e5158"),
                            Accent = Color3.fromHex("#dda85d"),
                            Text = Color3.fromHex("#d6d9e0"),
                            TextInactive = Color3.fromHex("#afafaf"),
                            LightContrast = Color3.fromHex("#2c3037"),
                            DarkContrast = Color3.fromHex("#1f2125"),
                        })
                    elseif Choosen == "Vape" then
                        Library:UpdateTheme({
                            Outline = Color3.fromHex("#0a0a0a"),
                            Inline = Color3.fromHex("#363636"),
                            Accent = Color3.fromHex("#26866a"),
                            Text = Color3.fromHex("#d6d9e0"),
                            TextInactive = Color3.fromHex("#afafaf"),
                            LightContrast = Color3.fromHex("#1f1f1f"),
                            DarkContrast = Color3.fromHex("#1a1a1a"),
                        })
                    elseif Choosen == "Gamesesne" then
                        Library:UpdateTheme({
                            Outline = Color3.fromHex("#000000"),
                            Inline = Color3.fromHex("#4e5158"),
                            Accent = Color3.fromHex("#a7d94d"),
                            Text = Color3.fromHex("#ffffff"),
                            TextInactive = Color3.fromHex("#afafaf"),
                            LightContrast = Color3.fromHex("#171717"),
                            DarkContrast = Color3.fromHex("#0c0c0c"),
                        })
                    elseif Choosen == "OldAbyss" then
                        Library:UpdateTheme({
                            Outline = Color3.fromHex("#0a0a0a"),
                            Inline = Color3.fromHex("#322850"),
                            Accent = Color3.fromHex("#8c87b4"),
                            Text = Color3.fromHex("#ffffff"),
                            TextInactive = Color3.fromHex("#afafaf"),
                            LightContrast = Color3.fromHex("#1e1e1e"),
                            DarkContrast = Color3.fromHex("#141414"),
                        })
                    end
                end
            })
            
            local ClickGUI = Settings:Section("Click GUI", "Right")
            
            ClickGUI:Toggle({
                Title = "Enable Anime",
                Callback = function(State)
                    Window.ToggleAnime(State)
                end
            })
            
            ClickGUI:Dropdown({
                Title = "Anime",
                List = {"Astolfo", "Violet", "Rem", "Aiko", "Asuka"},
                Default = "Astolfo",
                Callback = function(Name)
                    Window.ChangeAnime(Name)
                end
            })

            ClickGUI:Button({
                Title = "Self Destruct",
                Callback = function()
                    Library.SelfDestruct()
                    Additional()
                end
            })

            return Settings
        end
        --
        function Window.Watermark(Title)
            local Watermark = {
                Title = Title,
                FPS = 60,
                Visible = true
            }
            --
            local WindowOutline = Utility.AddDrawing("Square", {
                Size = Vector2.new(475, 24),
                Position = Vector2.new(150, 8),
                Thickness = 0,
                Color = Library.Theme.Outline,
                Visible = true,
                Filled = true
            }, Library.Watermark)
            --
            local WatermarkIcon = Utility.AddDrawing("Image", {
                Size = Vector2.new(18, 20),
                Position = Vector2.new(WindowOutline.Position.X + 2, WindowOutline.Position.Y + 2),
                Transparency = 1,
                ZIndex = 3,
                Visible = true,
                Data = Library.Theme.Logo
            }, Library.Watermark)
            --
            local WindowOutlineBorder = Utility.AddDrawing("Square", {
                Size = Vector2.new(WindowOutline.Size.X - 2, WindowOutline.Size.Y - 2),
                Position = Vector2.new(WindowOutline.Position.X + 1, WindowOutline.Position.Y + 1),
                Thickness = 0,
                Color = Library.Theme.Accent[1],
                Visible = false,
                Filled = true
            }, Library.Watermark)
            --
            local WindowFrame = Utility.AddDrawing("Square", {
                Size = Vector2.new(WindowOutlineBorder.Size.X - 2, WindowOutlineBorder.Size.Y - 2),
                Position = Vector2.new(WindowOutlineBorder.Position.X + 1, WindowOutlineBorder.Position.Y + 1),
                Thickness = 0,
                Transparency = 1,
                Color = Library.Theme.DarkContrast,
                Visible = true,
                Filled = true
            }, Library.Watermark)
            --
            local WindowTopline = Utility.AddDrawing("Square", {
                Size = Vector2.new(WindowOutlineBorder.Size.X, 1),
                Position = Vector2.new(WindowOutlineBorder.Position.X, WindowOutlineBorder.Position.Y),
                Thickness = 0,
                Color = Library.Theme.Accent[1],
                Visible = true,
                Filled = true
            }, Library.Watermark)
            --
            Utility.AddConnection(Library.Communication.Event, function(Type, Color)
                if Type == "Accent" then
                    WindowOutlineBorder.Color = Color
                    WindowTopline.Color = Color
                end
            end)
            --
            local WindowImage = Utility.AddDrawing("Image", {
                Size = WindowFrame.Size,
                Position = WindowFrame.Position,
                Transparency = 1, 
                Visible = true,
                Data = Library.Theme.Gradient
            }, Library.Watermark)
            --
            local WindowTitle = Utility.AddDrawing("Text", {
                Font = Library.Theme.Font,
                Size = Library.Theme.TextSize,
                Color = Library.Theme.Text,
                Text = Watermark.Title .. " | " .. ("%s, %s, %s"):format(os.date("%B"), os.date("%d"), os.date("%Y")),
                Position = Vector2.new(WindowFrame.Position.X + (WindowFrame.Size.X / 2), WindowOutlineBorder.Position.Y + 4),
                Visible = true,
                Center = false,
                Outline = false
            }, Library.Watermark)
            --
            WindowOutline.Size = Vector2.new(WindowTitle.TextBounds.X + 19, 20)
            WindowTopline.Size = Vector2.new(WindowOutline.Size.X - 2, 2)
            WindowFrame.Size = Vector2.new(WindowOutline.Size.X - 2, WindowOutline.Size.Y - 2)
            --
            --[[
                Utility.Loop(1, function()
                    WindowTitle.Text = ("%s | Ping: %s ms | FPS: %s fps"):format(Watermark.Title, tostring(math.floor(Stats:GetValue())), Watermark.FPS)
                    Watermark.FPS = 0
                end)
            ]]
            Utility.AddDrag(WindowOutline, Library.Watermark)
            --
            Utility.AddConnection(RunService.RenderStepped, function()
                Watermark.FPS += 1
                if Watermark.Visible then
                    local Hours, Minutes, Secs = os.date("*t")["hour"], os.date("*t")["min"], os.date("*t")["sec"]
                    local Format = Hours > 12 and Hours - 12 or Hours
                    local AMORPM = Hours > 12 and "PM" or "AM"
                    local FixZero = string.len(tostring(Secs)) == 1 and "0" .. Secs or Secs
                    WindowTitle.Text =  ("%s | %s:%s:%s %s | %s, %s, %s, %s"):format(Watermark.Title, Format, Minutes, FixZero, AMORPM, os.date("%A"), os.date("%B"), os.date("%d"), os.date("%Y"))

                    WindowOutline.Visible = true
                    WindowImage.Visible = true
                    --
                    WindowOutline.Size = Vector2.new(WindowTitle.TextBounds.X + 28, 22)
                    WindowOutlineBorder.Size = WindowOutline.Size
                    WindowTopline.Size = Vector2.new(WindowOutline.Size.X - 2, 1)
                    WindowFrame.Size = Vector2.new(WindowOutline.Size.X - 2, WindowOutline.Size.Y - 2)
                    WindowImage.Size = WindowFrame.Size
                    WindowTitle.Position = Vector2.new(WindowTopline.Position.X + 22, WindowTopline.Position.Y + 4)
                    --
                    WindowFrame.Visible = true
                    WindowTitle.Visible = true
                    WatermarkIcon.Visible = true
                    WindowTopline.Visible = true
                else
                    WatermarkIcon.Visible = false
                    WindowOutline.Visible = false
                    WindowFrame.Visible = false
                    WindowTitle.Visible = false
                    WindowTopline.Visible = false
                end
            end)
            --
            return Watermark
        end

        function Window:CaptureLayout()
            table.clear(Window.PristineLayout)
            table.clear(Window.PristineSectionAxis)
            table.clear(Window.ContentBase)
            Window.ContentBaseReady = false
            local origin = Vector2.new(WindowFrame.Position.X, WindowFrame.Position.Y)
            for _, entry in pairs(Library.Drawings) do
                local d = entry[1]
                if d and typeof(d.Position) == "Vector2" and not WindowTitleIndex[d] then
                    Window.PristineLayout[d] = {
                        x = d.Position.X - origin.X,
                        y = d.Position.Y - origin.Y,
                        sx = (typeof(d.Size) == "Vector2" and d.Size.X or 0),
                        sy = (typeof(d.Size) == "Vector2" and d.Size.Y or 0),
                        fs = (typeof(d.Size) == "number" and d.Size or nil),
                    }
                end
            end
            local baseY = SecondBorderOutline.Position.Y
            for _, tab in ipairs(Window.Tabs) do
                Window.PristineSectionAxis[tab] = {
                    tab.SectionAxis[1] - baseY,
                    tab.SectionAxis[2] - baseY,
                }
            end
        end
        Window:CaptureLayout()

        return Window
    end
end

local Maid = {
    Connections = {}
}

Maid.AddConnection = function(Specific, Type, Callback)
    local Connection = Type:Connect(Callback)

    Specific = Specific or #Maid.Connections + 1
    Maid.Connections[Specific] = Connection

    return Connection
end

Maid.DelConnection = function(Specific)
    Maid.Connections[Specific]:Disconnect()
end

Maid.DisconnectAll = function()
    for Idx, Val in pairs(Maid.Connections) do
        Val:Disconnect()
    end
end

return Library

]=])()
    end)
    if ok and type(lib) == "table" then
        Library = lib
    elseif getgenv and type(getgenv().Library) == "table" then
        Library = getgenv().Library
    end
end
if not Library then
    return
end

if not Library then
    return
end

Library.Theme.Accent[1] = Color3.fromHex("#6b328f")
Library.Theme.Outline = Color3.fromHex("#050308")
Library.Theme.Inline = Color3.fromHex("#1a1422")
Library.Theme.LightContrast = Color3.fromHex("#120d18")
Library.Theme.DarkContrast = Color3.fromHex("#0b0810")
Library.Theme.Text = Color3.fromHex("#ece6f5")
Library.Theme.TextInactive = Color3.fromHex("#8c7ca5")

pcall(function()
    local function addImg(path, url)
        if not (isfile and writefile and getcustomasset) then return "" end
        if not isfile(path) then writefile(path, game:HttpGet(url)) end
        return getcustomasset(path)
    end
    if isfolder and makefolder then
        if not isfolder("Abyss") then makefolder("Abyss") end
        if not isfolder("Abyss/Assets") then makefolder("Abyss/Assets") end
        if not isfolder("Abyss/Assets/UI") then makefolder("Abyss/Assets/UI") end
    end
    Library.Theme.Gradient = addImg("Abyss/Assets/UI/Gradient.png", "https://raw.githubusercontent.com/mvonwalk/Exterium/main/Gradient.png")
    Library.Theme.Hue = addImg("Abyss/Assets/UI/Hue.png", "https://raw.githubusercontent.com/mvonwalk/Exterium/main/HuePicker.png")
    Library.Theme.Saturation = addImg("Abyss/Assets/UI/Saturation.png", "https://raw.githubusercontent.com/mvonwalk/Exterium/main/SaturationPicker.png")
    Library.Theme.SaturationCursor = addImg("Abyss/Assets/UI/HueCursor.png", "https://raw.githubusercontent.com/mvonwalk/splix-assets/main/Images-cursor.png")
end)

local Window
do
    local size = Vector2.new(550, 620)
    if Parallax.IsTouch then
        local vp = Library.Bridge.area_size
        size = Vector2.new(math.floor(math.min(550, vp.X - 8)), math.floor(math.min(620, vp.Y - 8)))
    end
    Window = Library.Window("Parallax", size)
end
Parallax.UI.Library = Library
Parallax.UI.Window = Window
Parallax.UI.Visible = true

local function flagSet(name, val)
    Parallax.Flags[name] = val
    if Library.Flags then Library.Flags[name] = val end
end
local function flagGet(name, def)
    if Parallax.Flags[name] ~= nil then return Parallax.Flags[name] end
    return def
end
local function tip(flag, title, text)
    if text and Library and Library.SetTooltip then
        pcall(function() Library.SetTooltip(flag, title, text) end)
    end
end
local function T(sec, title, flag, def, cb, tt)
    flagSet(flag, flagGet(flag, def))
    tip(flag, title, tt)
    return sec:Toggle({Title = title, Flag = flag, State = Parallax.Flags[flag], Callback = function(v) flagSet(flag, v); if cb then cb(v) end end})
end
local function S(sec, title, flag, minV, maxV, def, dec, cb, tt)
    flagSet(flag, flagGet(flag, def))
    tip(flag, title, tt)
    sec:Slider({Title = title, Flag = flag, Min = minV, Max = maxV, Default = Parallax.Flags[flag], Decimals = dec or 1, Callback = function(v) flagSet(flag, v); if cb then cb(v) end end})
end
local function D(sec, title, flag, list, def, cb, tt)
    flagSet(flag, flagGet(flag, def))
    tip(flag, title, tt)
    sec:Dropdown({Title = title, Flag = flag, List = list, Default = Parallax.Flags[flag], Callback = function(v) flagSet(flag, v); if cb then cb(v) end end})
end
local themePickers = {}
local function C(sec, title, flag, def, cb, tt)
    flagSet(flag, flagGet(flag, def))
    tip(flag, title, tt)
    local picker = sec:Colorpicker({Title = title, Flag = flag, Color = Parallax.Flags[flag], Callback = function(v) flagSet(flag, v); if cb then cb(v) end end})
    if picker then themePickers[flag] = picker end
    return picker
end
local function B(sec, title, cb, tt, color)
    tip("BTN_" .. title, title, tt)
    sec:Button({Title = title, Callback = cb or function() end, Color = color})
end
local function K(sec, title, flag, defKey, defMode, cb, tt)
    flagSet(flag, flagGet(flag, defKey))
    flagSet(flag .. "Mode", flagGet(flag .. "Mode", defMode or "Hold"))
    tip(flag, title, tt)
    local keyName = tostring(Parallax.Flags[flag] or defKey or "RightShift")
    local okK, k = pcall(function() return Enum.KeyCode[keyName] end)
    local okU, u = pcall(function() return Enum.UserInputType[keyName] end)
    local keyEnum = (okK and k) or (okU and u) or Enum.UserInputType.MouseButton2
    local kb
    kb = sec:Keybind({Title = title, Flag = flag, Key = keyEnum, StateType = Parallax.Flags[flag .. "Mode"], Callback = function(state, key)
        if key then
            flagSet(flag, key.Name)
        end
        flagSet(flag .. "Mode", (kb and kb.StateType) or Parallax.Flags[flag .. "Mode"] or defMode or "Hold")
        if cb then cb(state, key) end
    end})
    if kb and kb.SetStateType then
        local oldSet = kb.SetStateType
        kb.SetStateType = function(self, s)
            oldSet(self, s)
            flagSet(flag .. "Mode", self.StateType)
        end
    end
    return kb
end
local function X(sec, title, flag, def, cb, tt)
    flagSet(flag, flagGet(flag, def))
    tip(flag, title, tt)
    sec:TextBox({Title = title, Flag = flag, Default = Parallax.Flags[flag], Callback = function(v) flagSet(flag, v); if cb then cb(v) end end})
end

if Parallax.Flags.AutoLoadConfig ~= false then
    pcall(function()
        local name = Parallax.Flags.AutoConfigName or "default"
        local path = Parallax.ConfigFolder .. "/" .. name .. ".json"
        if isfile and isfile(path) and readfile then
            local ok, data = pcall(function() return HttpService:JSONDecode(readfile(path)) end)
            if ok and type(data) == "table" then
                for k, v in pairs(data) do
                    if type(v) == "table" and v.__type == "Color3" then
                        Parallax.Flags[k] = Color3.new(v.r or 0, v.g or 0, v.b or 0)
                    elseif type(v) == "table" and v.__type == "EnumItem" then
                        Parallax.Flags[k] = v.name
                    elseif type(v) == "string" or type(v) == "number" or type(v) == "boolean" then
                        Parallax.Flags[k] = v
                    end
                end
            end
        end
    end)
end

local AimTab = Window:Tab("Aimbot")
local SilentTab = Window:Tab("Silent")
local VisualTab = Window:Tab("Visuals")
local EffectsTab = Window:Tab("Effects")
local WallTab = Window:Tab("Utilities")
local TargetTab = Window:Tab("Target")
local MiscTab = Window:Tab("Misc")
local CustomTab = Window:Tab("Customize")
local ConfigTab = Window:Tab("Config")

local aimMain = AimTab:Section("Aimbot", "Left")
T(aimMain, "Enabled", "AimbotEnabled", false, nil, "Master switch; turns the camera steering toward the selected target on or off.")
K(aimMain, "Aim Key", "AimKey", "MouseButton2", "Hold", nil, "Key that activates aimbot; Hold works only while pressed, Toggle latches it on or off.")
D(aimMain, "Aim Mode", "AimMode", {"Camera", "Mouse"}, "Camera", nil, "Whether aim follows the camera view direction or the raw mouse cursor.")
D(aimMain, "Aim Part", "AimPart", {"Head", "HumanoidRootPart", "UpperTorso", "Torso", "Closest", "Random"}, "Head", nil, "Which body part is aimed at; Closest and Random pick a part dynamically per target.")
D(aimMain, "Priority", "Priority", {"Crosshair", "Distance", "LowestHealth", "HighestHealth", "Threat"}, "Crosshair", nil, "How targets are ranked: nearest to crosshair, nearest distance, lowest or highest health, or most threatening.")
S(aimMain, "Smoothness", "Smoothness", 0, 0.95, 0.25, 0.01, nil, "Fraction of the aim correction applied per step; 0 snaps instantly, higher values are slower and more natural.")
D(aimMain, "Smoothing Style", "SmoothingStyle", {"Linear", "Ease"}, "Linear", nil, "Interpolation curve for the aim turn; Ease decelerates as the crosshair reaches the target.")
T(aimMain, "Use FOV", "UseFOV", false, nil, "Limits targets to those inside the FOV circle; off means any target within max distance qualifies.")
S(aimMain, "FOV Radius", "FOV", 10, 800, 160, 1, nil, "Radius of the aimbot FOV circle; smaller means a tighter targeting cone.")
T(aimMain, "Dynamic FOV", "DynamicFOV", false, nil, "Shrinks the FOV while moving so aim is less aggressive during traversal.")
S(aimMain, "Dynamic FOV Min", "DynamicFOVMin", 10, 800, 60, 1, nil, "Lower bound the FOV shrinks to while moving with Dynamic FOV enabled.")
S(aimMain, "Dynamic FOV Max", "DynamicFOVMax", 10, 800, 220, 1, nil, "FOV radius while stationary and upper bound of the dynamic range.")
S(aimMain, "Max Distance", "MaxDistance", 50, 5000, 1200, 1, nil, "Furthest target distance in studs the aimbot will consider.")
S(aimMain, "Prediction", "Prediction", 0, 0.35, 0.08, 0.001, nil, "Lead time in seconds applied to a moving target aim point.")
D(aimMain, "Prediction Mode", "PredictionMode", {"Velocity", "Horizontal", "Accelerated"}, "Velocity", nil, "Motion model used for the lead: full velocity, horizontal only, or acceleration aware.")
S(aimMain, "Deadzone", "AimDeadzone", 0, 50, 0, 1, nil, "Slack around the crosshair; targets already within this radius are left alone.")

local aimChecks = AimTab:Section("Checks", "Right")
T(aimChecks, "Team Check", "TeamCheck", false, nil, "Skips teammates when choosing a target.")
T(aimChecks, "Wall Check", "WallCheck", false, nil, "Requires an unobstructed line of sight before targeting.")
T(aimChecks, "Alive Check", "AliveCheck", false, nil, "Skips dead characters when choosing a target.")
T(aimChecks, "Target NPCs", "AimbotNPCs", false, nil, "Allows non-player characters to be used as targets.")
T(aimChecks, "Ignore Friends", "IgnoreFriends", false, nil, "Excludes Roblox friends from targeting.")
T(aimChecks, "Ignore Forcefield", "IgnoreForcefield", false, nil, "Skips players protected by a forcefield.")
T(aimChecks, "Ignore Transparent", "IgnoreTransparent", false, nil, "Skips near-invisible targets.")
S(aimChecks, "Transparency Threshold", "TransparencyThreshold", 0, 1, 0.8, 0.01, nil, "Transparency above which a part counts as invisible; lower values exclude more targets.")
T(aimChecks, "Check Humanoid", "CheckHumanoid", false, nil, "Requires a Humanoid on the target model.")
T(aimChecks, "Ignore Seated", "IgnoreSeated", false, nil, "Skips players sitting in Seats or VehicleSeats.")
T(aimChecks, "Ignore Anchored", "IgnoreAnchored", false, nil, "Skips anchored models and parts.")
S(aimChecks, "Min Health", "MinHealth", 0, 500, 0, 1, nil, "Ignores targets below this health value; 0 means no lower bound.")
S(aimChecks, "Max Health Check", "MaxHealthCheck", 0, 500, 0, 1, nil, "Ignores targets above this health value; 0 disables the upper bound.")
T(aimChecks, "Sticky Target", "StickyTarget", false, nil, "Keeps the current target locked instead of re-picking every frame.")
S(aimChecks, "Sticky Time (s)", "StickyTime", 0.1, 5, 1, 0.01, nil, "How long the sticky lock survives before another retarget is allowed.")

local aimExtra = AimTab:Section("Aim Extras", "Right")
S(aimExtra, "Aim Speed", "AimSpeedMultiplier", 0.1, 5, 1, 0.01, nil, "Multiplier on aim rotation speed; 1 is the natural rate.")
S(aimExtra, "Aim Stabilizer", "AimStabilizer", 0, 1, 0.7, 0.01, nil, "Low-pass filter on the aim point; smooths animated head bob and target jitter before the camera or mouse follows it. 0 disables.")
T(aimExtra, "Target Line", "AimTargetLine", false, nil, "Draws a line from the crosshair to the current target.")
C(aimExtra, "Line Color", "AimTargetLineColor", Color3.fromHex("#6b328f"), nil, "Color of the aim target line.")
T(aimExtra, "Dynamic FOV", "AimDynamicFOV", false, nil, "Aimbot-only dynamic FOV switch, separate from the silent aim path.")
S(aimExtra, "Dynamic FOV Min", "AimDynamicFOVMin", 10, 800, 60, 1, nil, "Aimbot-only lower FOV bound while moving.")
S(aimExtra, "Dynamic FOV Max", "AimDynamicFOVMax", 10, 800, 220, 1, nil, "Aimbot-only upper FOV bound while stationary.")

local aimHuman = AimTab:Section("Humanize", "Right")
T(aimHuman, "Humanize", "Humanize", false, nil, "Adds imperfect human-like wobble to the aim instead of perfect tracking.")
S(aimHuman, "Humanize Amount", "HumanizeAmount", 0, 2, 0.05, 0.01, nil, "Strength of the humanize wobble, capped by Humanize Jitter Max.")
S(aimHuman, "Offset X", "AimOffsetX", -2, 2, 0, 0.01, nil, "Constant horizontal offset applied to the aim point; 0 means none.")
S(aimHuman, "Offset Y", "AimOffsetY", -2, 2, 0, 0.01, nil, "Constant vertical offset applied to the aim point.")
S(aimHuman, "Offset Z", "AimOffsetZ", -2, 2, 0, 0.01, nil, "Constant depth offset applied to the aim point.")

local silentMain = SilentTab:Section("Silent Aim", "Left")
T(silentMain, "Enabled", "SilentEnabled", false, nil, "Master switch for silent aim, which redirects weapon rays without moving the camera.")
K(silentMain, "Silent Key", "SilentKey", "MouseButton2", "Always", nil, "Key that gates silent aim; Always keeps it live, Hold and Toggle work as usual.")
D(silentMain, "Priority", "SilentPriority", {"Crosshair", "Distance", "LowestHealth"}, "Crosshair", nil, "Target ranking: closest to crosshair, nearest distance, or lowest health.")
T(silentMain, "Target NPCs", "SilentNPCs", false, nil, "Allows NPCs to be used as silent aim targets.")
T(silentMain, "Use FOV", "SilentUseFOV", false, nil, "Restricts silent targets to those inside the silent FOV circle.")
S(silentMain, "Silent FOV", "SilentFOV", 10, 800, 120, 1, nil, "Radius of the silent aim targeting circle.")
S(silentMain, "Max Distance", "SilentMaxDistance", 50, 5000, 1200, 1, nil, "Maximum silent targeting distance in studs.")
S(silentMain, "Hit Chance", "SilentHitChance", 1, 100, 100, 1, nil, "Percentage of shots that are redirected; 100 means always.")
S(silentMain, "Prediction", "SilentPrediction", 0, 0.35, 0.08, 0.001, nil, "Lead time in seconds for moving silent targets.")
S(silentMain, "Headshot Chance", "SilentHeadshotChance", 0, 100, 50, 1, nil, "Percentage of hits aimed at the head instead of the chosen body part.")

local silentMethods = SilentTab:Section("Methods", "Right")
local silentMethodToggles = {
    T(silentMethods, "Raycast Hook", "SilentMethodRaycast", true, nil, "Redirects workspace:Raycast calls toward the silent target."),
    T(silentMethods, "FindPartOnRay Hook", "SilentMethodFindPartOnRay", true, nil, "Redirects the legacy FindPartOnRay weapon query."),
    T(silentMethods, "Mouse.Hit Hook", "SilentMethodMouseHit", true, nil, "Redirects reads of Mouse.Hit toward the silent target."),
    T(silentMethods, "Mouse.Target Hook", "SilentMethodMouseTarget", true, nil, "Redirects reads of Mouse.Target toward the silent target."),
    T(silentMethods, "Screen/Viewport Ray Hook", "SilentMethodScreenRay", true, nil, "Redirects camera and screen-point rays to the silent target."),
    T(silentMethods, "Mouse Origin/Dir Hook", "SilentMethodMouseRay", false, nil, "Redirects raw mouse ray origin and direction queries."),
}
B(silentMethods, "Enable All Methods", function()
    for _, toggle in ipairs(silentMethodToggles) do
        pcall(function() toggle:Set(true) end)
    end
end, "One-click shortcut that switches every silent method above on.")
T(silentMethods, "All Raycast Origins", "SilentRaycastAll", false, nil, "Accepts rays from any origin, camera or character, not just the usual ones.")
D(silentMethods, "Target Point", "SilentAimPartMode", {"Part", "ClosestPoint", "RandomPart"}, "ClosestPoint", nil, "Which point is returned: a named part, its closest surface point, or a random part.")
T(silentMethods, "Silent Wall Check", "SilentWallCheck", false, nil, "Requires line of sight before redirecting a shot.")

local silentPoint = SilentTab:Section("Aim Point", "Left")
D(silentPoint, "Body Part", "SilentBodyPart", {"UpperTorso", "HumanoidRootPart", "Torso", "LowerTorso"}, "UpperTorso", nil, "Default body part used when silent aim is not aiming for the head.")
S(silentPoint, "Spread", "SilentSpread", 0, 20, 0, 0.1, nil, "Random scatter added to the redirected aim point; 0 means exact.")
D(silentPoint, "Prediction Mode", "SilentPredictionMode", {"Velocity", "Horizontal", "Accelerated"}, "Velocity", nil, "Motion model used for silent lead prediction.")
T(silentPoint, "Cache Aim Point", "SilentCache", false, nil, "Reuses a cached aim point briefly instead of recomputing it every shot.")
S(silentPoint, "Cache Time", "SilentCacheTime", 0.1, 5, 0.5, 0.01, nil, "Seconds a cached aim point stays valid.")

local silentChecks = SilentTab:Section("Checks", "Right")
T(silentChecks, "Team Check", "SilentTeamCheck", false, nil, "Skips teammates for silent aim.")
T(silentChecks, "Alive Check", "SilentAliveCheck", false, nil, "Skips dead targets for silent aim.")
T(silentChecks, "Ignore Friends", "SilentIgnoreFriends", false, nil, "Excludes Roblox friends from silent targeting.")
T(silentChecks, "Ignore Forcefield", "SilentIgnoreForcefield", false, nil, "Excludes forcefield-protected players from silent targeting.")
T(silentChecks, "Check Humanoid", "SilentCheckHumanoid", false, nil, "Requires a Humanoid on the silent target model.")
T(silentChecks, "Ignore Seated", "SilentIgnoreSeated", false, nil, "Skips seated players for silent aim.")
T(silentChecks, "Ignore Anchored", "SilentIgnoreAnchored", false, nil, "Skips anchored models for silent aim.")
T(silentChecks, "Ignore Transparent", "SilentIgnoreTransparent", false, nil, "Skips nearly invisible targets for silent aim.")
S(silentChecks, "Min Health", "SilentMinHealth", 0, 500, 0, 1, nil, "Ignores silent targets below this health value.")
S(silentChecks, "Max Health", "SilentMaxHealthCheck", 0, 500, 0, 1, nil, "Ignores silent targets above this health value; 0 disables it.")

local silentVis = SilentTab:Section("Visuals", "Left")
T(silentVis, "Target Line", "SilentTargetLine", false, nil, "Draws a visual line to the silent target without affecting the aim redirect.")
C(silentVis, "Line Color", "SilentTargetLineColor", Color3.fromRGB(255, 120, 255), nil, "Color of the silent target line.")
S(silentVis, "Line Thickness", "TargetLineThickness", 1, 6, 1, 0.1, nil, "Thickness in pixels of the drawn target line.")
T(silentVis, "Show Silent FOV", "ShowSilentFOV", false, nil, "Renders the silent aim FOV circle on screen.")

local visMain = VisualTab:Section("ESP", "Left")
T(visMain, "ESP Enabled", "ESPEnabled", false, nil, "Master ESP switch; off hides all overlays below.")
T(visMain, "Boxes", "ESPBoxes", false, nil, "Draws bounding boxes around targets.")
T(visMain, "Box Outline", "ESPBoxOutline", false, nil, "Adds a contrasting outline to each ESP box.")
T(visMain, "Fill", "ESPFill", false, nil, "Fills the inside of the ESP box with a translucent color.")
S(visMain, "Fill Transparency", "ESPFillTransparency", 0, 1, 0.8, 0.01, nil, "Fill opacity inverse; 1 is invisible and 0 is solid.")
T(visMain, "Names", "ESPNames", false, nil, "Shows player names above targets.")
T(visMain, "Distance", "ESPDistance", false, nil, "Shows the distance to each target.")
T(visMain, "Health Bar", "ESPHealthBar", false, nil, "Draws a health bar beside the target.")
T(visMain, "Health Text", "ESPHealthText", false, nil, "Shows numeric health text on the health bar.")
T(visMain, "Head Dot", "ESPHeadDot", false, nil, "Draws a small dot marking the target head.")
T(visMain, "Skeleton", "ESPSkeleton", false, nil, "Draws lines along the target limbs.")
T(visMain, "Health Color", "ESPHealthColor", false, nil, "Tints ESP elements by the target health level.")
T(visMain, "Show Team", "ESPShowTeam", false, nil, "Displays a team indicator on each target.")
T(visMain, "Alive Check", "ESPAliveCheck", false, nil, "Hide dead players and NPCs")
T(visMain, "Team Color", "ESPTeamColor", false, nil, "Colors ESP elements by team instead of the universal color.")
T(visMain, "NPC ESP", "ESPNPCs", false, nil, "Includes non-player characters in the ESP overlay.")
S(visMain, "Max Distance", "ESPMaxDistance", 100, 5000, 2000, 1, nil, "Hides targets further away than this many studs.")
S(visMain, "Box Thickness", "ESPBoxThickness", 1, 6, 1, 0.1, nil, "Line thickness of ESP boxes in pixels.")
S(visMain, "Box Outline Thick", "ESPBoxOutlineThickness", 1, 8, 3, 0.1, nil, "Thickness of the ESP box outline stroke.")
S(visMain, "Name Size", "ESPNameSize", 8, 22, 13, 1, nil, "Font size of the ESP name label.")
S(visMain, "Distance Size", "ESPDistanceSize", 8, 22, 12, 1, nil, "Font size of the ESP distance label.")
T(visMain, "Name Outline", "ESPNameOutline", true, nil, "Adds an outline to name text for readability.")
T(visMain, "Distance Outline", "ESPDistanceOutline", true, nil, "Adds an outline to the distance text.")
T(visMain, "Health Text Outline", "ESPHealthTextOutline", true, nil, "Adds an outline to the health number.")
S(visMain, "Head Dot Radius", "ESPHeadDotRadius", 1, 12, 3, 0.5, nil, "Radius of the ESP head dot in pixels.")
S(visMain, "Skeleton Thickness", "ESPSkeletonThickness", 1, 6, 1, 0.1, nil, "Thickness of skeleton limb lines.")
S(visMain, "Health Bar Width", "ESPHealthBarWidth", 1, 10, 2, 0.5, nil, "Width of the drawn health bar in pixels.")
D(visMain, "Health Bar Side", "ESPHealthBarSide", {"Left", "Right"}, "Left", nil, "Which side of the box the health bar sits on.")
D(visMain, "Distance Position", "ESPDistancePos", {"Bottom", "Top"}, "Bottom", nil, "Whether the distance label appears below or above the target.")

local visExtra = VisualTab:Section("ESP Extras", "Right")
T(visExtra, "Marker", "ESPMarker", false, nil, "Shows a small screen marker on each target.")
S(visExtra, "Marker Size", "MarkerSize", 4, 30, 10, 1, nil, "Size of the target marker in pixels.")
S(visExtra, "Marker Offset", "MarkerOffset", 8, 50, 18, 1, nil, "Distance of the marker from the target center.")
C(visExtra, "Marker Color", "MarkerColor", Color3.fromHex("#9b59c7"), nil, "Color of the target marker.")
T(visExtra, "Target Reticle", "TargetReticle", false, nil, "Draws a reticle specifically on the current target.")
S(visExtra, "Reticle Size", "TargetReticleSize", 6, 40, 16, 1, nil, "Size of the target reticle in pixels.")
T(visExtra, "Tracers", "ESPTracers", false, nil, "Draws tracer lines from the chosen origin to each target.")
D(visExtra, "Tracer Origin", "TracerOrigin", {"Bottom", "Center", "Top", "Mouse"}, "Bottom", nil, "Where tracer lines start: a screen edge or the mouse cursor.")
S(visExtra, "Tracer Thickness", "TracerThickness", 1, 4, 1.5, 0.1, nil, "Thickness of tracer lines in pixels.")
D(visExtra, "Tracer Effect", "TracerEffect", {"None", "Lightning", "Cosmic", "Galaxy", "Matrix", "Rainbow", "Pulse"}, "None", nil, "Animated visual style applied to tracer lines.")
T(visExtra, "Offscreen Arrows", "ESPArrows", false, nil, "Shows arrows pointing at targets outside the screen.")
S(visExtra, "Arrow Size", "ESPArrowSize", 8, 40, 16, 1, nil, "Size of the offscreen arrows.")
S(visExtra, "Arrow Radius", "ESPArrowRadius", 50, 400, 140, 1, nil, "Distance from screen center where arrows are placed.")
T(visExtra, "Target Only", "ESPTargetOnly", false, nil, "Restricts these extras to the current target only.")
T(visExtra, "Visible Only", "ESPVisibleOnly", false, nil, "Only draws extras for targets currently in view.")
S(visExtra, "Marker Thickness", "MarkerThickness", 1, 6, 1, 0.1, nil, "Stroke thickness of the target marker.")
T(visExtra, "Marker Pulse", "MarkerPulse", false, nil, "Animates marker size with a pulsing rhythm.")
S(visExtra, "Arrow Thickness", "ESPArrowThickness", 1, 6, 1, 0.1, nil, "Stroke thickness of the offscreen arrows.")
T(visExtra, "Arrow Pulse", "ESPArrowPulse", false, nil, "Pulses offscreen arrow size over time.")
S(visExtra, "Tracer Speed", "TracerSpeed", 0.1, 5, 1, 0.01, nil, "Playback speed of animated tracer effects.")
S(visExtra, "Tracer Segments", "TracerSegments", 2, 8, 8, 1, nil, "Number of segments used to draw a tracer; higher means smoother curves.")
T(visExtra, "Joint Dots", "ESPJointDots", false, nil, "Circles at skeleton joints for readability at distance")
S(visExtra, "Joint Radius", "ESPJointRadius", 1, 6, 2, 0.5, nil, "Radius of the joint dots drawn on the skeleton.")
T(visExtra, "Spirit Ring", "ESPSpiritRing", false, nil, "Projected glowing ring under each target's feet")
S(visExtra, "Spirit Radius", "ESPSpiritRadius", 0.5, 6, 1.6, 0.1, nil, "Radius of the glowing ring drawn under each target.")
S(visExtra, "Spirit Spin", "ESPSpiritSpin", 0, 3, 0.6, 0.1, nil, "Rotation speed of the spirit ring; 0 means static.")
S(visExtra, "Spirit Thickness", "ESPSpiritThickness", 0.5, 5, 1.5, 0.1, nil, "Stroke thickness of the spirit ring.")
C(visExtra, "Spirit Color", "ESPSpiritColor", Color3.fromHex("#6b328f"), nil, "Color of the spirit ring under targets.")
T(visExtra, "Hover Diamond", "ESPHoverDiamond", false, nil, "Slow-spinning diamond floating above the head")
S(visExtra, "Diamond Size", "ESPDiamondSize", 3, 20, 7, 1, nil, "Size of the hovering diamond above targets.")
S(visExtra, "Diamond Offset", "ESPDiamondOffset", 0, 6, 1.4, 0.1, nil, "Height of the hovering diamond above the head.")
S(visExtra, "Diamond Spin", "ESPDiamondSpin", 0, 6, 2, 0.1, nil, "Spin rate of the hovering diamond; 0 means static.")
S(visExtra, "Diamond Thickness", "ESPDiamondThickness", 0.5, 5, 1, 0.1, nil, "Stroke thickness of the diamond outline.")
C(visExtra, "Diamond Color", "ESPDiamondColor", Color3.fromHex("#6b328f"), nil, "Color of the hovering diamond.")

local espFine = VisualTab:Section("ESP Fine Tune", "Left")
T(espFine, "Custom Colors", "ESPCustomColors", false, nil, "Enables the individual color pickers below; off uses the universal or health-derived color.")
C(espFine, "Box Color", "ESPBoxColor", Color3.fromHex("#6b328f"), nil, "Override color for ESP boxes when Custom Colors is on.")
C(espFine, "Fill Color", "ESPFillColor", Color3.fromHex("#6b328f"), nil, "Override color for the ESP box fill.")
C(espFine, "Name Color", "ESPNameColor", Color3.fromRGB(236, 230, 245), nil, "Override color for ESP name text.")
C(espFine, "Skeleton Color", "ESPSkeletonColor", Color3.fromHex("#6b328f"), nil, "Override color for skeleton lines and joint dots.")
C(espFine, "Tracer Color", "ESPTracerColor", Color3.fromHex("#6b328f"), nil, "Override color for tracer lines.")
C(espFine, "Head Dot Color", "ESPHeadDotColor", Color3.fromHex("#6b328f"), nil, "Override color for the ESP head dot.")
C(espFine, "Health Bar Color", "ESPBarColor", Color3.fromRGB(80, 255, 120), nil, "Override bar color when Health Bar Color Mode is Static.")
D(espFine, "Health Bar Color Mode", "ESPBarColorMode", {"Health", "Static", "Team"}, "Health", nil, "Whether the bar color tracks health, uses the static override, or follows team color.")
D(espFine, "Distance Unit", "ESPDistanceUnit", {"m", " studs", ""}, "m", nil, "Unit suffix on the distance label; blank shows a bare number.")
S(espFine, "Name Max Chars", "ESPNameMax", 0, 32, 0, 1, nil, "Truncates long names to this many characters; 0 means no limit.")
T(espFine, "Pulse Fill", "ESPPulse", false, nil, "Animates the box fill with a pulsing opacity.")
D(espFine, "Box Style", "ESPBoxStyle", {"Full", "Corners"}, "Full", nil, "Full box or four L-shaped corner brackets")
S(espFine, "Corner Length", "ESPCornerLength", 3, 20, 7, 1, nil, "Length of each L-shaped corner when Box Style is Corners.")

local visColors = EffectsTab:Section("Colors", "Left")
C(visColors, "Visible Color", "ESPVisibleColor", Color3.fromHex("#6b328f"), nil, "Base ESP color used when a target is unobstructed.")
T(visColors, "Change Colour If Hidden", "UseHiddenColor", true, nil, "Switches to the hidden color when a target is behind geometry.")
C(visColors, "Hidden Color", "ESPHiddenColor", Color3.fromRGB(220, 80, 80), nil, "ESP color used for occluded targets when the hidden-color switch is on.")
C(visColors, "Target Color", "ESPTargetColor", Color3.fromRGB(255, 220, 80), nil, "Highlight color for the currently selected target.")
C(visColors, "Distance Color", "ESPDistanceColor", Color3.fromRGB(230, 230, 230), nil, "Color of the ESP distance label text.")
T(visColors, "Rainbow ESP", "RainbowESP", false, nil, "Cycles ESP colors through the spectrum over time.")
S(visColors, "Box Transparency", "ESPBoxTransparency", 0, 1, 1, 0.01, nil, "Opacity of box outlines; 1 is invisible and 0 is fully opaque.")

local chamSec = EffectsTab:Section("Chams", "Right")
D(chamSec, "Cham Style", "ChamMode", {"Drawing", "Instance"}, "Drawing", nil, "Rendering backend: screen-space drawing objects or in-world Highlight instances.")
T(chamSec, "Instance Opsec", "ChamOpsec", true, nil, "Periodically rotates instance-based chams to avoid detection patterns.")
T(chamSec, "Chams Enabled", "ChamsEnabled", false, nil, "Master switch for the cham overlay.")
D(chamSec, "Cham Effect", "ChamEffect", {"None", "Lightning", "Cosmic", "Galaxy", "Matrix", "Rainbow", "Pulse"}, "None", nil, "Animated visual effect applied to chams.")
S(chamSec, "Fill Transparency", "ChamFill", 0, 1, 0.5, 0.01, nil, "Transparency of the cham fill; 1 is see-through and 0 is solid.")
S(chamSec, "Outline Transparency", "ChamOutline", 0, 1, 0, 0.01, nil, "Transparency of the cham outline stroke.")
C(chamSec, "Visible Color", "ChamVisibleColor", Color3.fromHex("#9b59c7"), nil, "Cham color for unobstructed targets.")
C(chamSec, "Hidden Color", "ChamHiddenColor", Color3.fromRGB(180, 60, 60), nil, "Cham color for occluded targets.")
C(chamSec, "Outline Color", "ChamOutlineColor", Color3.fromRGB(255,255,255), nil, "Color of the cham outline stroke.")
S(chamSec, "Effect Speed", "ChamEffectSpeed", 0.1, 5, 1, 0.01, nil, "Playback speed of the selected cham effect.")
D(chamSec, "Depth Mode", "ChamDepth", {"AlwaysOnTop", "Occluded"}, "AlwaysOnTop", nil, "Whether chams render through walls or only when the target is visible.")
S(chamSec, "Box Thickness", "ChamBoxThickness", 0.1, 6, 1, 0.1, nil, "Thickness of the cham boundary stroke.")
T(chamSec, "Rainbow Chams", "ChamRainbow", false, nil, "Cycles cham colors through the spectrum.")
T(chamSec, "Team Color", "ChamTeamColor", false, nil, "Uses the target team color instead of the configured cham colors.")
T(chamSec, "Pulse", "ChamPulse", false, nil, "Pulses cham opacity over time.")

local chamExtra = VisualTab:Section("Chams Extras", "Right")
C(chamExtra, "Target Color", "ChamTargetColor", Color3.fromRGB(255, 220, 80), nil, "Cham highlight color for the current target.")
C(chamExtra, "Hidden Outline", "ChamHiddenOutlineColor", Color3.fromRGB(120, 40, 40), nil, "Cham outline color used when a target is occluded.")
S(chamExtra, "Hidden Fill", "ChamHiddenFill", 0, 1, 0.65, 0.01, nil, "Fill transparency applied to occluded targets.")
S(chamExtra, "Max Distance", "ChamMaxDistance", 50, 5000, 2000, 1, nil, "Hides chams beyond this distance in studs.")
T(chamExtra, "Team Check", "ChamTeamCheck", false, nil, "Applies chams only to enemies, not teammates.")
T(chamExtra, "Visible Only", "ChamVisibleOnly", false, nil, "Applies chams only to targets with clear line of sight.")
T(chamExtra, "Target Only", "ChamTargetOnly", false, nil, "Limits chams to the current target alone.")
T(chamExtra, "Cham NPCs", "ChamNPCs", false, nil, "Includes non-player characters in the cham effect.")

local fovSec = EffectsTab:Section("FOV Circles", "Left")
T(fovSec, "Aimbot FOV", "ShowFOV", false, nil, "Draws the aimbot FOV circle on screen.")
T(fovSec, "Silent FOV", "ShowSilentFOV", false, nil, "Draws the silent aim FOV circle on screen.")
T(fovSec, "Rainbow FOV", "RainbowFOV", false, nil, "Cycles FOV circle colors through the spectrum.")
T(fovSec, "FOV Fill", "FOVFilled", false, nil, "Fills the inside of the FOV circle with a translucent color.")
C(fovSec, "FOV Color", "FOVColor", Color3.fromHex("#6b328f"), nil, "Outline color of the aimbot FOV circle.")
C(fovSec, "Silent FOV Color", "SilentFOVColor", Color3.fromRGB(255, 120, 255), nil, "Outline color of the silent aim FOV circle.")
S(fovSec, "FOV Thickness", "FOVThickness", 1, 8, 1, 0.1, nil, "Stroke thickness of the FOV circle.")
S(fovSec, "FOV Sides", "FOVSides", 16, 128, 64, 1, nil, "Polygon sides used to draw the circle; higher means smoother.")
D(fovSec, "FOV Center", "FOVCenterMode", {"Mouse", "Camera"}, "Mouse", nil, "Whether the FOV circle is centered on the mouse cursor or the camera center.")
S(fovSec, "Rainbow Speed", "FOVRainbowSpeed", 0.05, 2, 0.2, 0.01, nil, "Hue-cycle rate of the rainbow FOV effect.")

local hitSec = EffectsTab:Section("Hit Feedback", "Left")
T(hitSec, "Hit Marker", "HitMarker", false, nil, "Four ticks flash at the crosshair when you damage a tracked target")
S(hitSec, "Marker Size", "HitMarkerSize", 2, 20, 7, 1, nil, "Length of each of the four hit marker ticks.")
S(hitSec, "Marker Gap", "HitMarkerGap", 0, 30, 6, 1, nil, "Distance of the hit marker ticks from the crosshair center.")
S(hitSec, "Marker Thickness", "HitMarkerThickness", 1, 6, 2, 1, nil, "Stroke width of the hit marker ticks.")
S(hitSec, "Marker Duration", "HitMarkerDuration", 0.05, 0.6, 0.15, 0.01, nil, "Seconds the hit marker stays visible after a hit.")
C(hitSec, "Marker Color", "HitMarkerColor", Color3.new(1,1,1), nil, "Color of the hit marker ticks.")
T(hitSec, "Damage Numbers", "DamageNumbers", false, nil, "Floating damage text rises from the target you hit")
S(hitSec, "Number Size", "DamageNumberSize", 8, 30, 16, 1, nil, "Font size of floating damage numbers.")
S(hitSec, "Number Rise", "DamageNumberRise", 10, 120, 40, 1, nil, "How far upward a damage number travels before fading.")
S(hitSec, "Number Drift", "DamageNumberDrift", 0, 40, 10, 1, nil, "Horizontal drift added to the damage number rise.")
S(hitSec, "Number Duration", "DamageNumberDuration", 0.2, 2, 0.65, 0.01, nil, "Lifetime in seconds of a floating damage number.")
C(hitSec, "Number Color", "DamageNumberColor", Color3.fromRGB(255,90,90), nil, "Color of the damage number text.")
T(hitSec, "Universal Feedback", "UniversalHitFeedback", false, nil, "Show feedback for damage from any source, not only your current target")

local radarSec = EffectsTab:Section("Radar", "Right")
T(radarSec, "Radar Enabled", "RadarEnabled", false, nil, "Camera-relative radar with sweeping line and entity blips")
S(radarSec, "Radius", "RadarRadius", 30, 200, 72, 1, nil, "Pixel radius of the radar circle.")
S(radarSec, "Range", "RadarRange", 20, 1000, 120, 1, nil, "World distance in studs mapped to the radar edge.")
S(radarSec, "Radar X", "RadarX", 0, 3000, 0, 1, nil, "Horizontal screen offset of the radar.")
S(radarSec, "Radar Y", "RadarY", 0, 2000, 0, 1, nil, "Vertical screen offset of the radar.")
S(radarSec, "Sweep Speed", "RadarSweepSpeed", 0, 5, 1.2, 0.1, nil, "Rotations per second of the sweep line; 0 freezes it.")
T(radarSec, "Sweep Line", "RadarSweep", true, nil, "Shows the rotating sweep line on the radar.")
S(radarSec, "Sweep Thickness", "RadarSweepThickness", 1, 6, 2, 1, nil, "Stroke thickness of the radar sweep line.")
T(radarSec, "Grid", "RadarGrid", false, nil, "Draws crosshair grid lines inside the radar.")
T(radarSec, "Cardinals", "RadarCardinals", true, nil, "Shows N, E, S and W labels around the radar edge.")
S(radarSec, "Blip Size", "RadarBlipSize", 1, 10, 3, 0.5, nil, "Radius of each entity blip on the radar.")
S(radarSec, "Ring Thickness", "RadarThickness", 0.5, 6, 1, 0.1, nil, "Stroke width of the radar outer ring.")
C(radarSec, "Ring Color", "RadarColor", Color3.fromHex("#6b328f"), nil, "Color of the radar ring and grid.")
C(radarSec, "Blip Color", "RadarBlipColor", Color3.fromHex("#6b328f"), nil, "Color of ordinary entity blips.")
C(radarSec, "Target Color", "RadarTargetColor", Color3.fromRGB(255,220,80), nil, "Color of the current target blip.")
C(radarSec, "Sweep Color", "RadarSweepColor", Color3.fromHex("#b06ad4"), nil, "Color of the rotating sweep line.")
C(radarSec, "Label Color", "RadarLabelColor", Color3.new(1,1,1), nil, "Color of the cardinal direction labels.")
S(radarSec, "Label Size", "RadarLabelSize", 8, 20, 11, 1, nil, "Font size of the cardinal labels.")
C(radarSec, "Background", "RadarBgColor", Color3.fromRGB(8,6,12), nil, "Fill color behind the radar disc.")
S(radarSec, "Bg Transparency", "RadarBgTransparency", 0, 1, 0.55, 0.01, nil, "Transparency of the radar background; 1 is fully clear.")

local killSec = EffectsTab:Section("Killfeed", "Left")
T(killSec, "Killfeed Enabled", "KillfeedEnabled", false, nil, "Fading feed of tracked targets you finish off")
S(killSec, "Max Entries", "KillfeedMax", 1, 10, 5, 1, nil, "Maximum number of kill rows kept on screen at once.")
S(killSec, "Duration (s)", "KillfeedDuration", 1, 20, 5, 0.1, nil, "Seconds a kill row stays before fading out.")
S(killSec, "Fade Time (s)", "KillfeedFade", 0.05, 2, 0.5, 0.01, nil, "Duration of the kill row fade-out animation.")
S(killSec, "Spacing", "KillfeedSpacing", 16, 60, 24, 1, nil, "Vertical pixel gap between stacked kill rows.")
S(killSec, "Font Size", "KillfeedFontSize", 8, 24, 13, 1, nil, "Font size of killfeed rows.")
S(killSec, "Killfeed X", "KillfeedX", 0, 3000, 0, 1, nil, "Horizontal screen position of the killfeed.")
S(killSec, "Killfeed Y", "KillfeedY", 0, 2000, 0, 1, nil, "Vertical screen position of the killfeed.")
D(killSec, "Align", "KillfeedAlign", {"Left", "Right"}, "Left", nil, "Which screen edge kill rows grow from.")
D(killSec, "Separator", "KillfeedSeparator", {" > ", " -> ", " | ", " killed "}, " > ", nil, "Text placed between the attacker and victim names.")
T(killSec, "Show Distance", "KillfeedShowDistance", false, nil, "Appends the kill distance to each killfeed row.")
X(killSec, "Distance Unit", "KillfeedDistanceUnit", "m", nil, "Unit suffix used by the killfeed distance text.")
T(killSec, "Background", "KillfeedBg", true, nil, "Draws a dark backing panel behind each kill row.")
C(killSec, "Bg Color", "KillfeedBgColor", Color3.fromRGB(10,8,14), nil, "Color of the killfeed backing panel.")
S(killSec, "Bg Transparency", "KillfeedBgTransparency", 0, 1, 0.7, 0.01, nil, "Transparency of the killfeed backing panel.")
C(killSec, "You Color", "KillfeedYouColor", Color3.fromRGB(255,220,80), nil, "Color used for your own name in the killfeed.")
C(killSec, "Name Color", "KillfeedNameColor", Color3.new(1,1,1), nil, "Color of victim names in the killfeed.")
C(killSec, "Distance Color", "KillfeedDistanceColor", Color3.fromRGB(170,170,170), nil, "Color of the killfeed distance text.")

local wallSec = WallTab:Section("Wall Check / Wallbang", "Left")
T(wallSec, "Hitbox Expander", "HitboxExpander", false, function(v)
    if not v then restoreExpandedHitboxes() end
end, "Enlarges target hitboxes for wallbang shots; turning it off restores the originals.")
D(wallSec, "Expand Target", "HitboxExpandTarget", {"Head", "HumanoidRootPart"}, "Head", function()
    restoreExpandedHitboxes()
end, "Which part is enlarged; changing it restores the previous hitbox first.")
S(wallSec, "Expand Size", "HitboxExpandSize", 0, 10, 1.5, 0.01, nil, "Multiplier by which the selected hitbox grows.")
S(wallSec, "Expand Jitter", "HitboxJitter", 0, 1, 0.5, 0.01, nil, "Random jitter applied to the expanded hitbox; 0 is steady and 1 is maximum drift.")
T(wallSec, "Wallbang Enabled", "WallbangEnabled", false, nil, "Allows shots to penetrate thin cover and still hit targets.")
S(wallSec, "Wallbang Thickness", "WallbangThickness", 1, 40, 8, 1, nil, "Maximum cover thickness in studs a wallbang shot can pass through.")
D(wallSec, "Wall Check Method", "WallCheckMethod", {"Raycast", "CanQuery"}, "Raycast", nil, "How obstruction is tested: a physics raycast or the CanQuery property.")
T(wallSec, "Ignore Water", "IgnoreWater", false, nil, "Stops water terrain from counting as a wall.")
X(wallSec, "Whitelist Names (csv)", "WhitelistPlayers", "", nil, "Comma-separated player names excluded from hitbox expansion and wallbang; empty means nobody.")

local tgtSec = TargetTab:Section("Target Attach", "Left")
T(tgtSec, "Attach On Aim", "AttachOnAim", false, nil, "Physically attaches your character to the current target while aiming.")
T(tgtSec, "Force Attach", "ForceAttach", false, nil, "Keeps the attachment active even when normal conditions would detach it.")
S(tgtSec, "Attach Offset X", "AttachOffsetX", -20, 20, 0, 0.1, nil, "Horizontal offset of the attached position relative to the target.")
S(tgtSec, "Attach Offset Y", "AttachOffsetY", -20, 20, 0, 0.1, nil, "Vertical offset of the attached position.")
S(tgtSec, "Attach Offset Z", "AttachOffsetZ", -20, 20, 0, 0.1, nil, "Depth offset of the attached position.")
T(tgtSec, "Spectate Target", "SpectateTarget", false, nil, "Locks the camera onto the target while attached.")
B(tgtSec, "Detach Now", function()
    Parallax.Flags.AttachActive = false
    detachPhysicsRef()
end, "Immediately ends the active attachment and restores your character.")

local trigSec = MiscTab:Section("Triggerbot", "Left")
T(trigSec, "Enabled", "TriggerEnabled", false, nil, "Master switch for triggerbot, which fires when the crosshair rests on an enemy.")
K(trigSec, "Trigger Key", "TriggerKey", "MouseButton3", "Hold", nil, "Key that gates triggerbot; Hold requires it pressed and Toggle latches it.")
S(trigSec, "Delay (ms)", "TriggerDelay", 0, 500, 40, 1, nil, "Wait in milliseconds before firing after the crosshair settles on a target.")
S(trigSec, "Release (ms)", "TriggerRelease", 0, 500, 60, 1, nil, "Grace period in milliseconds before triggerbot stops after leaving a target.")
S(trigSec, "Hit Chance", "TriggerHitChance", 1, 100, 100, 1, nil, "Percentage of valid triggers that actually fire.")
T(trigSec, "Team Check", "TriggerTeamCheck", false, nil, "Skips teammates when deciding to fire.")
T(trigSec, "Wall Check", "TriggerWallCheck", false, nil, "Requires line of sight before firing.")
T(trigSec, "Alive Check", "TriggerAliveCheck", false, nil, "Skips dead targets when deciding to fire.")
T(trigSec, "Target NPCs", "TriggerNPCs", false, nil, "Allows NPCs to trigger shots.")
S(trigSec, "Max Distance", "TriggerMaxDistance", 50, 5000, 1200, 1, nil, "Maximum range in studs at which triggerbot fires.")

local crossSec = MiscTab:Section("Crosshair", "Right")
T(crossSec, "Enabled", "CrosshairEnabled", false, nil, "Shows the custom crosshair overlay.")
S(crossSec, "Size", "CrosshairSize", 2, 30, 8, 1, nil, "Pixel size of the crosshair strokes.")
S(crossSec, "Gap", "CrosshairGap", 0, 20, 4, 1, nil, "Empty space between the center and each crosshair stroke.")
S(crossSec, "Thickness", "CrosshairThickness", 1, 6, 2, 1, nil, "Stroke width of the crosshair in pixels.")
T(crossSec, "Dot", "CrosshairDot", false, nil, "Adds a center dot to the crosshair.")
T(crossSec, "Outline", "CrosshairOutline", false, nil, "Outlines the crosshair strokes for contrast.")
C(crossSec, "Color", "CrosshairColor", Color3.fromHex("#6b328f"), nil, "Base color of the crosshair.")
S(crossSec, "Rotation", "CrosshairRotation", 0, 180, 0, 1, nil, "Rotates the crosshair by this many degrees.")
S(crossSec, "Dot Radius", "CrosshairDotRadius", 1, 10, 2, 0.5, nil, "Radius of the center dot when enabled.")
T(crossSec, "Circle", "CrosshairCircle", false, nil, "Adds a circular ring around the crosshair.")
S(crossSec, "Circle Radius", "CrosshairCircleRadius", 4, 60, 16, 1, nil, "Radius of the crosshair circle ring.")
T(crossSec, "Pulse", "CrosshairPulse", false, nil, "Pulses crosshair opacity and size over time.")
D(crossSec, "Math Style", "CrosshairMath", {"Off", "Fold", "Toroidal", "Rose", "Eight", "Gear", "Star", "Butterfly", "Snowflake"}, "Off", nil, "Snowflake, rose, gear and more - all drawn from the same 128-segment renderer")
S(crossSec, "Math Size", "CrosshairMathSize", 4, 60, 16, 1, nil, "Size of the mathematical crosshair pattern when a Math Style is selected.")
S(crossSec, "Math Speed", "CrosshairMathSpeed", 0, 3, 0.4, 0.01, nil, "Animation speed of the mathematical crosshair pattern.")
T(crossSec, "Click Pop", "CrosshairClickAnim", true, nil, "Crosshair size tweens outward then back on mouse click")
S(crossSec, "Click Pop Size", "CrosshairClickScale", 1, 4, 1.8, 0.1, nil, "How far the crosshair expands on click when Click Pop is on.")
S(crossSec, "Click Pop Time", "CrosshairClickTime", 0.05, 0.6, 0.18, 0.01, nil, "Duration of the click pop animation.")
T(crossSec, "Math Outline", "CrosshairMathOutline", false, nil, "Outlines the mathematical crosshair pattern.")
C(crossSec, "Target Color", "CrosshairTargetColor", Color3.fromRGB(255, 80, 80), nil, "Color the crosshair switches to when a target is acquired.")
T(crossSec, "Target Pulse", "CrosshairTargetPulse", false, nil, "Pulses the target color while locked on.")

local miscSec = MiscTab:Section("Misc", "Right")
T(miscSec, "Show Watermark", "Watermark", false, nil, "Displays the Parallax watermark text on screen.")
X(miscSec, "UI Toggle Key", "UIToggleKey", "RightShift", nil, "Key that shows or hides the whole GUI.")
T(miscSec, "Auto Reload on Respawn", "AutoRespawn", false, nil, "Reapplies configuration and state automatically after you respawn.")
T(miscSec, "Target Info Panel", "TargetInfo", false, nil, "Shows a panel with the current target name, health and distance.")
X(miscSec, "Watermark Text", "WatermarkText", "Parallax", nil, "Custom text shown in the watermark.")
S(miscSec, "Watermark X", "WatermarkX", 0, 600, 12, 1, nil, "Horizontal screen position of the watermark.")
S(miscSec, "Watermark Y", "WatermarkY", 0, 300, 6, 1, nil, "Vertical screen position of the watermark.")
S(miscSec, "Target Info X", "TargetInfoOffsetX", -400, 400, -110, 1, nil, "Horizontal offset of the target info panel.")
S(miscSec, "Target Info Y", "TargetInfoOffsetY", -300, 300, -96, 1, nil, "Vertical offset of the target info panel.")
B(miscSec, "Copy Discord Invite", function()
    local invite = "https://discord.gg/NkfU2eSgC"
    pcall(function()
        if setclipboard then setclipboard(invite)
        elseif toclipboard then toclipboard(invite)
        elseif Clipboard and Clipboard.set then Clipboard.set(invite) end
    end)
end, "Copies the community Discord server invite link to your clipboard.", Color3.fromHex("#5865F2"))
B(miscSec, "Reapply Silent Hooks", function()
    restoreSilentHooks()
    setupSilentAim()
end, "Reinstalls all silent aim hooks after another script overwrites them.")
B(miscSec, "Unload Parallax", function()
    Parallax.Unload()
end, "Disconnects everything and removes the UI.")

local uiPresets = {
    Parallax = {Accent="#6b328f", Outline="#050308", Inline="#1a1422", LightContrast="#120d18", LighterContrast="#07040b", DarkContrast="#0b0810", Text="#ece6f5", TextInactive="#8c7ca5", Hitbox="#453e4d", Outside="#241b2e", Friend="#32c832", NotificationError="#c82828", NotificationWarning="#fc9803"},
    Crimson = {Accent="#c82828", Outline="#0a0505", Inline="#2a1616", LightContrast="#231111", LighterContrast="#100808", DarkContrast="#160a0a", Text="#f0e6e6", TextInactive="#a88c8c", Hitbox="#4d3a3a", Outside="#2a1414", Friend="#32c832", NotificationError="#ff3232", NotificationWarning="#ffa500"},
    Azure = {Accent="#2f7ede", Outline="#040a12", Inline="#132436", LightContrast="#0e1c2a", LighterContrast="#050d16", DarkContrast="#07101a", Text="#e6efff", TextInactive="#8ca5c0", Hitbox="#3a4554", Outside="#101b28", Friend="#32c832", NotificationError="#e82828", NotificationWarning="#ffb400"},
    Emerald = {Accent="#21a06b", Outline="#04100a", Inline="#12291f", LightContrast="#0d1f17", LighterContrast="#050f0a", DarkContrast="#07130d", Text="#e6fff2", TextInactive="#8cbfa5", Hitbox="#3a4d42", Outside="#102018", Friend="#32c832", NotificationError="#e82828", NotificationWarning="#ffb400"},
    Gold = {Accent="#d4a017", Outline="#100c04", Inline="#2a2412", LightContrast="#221c0e", LighterContrast="#100d06", DarkContrast="#151107", Text="#fff7e6", TextInactive="#bfae8c", Hitbox="#4d463a", Outside="#241c0e", Friend="#32c832", NotificationError="#e82828", NotificationWarning="#ffb400"},
    Cyber = {Accent="#00d4ff", Outline="#00080a", Inline="#0f2226", LightContrast="#0a181b", LighterContrast="#040d0f", DarkContrast="#050e10", Text="#e6ffff", TextInactive="#8cbcc4", Hitbox="#3a4a4d", Outside="#0a181b", Friend="#32c832", NotificationError="#ff2b55", NotificationWarning="#ffcc00"},
    Mono = {Accent="#d0d0d0", Outline="#050505", Inline="#1e1e1e", LightContrast="#171717", LighterContrast="#090909", DarkContrast="#0d0d0d", Text="#f0f0f0", TextInactive="#9a9a9a", Hitbox="#4a4a4a", Outside="#1c1c1c", Friend="#32c832", NotificationError="#d03030", NotificationWarning="#d0a030"},
}

local THEME_KEYS = {"Accent", "Outline", "Inline", "LightContrast", "LighterContrast", "DarkContrast", "Text", "TextInactive", "Hitbox", "Outside", "Friend", "NotificationError", "NotificationWarning"}
local THEME_FOLDER = "parallax/themes"
local applyingTheme = false

local function currentTheme()
    local th = Library.Theme
    return {
        Accent = th.Accent[1], Outline = th.Outline, Inline = th.Inline,
        LightContrast = th.LightContrast, LighterContrast = th.LighterContrast, DarkContrast = th.DarkContrast,
        Text = th.Text, TextInactive = th.TextInactive, Hitbox = th.Hitbox, Outside = th.Outside,
        Friend = th.Friend, NotificationError = th.Notification.Error,
        NotificationWarning = th.Notification.Warning,
    }
end

local function applyTheme(tbl)
    if applyingTheme then return end
    applyingTheme = true
    for _, key in ipairs(THEME_KEYS) do
        local color = tbl[key]
        if typeof(color) == "Color3" then
            pcall(function() Library:UpdateTheme({[key] = color}) end)
            local picker = themePickers[key]
            if picker then
                local h, s, v = color:ToHSV()
                pcall(function()
                    picker:SetHue({Value = h})
                    picker:SetSaturationX({Value = s})
                    picker:SetSaturationY({Value = v})
                end)
            end
        end
    end
    applyingTheme = false
end

local function themeNames()
    local names = {}
    pcall(function()
        if not isfolder(THEME_FOLDER) then return end
        for _, file in ipairs(listfiles(THEME_FOLDER)) do
            local name = string.match(file, "([^/\\]+)%.json$")
            if name then names[#names + 1] = name end
        end
    end)
    table.sort(names)
    return names
end

local function saveTheme(name)
    name = (name and name ~= "") and name or "default"
    pcall(function()
        if isfolder and not isfolder(THEME_FOLDER) then makefolder(THEME_FOLDER) end
    end)
    local data = {}
    local theme = currentTheme()
    for _, key in ipairs(THEME_KEYS) do
        if typeof(theme[key]) == "Color3" then data[key] = theme[key]:ToHex() end
    end
    pcall(function() writefile(THEME_FOLDER .. "/" .. name .. ".json", HttpService:JSONEncode(data)) end)
end

local function loadTheme(name)
    name = (name and name ~= "") and name or "default"
    local ok, raw = pcall(function() return isfile(THEME_FOLDER .. "/" .. name .. ".json") and readfile(THEME_FOLDER .. "/" .. name .. ".json") or nil end)
    if not ok or not raw or raw == "" then return end
    local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not ok2 or type(data) ~= "table" then return end
    local tbl = {}
    for _, key in ipairs(THEME_KEYS) do
        if type(data[key]) == "string" then tbl[key] = Color3.fromHex(data[key]) end
    end
    applyTheme(tbl)
end

local function deleteTheme(name)
    name = (name and name ~= "") and name or "default"
    pcall(function()
        local path = THEME_FOLDER .. "/" .. name .. ".json"
        if isfile(path) then delfile(path) end
    end)
end

local themeSec = MiscTab:Section("Theme Presets", "Left")
D(themeSec, "Built-in Preset", "UIBuiltInPreset", {"Parallax", "Crimson", "Azure", "Emerald", "Gold", "Cyber", "Mono"}, "Parallax", function(v)
    local preset = uiPresets[v]
    if not preset then return end
    local tbl = {}
    for _, key in ipairs(THEME_KEYS) do
        if preset[key] then tbl[key] = Color3.fromHex(preset[key]) end
    end
    applyTheme(tbl)
end, "Instantly applies one of the seven shipped color palettes.")
X(themeSec, "Preset Name", "ThemePresetName", "default", nil, "Name used by the Save, Load and Delete Theme buttons for the custom theme file.")
local presetLabel = themeSec:Label("Themes: " .. table.concat(themeNames(), ", "))
B(themeSec, "Save Theme", function()
    local name = Parallax.Flags.ThemePresetName or "default"
    saveTheme(name)
    presetLabel:Set("Themes: " .. table.concat(themeNames(), ", "))
end, "Writes the current palette to a JSON theme file under that name.")
B(themeSec, "Load Theme", function()
    loadTheme(Parallax.Flags.ThemePresetName or "default")
end, "Reads the named theme file and applies its colors.")
B(themeSec, "Delete Theme", function()
    local name = Parallax.Flags.ThemePresetName or "default"
    deleteTheme(name)
    presetLabel:Set("Themes: " .. table.concat(themeNames(), ", "))
end, "Removes the named theme file from disk.")
X(themeSec, "Theme Code", "ThemeCode", "", nil, "Paste a PX1 code to share or restore an exact palette")
B(themeSec, "Copy Theme Code", function()
    local th = currentTheme()
    local parts = {}
    for _, key in ipairs(THEME_KEYS) do
        if typeof(th[key]) == "Color3" then parts[#parts + 1] = th[key]:ToHex() end
    end
    local code = "PX1:" .. table.concat(parts, ",")
    flagSet("ThemeCode", code)
    pcall(function()
        if setclipboard then setclipboard(code)
        elseif toclipboard then toclipboard(code)
        elseif Clipboard and Clipboard.set then Clipboard.set(code) end
    end)
end, "Copies the current palette as a shareable PX1 string")
B(themeSec, "Load Theme Code", function()
    local body = string.match(Parallax.Flags.ThemeCode or "", "^PX1:(.+)$")
    if not body then return end
    local i, tbl = 0, {}
    for hex in string.gmatch(body, "[^,]+") do
        i = i + 1
        local key = THEME_KEYS[i]
        if key then tbl[key] = Color3.fromHex(hex) end
    end
    applyTheme(tbl)
end, "Applies a pasted PX1 palette string")

local cfgSec = ConfigTab:Section("Config", "Left")
T(cfgSec, "Auto Load Config", "AutoLoadConfig", true, nil, "Loads the named config automatically when the script starts.")
X(cfgSec, "Auto Config Name", "AutoConfigName", "default", nil, "Config file name loaded at startup.")
T(cfgSec, "Auto Load Theme", "AutoLoadTheme", true, nil, "Loads the named theme automatically at startup.")
X(cfgSec, "Auto Theme Name", "AutoThemeName", "default", nil, "Theme file name loaded at startup.")
X(cfgSec, "Config Name", "ConfigName", "default", nil, "Name used by the Save, Load and Delete Config buttons below.")
B(cfgSec, "Save Config", function()
    Parallax.SaveConfig(Parallax.Flags.ConfigName or "default")
end, "Writes all current flag values to the named config file.")
B(cfgSec, "Load Config", function()
    Parallax.LoadConfig(Parallax.Flags.ConfigName or "default")
end, "Restores all flag values from the named config file.")
B(cfgSec, "Delete Config", function()
    Parallax.DeleteConfig(Parallax.Flags.ConfigName or "default")
end, "Deletes the named config file.")

local colorSec = CustomTab:Section("Universal Colors", "Left")
D(colorSec, "Color Mode", "ColorMode", {"Off", "Static", "Switch", "Gradient", "Rainbow", "Pulse", "Lightning", "Cosmic", "Galaxy", "Matrix"}, "Off", nil, "Global color animation applied to all features; Off keeps each feature own color.")
C(colorSec, "Second Color", "ColorSecondary", Color3.fromRGB(255, 80, 180), nil, "Second color used by Switch, Gradient and Rainbow style modes.")
S(colorSec, "Color Speed", "ColorSpeed", 0.1, 5, 1, 0.01, nil, "Rate at which the universal color animation advances.")
S(colorSec, "Switch Time (s)", "ColorSwitchTime", 0.1, 10, 2, 0.01, nil, "Seconds between color flips when Color Mode is Switch.")

if Parallax.Flags.AutoLoadTheme ~= false then
    pcall(function()
        local name = Parallax.Flags.AutoThemeName or "default"
        local path = THEME_FOLDER .. "/" .. name .. ".json"
        if isfile and isfile(path) and readfile then
            local ok, data = pcall(function() return HttpService:JSONDecode(readfile(path)) end)
            if ok and type(data) == "table" then
                local tbl = {}
                for _, key in ipairs(THEME_KEYS) do
                    if type(data[key]) == "string" then tbl[key] = Color3.fromHex(data[key]) end
                end
                for key, color in pairs(tbl) do
                    pcall(function() Library:UpdateTheme({[key] = color}) end)
                end
            end
        end
    end)
end

local uiSec = CustomTab:Section("UI Colors", "Right")
local themeDefaults = currentTheme()
local function themePicker(title, key, tt)
    C(uiSec, title, key, themeDefaults[key], function(v)
        if key == "Accent" then Parallax.Accent = v end
        pcall(function() Library:UpdateTheme({[key] = v}) end)
    end, tt)
end
themePicker("Accent", "Accent", "Accent color used for highlights and buttons.")
themePicker("Outline", "Outline", "Color of UI element outlines.")
themePicker("Inline", "Inline", "Color of inner element borders.")
themePicker("Light Contrast", "LightContrast", "Background color for light contrast panels.")
themePicker("Lighter Contrast", "LighterContrast", "Background color for lighter contrast panels.")
themePicker("Dark Contrast", "DarkContrast", "Background color for dark contrast panels.")
themePicker("Text", "Text", "Primary UI text color.")
themePicker("Inactive Text", "TextInactive", "Color of inactive or disabled text.")
themePicker("Hitbox", "Hitbox", "Color used for hitbox overlays.")
themePicker("Outside", "Outside", "Color used for out-of-view indicators.")
themePicker("Friend", "Friend", "Color used to mark friends.")
themePicker("Error", "NotificationError", "Color used for error notifications.")
themePicker("Warning", "NotificationWarning", "Color used for warning notifications.")

local aimSec = CustomTab:Section("Aim Fine Tuning", "Left")
S(aimSec, "Aim Speed Cap", "AimSpeedCap", 0, 90, 0, 1, nil, "Maximum rotation speed allowed by aim smoothing; 0 means uncapped.")
S(aimSec, "Snap Strength", "SnapStrength", 0, 1, 0, 0.01, nil, "Minimum smoothing factor applied per step; raises weak smoothing toward an instant snap.")
S(aimSec, "Retarget Delay (s)", "RetargetDelay", 0, 5, 0.15, 0.01, nil, "Minimum time on a target before switching; stops the aimbot flapping between two nearby moving targets. 0 allows instant switching.")
D(aimSec, "FOV Center", "FovCenter", {"Mouse", "Screen Center"}, "Mouse", nil, "Whether this fine-tune FOV is measured from the cursor or the screen center.")
S(aimSec, "Humanize Jitter Max", "HumanizeMax", 0, 5, 2, 0.01, nil, "Upper bound on the humanize wobble regardless of Humanize Amount.")
T(aimSec, "First Person Body Sync", "FPBodySync", true, nil, "Keeps the character body aligned with the camera in first person while aiming.")

local silentSec = CustomTab:Section("Silent Tuning", "Right")
S(silentSec, "Silent Switch Time", "SilentSwitchTime", 0.1, 10, 1, 0.01, nil, "Stored timing value for silent mode switching; it currently has no runtime consumer.")
T(silentSec, "Silent Cache", "SilentCache", false, nil, "Caches the silent aim point instead of recomputing it on every shot.")
S(silentSec, "Silent Cache Time", "SilentCacheTime", 0.1, 5, 0.5, 0.01, nil, "Seconds a cached silent aim point remains valid before refresh.")

Window:CaptureLayout()
Window:SwitchTab(AimTab)

local Watermark = makeDrawing("Text", {Size = 13, Center = false, Outline = true, Color = Color3.new(1,1,1), Visible = false, ZIndex = 240, Font = 2, Text = "Parallax"})
local TargetInfoBg = makeDrawing("Square", {Filled = true, Thickness = 1, Color = Color3.fromRGB(12, 9, 18), Transparency = 0.85, Visible = false, ZIndex = 238})
local TargetInfoBorder = makeDrawing("Square", {Filled = false, Thickness = 1, Color = Color3.fromHex("#6b328f"), Transparency = 1, Visible = false, ZIndex = 239})
local TargetInfoName = makeDrawing("Text", {Size = 13, Center = false, Outline = true, Color = Color3.new(1,1,1), Visible = false, ZIndex = 241, Font = 2, Text = "Target: None"})
local TargetInfoHealth = makeDrawing("Text", {Size = 12, Center = false, Outline = true, Color = Color3.fromRGB(180,180,180), Visible = false, ZIndex = 241, Font = 2, Text = "Health: -"})
local TargetInfoDist = makeDrawing("Text", {Size = 12, Center = false, Outline = true, Color = Color3.fromRGB(180,180,180), Visible = false, ZIndex = 241, Font = 2, Text = "Distance: -"})

Parallax.FX = {
    HitDirs = {Vector2.new(-1,-1), Vector2.new(1,-1), Vector2.new(-1,1), Vector2.new(1,1)},
    HitMarker = {},
    DamageNumbers = {},
    KillRows = {},
    KillEntries = {},
    RadarDirs = {
        {"N", Vector3.new(0,0,-1)}, {"E", Vector3.new(1,0,0)},
        {"S", Vector3.new(0,0,1)}, {"W", Vector3.new(-1,0,0)},
    },
    RadarBg = makeDrawing("Square", {Filled = true, Thickness = 1, Color = Color3.fromRGB(8,6,12), Transparency = 0.55, Visible = false, ZIndex = 244}),
    RadarRing = makeDrawing("Circle", {Thickness = 1, Filled = false, Radius = 72, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 245, NumSides = 64}),
    RadarSweep = makeDrawing("Line", {Thickness = 2, Color = Parallax.Accent, Transparency = 1, Visible = false, ZIndex = 246}),
    RadarGrid = {},
    RadarBlips = {},
    RadarLabels = {},
    entityLastHp = setmetatable({}, {__mode = "k"}),
    hitMarkerAt = 0,
}
for i = 1, 4 do
    Parallax.FX.HitMarker[i] = makeDrawing("Line", {Thickness = 2, Color = Color3.new(1,1,1), Visible = false, ZIndex = 250})
end
for i = 1, 16 do
    Parallax.FX.DamageNumbers[i] = {obj = makeDrawing("Text", {Size = 16, Center = true, Outline = true, Color = Color3.new(1,1,1), Visible = false, ZIndex = 249}), at = 0, origin = Vector2.new(), amount = 0}
end
for i = 1, 10 do
    Parallax.FX.KillRows[i] = {
        bg = makeDrawing("Square", {Filled = true, Thickness = 1, Color = Color3.fromRGB(10,8,14), Transparency = 0.7, Visible = false, ZIndex = 246}),
        tag = makeDrawing("Text", {Size = 13, Center = false, Outline = true, Color = Color3.fromRGB(255,220,80), Visible = false, ZIndex = 247}),
        name = makeDrawing("Text", {Size = 13, Center = false, Outline = true, Color = Color3.new(1,1,1), Visible = false, ZIndex = 247}),
        dist = makeDrawing("Text", {Size = 11, Center = false, Outline = true, Color = Color3.fromRGB(170,170,170), Visible = false, ZIndex = 247}),
    }
end
for i = 1, 2 do
    Parallax.FX.RadarGrid[i] = makeDrawing("Line", {Thickness = 1, Color = Parallax.Accent, Transparency = 0.7, Visible = false, ZIndex = 245})
end
for i = 1, 32 do
    Parallax.FX.RadarBlips[i] = makeDrawing("Circle", {Thickness = 1, Filled = true, Radius = 3, Color = Parallax.Accent, Visible = false, ZIndex = 247})
end
for i = 1, 4 do
    Parallax.FX.RadarLabels[i] = makeDrawing("Text", {Size = 11, Center = true, Outline = true, Color = Color3.new(1,1,1), Visible = false, ZIndex = 247})
end


local function inputMatches(input, keyName)
    if not keyName or keyName == "" then return false end
    if input.UserInputType == Enum.UserInputType.Keyboard then
        return input.KeyCode.Name == keyName
    end
    return input.UserInputType.Name == keyName
end

connect(UserInputService.InputBegan, function(input, gp)
    if gp then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        Parallax._crossClickAt = os.clock()
    end
    if inputMatches(input, Parallax.Flags.UIToggleKey or "RightShift") then
        if Library and Library.ChangeVisible then
            Library:ChangeVisible(not Library.WindowVisible)
            Parallax.UI.Visible = Library.WindowVisible
        end
    end
    if inputMatches(input, Parallax.Flags.AimKey or "MouseButton2") then
        if Parallax.Flags.AimKeyMode == "Toggle" then
            aimState.Toggle = not aimState.Toggle
        else
            aimState.Active = true
        end
    end
    if inputMatches(input, Parallax.Flags.SilentKey or "MouseButton2") then
        if Parallax.Flags.SilentKeyMode == "Toggle" then
            Parallax.Flags._SilentToggleState = not Parallax.Flags._SilentToggleState
        else
            Parallax.Flags._SilentHoldState = true
        end
    end
    if inputMatches(input, Parallax.Flags.TriggerKey or "MouseButton3") then
        if Parallax.Flags.TriggerKeyMode == "Toggle" then
            Parallax.Trigger.Toggle = not Parallax.Trigger.Toggle
        else
            Parallax.Trigger.Active = true
        end
    end
end)

connect(UserInputService.InputEnded, function(input)
    if inputMatches(input, Parallax.Flags.AimKey or "MouseButton2") then
        if Parallax.Flags.AimKeyMode ~= "Toggle" then
            aimState.Active = false
        end
    end
    if inputMatches(input, Parallax.Flags.SilentKey or "MouseButton2") then
        if Parallax.Flags.SilentKeyMode ~= "Toggle" then
            Parallax.Flags._SilentHoldState = false
        end
    end
    if inputMatches(input, Parallax.Flags.TriggerKey or "MouseButton3") then
        if Parallax.Flags.TriggerKeyMode ~= "Toggle" then
            Parallax.Trigger.Active = false
        end
    end
end)

if Parallax.IsTouch then
    local gui = Instance.new("ScreenGui")
    protectGui(gui)
    Parallax.MobileGui = gui

    local menu = Instance.new("TextButton")
    menu.Size = UDim2.fromOffset(52, 52)
    menu.Position = UDim2.new(1, -62, 0, 70)
    menu.BackgroundColor3 = Parallax.Dark3
    menu.BackgroundTransparency = 0.25
    menu.TextColor3 = Parallax.Text
    menu.Font = Enum.Font.GothamBold
    menu.TextSize = 12
    menu.Text = "MENU"
    menu.AutoButtonColor = false
    menu.Parent = gui
    Instance.new("UICorner", menu).CornerRadius = UDim.new(1, 0)
    local stroke = Instance.new("UIStroke", menu)
    stroke.Color = Parallax.Accent2
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    Library.Bridge.menuButton = menu

    local drag
    connect(menu.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.Touch and not drag then
            drag = {input = input, start = input.Position, origin = menu.Position, moved = false}
        end
    end)
    connect(UserInputService.InputChanged, function(input)
        if not drag or input ~= drag.input then return end
        local d = input.Position - drag.start
        if not drag.moved and Vector2.new(d.X, d.Y).Magnitude < 8 then return end
        drag.moved = true
        local o, area, size = drag.origin, gui.AbsoluteSize, menu.AbsoluteSize
        local x = math.clamp(o.X.Scale * area.X + o.X.Offset + d.X, 0, area.X - size.X)
        local y = math.clamp(o.Y.Scale * area.Y + o.Y.Offset + d.Y, 0, area.Y - size.Y)
        menu.Position = UDim2.fromOffset(x, y)
    end)
    connect(UserInputService.InputEnded, function(input)
        if not drag or input ~= drag.input then return end
        local tapped = not drag.moved
        drag = nil
        if tapped then
            Library:ChangeVisible(not Library.WindowVisible)
            Parallax.UI.Visible = Library.WindowVisible
        end
    end)

    connect(UserInputService.InputBegan, function(input, gp)
        if input.UserInputType == Enum.UserInputType.Touch and not gp then
            Parallax.TapPoint = Vector2.new(input.Position.X, input.Position.Y)
        end
    end)

    RunService:BindToRenderStep("ParallaxAim", Enum.RenderPriority.Camera.Value + 1, function(dt)
        Camera = Workspace.CurrentCamera or Camera
        applyAim(dt)
    end)

    if not (hookmetamethod and getnamecallmethod) then
        warn("[Parallax] silent aim unavailable: executor has no hookmetamethod/getnamecallmethod")
        pcall(function()
            game:GetService("StarterGui"):SetCore("SendNotification", {
                Title = "Parallax", Text = "Silent aim unsupported by this executor", Duration = 8,
            })
        end)
    end
end

function Parallax.SaveConfig(name)
    name = (name and name ~= "") and name or "default"
    local okFs = pcall(function() return writefile and readfile and (isfolder or makefolder) end)
    if not okFs or not writefile then return end
    pcall(function()
        if isfolder and not isfolder(Parallax.ConfigFolder) then
            makefolder(Parallax.ConfigFolder)
        end
    end)
    local data = {}
    for k, v in pairs(Parallax.Flags) do
        if typeof(v) == "Color3" then
            data[k] = {__type = "Color3", r = v.R, g = v.G, b = v.B}
        elseif typeof(v) == "EnumItem" then
            data[k] = {__type = "EnumItem", name = v.Name}
        elseif type(v) == "string" or type(v) == "number" or type(v) == "boolean" then
            data[k] = v
        end
    end
    pcall(function()
        writefile(Parallax.ConfigFolder .. "/" .. name .. ".json", HttpService:JSONEncode(data))
    end)
end

function Parallax.LoadConfig(name)
    name = (name and name ~= "") and name or "default"
    if not readfile or not isfile then return end
    local path = Parallax.ConfigFolder .. "/" .. name .. ".json"
    local ok, raw = pcall(function() return isfile(path) and readfile(path) or nil end)
    if not ok or not raw or raw == "" then return end
    local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not ok2 or type(data) ~= "table" then return end
    for k, v in pairs(data) do
        if type(v) == "table" and v.__type == "Color3" then
            flagSet(k, Color3.new(v.r or 0, v.g or 0, v.b or 0))
        elseif type(v) == "table" and v.__type == "EnumItem" then
            flagSet(k, tostring(v.name))
        elseif type(v) == "string" or type(v) == "number" or type(v) == "boolean" then
            flagSet(k, v)
        end
    end
end

function Parallax.DeleteConfig(name)
    name = (name and name ~= "") and name or "default"
    if not delfile or not isfile then return end
    local path = Parallax.ConfigFolder .. "/" .. name .. ".json"
    pcall(function()
        if isfile(path) then delfile(path) end
    end)
end

connect(Players.PlayerRemoving, function(plr)
    removeESP(plr)
    clearHighlight(plr)
end)

local attachCharWatch
local function watchAttachParts(char)
    if attachCharWatch then
        pcall(function() attachCharWatch:Disconnect() end)
    end
    attachCharWatch = connect(char.DescendantAdded, function(d)
        if attachState.Active then attachNoclipPart(d) end
    end)
end

connect(LocalPlayer.CharacterRemoving, function()
    if attachState.Active then
        attachState.ReturnOnRespawn = true
        local saved = attachState.LastCFrame
        detachPhysicsRef(false)
        attachState.LastCFrame = saved
    end
end)

connect(LocalPlayer.CharacterAdded, function(char)
    watchAttachParts(char)
    task.wait(0.5)
    if attachState.ReturnOnRespawn then
        attachState.ReturnOnRespawn = false
        local hrp = char:WaitForChild("HumanoidRootPart", 10)
        if hrp and attachState.LastCFrame then
            pcall(function() hrp.CFrame = attachState.LastCFrame end)
        end
    end
    if Parallax.Flags.AutoRespawn then
        detachPhysicsRef()
    end
end)

if LocalPlayer.Character then
    watchAttachParts(LocalPlayer.Character)
end

local function isTriggerActive()
    if not Parallax.Flags.TriggerEnabled then return false end
    if Parallax.IsTouch then return true end
    local mode = Parallax.Flags.TriggerKeyMode or "Hold"
    if mode == "Always" then return true end
    if mode == "Toggle" then return Parallax.Trigger.Toggle end
    return Parallax.Trigger.Active
end

local function triggerCanHit(plr)
    if not plr or plr == LocalPlayer then return false end
    if Parallax.Flags.TriggerTeamCheck and not isEnemy(plr) then return false end
    if Parallax.Flags.TriggerAliveCheck and not isAlive(plr) then return false end
    return true
end

local function updateCrosshair()
    local enabled = Parallax.Flags.CrosshairEnabled == true
    local pos = getMousePos()
    local clickMul = 1
    if Parallax.Flags.CrosshairClickAnim ~= false then
        local dur = Parallax.Flags.CrosshairClickTime or 0.18
        local age = os.clock() - (Parallax._crossClickAt or -1)
        if age >= 0 and age < dur then
            clickMul = 1 + ((Parallax.Flags.CrosshairClickScale or 1.8) - 1) * math.sin(math.pi * (age / dur))
        end
    end
    local size = (Parallax.Flags.CrosshairSize or 8) * clickMul
    local gap = (Parallax.Flags.CrosshairGap or 4) * clickMul
    local t = Parallax.Flags.CrosshairThickness or 2
    local col = universalColor(Parallax.Flags.CrosshairColor or Parallax.Accent, os.clock(), 0.5)
    if Parallax.Flags.CrosshairTargetColor and ((Parallax.Target and isMarkedTarget(Parallax.Target)) or (Parallax.SilentTarget and isMarkedTarget(Parallax.SilentTarget))) then
        local pulse = Parallax.Flags.CrosshairTargetPulse and (0.6 + 0.4 * math.sin(os.clock() * 8)) or 1
        col = Parallax.Flags.CrosshairTargetColor:Lerp(Color3.new(1, 1, 1), 1 - pulse)
    end
    local rot = math.rad(Parallax.Flags.CrosshairRotation or 0)
    local dirs = {Vector2.new(0,-1), Vector2.new(1,0), Vector2.new(0,1), Vector2.new(-1,0)}
    local cosr, sinr = math.cos(rot), math.sin(rot)
    for i = 1, 4 do
        local d = dirs[i]
        local rdir = Vector2.new(d.X * cosr - d.Y * sinr, d.X * sinr + d.Y * cosr)
        local from = pos + rdir * gap
        local to = pos + rdir * (gap + size)
        local l = CrosshairLines[i]
        local o = CrosshairOutlineLines[i]
        l.From = from
        l.To = to
        l.Color = col
        l.Thickness = t
        l.Visible = enabled
        o.From = from
        o.To = to
        o.Thickness = t + 2
        o.Color = Color3.new(0,0,0)
        o.Visible = enabled and Parallax.Flags.CrosshairOutline ~= false
    end
    local pulse = Parallax.Flags.CrosshairPulse and (1 + 0.18 * math.sin(os.clock() * 7)) or 1
    CrosshairDot.Position = pos
    CrosshairDot.Color = col
    CrosshairDot.Radius = (Parallax.Flags.CrosshairDotRadius or math.max(1, t - 0.5)) * pulse * clickMul
    CrosshairDot.Visible = enabled and Parallax.Flags.CrosshairDot == true
    CrosshairCircle.Position = pos
    CrosshairCircle.Color = col
    CrosshairCircle.Radius = (Parallax.Flags.CrosshairCircleRadius or 16) * pulse * clickMul
    CrosshairCircle.Thickness = t
    CrosshairCircle.Visible = enabled and Parallax.Flags.CrosshairCircle == true
    local mathStyle = Parallax.Flags.CrosshairMath or "Off"
    if enabled and mathStyle ~= "Off" then
        for i = 1, 4 do
            CrosshairLines[i].Visible = false
            CrosshairOutlineLines[i].Visible = false
        end
        drawMathCrosshair(mathStyle, pos, col, os.clock() * (Parallax.Flags.CrosshairMathSpeed or 0.4),
            (Parallax.Flags.CrosshairMathSize or 16) * clickMul, t, Parallax.Flags.CrosshairMathOutline == true)
    else
        hideMathCrosshair()
    end
end

local function updateTriggerbot()
    if not isTriggerActive() then return end
    local now = os.clock() * 1000
    if now - (Parallax.Trigger.LastFire or 0) < (Parallax.Flags.TriggerDelay or 40) then return end
    local mpos = getMousePos()
    if Parallax.Flags.AimMode == "Camera" then
        local vp = Camera.ViewportSize
        mpos = Vector2.new(vp.X / 2, vp.Y / 2)
    end
    local ray = Camera:ViewportPointToRay(mpos.X, mpos.Y)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {LocalPlayer.Character, Camera}
    local result = Workspace:Raycast(ray.Origin, ray.Direction * (Parallax.Flags.TriggerMaxDistance or 1200), params)
    if not result then return end
    local model = result.Instance:FindFirstAncestorOfClass("Model")
    local plr = model and Players:GetPlayerFromCharacter(model)
    local ent = plr or model
    if not ent then return end
    if plr then
        if not triggerCanHit(plr) then return end
    else
        if not Parallax.Flags.TriggerNPCs then return end
        if not isAlive(model) then return end
    end
    if Parallax.Flags.TriggerWallCheck and not isVisible(result.Instance, model) then
        return
    end
    if Parallax.RNG:NextNumber(0, 100) > (Parallax.Flags.TriggerHitChance or 100) then
        return
    end
    local tool = Parallax.IsTouch and LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
    if tool then
        pcall(function() tool:Activate() end)
    else
        pcall(function() mouse1press() end)
    end
    Parallax.Trigger.LastFire = now
    Parallax._crossClickAt = os.clock()
    task.delay((Parallax.Flags.TriggerRelease or 60) / 1000, function()
        if tool then
            pcall(function() tool:Deactivate() end)
        else
            pcall(function() mouse1release() end)
        end
    end)
end

function Parallax.FX.checkHitFeedback(now)
    local FX = Parallax.FX
    if not (Parallax.Flags.HitMarker or Parallax.Flags.DamageNumbers or Parallax.Flags.KillfeedEnabled) then return end
    for ent, _ in pairs(Parallax.ESP) do
        local char = getEntityChar(ent)
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hum and hrp then
            local hp = hum.Health
            local last = FX.entityLastHp[ent]
            if last ~= nil and hp < last then
                local dmg = math.floor(last - hp)
                if dmg > 0 and (Parallax.Target == ent or Parallax.SilentTarget == ent or Parallax.Flags.UniversalHitFeedback) then
                    FX.hitMarkerAt = now
                    if Parallax.Flags.DamageNumbers then
                        for i = 1, #FX.DamageNumbers do
                            local rec = FX.DamageNumbers[i]
                            if rec.at <= 0 or now - rec.at > (Parallax.Flags.DamageNumberDuration or 0.65) then
                                local sp, on = worldToScreen(hrp.Position)
                                if on then
                                    rec.origin = sp + Vector2.new(Parallax.RNG:NextInteger(-12, 12), Parallax.RNG:NextInteger(-8, 8))
                                    rec.amount = dmg
                                    rec.at = now
                                end
                                break
                            end
                        end
                    end
                end
                if hp <= 0 and last > 0 and Parallax.Flags.KillfeedEnabled then
                    table.insert(FX.KillEntries, 1, {name = getEntityName(ent), dist = math.floor(getDistanceFromCharacter(hrp)), at = now})
                    local maxE = math.clamp(math.floor(Parallax.Flags.KillfeedMax or 5), 1, #FX.KillRows)
                    while #FX.KillEntries > maxE do table.remove(FX.KillEntries) end
                end
            end
            FX.entityLastHp[ent] = hp
        end
    end
end

function Parallax.FX.updateHitFeedback(now)
    local FX = Parallax.FX
    if Parallax.Flags.HitMarker then
        local age = now - FX.hitMarkerAt
        local dur = Parallax.Flags.HitMarkerDuration or 0.15
        local show = age >= 0 and age < dur
        local pos = getMousePos()
        if Parallax.Flags.AimMode == "Camera" then
            local vp = Camera.ViewportSize
            pos = Vector2.new(vp.X / 2, vp.Y / 2)
        end
        local gap = (Parallax.Flags.HitMarkerGap or 6) + (show and (1 - age / dur) * 4 or 0)
        local len = Parallax.Flags.HitMarkerSize or 7
        local col = universalColor(Parallax.Flags.HitMarkerColor or Color3.new(1,1,1), now, 0.5)
        for i = 1, 4 do
            local d = FX.HitDirs[i]
            FX.HitMarker[i].From = pos + d * gap
            FX.HitMarker[i].To = pos + d * (gap + len)
            FX.HitMarker[i].Color = col
            FX.HitMarker[i].Thickness = Parallax.Flags.HitMarkerThickness or 2
            FX.HitMarker[i].Visible = show
        end
    else
        for i = 1, 4 do FX.HitMarker[i].Visible = false end
    end
    local numDur = Parallax.Flags.DamageNumberDuration or 0.65
    for i = 1, #FX.DamageNumbers do
        local rec = FX.DamageNumbers[i]
        local age = rec.at > 0 and now - rec.at or math.huge
        if Parallax.Flags.DamageNumbers and age >= 0 and age < numDur then
            local p = age / numDur
            rec.obj.Position = rec.origin + Vector2.new(math.sin(p * math.pi) * (Parallax.Flags.DamageNumberDrift or 10), -(Parallax.Flags.DamageNumberRise or 40) * p)
            rec.obj.Text = tostring(rec.amount)
            rec.obj.Size = Parallax.Flags.DamageNumberSize or 16
            rec.obj.Color = universalColor(Parallax.Flags.DamageNumberColor or Color3.fromRGB(255,90,90), now, p)
            rec.obj.Transparency = 1 - p
            rec.obj.Visible = true
        else
            rec.obj.Visible = false
        end
    end
end

function Parallax.FX.updateKillfeed(now)
    local FX = Parallax.FX
    local enabled = Parallax.Flags.KillfeedEnabled == true
    local dur = Parallax.Flags.KillfeedDuration or 5
    local fade = math.max(Parallax.Flags.KillfeedFade or 0.5, 0.01)
    local maxRows = math.clamp(math.floor(Parallax.Flags.KillfeedMax or 5), 1, #FX.KillRows)
    local vp = Camera.ViewportSize
    local right = Parallax.Flags.KillfeedAlign == "Right"
    local ux = Parallax.Flags.KillfeedX or 0
    local uy = Parallax.Flags.KillfeedY or 0
    local baseX = ux > 0 and ux or (right and vp.X - 240 or 12)
    local baseY = uy > 0 and uy or 90
    local spacing = Parallax.Flags.KillfeedSpacing or 24
    local fsize = Parallax.Flags.KillfeedFontSize or 13
    for i = 1, #FX.KillRows do
        local row = FX.KillRows[i]
        local entry = FX.KillEntries[i]
        local age = entry and (now - entry.at) or math.huge
        if enabled and i <= maxRows and entry and age >= 0 and age < dur then
            local alpha = math.clamp(math.min(age / fade, (dur - age) / fade), 0, 1)
            local y = baseY + (i - 1) * spacing
            row.tag.Text = "You"
            row.name.Text = (Parallax.Flags.KillfeedSeparator or " > ") .. entry.name
            row.dist.Text = Parallax.Flags.KillfeedShowDistance and (tostring(entry.dist) .. (Parallax.Flags.KillfeedDistanceUnit or "m")) or ""
            row.tag.Position = Vector2.new(baseX + 6, y + 3)
            row.name.Position = Vector2.new(baseX + 6 + row.tag.TextBounds.X + 4, y + 3)
            row.dist.Position = Vector2.new(baseX + 6 + row.tag.TextBounds.X + 4 + row.name.TextBounds.X + 6, y + 3)
            local w = math.max(120, row.tag.TextBounds.X + row.name.TextBounds.X + row.dist.TextBounds.X + 20)
            row.bg.Position = Vector2.new(baseX, y)
            row.bg.Size = Vector2.new(w, spacing - 4)
            row.bg.Color = Parallax.Flags.KillfeedBgColor or Color3.fromRGB(10,8,14)
            row.bg.Transparency = math.clamp(1 - (Parallax.Flags.KillfeedBgTransparency or 0.7) * alpha, 0, 1)
            row.tag.Color = Parallax.Flags.KillfeedYouColor or Color3.fromRGB(255,220,80)
            row.name.Color = Parallax.Flags.KillfeedNameColor or Color3.new(1,1,1)
            row.dist.Color = Parallax.Flags.KillfeedDistanceColor or Color3.fromRGB(170,170,170)
            row.tag.Size = fsize
            row.tag.Transparency = 1 - alpha
            row.tag.Visible = true
            row.name.Size = fsize
            row.name.Transparency = 1 - alpha
            row.name.Visible = true
            row.dist.Size = fsize
            row.dist.Transparency = 1 - alpha
            row.dist.Visible = true
            row.bg.Visible = false
        else
            row.bg.Visible = false
            row.tag.Visible = false
            row.name.Visible = false
            row.dist.Visible = false
        end
    end
end

function Parallax.FX.updateRadar(now)
    local FX = Parallax.FX
    if Parallax.Flags.RadarEnabled ~= true then
        FX.RadarBg.Visible = false
        FX.RadarRing.Visible = false
        FX.RadarSweep.Visible = false
        for _, d in ipairs(FX.RadarGrid) do d.Visible = false end
        for _, d in ipairs(FX.RadarBlips) do d.Visible = false end
        for _, d in ipairs(FX.RadarLabels) do d.Visible = false end
        return
    end
    local vp = Camera.ViewportSize
    local radius = Parallax.Flags.RadarRadius or 72
    local ux = Parallax.Flags.RadarX or 0
    local uy = Parallax.Flags.RadarY or 0
    local cx = ux > 0 and ux or (vp.X - radius - 24)
    local cy = uy > 0 and uy or (radius + 24)
    FX.RadarBg.Position = Vector2.new(cx - radius, cy - radius)
    FX.RadarBg.Size = Vector2.new(radius * 2, radius * 2)
    FX.RadarBg.Color = Parallax.Flags.RadarBgColor or Color3.fromRGB(8,6,12)
    FX.RadarBg.Transparency = Parallax.Flags.RadarBgTransparency or 0.55
    FX.RadarBg.Visible = true
    FX.RadarRing.Position = Vector2.new(cx, cy)
    FX.RadarRing.Radius = radius
    FX.RadarRing.Color = Parallax.Flags.RadarColor or Parallax.Accent
    FX.RadarRing.Thickness = Parallax.Flags.RadarThickness or 1
    FX.RadarRing.NumSides = 64
    FX.RadarRing.Visible = true
    local sweepAng = now * (Parallax.Flags.RadarSweepSpeed or 1.2)
    FX.RadarSweep.From = Vector2.new(cx, cy)
    FX.RadarSweep.To = Vector2.new(cx + math.cos(sweepAng) * radius, cy + math.sin(sweepAng) * radius)
    FX.RadarSweep.Color = Parallax.Flags.RadarSweepColor or Parallax.Accent
    FX.RadarSweep.Thickness = Parallax.Flags.RadarSweepThickness or 2
    FX.RadarSweep.Visible = Parallax.Flags.RadarSweep ~= false
    if Parallax.Flags.RadarGrid then
        FX.RadarGrid[1].From = Vector2.new(cx - radius, cy)
        FX.RadarGrid[1].To = Vector2.new(cx + radius, cy)
        FX.RadarGrid[2].From = Vector2.new(cx, cy - radius)
        FX.RadarGrid[2].To = Vector2.new(cx, cy + radius)
        for i = 1, 2 do
            FX.RadarGrid[i].Color = Parallax.Flags.RadarColor or Parallax.Accent
            FX.RadarGrid[i].Visible = true
        end
    else
        for i = 1, 2 do FX.RadarGrid[i].Visible = false end
    end
    local myHrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    local look = Camera.CFrame.LookVector
    local fwd = Vector3.new(look.X, 0, look.Z)
    if fwd.Magnitude < 0.001 then fwd = Vector3.new(0, 0, -1) end
    fwd = fwd.Unit
    local rgt = fwd:Cross(Vector3.new(0, 1, 0)).Unit
    local range = Parallax.Flags.RadarRange or 120
    local bi = 0
    if myHrp then
        for ent, _ in pairs(Parallax.ESP) do
            local char = getEntityChar(ent)
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if hrp and ent ~= LocalPlayer and isAlive(ent) then
                local rel = hrp.Position - myHrp.Position
                local dx, dy = rel:Dot(rgt), rel:Dot(fwd)
                local d = math.sqrt(dx * dx + dy * dy)
                if d <= range then
                    bi = bi + 1
                    if bi <= #FX.RadarBlips then
                        local b = FX.RadarBlips[bi]
                        b.Position = Vector2.new(cx + dx / range * radius, cy - dy / range * radius)
                        b.Radius = math.clamp((Parallax.Flags.RadarBlipSize or 3) + (isMarkedTarget(ent) and 1 or 0) - d / range * 1.5, 1, 8)
                        b.Color = isMarkedTarget(ent) and (Parallax.Flags.RadarTargetColor or Color3.fromRGB(255,220,80))
                            or (Parallax.Flags.RadarBlipColor or Parallax.Accent)
                        b.Visible = true
                    end
                end
            end
        end
    end
    for i = bi + 1, #FX.RadarBlips do FX.RadarBlips[i].Visible = false end
    if Parallax.Flags.RadarCardinals ~= false then
        for i = 1, 4 do
            local l = FX.RadarLabels[i]
            l.Text = FX.RadarDirs[i][1]
            l.Position = Vector2.new(cx + FX.RadarDirs[i][2]:Dot(rgt) * (radius + 12), cy - FX.RadarDirs[i][2]:Dot(fwd) * (radius + 12))
            l.Color = Parallax.Flags.RadarLabelColor or Color3.new(1,1,1)
            l.Size = Parallax.Flags.RadarLabelSize or 11
            l.Visible = true
        end
    else
        for i = 1, 4 do FX.RadarLabels[i].Visible = false end
    end
end

local lastEsp = 0
connect(RunService.RenderStepped, function(dt)
    Camera = Workspace.CurrentCamera or Camera
    local now = os.clock()
    Parallax.FX.checkHitFeedback(now)
    if not Parallax.Flags.HitboxExpander then
        restoreExpandedHitboxes()
    else
        for head, rec in pairs(expandedHeads) do
            if not head or not head.Parent then
                pcall(function()
                    if head and typeof(rec.size) == "Vector3" then
                        head.Size = rec.size
                        head.Transparency = rec.transparency
                    end
                    if rec.replica and rec.replica.Parent then rec.replica:Destroy() end
                end)
                expandedHeads[head] = nil
            end
        end
        for hrp, size in pairs(expandedHRPs) do
            if not hrp or not hrp.Parent then
                if hrp and typeof(size) == "Vector3" then
                    pcall(function() hrp.Size = size end)
                end
                expandedHRPs[hrp] = nil
            end
        end
    end
    local uiVis = Library and Library.WindowVisible
    local crossActive = Parallax.Flags.CrosshairEnabled == true or Parallax.Flags.ShowFOV == true or Parallax.Flags.ShowSilentFOV == true
    if Library then Library.CursorHidden = crossActive end
    if uiVis then
        pcall(function() UserInputService.MouseIconEnabled = false end)
    end
    Watermark.Visible = Parallax.Flags.Watermark == true
    if Watermark.Visible then
        local fps = math.floor(1 / math.max(dt, 1/1000))
        local tgt = Parallax.Target and getEntityName(Parallax.Target) or "None"
        Watermark.Position = Vector2.new(Parallax.Flags.WatermarkX or 12, Parallax.Flags.WatermarkY or 6)
        local prefix = Parallax.Flags.WatermarkText
        if prefix == nil or prefix == "" then prefix = "Parallax" end
        Watermark.Text = prefix .. "  |  FPS: " .. fps .. "  |  Target: " .. tgt
    end
    local showInfo = Parallax.Flags.TargetInfo == true and Parallax.Target and isAlive(Parallax.Target)
    TargetInfoBg.Visible = showInfo == true
    TargetInfoBorder.Visible = showInfo == true
    TargetInfoName.Visible = showInfo == true
    TargetInfoHealth.Visible = showInfo == true
    TargetInfoDist.Visible = showInfo == true
    if showInfo then
        local char = getEntityChar(Parallax.Target)
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local hp = hum and math.floor(hum.Health) or 0
        local mx = hum and math.floor(hum.MaxHealth) or 100
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local dst = hrp and math.floor(getDistanceFromCharacter(hrp)) or 0
        local vp = Camera.ViewportSize
        local px, py = vp.X/2 + (Parallax.Flags.TargetInfoOffsetX or -110), vp.Y + (Parallax.Flags.TargetInfoOffsetY or -96)
        TargetInfoBg.Position = Vector2.new(px, py)
        TargetInfoBg.Size = Vector2.new(220, 72)
        TargetInfoBorder.Position = Vector2.new(px, py)
        TargetInfoBorder.Size = Vector2.new(220, 72)
        TargetInfoName.Position = Vector2.new(px + 10, py + 8)
        TargetInfoName.Text = "Target: " .. getEntityName(Parallax.Target)
        TargetInfoHealth.Position = Vector2.new(px + 10, py + 28)
        TargetInfoHealth.Text = "Health: " .. hp .. " / " .. mx
        TargetInfoDist.Position = Vector2.new(px + 10, py + 46)
        TargetInfoDist.Text = "Distance: " .. dst .. "m"
    end
    local rainbowCol = Color3.fromHSV((os.clock() * (Parallax.Flags.FOVRainbowSpeed or 0.2)) % 1, 0.8, 1)
    local fovPos = getMousePos()
    if Parallax.Flags.FOVCenterMode == "Camera" then
        local vp = Camera.ViewportSize
        fovPos = Vector2.new(vp.X / 2, vp.Y / 2)
    end
    local fovSides = math.clamp(math.floor(Parallax.Flags.FOVSides or 64), 8, 128)
    FOVCircle.Visible = Parallax.Flags.ShowFOV == true
    FOVCircle.Radius = Parallax.Flags.FOV or 160
    FOVCircle.Color = universalColor(Parallax.Flags.RainbowFOV and rainbowCol or (Parallax.Flags.FOVColor or Parallax.Accent), os.clock(), 0.5)
    FOVCircle.Filled = Parallax.Flags.FOVFilled == true
    FOVCircle.Transparency = Parallax.Flags.FOVFilled and 0.12 or 1
    FOVCircle.Thickness = Parallax.Flags.FOVThickness or 1
    FOVCircle.NumSides = fovSides
    FOVCircle.Position = fovPos
    FOVCircleOutline.Visible = FOVCircle.Visible
    FOVCircleOutline.Radius = FOVCircle.Radius
    FOVCircleOutline.Thickness = (Parallax.Flags.FOVThickness or 1) + 2
    FOVCircleOutline.NumSides = fovSides
    FOVCircleOutline.Position = FOVCircle.Position
    SilentFOVCircle.Visible = Parallax.Flags.ShowSilentFOV == true
    SilentFOVCircle.Radius = Parallax.Flags.SilentFOV or 120
    SilentFOVCircle.Color = universalColor(Parallax.Flags.RainbowFOV and rainbowCol or (Parallax.Flags.SilentFOVColor or Color3.fromRGB(255,120,255)), os.clock(), 0.5)
    SilentFOVCircle.Thickness = Parallax.Flags.FOVThickness or 1
    SilentFOVCircle.NumSides = fovSides
    SilentFOVCircle.Position = fovPos
    TargetReticle.Visible = false
    if Parallax.Flags.TargetReticle == true and Parallax.Target and isAlive(Parallax.Target) then
        local char = getEntityChar(Parallax.Target)
        local head = char and char:FindFirstChild("Head")
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local p = head or hrp
        if p then
            local sp, on = worldToScreen(p.Position)
            if on then
                TargetReticle.Position = sp
                TargetReticle.Radius = Parallax.Flags.TargetReticleSize or 16
                TargetReticle.Color = Parallax.Flags.ESPTargetColor or Parallax.Accent
                TargetReticle.Visible = true
            end
        end
    end

    if now - lastEsp > 0.02 then
        lastEsp = now
        updateESP()
        updateChams()
    end
    updateCrosshair()
    updateTriggerbot()
    Parallax.FX.updateHitFeedback(now)
    Parallax.FX.updateKillfeed(now)
    Parallax.FX.updateRadar(now)
    if Parallax.Flags.SpectateTarget and Parallax.Target and isAlive(Parallax.Target) then
        local char = getEntityChar(Parallax.Target)
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then Camera.CameraSubject = hum end
    else
        local myHum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if myHum and Camera.CameraSubject ~= myHum then
            Camera.CameraSubject = myHum
        end
    end
    if not Parallax.IsTouch then applyAim(dt) end
    local fromLine = getMousePos()
    if Parallax.Flags.AimTargetLine and Parallax.TargetPart and isAlive(Parallax.Target) then
        local sp, on = worldToScreen(predictPosition(Parallax.TargetPart) or Parallax.TargetPart.Position)
        if on then
            AimTargetLine.From = fromLine
            AimTargetLine.To = sp
            AimTargetLine.Color = Parallax.Flags.AimTargetLineColor or Parallax.Accent
            AimTargetLine.Thickness = Parallax.Flags.TargetLineThickness or 1
            AimTargetLine.Visible = true
        else
            AimTargetLine.Visible = false
        end
    else
        AimTargetLine.Visible = false
    end
    if Parallax.Flags.SilentTargetLine and isSilentActive() and Parallax.SilentTargetPart and isAlive(Parallax.SilentTarget) then
        local sp, on = worldToScreen(predictPosition(Parallax.SilentTargetPart, true) or Parallax.SilentTargetPart.Position)
        if on then
            SilentTargetLine.From = fromLine
            SilentTargetLine.To = sp
            SilentTargetLine.Color = Parallax.Flags.SilentTargetLineColor or Color3.fromRGB(255, 120, 255)
            SilentTargetLine.Thickness = Parallax.Flags.TargetLineThickness or 1
            SilentTargetLine.Visible = true
        else
            SilentTargetLine.Visible = false
        end
    else
        SilentTargetLine.Visible = false
    end
    if Parallax.Flags.ForceAttach and Parallax.TargetPart then
        attachPhysicsRef(Parallax.TargetPart)
    end
end)

function Parallax.Unload()
    if Parallax.IsTouch then pcall(function() RunService:UnbindFromRenderStep("ParallaxAim") end) end
    if Parallax.MobileGui then Parallax.MobileGui:Destroy() end
    if not Parallax.Loaded then return end
    Parallax.Loaded = false
    if typeof(getgenv) == "function" then
        local g = getgenv()
        if g then g._parallaxLoaded = false end
    end
    restoreSilentHooks()
    restoreExpandedHitboxes()
    Parallax.Flags.SilentEnabled = false
    detachPhysicsRef()
    pcall(function()
        local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if hum then Camera.CameraSubject = hum end
    end)
    clearESP()
    for plr, _ in pairs(highlights) do
        clearHighlight(plr)
    end
    disconnectAll()
    for _, d in ipairs(Parallax.Drawings) do
        pcall(function() d:Remove() end)
    end
    pcall(function() if Library and Library.SelfDestruct then Library.SelfDestruct() end end)
    pcall(function() if Gui and Gui.Destroy then Gui:Destroy() end end)
end

if typeof(getgenv) == "function" then
    local g = getgenv()
    if g then g._parallaxUnload = Parallax.Unload end
end

Parallax.UI.Visible = true
Parallax.UI.Minimized = false
Parallax.Loaded = true

setupSilentAim()
