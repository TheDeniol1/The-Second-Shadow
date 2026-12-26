local Lift=require('coop_lift')
local function check(v,m)assert(v,m)end

-- A small world: an elevator (cabin and a sliding door), the ground outside, and
-- a story script or level sequence that may be what really moves it.
local function world()
 local w={t=0,logs={},paused={},resumed={},scenes={},frozen=nil}
 w.cabin={key='cabin',at={X=0,Y=0,Z=0},kind='car'}
 w.door={key='door',at={X=0,Y=0,Z=50},kind='car'}
 w.car={key='car'}
 w.ground={key='ground',at={X=0,Y=0,Z=0}}
 w.p1={base=w.ground,at={X=-400,Y=0,Z=60}}
 w.p2={base=w.ground,at={X=-400,Y=50,Z=60}}
 w.api={
  base=function(p)return p.base end,key=function(c)return c.key end,
  at=function(o)return o.at end,place=function(p)return p.at end,physics=function(c)return c.physics end,
  pawnFloor=function(c)return c.pawn end,name=function(c)return c.key end,
  elevator=function(c)return c.kind,c.kind=='car' and w.car or nil end,
  parts=function()return {w.cabin,w.door}end,
  freeze=function(c)if c.locked then return nil end;w.frozen={c};return w.frozen end,
  unfreeze=function(list)check(list==w.frozen,'the same list is given back');w.frozen=nil end,
  freezeLevel=function(_,list)w.levelFrozen=true;list[#list+1]='level';return true end,
  sequences=function()return w.scenes end,
  pause=function(a)w.paused[#w.paused+1]=a;return true end,
  resume=function(a)w.resumed[#w.resumed+1]=a end,
  busy=function()return w.busy end,
  coax=function(six,at,seconds)w.coaxed={six=six,at=at,seconds=seconds};six.at,six.base=at,w.ground;return true end,
  log=function(s)w.logs[#w.logs+1]=s end}
 w.lift=Lift.new(w.api)
 w.extra={}
 function w.logged(text)for _,line in ipairs(w.logs)do if line:find(text,1,true)then return true end end end
 -- dz moves the cabin with whoever stands on it, dx the door; driven ignores the freeze.
 function w.tick(dz,dx,driven)
  w.t=w.t+.016
  if not w.frozen or driven then
   if dz then
    for _,o in ipairs({w.cabin,w.door,w.p1.base==w.cabin and w.p1 or nil,w.p2.base==w.cabin and w.p2 or nil})do
     o.at={X=o.at.X,Y=o.at.Y,Z=o.at.Z+dz}
    end
    if w.p1.base~=w.cabin and w.p2.base==w.cabin then w.p2.at={X=w.p2.at.X,Y=w.p2.at.Y,Z=w.cabin.at.Z+60}end
   end
   if dx then w.door.at={X=w.door.at.X+dx,Y=0,Z=w.door.at.Z}end
  end
  local s={now=w.t,first=w.p1,second=w.p2}
  for key,value in pairs(w.extra)do s[key]=value end
  return w.lift:update(s)
 end
 function w.run(seconds,...)local r;for _=1,math.floor(seconds/.016+.5)do r=w.tick(...)end;return r end
 function w.board(p)p.base=w.cabin;p.at={X=20,Y=p==w.p1 and 0 or 30,Z=w.cabin.at.Z+60}end
 function w.leave(p)p.base=w.ground;p.at={X=-300,Y=0,Z=60}end
 -- Six walks in from outside, leaving a trail.
 function w.walkIn(p)
  p.base=w.ground
  for x=-500,-60,20 do p.at={X=x,Y=0,Z=60};w.tick()end
  w.board(p)
 end
 return w
end

do -- The cabin leaves with P1 alone: it waits, and goes on once P2 is aboard.
 local w=world()
 w.run(.5);w.board(w.p1);w.run(1)
 check(w.logged('car encontrado (2 piezas)'),'the elevator under P1 is recognised')
 check(not w.tick(1)and not w.tick(1),'a bounce under the feet is not a start')
 check(w.tick(2)and w.frozen and w.lift.held.rider==1,'the cabin leaving with P1 alone is held')
 check(w.lift:noticeText()==Lift.notice)
 local z=w.cabin.at.Z
 check(w.run(3,2)and w.cabin.at.Z==z and #w.paused==0 and not w.levelFrozen,'it stays, and nothing else is stopped')
 check(w.run(4)and w.lift:noticeText()==Lift.hint,'after a while the players are told about the teleport')
 w.board(w.p2)
 check(not w.tick()and not w.frozen and w.logged('ambos jugadores a bordo'),'P2 boarding lets it go')
 check(w.lift:noticeText()==nil)
 check(not w.run(2,2),'it is not held again during the ride')
 w.leave(w.p2)
 check(not w.run(1,2),'someone getting off mid-ride does not stop it')
end

do -- The same the other way round, and going down.
 local w=world()
 w.board(w.p2);w.run(1);w.run(.1,-2)
 check(w.lift.held and w.lift.held.rider==2,'an elevator taking P2 alone waits for P1')
 w.board(w.p1);check(not w.tick())
end

do -- Both aboard: the elevator just goes, and jumping inside changes nothing.
 local w=world()
 w.board(w.p1);w.board(w.p2);w.run(1)
 check(not w.run(.1,2))
 w.p2.base=nil;check(not w.run(.5,2));w.p2.base=w.cabin
 check(not w.run(1,2)and not w.lift.held)
 local v=world()
 v.board(v.p1);v.board(v.p2);v.run(1);v.p2.base=nil
 check(not v.run(.5,2),'P2 in the air when it starts still counts as aboard')
end

do -- A slow start still counts, even if some checks see no movement.
 local w=world()
 w.board(w.p1);w.run(1)
 for i=1,30 do w.tick(i%3==0 and .1 or .3)end
 check(w.lift.held,'a cabin that eases in is held')
end

do -- The doors closing on P1 alone wait too, so P2 can walk in.
 local w=world()
 w.board(w.p1);w.run(1)
 check(w.tick(nil,3)and w.lift.held.doors and w.logged('puertas detenidas'),'closing doors are held')
 w.board(w.p2);check(not w.tick())
 check(not w.run(.5,nil,3)and not w.run(1,2),'then the doors close and the elevator leaves with both')
end

do -- Doors that nobody comes through: after a while they close; the cabin still waits.
 local w=world()
 w.board(w.p1);w.run(1);w.tick(nil,3)
 w.run(Lift.doorLimit+.1)
 check(not w.lift.held and w.logged('espera agotada'))
 check(not w.run(.5,nil,3),'the doors are let go')
 check(w.run(.1,2)and not w.lift.held.doors,'the cabin leaving is held')
 w.run(Lift.limit+.1)
 check(not w.lift.held and not w.run(2,2),'but never forever')
end

do -- Doors already moving when P1 steps in, or opening on arrival, are not held.
 local w=world()
 w.run(.2);w.board(w.p1)
 check(not w.run(.5,nil,3),'doors that were moving are left alone')
 local v=world()
 v.board(v.p1);v.run(1);v.lift.ignored.car=v.t+3;v.run(2,2);v.run(2)
 check(not v.run(.5,nil,-3),'the doors open at the end of the ride')
end

do -- An elevator P1 jumps on while it travels is not one that starts.
 local w=world()
 w.run(.5,2);w.board(w.p1)
 check(not w.run(2,2))
end

do -- Moved by a level sequence, then by its level's script, then by who knows what.
 local w=world()
 w.board(w.p1);w.run(1);w.scenes.lift={actor='escena'};w.tick(2);w.tick(2)
 check(w.lift.held and #w.paused==0)
 w.run(Lift.scenesAfter+.05,2,nil,true)
 check(w.paused[1]=='escena'and not w.levelFrozen,'the scene that started with it is paused')
 w.run(1);w.board(w.p2);w.tick()
 check(w.resumed[1]=='escena','and goes on afterwards')
 local v=world()
 v.scenes.old={actor='ambiente'};v.board(v.p1);v.run(4);v.run(.05,2)
 v.run(Lift.levelAfter+.05,2,nil,true)
 check(#v.paused==0 and v.levelFrozen and #v.lift.held.frozen==2,'scenes that were already running are left alone')
 v.run(Lift.stuck,2,nil,true)
 check(not v.lift.held and v.logged('no se pudo detener')and not v.run(3,2),'what cannot be stopped is let go')
 local u=world()
 u.cabin.locked=true;u.board(u.p1);u.run(1)
 check(not u.run(1,2)and not u.lift.held)
end

do -- Swinging pieces, far players, unloading and lost pairs.
 local w=world()
 w.door.physics=true;w.board(w.p1);w.run(1)
 check(not w.run(.5,nil,3),'a gate that swings freely is not a closing door')
 w.run(.1,2);check(w.lift.held)
 w.p1.base,w.p2.base=w.ground,w.ground;w.p1.at,w.p2.at={X=9000,Y=0,Z=0},{X=9000,Y=0,Z=0}
 check(not w.tick()and w.logged('se alejaron'))
 local v=world()
 v.board(v.p1);v.run(1);v.run(.1,2);v.cabin.at=nil
 check(not v.lift:update({now=v.t+.1,first=v.p1,second=v.p2})and v.logged('ya no existe'))
 local u=world()
 u.board(u.p1);u.run(1);u.run(.1,2)
 check(not u.lift:update()and not u.lift.held and not u.frozen,'losing the pair lets it go')
end

do -- A pause does not use up any wait.
 local w=world()
 w.board(w.p1);w.run(1);w.run(.1,2)
 w.extra.paused=true;check(w.tick());w.t=w.t+600;check(w.tick());w.extra.paused=nil
 check(w.tick()and w.lift.held and w.lift:noticeText()==Lift.notice)
end

do -- The story leads Six: elevators are not held for her, and a held one does not wait long.
 local w=world()
 w.extra={six=true,auto=true};w.board(w.p1);w.run(1)
 check(not w.run(1,2),'the story knows who rides')
 local v=world()
 v.extra={six=true};v.board(v.p1);v.run(1);v.run(.1,2);v.extra.auto=true
 check(v.run(Lift.storyLimit-.5)and not v.run(1),'then it leaves as the story wants')
end

do -- Six boarded by hand and the elevator waits for her AI to do it.
 local w=world()
 w.extra={six=true};w.walkIn(w.p2);w.run(2);w.board(w.p1)
 w.run(Lift.patience-.5);check(not w.coaxed)
 w.run(1)
 local out=w.coaxed.at
 check(w.coaxed.six==w.p2 and out.X<=-100 and out.X>=-300 and w.lift:noticeText()==Lift.coaxing,'Six goes back a few steps, outside')
 check(w.logged('orden de la historia: ninguna'))
 w.extra.auto=true;w.run(1)
 check(w.tick(nil,3)and w.lift.held.doors,'the elevator does not leave without her now')
 w.board(w.p2);check(not w.tick()and not w.run(1,2))
 w.run(Lift.lend);check(w.lift:noticeText()==nil)
end

do -- With an order pending it is known to be stuck, and it happens only once.
 local w=world()
 w.extra={six=true,auto=true,ordered=true};w.walkIn(w.p2);w.board(w.p1)
 w.run(Lift.ordered+.1);check(w.coaxed and w.logged('pendiente'))
 w.coaxed=nil;w.board(w.p2);w.run(30)
 check(not w.coaxed and w.logged('sigue sin arrancar'))
end

do -- Not during a scene, not after the ride, not with two Monos, not without a way out.
 local w=world()
 w.extra={six=true};w.walkIn(w.p2);w.board(w.p1);w.busy=true;w.run(20);check(not w.coaxed)
 w.busy=nil;w.run(3);w.run(1,2);w.run(20)
 check(not w.coaxed,'an elevator that has already travelled is not stuck')
 local v=world()
 v.walkIn(v.p2);v.board(v.p1);v.run(20);check(not v.coaxed)
 local u=world()
 u.p2.base=u.cabin;u.extra={six=true};u.board(u.p1);u.board(u.p2);u.run(20)
 check(not u.coaxed and u.logged('no se sabe por dónde'))
end

do -- Floors that are not an elevator actor.
 local function ride(floor,extra,dx)
  local w=world()
  w.extra=extra or {}
  w.p1.base=floor;w.p1.at={X=0,Y=0,Z=60};floor.at={X=0,Y=0,Z=0}
  w.run(1)
  for _=1,30 do if not w.frozen then floor.at={X=floor.at.X+(dx or 0),Y=0,Z=floor.at.Z+2}end;w.tick()end
  return w
 end
 local w=ride({key='floor',kind='floor'})
 check(w.lift.held and w.lift.held.component.key=='floor','a floor of an elevator sublevel is held')
 w.p2.base=w.p1.base;check(not w.tick())
 check(not ride({key='floor',kind='floor',physics=true}).lift.held,'physics')
 check(not ride({key='floor',kind='floor',pawn=true}).lift.held,'somebody\'s back')
 check(not ride({key='floor',kind='floor'},nil,10).lift.held,'rafts')
 check(not ride({key='floor',kind='floor'},{auto=true}).lift.held,'the story leads Six')
 w=ride({key='trampolin'})
 check(not w.lift.held and w.logged('no parece un elevador')and #w.logs==1,'any other floor is written down once')
end
print('PASS: elevators wait for the other player with doors or cabin stopped, and Six\'s AI walks in when the story needs it.')
