-- Los dos Monos no pueden ocupar el mismo sitio, como Mono y Six en la historia.
-- Cada cápsula pasa a bloquear el tipo de objeto de la otra y el movimiento del propio
-- juego las detiene. Un choque solo bloquea si los dos lados bloquean.
--
-- Nunca se encajan: si se pisan (aparición, teletransporte, una escena que los coloca
-- juntos) recuperan la respuesta del juego y vuelven a chocar cuando ya hay hueco.
local C={};C.__index=C
C.BLOCK=2
C.margin=4 -- cm que tienen que pisarse para soltarlos
C.gap=6 -- cm de hueco para volver a chocar
C.jump=150 -- cm en un paso: lo ha colocado el juego o el mod
C.grace=1 -- segundos sin chocar después de una colocación así
function C.new(api)return setmetatable({api=api,entries={},last={},graceUntil=-1},C)end

function C:entry(role,pawn)
 local api=self.api
 local entry=self.entries[role]
 if entry and api.same(entry.pawn,pawn) and api.live(entry.capsule) then return entry end
 local capsule=pawn.CapsuleComponent
 if not api.live(capsule) then return end
 entry={pawn=pawn,capsule=capsule,kind=capsule:GetCollisionObjectType()}
 self.entries[role],self.last[role],self.blocking=entry,nil,false
 return entry
end
function C:release()
 self.blocking=false
 for _,entry in pairs(self.entries) do
  if entry.original~=nil then
   if self.api.live(entry.capsule) then entry.capsule:SetCollisionResponseToChannel(entry.channel,entry.original) end
   entry.original,entry.channel=nil,nil
  end
 end
end
function C:reset()
 local ok,err=pcall(self.release,self)
 self.entries,self.last,self.graceUntil,self.blocking={},{},-1,false
 if not ok then self.api.log('Choque entre jugadores: '..tostring(err)) end
end
local function block(entry,channel)
 if entry.original~=nil then return end
 entry.original,entry.channel=entry.capsule:GetCollisionResponseToChannel(channel),channel
 entry.capsule:SetCollisionResponseToChannel(channel,C.BLOCK)
end
function C:near(a,b,p,q,extra)
 local x,y=p.X-q.X,p.Y-q.Y
 local radius=a.capsule:GetScaledCapsuleRadius()+b.capsule:GetScaledCapsuleRadius()+extra
 local height=a.capsule:GetScaledCapsuleHalfHeight()+b.capsule:GetScaledCapsuleHalfHeight()+extra
 return x*x+y*y<radius*radius and math.abs(p.Z-q.Z)<height
end
function C:location(role,pawn,now)
 local at,before=pawn:K2_GetActorLocation(),self.last[role]
 self.last[role]={X=at.X,Y=at.Y,Z=at.Z}
 if before and math.abs(at.X-before.X)+math.abs(at.Y-before.Y)+math.abs(at.Z-before.Z)>C.jump then
  self.graceUntil=now+C.grace
 end
 return at
end
-- first y second son los dos Monos vivos y con control; nil si ahora no deben chocar.
function C:update(first,second,now)
 local api=self.api
 if self.failed or not (first and second and api.live(first) and api.live(second)) then
  if self.blocking then self:release() end
  self.last={}
  return
 end
 local a,b=self:entry(1,first),self:entry(2,second)
 if not (a and b) then if self.blocking then self:release() end;return end
 -- El reloj del juego vuelve a cero al cargar.
 if self.graceUntil>now+C.grace then self.graceUntil=now end
 local p,q=self:location(1,first,now),self:location(2,second,now)
 local free=now>=self.graceUntil and not self:near(a,b,p,q,self.blocking and -C.margin or C.gap)
 if free and not self.blocking then
  block(a,b.kind);block(b,a.kind)
  self.blocking=true
  if not self.logged then
   self.logged=true
   api.log(string.format('Choque entre jugadores: activo (tipos %s y %s, respuesta del juego %s y %s)',
    tostring(a.kind),tostring(b.kind),tostring(a.original),tostring(b.original)))
  end
 elseif not free and self.blocking then self:release() end
end
function C:tick(first,second,now)
 local ok,err=pcall(self.update,self,first,second,now)
 if not ok then self:reset();self.failed=true;self.api.log('Choque entre jugadores, se apaga: '..tostring(err)) end
end
return C
