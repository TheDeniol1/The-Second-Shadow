local Weapons=require('coop_weapons')
local oldFindAll,oldFind=FindAllOf,StaticFindObject
local n=0
local function check(v,s) assert(v,s); n=n+1 end
local room={}
local nextAddress=500
local function object(address,name)
 local o={valid=true,room=room,name=name or ('Objeto '..address)}
 function o:GetAddress()return address end
 function o:GetFullName()return self.name end
 function o:IsA(class)return class.kind==self.kind end
 return o
end
local function at(o,x,y,z)
 o.at={X=x,Y=y,Z=z}
 function o:K2_GetActorLocation()return self.at end
 function o:K2_GetActorRotation()return {Pitch=0,Yaw=0,Roll=0} end
end
local actorClass,componentClass={kind='actor'},{kind='component'}
StaticFindObject=function(path)
 if path=='/Script/Engine.Actor' then return {valid=true,kind='actor',IsValid=function()return true end} end
 if path=='/Script/Engine.ActorComponent' then return {valid=true,kind='component'} end
end
local first,second=object(1),object(2)
at(first,-500,0,0);at(second,300,0,0)
second.pickup=object(3)
function second:GetPlayerPickupInterface()return self.pickup end
local weaponType=object(40,'DATA_Axe');weaponType.kind='asset'
local function props(list)
 return {ForEachProperty=function(_,fn)
  for _,p in ipairs(list) do
   fn({GetFName=function()return {ToString=function()return p[1] end}end,
    GetClass=function()return {GetFName=function()return {ToString=function()return p[2] end}end}end})
  end
 end}
end
local weaponClass=props({{'WeaponType','ObjectProperty'},{'AutoAimRadius','FloatProperty'},
 {'IsPickedUp','BoolProperty'},{'MajorCrossLevelObject','ObjectProperty'}})
