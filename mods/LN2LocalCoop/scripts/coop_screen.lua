-- La pantalla dividida, adaptada de la de Another Me (el mod de Little Nightmares).
-- Dinámica: los dos comparten la cámara mientras caben en ella; cuando uno se sale, la pantalla
-- se divide sola y vuelve a unirse al reunirse. La línea entra y sale animada, en vertical o en
-- horizontal según cómo se separaron, y cada jugador queda en el lado donde estaba.
-- Dividida: las mismas dos mitades, siempre puestas. En las dos, cada mitad conserva el tamaño
-- de los personajes y gira un poco hacia el suyo.
local S={};S.__index=S
S.config={
 splitEdge=.9, -- compartida: se divide si un jugador pasa de aquí (1 = borde) o queda detrás
 splitDelay=.2, -- segundos fuera antes de dividir (un cambio de plano no cuenta)
 together=.35, -- muy juntos en pantalla: aunque estén en el borde, no se divide
 mergeEdge=.6, -- dividida: se une si los dos caben dentro de esto en la pantalla completa de P1
 minGap=1.5, -- segundos mínimos entre dividir y unir
 animTime=.45, -- lo que tarda la línea en entrar o salir
 settle=.1, -- la línea en pantalla va un poco por detrás: se la espera antes de quitarla
 openVertical=1.15,openHorizontal=1.4, -- cuánto más abierta que la pantalla completa ve cada mitad
}
-- Cada mitad es más estrecha (o más baja) que el plano del nivel: si su jugador pasa de
-- `edge`, esa cámara gira lo justo hacia él y vuelve despacio cuando está centrado.
S.aiming={edge=.45,speed=3,back=.5,center=.2,max=25}

S.minFactor,S.maxFactor=.1,4 -- los límites de split_aim en ln2_native
S.LEFT_RIGHT,S.TOP_BOTTOM=4,3 -- modos de cámara de la dividida fija

function S.new(api)
 return setmetatable({api=api,p=0,aim={0,0}},S)
end

-------------------------------------------------------------------- Decisión (sin el juego)
local function outside(point,edge)
 return point==nil or math.abs(point.x)>edge or math.abs(point.y)>edge
end
-- first y second: posición de cada uno en la vista de P1, de -1 a 1 (y hacia abajo); nil = detrás.
function S:choose(first,second,aspect)
 local dx,dy
 if first and second then dx,dy=(second.x-first.x)*aspect,second.y-first.y
 elseif second then dx,dy=second.x*aspect,second.y
 elseif first then dx,dy=-first.x*aspect,-first.y
 else dx,dy=1,0 end
 self.vertical=math.abs(dx)>=math.abs(dy)
 self.firstLeads=(self.vertical and dx or dy)>=0
end
function S:decide(first,second,aspect,now)
 local cfg=S.config
 local dt=self.last and math.max(0,math.min(.1,now-self.last)) or 0
 if self.last and now<self.last then self.changed,self.apartSince=nil,nil end
 self.last=now
 local settled=not self.changed or now-self.changed>=cfg.minGap
 if self.want then
  if settled and not outside(first,cfg.mergeEdge) and not outside(second,cfg.mergeEdge) then
   self.want,self.changed=false,now
  end
 else
  local apart=outside(first,cfg.splitEdge) or outside(second,cfg.splitEdge)
  if apart and first and second then
   local dx,dy=second.x-first.x,second.y-first.y
   apart=dx*dx+dy*dy>=cfg.together^2
  end
  self.apartSince=apart and (self.apartSince or now) or nil
  -- La línea que sale termina antes de que entre otra: la orientación no salta.
  if apart and settled and self.p<=0 and now-self.apartSince>=cfg.splitDelay then
   self:choose(first,second,aspect)
   self.want,self.changed,self.apartSince=true,now,nil
  end
 end
 local step=self.animated==false and 1 or dt/cfg.animTime
 self.p=self.want and math.min(1,self.p+step) or math.max(0,self.p-step)
 local whole=self:whole()
 self.tail=whole and math.max(0,(self.tail or 0)-dt) or self.animated==false and 0 or cfg.settle
 return not whole or self.tail>0
end
-- Pedida la pantalla completa y con la línea ya fuera.
function S:whole() return not self.want and self.p<=0 end
-- Escena, muerte, carga o menú principal: pantalla completa ya.
function S:reset()
 self.want,self.p,self.changed,self.apartSince,self.last,self.fixed,self.tail=false,0,nil,nil,nil,nil,0
end
-- Dividida fija: las dos mitades enteras desde el primer momento, con P1 a la izquierda o arriba.
function S:hold(vertical)
 if self.vertical~=vertical or not self.fixed then self.aim={0,0} end
 self.fixed,self.vertical,self.firstLeads,self.want,self.p=true,vertical,true,true,1
