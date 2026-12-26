-- Elevators wait for the other player, and start when Six boards by hand.
-- An elevator is an actor of the game's elevator classes (or a floor of an
-- elevator sublevel). When its doors start closing or it starts travelling with
-- one player aboard, it is stopped until the other one boards.
-- Some elevators only start once Six's AI has walked in by order of the story.
-- With P2 leading Six inside, that order never ends: the mod puts Six back
-- where she came from and her AI walks in by itself.
local L={};L.__index=L
L.still=.4       -- seconds without moving before a start counts
L.steady=.15     -- seconds of travel before a plain floor counts as a ride,
L.rise=5         -- and vertical units
L.start=3        -- vertical units the cabin travels before it counts as a start,
L.rode=30        -- and as a ride
L.pause=.25      -- a slower stretch this short is the same ride
L.boarded=.2     -- a cabin already moving this soon after boarding is mid-ride
L.far=4000       -- both players this far away release a held elevator
L.scenesAfter=.1 -- held and still moving: pause the scenes that started with it,
L.levelAfter=.4  -- then stop the timelines of its level,
L.stuck=1.2      -- and finally let it go
L.window=1       -- only an elevator that just started is held, never one mid-ride
L.ignoreFor=30   -- seconds an elevator that was let go is left alone
L.limit=45       -- longest wait for the other player
L.doorLimit=20   -- the same with only the doors stopped
L.storyLimit=10  -- the same while the story leads Six
L.hop=1          -- seconds in the air that still count as aboard
L.ordered=4      -- both aboard and nothing moves: the story's order is stuck
L.patience=15    -- the same without a pending order
L.lend=8         -- seconds Six's AI gets to walk in again
L.notice='Esperando al otro jugador en el elevador'
L.hint='Esperando al otro jugador en el elevador (puede usar el teletransporte)'
L.hintAfter=6
L.coaxing='Six vuelve a entrar para que arranque el elevador'
local move=.2 -- units per check that count as moving

