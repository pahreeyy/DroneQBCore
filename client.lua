local QBCore = exports['qb-core']:GetCoreObject()

local drone = nil
local cam = nil
local isFlying = false
local isRTH = false 
local dronePlaced = false 

-- Stats System
local droneHealth = 100.0
local battery = 100.0

local camRot = vector3(0.0, 0.0, 0.0)
local gimbalRot = vector3(0.0, 0.0, 0.0)

local camFov = 50.0
local gimbalSmoothness = 0.08
local camMode = 0 

-- SIGNAL CONFIG
local maxRange = 150.0 
local signalLevel = 5
local lastBeepTime = 0

-- =========================
-- UTILS
-- =========================
function RotationToDirection(rot)
    local z = math.rad(rot.z)
    local x = math.rad(rot.x)
    local num = math.abs(math.cos(x))
    return vector3(-math.sin(z) * num, math.cos(z) * num, math.sin(x))
end

function Lerp(a, b, t)
    return a + (b - a) * t
end

-- =========================
-- ADVANCED UI DRAWING
-- =========================
function DrawText2D(text, x, y, r, g, b, a, scale, center)
    SetTextFont(0) 
    SetTextScale(scale or 0.35, scale or 0.35)
    SetTextColour(r or 255, g or 255, b or 255, a or 200)
    if center then SetTextCentre(true) end
    SetTextOutline()
    BeginTextCommandDisplayText("STRING")
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(x, y)
end

function DrawSignalBars(x, y, scale, level)
    local barWidth = 0.007 * scale
    local spacing = 0.002 * scale
    for i = 1, 5 do
        local height = (0.01 * i) * scale
        local posX = x + (i * (barWidth + spacing))
        local r, g, b, a = 80, 80, 80, 120 
        if i <= level then
            if level >= 4 then r, g, b, a = 0, 255, 0, 220 
            elseif level >= 2 then r, g, b, a = 255, 200, 0, 220 
            else r, g, b, a = 255, 0, 0, 220 end
        end
        DrawRect(posX, y - (height / 2), barWidth, height, r, g, b, a)
    end
end

function DrawDroneHUD(dist, alt, speed, heading, level, batt, hp)
    for i = 0, 50 do DrawRect(0.5, i/50, 1.0, 0.001, 0, 0, 0, 30) end

    -- Corners
    local thickness, len = 0.0015, 0.04
    DrawRect(0.03, 0.03, len, thickness, 255, 255, 255, 200)
    DrawRect(0.03, 0.03, thickness, len, 255, 255, 255, 200)
    DrawRect(0.97, 0.03, len, thickness, 255, 255, 255, 200)
    DrawRect(0.97, 0.03, thickness, len, 255, 255, 255, 200)
    DrawRect(0.03, 0.97, len, thickness, 255, 255, 255, 200)
    DrawRect(0.03, 0.97, thickness, len, 255, 255, 255, 200)
    DrawRect(0.97, 0.97, len, thickness, 255, 255, 255, 200)
    DrawRect(0.97, 0.97, thickness, len, 255, 255, 255, 200)

    local degrees = heading < 0 and heading + 360.0 or heading
    DrawText2D(math.floor(degrees) .. "°", 0.5, 0.05, 255, 255, 255, 220, 0.45, true)

    local hpColor = hp < 30 and {255, 0, 0} or {255, 255, 255}
    local battColor = batt < 20 and {255, 0, 0} or {255, 255, 255}
    DrawText2D(string.format("ALT: %.1f m", alt), 0.06, 0.77, 255, 255, 255, 200, 0.4)
    DrawText2D(string.format("SPD: %.1f km/h", speed * 3.6), 0.06, 0.80, 255, 255, 255, 200, 0.4)
    DrawText2D(string.format("DST: %.1f m", dist), 0.06, 0.83, 255, 255, 255, 200, 0.4)
    DrawText2D(string.format("BATT: %.0f%%", batt), 0.06, 0.86, battColor[1], battColor[2], battColor[3], 200, 0.4)
    DrawText2D(string.format("HP: %.0f%%", hp), 0.06, 0.89, hpColor[1], hpColor[2], hpColor[3], 200, 0.4)
    
    DrawText2D("REC ●", 0.06, 0.06, 255, 0, 0, 200, 0.4)

    local statusText = (hp < 40 or batt < 15) and "SYSTEM CRITICAL" or "SYSTEM OK"
    local statusR, statusG = (hp < 40 or batt < 15) and 255 or 0, (hp < 40 or batt < 15) and 0 or 255
    DrawText2D(statusText, 0.06, 0.74, statusR, statusG, 0, 200, 0.3)

    if isRTH or level == 0 then
        if math.floor(GetGameTimer() / 500) % 2 == 0 then
            DrawText2D("AUTOPILOT: RTH ACTIVE", 0.5, 0.15, 255, 0, 0, 255, 0.6, true)
        end
    end

    local sText, sR, sG, sB, showText = "GOOD SIGNAL", 0, 255, 0, true
    if level >= 4 then sText = "GOOD SIGNAL"
    elseif level >= 1 then sText = "WEAK SIGNAL"; sR, sG, sB = 255, 200, 0
    else 
        sText = "LOST SIGNAL"; sR, sG, sB = 255, 0, 0
        if math.floor(GetGameTimer() / 400) % 2 == 0 then showText = false end
    end

    DrawSignalBars(0.90, 0.10, 0.9, level)
    if showText then DrawText2D(sText, 0.922, 0.115, sR, sG, sB, 220, 0.28, true) end
    DrawText2D("DRONE SYSTEM - MOTION LINE MEDIA", 0.5, 0.94, 255, 255, 255, 120, 0.25, true)
