-- Gathers nearby ambient pedestrians around the busker. Purely local / cosmetic.
Crowd = {}

local watchers = {}
local center

local scenarios = { 'WORLD_HUMAN_CHEERING', 'WORLD_HUMAN_STAND_IMPATIENT', 'WORLD_HUMAN_HANG_OUT_STREET' }

local function isFree(ped)
    if ped == cache.ped or IsPedAPlayer(ped) or IsPedDeadOrDying(ped, true) then return false end
    if IsPedInAnyVehicle(ped, true) or not IsPedHuman(ped) or IsEntityAMissionEntity(ped) then return false end
    for i = 1, #watchers do
        if watchers[i] == ped then return false end
    end
    return true
end

local function nearestFreePed()
    local best, bestDist
    local peds = GetGamePool('CPed')
    for i = 1, #peds do
        local ped = peds[i]
        if isFree(ped) then
            local d = #(GetEntityCoords(ped) - center)
            if d <= Config.Crowd.radius and (not bestDist or d < bestDist) then
                best, bestDist = ped, d
            end
        end
    end
    return best
end

local function ringPoint(i)
    local heading = GetEntityHeading(cache.ped)
    -- spread watchers over a 160 degree arc in front of the busker
    local angle = math.rad(heading + 90.0 + (i - 1) * (160.0 / math.max(1, Config.Crowd.max - 1)) - 80.0)
    return vec3(center.x + math.cos(angle) * Config.Crowd.ring, center.y + math.sin(angle) * Config.Crowd.ring, center.z)
end

local function recruit()
    local ped = nearestFreePed()
    if not ped then return end
    if not NetworkHasControlOfEntity(ped) then
        NetworkRequestControlOfEntity(ped)
        return
    end
    watchers[#watchers + 1] = ped
    local p = ringPoint(#watchers)
    SetBlockingOfNonTemporaryEvents(ped, true)
    ClearPedTasks(ped)
    TaskGoStraightToCoord(ped, p.x, p.y, p.z, 1.0, 8000, 0.0, 0.5)
    local idx = #watchers
    SetTimeout(4500, function()
        if watchers[idx] ~= ped or not DoesEntityExist(ped) then return end
        TaskTurnPedToFaceEntity(ped, cache.ped, 1500)
        Wait(1500)
        if watchers[idx] ~= ped or not DoesEntityExist(ped) then return end
        TaskStartScenarioInPlace(ped, scenarios[math.random(#scenarios)], 0, true)
    end)
end

function Crowd.start(coords)
    center = coords
    watchers = {}
end

---@param target number desired number of watchers
function Crowd.update(target)
    if not Config.Crowd.enabled or not center then return end
    target = math.min(target, Config.Crowd.max)
    if #watchers < target then recruit() end
end

function Crowd.count()
    local n = 0
    for i = 1, #watchers do
        if DoesEntityExist(watchers[i]) and not IsPedDeadOrDying(watchers[i], true) then n += 1 end
    end
    return n
end

function Crowd.release()
    for i = 1, #watchers do
        local ped = watchers[i]
        if DoesEntityExist(ped) then
            ClearPedTasks(ped)
            SetBlockingOfNonTemporaryEvents(ped, false)
            TaskWanderStandard(ped, 10.0, 10)
        end
    end
    watchers = {}
    center = nil
end
