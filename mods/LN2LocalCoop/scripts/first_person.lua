-- Primera persona experimental para P2 en pantalla dividida.
-- Coloca la cámara de P2 en la cabeza de su Mono; la palanca derecha (o las teclas de apuntar)
-- gira la mirada y P2 se mueve hacia donde mira. Solo es un prototipo para ver cómo se ve.
local FP={};FP.__index=FP

local headBone='skinned_c_head_bn'
local fov=85
local yawSpeed,pitchSpeed=140,90 -- grados por segundo con la palanca a fondo
local maxPitch=70
local forward,up=6,3 -- separa un poco la cámara de la cara para no ver por dentro de la cabeza
local follow=18 -- suavizado de la posición de la cabeza

function FP.new(api,live,log)
 return setmetatable({api=api,live=live,log=log},FP)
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

function FP:hideBody(pawn,hidden)
 if hidden then
  if self.hidden==pawn:GetAddress() then return end
  pcall(function()pawn.Mesh:SetOwnerNoSee(true)end)
  self.hidden,self.hiddenPawn=pawn:GetAddress(),pawn
 elseif self.hidden then
  local p=self.hiddenPawn
  if self.live(p) and p:GetAddress()==self.hidden then pcall(function()p.Mesh:SetOwnerNoSee(false)end) end
  self.hidden,self.hiddenPawn=nil,nil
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
function FP:update(now,active,pawn,aimX,aimY)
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
 local x=self.pos.X+math.cos(r)*forward
 local y=self.pos.Y+math.sin(r)*forward
 local z=self.pos.Z+up
 local ok,err=pcall(self.api.first_person,1,x,y,z,self.pitch,self.yaw,0,fov)
 if not ok then
  self.log('Primera persona: '..tostring(err))
  self.enabled=false;self:stop();return
 end
 self.on=true
 self:hideBody(pawn,true)
 return self.yaw
end

return FP
