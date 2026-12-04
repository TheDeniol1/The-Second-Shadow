-- Estado de "partida" de los logros que dependen de cómo se juega un capítulo
-- o el juego entero (sin teletransporte, sin morir, contrarreloj como Six).
-- Se guarda en achievement_runs.ini para poder cerrar el juego y continuar.
local R={}
R.__index=R

-- Evento del juego -> capítulo. GameComplete cierra la Torre de la Señal.
R.CHAPTERS={CompleteWilderness='wilderness',CompleteSchool='school',CompleteHospital='hospital',
 CompletePaleCity='palecity',GameComplete='tower'}
R.ORDER={'wilderness','school','hospital','palecity','tower'}
R.SIX_LIMIT=3*60*60   -- Ella no espera a nadie: menos de 3 horas de juego
R.BEAM_SECONDS=10     -- Rayo de mala luz: 10 segundos seguidos

function R.new(o)
 local self=setmetatable({path=o.path,io=o.io or io,log=o.log or function()end,
  level=nil,taint=false,dirty=false,cleared={},six=nil,beam=0},R)
 self:load()
 return self
end

local function bool(v) return v=='1' end
local function flag(v) return v and '1' or '0' end

function R:load()
 if not (self.path and self.io and self.io.open) then return end
 local f=self.io.open(self.path,'r')
 if not f then return end
 local six={}
 for line in f:lines()do
  local k,v=line:match('^([%w_%.]+)=(.*)$')
  if k=='level' and v~='' then self.level=v
  elseif k=='teleport' then self.taint=bool(v)
  elseif k=='died' then self.dirty=bool(v)
  elseif k=='cleared' then for c in v:gmatch('[%w_]+')do self.cleared[c]=true end
  elseif k=='six.time' then six.time=tonumber(v)
  elseif k=='six.valid' then six.valid=bool(v)
  elseif k=='six.seen' then six.seen={} for c in v:gmatch('[%w_]+')do six.seen[c]=true end end
 end
 f:close()
 if six.time then self.six={time=six.time,valid=six.valid~=false,seen=six.seen or {}} end
end

local function list(set)
 local out={}
 for _,c in ipairs(R.ORDER)do if set[c] then out[#out+1]=c end end
 return table.concat(out,',')
end

function R:save()
 self.changed=false
 if not (self.path and self.io and self.io.open) then return end
 local f=self.io.open(self.path,'w')
 if not f then return end
 f:write('# The Second Shadow - estado de los logros de capitulo. Borralo para empezar de cero.\n')
 f:write('level='..(self.level or '')..'\n')
 f:write('teleport='..flag(self.taint)..'\n')
 f:write('died='..flag(self.dirty)..'\n')
 f:write('cleared='..list(self.cleared)..'\n')
 if self.six then
  f:write(string.format('six.time=%.1f\n',self.six.time))
  f:write('six.valid='..flag(self.six.valid)..'\n')
  f:write('six.seen='..list(self.six.seen)..'\n')
 end
 f:close()
end

function R:flush() if self.changed then self:save() end end

-- Nivel persistente actual (PLVL_*). Cambiar de capítulo empieza uno limpio;
-- volver a cargar el mismo capítulo (continuar) no borra nada.
function R:onLevel(name)
 name=name and tostring(name) or ''
 if not name:match('^PLVL_') or name==self.level then return end
 if self.level then
  self.taint,self.dirty=false,false
  self.log('Logros: capítulo nuevo '..name)
 end
 self.level=name
 self:save()
end

function R:onTeleport()
 if not self.taint then self.taint=true self:save() end
end

-- Cualquier muerte (P1 o P2) borra los capítulos que iban limpios.
function R:onDeath()
 self.dirty=true
 self.cleared={}
 self:save()
end

function R:onNewGame(asSix)
 self.taint,self.dirty=false,false
 self.six={time=0,valid=asSix==true,seen={}}
 self:save()
end

-- Tiempo de juego (sin pausa ni menús) para el contrarreloj como Six.
function R:tick(dt,playing,asSix)
 local s=self.six
 if not (s and playing and dt and dt>0 and dt<5) then return end
 if not asSix and s.valid then s.valid=false self.log('Logros: contrarreloj como Six anulado (se jugó sin Six)') end
 s.time=s.time+dt
 self.changed=true
end

-- Devuelve los eventos de logro que produce terminar un capítulo.
function R:onComplete(name,ctx)
 local chapter=R.CHAPTERS[name]
 if not chapter then return {} end
 local events={}
 ctx=ctx or {}
 if ctx.coop then
  if not self.taint then events[#events+1]='run:no_teleport' end
  if not self.dirty then
   self.cleared[chapter]=true
   local all=true
   for _,c in ipairs(R.ORDER)do if not self.cleared[c] then all=false end end
   if all then events[#events+1]='run:deathless' end
  end
 end
 local s=self.six
 if s then
  s.seen[chapter]=true
  if chapter=='tower' then
   local all=true
   for _,c in ipairs(R.ORDER)do if not s.seen[c] then all=false end end
   if s.valid and all and s.time<R.SIX_LIMIT then events[#events+1]='run:six_fast' end
   self.log(string.format('Logros: juego terminado como Six en %.0f min (válido=%s, capítulos=%s)',s.time/60,tostring(s.valid),list(s.seen)))
   self.six=nil
  end
 end
 self.taint,self.dirty=false,false
 self:save()
 return events
end

-- Rayo de mala luz: true el instante en que se cumplen 10 s seguidos.
function R:beamTick(dt,onTarget)
 if not onTarget then self.beam=0 return false end
 local before=self.beam
 self.beam=self.beam+(dt or 0)
 return before<R.BEAM_SECONDS and self.beam>=R.BEAM_SECONDS
end


return R
