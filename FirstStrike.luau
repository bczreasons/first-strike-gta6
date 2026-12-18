-- First Strike | offline GTA VI 1.0.2.1 | VISE 0.8.0
local RANGE = 25
local REACH = 3.5
local WINDOW = 4
local COOLDOWN = 15
local ALLOW_DEFENSE = true -- false for arrest requests only

local call = vise.native.call
local player, health, incident, held
local cooldown = 0
local lastError

local function log(message)
    vise.log("[FirstStrike] " .. message)
end

local function exists(p)
    return type(p) == "string" and vise.native.handle_valid(p)
        and call("ENTITY::DOES_ENTITY_EXIST", "h->b", p)
end

local function onFoot(p)
    return exists(p) and call("ENTITY::IS_ENTITY_A_PED", "h->b", p)
        and not call("ENTITY::IS_ENTITY_DEAD", "h->b", p)
        and call("PED::IS_PED_ON_FOOT", "h->b", p)
        and not call("TASK::IS_PED_CUFFED", "h->b", p)
end

local function ambient(p)
    return onFoot(p) and call("PED::IS_PED_HUMAN", "h->b", p)
        and not call("PED::IS_PED_A_PLAYER", "h->b", p)
        and not call("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", p)
        and not call("PED::IS_PED_FLEEING", "h->b", p)
end

local function position(p)
    return call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
end

local function distance2(x,y,z, a,b,c)
    return (x-a)^2 + (y-b)^2 + (z-c)^2
end

local function fighting(p, target)
    local focus = call("PED::GET_MELEE_TARGET_FOR_PED", "h->h", p)
    if exists(focus) then return focus == target end
    return call("PED::IS_PED_IN_MELEE_COMBAT", "h->b", p)
        and call("PED::IS_PED_IN_COMBAT", "h,h->b", p, target)
end

local function threat(p)
    if not ambient(p) or call("PED::_IS_PED_A_COP", "h->b", p)
        or call("WEAPON::IS_PED_ARMED", "h,i32->b", p, 7) then return false end
    local x,y,z = position(player)
    return distance2(x,y,z, position(p)) <= REACH^2 and fighting(p, player)
end

local function available(cop)
    return ambient(cop) and call("PED::_IS_PED_A_COP", "h->b", cop)
        and not call("TASK::_IS_PED_ARRESTING_ANY_PED", "h->b", cop)
        and not call("PED::IS_PED_SHOOTING", "h->b", cop)
        and not call("PED::IS_PED_IN_MELEE_COMBAT", "h->b", cop)
        and not call("PED::IS_PED_IN_COMBAT", "h,h->b", cop, player)
end

local function inView(dx,dy,fx,fy)
    -- Approximate a 130 degree horizontal field of view.
    return dx*fx + dy*fy >= 0.423 * math.sqrt(dx*dx + dy*dy)
end

local function scan(set, suspect)
    local x,y,z = position(player)
    local ax,ay,az = position(suspect)
    call("LAW::_GET_LAW_PEDS_IN_SPHERE", "v3,f32,i32->", x,y,z,RANGE,set)
    local best, limit = nil, RANGE^2
    local count = call("ITEMSETS::GET_ITEMSET_SIZE", "i32->i32", set)
    for i = 0, math.min(count, 32) - 1 do
        local item = call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i,set)
        local cop = call("MISC::_GET_PED_FROM_INDEXED_ITEM", "i32->h", item)
        if not available(cop) then continue end
        local cx,cy,cz = position(cop)
        local d = distance2(cx,cy,cz,x,y,z)
        if d > limit or distance2(cx,cy,cz,ax,ay,az) > RANGE^2 then continue end
        local fx,fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", cop)
        if inView(x-cx,y-cy,fx,fy) and inView(ax-cx,ay-cy,fx,fy)
            and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY", "h,h,b,b->b", cop,player,true,false)
            and call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY", "h,h,b,b->b", cop,suspect,true,false)
        then
            best, limit = cop, d
        end
    end
    return best
end

