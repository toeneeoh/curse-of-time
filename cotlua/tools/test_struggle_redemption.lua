local env=setmetatable({}, {__index=_G}); local _ENV=env
OnInit={final=function(_,cb) cb(function() end) end}
FourCC=function(id) return id end
Hero={[1]={}}; local level,claim,fail=200,5,false
GetUnitLevel=function() return level end
MAX_INVENTORY_SLOTS=26
Profile={[1]={hero={items={}}}}
ItemRuntime={define=function() end}
Struggle={getClaimWave=function() return claim end, consumeClaim=function(_,expected)
    assert(expected==claim and claim>0); claim=0; return true
end}
local old,granted
local function item(id,rank)
    return {id=id,level=rank,sockets={},lvl=function(self,n) self.level=n end,
        destroy=function(self) self.destroyed=true end}
end
PlayerAddItemById=function(_,key)
    if fail then return nil end
    granted=item(key:sub(1,4),tonumber(key:sub(6))); return granted
end
assert(loadfile('cotlua/src/gameplay/world/struggle_rewards.lua','t',env))()
old=item('I0D0',80); Profile[1].hero.items[1]=old
fail=true
assert(not StruggleRewards.redeem(1,true) and not old.destroyed and claim==5)
assert(not StruggleRewards.convert(1) and not old.destroyed)
fail=false
assert(StruggleRewards.redeem(1,true) and old.destroyed and granted.level==80 and claim==0)
old=item('I0D0',40); old.sockets={item('gem',1)}; Profile[1].hero.items[1]=old; claim=300
assert(not StruggleRewards.canRedeem(1,true) and not StruggleRewards.redeem(1,true) and not old.destroyed and claim==300)
old=item('I00T',40); Profile[1].hero.items[1]=old
assert(StruggleRewards.redeem(1,true) and old.level==60 and not old.destroyed and claim==0)
print('PASS: failed grants preserve reward/claim, form changes preserve the best rank, socketed rings are protected and in-place upgrades still work.')
