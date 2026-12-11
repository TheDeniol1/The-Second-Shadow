-- Voz de P2. Con diag.voice=1 en preferences.ini anota qué eventos de audio
-- suenan en P2 y qué componentes de audio tiene, para saber cuáles son su voz
-- (trepar, esfuerzo, llamar). Solo lectura: no cambia ningún sonido.
local V={};V.__index=V
local maxLines=120

function V.new(api)
 return setmetatable({api=api,seen={},lines=0,listed={}},V)
end

function V:line(text)
 if self.lines>=maxLines then return end
 self.lines=self.lines+1
 self.api.log('Voz P2: '..text)
end

local function nameOf(api,object)
 if not api.live(object) then return 'ninguno' end
 local ok,full=pcall(function()return object:GetFullName()end)
 return ok and full or '?'
end

-- Which player owns this actor or component: 1, 2 or nil.
function V:player(object)
 local api=self.api
 if not api.live(object) then return nil end
 local actor=object
 local ok,owner=pcall(function()return object:GetOwner()end)
 if ok and api.live(owner) then actor=owner end
 for index=1,2 do
  local pawn=api.pawn(index)
  if api.live(pawn) and (api.same(actor,pawn) or api.same(object,pawn)) then return index end
 end
end

function V:event(where,emitter,event)
 local index=self:player(emitter)
 if not index then return end
 local label=nameOf(self.api,event):gsub('^AkAudioEvent ','')
 local key=index..'|'..where..'|'..label..'|'..nameOf(self.api,emitter)
 local count=(self.seen[key] or 0)+1
 self.seen[key]=count
 if count==1 or count==10 then
  self:line('P'..index..' '..where..' '..label..' en '..nameOf(self.api,emitter)..(count>1 and ' (x'..count..')' or ''))
 end
end

function V:components(index)
 local api=self.api
 local pawn=api.pawn(index)
 if not api.live(pawn) or self.listed[index]==pawn:GetAddress() then return end
 self.listed[index]=pawn:GetAddress()
 local ok,list=pcall(function()
  return pawn:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.ActorComponent'))
 end)
 if not ok or not list then return end
 local names={}
 pcall(function()
  for i=1,#list do
   local c=list[i]
   if api.live(c) then
    local full=c:GetFullName()
    if full:find('Ak',1,true) or full:find('Audio',1,true) or full:find('Voice',1,true) or full:find('Sound',1,true) then
     names[#names+1]=full:match('^(%S+)')..' '..(full:match('%.([^.]+)$') or full)
    end
   end
  end
 end)
 self:line('componentes de audio de P'..index..': '..(#names>0 and table.concat(names,', ') or 'ninguno'))
end

function V:install()
 if self.installed then return end
 self.installed=true
 local api=self.api
 local function hook(path,fn)
  local ok,err=pcall(RegisterHook,path,function(ctx,...)
   local args={...}
   local worked,problem=pcall(fn,ctx,args)
   if not worked and problem~=self.lastError then self.lastError=problem;self:line('error '..tostring(problem)) end
  end)
  self:line((ok and 'escuchando ' or 'no se pudo enlazar ')..path..(ok and '' or ' '..tostring(err)))
 end
 hook('/Script/AkAudio.AkComponent:PostAkEvent',function(ctx,a)self:event('PostAkEvent',ctx:get(),a[1]:get())end)
 hook('/Script/AkAudio.AkComponent:PostAkEventByName',function(ctx,a)self:event('PostAkEventByName',ctx:get(),nil)end)
 hook('/Script/AkAudio.AkGameplayStatics:PostEvent',function(_,a)self:event('PostEvent',a[2]:get(),a[1]:get())end)
end

function V:tick()
 if not self.installed then return end
 for index=1,2 do pcall(self.components,self,index) end
end

return V
