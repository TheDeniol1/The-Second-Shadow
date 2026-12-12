-- TEMPORAL: medición de los tirones de la Escuela con Eventos de P2.
-- Cada 10 s escribe una línea con el tick más lento del mod, la búsqueda
-- FindAllOf más lenta y cuántas consultas de jugador y comprobaciones de
-- memoria a Windows hizo el adaptador. Se quita en cuanto se confirme la causa.
local P={window=10,slowTick=8}
P.__index=P

function P.install(api)
 local self=setmetatable({api=api,ticks=0,slow=0,worst=0,finds={},started=os.clock()},P)
 local original=FindAllOf
 if type(original)=='function' then
  FindAllOf=function(class,...)
   local at=os.clock()
   local result=original(class,...)
   local took=(os.clock()-at)*1000
   local entry=self.finds[class] or {count=0,total=0,worst=0}
   entry.count=entry.count+1;entry.total=entry.total+took
   if took>entry.worst then entry.worst=took end
   self.finds[class]=entry
   return result
  end
 end
 return self
end

function P:wrap(fn)
 return function(...)
  local at=os.clock()
  local results=table.pack(fn(...))
  local took=(os.clock()-at)*1000
  self.ticks=self.ticks+1
  if took>self.worst then self.worst=took end
  if took>=P.slowTick then self.slow=self.slow+1 end
  self:report()
  return table.unpack(results,1,results.n)
 end
end

function P:report()
 local now=os.clock()
 local span=now-self.started
 if span<P.window then return end
 local api=self.api
 if api.playing() then
  local findText='sin FindAllOf'
  local worstClass,worst
  local findTotal,findCount=0,0
  for class,entry in pairs(self.finds) do
   findTotal,findCount=findTotal+entry.total,findCount+entry.count
   if not worst or entry.worst>worst.worst then worstClass,worst=class,entry end
  end
  if worst then
   findText=string.format('FindAllOf: %d llamadas, %.0f ms en total; la más lenta %s %.1f ms (%d veces)',
    findCount,findTotal,tostring(worstClass),worst.worst,worst.count)
  end
  local queries,lookups=api.counts()
  api.log(string.format('Rendimiento (temporal): tick del mod máx %.1f ms, %d de %d ticks >= %d ms | %s | consultas de jugador %s/s, memoria a Windows %s/s | Eventos de P2 %s',
   self.worst,self.slow,self.ticks,P.slowTick,findText,
   lookups and string.format('%.0f',lookups/span) or '?',queries and string.format('%.0f',queries/span) or '?',
   api.events() and 'activos' or 'inactivos'))
 end
 self.started,self.ticks,self.slow,self.worst,self.finds=now,0,0,0,{}
end

return P
