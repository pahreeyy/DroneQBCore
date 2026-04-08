local QBCore = exports['qb-core']:GetCoreObject()

-- Event saat item digunakan
QBCore.Functions.CreateUseableItem("dronemotionline", function(source, item)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    
    -- Hapus item dari inventory saat ditaruh
    if Player.Functions.RemoveItem("dronemotionline", 1) then
        TriggerClientEvent("drone:placeDrone", src)
    else
        TriggerClientEvent('QBCore:Notify', src, "Kamu tidak memiliki drone", "error")
    end
end)

-- Event untuk memberikan kembali item saat drone diambil
RegisterNetEvent("drone:server:pickup", function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    Player.Functions.AddItem("dronemotionline", 1)
end)