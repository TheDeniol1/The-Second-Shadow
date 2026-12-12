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

-- Times every method of the given module objects (only on the instance, so
-- the class and other copies stay untouched).
function P:instrument(objects)
 self.sections=self.sections or {}
 for label,object in pairs(objects) do
  if type(object)=='table' then
   local meta=getmetatable(object)
   local class=meta and type(meta.__index)=='table' and meta.__index or object
   for name,fn in pairs(class) do
    if type(fn)=='function' and name~='new' and name~='install' then
     local key=label..':'..name
     rawset(object,name,function(...)
      local at=os.clock()
      local results=table.pack(fn(...))
      local took=(os.clock()-at)*1000
      local entry=self.sections[key] or {total=0,worst=0,count=0}
      entry.total,entry.count=entry.total+took,entry.count+1
      if took>entry.worst then entry.worst=took end
      self.sections[key]=entry
      return table.unpack(results,1,results.n)
     end)
    end
   end
  end
 end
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
  local top={}
  for key,entry in pairs(self.sections or {}) do top[#top+1]={key=key,entry=entry} end
  table.sort(top,function(a,b)return a.entry.total>b.entry.total end)
  local parts={}
  for i=1,math.min(6,#top) do
   local e=top[i].entry
   parts[#parts+1]=string.format('%s %.0f ms (máx %.1f, %d)',top[i].key,e.total,e.worst,e.count)
  end
  if #parts>0 then api.log('Rendimiento (temporal): más costoso: '..table.concat(parts,' | ')) end
  local queries,lookups=api.counts()
  api.log(string.format('Rendimiento (temporal): tick del mod máx %.1f ms, %d de %d ticks >= %d ms | %s | consultas de jugador %s/s, memoria a Windows %s/s | Eventos de P2 %s',
   self.worst,self.slow,self.ticks,P.slowTick,findText,
   lookups and string.format('%.0f',lookups/span) or '?',queries and string.format('%.0f',queries/span) or '?',
   api.events() and 'activos' or 'inactivos'))
 end
 self.started,self.ticks,self.slow,self.worst,self.finds,self.sections=now,0,0,0,{},{}
end

return P
