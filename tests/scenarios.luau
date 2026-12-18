-- Run via python tests/run.py. Each case boots a fresh copy of the script.
local count = 0
local function scenario(label, body)
    local w = {
        me="player", hp=100, source="npc", target="npc", facing=1,
        cops={"far","near"}, arrests={}, sets=0, writes={}, errors=0,
    }
    local function native(name, sig, a,b,c,d,e)
        if name == w.fail then w.fail=nil; error("injected error") end
        local key = name:match("::(.+)")
        if key == "PLAYER_PED_ID" then return w.me end
        if key == "GET_ENTITY_HEALTH" then return w.hp end
        if key == "DOES_ENTITY_EXIST" then return a ~= w.missing end
        if key == "IS_ENTITY_A_PED" or key == "IS_PED_HUMAN" then return true end
        if key == "IS_ENTITY_DEAD" then return a == w.dead end
        if key == "IS_PED_ON_FOOT" then return a ~= w.vehicle end
        if key == "IS_PED_CUFFED" then return a == w.cuffed end
        if key == "IS_PED_A_PLAYER" then return a == w.me end
        if key == "IS_ENTITY_A_MISSION_ENTITY" then return a == w.scripted end
        if key == "IS_PED_FLEEING" then return a == w.fleeing end
        if key == "_IS_PED_A_COP" then return a=="far" or a=="near" or a==w.cop end
        if key == "_IS_PED_ARRESTING_ANY_PED" then return a == w.busy end
        if key == "IS_PED_SHOOTING" then return false end
        if key == "IS_PED_ARMED" then return a == w.armed end
        if key == "GET_PLAYER_WANTED_LEVEL" then return w.wanted or 0 end
        if key == "GET_LAST_ENTITY_TO_DAMAGE_ENTITY" then
            if a == w.me then return w.source end
            return ""
        end
        if key == "_HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY_RECENTLY" then
            return a == w.me and b == w.source and c == 500 and d == 0 and not w.stale
        end
        if key == "HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY" then return a=="npc" and b==w.me and w.first==true end
        if key == "GET_MELEE_TARGET_FOR_PED" then
            if a == w.me then return w.target end
            return if w.disengaged then "" else w.me
        end
        if key == "IS_PED_IN_COMBAT" then return false end
        if key == "IS_PED_IN_MELEE_COMBAT" then return a == "npc" or (a == w.me and not w.idle) end
        if key == "GET_ENTITY_COORDS" then
            if a == w.me then return 0,0,0 end
            if a == "near" then return -4,0,0 end
            if a == "far" then return -12,0,0 end
            return w.distance or 1,0,0
        end
        if key == "GET_ENTITY_FORWARD_VECTOR" then return w.facing,0,0 end
        if key == "HAS_ENTITY_CLEAR_LOS_TO_ENTITY" then return b ~= w.hidden end
        if key == "CREATE_ITEMSET" then w.sets += 1; return 55 end
        if key == "_GET_LAW_PEDS_IN_SPHERE" then assert(e == 55); return end
        if key == "GET_ITEMSET_SIZE" then return #w.cops end
        if key == "GET_INDEXED_ITEM_IN_ITEMSET" then assert(b == 55); return a+1 end
        if key == "_GET_PED_FROM_INDEXED_ITEM" then return w.cops[a] end
        if key == "DESTROY_ITEMSET" then assert(a == 55); w.sets -= 1; return end
        if name == "TASK::TASK_ARREST_PED" then
            assert(b=="npc" and a~="player")
            table.insert(w.arrests,a)
            return
        end
        if name == "LAW::_SET_ALL_PEDS_IGNORE_PED_CRIMES" then
            assert(a=="player")
            table.insert(w.writes,b)
            w.held = b
            return
        end
        error("unexpected native " .. name)
    end
    local vise = {
        native = {call=native, available=function() return not w.offline end,
            handle_valid=function(p) return p~="" end},
        story = {is_mission_active=function() return w.mission == true end},
        on_tick=function(fn) w.tick=fn end, on_unload=function(fn) w.unload=fn end,
        log=function(s)
            if s:find("activity observed") then w.observed=true end
            if s:find("failed") then
                w.errors += 1
                if not w.expectedError then error(s) end
            end
        end
    }
    do
        -- INSERT SCRIPT
    end
    w.hit=function() w.hp-=5; w.tick(0.016) end
    w.tick(0.016)
    body(w)
    w.unload()
    assert(w.sets==0 and not w.held, label .. " leaked state")
    assert(w.errors == (if w.expectedError then 1 else 0), label)
    count+=1
    print("ok", label)