local pickupClass=props({{'mCanThrow','BoolProperty'},{'mHolder','WeakObjectProperty'},{'mItemName','NameProperty'}})
local components={}
local function weapon(address,name,x)
 local w=object(address,name)
 at(w,x,0,0)
 w.kind='actor'
 w.AutoAimRadius=77;w.IsPickedUp=false;w.WeaponType=weaponType;w.bHidden=false
 function w:GetClass()return weaponClass end
 function w:GetActorScale3D()return {X=1,Y=1,Z=1} end
 w.PickupComponent=object(address+1);w.PickupComponent.kind='component'
 w.PickupComponent.mCanThrow=true;w.PickupComponent.mItemName='Hacha'
 function w.PickupComponent:GetClass()return pickupClass end
 function w.PickupComponent:GetHolderIfHeld()return w.holder end
 w.MajorCrossLevelObject=object(address+2);w.MajorCrossLevelObject.kind='component'
 local code=object(address+3)
 function code:GetOwner()return w end
 components[#components+1]=code
 return w
end
local axe=weapon(10,'/Game/Levels/X/SubLevels/LVL_A.LVL_A:PersistentLevel.BP_ItemWeapon_3',0)
local preboss=weapon(20,'/Game/Levels/Transmission/SubLevels/LVL_6_000_Transmission_CLOs.LVL_6_000_Transmission_CLOs:PersistentLevel.BP_ItemWeapon_Preboss',2000)
FindAllOf=function(name)
 if name=='WeaponComponentCode' then
  local live={}
  for _,c in ipairs(components) do if c:GetOwner().valid then live[#live+1]=c end end
  return live
 end
end
local spawned={}
local world={valid=true,GetAddress=function()return 900 end}
function world:SpawnActor(class,location)
 nextAddress=nextAddress+10
 local copy=weapon(nextAddress,'copia '..nextAddress,location.X)
 copy.at=location
 copy.AutoAimRadius=0;copy.WeaponType=nil;copy.PickupComponent.mCanThrow=false;copy.PickupComponent.mItemName='None'
 function copy:SetActorScale3D()end
 function copy:K2_DestroyActor()self.valid=false end
 function copy.MajorCrossLevelObject:K2_DestroyComponent()self.valid=false end
 spawned[#spawned+1]=copy
 return copy
end
function first:GetWorld()return world end
local logs={}
local api={live=function(o)return o~=nil and o.valid==true end,
 same=function(a,b)return a~=nil and b~=nil and a.valid and b.valid and a:GetAddress()==b:GetAddress() end,
 world=function(a,b)return a and a.valid and b and b.valid and a.room==b.room end,
 log=function(s)logs[#logs+1]=s end}

check(Weapons.scripted(preboss:GetFullName()) and not Weapons.scripted(axe:GetFullName()),'weapons: scripted Tower axes are recognised')
check(Weapons.scripted('/Game/Levels/Transmission/SubLevels/LVL_6_120_MonsterSixBossA.LVL_6_120_MonsterSixBossA:PersistentLevel.BP_ItemWeapon_BossB'),'weapons: Monster Six fight axes stay unique')
local w=Weapons.new(api)
w:update(first,second,0,false)
local copy=spawned[1]
check(#spawned==1,'weapons: one copy for the free level weapon, none for the scripted one')
check(math.abs(copy.at.X-60)<.01 and copy.at.Z==20,'weapons: copy spawns beside the level weapon toward P2')
check(copy.WeaponType==weaponType and copy.AutoAimRadius==77,'weapons: level settings and weapon type are copied')
check(copy.PickupComponent.mCanThrow==true and copy.PickupComponent.mItemName=='Hacha','weapons: pickup settings are copied')
check(copy.MajorCrossLevelObject.valid==false,'weapons: the copy leaves the cross-level object system')
w:update(first,second,.5,false)
w:update(first,second,2,false)
check(#spawned==1,'weapons: scans are throttled and a live copy is kept')
w:update(first,second,4,true)
check(#spawned==1,'weapons: paused game does nothing')
-- P2 takes the copy and it breaks: no new copy until a checkpoint.
copy.holder=second
w:update(first,second,5,false)
copy.valid=false
w:update(first,second,7,false)
check(#spawned==1,'weapons: a copy used up in a player\'s hands is not replaced')
-- Checkpoint: the game gives the level weapon back to P1; P2 gets one beside it.
w:reset()
axe.holder=first
w:update(first,second,9,false)
local again=spawned[2]
check(#spawned==2 and math.abs(again.at.X-240)<.01,'weapons: after a checkpoint the copy appears beside the player without a weapon')
-- The level unloads: a free copy far from both players is removed.
axe.valid=false;axe.holder=nil
again.at={X=9000,Y=0,Z=0}
w:update(first,second,11,false)
check(again.valid==false,'weapons: a free copy left behind goes with its level')
-- P2 without a pickup interface (no player pawn) gets nothing.
local w2=Weapons.new(api)
local axe2=weapon(70,'/Game/Levels/X/SubLevels/LVL_B.LVL_B:PersistentLevel.BP_ItemWeapon_4',0)
second.pickup=nil
w2:update(first,second,0,false)
check(#spawned==2,'weapons: no copies when P2 cannot hold items')
second.pickup=object(3)
w2:reset()
check(axe2.valid,'weapons: reset never touches level weapons')
-- Partida nueva: el arma de antes se gastó en manos de P2 y otra ocupa su dirección.
do
 local w3=Weapons.new(api)
 local old=weapon(80,'/Game/Levels/X/SubLevels/LVL_C.LVL_C:PersistentLevel.BP_ItemWeapon_5',0)
 w3:update(first,second,0,false)
 local oldCopy=spawned[#spawned]
 oldCopy.holder=second
 w3:update(first,second,2,false)
 oldCopy.valid=false
 w3:update(first,second,4,false)
 local before=#spawned
 old.valid=false
 local fresh=weapon(80,'/Game/Levels/X/SubLevels/LVL_C.LVL_C:PersistentLevel.BP_ItemWeapon_5',0)
 w3:update(first,second,10,false)
 check(#spawned==before+1 and spawned[#spawned].at.X==60,'weapons: a new weapon at an old address gets its own copy')
 local mid=#spawned
 -- Otro mundo (volver al menú y empezar de nuevo): se olvida todo.
 local newWorld={valid=true,GetAddress=function()return 901 end,SpawnActor=world.SpawnActor}
 local getWorld=first.GetWorld
 function first:GetWorld()return newWorld end
 w3:update(first,second,20,false)
 check(#spawned>mid and fresh.valid,'weapons: a new world starts the copies again')
 first.GetWorld=getWorld
 fresh.valid=false
 for _,c in ipairs(components) do if c:GetOwner()==fresh then c.GetOwner=function()return {valid=false} end end end
end
FindAllOf,StaticFindObject=oldFindAll,oldFind
print('PASS: one weapon per player: '..n..' checks')
