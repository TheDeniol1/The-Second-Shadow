-- Cámara compartida, como la de Another Me (el mod de Little Nightmares): mira al punto medio
-- entre los dos y se abre poco a poco según lo lejos que estén. Trabaja encima de la cámara de
-- seguimiento del juego; en los planos fijos y en las escenas manda el juego.
-- También es el interruptor nativo de la pantalla dividida (syncSplit); las mitades las coloca
-- coop_screen.
local C={};C.__index=C
C.config={
 near=250,far=1400, -- distancia entre los dos (cm) a la que empieza y termina de abrirse
 open=.35, -- cuánto se abre solo por la distancia (0,35 = un 35 % más de escena)
 edgeFrom=.6,edgeTo=.95, -- cerca del borde se abre del todo aunque estén a poca distancia
 rate=4, -- suavidad de los movimientos: más alto, más rápido
 shift=600, -- lo más que se aparta de la cámara del juego (cm)
 reach=2200, -- más lejos que esto ya no caben juntos: vuelve con P1
}
-- Dinámica: solo sigue juntos a los dos mientras están cerca. Al alejarse, el encuadre deja de
-- estirarse, uno llega al borde y la pantalla se divide (coop_screen).
C.dynamicConfig=setmetatable({far=900,open=.15,edgeOpen=.15,shift=250},{__index=C.config})
-- Lente más abierta que admite el juego sin deformar: de 60 a 80 grados.
C.maxZoom=math.tan(math.rad(40))/math.tan(math.rad(30))-1
function C:settings() return self.dynamic and C.dynamicConfig or C.config end

function C.new(api,live,log)
 return setmetatable({api=api,live=live,log=log,amount=0},C)
end

function C:start(split)
 self.split=split
 if not self.api or not self.api.camera_tracks then return end
 if split and not self.api.split_camera_scan then return end
 local class=StaticFindObject('/Script/CameraSystemRuntime.DollhouseCameraActor')
 if not self.live(class) then return end
 local ok,err=pcall(self.api.shared_camera,split and 2 or 1,class:GetAddress())
 self.active=ok
 if not ok then self.log('Cámara compartida: '..tostring(err)) end
end

function C:clear()
 if self.amount>0 or self.shifted then
  self.api.camera_zoom(0,0,0)
  if self.api.camera_offset then self.api.camera_offset(0,0,0) end
 end
 self.amount,self.last=0,nil
 self.shiftRight,self.shiftUp,self.shifted=0,0,false
end

function C:stop()
 if self.api and self.api.camera_fill then self.api.camera_fill(0) end
 self.shiftRight,self.shiftUp,self.shifted=0,0,false
 if self.active then self.api.shared_camera(0) end
 self.active,self.track,self.blend=nil,nil,nil
 self.amount,self.last=0,nil
 self.split,self.splitScanAt,self.splitReady=nil,nil,nil
end

-- Dos vistas sin barras negras, y las transiciones de cada una siguen a su jugador.
function C:syncSplit(now,pc)
 if not self.split then self:start(true) end
 if not self.active then return end
 if self.api.camera_fill then self.api.camera_fill(1,0) end
 if self.splitScanAt and now>=self.splitScanAt and now-self.splitScanAt<.5 then return end
 self.splitScanAt=now
 self.blendClass=self.blendClass or StaticFindObject('/Script/CameraSystemRuntime.CameraBlendVolume')
 if not self.live(self.blendClass) then self.blendClass=nil;return end
 local count=self.api.split_camera_scan(pc:GetWorld():GetAddress(),self.blendClass:GetAddress())
 if count and count>0 and not self.splitReady then
  self.splitReady=true
  self.log('Transiciones de pantalla dividida: '..count..' camaras registradas')
 end
end

-- Ejes derecha y arriba de la vista que se está mostrando.
function C:axes(pc)
 local camera=pc and pc.PlayerCameraManager
 if not self.live(camera) then return end
 self.mathLib=self.mathLib or StaticFindObject('/Script/Engine.Default__KismetMathLibrary')
 if not self.live(self.mathLib) then self.mathLib=nil;return end
 local rotation=camera:GetCameraRotation()
 return self.mathLib:GetRightVector(rotation),self.mathLib:GetUpVector(rotation)
