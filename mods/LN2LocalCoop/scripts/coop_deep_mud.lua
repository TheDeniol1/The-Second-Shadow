-- Barro profundo del pantano del Bosque con dos Monos.
-- BP_DeepMudVolume sigue a un solo peón (ControlledPawn): solo ese se sumerge,
-- aguanta la respiración y queda escondido del Cazador. Con dos jugadores el
-- volumen saltaba de uno a otro (el sonido de sumergirse se repetía) y P1 no
-- quedaba escondido. El volumen del nivel sigue a P1 y una copia en el mismo
-- sitio sigue a P2; las consultas de jugador de la copia responden P2.
-- Las del volumen del nivel responden siempre P1: la regla de marcos lo
-- llevaba a P2 y el volumen escuchaba el agacharse de P2 aunque siguiera a P1.
local Mud={};Mud.__index=Mud
local sourcePath='/Game/Levels/Wilderness/SubLevels/LVL_1_550_Swamp.LVL_1_550_Swamp:PersistentLevel.BP_DeepMudVolume_2'
local retry=3
local levelPath='/Game/Levels/Wilderness/SubLevels/LVL_1_550_Swamp.LVL_1_550_Swamp:PersistentLevel.LVL_1_550_Swamp_C_1'
-- Media altura de la cápsula: 63 de pie, 40 agachado.
local crouchedBelow=50
local maxSpawns=3
local level='/Game/Levels/Wilderness/SubLevels/LVL_1_550_Swamp.LVL_1_550_Swamp_C:'
local volume='/Game/GameplayLogic/AbilitySetOverrides/SpecialCase/BP_DeepMudVolume.BP_DeepMudVolume_C:'
-- Solo con diag.subject=1: quién entra en cada función del pantano.
local traced={
 level..'TryDetectPlayer',level..'ShouldAutoDetect',level..'Playpal_CrouchAmountChanged',
 level..'BndEvt__BP_DeepMudVolume_2_K2Node_ActorBoundEvent_25_ActorBeginOverlapSignature__DelegateSignature',
 level..'BndEvt__BP_DeepMudVolume_2_K2Node_ActorBoundEvent_26_ActorEndOverlapSignature__DelegateSignature',
 volume..'ApplyAbilitySetOverride',volume..'RemoveAbilitySetOverride',
 volume..'ForceExhale',volume..'CheckCanEmerge',
 volume..'BndEvt__BoxComponent_K2Node_ComponentBoundEvent_1_ComponentBeginOverlapSignature__DelegateSignature',
 volume..'BndEvt__BoxComponent_K2Node_ComponentBoundEvent_2_ComponentEndOverlapSignature__DelegateSignature',
}

function Mud.new(api)
 return setmetatable({api=api,spawns=0,pins={0,0},hooks={},said={},boards={},hidden={}},Mud)
end

function Mud:who(pawn,first,second)
 local api=self.api
 if api.same(pawn,first) then return 'P1' end
 if api.same(pawn,second) then return 'P2' end
 return api.live(pawn) and 'otro' or 'nadie'
end

function Mud:spawn(source,first,now)
 local api=self.api
 if self.spawnedAt and now>=self.spawnedAt and now-self.spawnedAt<retry then return end
 if self.spawns>=maxSpawns then
  if not self.exhausted then
   self.exhausted=true
   api.log('Barro profundo: el juego quitó la copia de P2 '..maxSpawns..' veces; no se vuelve a crear')
  end
  return
 end
 self.spawnedAt=now
 self.spawns=self.spawns+1
 local copy=first:GetWorld():SpawnActor(source:GetClass(),source:K2_GetActorLocation(),source:K2_GetActorRotation())
 if not api.live(copy) then api.log('Barro profundo: el juego no creó la copia de P2');return end
 local ok,err=pcall(function()
  copy:SetActorScale3D(source:GetActorScale3D())
  local box,original=copy.BoxComponent,source.BoxComponent
  box:K2_SetRelativeLocation(original.RelativeLocation,false,{},true)
  box:SetBoxExtent(original:GetUnscaledBoxExtent(),true)
 end)
 self.copy=copy
 api.native:routeActor(copy:GetAddress(),true)
 api.log('Barro profundo: copia para P2 creada'..(ok and '' or (' (tamaño sin copiar: '..tostring(err)..')')))
