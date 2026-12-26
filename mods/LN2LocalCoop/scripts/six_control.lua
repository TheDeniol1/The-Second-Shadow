local Actions=require('mono_actions')
local Abilities=require('six_abilities')
local Six={};Six.__index=Six

Six.refusal='Six se niega a usar el arma'
local refusalTime=3

local function weaponOf(c,pickup)
 local ok,actor=pcall(function()return pickup:GetOwner()end)
 return ok and c.live(actor) and actor:GetFullName():find('ItemWeapon',1,true)~=nil
end

function Six.new(c)
 local self=setmetatable({c=c,abilities=Abilities.new(c)},Six)
 self.actions=Actions.new({
  key=c.key,
  start=function(a,key)a:BlueprintStartAction(key)end,
  hold=function(a,key)a:BlueprintHoldAction(key)end,
  stop=function(a,key)a:BlueprintStopAction(key)end,
  crouch=c.crouch,
  use=function(a,held)
   if held then
    local pawn=a.mPawnSelf
    local interface=pawn:GetPlayerPickupInterface()
    local pickup=c.live(interface) and interface:GetCurrentlyHeldPickup() or nil
    if not (c.live(pickup) and c.same(pickup:GetHolderIfHeld(),pawn)) then return end
    -- The story's Six has no weapon swing: she lets the weapon go instead.
    if weaponOf(c,pickup) then
     -- ForceDrop(isThrown): a plain drop, never a throw. A failure only skips it.
     local ok,err=pcall(function()pickup:ForceDrop(false)end)
     if not ok then c.log('Jugar como Six: no se pudo soltar el arma: '..tostring(err));return end
     self.refusedAt=os.clock()
     c.log('Jugar como Six: Six suelta el arma; no sabe usarla')
    elseif pickup.mCanThrow then pickup:TryThrow() end
   end
  end,
 })
 return self
end

function Six:noticeText()
 local at=self.refusedAt
 if at and os.clock()>=at and os.clock()-at<refusalTime then return Six.refusal end
 return self.abilities:noticeText()
end

function Six:actor()
 local pair=self.pair
 if pair and self.c.live(pair.actor) then return pair.actor end
end

function Six:stop()
 local ai=self.ai
 if not ai or not self.c.live(ai.animator) or not self.c.same(ai.animator.mPawnSelf,ai.actor) then
  self.actions:release(nil);return
 end
 self.actions:release(ai.animator)
 ai.animator:ClearMoveInput()
 ai.animator:SetRawMoveInput({X=0,Y=0,Z=0})
end

function Six:restoreAI()
 local ai=self.ai
 if not ai then return end
 local c=self.c
 local function restore(fn,...)
  local ok,err=pcall(fn,...)
  if not ok then c.log('Jugar como Six: error al restaurar la IA: '..tostring(err)) end
 end
 restore(self.stop,self)
 self.ai=nil
 self.actions:release(nil)
 if c.live(ai.brain) then restore(function()ai.brain.mAllowEventDriven=ai.events end) end
 for _,component in ipairs(ai.components) do
  local object=component.object
  if c.live(object) then restore(object.SetComponentTickEnabled,object,component.tick) end
 end
 if c.live(ai.animator) and c.same(ai.animator.mPawnSelf,ai.actor) then
  restore(ai.animator.SetMoveSpeedRate,ai.animator,ai.speed)
 end
end

function Six:restore()
 self:restoreAI()
 self.override,self.assist,self.climb,self.fall,self.drop,self.entranced=nil,nil,nil,nil,nil,nil
 local pair=self.pair
 self.pair=nil
 if not pair or not self.c.live(pair.proxy) then return end
 local proxy=pair.proxy
 if self.c.live(pair.movement) and self.c.same(proxy.CharacterMovement,pair.movement) then
  local mode=pair.mode
  -- A grip or a custom climb belongs to the space Mono was in before the handover.
  if mode~=0 then pair.movement:SetMovementMode(3,0) end -- Falling, recheck the floor at Six's position.
 end
 proxy:SetActorEnableCollision(pair.collision)
 proxy:SetActorHiddenInGame(pair.hidden)
end

function Six:mirror()
 local pair=self.pair
 local at=pair.actor:K2_GetActorLocation()
 local from=pair.proxy:K2_GetActorLocation()
 if math.abs(at.X-from.X)+math.abs(at.Y-from.Y)+math.abs(at.Z-from.Z)>0.1 then
  pair.proxy:K2_SetActorLocation(at,false,{},true)
 end
 if not pair.proxy.bHidden then pair.proxy:SetActorHiddenInGame(true) end