end
-- Rectángulos {ancho, alto, x, y} de P1 y P2; p: cuánto ha entrado la línea.
function S.rects(vertical,firstLeads,p)
 local share=math.max(.02,math.min(.5,.5*p))
 local main=1-share
 local a,b=firstLeads and 0 or share,firstLeads and main or 0
 if vertical then return {main,1,a,0},{share,1,b,0} end
 return {1,main,0,a},{1,share,0,b}
end
-- Las cámaras mantienen el ancho: con este factor los personajes no se encogen al dividir.
function S.factor(vertical,width,p)
 local open=vertical and S.config.openVertical or S.config.openHorizontal
 return (vertical and width or 1)*(1+(open-1)*p)
end
function S.aimStep(offset,value,tangent,dt)
 local cfg=S.aiming
 if not value then return offset end
 local excess=value-math.max(-cfg.edge,math.min(cfg.edge,value))
 if excess~=0 then offset=offset+math.deg(math.atan(excess*tangent))*math.min(1,cfg.speed*dt)
 elseif math.abs(value)<cfg.center then offset=offset*(1-math.min(1,cfg.back*dt)) end
 return math.max(-cfg.max,math.min(cfg.max,offset))
end

-------------------------------------------------------------------- Juego
-- Posición de un personaje en la vista de una cámara, y la tangente de su medio campo horizontal.
function S:project(camera,pawn,aspect)
 local lib=self.api.math()
 local rotation,origin,fov=camera:GetCameraRotation(),camera:GetCameraLocation(),camera:GetFOVAngle()
 if not (fov and fov>1 and fov<175) then return end
 local at=pawn:K2_GetActorLocation()
 local x,y,z=at.X-origin.X,at.Y-origin.Y,at.Z-origin.Z
 local function along(axis)return x*axis.X+y*axis.Y+z*axis.Z end
 local tangent=math.tan(math.rad(fov)/2)
 local depth=along(lib:GetForwardVector(rotation))
 if depth<=1 then return nil,tangent end
 return {x=along(lib:GetRightVector(rotation))/depth/tangent,y=-along(lib:GetUpVector(rotation))/depth/(tangent/aspect)},tangent
end
-- ¿Dividida en este paso? view: {now, allowed, frozen, pc, first, second}.
function S:update(view)
 if not view.allowed or self.fixed then self:reset() end
 if not view.allowed then return false end
 self.frozen=view.frozen
 if view.frozen then self.last=nil;return not self:whole() or (self.tail or 0)>0 end
 self.animated=self.api.native().split_rect~=nil and not self.rectFailed
 local camera=view.pc.PlayerCameraManager
 local aspect=16/9 -- a pantalla completa el juego mantiene su proporción
 if self.rect then aspect=self:viewAspect(view.pc,self.rect[1]) end
 local first,second=self:project(camera,view.first,aspect),self:project(camera,view.second,aspect)
 -- Media pantalla ve menos que la entera: para unir cuenta dónde quedarían al volver a ella.
 if self.rect and self.want then
  local wide=S.factor(self.vertical,self.rect[1][1],self.p)
  local tall=wide*(16/9)/aspect
  first,second=S.widen(first,wide,tall),S.widen(second,wide,tall)
 end
 return self:decide(first,second,aspect,view.now)
end
function S.widen(point,wide,tall)
 return point and {x=point.x*wide,y=point.y*tall}
end
function S:viewAspect(pc,rect)
 local size=self.api.size(pc)
 return size.X*rect[1]/(size.Y*rect[2])
end
-- Al dividir, la mitad de P1 empieza con la lente de la compartida; la cámara del juego vuelve
-- sola del punto medio a P1.
function S:open(camera,pc2)
 self.carry={zoom=camera.amount or 0,left=1}
 self.aim,self.applied={0,0},nil
 self.opened=true
 -- Sin fundido de entrada: la cámara de Helios no hace avanzar los del motor, y la mitad de P2
 -- se quedaba en negro. Si había uno a medias, se quita.
 local ok,err=pcall(function() pc2.PlayerCameraManager:StopCameraFade() end)
 if not ok then self.api.log('Pantalla dividida: '..tostring(err)) end
 self.api.log('Pantalla dividida: '..(self.vertical and 'en vertical' or 'en horizontal')
  ..(self.fixed and ' (fija)' or self.firstLeads and ', P1 a la izquierda o arriba' or ', P1 a la derecha o abajo'))
end
-- Un segundo después de dividir, para el registro: qué ve la mitad de P2.
function S:describe(now,pc2,second)
 self.openedAt=self.openedAt or now
 if self.described or now-self.openedAt<1 then return end
 self.described=true
 local camera=pc2.PlayerCameraManager
 local at,pawn=camera:GetCameraLocation(),second:K2_GetActorLocation()
 self.api.log(string.format('Pantalla dividida: la cámara de P2 está a %.0f cm de P2, lente %.0f',
  math.sqrt((at.X-pawn.X)^2+(at.Y-pawn.Y)^2+(at.Z-pawn.Z)^2),camera:GetFOVAngle()))
