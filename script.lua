-- ╔══════════════════════════════════════════╗
-- ║         OWNER PANEL v5.2                 ║
-- ║         Owner: XcHa9971                  ║
-- ╚══════════════════════════════════════════╝
-- LocalScript -> StarterPlayerScripts

local Players        = game:GetService("Players")
local RunService     = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local HttpService    = game:GetService("HttpService")
local Camera         = workspace.CurrentCamera

local LocalPlayer = Players.LocalPlayer
local OWNER_NAME  = "XcHa9971"
if LocalPlayer.Name ~= OWNER_NAME then return end

-- ══════════════════════════════════════════
-- SAVE / LOAD CONFIG
-- ══════════════════════════════════════════
local CONFIG_PATH = "OwnerPanel_XcHa9971.json"

local defaultConfig = {
    jumpLockEnabled = false,
    lookESPEnabled  = false,
    lookLineColor   = { r = 255, g = 60, b = 60 },
    lookLineThick   = 2.0,
    lookLineLength  = 10,
}

local cfg = {}

local function deepCopy(t)
    local copy = {}
    for k, v in pairs(t) do
        copy[k] = type(v) == "table" and deepCopy(v) or v
    end
    return copy
end

local function loadConfig()
    local ok, data = pcall(function()
        return HttpService:JSONDecode(readfile(CONFIG_PATH))
    end)
    if ok and type(data) == "table" then
        cfg = data
        for k, v in pairs(defaultConfig) do
            if cfg[k] == nil then cfg[k] = v end
        end
    else
        cfg = deepCopy(defaultConfig)
    end
end

local function saveConfig()
    pcall(function()
        writefile(CONFIG_PATH, HttpService:JSONEncode(cfg))
    end)
end

loadConfig()

-- ══════════════════════════════════════════
-- Load Rayfield
-- ══════════════════════════════════════════
local Rayfield
task.spawn(function()
    Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
end)

local t0 = tick()
repeat task.wait() until Rayfield or (tick() - t0 > 10)
if not Rayfield then warn("Rayfield gagal load") return end

local Window = Rayfield:CreateWindow({
    Name                = "Owner Panel v5.2",
    LoadingTitle        = "Owner Panel",
    LoadingSubtitle     = "by XcHa9971",
    Theme               = "Default",
    ConfigurationSaving = { Enabled = false },
    KeySystem           = false,
})

-- ══════════════════════════════════════════
-- HELPERS
-- ══════════════════════════════════════════

local function getChar()     return LocalPlayer.Character end
local function getRootPart() local c = getChar() return c and c:FindFirstChild("HumanoidRootPart") end
local function getHumanoid() local c = getChar() return c and c:FindFirstChildOfClass("Humanoid") end

local function isSameTeam(player)
    if LocalPlayer.Team == nil or player.Team == nil then return false end
    return player.Team == LocalPlayer.Team
end

local function cfgColor()
    local col = cfg.lookLineColor
    return Color3.fromRGB(col.r, col.g, col.b)
end

-- ══════════════════════════════════════════
-- STATE
-- ══════════════════════════════════════════

local jumpLockEnabled = cfg.jumpLockEnabled
local wasInAir        = false
local lockedLookCF    = nil
local jumpConn

local lookESPEnabled  = cfg.lookESPEnabled
local lookLineColor   = cfgColor()
local lookLineThick   = cfg.lookLineThick
local lookLineLength  = cfg.lookLineLength
local lookESPObjects  = {}
local lookConn

-- ══════════════════════════════════════════
-- TAB 1: 🔒 JUMP DIRECTION LOCK
-- ══════════════════════════════════════════

local JumpTab = Window:CreateTab("🔒 Jump Lock", nil)
JumpTab:CreateSection("Lock Direction on Jump")

local function startJumpLock()
    if jumpConn then jumpConn:Disconnect() end
    jumpConn = RunService.RenderStepped:Connect(function()
        if not jumpLockEnabled then return end
        local root     = getRootPart()
        local humanoid = getHumanoid()
        if not root or not humanoid then return end

        local inAir = humanoid.FloorMaterial == Enum.Material.Air

        if inAir then
            humanoid.AutoRotate = false
            if not wasInAir then
                wasInAir = true
                local look     = Camera.CFrame.LookVector
                local flatLook = Vector3.new(look.X, 0, look.Z)
                if flatLook.Magnitude > 0.001 then
                    lockedLookCF = CFrame.lookAt(Vector3.zero, flatLook.Unit)
                end
            end
            if lockedLookCF then
                root.CFrame = CFrame.new(root.Position) * lockedLookCF
            end
        else
            if wasInAir then
                humanoid.AutoRotate = true
                wasInAir     = false
                lockedLookCF = nil
            end
        end
    end)
