-- Framework bridge: Qbox (qbx_core), QBCore (qb-core), ESX (es_extended). Detected at start.
Bridge = {}

local framework
local QBCore, ESX

local function started(name)
    return GetResourceState(name) == 'started'
end

if started('qbx_core') then
    framework = 'qbx'
elseif started('qb-core') then
    framework = 'qb'
    QBCore = exports['qb-core']:GetCoreObject()
elseif started('es_extended') then
    framework = 'esx'
    ESX = exports.es_extended:getSharedObject()
else
    framework = 'none'
    print('^3[cdr_busking] No supported framework found (qbx_core / qb-core / es_extended). Payouts are disabled.^0')
end

Bridge.framework = framework

---@param src number
---@param account 'cash'|'bank'
---@param amount number
---@return boolean
function Bridge.AddMoney(src, account, amount)
    if amount <= 0 then return true end
    if framework == 'qbx' then
        return exports.qbx_core:AddMoney(src, account, amount, 'busking') and true or false
    elseif framework == 'qb' then
        local player = QBCore.Functions.GetPlayer(src)
        return player and player.Functions.AddMoney(account, amount, 'busking') and true or false
    elseif framework == 'esx' then
        local xPlayer = ESX.GetPlayerFromId(src)
        if not xPlayer then return false end
        -- newer ESX answers false when it refuses the money, older versions answer nothing
        return xPlayer.addAccountMoney(account == 'cash' and 'money' or 'bank', amount, 'busking') ~= false
    end
    return false
end

---@return boolean
function Bridge.RemoveMoney(src, account, amount)
    if amount <= 0 then return false end
    if framework == 'qbx' then
        return exports.qbx_core:RemoveMoney(src, account, amount, 'busking-tip') and true or false
    elseif framework == 'qb' then
        local player = QBCore.Functions.GetPlayer(src)
        return player and player.Functions.RemoveMoney(account, amount, 'busking-tip') and true or false
    elseif framework == 'esx' then
        local xPlayer = ESX.GetPlayerFromId(src)
        if not xPlayer then return false end
        local name = account == 'cash' and 'money' or 'bank'
        local acc = xPlayer.getAccount(name)
        if not acc or acc.money < amount then return false end
        return xPlayer.removeAccountMoney(name, amount, 'busking-tip') ~= false
    end
    return false
end

---@param itemName string
---@param cb fun(src: number)
function Bridge.RegisterUsableItem(itemName, cb)
    if framework == 'qbx' then
        exports.qbx_core:CreateUseableItem(itemName, function(source) cb(source) end)
    elseif framework == 'qb' then
        QBCore.Functions.CreateUseableItem(itemName, function(source) cb(source) end)
    elseif framework == 'esx' then
        ESX.RegisterUsableItem(itemName, function(source) cb(source) end)
    end
end
