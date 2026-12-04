local Lift=require('coop_lift')
local function check(v,m)assert(v,m)end
local floor={key='floor',at={X=0,Y=0,Z=0}}
local ground={key='ground',at={X=0,Y=0,Z=-500}}
local first,second={base=floor,at={X=0,Y=0,Z=10}},{base=ground,at={X=300,Y=0,Z=-490}}
local frozen,unfrozen,paused,resumed,scenes,logs=0,0,{},{},{},{}
local api={
 base=function(p)return p.base end,key=function(c)return c.key end,
 at=function(o)return o.at end,physics=function(c)return c.physics end,
 pawnFloor=function(c)return c.pawn end,name=function(c)return c.key end,
 freeze=function(c)if c.locked then return nil end;frozen=frozen+1;c.frozen=true;return {c}end,
 unfreeze=function(list)for _,c in ipairs(list)do c.frozen=false end;unfrozen=unfrozen+1 end,
 sequences=function()return scenes end,
 pause=function(a)paused[#paused+1]=a;return true end,resume=function(a)resumed[#resumed+1]=a end,
 log=function(s)logs[#logs+1]=s end}
local lift=Lift.new(api)
local now=0
local function step(dt,dz)
 now=now+dt
 if dz and not floor.frozen then floor.at={X=floor.at.X,Y=floor.at.Y,Z=floor.at.Z+dz} end
 return lift:update({now=now,first=first,second=second})
end
for _=1,10 do step(.05)end
scenes.lift={actor='elevator scene'}
check(not step(.05,1),'a floor that just starts is not yet a ride')
step(.05,2);step(.05,2)
check(step(.05,2)and lift.held and floor.frozen,'P1 on a resting floor that rises alone is held')
check(#paused==1 and paused[1]=='elevator scene','the scene that started with it is paused too')
check(lift:noticeText()==Lift.notice,'players see why the elevator waits')
local z=floor.at.Z
step(.05,5);check(floor.at.Z==z,'held floor stays in place')
check(step(.05),'still held while P2 is not aboard')
second.base=floor
check(not step(.05)and not lift.held and not floor.frozen and resumed[1]=='elevator scene','P2 boarding releases floor and scene')
check(lift:noticeText()==nil,'no notice after release')
-- Mid-ride: both start together, one hops off later: never held.
for _=1,10 do step(.05)end
for _=1,4 do step(.05,2)end
second.base=ground
for _=1,30 do check(not step(.05,2),'a ride both started is never held mid-way')end
-- A floor P2 rides alone waits for P1 too.
lift:reset();floor.at={X=0,Y=0,Z=0};first.base=ground;second.base=floor
for _=1,10 do step(.05)end
for _=1,4 do step(.05,-2)end
check(lift.held and lift.held.rider==2,'descending floor under P2 alone waits for P1')
first.base=floor;step(.05);check(not lift.held,'P1 boarding releases')
-- Players far away release; physics, pawns and sideways movers are ignored.
lift:reset();floor.at={X=0,Y=0,Z=0};second.base=ground
for _=1,10 do step(.05)end
for _=1,4 do step(.05,2)end
check(lift.held,'held again')
first.at={X=9000,Y=0,Z=0};second.at={X=9000,Y=0,Z=0};step(.05)
check(not lift.held,'both players far away release the floor')
first.at={X=0,Y=0,Z=10};second.at={X=300,Y=0,Z=-490}
for _,case in ipairs({{'physics',true},{'pawn',true}})do
 lift:reset();floor[case[1]]=case[2]
 for _=1,10 do step(.05)end
 for _=1,6 do step(.05,2)end
 check(not lift.held,'ignored floor: '..case[1]);floor[case[1]]=nil
end
lift:reset()
for _=1,10 do step(.05)end
for _=1,6 do floor.at={X=floor.at.X+10,Y=0,Z=floor.at.Z+1};step(.05)end
check(not lift.held,'sideways movers such as rafts are ignored')
-- A floor that was already moving when P1 stepped on is not an elevator start.
lift:reset();first.base=ground
for _=1,10 do step(.05,2)end
first.base=floor
for _=1,10 do check(not step(.05,2),'boarding a moving floor is never held')end
-- A floor the mod cannot stop is let go and ignored for a while.
lift:reset()
for _=1,10 do step(.05)end
local driven=false
api.freeze=function(c)frozen=frozen+1;return {c}end
for _=1,4 do step(.05,2)end
check(lift.held,'held before it is known to be unstoppable')
for _=1,25 do step(.05,2)end
check(not lift.held and logs[#logs]:find('no se pudo detener',1,true),'unstoppable floor is released with a log line')
lift:reset();check(not lift.held,'reset clears')
check(not lift:update({now=now})and not lift.held,'no pair, nothing held')
-- The game's elevator actors: aboard by bounds, cabin is the part that rises.
do
 local cabin={key='cabin',at={X=0,Y=0,Z=0}}
 local door={key='door',at={X=0,Y=0,Z=0}}
 local car={key='car',at={X=0,Y=0,Z=0},parts={cabin,door}}
 local p,q={base=ground,at={X=0,Y=0,Z=20}},{base=ground,at={X=900,Y=0,Z=20}}
 local frozenCar=false
 local a={}
 for k,v in pairs(api)do a[k]=v end
 a.elevators=function()return {car}end
 a.parts=function(c)return c.parts end
 a.bounds=function(c)return {origin={X=cabin.at.X,Y=cabin.at.Y,Z=cabin.at.Z+100},extent={X=100,Y=100,Z=120}}end
 a.freeze=function(c)frozenCar=true;return {c}end
 a.unfreeze=function()frozenCar=false end
 a.name=function(c)return c.key end
 local lg={};a.log=function(t)lg[#lg+1]=t end
 local l=Lift.new(a)
 local t=0
 local function tick(dz,dx)
  t=t+.05
  if not frozenCar then
   if dz then cabin.at={X=0,Y=0,Z=cabin.at.Z+dz};p.at={X=p.at.X,Y=0,Z=p.at.Z+dz}end
   if dx then door.at={X=door.at.X+dx,Y=0,Z=0}end
  end
  return l:update({now=t,first=p,second=q})
 end
 for _=1,10 do tick()end
 local function logged(t)for _,line in ipairs(lg)do if line:find(t,1,true)then return true end end end
 check(logged('vigilancia activa')and logged('1 elevador(es)')and logged('encontrado con 2 piezas'),'watching, count and parts are logged')
 for _=1,10 do check(not tick(nil,3),'sliding doors never hold the elevator')end
 for _=1,10 do tick()end
 check(tick(2)and frozenCar and l.held.car,'cabin rising with only P1 inside is held')
 check(lg[#lg]:find('detenido',1,true),'hold is logged')
 q.at={X=30,Y=0,Z=cabin.at.Z+20}
 check(not tick()and not frozenCar,'P2 inside the cabin releases it')
 l:reset();p.at={X=0,Y=0,Z=cabin.at.Z+20};q.at={X=20,Y=0,Z=cabin.at.Z+20}
 for _=1,10 do tick()end
 for _=1,10 do check(not tick(2),'both inside: the elevator just goes')end
end
print('PASS: elevators started under one player wait until both stand on them, then resume with their scenes.')