end

function Six:orders(brain)
 local c=self.c
 local loadouts=brain.mPatternLoadouts
 for i=1,#loadouts do
  local loadout=loadouts[i]
  if c.live(loadout) then
   local analyzers=loadout.mAnalyzers
   for j=1,#analyzers do
    local analyzer=analyzers[j]
    if c.live(analyzer) and analyzer:GetFullName():match('^OrdersAnalyzer ') then
     local patterns=loadout.mPatterns
     for k=1,#patterns do
      local pattern=patterns[k]
      if c.live(pattern) and pattern:GetFullName():match('^ProcessScriptedOrdersPattern ') then
       return analyzer,pattern
      end
     end
     return analyzer
    end
   end
  end
 end
end

function Six:takeInput(controller,actor)
 local c=self.c
 local ai={actor=actor,animator=controller.mBodyAnimator,brain=controller.mBrain,
  components={},events=controller.mBrain.mAllowEventDriven,speed=controller.mBodyAnimator:GetMoveSpeedRate()}
 self.ai=ai
 controller.mNavigator:Stop(true)
 for _,object in ipairs({controller.mBrain,controller.mNavigator,actor.PlaypalOutOfBoundsManager}) do
  if c.live(object) then
   ai.components[#ai.components+1]={object=object,tick=object:IsComponentTickEnabled()}
   object:SetComponentTickEnabled(false)
  end
 end
 ai.brain.mAllowEventDriven=false
 ai.animator:SetMoveSpeedRate(1)
 c.log('Jugar como Six: entrada de P2 en '..actor:GetFullName())
 self:traceLook({Six=actor,controlador=controller,animador=ai.animator,cerebro=ai.brain})
 self:stopLooking(controller)
end

-- La IA de Six mira con su Lookinator (del controlador). Al apagar su cerebro
-- para que la mueva P2, el último punto al que miraba (a veces el suelo, a un
-- lado) se quedaba fijo. Se le dice que deje de mirar; la IA vuelve a elegir
-- a dónde mirar cuando recupera a Six.
function Six:stopLooking(controller)
 local c=self.c
 local look
 pcall(function()look=controller.mLookinator end)
 if not c.live(look) then return end
 local ok,err=pcall(function()look:StopLooking()end)
 if not ok and not self.lookFailed then
  self.lookFailed=true
  c.log('Jugar como Six: no se pudo soltar la mirada de la IA: '..tostring(err))
 elseif ok and not self.lookStopped then
  self.lookStopped=true
  c.log('Jugar como Six: la mirada de la IA se suelta al tomar P2 el control')
 end
end

-- Todas las propiedades y funciones de un objeto, para el registro.
function Six:traceObject(label,object)
 local c=self.c
 if not c.live(object) then c.log('Jugar como Six: '..label..' no existe');return end
 local props,funcs={},{}
 local class=object:GetClass()
 local depth=0
 while class and class:IsValid() and depth<4 do
  local owner=class:GetFName():ToString()
  if owner=='Object' or owner=='ActorComponent' then break end
  class:ForEachProperty(function(property)
   local name=property:GetFName():ToString()
   local okValue,value=pcall(function()return object[name] end)
   local shown=''
   if okValue then
    if type(value)=='userdata' then
     local okName,full=pcall(function()return value:GetFullName() end)
     shown=okName and full or 'objeto'
    else shown=tostring(value) end
   end
   props[#props+1]=name..'='..shown
  end)
  class:ForEachFunction(function(fn)funcs[#funcs+1]=fn:GetFName():ToString() end)
  class=class:GetSuperStruct();depth=depth+1
 end
 c.log('Jugar como Six: '..label..' '..object:GetFullName()..' | propiedades: '..table.concat(props,', '))
 c.log('Jugar como Six: '..label..' funciones: '..table.concat(funcs,', '))
end

-- Diagnóstico de "Six no se agacha": con F8, los componentes de Six y de su
-- controlador, y el detalle de los que tienen que ver con agacharse. Así se ve
-- quién vuelve a escribir el valor de agacharse que pone el adaptador.
local sneakWords={'Sneak','Crouch','Stealth','Hand','Follow'}
function Six:traceSneak(groups)
 local c=self.c
 for _,group in ipairs(groups) do
  local names={}
  for _,component in ipairs(group.list or {}) do
   local ok,name=pcall(function()return component:GetClass():GetFName():ToString()end)
   name=ok and name or '?'
   names[#names+1]=name
   for _,word in ipairs(sneakWords) do
    if name:find(word,1,true) then
     pcall(self.traceObject,self,group.label..' componente',component)
     break
    end
   end
  end
  c.log('Jugar como Six: componentes de '..group.label..': '..(#names>0 and table.concat(names,', ') or 'ninguno'))
 end
end

-- Diagnóstico de "Six se queda mirando hacia abajo a un lado": una vez por
-- partida, las propiedades de mirada de Six y de su IA, para saber cuál se
-- queda congelada cuando P2 toma el control.
local lookWords={'Look','Head','Gaze','Focus','Aim'}
function Six:traceLook(objects)
 if self.lookTraced then return end
 self.lookTraced=true
 local c=self.c
 for _,label in ipairs({'Six','controlador','animador','cerebro'}) do
  local object=objects[label]
  local ok,err=pcall(function()
   if not c.live(object) then return end
   local names={}
   local class=object:GetClass()
   local depth=0
   while class and class:IsValid() and depth<8 do
    class:ForEachProperty(function(property)
     local name=property:GetFName():ToString()
     for _,word in ipairs(lookWords) do
      if name:find(word,1,true) then
       local okValue,value=pcall(function()return object[name] end)
       local shown=okValue and type(value)~='userdata' and tostring(value) or ''
       names[#names+1]=name..(shown~='' and ('='..shown) or '')
       break
      end
     end
    end)
    class=class:GetSuperStruct();depth=depth+1
   end
   c.log('Jugar como Six: mirada en '..label..' ('..object:GetFullName()..'): '..(#names>0 and table.concat(names,', ') or 'ninguna'))
   if label=='controlador' then self:traceObject('Lookinator',object.mLookinator) end
  end)
  if not ok then c.log('Jugar como Six: no se pudo leer la mirada en '..label..': '..tostring(err)) end
 end
end

function Six:sync(second,proxy,first,paused,scene,ready,intent,now)
 local c=self.c
 if not (c.live(proxy) and c.live(first) and c.live(second) and c.live(second.Player)
  and second.Player.ControllerId==1 and c.same(second.Pawn,proxy) and c.same(proxy.Controller,second)
  and c.world(first,proxy) and not c.same(first.Pawn,proxy)) then self:restore();return end

 self.primary=first.Pawn
 local story=c.storyPawn(proxy)
 local pair=self.pair
 if pair and (not c.same(proxy,pair.proxy) or not c.same(story,pair.actor)) then
  self:restore();pair=nil
 end
 if not c.live(story) or ((story.bHidden or not story:IsAlive()) and not (pair and scene)) then
  -- Six desaparece justo después de que la tele la hipnotice: es el secuestro.
  if self.entranced and not self.taken then
   self.taken=true
   c.log('Jugar como Six: la historia se lleva a Six tras la tele (secuestro)')
  end
  self:restore();return
 end
 if not pair then
  self.taken=nil
  local movement=proxy.CharacterMovement
  if not c.live(movement) then return end
  c.park()
  pair={actor=story,proxy=proxy,movement=movement,mode=movement.MovementMode,
   hidden=proxy.bHidden,collision=proxy:GetActorEnableCollision()}
  self.pair=pair
  proxy:SetActorHiddenInGame(true)
  proxy:SetActorEnableCollision(false)
  movement:StopMovementImmediately()
  movement:SetMovementMode(0,0)
 end
 self:mirror()

 local controller,control=story.Controller,story.mAnimationControlComponent
 local prepared=c.live(controller) and c.same(controller.Pawn,story)
  and c.live(controller.mBodyAnimator) and c.same(controller.mBodyAnimator.mPawnSelf,story)
  and c.live(controller.mBodyAnimator.mFlowControl)
  and c.live(controller.mBrain) and c.live(controller.mNavigator)
 if not prepared then self:restoreAI();return story end
 if not c.same(pair.controller,controller) or not c.same(pair.brain,controller.mBrain)
  or (self.ai and not c.same(self.ai.animator,controller.mBodyAnimator)) then
  self:restoreAI()
  pair.controller=controller
  pair.brain=controller.mBrain
  pair.orders,pair.orderPattern=self:orders(controller.mBrain)
 end
 local orders=pair.orders
 local scripted=(c.live(orders) and (c.live(orders.mNextScriptedOrder) or #orders.mQueuedScriptedOrders>0))
  or (c.live(pair.orderPattern) and c.live(pair.orderPattern.mOrderBeingProcessed))
 self.ordered=scripted and true or false
 local primaryControl=first.Pawn.mAnimationControlComponent
 local primaryAsset=c.live(primaryControl) and primaryControl.mCurrentAnimStateAsset or nil
 local cooperativeScene=c.live(primaryAsset) and primaryControl:IsPlayingOverrideAnimation()
  and primaryAsset:GetFullName():find('_CoOp_',1,true)
 local blocked=scene or cooperativeScene or controller:IsMoveInputIgnored()
  or (c.live(control) and control:IsPlayingOverrideAnimation() and not (c.ownsAssist and c.ownsAssist(story)))
 local reason=(not ready and 'preparando') or (scripted and 'orden de la historia') or (scene and 'escena')
  or (cooperativeScene and 'escena cooperativa') or (controller:IsMoveInputIgnored() and 'entrada bloqueada por el juego')
  or (blocked and 'animacion del juego') or nil
 if reason=='animacion del juego' and c.live(control) then
  local asset=control.mCurrentAnimStateAsset
  self.animation=c.live(asset) and asset:GetFullName() or nil
 else self.animation=nil end
 -- Six hipnotizada por un televisor (ANIM_Six_TVEvent_*): la orden que sigue
 -- la lleva hasta el Hombre Delgado, que se la lleva. Si P2 la recupera, el
 -- secuestro no ocurre y la historia se rompe. Dura hasta que no quede orden.
 now=now or os.clock()
 local storyAsset=c.live(control) and control:IsPlayingOverrideAnimation() and control.mCurrentAnimStateAsset or nil
 if c.live(storyAsset) and storyAsset:GetFullName():find('TVEvent',1,true) then
  if not self.entranced then c.log('Jugar como Six: Six hipnotizada por la tele; la red de seguridad espera a la historia') end
  self.entranced=now
 elseif self.entranced and (scripted or blocked) then
  self.entranced=now
 elseif self.entranced and now-self.entranced>=Six.entrancedClear then
  self.entranced=nil
  c.log('Jugar como Six: termina la orden de la tele')
 end
 reason=self:guard(reason,scene or cooperativeScene,intent,now,first.Pawn,story,controller)
 self:note(reason,now)
 if reason then
  self:restoreAI()
 elseif paused then
  if not pair.paused then self:stop() end
 elseif not self.ai then
  self:takeInput(controller,story)
 end
 pair.paused=paused
 return story
end

-- Red de seguridad de Six (P2), como la de P1.
-- 1. Si una orden de la historia o un bloqueo de entrada del juego deja a P2
--    sin Six mientras intenta moverse durante Six.rescueAfter segundos, fuera
--    de una escena, P2 toma el control. Cuando P2 deja de tocar los controles
--    durante Six.idleReturn segundos, la orden vuelve a la historia.
-- 2. Si P2 empuja contra una escalera o una pared para trepar sin avanzar y P1
--    está más arriba, la IA de Six (que sabe subir) la lleva hasta P1 y
--    después devuelve el control.
Six.rescueAfter=6
Six.idleReturn=3
Six.entrancedClear=2 -- segundos sin orden ni animación para dar por terminada la tele
Six.climbAfter=1.5
Six.climbLimit=8
Six.climbHeight=120
Six.climbReach=700
local overridable={['orden de la historia']=true,['entrada bloqueada por el juego']=true}
local function location(c,actor)
 if not c.live(actor) then return end
 local ok,at=pcall(actor.K2_GetActorLocation,actor)
 return ok and at or nil
end
function Six:guard(reason,scene,intent,now,primary,story,controller)
 local c=self.c
 if intent then self.intentAt=now end
 if scene then
  if self.override then c.log('Jugar como Six: escena; la red de seguridad devuelve Six al juego') end
  self.override,self.assist,self.climb=nil,nil,nil
  return reason
 end
 local assist=self.assist
 if assist then
  if assist.why then -- prestada a su IA un momento (elevadores)
   if now<assist.untl and now>=assist.untl-assist.seconds then return reason or assist.why end
   self.assist=nil
   return reason
  end
  local a,b=location(c,story),location(c,primary)
  local done=not (a and b) or now>=assist.untl or math.abs(b.Z-a.Z)<60
  if done then
   self.assist=nil
   c.log('Jugar como Six: la ayuda para trepar termina'..((a and b and math.abs(b.Z-a.Z)<60) and ' junto a P1' or ' (tiempo agotado)'))
  else return reason or 'ayuda para trepar' end
 end
 local override=self.override
 if override then
  if not reason or not overridable[reason] then
   self.override=nil
  elseif now-(self.intentAt or now)>=Six.idleReturn then
   self.override=nil
   c.log('Jugar como Six: P2 suelta los controles; la orden vuelve a la historia ('..reason..')')
   return reason
  else return nil end
 end
 if reason and overridable[reason] and intent and self.reason==reason and self.reasonSince
  and now-self.reasonSince>=Six.rescueAfter and not (self.entranced and reason=='orden de la historia') then
  self.override={reason=reason}
  if reason=='entrada bloqueada por el juego' and c.live(controller) then
   pcall(function()controller:ResetIgnoreMoveInput()end)
  end
  c.log(string.format('Jugar como Six: red de seguridad, P2 toma el control tras %d s (%s)',Six.rescueAfter,reason))
  return nil
 end
 return reason
end

-- La IA de Six la lleva durante unos segundos, por ejemplo para entrar en un elevador.
function Six:lend(seconds,why,now)
 if not self.pair then return false end
 self.override,self.climb=nil,nil
 self.assist={untl=now+seconds,seconds=seconds,why=why}
 return true
end

-- P2 controla a Six y empuja sin avanzar: ¿hay que pedir ayuda a la IA?
function Six:watchClimb(input,now)
 local c,ai=self.c,self.ai
 local pushing=input and (math.abs(input.x or 0)+math.abs(input.y or 0)>.5 or input.jump)
 local at=ai and location(c,ai.actor)
 local primary=location(c,self.primary)
 if not (pushing and at and primary) then self.climb=nil;return end
 local dx,dy=primary.X-at.X,primary.Y-at.Y
 if primary.Z-at.Z<Six.climbHeight or dx*dx+dy*dy>Six.climbReach*Six.climbReach then self.climb=nil;return end
 local climb=self.climb
 if not climb or math.abs(at.X-climb.at.X)+math.abs(at.Y-climb.at.Y)+math.abs(at.Z-climb.at.Z)>40 then
  self.climb={at={X=at.X,Y=at.Y,Z=at.Z},since=now};return
 end
 if now-climb.since>=Six.climbAfter then
  self.climb=nil
  self.assist={untl=now+Six.climbLimit}
  c.log(string.format('Jugar como Six: no puede trepar hasta P1 (%.0f más arriba); la IA de Six la lleva',primary.Z-at.Z))
  self:restoreAI()
 end
end

-- Six no puede morir, y mientras P2 la controla su gestor de límites está
-- apagado: si cae por un precipicio se quedaría fuera del nivel, o en un suelo
-- muy abajo del que no puede volver. Se mide la caída de la propia Six (desde
-- el punto más alto antes de caer): si cae Six.dropDepth o más y queda al
-- menos Six.belowP1 por debajo de P1 durante Six.fallTime segundos (cayendo
-- o ya en el suelo), vuelve junto a P1. Sin caída, también vuelve si se queda
-- Six.lostDepth por debajo de P1 durante Six.lostTime.
Six.fallTime=1
Six.dropDepth=500
Six.belowP1=300
Six.lostTime=3
Six.lostDepth=3000
function Six:fell(now)
 local c,ai=self.c,self.ai
 local at=ai and location(c,ai.actor)
 local primary=location(c,self.primary)
 if not (at and primary) then self.fall,self.drop=nil,nil;return false end
 local below=primary.Z-at.Z
 local ok,mode=pcall(function()return ai.actor.CharacterMovement.MovementMode end)
 local falling=ok and mode==3
 local drop=self.drop
 if falling then
  if not drop or drop.landed then drop={top=at.Z,mode=mode};self.drop=drop end
  if at.Z>drop.top then drop.top=at.Z end
 elseif drop and not drop.landed then
  drop.landed=true
 end
 local dropped=drop and drop.top-at.Z or 0
 if drop and drop.landed and dropped<Six.dropDepth then self.drop,drop,dropped=nil,nil,0 end
 if drop and dropped>=Six.dropDepth and not drop.logged then
  drop.logged=true
  c.log(string.format('Jugar como Six: Six cayó %.0f (modo %s), %.0f por debajo de P1',dropped,tostring(mode),below))
 end
 -- Diagnóstico: una vez cada vez que Six queda muy por debajo de P1.
 if below>=Six.dropDepth and not self.deepLogged then
  self.deepLogged=true
  c.log(string.format('Jugar como Six: Six %.0f por debajo de P1 (modo %s, caída medida %.0f)',below,tostring(mode),dropped))
 elseif below<Six.belowP1 then self.deepLogged=nil end
 local kind=(dropped>=Six.dropDepth and below>=Six.belowP1 and 'cae') or (below>=Six.lostDepth and 'abajo') or nil
 local fall=self.fall
 if not kind then self.fall=nil;return false end
 if not fall or fall.kind~=kind then self.fall={kind=kind,since=now};return false end
 if now-fall.since<(kind=='cae' and Six.fallTime or Six.lostTime) then return false end
 if not fall.logged then
  fall.logged=true
  c.log(string.format('Jugar como Six: Six %s %.0f por debajo de P1; vuelve junto a P1',
   kind=='cae' and 'cayó y está' or 'se quedó',below))
 end
 return true
end
-- Si no se pudo mover (pausa, escena...), se vuelve a intentar pasado un rato.
function Six:landed(ok,now)
 if ok then self.drop=nil end
 if ok or not self.fall then self.fall=nil else self.fall.since=now end
end

-- Registro para los informes de "Six no se mueve": por qué P2 no tiene el
-- control, solo si dura más de unos segundos.
Six.reportAfter=4
function Six:note(reason,now)
 now=now or os.clock()
 if reason~=self.reason then
  if self.reasonLogged and not reason then self.c.log('Jugar como Six: P2 recupera el control de Six') end
  self.reason,self.reasonSince,self.reasonLogged=reason,now,false
 elseif reason and not self.reasonLogged and now-self.reasonSince>=Six.reportAfter then
  self.reasonLogged=true
  self.c.log(string.format('Jugar como Six: P2 lleva %d s sin controlar a Six (%s)',Six.reportAfter,reason)
   ..(reason=='animacion del juego' and self.animation and (': '..self.animation) or ''))
 end
end

-- Diagnóstico de "el Cazador ve a Six agachada": mientras P2 pulsa agacharse,
-- cada 2 segundos la altura de la cápsula de Six (80 agachada) y si el juego la
-- da por escondida en la hierba o el agua. También al soltar.
function Six:watchCrouch(input,now)
 local held=input.sneak==true
 if not held and not self.crouchWatch then return end
 if held and self.crouchWatch and now-self.crouchWatch<2 then return end
 local pressed=held and not self.crouchWatch
 self.crouchWatch=held and now or nil
 local actor=self.ai and self.ai.actor
 local c=self.c
 local ok,line=pcall(function()
  local height=actor.CapsuleComponent:GetScaledCapsuleHalfHeight()
  local foliage=actor.BPC_PlayerFoliageHandler
  local hidden,grass='?','?'
  if c.live(foliage) then hidden,grass=tostring(foliage.Hidden),tostring(foliage.InGrassLocomotion) end
  local allowed=pressed and ' | '..self.abilities:describe(self.ai) or ''
  return string.format('agacharse=%s altura=%.1f escondida=%s en hierba=%s',tostring(held),height,hidden,grass)..allowed
 end)
 c.log('Jugar como Six: '..(ok and line or ('no se pudo leer el agacharse: '..tostring(line))))
end

function Six:update(direction,input,now)
 local ai=self.ai
 if not ai then return end
 self:watchClimb(input,now or os.clock())
 pcall(self.watchCrouch,self,input,now or os.clock())
 ai=self.ai
 if not ai then return end
 input=self.abilities:update(ai,self.primary,input,now or os.clock())
 local a=ai.animator
 local x,y=input.x,input.y
 local length=math.sqrt(x*x+y*y)
 if length>1 then x,y=x/length,y/length end
 if x==0 and y==0 then a:ClearMoveInput() else a:SetMoveInput(direction) end
 a:SetRawMoveInput({X=y,Y=x,Z=0})
 self.actions:update(a,input,now or os.clock())
end

return Six