end

-- Pone al volumen a seguir a pawn si pawn está dentro y sigue a otro.
function Mud:pin(volume,pawn,index,label)
 local api=self.api
 local box=volume.BoxComponent
 if not api.live(box) or not box:IsOverlappingActor(pawn) then return end
 if api.same(volume.ControlledPawn,pawn) then return end
 volume.ControlledPawn=pawn
 self.pins[index]=self.pins[index]+1
 local n=self.pins[index]
 if n<=3 or n%50==0 then api.log('Barro profundo: '..label..' vuelve a seguir a P'..index..' ('..n..' veces)') end
end

-- El pantano solo mira a "el jugador": con P1 agachado nadie es visto y, con
-- P1 de pie, el Cazador dispara, apuntando a P2 por la regla de marcos. El
-- guion del nivel y el Cazador (con lo que llaman) miran al Mono que está de
-- pie en el barro; con los dos agachados o los dos de pie miran a P1.
function Mud:hunters(now)
 local api=self.api
 if self.huntersAt and now>=self.huntersAt and now-self.huntersAt<3 then return self.hunterList end
 self.huntersAt=now
 local list={}
 for _,hunter in ipairs(FindAllOf('BP_Hunter_C') or {}) do
  if api.live(hunter) then
   list[#list+1]=hunter:GetAddress()
   local ok,audio=pcall(function()return hunter.BP_Hunter_Audio end)
   if ok and api.live(audio) then list[#list+1]=audio:GetAddress() end
  end
 end
 self.hunterList=list
 return list
end

function Mud:watchLevel(source,first,second,now)
 local api=self.api
 local level=StaticFindObject(levelPath)
 if not api.live(level) then return self:unrouteLevel() end
 local box=source.BoxComponent
 local function exposed(pawn)
  if not api.live(box) or not box:IsOverlappingActor(pawn) then return false,false end
  return pawn.CapsuleComponent:GetScaledCapsuleHalfHeight()>=crouchedBelow,true
 end
 local open1,in1=exposed(first)
 local open2,in2=exposed(second)
 self:hide(first,1,in1 and not open1)
 self:hide(second,2,in2 and not open2)
 local target
 if not (in1 or in2) then target=false
 elseif open2 and not open1 then target='p2'
 else target='p1' end
 local wanted={level:GetAddress()}
 if target then for _,address in ipairs(self:hunters(now)) do wanted[#wanted+1]=address end end
 local changed=self.levelTarget~=target
 local routed=self.levelRouted or {}
 local now_routed={}
 for _,address in ipairs(wanted) do
  if changed or not routed[address] then api.native:routeActor(address,target) end
  now_routed[address]=true
 end
 for address in pairs(routed) do
  if not now_routed[address] then pcall(function()api.native:routeActor(address,false)end) end
 end
 self.levelRouted,self.levelTarget=now_routed,target
 if changed then
  api.log('Barro profundo: el Cazador del pantano mira a '..(target=='p2' and 'P2' or (target=='p1' and 'P1' or 'quien diga la regla'))
   ..' ('..(#wanted-1)..' piezas del Cazador)')
 end
end

-- El Cazador apunta solo a quien ve. Un Mono agachado en el barro queda
-- escondido como en la hierba alta (BPC_PlayerFoliageHandler.Hidden).
function Mud:hide(pawn,index,hidden)
 local api=self.api
 local foliage=api.live(pawn) and pawn.BPC_PlayerFoliageHandler
 if not api.live(foliage) then return end
 if hidden then
  if not foliage.Hidden then foliage.Hidden=true end
  if not self.hidden[index] then
   self.hidden[index]=true
   api.log('Barro profundo: P'..index..' agachado en el barro queda escondido')
  end
 elseif self.hidden[index] then
  self.hidden[index]=nil
  if not foliage.InGrassLocomotion then foliage.Hidden=false end
 end
end

function Mud:unhide()
 for index,pawn in pairs({self.first,self.second}) do
  if self.hidden[index] then pcall(self.hide,self,pawn,index,false) end
 end
end

function Mud:unrouteLevel()
 if not self.levelRouted then return end
 local api,routed=self.api,self.levelRouted
 self.levelRouted,self.levelTarget=nil,nil
 for address in pairs(routed) do pcall(function()api.native:routeActor(address,false)end) end
end

-- En modo Six, el Mono de P2 sigue en el mundo, oculto y sin colisión, pegado
-- a la Six de la historia. El Cazador apuntaba a ese Mono oculto (a la IA de
-- Six la ignora). Mientras el pantano está cargado se apagan la visibilidad y
-- el objetivo del Mono oculto y de Six, y se devuelven al salir.
function Mud:components(actor)
 local api,list=self.api,{}
 for _,name in ipairs({'VisibilityComponent','TargetComponent'}) do
  local ok,found=pcall(function()return actor:K2_GetComponentsByClass(StaticFindObject('/Script/Helios.'..name))end)
  local parts={}
  if ok and type(found)=='table' then
   for _,part in ipairs(found) do
    if type(part.get)=='function' then part=part:get() end
    parts[#parts+1]=part
   end
  elseif ok and found then
   pcall(function()found:ForEach(function(_,element)parts[#parts+1]=element:get()end)end)
  end
  for _,component in ipairs(parts) do
   local exact=true
   -- UsableObjectReceiver hereda de TargetComponent y sirve para usar objetos.
   pcall(function()exact=component:GetClass():GetFName():ToString()==name end)
   if api.live(component) and exact then list[#list+1]=component end
  end
 end
 return list
end

-- Apaga lo que hace visible y apuntable a un actor para el Cazador:
-- TargetComponent:Disable() y, en la visibilidad, se vacían los puntos
-- (mSockets) que los sensores trazan. Devuelve cómo restaurarlo.
function Mud:conceal(component)
 local api=self.api
 local class=''
 pcall(function()class=component:GetClass():GetFName():ToString()end)
 if class=='TargetComponent' then
  local ok=pcall(function()component:Disable()end)
  return ok and {component=component,kind='target'}
 end
 local sockets={}
 local ok=pcall(function()
  local list=component.mSockets
  list:ForEach(function(_,element)sockets[#sockets+1]=element:get()end)
  list:Empty()
 end)
 -- Los puntos originales se guardan una vez por componente: si el juego los
 -- devolvió vacíos entre dos pasos, se restauran igual los de la primera vez.
 self.sockets=self.sockets or {}
 local key=component:GetAddress()
 if #sockets>0 then self.sockets[key]=sockets end
 return ok and {component=component,kind='visibility',sockets=self.sockets[key] or sockets}
end

function Mud:reveal(part)
 local api=self.api
 if not api.live(part.component) then return end
 if part.kind=='target' then pcall(function()part.component:Enable()end);return end
 pcall(function()
  local list=part.component.mSockets
  for i,socket in ipairs(part.sockets) do list[i]=socket end
 end)
end

function Mud:ignoreSix(actors,on)
 local api=self.api
 if on and not self.ignored then
  local parts,names={},{}
  for _,actor in ipairs(actors) do
   if api.live(actor) then
    for _,component in ipairs(self:components(actor)) do
     local part=self:conceal(component)
     if part then
      parts[#parts+1]=part
      names[#names+1]=part.kind..(part.sockets and ('('..#part.sockets..')') or '')
     end
    end
   end
  end
  self.ignored={parts=parts}
  api.log('Barro profundo: el Cazador ignora a Six en el pantano: '..(#names>0 and table.concat(names,', ') or 'nada que apagar'))
 elseif not on and self.ignored then
  local ignored=self.ignored
  self.ignored=nil
  for _,part in ipairs(ignored.parts) do self:reveal(part) end
  api.log('Barro profundo: el Cazador vuelve a ver a Six')
 end
end

function Mud:step(first,second,now,events)
 local api=self.api
 self.first,self.second=first,second
 local source=StaticFindObject(sourcePath)
 if not api.live(source) or not api.live(first) or not api.live(second) then return self:reset() end
 local address=source:GetAddress()
 if self.source~=address then
  self:reset()
  self.source,self.spawns,self.exhausted=address,0,nil
 end
 self:pin(source,first,1,'el barro del nivel')
 local isSix=false
 pcall(function()isSix=second:GetFullName():find('BP_SixPawn_C',1,true)~=nil end)
 local wanted=not api.ignoreSix or api.ignoreSix()
 self:ignoreSix({second,self.proxy},not events and isSix and wanted)
 if not events then return self:release() end
 if self.kept~=address and api.native:routeActor(address,'p1') then
  self.kept=address
  api.log('Barro profundo: el barro del nivel responde siempre P1')
 end
 self:watchLevel(source,first,second,now)
 if not api.live(self.copy) then self.copy=nil;self:spawn(source,first,now) end
 if api.live(self.copy) then self:pin(self.copy,second,2,'la copia') end
end

function Mud:update(first,second,path,now,events,proxy)
 self.proxy=proxy
 if not path or not path:find('/Game/Levels/Wilderness/',1,true) then
  if self.copy or self.source then self:reset() end
  return
 end
 pcall(self.watch,self,now)
 local ok,err=pcall(self.step,self,first,second,now,events)
 if not ok and self.error~=err then
  self.error=err
  self.api.log('Barro profundo: '..tostring(err))
 end
end

function Mud:describe(value)
 local api=self.api
 local ok,object=pcall(function()return value:get()end)
 if not ok then object=value end
 local kind=type(object)
 if kind=='number' or kind=='boolean' or kind=='string' or object==nil then return tostring(object) end
 local named,name=pcall(function()return object:GetFullName()end)
 if not named or type(name)~='string' then return kind end
 local who=self:who(object,self.first,self.second)
 if who=='P1' or who=='P2' then return who end
 if self.copy and api.same(object,self.copy) then return 'copia' end
 return name:match('([%w_]+)$') or name
end

-- Dueño (P1, P2 o nada) de la pizarra que avisó del agacharse.
function Mud:owner(wrapper)
 local api=self.api
 local address=wrapper:GetAddress()
 for index,pawn in ipairs({self.first,self.second}) do
  if api.live(pawn) then
   local board=api.native.pawnBoard and api.native:pawnBoard(pawn:GetAddress())
   if board==address then return pawn,index end
  end
 end
 if not self.unknownBoard then
  self.unknownBoard=true
  local ok,name=pcall(function()return wrapper:GetFullName()end)
  api.log('Barro profundo: pizarra de agacharse sin dueño conocido: '..tostring(ok and name or address))
 end
end

-- Cada volumen escucha el agacharse de los dos Monos y gana el último aviso.
-- Si el aviso era del otro Mono, se repite con la pizarra del que sigue.
function Mud:crouchChanged(volume,wrapper,key)
 local api=self.api
 if self.replaying or not self.kept then return end
 if not api.live(volume) or not api.live(wrapper) then return end
 local mine=self.source and volume:GetAddress()==self.source or (self.copy and api.same(volume,self.copy))
 if not mine then return end
 local pawn,index=self:owner(wrapper)
 if not pawn then return end
 self.boards[index]=wrapper
 local followed=volume.ControlledPawn
 if api.same(followed,pawn) then return end
 local want=api.same(followed,self.first) and 1 or (api.same(followed,self.second) and 2 or nil)
 local board=want and self.boards[want]
 if not api.live(board) then return end
 self.replaying=true
 local ok,err=pcall(function()volume:CrouchAmountChanged(board,key)end)
 self.replaying=false
 self.fixes=(self.fixes or 0)+1
 if not ok and self.fixError~=tostring(err) then
  self.fixError=tostring(err)
  api.log('Barro profundo: no se pudo repetir el agacharse: '..tostring(err))
 elseif ok and (self.fixes<=3 or self.fixes%200==0) then
  api.log('Barro profundo: agacharse de P'..index..' ignorado en el volumen de P'..want..' ('..self.fixes..' veces)')
 end
end

-- Engancha las funciones del pantano cuando su clase ya está cargada.
function Mud:watch(now)
 local api=self.api
 if self.nextWatch and now<self.nextWatch and now>=self.nextWatch-2 then return end
 self.nextWatch=now+2
 local fix=volume..'CrouchAmountChanged'
 if not self.hooks[fix] then
  local ok,err=pcall(function()
   if not api.live(StaticFindObject(fix)) then return end
   RegisterHook(fix,function()end,function(ctx,wrapper,key)
    local ok,problem=pcall(function()self:crouchChanged(ctx:get(),wrapper:get(),key:get())end)
    if not ok and self.fixError~=tostring(problem) then
     self.fixError=tostring(problem)
     api.log('Barro profundo: '..tostring(problem))
    end
   end)
   self.hooks[fix]=true
   api.log('Barro profundo: cada volumen atiende solo el agacharse del Mono que sigue')
  end)
  if not ok then self.hooks[fix]=true;api.log('Barro profundo: sin gancho de agacharse: '..tostring(err)) end
 end
 if not api.trace or not api.trace() then return end
 for _,path in ipairs(traced) do
  if not self.hooks['trace '..path] then
   local ok,err=pcall(function()
    if not api.live(StaticFindObject(path)) then return end
    local name=path:match(':(.+)$')
    RegisterHook(path,function(ctx,...)
     local args={...}
     pcall(function()
      local parts={self:describe(ctx)}
      for i=1,#args do parts[#parts+1]=self:describe(args[i]) end
      local line=table.concat(parts,' ')
      local key=name..' '..line
      local clock=os.clock()
      if self.said[key] and clock-self.said[key]<1 then return end
      self.said[key]=clock
      api.log('Pantano: '..name:gsub('BndEvt__',''):sub(1,60)..' | '..line)
     end)
    end)
    self.hooks['trace '..path]=true
   end)
   if not ok then self.hooks['trace '..path]=true;api.log('Pantano: sin gancho en '..path..': '..tostring(err)) end
  end
 end
end

function Mud:state(first,second)
 local api=self.api
 local parts={}
 local source=StaticFindObject(sourcePath)
 if api.live(source) then
  parts[#parts+1]='barro sigue a '..self:who(source.ControlledPawn,first,second)..' sumergido='..tostring(source.bSubmerged)
 end
 if api.live(self.copy) then
  parts[#parts+1]='copia sigue a '..self:who(self.copy.ControlledPawn,first,second)..' sumergido='..tostring(self.copy.bSubmerged)
 end
 if self.kept then parts[#parts+1]='barro del nivel fijado a P1' end
 return parts
end

function Mud:release()
 local api=self.api
 self:unrouteLevel()
 self:unhide()
 local copy=self.copy
 self.copy=nil
 if self.kept then
  local kept=self.kept
  self.kept=nil
  pcall(function()api.native:routeActor(kept,false)end)
  local reads=api.native.keepReads and api.native:keepReads()
  api.log('Barro profundo: el barro del nivel deja de fijarse a P1 ('..tostring(reads or '?')..' consultas)')
 end
 if api.live(copy) then
  pcall(function()api.native:routeActor(copy:GetAddress(),false)end)
  pcall(function()copy:K2_DestroyActor()end)
  api.log('Barro profundo: copia de P2 retirada')
 end
end

function Mud:reset()
 self:release()
 if self.ignored then pcall(self.ignoreSix,self,nil,false) end
 self.source,self.spawnedAt=nil,nil
 self.boards={}
end

return Mud
