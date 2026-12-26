-- What stands under each player, and which of it is an elevator, on objects that
-- answer only what the game reflects: anything else is an error.
local Native=require('lift_native')
local previousFind,previousFName=StaticFindObject,FName
local function object(name,members)
 members=members or {}
 members.GetFullName=function()return name end
 return setmetatable({},{__index=function(_,key)
  if members[key]==nil then error(name..' has no '..tostring(key),2)end
  return members[key]
 end,__newindex=members})
end
local none={invalid=true}
local function live(o)return type(o)=='table'and rawget(o,'invalid')==nil end
local classes={}
StaticFindObject=function(path)classes[path]=classes[path] or object('Class '..path);return classes[path]end
FName=function(name)return name end

local script=object('LVL_2_150_ClassroomElevator_C /Game/x.x:PersistentLevel.LVL_2_150_ClassroomElevator_C_1',{CustomTimeDilation=1,
 GetAttachParentActor=function()return none end})
local level=object('Level /Game/x.x:PersistentLevel',{LevelScriptActor=script})
local function actor(name,parent,isPawn)
 return object(name,{GetAttachParentActor=function()return parent or none end,GetOwner=function()return none end,
  GetOuter=function()return level end,CustomTimeDilation=1,IsA=function(_,class)return isPawn==true and class==classes['/Script/Engine.Pawn']end})
end
local function component(owner,mobility)
 return object('StaticMeshComponent x.Floor',{Mobility=mobility or 2,GetOwner=function()return owner end,
  GetAddress=function()return 7 end,K2_GetComponentLocation=function()return {X=1,Y=2,Z=3}end,
  IsSimulatingPhysics=function(_,bone)return bone=='None'and owner==none end})
end
local loan
local story=object('BP_SixPawn_C Six',{CharacterMovement={MovementMode=1,StopMovementImmediately=function()end},
 K2_SetActorLocation=function(_,at)loan={at=at};return true end})
local api=Native.new({live=live,same=function(a,b)return live(a)and a==b end,log=print,sequences=function()return {}end,
 six={actor=function()return story end,lend=function(_,seconds,why,now)loan.seconds,loan.why,loan.now=seconds,why,now;return true end}})

local school='/Game/Levels/School/SubLevels/LVL_2_150_ClassroomElevator.LVL_2_150_ClassroomElevator:PersistentLevel.'
local rooms='/Game/Levels/Hospital/SubLevels/LVL_3_120_XRayRoom.LVL_3_120_XRayRoom:PersistentLevel.'
local lift=actor('PP_ElevatorSimple_C '..school..'PP_ElevatorSimple3_0')
local floor=component(lift)
local function kind(...)return (api.elevator(component(...)))end
assert(select(2,api.elevator(floor))==lift and kind(lift)=='car','the elevator actor')
local crate=actor('StaticMeshActor '..rooms..'SM_Crate_2',actor('BP_XRayElevator_C '..rooms..'BP_XRay_1'))
assert(kind(crate)=='car','a floor that hangs from an elevator')
assert(kind(actor('StaticMeshActor '..rooms..'Elevator_Cabin'))=='car','a plain mesh named after it')
assert(kind(actor('StaticMeshActor '..school..'SM_Planks_4'))=='floor','another movable floor of its sublevel')
assert(kind(actor('StaticMeshActor '..school..'SM_Planks_4'),0)==nil,'what never moves is not an elevator')
assert(kind(actor('BP_Raft_C '..rooms..'BP_Raft_1'))==nil and kind(none)==nil)
assert(kind(script)~='car','the level script is not a floor')

-- The base belongs to the movement component; the pawn itself has no such function.
local pawn=object('BP_PlayerPawn_C Mono',{CharacterMovement={GetMovementBase=function()return floor end},
 K2_GetActorLocation=function()return {X=9,Y=9,Z=9}end})
assert(api.base(pawn)==floor and api.key(floor)==7 and api.at(floor).Z==3 and api.at(none)==nil and api.place(pawn).X==9)
assert(api.base(object('BP_PlayerPawn_C Mono',{CharacterMovement={GetMovementBase=function()return none end}}))==nil,'in the air')
assert(not api.pawnFloor(floor)and api.pawnFloor(component(actor('BP_PlayerPawn_C P2',nil,true)))and api.pawnFloor(component(none)))
assert(not api.physics(floor)and api.physics(component(none)))
assert(api.name(floor)==lift.GetFullName()and api.name(lift)==lift.GetFullName()and api.name(none)=='-')

-- Stopped and given back exactly as it was.
lift.CustomTimeDilation=.5
local list=api.freeze(floor)
assert(#list==1 and lift.CustomTimeDilation==0 and api.freezeLevel(floor,list)and script.CustomTimeDilation==0)
api.unfreeze(list)
assert(lift.CustomTimeDilation==.5 and script.CustomTimeDilation==1 and api.freeze(component(none))==nil)

-- The parts, as a table and as the engine's array.
local parts={floor,none}
lift.K2_GetComponentsByClass=function(_,class)assert(class==classes['/Script/Engine.PrimitiveComponent']);return parts end
assert(#api.parts(lift)==1 and api.parts(lift)[1]==floor)
parts=setmetatable({},{__index={ForEach=function(_,fn)fn(1,{get=function()return floor end});fn(2,{get=function()return none end})end}})
local previousType=type
type=function(value)return value==parts and 'userdata'or previousType(value)end
assert(#api.parts(lift)==1)
type=previousType

-- Busy players are not waiting for an elevator.
local function rider(mode,ignored,playing)
 return {CharacterMovement={MovementMode=mode},Controller={IsMoveInputIgnored=function()return ignored end},
  mAnimationControlComponent={IsPlayingOverrideAnimation=function()return playing end}}
end
local idle=rider(1,false,false)
assert(not api.busy(idle,idle)and api.busy(rider(3,false,false),idle)and api.busy(idle,rider(1,true,false))and api.busy(idle,rider(1,false,true)))

assert(api.coax(story,{X=1,Y=2,Z=3},8,50)and loan.at.Z==5 and loan.seconds==8 and loan.now==50 and loan.why:find('elevador'))
assert(not api.coax(pawn,{X=1,Y=2,Z=3},8,50),'only the story\'s Six')
StaticFindObject,FName=previousFind,previousFName
print('PASS: the floor under each player, elevator actors and their sublevels, stopping them and giving them back.')
