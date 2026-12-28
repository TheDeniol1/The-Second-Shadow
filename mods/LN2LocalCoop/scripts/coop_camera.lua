-- Cámara compartida, como la de Another Me (el mod de Little Nightmares): la cámara del juego
-- sigue el punto medio entre los dos en lugar de seguir a P1, con sus propios raíles, límites y
-- suavidad, y la lente se abre poco a poco según lo lejos que estén. El punto no sale de la zona
-- del plano en el que está P1. En las escenas manda el juego.
-- También es el interruptor nativo de la pantalla dividida (syncSplit); las mitades las coloca
-- coop_screen.
local C={};C.__index=C
C.config={
 weight=.5, -- 0,5 = el punto medio exacto
 near=250,far=1400, -- distancia entre los dos (cm) a la que empieza y termina de abrirse
 open=.35, -- cuánto se abre (0,35 = un 35 % más de escena)
 release=2200, -- más lejos que esto ya no caben juntos: vuelve con P1
 rate=4, -- suavidad: más alto, más rápido
 limit=1100, -- lo más que se aparta el punto de P1 (cm)
}
-- Dinámica: solo sigue juntos a los dos mientras están cerca. Al alejarse, el encuadre deja de
-- estirarse, uno llega al borde y la pantalla se divide (coop_screen).
C.dynamicConfig=setmetatable({far=900,open=.15,limit=250},{__index=C.config})
C.reportEvery,C.reports=20,6 -- medidas para el registro
function C:settings() return self.dynamic and C.dynamicConfig or C.config end

function C.new(api,live,log)
 return setmetatable({api=api,live=live,log=log,amount=0,weight=0},C)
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

-- Un plano fijo, un corte o una escena: la lente del juego, ya.
function C:clearZoom()
 if self.amount>0 then self.api.camera_zoom(0,0,0) end
 self.amount=0
end

function C:stop()
 if self.api and self.api.camera_fill then self.api.camera_fill(0) end
 if self.active then self.api.shared_camera(0) end
 self.active,self.track,self.blend=nil,nil,nil
 self.amount,self.weight,self.last,self.sent=0,0,nil,nil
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
 -- Las cámaras secundarias de un plano (si el nivel las tiene) también guardan hacia dónde van.
 local extra=StaticFindObject('/Script/CameraSystemRuntime.DollhouseAdditionalCamera')
 local count=self.api.split_camera_scan(pc:GetWorld():GetAddress(),self.blendClass:GetAddress(),
  self.live(extra) and extra:GetAddress() or 0)
 if count and count>0 and not self.splitReady then
  self.splitReady=true
  self.log('Transiciones de pantalla dividida: '..count..' camaras registradas')
 end
end

-- Cuánto abrir la lente para esa distancia (cm).
function C.zoomTarget(distance,cfg)
 return cfg.open*math.max(0,math.min(1,(distance-cfg.near)/(cfg.far-cfg.near)))
end
function C:frame(now,view)
 local cfg=self:settings()
 local dt=self.last and math.max(0,math.min(.1,now-self.last)) or 0
 self.last=now
 local a,b,zoom,weight=view and view.firstLocation,view and view.secondLocation,0,0
 local distance=a and b and math.sqrt((b.X-a.X)^2+(b.Y-a.Y)^2+(b.Z-a.Z)^2)
 if distance and distance<=cfg.release then zoom,weight=C.zoomTarget(distance,cfg),cfg.weight end
 local share=1-math.exp(-dt*cfg.rate)
 local function ease(value,goal,still)
  value=value+(goal-value)*share
  return goal==0 and value<still and 0 or value
 end
 -- Sin P2 a la vista, el punto vuelve a P1 desde el último sitio conocido.
 self.weight=ease(self.weight,weight,.002)
 if distance then self.sent={a.X,a.Y,a.Z,b.X,b.Y,b.Z} end
 if self.sent then self.fed=self.api.camera_focus(self.weight,cfg.limit,table.unpack(self.sent)) end
 if not distance and self.weight==0 then self.sent=nil end
 local track,_,blend=self.api.camera_tracks()
 if not track then self:clearZoom();return end
 -- Un corte a otra cámara de seguimiento empieza de cero; entre cámaras vecinas se conserva.
 if track~=self.track or blend~=self.blend then
  local function known(address) return address~=nil and (address==self.track or address==self.blend) end
  if not (known(track) or known(blend)) then self:clearZoom() end
  self.track,self.blend=track,blend
 end
 local amount=ease(self.amount,zoom,.002)
 if amount~=0 or self.amount~=0 then self.api.camera_zoom(amount,track,blend or 0) end
 self.amount=amount
 return distance
end

-- Para el registro: dónde queda cada uno en la pantalla cuando el encuadre ya se ha asentado.
function C:report(now,view,pc,distance)
 if not (distance and distance>300 and self.weight>.45 and self.screen and pc) then self.steady=nil;return end
 self.steady=self.steady or now
 self.reported=self.reported or 0
 if now-self.steady<1.5 or self.reported>=C.reports or (self.reportAt and now-self.reportAt<C.reportEvery) then return end
 self.reported,self.reportAt=self.reported+1,now
 local function at(location)
  local point=self.screen:project(pc.PlayerCameraManager,{K2_GetActorLocation=function()return location end},16/9)
  return point and string.format('%.2f, %.2f',point.x,point.y) or 'detrás'
 end
 self.log(string.format('Cámara compartida: separados %.0f cm, el foco va %s cm hacia P2, lente +%.0f %%; en pantalla P1 (%s) y P2 (%s)',
  distance,tostring(self.fed),self.amount*100,at(view.firstLocation),at(view.secondLocation)))
end

-- frozen: en pausa o con el menú abierto el encuadre se queda como estaba.
function C:update(now,view,pc,frozen)
 if not self.active or self.split or self.failed then return end
 local ok,err=pcall(function()
  if frozen then
   self.last=nil
   if self.sent then self.api.camera_focus(self.weight,self:settings().limit,table.unpack(self.sent)) end
   return
  end
  self:report(now,view,pc,self:frame(now,view))
 end)
 if not ok then
  self.failed=true
  pcall(self.stop,self)
  self.log('Cámara compartida: '..tostring(err))
 end
end

return C
