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
local stopById='/Script/AkAudio.AkGameplayStatics:ExecuteActionOnPlayingID'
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

-- Stops the voice that just started. ExecuteActionOnEvent with the actor did
-- not work: it addresses the actor's own root AkComponent, not the pawn's
-- PhysicsAudioComponent where the voice plays. So the voice is stopped by the
-- PlayingID PostAkEvent returned (the number the post-hook receives), and if
-- that is not possible, by stopping the pawn's audio component (a footstep
-- playing at that instant is cut too; it is short and not noticed).
function V:silence(emitter,event,playing)
 local api=self.api
 local how
 if type(playing)=='number' and playing>0 then
  local ok=pcall(function()
   if not self.byIdReady then
    if not api.live(StaticFindObject(stopById)) then error('falta ExecuteActionOnPlayingID') end
    self.byIdReady=true
   end
   StaticFindObject(statics):ExecuteActionOnPlayingID(stopAction,playing,0,linearCurve)
  end)
  if ok then how='id' end
 end
 if not how and api.live(emitter) and pcall(function()emitter:Stop()end) then how='componente' end
 if how then
  self.silenced=self.silenced+1
  if self.silenced==1 or self.how~=how then
   api.log('Voz P2: se calla la voz de P2 (no es Mono) por '..how..' ('..self.silenced..')')
  end
  self.how=how
 elseif not self.failedLogged then
  self.failedLogged=true
  api.log('Voz P2: no se pudo callar '..nameOf(api,event))
 end
 return how~=nil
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

-- Runs before the event plays, where UE4SS hands over the real parameters.
-- Returns true when this voice event must be stopped once it has started.
function V:posted(emitter,event)
 local api=self.api
 if type(emitter)~='userdata' and type(emitter)~='table' then return false end
 local index=self:player(emitter)
 if not index then return false end
 local full=nameOf(api,event)
 if api.trace and api.trace() then self:record(index,emitter,full) end
 return index==2 and V.isVoice(full) and api.muted() and true or false
end

-- The voice is chosen in the pre-hook, where the parameters are the event
-- and its component, and stopped in the post-hook, once it is playing (the
-- post-hook's own arguments differ in UE4SS 3.0.1 and are not used).
function V:install()
 if self.installed then return end
 self.installed=true
 local function report(problem)
  if problem~=self.lastError then
   self.lastError=problem
   self.api.log('Voz P2: '..tostring(problem))
  end
 end
 local ok,err=pcall(RegisterHook,postHook,function(ctx,event)
  self.pending=nil
  local worked,problem=pcall(function()
   local emitter,posted=ctx:get(),event:get()
   if self:posted(emitter,posted) then self.pending={emitter=emitter,event=posted} end
  end)
  if not worked then report(problem) end
 end,function(...)
  local pending=self.pending
  self.pending=nil
  if not pending then return end
  -- The post-hook's values: the one that is a positive whole number is the
  -- PlayingID that PostAkEvent returned.
  local playing,kinds=nil,{}
  for _,param in ipairs({...}) do
   local ok,value=pcall(function()return param:get()end)
   kinds[#kinds+1]=ok and type(value) or 'error'
   if ok and type(value)=='number' and value>0 and value==math.floor(value) and not playing then playing=value end
  end
  if not self.postLogged then
   self.postLogged=true
   self.api.log('Voz P2: valores del post-hook: '..table.concat(kinds,', ')..' | PlayingID '..tostring(playing))
  end
  local worked,problem=pcall(self.silence,self,pending.emitter,pending.event,playing)
  if not worked then report(problem) end
 end)
 if not ok then self.api.log('Voz P2: no se pudo enlazar '..postHook..' '..tostring(err)) end
end

return V