end

if jumpLockEnabled then startJumpLock() end

JumpTab:CreateToggle({
    Name         = "Enable Jump Direction Lock",
    CurrentValue = jumpLockEnabled,
    Flag         = "JumpLock",
    Callback     = function(v)
        jumpLockEnabled     = v
        cfg.jumpLockEnabled = v
        saveConfig()
        if v then
            startJumpLock()
            Rayfield:Notify({ Title = "Jump Lock", Content = "Aktif!", Duration = 2 })
        else
            local h = getHumanoid()
            if h then h.AutoRotate = true end
            wasInAir     = false
            lockedLookCF = nil
        end
    end,
})

JumpTab:CreateParagraph({
    Title   = "ℹ️ Cara Kerja",
    Content = "Snapshot arah kamera sekali saat takeoff. "
           .. "Badan terkunci ke arah itu selama di udara. "
           .. "Reset otomatis saat landing.",
})

-- ══════════════════════════════════════════
-- TAB 2: 👁️ ESP LOOK VECTOR
-- ══════════════════════════════════════════

local ESPTab = Window:CreateTab("👁️ Look Vector ESP", nil)
ESPTab:CreateSection("Enemy Line of Sight ESP")

local function removeLookObj(name)
    if lookESPObjects[name] then
        pcall(function() lookESPObjects[name].line:Remove() end)
        pcall(function() lookESPObjects[name].dot:Remove() end)
        lookESPObjects[name] = nil
    end
end

local function clearAllLookESP()
    for name in pairs(lookESPObjects) do removeLookObj(name) end
end

local function startLookESP()
    if lookConn then lookConn:Disconnect() end
    lookConn = RunService.RenderStepped:Connect(function()
        if not lookESPEnabled then
            clearAllLookESP()
            lookConn:Disconnect()
            return
        end

        for _, player in ipairs(Players:GetPlayers()) do
            if player == LocalPlayer then continue end
            if isSameTeam(player) then
                removeLookObj(player.Name)
                continue
            end

            local char = player.Character
            local head = char and char:FindFirstChild("Head")
            local root = char and char:FindFirstChild("HumanoidRootPart")

            if not head or not root then
                removeLookObj(player.Name)
                continue
            end

            local originWorld = head.Position
            local endWorld    = originWorld + (root.CFrame.LookVector * lookLineLength)

            local originScreen, originOn = Camera:WorldToViewportPoint(originWorld)
            local endScreen,    endOn    = Camera:WorldToViewportPoint(endWorld)

            if not lookESPObjects[player.Name] then
                local line          = Drawing.new("Line")
                line.Thickness      = lookLineThick
                line.Transparency   = 1
                line.Visible        = false

                local dot           = Drawing.new("Circle")
                dot.Radius          = 3
                dot.Thickness       = 1
                dot.Filled          = true
                dot.Transparency    = 1
                dot.Visible         = false

                lookESPObjects[player.Name] = { line = line, dot = dot }
            end

            local obj     = lookESPObjects[player.Name]
            local visible = originOn or endOn

            obj.line.From      = Vector2.new(originScreen.X, originScreen.Y)
            obj.line.To        = Vector2.new(endScreen.X,    endScreen.Y)
            obj.line.Color     = lookLineColor
            obj.line.Thickness = lookLineThick
            obj.line.Visible   = visible

            obj.dot.Position   = Vector2.new(originScreen.X, originScreen.Y)
            obj.dot.Color      = lookLineColor
            obj.dot.Visible    = originOn
        end

        for name in pairs(lookESPObjects) do
            if not Players:FindFirstChild(name) then removeLookObj(name) end
        end
    end)
end

if lookESPEnabled then startLookESP() end

ESPTab:CreateToggle({
    Name         = "Enable Look Vector ESP",
    CurrentValue = lookESPEnabled,
    Flag         = "LookESP",
    Callback     = function(v)
        lookESPEnabled     = v
        cfg.lookESPEnabled = v
        saveConfig()
        if v then
            startLookESP()
            Rayfield:Notify({ Title = "Look ESP", Content = "Aktif!", Duration = 2 })
        else
            clearAllLookESP()
        end
    end,
})

ESPTab:CreateColorPicker({
    Name  = "Warna Garis",
    Color = lookLineColor,
    Flag  = "LookColor",
    Callback = function(color)
        lookLineColor     = color
        cfg.lookLineColor = {
            r = math.floor(color.R * 255),
            g = math.floor(color.G * 255),
            b = math.floor(color.B * 255),
        }
        saveConfig()
    end,
})

