-- Correa de P2: decide cuándo devolver a P2 junto a P1 sin que nadie lo pida.
--
-- Con Jugar como Six el mod apaga el gestor de límites de la Six de la
-- historia (el que la trae de vuelta cuando se queda atrás) para que P2 la
-- mueva. Sin él, Six se quedaba fuera cuando P1 salía por la ventana antes de
-- la persecución del tren, cruzaba ciertas teles o el tren se partía. Y cuando
-- la historia retira a Six al final de la Ciudad Pálida, el Mono de P2 podía
-- adelantarse hasta la Torre de la Señal y saltarse el combate con el Hombre
-- Delgado.
--
-- update() recibe si P2 está fuera de la vista compartida y la distancia a
-- P1, y devuelve true una sola vez cuando hay que reagrupar. Si el reagrupe
-- no se pudo hacer, retry() vuelve a intentarlo pasado un momento.
local L={};L.__index=L

-- opts.offscreen: segundos seguidos fuera de la vista; opts.far: distancia
-- (unidades del juego) y opts.farAfter: segundos seguidos más lejos que far.
-- Cualquiera de los dos puede faltar.
function L.new(opts)
 return setmetatable({offscreen=opts.offscreen,far=opts.far,farAfter=opts.farAfter or 0,
  label=opts.label},L)
end

function L:reset()
 self.outSince,self.farSince,self.last,self.why,self.retryAt=nil,nil,nil,nil,nil
end

-- now: reloj en segundos. out: P2 fuera de la vista (nil si no se sabe).
-- distance: distancia a P1 o nil. Las pausas largas entre llamadas (escenas,
-- cargas) reinician la cuenta.
function L:update(now,out,distance)
 if self.last and (now<self.last or now-self.last>1) then self.outSince,self.farSince,self.retryAt=nil,nil,nil end
 self.last=now
 local isOut=out and self.offscreen~=nil
 local isFar=distance~=nil and self.far~=nil and distance>self.far
 if isOut then self.outSince=self.outSince or now else self.outSince=nil end
 if isFar then self.farSince=self.farSince or now else self.farSince=nil end
 if self.retryAt then
  if not (isOut or isFar) then self.retryAt=nil;return false end
  if now<self.retryAt then return false end
  self.retryAt=nil;return true
 end
 if self.outSince and now-self.outSince>=self.offscreen then
  self.why='fuera de la vista';self.outSince,self.farSince=nil,nil;return true
 end
 if self.farSince and now-self.farSince>=self.farAfter then
  self.why=string.format('a más de %d de P1',self.far);self.outSince,self.farSince=nil,nil;return true
 end
 return false
end

-- El reagrupe no pudo hacerse (P2 en el aire, agarrado...): se reintenta en
-- un segundo mientras siga lejos o fuera de la vista.
function L:retry(now)
 self.retryAt=now+1
end

local function distance(a,b)
 if not (a and b) then return end
 local dx,dy,dz=a.X-b.X,a.Y-b.Y,a.Z-b.Z
 return math.sqrt(dx*dx+dy*dy+dz*dz)
end
L.distance=distance

return L
