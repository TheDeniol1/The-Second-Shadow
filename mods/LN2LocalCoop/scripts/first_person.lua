-- Primera persona experimental para P2 en pantalla dividida.
-- Coloca la cámara de P2 en la cabeza de su Mono; la palanca derecha (o las teclas de apuntar)
-- gira la mirada y P2 se mueve hacia donde mira. Solo es un prototipo para ver cómo se ve.
local FP={};FP.__index=FP

local headBone='skinned_c_head_bn'
FP.minFov,FP.maxFov,FP.defaultFov,FP.fovStep=60,120,85,5
local yawSpeed,pitchSpeed=140,90 -- grados por segundo con la palanca a fondo
local maxPitch=70
local forward,up=6,3 -- separa un poco la cámara de la cara para no ver por dentro de la cabeza
-- Con los brazos visibles el cuerpo no se oculta: la cámara va más adelantada para dejar la
-- cabeza detrás de ella y no ver el pelo ni la capucha.
local armsForward,armsUp=16,0
local follow=18 -- suavizado de la posición de la cabeza

function FP.new(api,live,log)
 return setmetatable({api=api,live=live,log=log,fov=FP.defaultFov,arms=false},FP)
end

-- Preferencias guardadas (fp.on, fp.fov, fp.arms en preferences.ini).
function FP:load(saved)
 saved='\n'..saved..'\n'
 self.enabled=saved:match('\nfp%.on=1\r?\n')~=nil
 self.arms=saved:match('\nfp%.arms=1\r?\n')~=nil
 self.fov=math.max(FP.minFov,math.min(FP.maxFov,tonumber(saved:match('\nfp%.fov=(%d+)\r?\n')) or FP.defaultFov))
end
function FP:serialize()
 return 'fp.on='..(self.enabled and '1' or '0')..'\nfp.fov='..self.fov..'\nfp.arms='..(self.arms and '1' or '0')..'\n'
end
-- Izquierda / derecha en el menú: sin dar la vuelta. Con la tecla 2: da la vuelta.
function FP:adjustFov(step,wrap)
 local fov=self.fov+step*FP.fovStep
 if wrap and fov>FP.maxFov then fov=FP.minFov end
 self.fov=math.max(FP.minFov,math.min(FP.maxFov,fov))
end
-- Filas del submenú: 1 Activar, 2 Campo de visión, 3 Ver brazos.
function FP:option(index)
 if not self:available() then return false end
 if index==1 then self.enabled=not self.enabled
 elseif index==2 then self:adjustFov(1,true)
 elseif index==3 then self.arms=not self.arms;self:hideBody(nil,false)
 else return false end
 return true
end

function FP:available()
 return self.api and self.api.first_person~=nil
end

function FP:head(pawn)
 local mesh=pawn.Mesh
 if not self.live(mesh) then return end
 if self.hasBone==nil then
  self.hasBone=mesh:DoesSocketExist(FName(headBone))
  if not self.hasBone then self.log('Primera persona: no se encontró el hueso de la cabeza; se usa la cápsula') end
 end
 if self.hasBone then
  local v=mesh:GetSocketLocation(FName(headBone))
  return {X=v.X,Y=v.Y,Z=v.Z}
 end
 local v=pawn:K2_GetActorLocation()
 return {X=v.X,Y=v.Y,Z=v.Z+40}
end