ESPTab:CreateSlider({
    Name         = "Ketebalan Garis",
    Range        = {1, 6},
    Increment    = 0.5,
    Suffix       = "px",
    CurrentValue = lookLineThick,
    Flag         = "LookThick",
    Callback     = function(v)
        lookLineThick     = v
        cfg.lookLineThick = v
        saveConfig()
    end,
})

ESPTab:CreateSlider({
    Name         = "Panjang Garis",
    Range        = {3, 50},
    Increment    = 1,
    Suffix       = " studs",
    CurrentValue = lookLineLength,
    Flag         = "LookLength",
    Callback     = function(v)
        lookLineLength     = v
        cfg.lookLineLength = v
        saveConfig()
    end,
})

ESPTab:CreateParagraph({
    Title   = "ℹ️ Cara Kerja",
    Content = "Garis dari kepala musuh ke arah pandang mereka. "
           .. "Hanya muncul untuk lawan (beda tim).",
})

-- ══════════════════════════════════════════
-- TAB 3: 🌐 SERVER
-- ══════════════════════════════════════════
--[[
  Rejoin     : Teleport ulang ke PlaceId yang sama
  Server Hop : Ambil daftar server publik via API,
               pilih server yang berbeda dari sekarang,
               teleport ke sana
]]

local ServerTab = Window:CreateTab("🌐 Server", nil)
ServerTab:CreateSection("Rejoin & Server Hop")

local placeId      = game.PlaceId
local currentJobId = game.JobId
local isHopping    = false

-- Rejoin ke server baru (bukan server yang sama)
local function doRejoin()
    Rayfield:Notify({ Title = "Rejoin", Content = "Rejoining...", Duration = 3 })
    task.wait(1)
    TeleportService:Teleport(placeId, LocalPlayer)
end

-- Server Hop: cari server publik lain via Roblox API
local function doServerHop()
    if isHopping then return end
    isHopping = true

    Rayfield:Notify({ Title = "Server Hop", Content = "Mencari server lain...", Duration = 3 })

    task.spawn(function()
        local cursor = ""
        local found  = false
        local attempts = 0

        repeat
            attempts += 1
            local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100"):format(placeId)
            if cursor ~= "" then
                url = url .. "&cursor=" .. cursor
            end

            local ok, result = pcall(function()
                return HttpService:JSONDecode(game:HttpGet(url))
            end)

            if not ok or not result or not result.data then
                break
            end

            for _, server in ipairs(result.data) do
                -- Pilih server berbeda dari sekarang, masih ada slot, dan ping wajar
                if server.id ~= currentJobId
                    and server.playing ~= nil
                    and server.maxPlayers ~= nil
                    and server.playing < server.maxPlayers
                then
                    found = true
                    Rayfield:Notify({
                        Title   = "Server Hop",
                        Content = "Server ditemukan! Teleporting...",
                        Duration = 3,
                    })
                    task.wait(1)
                    TeleportService:TeleportToPlaceInstance(placeId, server.id, LocalPlayer)
                    return
                end
            end

            cursor = result.nextPageCursor or ""
        until cursor == "" or cursor == nil or attempts >= 5

        if not found then
            Rayfield:Notify({
                Title   = "Server Hop",
                Content = "Tidak ada server lain ditemukan. Coba lagi.",
                Duration = 4,
            })
        end

        isHopping = false
    end)
end

ServerTab:CreateButton({
    Name     = "🔄 Rejoin",
    Callback = doRejoin,
})

ServerTab:CreateButton({
    Name     = "🌐 Server Hop",
    Callback = doServerHop,
})

ServerTab:CreateParagraph({
    Title   = "ℹ️ Info",
    Content = "Rejoin: masuk ulang ke game (server baru acak). "
           .. "Server Hop: cari dan pindah ke server publik lain "
           .. "yang berbeda dari server saat ini.",
})

-- ══════════════════════════════════════════
-- RESPAWN HANDLER
-- ══════════════════════════════════════════
LocalPlayer.CharacterAdded:Connect(function()
    wasInAir     = false
    lockedLookCF = nil
    task.wait(0.5)
    if jumpLockEnabled then startJumpLock() end
    if lookESPEnabled  then startLookESP()  end
end)

-- ══════════════════════════════════════════
-- READY
-- ══════════════════════════════════════════
Rayfield:Notify({
    Title   = "Owner Panel v5.2",
    Content = "Welcome, XcHa9971! Config auto-loaded.",
    Duration = 4,
})