end

scenario("nearest witness, one order for repeated hits", function(w)
    assert(#w.arrests==0)
    w.hit(); w.hit()
    assert(w.held and #w.writes==1 and #w.arrests==1 and w.arrests[1]=="near")
end)
scenario("skip busy officer",function(w)
    w.busy="near"; w.hit(); assert(w.arrests[1]=="far")
end)
scenario("no counterattack yet",function(w)
    w.target=""; w.hit(); assert(#w.arrests==1 and not w.held)
    w.target="npc"; w.tick(0.02); assert(w.held)
end)
for _, pair in {
    {"first",true},{"stale",true},{"cops",{}},{"hidden","player"},{"hidden","npc"},
    {"facing",-1},{"distance",8},{"cop","npc"},{"armed","player"},{"armed","npc"},
    {"wanted",2},{"mission",true},{"scripted","npc"},{"vehicle","player"},
    {"target","bystander"},{"disengaged",true},{"dead","npc"}
} do
    scenario("ignore "..pair[1].." "..tostring(pair[2]),function(w)
        w[pair[1]]=pair[2]; w.hit()
        assert(#w.arrests==0 and #w.writes==0)
    end)
end
for _, pair in {
    {"target","other"},{"target",""},{"armed","player"},{"wanted",1},{"me","other"},
    {"fleeing","npc"},{"dead","player"},{"cuffed","npc"},{"missing","npc"},{"missing","near"},
    {"mission",true},{"idle",true},{"vehicle","player"},{"disengaged",true}
} do
    scenario("restore on "..pair[1],function(w)
        w.hit(); assert(w.held)
        w[pair[1]]=pair[2]; w.tick(0.016); assert(w.held==false)
    end)
end
scenario("timeout and cooldown",function(w)
    w.hit(); for _=1,41 do w.tick(0.1) end
    assert(w.held==false); w.hit(); assert(#w.arrests==1)
end)
scenario("another attacker",function(w)
    w.hit(); w.source="other"; w.hit(); assert(w.held==false)
end)
scenario("scan error frees itemset",function(w)
    w.expectedError=true; w.fail="ITEMSETS::GET_ITEMSET_SIZE"; w.hit()
    assert(w.sets==0 and #w.arrests==0)
end)
scenario("error during defense restores reporting",function(w)
    w.hit(); w.expectedError=true; w.fail="ENTITY::GET_ENTITY_HEALTH"
    w.tick(0.016); assert(w.held==false)
end)
scenario("temporary native outage restores on reconnect",function(w)
    w.hit(); w.offline=true; w.tick(0.016)
    w.offline=false; w.tick(0.016); assert(w.held==false)
end)
scenario("officer activity only logged after observation",function(w)
    w.hit(); assert(not w.observed)
    w.busy="near"; w.tick(0.016); assert(w.observed)
end)
scenario("transient reporting reset error gets a retry",function(w)
    w.hit(); w.expectedError=true; w.fail="LAW::_SET_ALL_PEDS_IGNORE_PED_CRIMES"
    w.target=""; w.tick(0.016); assert(w.held==false)
end)
scenario("pause or long frame",function(w)
    w.hit(); w.tick(1); assert(w.held==false)
end)
print(count, "scenarios passed")