local function witness(suspect)
    local set = call("ITEMSETS::CREATE_ITEMSET", "b->i32", true)
    if set < 0 then return nil end
    local ok, result = pcall(scan, set, suspect)
    call("ITEMSETS::DESTROY_ITEMSET", "i32->", set)
    if not ok then error(result) end
    return result
end

-- This flag covers all reports for one ped. Never hold it between targets.
-- Keep ownership until the native returns so a failed reset can be retried.
local function release()
    if not held then return end
    call("LAW::_SET_ALL_PEDS_IGNORE_PED_CRIMES", "h,b->", held, false)
    held = nil
    log("reporting restored")
end

local function stop()
    local pending = incident and not incident.observed
    incident = nil
    release()
    if pending then log("officer arrest activity not observed during window") end
end

local function defend()
    local target = call("PED::GET_MELEE_TARGET_FOR_PED", "h->h", player)
    if not exists(target) then return release() end
    if target ~= incident.suspect then return stop() end
    if not ALLOW_DEFENSE or not call("PED::IS_PED_IN_MELEE_COMBAT", "h->b", player) then
        return release()
    end
    if not held then
        held = player
        call("LAW::_SET_ALL_PEDS_IGNORE_PED_CRIMES", "h,b->", held, true)
        log("defense active")
    end
end

local function tick(dt)
    if not vise.native.available() then
        player, health, incident = nil, nil, nil
        return
    end
    if held and not incident then release() end
    local me = call("PLAYER::PLAYER_PED_ID", "->h")
    if not exists(me) then
        player, health = nil, nil
        return stop()
    end
    local hp = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", me)
    local previous = health
    local changed = me ~= player
    player, health = me, hp
    cooldown = math.max(0, cooldown - dt)
    if changed or not previous or hp <= 0 or dt > 0.5 then return stop() end
    local hit = hp < previous
    if not incident and (not hit or cooldown > 0) then return end
    if vise.story.is_mission_active() ~= false or not onFoot(me)
        or call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", me) ~= 0
        or call("WEAPON::IS_PED_ARMED", "h,i32->b", me, 7)
        or call("PED::IS_PED_SHOOTING", "h->b", me) then return stop() end

    if incident then
        incident.left -= dt
        if incident.left <= 0 or not onFoot(incident.officer) then return stop() end
        -- This build exposes activity, but its arrest-target getter returns an empty handle.
        if not incident.observed and call("TASK::_IS_PED_ARRESTING_ANY_PED", "h->b", incident.officer) then
            incident.observed = true
            log("officer arrest activity observed, target unverified")
        end
        if not threat(incident.suspect)
            or (hit and call("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY", "h->h", me) ~= incident.suspect)
        then return stop() end
        return defend()
    end

    local p = call("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY", "h->h", me)
    if not threat(p) then
        if exists(p) and call("ENTITY::IS_ENTITY_A_PED", "h->b", p) then
            log("damage outside eligible melee")
        end
        return
    end
    if not call("ENTITY::_HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY_RECENTLY", "h,h,i32,f32->b", me,p,500,0.0)
        then return log("no recent matching hit") end
    if call("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", p,me,true,true)
        or call("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY", "h->h", p) == me
        then return log("prior player damage") end
    local target = call("PED::GET_MELEE_TARGET_FOR_PED", "h->h", me)
    if exists(target) and target ~= p then return end
    local cop = witness(p)
    if not cop then return log("no eligible witness") end
    call("TASK::TASK_ARREST_PED", "h,h->", cop, p)
    log("arrest requested against attacker")
    cooldown = COOLDOWN
    incident = { suspect = p, left = WINDOW, officer = cop, observed = false }
    defend()
end

vise.on_tick(function(dt)
    local ok, message = pcall(tick, dt)
    if ok then return end
    health = nil
    local restored = pcall(stop)
    if message ~= lastError or not restored then
        log("tick failed: " .. tostring(message) .. (if restored then "" else " (reset pending)"))
        lastError = message
    end
end)

vise.on_unload(function()
    if not pcall(stop) and not pcall(stop) then log("reset failed on unload") end
end)
log("loaded, waiting for free roam")