end

-- =========================
-- INTERACTION LOGIC
-- =========================

-- ANIMASI SAAT MENARUH DRONE (USE ITEM)
RegisterNetEvent("drone:placeDrone", function()
    if dronePlaced then return end
    local ped = PlayerPedId()
    
    -- Animasi Membungkuk Menaruh Barang
    RequestAnimDict("pickup_object")
    while not HasAnimDictLoaded("pickup_object") do Wait(0) end
    TaskPlayAnim(ped, "pickup_object", "pickup_low", 8.0, -8.0, -1, 1, 0, false, false, false)
    
    QBCore.Functions.Progressbar("placing_drone", "Menaruh Drone...", 1500, false, true, {
        disableMovement = true, disableCombat = true,
    }, {}, {}, {}, function() -- Selesai
        ClearPedTasks(ped)
        local coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.2, 0.0)
        local model = GetHashKey("ch_prop_arcade_drone_01e")
        
        RequestModel(model)
        while not HasModelLoaded(model) do Wait(0) end

        drone = CreateObject(model, coords.x, coords.y, coords.z, true, true, true)
        SetEntityHeading(drone, GetEntityHeading(ped))
        PlaceObjectOnGroundProperly(drone)
        dronePlaced = true
        
        exports['qb-target']:AddTargetEntity(drone, {
            options = {
                { type = "client", event = "drone:activate", icon = "fas fa-paper-plane", label = "Terbangkan Drone" },
                { type = "client", event = "drone:pickup", icon = "fas fa-hand-holding", label = "Ambil Drone" },
            },
            distance = 2.5
        })
    end, function() -- Batal
        ClearPedTasks(ped)
        TriggerServerEvent("drone:server:pickup") -- Kembalikan item jika batal
    end)
end)

-- ANIMASI SAAT MENGAMBIL DRONE
RegisterNetEvent("drone:pickup", function()
    if isFlying or not dronePlaced then return end
    local ped = PlayerPedId()

    RequestAnimDict("pickup_object")
    while not HasAnimDictLoaded("pickup_object") do Wait(0) end
    TaskPlayAnim(ped, "pickup_object", "pickup_low", 8.0, -8.0, -1, 1, 0, false, false, false)

    QBCore.Functions.Progressbar("pickup_drone", "Mengambil Drone...", 2000, false, true, {
        disableMovement = true, disableCombat = true,
    }, {}, {}, {}, function()
        ClearPedTasks(ped)
        DeleteEntity(drone)
        drone = nil
        dronePlaced = false
        TriggerServerEvent("drone:server:pickup")
    end, function()
        ClearPedTasks(ped)
    end)
end)

-- =========================
-- CORE FLIGHT LOGIC
-- =========================
RegisterNetEvent("drone:activate", function()
    if isFlying or not dronePlaced then return end
    local ped = PlayerPedId()
    
    RequestAnimDict("amb@world_human_stand_mobile@male@text@base")
    while not HasAnimDictLoaded("amb@world_human_stand_mobile@male@text@base") do Wait(0) end
    TaskPlayAnim(ped, "amb@world_human_stand_mobile@male@text@base", "base", 3.0, -3.0, -1, 49, 0, false, false, false)

    battery, droneHealth, isRTH = 100.0, 100.0, false
    FreezeEntityPosition(ped, true)

    cam = CreateCam("DEFAULT_SCRIPTED_CAMERA", true)
    AttachCamToEntity(cam, drone, 0.0, 0.0, 0.0, true)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 500, true, true)

    camRot = vector3(0.0, 0.0, GetEntityHeading(ped))
    isFlying = true
    controlDrone()
end)