end

-- Del centro de la vista (P1) al punto medio entre los dos, en el plano de la cámara.
function C:shiftTarget(view,pc)
 local right,up=self:axes(pc)
 if not right then return 0,0 end
 local limit=self:settings().shift
 local a,b=view.firstLocation,view.secondLocation
 local half={X=(b.X-a.X)/2,Y=(b.Y-a.Y)/2,Z=(b.Z-a.Z)/2}
 local function along(axis)
  local v=half.X*axis.X+half.Y*axis.Y+half.Z*axis.Z
  return math.max(-limit,math.min(limit,v))
 end
 return along(right),along(up),right,up
end

local function smooth(t) t=math.max(0,math.min(1,t));return t*t*(3-2*t) end
-- Cuánto abrir la lente para esa distancia (cm) y ese punto de la pantalla (1 = borde).
function C.zoomTarget(distance,edge,cfg)
 cfg=cfg or C.config
 return math.max(cfg.open*smooth((distance-cfg.near)/(cfg.far-cfg.near)),
  (cfg.edgeOpen or C.maxZoom)*smooth((edge-cfg.edgeFrom)/(cfg.edgeTo-cfg.edgeFrom)))
end

function C:frame(now,view,pc)
 local cfg=self:settings()
 local track,applied,blend=self.api.camera_tracks()
 -- Un plano fijo o una escena: la cámara es la del juego.
 if not track then self:clear();return end
 -- Un corte a otra cámara de seguimiento empieza de cero; entre cámaras vecinas se conserva.
 if track~=self.track or blend~=self.blend then
  local function known(address) return address~=nil and (address==self.track or address==self.blend) end
  if not (known(track) or known(blend)) then self:clear() end
  self.track,self.blend=track,blend
 end
 local dt=self.last and math.max(0,math.min(.1,now-self.last)) or 0
 self.last=now
 local zoom,goalRight,goalUp,right,up=0,0,0
 if view and view.edge then
  local a,b=view.firstLocation,view.secondLocation
  local distance=math.sqrt((b.X-a.X)^2+(b.Y-a.Y)^2+(b.Z-a.Z)^2)
  if distance<=cfg.reach then
   -- El borde se mide como si la lente no estuviera abierta: abrirla no puede cerrarla.
   zoom=C.zoomTarget(distance,view.edge*(1+applied/10000),cfg)
   if self.api.camera_offset then goalRight,goalUp,right,up=self:shiftTarget(view,pc) end
  end
 end
 local share=1-math.exp(-dt*cfg.rate)
 local function ease(value,goal,still)
  value=value+(goal-value)*share
  return goal==0 and math.abs(value)<still and 0 or value
 end
 local amount=ease(self.amount,zoom,.002)
 self.shiftRight,self.shiftUp=ease(self.shiftRight or 0,goalRight,.5),ease(self.shiftUp or 0,goalUp,.5)
 if (self.shiftRight~=0 or self.shiftUp~=0) and not right then right,up=self:axes(pc) end
 local moved=right~=nil and (self.shiftRight~=0 or self.shiftUp~=0)
 if amount==0 and self.amount==0 and not moved and not self.shifted then return end
 self.api.camera_zoom(amount,track,blend or 0)
 self.amount=amount
 if moved then
  local r,u=self.shiftRight,self.shiftUp
  self.world={right.X*r+up.X*u,right.Y*r+up.Y*u,right.Z*r+up.Z*u}
  self.api.camera_offset(self.world[1],self.world[2],self.world[3])
 elseif self.shifted then self.api.camera_offset(0,0,0) end
 self.shifted=moved
end

function C:update(now,view,pc)
 if not self.active or self.split or self.failed then return end
 local ok,err=pcall(self.frame,self,now,view,pc)
 if not ok then
  self:clear()
  self.failed=true
  self.log('Cámara compartida: '..tostring(err))
 end
end

return C