-- Oculta a P2 (y lo que lleva enganchado, como el sombrero) solo en la vista de P2: la lista
-- HiddenActors es de cada controlador, así que P1 lo sigue viendo en su mitad.
-- Si no se puede ampliar la lista, se oculta la cabeza en las dos vistas como último recurso.
function FP:actors(pawn)
 local list={pawn}
 pcall(function()
  local out={}
  pawn:GetAttachedActors(out)
  for _,actor in ipairs(out)do
   local a=actor.get and actor:get() or actor
   if self.live(a) then list[#list+1]=a end
  end
 end)
 return list
end

-- Una vez por partida: lista las piezas visibles de P2 en el log, para saber si la cabeza
-- es una pieza aparte que se pueda ocultar sola.
function FP:describe(pawn)
 if self.described then return end
 self.described=true
 pcall(function()
  local class=StaticFindObject('/Script/Engine.PrimitiveComponent')
  local names={}
  for _,c in ipairs(pawn:K2_GetComponentsByClass(class) or {})do
   local comp=c.get and c:get() or c
   if self.live(comp) then names[#names+1]=comp:GetFName():ToString() end
  end
  self.log('Primera persona: piezas de P2: '..table.concat(names,', '))
 end)
end

function FP:hideBody(pawn,hidden,pc)
 if hidden then
  if self.hidden==pawn:GetAddress() and self.hiddenPc==pc and self.hiddenArms==self.arms then return end
  self:hideBody(nil,false)
  self:describe(pawn)
  local actors=self:actors(pawn)
  if self.arms then table.remove(actors,1) end
  local ok=self.live(pc) and pcall(function()
   local array=pc.HiddenActors
   local before=array:GetArrayNum()
   for _,actor in ipairs(actors)do array[array:GetArrayNum()+1]=actor end
   assert(#actors==0 or array:GetArrayNum()>before)
  end)
  if ok then
   self.mode='list'
   self.log(self.arms and 'Primera persona: brazos visibles, ocultos solo los accesorios de P2'
    or 'Primera persona: P2 oculto solo en su vista')
  else
   self.mode='bone'
   pcall(function()pawn.Mesh:HideBoneByName(FName(headBone),0)end)
   self.log('Primera persona: no se pudo usar la lista de ocultos; se oculta la cabeza en las dos vistas')
  end
  self.hidden,self.hiddenPawn,self.hiddenPc,self.hiddenArms=pawn:GetAddress(),pawn,pc,self.arms
 elseif self.hidden then
  local p,c=self.hiddenPawn,self.hiddenPc
  if self.mode=='list' and self.live(c) then pcall(function()c.HiddenActors:Empty()end) end
  if self.mode=='bone' and self.live(p) and p:GetAddress()==self.hidden then
   pcall(function()p.Mesh:UnHideBoneByName(FName(headBone))end)
  end
  self.hidden,self.hiddenPawn,self.hiddenPc,self.mode,self.hiddenArms=nil,nil,nil,nil,nil
 end
end

-- Apaga la primera persona y vuelve a la cámara normal.
function FP:stop()
 if self.on and self:available() then pcall(self.api.first_person,1) end
 self:hideBody(nil,false)
 self.on,self.pos,self.yaw,self.pitch,self.last=nil,nil,nil,nil,nil
end

-- Llamar cada fotograma. active: pantalla dividida en juego y P2 controla a su Mono.
-- Devuelve el giro (yaw) de la mirada para mover a P2, o nil si no está activa.
function FP:update(now,active,pawn,aimX,aimY,pc)
 if not (self.enabled and active and self:available() and self.live(pawn)) then
  if self.on or self.hidden then self:stop() end
  return
 end
 local head=self:head(pawn)
 if not head then self:stop();return end
 local dt=self.last and math.max(0,math.min(.05,now-self.last)) or 0
 self.last=now
 if not self.yaw then
  self.yaw=pawn:K2_GetActorRotation().Yaw
  self.pitch=-5
  self.log('Primera persona de P2: activada (experimental)')
 end
 self.yaw=(self.yaw+(aimX or 0)*yawSpeed*dt)%360
 self.pitch=math.max(-maxPitch,math.min(maxPitch,self.pitch+(aimY or 0)*pitchSpeed*dt))
 if not self.pos then
  self.pos=head
 else
  local k=dt>0 and 1-math.exp(-dt*follow) or 1
  self.pos={X=self.pos.X+(head.X-self.pos.X)*k,Y=self.pos.Y+(head.Y-self.pos.Y)*k,Z=self.pos.Z+(head.Z-self.pos.Z)*k}
  -- Teletransporte o vuelta al punto de control: no arrastrar la cámara por el nivel.
  local dx,dy,dz=head.X-self.pos.X,head.Y-self.pos.Y,head.Z-self.pos.Z
  if dx*dx+dy*dy+dz*dz>300*300 then self.pos=head end
 end
 local r=math.rad(self.yaw)
 local ahead,lift=self.arms and armsForward or forward,self.arms and armsUp or up
 local x=self.pos.X+math.cos(r)*ahead
 local y=self.pos.Y+math.sin(r)*ahead
 local z=self.pos.Z+lift
 local ok,err=pcall(self.api.first_person,1,x,y,z,self.pitch,self.yaw,0,self.fov)
 if not ok then
  self.log('Primera persona: '..tostring(err))
  self.enabled=false;self:stop();return
 end
 self.on=true
 self:hideBody(pawn,true,pc)
 return self.yaw
end

return FP