function controlDrone()
    CreateThread(function()
        while isFlying do
            Wait(0)
            local ped = PlayerPedId()
            local pedCoords, droneCoords = GetEntityCoords(ped), GetEntityCoords(drone)
            local distance = #(pedCoords - droneCoords)
            local currentAlt = droneCoords.z - pedCoords.z
            local currentSpeed = GetEntitySpeed(drone)
            local currentHeading = GetCamRot(cam, 2).z

            -- Fix Controls
            DisableControlAction(0, 24, true) 
            DisableControlAction(0, 25, true) 
            DisableControlAction(0, 30, true) 
            DisableControlAction(0, 31, true) 
            DisableControlAction(0, 37, true)
            DisableControlAction(0, 44, true)

            -- 1. BATTERY & HEALTH
            battery = battery - 0.005 
            if HasEntityCollidedWithAnything(drone) and currentSpeed > 5.0 then
                droneHealth = droneHealth - (currentSpeed * 1.2)
                PlaySoundFrontend(-1, "Hit", "RESPAWN_ONLINE_SOUNDSET", 1)
            end

            -- Ledakan & Hapus Prop
            if droneHealth <= 0 or battery <= 0 then
                if droneHealth <= 0 then 
                    AddExplosion(droneCoords.x, droneCoords.y, droneCoords.z, 1, 0.2, true, false, 1.0) 
                end
                DeleteEntity(drone)
                drone = nil
                dronePlaced = false
                exitFlight()
                break
            end

            -- 2. SIGNAL & NOISE
            if distance < (maxRange * 0.5) then signalLevel = 5
            elseif distance < (maxRange * 0.85) then signalLevel = 1
            else signalLevel = 0 end

            local noiseStr = (signalLevel <= 2) and 0.6 or 0.15
            if signalLevel == 0 or isRTH then noiseStr = 1.0 end
            SetTimecycleModifier("scanline_cam_bw")
            SetTimecycleModifierStrength(noiseStr)

            -- 3. BEEP LOGIC
            local currentTime = GetGameTimer()
            if (signalLevel <= 2 or battery < 15 or isRTH) and (currentTime - lastBeepTime > (signalLevel == 0 and 400 or 1000)) then 
                PlaySoundFrontend(-1, "Beep_Red", "DLC_HEIST_HACKING_SNAKE_SOUNDS", 1)
                lastBeepTime = currentTime
            end

            -- 4. RTH LOGIC
            if (IsControlJustPressed(0, 177) and not isRTH) or (signalLevel == 0 and not isRTH) then
                isRTH = true
                QBCore.Functions.Notify("Mode Autopilot: RTH AKTIF", "primary")
            end

            if isRTH then
                local rthDir = (pedCoords - droneCoords)
                local rthVel = (rthDir / #(rthDir)) * 6.5
                SetEntityVelocity(drone, rthVel.x, rthVel.y, rthVel.z + 0.2)
                if distance < 2.5 then exitFlight(); break end
            else
                -- MANUAL MOVEMENT
                local direction = RotationToDirection(camRot)
                local right = vector3(direction.y, -direction.x, 0.0)
                local move = vector3(0.0, 0.0, 0.0)
                if IsControlPressed(0, 32) then move = move + direction end
                if IsControlPressed(0, 33) then move = move - direction end
                if IsControlPressed(0, 34) then move = move - right end
                if IsControlPressed(0, 35) then move = move + right end
                
                if IsDisabledControlPressed(0, 44) then move = move + vector3(0.0, 0.0, 1.5) end 
                if IsControlPressed(0, 38) then move = move + vector3(0.0, 0.0, -1.5) end 

                SetEntityVelocity(drone, move.x * 7.0, move.y * 7.0, move.z * 7.0)

                -- CAMERA & GIMBAL
                local lookX, lookY = GetDisabledControlNormal(0, 1), GetDisabledControlNormal(0, 2)
                camRot = vector3(math.max(-80.0, math.min(10.0, camRot.x - lookY * 5.0)), 0.0, camRot.z - lookX * 5.0)
                gimbalRot = vector3(Lerp(gimbalRot.x, camRot.x, gimbalSmoothness), 0.0, Lerp(gimbalRot.z, camRot.z, gimbalSmoothness))
                SetCamRot(cam, gimbalRot.x, gimbalRot.y, gimbalRot.z, 2)
                SetEntityHeading(drone, gimbalRot.z)

                if IsControlJustPressed(0, 47) then
                    camMode = (camMode + 1) % 3
                    SetNightvision(camMode == 1); SetSeethrough(camMode == 2)
                end
                if IsControlPressed(0, 15) then camFov = math.max(10.0, camFov - 2.0)
                elseif IsControlPressed(0, 14) then camFov = math.min(80.0, camFov + 2.0) end
                SetCamFov(cam, camFov)
            end

            ApplyForceToEntity(drone, 1, math.sin(GetGameTimer() * 0.001) * 0.02, 0.0, 0.01, 0.0, 0.0, 0.0, 0, true, false, true, false, true)
            DrawDroneHUD(distance, currentAlt, currentSpeed, currentHeading, signalLevel, battery, droneHealth)
        end
    end)
end

function exitFlight()
    isFlying, isRTH = false, false
    SetNightvision(false); SetSeethrough(false); ClearTimecycleModifier()
    RenderScriptCams(false, true, 500, true, true)
    DestroyCam(cam, false)
    
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    ClearPedTasks(ped)
    EnableAllControlActions(0) 
    if drone then SetEntityVelocity(drone, 0.0, 0.0, 0.0) end
end