local function copy(v)return {X=v.X,Y=v.Y,Z=v.Z}end
local function d2(a,b)return (a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2 end

function L.new(api)
 return setmetatable({api=api,floors={},seen={},ignored={},riders={},cars={},trail={}},L)
end

function L:noticeText()
 local h=self.held
 if h then return h.last-h.since>=L.hintAfter and L.hint or L.notice end
 return self.coaxUntil and L.coaxing or nil
end

-- Let go a moment ago. The game clock starts again when a level loads.
function L:skips(key,now)
 local till=self.ignored[key]
 return till~=nil and now<till and till-now<=L.ignoreFor
end

function L:release(reason)
 local h=self.held
 self.held=nil
 if not h then return end
 local api=self.api
 pcall(api.unfreeze,h.frozen)
 for _,actor in ipairs(h.paused)do pcall(api.resume,actor)end
 api.log('Elevador: '..h.name..' sigue ('..reason..')')
end

function L:reset(reason)
 self:release(reason or 'reinicio')
 self.floors,self.seen,self.riders,self.cars,self.trail={}, {}, {}, {}, {}
 self.coaxUntil=nil
end

-- Scenes that began shortly before the elevator started may be what drives it.
function L:recentScenes(now,since)
 local list={}
 for _,started in pairs(self.seen)do
  if started.at>=since-2 and started.at<=now then list[#list+1]=started.actor end
 end
 return list
end

function L:watchScenes(now)
 local api=self.api
 local current=api.sequences and api.sequences() or {}
 for key,entry in pairs(current)do
  if not self.seen[key] then self.seen[key]={at=now,actor=entry.actor or entry}end
 end
 for key in pairs(self.seen)do if not current[key] then self.seen[key]=nil end end
end

function L:hold(floor,rider,now)
 local api=self.api
 local frozen=api.freeze(floor.component)
 if not frozen then
  self.ignored[floor.key]=now+L.ignoreFor
  return
 end
 local name=api.name(floor.component)
 self.held={key=floor.key,component=floor.component,frozen=frozen,paused={},doors=floor.doors,
  since=now,at=copy(floor.at),name=name,rider=rider,moved=0,last=now,car=floor.car,started=floor.moving.since}
 api.log('Elevador: '..name..(floor.doors and ' con las puertas detenidas' or ' detenido')..' hasta que suba '..(rider==1 and 'P2' or 'P1'))
end

function L:letGo(h,now,reason)
 -- Letting the doors go still allows holding the cabin when it starts.
 if h.doors then h.car.doorsLet=true else self.ignored[h.key]=now+L.ignoreFor end
 self:release(reason)
end

function L:watchHeld(s,keys,now)
 local api,h=self.api,self.held
 local aboard
 if h.car then
  local first,second=self:inside(h.car,1,now),self:inside(h.car,2,now)
  aboard=first and second
 else aboard=keys[1]==h.key and keys[2]==h.key end
 if aboard then self:release('ambos jugadores a bordo');return false end
 local ok,at=pcall(api.at,h.component)
 if not ok or not at then self:release('el elevador ya no existe');return false end
 local p1,p2=api.place(s.first),api.place(s.second)
 if d2(p1,at)>L.far^2 and d2(p2,at)>L.far^2 then self:release('los jugadores se alejaron');return false end
 if d2(at,h.at)>move^2 then h.moved=h.moved+math.max(0,now-h.last) else h.moved=0 end
 h.at,h.last=copy(at),now
 if h.moved>=L.scenesAfter and not h.scenes then
  h.scenes=true
  for _,actor in ipairs(self:recentScenes(now,h.started))do
   if api.pause(actor)then h.paused[#h.paused+1]=actor end
  end
  if #h.paused>0 then api.log('Elevador: '..h.name..': '..#h.paused..' escena(s) en pausa')end
 end
 if h.moved>=L.levelAfter and not h.level then
  h.level=true
  if api.freezeLevel and api.freezeLevel(h.component,h.frozen)then api.log('Elevador: '..h.name..': lo mueve su nivel; nivel detenido')end
 end
 if h.moved>=L.stuck then self:letGo(h,now,'no se pudo detener');return false end
 h.storySince=s.auto and (h.storySince or now) or nil
 if h.storySince and now-h.storySince>=L.storyLimit then self:letGo(h,now,'la historia lleva a Six por otro lado');return false end
 if now-h.since>=(h.doors and L.doorLimit or L.limit)then self:letGo(h,now,'espera agotada');return false end
 return true
end

-- The clock runs during a pause: no wait may end because of it.
function L:resume(now)
 local gap=math.max(0,now-self.pausedAt)
 self.pausedAt=nil
 if self.held then self.held.since,self.held.last=self.held.since+gap,now end
 if self.coaxUntil then self.coaxUntil=self.coaxUntil+gap end
 for _,car in pairs(self.cars)do car.both,car.activeAt=nil,now end
end

-- s: now, first, second, paused; second is nil whenever the pair is not
-- playable. six: second is the story's Six; auto: her AI leads her;
-- ordered: the story has an order for her.
function L:update(s)
 local api=self.api
 if not s or not s.first or not s.second then self:reset('pareja no disponible');return false end
 local now=s.now
 if s.paused then self.pausedAt=self.pausedAt or now;return self.held~=nil end
 if self.pausedAt then self:resume(now)end
 if self.coaxUntil and (now>=self.coaxUntil or now<self.coaxUntil-L.lend)then self.coaxUntil=nil end
 self:watchScenes(now)
 local bases={api.base(s.first),api.base(s.second)}
 local keys={bases[1] and api.key(bases[1]),bases[2] and api.key(bases[2])}
 for i=1,2 do
  local r=self.riders[i]
  if not r or r.key~=keys[i] then
   local kind,actor
   if bases[i] and api.elevator then kind,actor=api.elevator(bases[i])end
   self.riders[i]={key=keys[i],since=now,kind=kind,actor=actor,car=actor and api.key(actor) or nil}
  end
 end
 self:follow(s.second,keys[2])
 if self.held then return self:watchHeld(s,keys,now)end
 if self:watchCars(s,now)then return true end
 return self:watchFloors(s,keys,bases,now)
end

-- Where the second player last walked outside an elevator, a few steps back.
function L:follow(second,key)
 local rider=self.riders[2]
 if not key or rider.kind=='car' then return end
 local ok,at=pcall(self.api.place,second)
 if not ok or not at then return end
 local trail=self.trail
 local last=trail[#trail]
 if last and d2(at,last)<50^2 then return end
 trail[#trail+1]=copy(at)
 if #trail>4 then table.remove(trail,1)end
end

function L:doorstep(at)
 local trail=self.trail
 for i=math.max(1,#trail-2),#trail do
  local gap=d2(trail[i],at)
  if gap>=80^2 and gap<=600^2 then return trail[i]end
 end
end

-- Floors of an elevator sublevel that are not an elevator actor. Any other
-- floor that travels by itself is only written down, never stopped.
function L:watchFloors(s,keys,bases,now)
 local api=self.api
 local live={}
 for i=1,2 do
  local key,component,rider=keys[i],bases[i],self.riders[i]
  if key and not live[key] and rider.kind~='car' and not api.pawnFloor(component)then
   live[key]=true
   local f=self.floors[key]
   local ok,at=pcall(api.at,component)
   if ok and at then
    at=copy(at)
    if not f then
     f={key=key,component=component,at=at,stillSince=now}
     self.floors[key]=f
    else
     f.component=component
     local moved=d2(at,f.at)>move^2
     if not moved then
      if f.moving then f.moving=nil;f.stillSince=now end
     elseif not f.moving then
      f.moving={since=now,from=f.at,rested=now-f.stillSince>=L.still,shared=keys[1]==key and keys[2]==key}
     end
     f.at=at
     local m=f.moving
     local other=i==1 and 2 or 1
     if m and m.rested and not m.shared and keys[other]~=key and not self:skips(key,now)then
      local dz=math.abs(at.Z-m.from.Z)
      local flat=math.sqrt((at.X-m.from.X)^2+(at.Y-m.from.Y)^2)
      if rider.since<=m.since and now-m.since>=L.steady-1e-6 and now-m.since<=L.window
        and dz>=L.rise and dz>=1.5*flat and not api.physics(component)then
       if rider.kind=='floor' and not s.auto then
        self:hold(f,i,now)
        if self.held then return true end
       else
        self.ignored[key]=now+L.ignoreFor
        if rider.kind~='floor' then api.log('Elevador: un suelo se mueve solo con '..(i==1 and 'P1' or 'P2')..' encima ('..api.name(component)..'); no parece un elevador y se deja')end
       end
      end
     end
    end
   end
  end
 end
 for key in pairs(self.floors)do if not live[key] then self.floors[key]=nil end end
 return false
end

-- Aboard: standing on it or on something it carries, or in the air right after.
function L:inside(car,i,now)
 local rider=self.riders[i]
 if rider.car==car.key then car.last[i]=now;return true end
 return not rider.key and car.last[i]~=nil and now-car.last[i]<L.hop
end

function L:car(actor,now)
 local api=self.api
 local key=api.key(actor)
 local car=self.cars[key]
 if not car then
  car={key=key,actor=actor,parts={},at={},last={},since=now,stillSince=now,activeAt=now,name=api.name(actor)}
  self.cars[key]=car
  local count=0
  for _,part in ipairs(api.parts(actor) or {})do car.parts[api.key(part)]=part;count=count+1 end
  api.log('Elevador: '..car.name..' encontrado ('..count..' piezas)')
 end
 return car
end

-- The part that travels up or down is the cabin; the ones that slide, its doors.
function L:motion(car)
 local api=self.api
 local cabin,best,door
 car.before={}
 for key,part in pairs(car.parts)do
  local ok,at=pcall(api.at,part)
  if ok and at then
   local last=car.at[key]
   car.before[key]=last
   if last then
    local dz=math.abs(at.Z-last.Z)
    local flat=math.sqrt((at.X-last.X)^2+(at.Y-last.Y)^2)
    if dz>move and dz>=flat then
     if not best or dz>best then cabin,best=part,dz end
    elseif flat>move then door=part end
   end
   car.at[key]=copy(at)
  end
 end
 -- Something that swings when a player bumps into it is not the elevator.
 if cabin and api.physics(cabin)then cabin=nil end
 if door and api.physics(door)then door=nil end
 return cabin,door
end

function L:watchCars(s,now)
 for i=1,2 do
  local rider=self.riders[i]
  if rider.kind=='car' then self:car(rider.actor,now)end
 end
 for key,car in pairs(self.cars)do
  local first,second=self:inside(car,1,now),self:inside(car,2,now)
  if not first and not second then self.cars[key]=nil -- the next ride starts from scratch
  elseif self:watchCar(s,car,first,second,now)then return true end
 end
 return false
end

function L:watchCar(s,car,first,second,now)
 local api=self.api
 local cabin,door=self:motion(car)
 local ride,doors=car.ride,nil
 if cabin then
  local key=api.key(cabin)
  if not ride then
   ride={since=now,part=cabin,z=car.before[key].Z,shared=first and second,
    rested=now-car.since>=L.boarded and now-(car.cabinAt or -L.still)>=L.still}
   car.ride=ride
  end
  car.cabinAt=now
 elseif ride and now-car.cabinAt>L.pause then ride=nil;car.ride=nil end
 if door and not car.doorAt and not cabin then doors=now-math.max(car.since,car.activeAt)>=L.still end
 car.doorAt=door and now or nil
 if cabin or door then car.activeAt=now end
 local travelled=ride and math.abs(car.at[api.key(ride.part)].Z-ride.z) or 0
 if travelled>=L.rode then car.rode=true end
 local starts=travelled>=L.start and ride.rested and not ride.shared and now-ride.since<=L.window
 local closes=doors and not car.rode and not car.doorsLet
 if first~=second and (starts or closes) and (not s.auto or car.coaxed)
   and not self:skips(car.key,now)then
  local part=starts and ride.part or door
  self:hold({key=car.key,component=part,at=car.at[api.key(part)],moving={since=starts and ride.since or now},
   car=car,doors=not starts},first and 1 or 2,now)
  if self.held then return true end
 end
 self:coax(s,car,first and second,now)
 return false
end

-- Both aboard and nothing has moved since: Six's order to walk in is stuck.
function L:coax(s,car,both,now)
 local api=self.api
 if not both or not s.six or car.rode or (api.busy and api.busy(s.first,s.second)) then car.both=nil;return end
 car.both=car.both or now
 local waited=now-math.max(car.both,car.activeAt)
 if waited<(s.ordered and L.ordered or L.patience)then return end
 if car.coaxed then
  if not car.reported and now-car.coaxed>L.lend then
   car.reported=true
   api.log('Elevador: '..car.name..' sigue sin arrancar con los dos dentro')
  end
  return
 end
 car.coaxed=now
 local ok,at=pcall(api.place,s.second)
 local out=ok and at and self:doorstep(at)
 api.log('Elevador: '..car.name..' no arranca con los dos dentro (orden de la historia: '..(s.ordered and 'pendiente' or 'ninguna')
  ..'); '..(out and 'Six sale y su IA la vuelve a meter' or 'no se sabe por dónde entró Six'))
 if out and api.coax(s.second,out,L.lend,now)then self.coaxUntil=now+L.lend end
end

return L
