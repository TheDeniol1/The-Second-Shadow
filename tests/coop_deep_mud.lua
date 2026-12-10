local Mud=require('coop_deep_mud')
local oldFind=StaticFindObject
local n=0
local function check(v,s) assert(v,s);n=n+1 end
local function object(address,extra)
 local o={valid=true}
 function o:GetAddress()return address end
 for k,v in pairs(extra or {}) do o[k]=v end
 return o
end
local first,second=object(1),object(2)
local inside={}
local function box(owner)
 return object(owner*10,{IsOverlappingActor=function(_,pawn)return inside[owner] and inside[owner][pawn:GetAddress()]==true end,
  RelativeLocation={X=0,Y=0,Z=0},GetUnscaledBoxExtent=function()return {X=1,Y=1,Z=1}end,
  K2_SetRelativeLocation=function()end,SetBoxExtent=function()end})
end
local class={}
local source=object(100,{bSubmerged=false})
source.BoxComponent=box(100)
function source:GetClass()return class end
function source:K2_GetActorLocation()return {X=0,Y=0,Z=0}end
function source:K2_GetActorRotation()return {Pitch=0,Yaw=0,Roll=0}end
function source:GetActorScale3D()return {X=1,Y=1,Z=1}end
local copies={}
function first:GetWorld()
 return {SpawnActor=function()
  local copy=object(200+#copies,{bSubmerged=false})
  copy.BoxComponent=box(200+#copies)
  copy.SetActorScale3D=function()end
  copy.K2_DestroyActor=function(self)self.valid=false end
  copies[#copies+1]=copy
  return copy
 end}
end
StaticFindObject=function(path)if path:find('LVL_1_550_Swamp_C_1',1,true) then return nil end return source end
local routes,logs={},{}
local api={live=function(o)return o~=nil and o~=false and o.valid==true end,
 same=function(a,b)return a~=nil and b~=nil and a.valid and b.valid and a:GetAddress()==b:GetAddress() end,
 native={routeActor=function(_,address,on)routes[address]=on;return true end},
 log=function(s)logs[#logs+1]=s end}
local wild='BP_PlayerPawn_C /Game/Levels/Wilderness/PLVL_Wilderness.PLVL_Wilderness:PersistentLevel.BP_PlayerPawn_C_1'
local mud=Mud.new(api)
mud:update(first,second,wild,0,true)
local copy=copies[1]
check(copy and routes[200]==true,'deep mud: a copy for P2 answers P2')
check(routes[100]=='p1','deep mud: the level volume always answers P1')
source.ControlledPawn=second
inside[100]={[1]=true,[2]=true};inside[200]={[1]=true,[2]=true}
copy.ControlledPawn=first
mud:update(first,second,wild,0.1,true)
check(source.ControlledPawn==first,'deep mud: the level volume follows P1 while P1 is inside')
check(copy.ControlledPawn==second,'deep mud: the copy follows P2 while P2 is inside')
inside[100]={[2]=true}
source.ControlledPawn=second
mud:update(first,second,wild,0.2,true)
check(source.ControlledPawn==second,'deep mud: without P1 inside the level volume is left alone')
-- A crouch report from the other Mono is replayed with the followed Mono's board.
local boardP1,boardP2=object(501),object(502)
api.native.pawnBoard=function(_,address)return ({[1]=501,[2]=502})[address] end
local replays={}
source.CrouchAmountChanged=function(_,board,key)replays[#replays+1]={board=board,key=key}end
source.ControlledPawn=first
mud:crouchChanged(source,boardP1,'k')
check(#replays==0,'deep mud: a report from the followed Mono is left alone')
mud:crouchChanged(source,boardP2,'k')
check(#replays==1 and replays[1].board==boardP1 and replays[1].key=='k','deep mud: a report from the other Mono is replayed with the followed board')
source.ControlledPawn=second
-- The swamp script watches the Mono standing in the mud.
local level=object(900)
local hunter=object(950,{BP_Hunter_Audio=object(951)})
FindAllOf=function(name)if name=='BP_Hunter_C' then return {hunter} end end
StaticFindObject=function(path)if path:find('LVL_1_550_Swamp_C_1',1,true) then return level end return source end
local heights={[1]=63,[2]=63}
for i,pawn in ipairs({first,second}) do
 pawn.CapsuleComponent={GetScaledCapsuleHalfHeight=function()return heights[i] end}
 pawn.BPC_PlayerFoliageHandler={valid=true,Hidden=false,InGrassLocomotion=false}
end
inside[100]={[1]=true,[2]=true}
heights={[1]=63,[2]=40}
mud:update(first,second,wild,0.4,true)
check(routes[900]=='p1','deep mud: P1 standing in the mud is the one the Hunter watches')
heights={[1]=40,[2]=63}
mud:update(first,second,wild,0.5,true)
check(first.BPC_PlayerFoliageHandler.Hidden==true and second.BPC_PlayerFoliageHandler.Hidden==false,'deep mud: the Mono crouched in the mud is hidden from the Hunter')
check(routes[900]=='p2' and routes[950]=='p2' and routes[951]=='p2','deep mud: P2 standing beside a crouched P1 is the one the Hunter watches')
heights={[1]=40,[2]=40}
mud:update(first,second,wild,0.6,true)
check(routes[900]=='p1','deep mud: both crouched keeps the Hunter on a hidden P1')
inside[100]={}
mud:update(first,second,wild,0.7,true)
check(not first.BPC_PlayerFoliageHandler.Hidden and not second.BPC_PlayerFoliageHandler.Hidden,'deep mud: leaving the mud ends the hiding')
check(routes[900]==false and routes[950]==false,'deep mud: out of the mud the swamp script goes back to the usual rules')
inside[100]={[2]=true}
StaticFindObject=function(path)if path:find('LVL_1_550_Swamp_C_1',1,true) then return nil end return source end
source.ControlledPawn=second
local parts=mud:state(first,second)
check(parts[1]:find('barro sigue a P2',1,true) and parts[2]:find('copia sigue a P2',1,true),'deep mud: state names who each volume follows')
mud:update(first,second,wild,0.3,false)
check(not copy.valid and routes[200]==false,'deep mud: events off removes the copy and its route')
check(routes[100]==false,'deep mud: events off unpins the level volume')
mud:update(first,second,wild,1,true)
check(#copies==1,'deep mud: no new copy before the retry delay')
mud:update(first,second,wild,4,true)
check(#copies==2 and copies[2].valid,'deep mud: a new copy after the retry delay')
mud:update(first,second,'BP_PlayerPawn_C /Game/Levels/School/PLVL_School.x',5,true)
check(not copies[2].valid,'deep mud: leaving the Wilderness removes the copy')
-- Play as Six: the Hunter ignores the story Six and P2's hidden Mono in the swamp.
local function classed(c,class)
 function c:GetClass()return {GetFName=function()return {ToString=function()return class end} end} end
 return c
end
local function sockets(names)
 local list={items=names}
 function list:ForEach(fn)for i,v in ipairs(self.items)do fn(i,{get=function()return v end})end end
 function list:Empty()self.items={} end
 return setmetatable(list,{__newindex=function(t,i,v)rawget(t,'items')[i]=v end})
end
local sixTarget=classed(object(700,{enabled=true}),'TargetComponent')
function sixTarget:Disable()self.enabled=false end
function sixTarget:Enable()self.enabled=true end
local sixUse=classed(object(701,{enabled=true}),'UsableObjectReceiver')
function sixUse:Disable()self.enabled=false end
local proxyVisible=classed(object(702,{mSockets=sockets({'head','spine'})}),'VisibilityComponent')
local six=object(3,{GetFullName=function()return 'BP_SixPawn_C /Game/Levels/Wilderness/PLVL_Wilderness.PLVL_Wilderness:PersistentLevel.BP_SixPawn_C_1' end,
 K2_GetComponentsByClass=function()return {sixTarget,sixUse} end})
local proxy=object(4,{K2_GetComponentsByClass=function()return {proxyVisible} end})
local sixMud=Mud.new(api)
sixMud:update(first,six,wild,10,false,proxy)
check(not sixTarget.enabled and sixUse.enabled and #proxyVisible.mSockets.items==0,
 "deep mud: Six stops being a target, P2's hidden Mono has nothing to see, and Six can still use objects")
sixMud:update(first,six,'BP_PlayerPawn_C /Game/Levels/School/PLVL_School.x',11,false,proxy)
check(sixTarget.enabled and proxyVisible.mSockets.items[2]=='spine','deep mud: leaving the swamp restores the target and the visibility points')
StaticFindObject=oldFind
print('PASS: '..n..' checks (deep mud follows P1 in the level volume and P2 in a copy).')
