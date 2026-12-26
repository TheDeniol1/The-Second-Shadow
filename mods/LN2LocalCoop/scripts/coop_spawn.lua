-- Checkpoint lifecycle. Session settings belong to the caller, never to a Pawn.
local S={};S.__index=S
-- Espera normal antes de crear a P2. La aparición rápida la cambia por ver a P1
-- quieto unos fotogramas seguidos, con un mínimo corto; nunca espera más que esto.
S.settle=0.35
S.quickSettle=0.1
S.stillFrames=3
S.stillDistance=50
function S.new(api)return setmetatable({api=api,phase='off'},S)end
function S:enable(early)
 self.enabled=true;self.early=early;self.replay=early
 self.quick=false;self.level=nil
 self.phase='waiting';self.stableAt=nil;self.primary=nil;self.pending=nil
end
-- Back at the main menu with co-op still on: the next game may be a new one,
-- so its intro must be handled as if co-op had been turned on from the menu.
function S:rearm()
 self.level=nil
 if not self.enabled or self.early then return false end
 self.early=true;self.replay=true
 return true
end
function S:disable()
 if self.enabled then self.api.cancel()end
 self.enabled=false;self.phase='off';self.primary=nil;self.pending=nil;self.plan=nil
end
function S:invalidate(first)
 if not self.enabled or self.pending then return end
 self.pending={first=self.primary or first}
 if self.api.invalidate then self.api.invalidate() end
 self.api.cleanup();self.phase='waiting';self.stableAt=nil;self.replay=true;self.plan=nil
end
function S:confirmReload(first)
 if self.pending and not self.pending.confirmed and self.api.same(first,self.pending.first) then
  self.pending.confirmed=true
  return true
 end
end
function S:observe(first)
 if self.pending and self.api.live(first)and not self.api.alive(first)then self.pending.sawDeath=true end
end
-- Aparición rápida (opcional): solo al volver a un punto de control de la zona
-- donde P2 ya estaba jugando. Al llegar a otra zona o empezar partida nueva se
-- mantiene la espera normal, porque el juego aún puede estar cargando.
function S:pace(first,now)
 local api=self.api
 self.still,self.lastAt,self.found,self.sawPose=0,nil,nil,nil
 self.bornAt=now
 local quick=false
 if api.quick and self.level and not self.early then quick=api.quick(first)and api.level(first)==self.level end
 self.quick=quick
 if api.hurry then api.hurry(quick)end
end
function S:steady(first,now)
 local waited=now-self.stableAt
 if waited>=S.settle then return true end
 if not self.quick then return false end
 local at,last=self.api.position(first),self.lastAt
 self.lastAt=at
 if at and last and (at.X-last.X)^2+(at.Y-last.Y)^2+(at.Z-last.Z)^2<S.stillDistance^2 then self.still=self.still+1
 else self.still=0 end
 return waited>=S.quickSettle and self.still>=S.stillFrames
end
-- Cómo está P1: 'asleep', 'waking', 'up' u otra cosa. Recién nacido puede no
-- haberse tumbado todavía: 'up' solo vale si ya se le vio dormir o pasó medio segundo.
function S:primaryPose(first,plan,now)
 local pose=self.api.primaryPose(first,plan)
 if pose=='asleep' or pose=='waking' then self.sawPose=true end
 if pose=='up' and not self.sawPose and now-self.bornAt<.5 then return 'unknown' end
 return pose
end
function S:activate()
 self.phase='active';self.plan=nil
 if self.api.level then self.level=self.api.level(self.primary)end
end
function S:wake(now)
 self.wakeLength=self.api.wake(self.plan)or 0
 self.phase='waking';self.since=now
end
function S:update(first,ready,paused,intent,now)
 if not self.enabled then return false end
 local api=self.api
 self:observe(first)
 if not api.live(first)then self.stableAt=nil;return false end
 local resumed
 if self.pending then
  if not api.alive(first)then self.pending.sawDeath=true;return false end
  if self.pending.first and api.same(first,self.pending.first)
   and not (self.pending.confirmed or self.pending.sawDeath) then return false end
  self.pending=nil
  resumed=true
 end
 if not api.same(first,self.primary)then
  if self.primary then api.cleanup();self.replay=true end
  self.primary=first;self.phase='waiting';self.stableAt=nil;self.plan=nil
  if api.born then api.born(first)end
  self:pace(first,now)
 elseif resumed then
  if api.born then api.born(first)end
  self:pace(first,now)
 end
 if not ready or not api.alive(first)then self.stableAt=nil;return false end
 if paused then return false end
 if self.phase=='waiting'then
  self.stableAt=self.stableAt or now
  if not self:steady(first,now)then return false end
  local plan=self.found or self.replay and api.plan(first,self.early,now)or nil
  if plan and plan.defer then return false end
  if self.quick then
   self.found=plan
   if plan then self:primaryPose(first,plan,now)end
  end
  if not api.ensure()then return false end
  self.plan,self.found=plan,nil
  self.early=false;self.replay=false
  if self.plan then
   if self.plan.intro then api.hide(true);self.phase='intro_wait'
   -- P1 ya está en pie: P2 aparece también de pie en vez de tumbarse a su lado.
   elseif self.quick and self:primaryPose(first,self.plan,now)=='up'then self.phase='placing'
   else api.sleep(self.plan);self.phase='sleeping';self.since=now end
  elseif self.quick then self.phase='placing'
  else self:activate()end
 end
 if not api.present()then
  self.phase='waiting';self.stableAt=nil;self.replay=true;return false
 end
 if self.phase=='intro_wait'then
  if api.primaryFinished(first,self.plan)then
   api.placeIntro(self.plan);api.hide(false);self:wake(now)
  end
 elseif self.phase=='sleeping'then
  if self.quick then
   -- Se levanta a la vez que P1, o antes si P2 pulsa una tecla. Nunca sin suelo.
   local pose=self:primaryPose(first,self.plan,now)
   if api.settled(first,now)and (intent or self.plan.immediate or pose=='waking'or pose=='up')then self:wake(now)end
  elseif now-self.since>=0.35 and (intent or self.plan.immediate)then self:wake(now)end
 elseif self.phase=='placing'then
  if api.settled(first,now)then self:activate()end
 elseif self.phase=='waking'then
  local elapsed=now-self.since
  if elapsed>=0.15 and not api.playing()then
   if api.complete then api.complete()end
   self:activate()
  elseif elapsed>self.wakeLength+1 then
   -- Release only our own sequence if a native completion signal is missed.
   api.cancel();self:activate()
  end
 end
 return self.phase=='active'
end
function S:status()
 local waiting=self.phase=='waiting' or self.quick and (self.phase=='sleeping' or self.phase=='placing')
 if waiting and self.api.waitingForRoom and self.api.waitingForRoom() then
  return 'P1: busca suelo libre para el jugador 2'
 end
 if self.phase=='sleeping'then return 'Jugador 2: pulsa una de tus teclas para levantarte'end
 if self.phase=='intro_wait'then return 'El jugador 2 está a punto de aparecer'end
 if self.phase=='waking'then return 'El jugador 2 se está levantando'end
 return 'Cargando el punto de control'
end
return S
