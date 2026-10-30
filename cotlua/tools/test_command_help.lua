local env=setmetatable({}, {__index=_G});local _ENV=env
OnInit={global=function(_,cb) cb(function() end) end,final=function(_,cb) cb(function() end) end}
assert(loadfile('cotlua/src/gameplay/players/help_text.lua','t',env))()
assert(GetHelpText('perks')==GetHelpText('5') and GetHelpText():find('waypoints',1,true))
assert(GetHelpText('hardcore'):find('six Perk Points',1,true) and not GetHelpText('hardcore'):find('prestig'))
assert(GetHelpText('nonsense'):find('Unknown help topic',1,true))
assert(GetHelpText('100'):find('Unknown help topic',1,true))
local text,zoom,locked,menu,chat,frame_events={}
local pid,command=1,''
Player,GetPlayerId=function(p) return p end,function(p) return p end
GetTriggerPlayer,GetLocalPlayer=function() return pid-1 end,function() return pid-1 end
GetEventPlayerChatString=function() return command end
Hero,Profile,PLAYER_SELECTED_UNIT,Unit={},{},{},{}
PLAYER_CAP=3
User={first={id=1,player=0,nameColored='A',next={id=2,player=1,nameColored='B',next={id=3,player=2,nameColored='C'}}},AmountPlaying=3}
User[0],User[1],User[2]={nameColored='A'},{nameColored='B'},{nameColored='C'}
DisplayTextToPlayer=function(_,_,_,s) text[#text+1]=s end
DisplayTimedTextToPlayer=function(_,_,_,_,s) text[#text+1]=s end
DisplayTimedTextToForce=function(_,_,s) text[#text+1]=s end
DisplayTextToForce=function(_,s) text[#text+1]=s end
SetCameraZoom,SetCameraLocked=function(_,v) zoom=v end,function(_,v) locked=v end
MathClamp=function(v,a,b) return math.max(a,math.min(b,v)) end
GetUnitTypeId=function() return 1 end
STAT_WINDOW={display=function() error('Invalid inspect reached UI') end}
local timers={}
TimerQueue={callDelayed=function(_,_,cb,...) timers[#timers+1]={cb,{...}};return #timers end}
local function create_dialog(id,_,cb)
    menu={pid=id,callback=cb,data={},addButton=function(self,_,value) self.data[#self.data+1]=value end,
        display=function(self) self.shown=true end,destroy=function() end,getClickedIndex=function() return 1 end}
    DialogWindow[id]=menu;return menu
end
DialogWindow={create=create_dialog}
GetClickedButton=function() return nil end
CreateTrigger=function() return {conditions={},actions={}} end
TriggerAddCondition=function(t,f) t.conditions[#t.conditions+1]=f end
TriggerAddAction=function(t,f) t.actions[#t.actions+1]=f end
Condition=function(f) return f end
TriggerRegisterPlayerChatEvent=function(t) chat=t end
frame_events={}
BlzTriggerRegisterFrameEvent=function(t,f) frame_events[f]=t end
VOTING_BUTTON_FRAME,VOTING_BUTTON_FRAME2,VOTING_BACKDROP={},{},{}
BlzFrameSetTexture,BlzFrameSetVisible,BlzFrameSetEnable=function() end,function() end,function() end
BlzGetTriggerFrame=function() return {} end
local defeats=0
CustomDefeatBJ=function() defeats=defeats+1 end
assert(loadfile('cotlua/src/gameplay/players/commands.lua','t',env))()
local function run(line,player)
    command,pid=line,player or 1
    for _,f in ipairs(chat.conditions) do f() end
end
run('-HELP stats');assert(text[#text]:find('24,980',1,true))
run('-info 99');assert(text[#text]:find('Unknown help topic',1,true))
run('-commands');assert(text[#text]:find('-dungeon',1,true))
run('-cam 1500');assert(zoom==1500)
run('-cam 2200 l');assert(zoom==2200 and locked)
run('-cam 1200L');assert(zoom==1200)
run('-cam infinity');assert(text[#text]:find('Use -cam',1,true))
run('-stats 1.5');assert(text[#text]:find('valid player',1,true))
run('-stats abc');assert(text[#text]:find('valid player',1,true))
run('-stats 2');assert(text[#text]:find('no unit',1,true))
run('-tome');assert(text[#text]:find('active hero',1,true))
run('-votekick');assert(menu.shown,'Votekick dialog was not displayed')
menu.callback();assert(text[#text]:find('Voting to kick',1,true),'Vote announcement failed')
local function vote(frame,player)
    pid=player
    local trigger=frame_events[frame]
    for _,condition in ipairs(trigger.conditions) do if not condition() then return end end
    for _,action in ipairs(trigger.actions) do action() end
end
vote(VOTING_BUTTON_FRAME,1);vote(VOTING_BUTTON_FRAME,2);assert(defeats==0,'Initiator/target could vote again')
vote(VOTING_BUTTON_FRAME,3);assert(defeats==1)
timers[#timers][1]();assert(not text[#text]:find('expired',1,true),'Old vote timeout altered a completed vote')
run('-votekick');menu.callback();timers[#timers][1]()
assert(text[#text]:find('expired',1,true) and defeats==1)
print('PASS: named/current help, normal camera syntax, invalid/pre-hero commands, displayed voting, voter guards and vote timeout.')
