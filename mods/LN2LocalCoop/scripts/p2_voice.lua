-- Voz de P2. Mono habla (esfuerzo al trepar o empujar, sustos, llamar al
-- compañero) con eventos Play_Voice_* que su animación lanza en el componente
-- de audio del pawn. Cuando P2 no es Mono (Dark Six, Runaway Kid, Low) esa voz
-- no le pertenece: cada evento de voz que empieza en P2 se detiene al momento.
-- Pasos, ropa y golpes (Foley) siguen sonando.
-- Con diag.voice=1 en preferences.ini además anota qué eventos suenan en cada
-- jugador.
local V={};V.__index=V
local maxLines=120
local postHook='/Script/AkAudio.AkComponent:PostAkEvent'
local stopPath='/Script/AkAudio.AkGameplayStatics:ExecuteActionOnEvent'
local statics='/Script/AkAudio.Default__AkGameplayStatics'
local stopAction,linearCurve=0,4

-- api: live, same, log, pawn(index), also() (another pawn P2 drives, or nil),
-- muted() (true when P2 is not Mono),
-- trace() (true with diag.voice=1).
function V.new(api)
 return setmetatable({api=api,seen={},lines=0,silenced=0},V)
end

function V.isVoice(name)
 return type(name)=='string' and (name:find('/Voice/',1,true)~=nil or name:find('Play_Voice_',1,true)~=nil)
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

-- The actor that owns this component (or the actor itself).
local function ownerOf(api,object)
 local ok,owner=pcall(function()return object:GetOwner()end)
 if ok and api.live(owner) then return owner end
 return object
end

-- Which player owns this actor or component: 1, 2 or nil.
function V:player(object)
 local api=self.api
 if not api.live(object) then return nil end
 local actor=ownerOf(api,object)
 for index=1,2 do
  local pawn=api.pawn(index)
  if api.live(pawn) and (api.same(actor,pawn) or api.same(object,pawn)) then return index end
 end
 local extra=api.also and api.also()
 if api.live(extra) and (api.same(actor,extra) or api.same(object,extra)) then return 2 end
end

-- Stops every instance of this event on the emitter's actor. The event was
-- posted in this same frame, so nothing is heard.
function V:silence(emitter,event)
 local api=self.api
 local actor=ownerOf(api,emitter)
 local ok,err=pcall(function()
  if not self.stopReady then
   if not api.live(StaticFindObject(stopPath)) then error('falta ExecuteActionOnEvent') end
   self.stopReady=true
  end
  StaticFindObject(statics):ExecuteActionOnEvent(event,stopAction,actor,0,linearCurve,0)
 end)
 if not ok then
  -- Without ExecuteActionOnEvent: stop the whole component. Footsteps are
  -- short, so a cut one is not noticed, but the voice is gone.
  ok=pcall(function()emitter:Stop()end)
  if not self.fallbackLogged then
   self.fallbackLogged=true
   api.log('Voz P2: no se pudo detener solo la voz ('..tostring(err)..'); se detiene el componente')
  end
 end
 if ok then
  self.silenced=self.silenced+1
  if self.silenced==1 then api.log('Voz P2: se calla la voz de P2 (no es Mono)') end
 end
 return ok
end

function V:record(index,emitter,full)
 local label=full:gsub('^AkAudioEvent ','')
 local key=index..'|'..label..'|'..nameOf(self.api,emitter)
 local count=(self.seen[key] or 0)+1
 self.seen[key]=count
 if count==1 or count==10 then
  self:line('P'..index..' '..label..' en '..nameOf(self.api,emitter)..(count>1 and ' (x'..count..')' or ''))
 end
end

function V:posted(emitter,event)
 local api=self.api
 local index=self:player(emitter)
 if not index then return end
 local full=nameOf(api,event)
 if api.trace and api.trace() then self:record(index,emitter,full) end
 if index==2 and V.isVoice(full) and api.muted() then return self:silence(emitter,event) end
end

function V:install()
 if self.installed then return end
 self.installed=true
 local ok,err=pcall(RegisterHook,postHook,function()end,function(ctx,event)
  local worked,problem=pcall(function()self:posted(ctx:get(),event:get())end)
  if not worked and problem~=self.lastError then
   self.lastError=problem
   self.api.log('Voz P2: '..tostring(problem))
  end
 end)
 if not ok then self.api.log('Voz P2: no se pudo enlazar '..postHook..' '..tostring(err)) end
end

return V
