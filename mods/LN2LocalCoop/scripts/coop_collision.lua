-- Los dos Monos no pueden ocupar el mismo sitio, como Mono y Six en la historia.
-- Dos barreras a la vez:
--  * Cada cápsula bloquea el tipo de objeto de la otra. El juego cambia el perfil de choque
--    de la cápsula en muchos movimientos y borra esa respuesta: aquí se vuelve a poner.
--  * Si aun así se acercan más de la cuenta, el que se mueve retrocede con un barrido, que
--    respeta las paredes. Al que está quieto nadie lo empuja.
-- Colocados juntos (aparición, teletransporte, una escena) se separan poco a poco.
local C={};C.__index=C
C.BLOCK=2
C.body=5 -- cm de más alrededor de las cápsulas: el cuerpo y la bolsa sobresalen
C.deep=14 -- cm pisados desde los que el bloqueo los dejaría encajados
C.speed=260 -- cm/s con los que se separan
C.jump=150 -- cm en un paso: lo ha colocado el juego o el mod
C.grace=1 -- segundos sin chocar después de una colocación así
C.FREE={[1]=true,[3]=true} -- andando o cayendo; en escaleras y cornisas se dejan pasar
function C.new(api)return setmetatable({api=api,entries={},last={},graceUntil=-1,resets=0,pushes=0},C)end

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
 self:report()
 self.entries,self.last,self.graceUntil,self.blocking={},{},-1,false
 if not ok then self.api.log('Choque entre jugadores: '..tostring(err)) end
end
-- Resumen para saber, con el registro de una partida, cuál de las dos barreras actúa.
function C:report()
 if self.resets+self.pushes==0 then return end
 self.api.log(string.format('Choque entre jugadores: el juego quitó el bloqueo %d veces; %d separaciones, la mayor de %.0f cm',
  self.resets,self.pushes,self.deepest or 0))
 self.resets,self.pushes,self.deepest=0,0,0
end
function C:block(entry,channel)
 local now=entry.capsule:GetCollisionResponseToChannel(channel)
 if now==C.BLOCK then return end
 if entry.original==nil then entry.original,entry.channel=now,channel
 else self.resets=self.resets+1 end
 entry.capsule:SetCollisionResponseToChannel(channel,C.BLOCK)
end
function C:location(role,pawn,now)
 local at,before=pawn:K2_GetActorLocation(),self.last[role]
 self.last[role]={X=at.X,Y=at.Y,Z=at.Z}
 if before and math.abs(at.X-before.X)+math.abs(at.Y-before.Y)+math.abs(at.Z-before.Z)>C.jump then
  self.graceUntil=now+C.grace
 end
 return at
end
local function speed(pawn)
 local v=pawn:GetVelocity()
 return math.sqrt(v.X*v.X+v.Y*v.Y)
end
-- Parte de la separación que le toca al primero: la del que se mueve.
function C.share(a,b)
 if a<8 and b<8 then return .5 end
 return a/(a+b)
end
function C:push(role,entry,at,x,y,distance)
 if distance<=.05 then return end
 entry.pawn:K2_SetActorLocation({X=at.X+x*distance,Y=at.Y+y*distance,Z=at.Z},true,{},false)
 local last=self.last[role]
 last.X,last.Y=last.X+x*distance,last.Y+y*distance
end
function C:free(entry)
 local movement=entry.pawn.CharacterMovement
 return self.api.live(movement) and C.FREE[movement.MovementMode]==true
end
-- first y second son los dos Monos vivos y con control; nil si ahora no deben chocar.
function C:update(first,second,now)
 local api=self.api
 if self.failed or not (first and second and api.live(first) and api.live(second)) then
  if self.blocking then self:release() end
  self.last,self.at={},nil
  return
 end
 local a,b=self:entry(1,first),self:entry(2,second)
 if not (a and b) then if self.blocking then self:release() end;return end
 -- El reloj del juego vuelve a cero al cargar.
 if self.graceUntil>now+C.grace then self.graceUntil=now end
 local step=math.max(0,math.min(.05,now-(self.at or now)))
 self.at=now
 local p,q=self:location(1,first,now),self:location(2,second,now)
 if now<self.graceUntil or not (self:free(a) and self:free(b)) then
  if self.blocking then self:release() end
  return
 end
 local x,y=p.X-q.X,p.Y-q.Y
 local flat=math.sqrt(x*x+y*y)
 local radii=a.capsule:GetScaledCapsuleRadius()+b.capsule:GetScaledCapsuleRadius()
 local height=a.capsule:GetScaledCapsuleHalfHeight()+b.capsule:GetScaledCapsuleHalfHeight()
 -- Uno encima del otro no es pisarse: ahí basta con el bloqueo.
 local level=math.abs(p.Z-q.Z)<height*.75
 local inside=level and radii-flat or -1
 if inside>C.deep then
  if self.blocking then self:release() end
 else
  self:block(a,b.kind);self:block(b,a.kind)
  self.blocking=true
  if not self.logged then
   self.logged=true
   api.log(string.format('Choque entre jugadores: activo (tipos %s y %s, respuesta del juego %s y %s, radios %.0f cm en total)',
    tostring(a.kind),tostring(b.kind),tostring(a.original),tostring(b.original),radii))
  end
 end
 local missing=level and radii+C.body-flat or 0
 if missing<=.5 or step<=0 then return end
 -- Justo en el mismo punto no hay dirección: uno a cada lado.
 if flat<1 then x,y,flat=1,0,1 end
 x,y=x/flat,y/flat
 local distance=math.min(missing,C.speed*step)
 local part=C.share(speed(first),speed(second))
 self:push(1,a,p,x,y,distance*part)
 self:push(2,b,q,-x,-y,distance*(1-part))
 self.pushes,self.deepest=self.pushes+1,math.max(self.deepest or 0,inside)
end
function C:tick(first,second,now)
 local ok,err=pcall(self.update,self,first,second,now)
 if not ok then self:reset();self.failed=true;self.api.log('Choque entre jugadores, se apaga: '..tostring(err)) end
end
return C
