-- Elevators that start by themselves under one player wait for the other.
-- A floor counts as an elevator when it was still, a player was standing on it,
-- and it then travels steadily up or down. The floor's actor (and any scene that
-- started with it) is paused until both players stand on the same floor.
local L={};L.__index=L
L.still=.4       -- seconds the floor rested before it started
L.steady=.15     -- seconds of travel before it counts as a ride
L.rise=5         -- vertical units travelled before it counts as a ride
L.far=4000       -- both players this far away release a held floor
L.stuck=1        -- seconds a held floor may keep moving before giving up
L.window=1       -- only a floor that just started is held, never one mid-ride
L.ignoreFor=30   -- seconds a floor that could not be held is left alone
L.notice='Esperando al otro jugador en el elevador'

local function copy(v)return {X=v.X,Y=v.Y,Z=v.Z}end
local function d2(a,b)return (a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2 end

function L.new(api)
 return setmetatable({api=api,floors={},seen={},ignored={},riders={}},L)
end

function L:noticeText()
 return self.held and L.notice or nil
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
 self.floors,self.seen,self.riders={}, {}, {}
end

-- Scenes that began shortly before the floor started may be what drives it.
function L:recentScenes(now,since)
 local list={}
 for key,started in pairs(self.seen)do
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
 local paused={}
 for _,actor in ipairs(self:recentScenes(now,floor.moving.since))do
  if api.pause(actor)then paused[#paused+1]=actor end
 end
 local name=api.name(floor.component)
 self.held={key=floor.key,component=floor.component,frozen=frozen,paused=paused,
  since=now,at=copy(floor.at),name=name,rider=rider,moved=0,last=now}
 local scenes=#paused>0 and (' y '..#paused..' escena(s)') or ''
 api.log('Elevador: '..name..' detenido'..scenes..' hasta que suba '..(rider==1 and 'P2' or 'P1'))
end

-- s: now, first, second, paused. first/second are nil whenever the pair is not playable.
function L:update(s)
 local api=self.api
 if not s or not s.first or not s.second then self:reset('pareja no disponible');return false end
 if s.paused then return self.held~=nil end
 local now=s.now
 self:watchScenes(now)
 local bases={api.base(s.first),api.base(s.second)}
 local keys={bases[1] and api.key(bases[1]),bases[2] and api.key(bases[2])}
 for i=1,2 do
  local r=self.riders[i]
  if not r or r.key~=keys[i] then self.riders[i]={key=keys[i],since=now}end
 end
 local h=self.held
 if h then
  if keys[1]==h.key and keys[2]==h.key then self:release('ambos jugadores a bordo');return false end
  local ok,at=pcall(api.at,h.component)
  if not ok or not at then self:release('el elevador ya no existe');return false end
  local p1,p2=api.at(s.first),api.at(s.second)
  if d2(p1,at)>L.far^2 and d2(p2,at)>L.far^2 then self:release('los jugadores se alejaron');return false end
  -- A floor that keeps moving is driven by something that cannot be paused.
  if d2(at,h.at)>1 then h.moved=h.moved+math.max(0,now-h.last) else h.moved=0 end
  h.at,h.last=copy(at),now
  if h.moved>=L.stuck then
   self.ignored[h.key]=now+L.ignoreFor
   self:release('no se pudo detener')
  end
  return self.held~=nil
 end
 local live={}
 for i=1,2 do
  local key,component=keys[i],bases[i]
  if key and not live[key] and not api.pawnFloor(component) then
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
     local moved=d2(at,f.at)>.04
     if not moved then
      if f.moving then f.moving=nil;f.stillSince=now end
     elseif not f.moving then
      f.moving={since=now,from=f.at,rested=now-f.stillSince>=L.still,shared=keys[1]==key and keys[2]==key}
     end
     f.at=at
     local m=f.moving
     local other=i==1 and 2 or 1
     if m and m.rested and not m.shared and keys[other]~=key and not (self.ignored[key] and now<self.ignored[key]) then
      local dz=math.abs(at.Z-m.from.Z)
      local flat=math.sqrt((at.X-m.from.X)^2+(at.Y-m.from.Y)^2)
      local boarded=self.riders[i].since<=m.since
      if boarded and now-m.since>=L.steady-1e-6 and now-m.since<=L.window and dz>=L.rise and dz>=1.5*flat and not api.physics(component) then
       self:hold(f,i,now)
       if self.held then return true end
      end
     end
    end
   end
  end
 end
 for key in pairs(self.floors)do if not live[key] then self.floors[key]=nil end end
 return false
end

return L