end
-- Coloca la línea y las dos vistas. Llamar cada paso mientras está dividida.
function S:apply(now,pc,pc2,first,second)
 local native=self.api.native()
 local dt=self.applied and math.max(0,math.min(.1,now-self.applied)) or 0
 self.applied=now
 -- En pausa las cámaras no se mueven: girarlas a ciegas daría un salto al volver.
 if self.frozen then dt=0 end
 local animated=self.animated and not self.fixed
 if not animated then self.firstLeads=true end
 local a,b=S.rects(self.vertical,self.firstLeads,animated and self.p or 1)
 if animated then
  local ok,done,layouts,players=pcall(native.split_rect,self.api.viewport():GetAddress(),self.vertical and 1 or 0,
   a[1],a[2],a[3],a[4],b[1],b[2],b[3],b[4])
  if not (ok and done) then
   self.rectFailed,self.animated,self.firstLeads=true,false,true
   a,b=S.rects(self.vertical,true,1)
   self.api.log('Cámara dinámica: sin línea animada ('..(ok and string.format('datos del motor distintos: %s formas, %s jugadores',
    tostring(layouts),tostring(players)) or tostring(done))..')')
  end
 end
 self.rect={a,b}
 if not native.split_aim then return end
 local carry=self.carry
 carry.left=math.max(0,carry.left-dt/S.config.animTime)
 local ease=carry.left*carry.left*(3-2*carry.left)
 for index,view in ipairs({{pc,first,a},{pc2,second,b}}) do
  local camera,rect=view[1].PlayerCameraManager,view[3]
  local aspect=self:viewAspect(pc,rect)
  local point,tangent=self:project(camera,view[2],aspect)
  if point then
   self.aim[index]=S.aimStep(self.aim[index],self.vertical and point.x or point.y,self.vertical and tangent or tangent/aspect,dt)
  end
  local turn=self.aim[index]*self.p
  local factor=S.factor(self.vertical,rect[1],self.p)
  if index==1 then factor=factor*(1+carry.zoom*ease) end
  -- Al entrar o salir la línea, la media pantalla es una rendija de un 2 %: el adaptador no
  -- admite lentes tan cerradas y su error apagaba la dinámica entera.
  factor=math.max(S.minFactor,math.min(S.maxFactor,factor))
  native.split_aim(index-1,factor,self.vertical and 0 or -turn,self.vertical and turn or 0,0,0,0)
 end
end
-- Lo que usa el bucle principal. Un error aquí apaga solo esta parte: la dinámica se queda
-- compartida y la dividida fija sigue con las dos vistas tal como las calcula el juego.
function S:fail(err)
 local again=self.failed
 self.failed=true
 self:close();self:reset()
 if not again then self.api.log('Pantalla dividida, sin encuadre propio: '..tostring(err)) end
end
function S:wants(state,view)
 local split=false
 if not self.failed then
  local ok,result=pcall(self.update,self,view)
  if ok then split=result else self:fail(result) end
 end
 state.splitVertical=self.vertical
 state.splitFlipped=split and not self.firstLeads
 return split
end
-- fixed: el modo de la dividida fija (S.LEFT_RIGHT o S.TOP_BOTTOM). Sin él, la dinámica.
function S:drive(camera,now,pc,pc2,first,second,fixed,frozen)
 if fixed and not self.failed then
  self:hold(fixed==S.LEFT_RIGHT)
  self.frozen=frozen
 end
 local ok,err=pcall(function()
  if not camera.split then self:open(camera,pc2);camera:stop() end
  camera:syncSplit(now,pc)
  if not self.failed then self:apply(now,pc,pc2,first,second);self:describe(now,pc2,second) end
 end)
 if not ok then self:fail(err) end
end
-- Para el registro: si las vistas temblaron o saltaron, y qué guarda cada cámara por separado.
function S:report()
 local native=self.api.native()
 if not native.split_report then return end
 local frames,shake1,jump1,shake2,jump2,apart,shared=native.split_report()
 if (frames or 0)<30 then return end
 self.api.log(string.format('Pantalla dividida: %d fotogramas; vaivenes P1 %d y P2 %d, saltos P1 %d y P2 %d; por jugador [%s], aún comunes [%s]',
  frames,shake1,shake2,jump1,jump2,apart,shared))
end
-- Vuelve a la pantalla completa y deja el motor con sus valores.
function S:close()
 if not self.opened then return end
 self.opened,self.rect,self.carry,self.applied=nil,nil,nil,nil
 self.openedAt,self.described=nil,nil
 local native=self.api.native()
 local ok,err=pcall(function()
  self:report()
  if native.split_aim then native.split_aim(0);native.split_aim(1) end
  local viewport=self.api.viewport()
  if native.split_rect and self.api.live(viewport) then native.split_rect(viewport:GetAddress()) end
 end)
 if not ok then self.api.log('Cámara dinámica: '..tostring(err)) end
end
return S
