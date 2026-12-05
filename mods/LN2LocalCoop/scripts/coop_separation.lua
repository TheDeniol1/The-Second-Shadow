local S={};S.__index=S
-- Modos de «Al separarse»: 0 desactivado, 1 reiniciar al checkpoint, 2 reagrupar.
S.OFF,S.RESTART,S.REGROUP=0,1,2
S.minTolerance,S.maxTolerance,S.defaultTolerance=3,30,10
-- El aviso (efectos y cuenta atrás) ocupa los últimos segundos de la tolerancia.
S.warningWindow=5

local function clampTolerance(value)
 value=math.floor(tonumber(value) or S.defaultTolerance)
 return math.max(S.minTolerance,math.min(S.maxTolerance,value))
end
S.clampTolerance=clampTolerance

-- mode acepta el valor antiguo (true/false de la separación peligrosa) o 0, 1, 2.
function S.new(mode,tolerance)
 local self=setmetatable({elapsed=0,amount=0,notice=true,tv=true},S)
 self:setMode(mode)
 self:setTolerance(tolerance)
 return self
end

function S:setMode(mode)
 if mode==true then mode=S.RESTART elseif not mode then mode=S.OFF end
 mode=tonumber(mode) or S.OFF
 if mode~=S.RESTART and mode~=S.REGROUP then mode=S.OFF end
 self.mode=mode
 self.enabled=mode~=S.OFF
end

function S:cycleMode()
 self:setMode((self.mode+1)%3)
 return self.mode
end

function S:setTolerance(value)
 self.tolerance=clampTolerance(value)
end

-- Cambia la tolerancia en pasos de un segundo; con wrap pasa de 30 a 3 y al revés.
function S:adjustTolerance(step,wrap)
 local value=self.tolerance+step
 if wrap then
  local span=S.maxTolerance-S.minTolerance+1
  value=(value-S.minTolerance)%span+S.minTolerance
 end
 self:setTolerance(value)
end

function S:limit() return self.tolerance end
function S:warningTime() return math.max(0,self.tolerance-S.warningWindow) end

-- Segundos enteros que faltan para actuar, mientras dura el aviso.
function S:remaining()
 if not self.warning then return end
 return math.max(1,math.ceil(self.tolerance-self.elapsed-1e-6))
end

function S:reset()
 self.elapsed,self.amount=0,0
 self.player,self.side,self.last,self.first,self.second,self.fired=nil,nil,nil,nil,nil,nil
 self.warning=false
end

-- Vuelve a intentarlo en unos instantes si la acción no pudo hacerse.
function S:retry(delay)
 self.fired=nil
 self.elapsed=math.max(0,self.tolerance-(delay or 1))
end

function S:update(now,player,side,observed,first,second)
 self.warning=false
 if not self.enabled then self:reset();return end
 if not observed then self.last=nil;return end
 if self.first~=first or self.second~=second then self:reset();self.first,self.second=first,second end
 -- Skip time spent in pauses, scene transitions or long gaps between frames.
 local dt=self.last and math.max(0,math.min(.25,now-self.last)) or 0
 self.last=now
 if not player then
  self.elapsed,self.player,self.fired=0,nil,nil
  self.amount=math.max(0,self.amount-dt*2.5)
  return
 end
 if self.player~=player then
  self.player,self.elapsed,self.amount,self.fired=player,0,0,nil
 else
  self.elapsed=self.elapsed+dt
 end
 self.side=side
 local limit,warningTime=self:limit(),self:warningTime()
 if self.elapsed>=limit and not self.fired then self.fired=true;return player end
 -- Tras reagrupar no queda aviso pendiente; al reiniciar se conserva como antes hasta la recarga.
 if self.fired and self.mode==S.REGROUP then self.amount=0;return end
 self.warning=self.elapsed>=warningTime
 self.amount=self.warning and math.min(1,.12+.88*(self.elapsed-warningTime)/math.max(.001,limit-warningTime)) or 0
end

return S
