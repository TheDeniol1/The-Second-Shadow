-- Native per-pawn animation adapter. Never activates spawners or puzzle events.
local N={};N.__index=N
local checkpointEvent='/Game/GameplayLogic/Spawn/BP_HeliosPlayerStart.BP_HeliosPlayerStart_C:EventPlayerSpawned'
local spawnDirections={{0,1},{0,-1},{-1,0},{1,0},{-.8,.8},{-.8,-.8}}
local sameSpot={{0,0}}
-- Aparición rápida: el camino de P1 a P2 también vale por encima de un desnivel que
-- un Mono sube andando. En los registros, con P1 tumbado ningún lado valía hasta que
-- se incorporaba y su posición subía 21 unidades: a ras de suelo el camino se tapa.
local stepUp=30
-- Cada cuánto se busca suelo y cuándo se avisa a P1 de que hace falta sitio.
local quickProbe,floatNotice=.1,2
function N.new(context)return setmetatable({c=context},N)end
function N:installCheckpointWatch(now,confirm)
 local c=self.c
 if self.checkpointHook or (self.checkpointScan and now>=self.checkpointScan and now-self.checkpointScan<.5) then return end
 self.checkpointScan=now
 local ok,err=pcall(function()
  if not c.live(StaticFindObject(checkpointEvent)) then return end
  RegisterHook(checkpointEvent,function(ctx,player)
   if not c.session.enabled then return end
   local worked,problem=pcall(function()
    local pc=c.p1()
    local first,point=player:get(),ctx:get()
    if not (pc and c.same(first,pc.Pawn) and c.world(point,first)) then return end
    self.checkpoint={pawn=first,start=point}
    self.searchedAt,self.searchSince,self.cachedPlan=nil,nil,nil
    confirm(first)
   end)
   if not worked and self.checkpointError~=problem then
    self.checkpointError=problem
    c.log('Registro del punto de control: '..tostring(problem))
   end
  end)
  self.checkpointHook=true
 end)
 if not ok and self.checkpointHookError~=err then
  self.checkpointHookError=err
  c.log('Enlace del punto de control: '..tostring(err))
 end
end
function N:gameState(pc)
 local c=self.c
 local lib=StaticFindObject('/Script/Helios.Default__WidgetHelper')
 if c.live(pc) and c.live(lib) then return lib:GetHeliosGameState(pc) end
end
function N:playingGame(pc)
 return self:gameState(pc)==5 -- EHeliosGameState::Playing
end
function N:sixFinale(pc,playing)
 local c=self.c
 if not c.session.playAsSix or self:gameState(pc)==4 then
  self.sixFinaleWorld=nil
  return false
 end
 if not playing or not c.live(pc.Pawn) then return false end
 local p=pc.Pawn
 local owner=p:GetWorld()
 if not c.same(owner,self.sixFinaleWorld) then self.sixFinaleWorld=nil end
 if not p:GetFullName():find('/Game/Levels/Transmission/PLVL_Transmission.',1,true) then return false end
 local control=p.mAnimationControlComponent
 local asset=c.live(control) and control.mCurrentAnimStateAsset or nil
 local lastHit=false
 if c.live(asset) and control:IsPlayingOverrideAnimation() then
  local animation=asset:GetFullName():match('%.([^%.]+)$')
  -- The wake-up follows the last hit. The stumble identifies a direct load
  -- at the last bridge, where the last-hit animation has already passed.
  if animation=='ANIM_Player_WakeUpAfterLastHitMusicBox'
   or animation=='ANIM_Player_StumbleFallLongTransmission'
   or animation=='ANIM_Player_GapHelpSixBetrayal' then
   lastHit=animation=='ANIM_Player_WakeUpAfterLastHitMusicBox' and not c.same(owner,self.sixFinaleWorld)
   self.sixFinaleWorld=owner
  elseif animation=='ANIM_Player_HittingMusicBoxRecoil' then
   self.sixFinaleWorld=nil
  end
 end
 return c.same(owner,self.sixFinaleWorld),lastHit
end
function N:ready(pc)
 local c=self.c
 if not self:playingGame(pc)or not c.live(pc.Pawn)then return false end
 local p=pc.Pawn
 return c.live(p.Controller)and c.same(p.Controller,pc)and c.live(pc.PlayerCameraManager)
  and c.live(p.mAnimationControlComponent)and c.live(p.mAnimationOverrideComponent)
  and c.live(p.Mesh)and c.live(p.Mesh:GetAnimInstance())
end
function N:prepareJoin(pc,pawn,primary)
 local c=self.c
 local first=primary.Pawn
 if not c.world(first,pawn) or not first:IsAlive() then return false end
 local now=c.clock(primary)
 local attempt=self.joinAttempt
 if not attempt or not c.same(first,attempt.first) or not c.same(pc,attempt.controller) then
  attempt={first=first,controller=pc}
  self.joinAttempt=attempt
 end
 if not (c.live(first.CharacterMovement) and c.live(pawn.CharacterMovement) and c.live(first.CapsuleComponent)
  and c.live(pawn.CapsuleComponent) and c.live(primary.PlayerCameraManager)) then return false end

 local origin=first:K2_GetActorLocation()
 -- Jugar como Six: P2 lleva a la Six de la historia y su Mono queda oculto y
 -- sin colisión en la posición de Six. No hace falta esperar suelo libre
 -- junto a P1: en la persecución del tren P1 echaba a correr y P2 no llegaba
 -- a aparecer hasta mucho después.
 if c.storySix and c.storySix(first) and pawn:IsAlive() then
  self:joinHidden(pawn,false)
  if not c.same(attempt.placed,pawn) then
   if pawn:K2_SetActorLocation({X=origin.X,Y=origin.Y,Z=origin.Z+25},false,{},true)==false then return false end
   attempt.placed,attempt.placedAt=pawn,now
   c.log('Aparicion de P2: Jugar como Six, P2 toma a Six sin esperar suelo libre')
  end
  return true
 end
 local place=self:surroundings(primary,first,pawn,origin)
 if c.same(attempt.placed,pawn) and pawn:IsAlive() and now>=attempt.placedAt then
  -- Aparición rápida: P2 ya está a la vista; el suelo se confirma mientras duerme.
  if self.quick then return true end
  if now-attempt.placedAt<.2 then return false end
  if place.supported() then return true end
  attempt.placed=nil
 end
 if attempt.nextProbe and now>=attempt.nextProbe-.25 and now<attempt.nextProbe then return false end
 attempt.nextProbe=now+(self.quick and quickProbe or .25)
 local destination=place.floor(not c.same(self.joinHiddenPawn,pawn))
 local stays=not destination and pawn:IsAlive() and place.supported()
 if not (destination or stays) then
  if not attempt.reported then
   c.log('Aparicion de P2: esperando suelo libre cerca de P1');attempt.reported=true;attempt.reportedAt=now
   self:explainGround(first,pawn,origin,place)
  end
  if self.quick and pawn:IsAlive() then
   local beside=place.beside()
   if beside and pawn:K2_SetActorLocation(beside,false,{},true)~=false then
    -- Sin suelo todavía: P2 espera al lado de P1, a su altura y sin caer.
    self:hold(pawn);self:joinHidden(pawn,false)
    attempt.placed,attempt.placedAt,attempt.floating=pawn,now,now
    c.log(string.format('Aparicion rapida de P2: al lado de P1 en %.0f %.0f %.0f, sujeto hasta confirmar el suelo',beside.X,beside.Y,beside.Z))
    return true
   end
  end
  -- Mientras P1 busca sitio, P2 no se ve ni choca: no se solapa con P1 y no se
  -- llega a ver el modelo de Mono antes de aplicar el aspecto de Six.
  self:joinHidden(pawn,true)
  return false
 end
 if not pawn:IsAlive() then
  if not attempt.restarted and c.restartLocal(pc,pawn,primary,destination) then
   attempt.restarted=true
  end
  return false
 end
 if not stays and pawn:K2_SetActorLocation(destination,false,{},true)==false then return false end
 self:joinHidden(pawn,false)
 attempt.placed,attempt.placedAt=pawn,now
 c.log((self.quick and 'Aparicion rapida de P2: sitio libre junto a P1' or 'Aparicion de P2: sitio libre junto a P1 verificado')
  ..(attempt.reportedAt and string.format(' tras %.2f s de espera',now-attempt.reportedAt) or ''))
 return self.quick==true
end
-- Sitios alrededor de P1, vistos con la cámara: primero a su derecha.
function N:surroundings(primary,first,pawn,origin)
 local c=self.c
 local place={}
 local spacing=math.max(100,first.CapsuleComponent:GetScaledCapsuleRadius()+pawn.CapsuleComponent:GetScaledCapsuleRadius()+12)
 local from={X=origin.X,Y=origin.Y,Z=origin.Z+4}
 function place.path(at)return c.clear(pawn,first,from,at)end
 function place.pathOver(at)
  return c.clear(pawn,first,{X=origin.X,Y=origin.Y,Z=origin.Z+stepUp},{X=at.X,Y=at.Y,Z=at.Z+stepUp})
 end
 local function reachable(at)return place.path(at) or self.quick and place.pathOver(at) or false end
 -- P2 está de pie en suelo firme, cerca de P1 y sin una pared entre los dos.
 function place.supported()
  local current=pawn:K2_GetActorLocation()
  local d=(current.X-origin.X)^2+(current.Y-origin.Y)^2
  if d<(spacing-12)^2 or d>260^2 or math.abs(current.Z-origin.Z)>70 then return end
  return c.landing(first,pawn,current,function(at)
   return math.abs(at.Z-current.Z)<=(self.quick and stepUp or 12) and reachable(at)
  end,sameSpot,pawn.CharacterMovement)
 end
 local yaw=math.rad(primary.PlayerCameraManager:GetCameraRotation().Yaw)
 local x,y=math.cos(yaw)*spacing,math.sin(yaw)*spacing
 place.lanes={}
 for _,direction in ipairs(spawnDirections) do
  local forward,right=direction[1],direction[2]
  place.lanes[#place.lanes+1]={forward*x-right*y,forward*y+right*x}
 end
 function place.floor(ownMovement)
  local at=c.landing(first,pawn,origin,reachable,place.lanes)
  -- El suelo se mide con P1; si P1 no puede medirlo ahora, lo mide P2.
  if not at and self.quick and ownMovement then
   at=c.landing(first,pawn,origin,reachable,place.lanes,pawn.CharacterMovement)
  end
  return at
 end
 -- Sin suelo verificado: al lado de P1 y a su altura, si la cápsula cabe.
 function place.beside()
  for _,rise in ipairs({4,stepUp})do
   for _,lane in ipairs(place.lanes)do
    local at={X=origin.X+lane[1],Y=origin.Y+lane[2],Z=origin.Z+rise}
    if c.clear(pawn,first,at) and reachable(at) then return at end
   end
  end
 end
 return place
end
-- Una línea por espera con lo que ve cada lado: hasta ahora el registro decía que
-- P2 esperaba, pero no si faltaba el suelo o si algo tapaba el camino.
function N:explainGround(first,pawn,origin,place)
 local c=self.c
 local ok,text=pcall(function()
  local function capsule(p)return string.format('%.0fx%.0f',p.CapsuleComponent:GetScaledCapsuleRadius(),p.CapsuleComponent:GetScaledCapsuleHalfHeight())end
  local function floor(p,at)
   local found={}
   p.CharacterMovement:K2_FindFloor(at,found)
   local distance=found.bLineTrace and found.LineDist or found.FloorDist
   if not found.bBlockingHit then return 'no' end
   return string.format('%s%.0f',found.bWalkableFloor and '' or 'inclinado ',type(distance)=='number' and distance or -999)
  end
  local parts={string.format('P1 en %.0f %.0f %.0f, capsula %s, movimiento %s, colision %s; capsula P2 %s',origin.X,origin.Y,origin.Z,
   capsule(first),tostring(first.CharacterMovement.MovementMode),tostring(first:GetActorEnableCollision()),capsule(pawn))}
  for i,lane in ipairs(place.lanes)do
   local at={X=origin.X+lane[1],Y=origin.Y+lane[2],Z=origin.Z+24}
   parts[#parts+1]=string.format('%d: suelo P1 %s, suelo P2 %s, hueco %s, camino %s, por encima %s',i,floor(first,at),floor(pawn,at),
    c.clear(pawn,first,at) and 'libre' or 'tapado',place.path(at) and 'libre' or 'tapado',place.pathOver(at) and 'libre' or 'tapado')
  end
  return table.concat(parts,' | ')
 end)
 c.log('Aparicion de P2, por que espera: '..tostring(text))
end
-- P2 se queda quieto en el aire, sin gravedad, hasta que hay suelo donde ponerlo.
function N:hold(pawn)
 self.held=pawn
 pawn.CharacterMovement:StopMovementImmediately()
 pawn.CharacterMovement:SetMovementMode(0,0)
end
function N:release()
 local pawn=self.held;self.held=nil
 if self.c.live(pawn) and self.c.live(pawn.CharacterMovement) then pawn.CharacterMovement:SetMovementMode(1,0) end
end
-- Aparición rápida: P2 ya se ve; aquí se confirma que pisa suelo y, si no, se le
-- busca. Hasta que devuelve true, P2 ni se levanta ni recibe los controles.
function N:settled(first,now)
 local c=self.c
 local attempt,pawn,primary=self.joinAttempt,c.driver.pawn,c.p1()
 if not attempt or not c.live(pawn) or not c.same(attempt.placed,pawn) or attempt.settled then return true end
 if not (primary and c.same(primary.Pawn,first) and c.live(first.CharacterMovement) and c.live(first.CapsuleComponent)
  and c.live(pawn.CharacterMovement) and c.live(pawn.CapsuleComponent) and c.live(primary.PlayerCameraManager)) then return false end
 if not attempt.floating and now-attempt.placedAt<.2 then return false end
 if attempt.nextProbe and now<attempt.nextProbe and now>=attempt.nextProbe-.25 then return false end
 attempt.nextProbe=now+quickProbe
 local place=self:surroundings(primary,first,pawn,first:K2_GetActorLocation())
 if not attempt.floating then
  -- Dormido, la cápsula de P2 cambia y la comprobación puede fallar con el suelo
  -- debajo: tras recolocarlo una vez basta con que siga a la altura de P1.
  local fell=math.abs(pawn:K2_GetActorLocation().Z-first:K2_GetActorLocation().Z)>70
  if place.supported() or (attempt.replaced and not fell) then
   attempt.settled=true
   c.log('Aparicion rapida de P2: suelo confirmado')
   return true
  end
  attempt.replaced=true
  c.log('Aparicion rapida de P2: sin suelo firme en su sitio; se busca otro')
  attempt.floating=now
  self:hold(pawn)
 end
 local at=place.floor(not c.same(self.joinHiddenPawn,pawn))
 if not at or pawn:K2_SetActorLocation(at,false,{},true)==false then
  -- P1 ya anda y aquí no hay suelo (una cama, un estante): P2 no se queda flotando
  -- a la vista. Aparece con el efecto de TV donde P1 encuentre sitio.
  local control=first.mAnimationControlComponent
  if now-attempt.floating>=floatNotice and c.live(control) and not control:IsPlayingOverrideAnimation() then self:joinHidden(pawn,true) end
  return false
 end
 self:release()
 self:joinHidden(pawn,false)
 c.log(string.format('Aparicion rapida de P2: suelo encontrado tras %.2f s',now-attempt.floating))
 attempt.floating,attempt.placedAt=nil,now
 return false
end
function N:joinHidden(pawn,hidden)
 local c=self.c
 if hidden then
  if c.same(self.joinHiddenPawn,pawn) then return end
  self.joinHiddenPawn=pawn
  pcall(function() pawn:SetActorHiddenInGame(true);pawn:SetActorEnableCollision(false) end)
 elseif self.joinHiddenPawn then
  local p=self.joinHiddenPawn;self.joinHiddenPawn=nil
  if c.live(p) then
   pcall(function() p:SetActorHiddenInGame(false);p:SetActorEnableCollision(true) end)
   -- Aparece con el efecto de TV del TP, no de golpe (solo si llegó a esperar).
   if pawn and c.introEffect then pcall(function() c.introEffect(p,p:K2_GetActorLocation()) end) end
  end
 end
end
function N:born(first)
 self.origin=first:K2_GetActorLocation();self.rotation=first:K2_GetActorRotation()
 self.searchedAt=nil;self.searchSince=nil;self.cachedPlan=nil
 local ac=first.mAnimationControlComponent
 self.initialAnimation=self.c.live(ac)and ac.mCurrentAnimStateAsset or nil
end
function N:posePlan(first,early)
 local c=self.c
 local ac=first.mAnimationControlComponent
 local candidates={self.initialAnimation,c.live(ac)and ac.mCurrentAnimStateAsset or nil}
 for i=1,2 do
  local asset=candidates[i]
  if c.live(asset)then
   local name=asset:GetFullName()
   local side=name:find('ANIM_Player_SleepingIdleSideRight',1,true)or name:find('ANIM_Player_SleepingAwakeningIntro',1,true)
   local sit=name:find('ANIM_Player_SleepingIdle',1,true)or name:find('ANIM_Player_SleepingAwakening',1,true)
   if sit then
    local idle=side and 'ANIM_Player_SleepingIdleSideRight'or 'ANIM_Player_SleepingIdle'
    local wake=side and 'ANIM_Player_SleepingAwakeningIntro2'or 'ANIM_Player_SleepingAwakening'
    local function find(n)return StaticFindObject('/Game/Characters/Player/Animations/'..n..'.'..n)end
    local sleepAsset,wakeAsset=find(idle),find(wake)
    if c.live(sleepAsset)and c.live(wakeAsset)then
     c.log('Reaparicion P2 a partir de la pose nativa de P1')
     -- From P1's current pose (i==2) use where P1 lies now: in a new game the
     -- intro moves P1 from the nightmare hallway to the TV after it was born.
     local now=i==2
     return {sleep=sleepAsset,wake=wakeAsset,intro=early and not not side,
      immediate=false,location=now and first:K2_GetActorLocation() or self.origin,
      rotation=now and first:K2_GetActorRotation() or self.rotation}
    end
   end
  end
 end
end
-- 'asleep', 'waking', 'up' (sin animación impuesta) u 'other' (otra escena).
function N:primaryPose(first,plan)
 local c=self.c
 local control=first.mAnimationControlComponent
 if not c.live(control) then return 'other' end
 local asset=control:IsPlayingOverrideAnimation() and control.mCurrentAnimStateAsset or nil
 if not c.live(asset) then return 'up' end
 if c.same(asset,plan.wake) then return 'waking' end
 if c.same(asset,plan.sleep) then return 'asleep' end
 local name=asset:GetFullName()
 if name:find('ANIM_Player_SleepingAwakening',1,true) then return 'waking' end
 if name:find('ANIM_Player_SleepingIdle',1,true) then return 'asleep' end
 return 'other'
end
function N:plan(first,early,now)
 local c=self.c
 if c.storySix and c.storySix(first) then return end
 now=now or 0
 if self.searchedAt and now-self.searchedAt<(self.quick and quickProbe or 0.25) then return self.cachedPlan end
 self.searchedAt=now;self.searchSince=self.searchSince or now
 self.cachedPlan=nil
 local selected,nearest,distance
 local origin=self.origin or first:K2_GetActorLocation()
 local checkpoint=self.checkpoint
 if checkpoint and c.same(first,checkpoint.pawn) and c.world(checkpoint.start,first) then
  selected=checkpoint.start
 else
  for _,start in ipairs(FindAllOf('BP_HeliosPlayerStart_C')or{})do
   if c.live(start)and c.world(start,first)then
    if start:IsCurrentCheckpoint()then selected=start;break end
    local at=start:K2_GetActorLocation()
    local d=(at.X-origin.X)^2+(at.Y-origin.Y)^2+(at.Z-origin.Z)^2
    if not distance or d<distance then nearest,distance=start,d end
   end
  end
 end
 -- Soft reload can leave IsCurrentCheckpoint without a matching live actor.
 -- Use only a native start close to the primary's captured spawn origin.
 if not selected and distance and distance<=150^2 then selected=nearest end
 if selected then
   local start=selected;local data=start.SpawnAnimations
   -- The nightmare hallway precedes the outdoor TV introduction. Keep the
   -- pre-game request armed there; do not insert a controllable clone into it.
   if early and start:GetFullName():find('GameIntro',1,true)
    and not(c.live(data)and c.live(data.WakeUpAnimation))then self.cachedPlan={defer=true};return self.cachedPlan end
   if c.live(data)and c.live(data.SleepingAnimation)and c.live(data.WakeUpAnimation)then
    local wake=data.WakeUpAnimation
    local intro=early and wake:GetFullName():find('SleepingAwakeningIntro',1,true)~=nil
    local plan={sleep=data.SleepingAnimation,wake=wake,immediate=start.WakeUpImmediately,
     intro=intro,location=origin,rotation=self.rotation or first:K2_GetActorRotation()}
    c.log('Reaparicion P2: '..data:GetFullName()..(intro and ' | introduccion en orden' or ''))
    self.cachedPlan=plan;return plan
   end
   -- Con la aparición rápida se pregunta antes: si los datos del punto de control
   -- aún no están pero P1 ya duerme, P2 duerme como él.
   if self.quick then self.cachedPlan=self:posePlan(first,early)end
   return self.cachedPlan
 end
 local pose=self:posePlan(first,early)
 if pose then self.cachedPlan=pose;return pose end
 -- An actor whose spawn data is absent may intentionally start standing. If
 -- the checkpoint actor itself is not loaded yet, wait rather than guessing.
 -- A new game spends a while in the nightmare hallway and the TV intro before
 -- P1 lies down in the Wilderness: wait for that pose instead of giving up.
 -- Con la aparición rápida basta con ver a P1 de pie: si durmiera, ya se sabría.
 local limit=self.quick and .5 or 3
 if early then
  local okN,full=pcall(function() return first:GetFullName() end)
  if okN and type(full)=='string' and full:find('/Game/Levels/Wilderness/',1,true) then limit=90 end
 end
 if now-self.searchSince<limit then self.cachedPlan={defer=true};return self.cachedPlan end
 -- A standing spawn may have no matching actor. Never leave controls locked
 -- indefinitely once the native primary and its components are stable.
 c.log('Checkpoint sin actor cercano; P2 conserva la aparicion normal')
 self.cachedPlan=nil;return nil
end
-- Partida nueva: P2 aparece a la izquierda de P1 (vista de la cámara) y no
-- encima, con el efecto de TV del teletransporte. Solo en esta introducción.
function N:introSpot(plan)
 local c=self.c;local pawn=c.driver.pawn;local pc=c.p1()
 local first=pc and pc.Pawn
 if not (c.live(first) and c.live(pawn) and c.live(pc.PlayerCameraManager) and c.landing) then return end
 local yaw=math.rad(pc.PlayerCameraManager:GetCameraRotation().Yaw)
 -- Izquierda de la pantalla = -derecha de la cámara; derecha = (-sen, cos).
 local lx,ly=math.sin(yaw),-math.cos(yaw)
 local fx,fy=math.cos(yaw),math.sin(yaw)
 local lanes={}
 for _,d in ipairs({{110,0},{150,0},{80,0},{110,40},{110,-40},{-110,0}})do
  lanes[#lanes+1]={lx*d[1]+fx*d[2],ly*d[1]+fy*d[2]}
 end
 local origin=plan.location
 local from={X=origin.X,Y=origin.Y,Z=origin.Z+4}
 -- Suelo buscado con el movimiento de P1, como en la aparición normal: el de P2
 -- está detenido mientras espera oculto.
 local ok,at=pcall(c.landing,first,pawn,origin,function(spot)return c.clear(pawn,first,from,spot)end,lanes)
 if ok and at then return at end
 if not ok then c.log('Introducción: búsqueda de suelo falló: '..tostring(at)) end
 -- Sin suelo verificado: al lado, a la misma altura que P1, si la cápsula cabe.
 for _,lane in ipairs(lanes)do
  local spot={X=origin.X+lane[1],Y=origin.Y+lane[2],Z=origin.Z}
  local okC,free=pcall(c.clear,pawn,first,from,spot)
  if okC and free then return spot end
 end
end
function N:placeIntro(plan)
 local c=self.c;local pawn=c.driver.pawn
 local at=self:introSpot(plan)
 pawn:K2_SetActorLocationAndRotation(at or plan.location,plan.rotation,false,{},true)
 if at then c.log(string.format('Introducción: P2 aparece a la izquierda de P1 (%.0f, %.0f, %.0f)',at.X,at.Y,at.Z))
 else c.log('Introducción: sin sitio libre a la izquierda; P2 aparece junto a P1') end
 if c.introEffect then pcall(c.introEffect,pawn,at or plan.location) end
end
function N:hide(hidden)
 local c=self.c;local p=c.driver.pawn
 if not c.live(p)then return end
 if hidden then
  if not c.same(self.hiddenPawn,p)then
   self.hiddenPawn=p;self.hiddenMode=p.CharacterMovement.MovementMode
   self.hiddenCustom=p.CharacterMovement.CustomMovementMode
  end
  p.CharacterMovement:SetMovementMode(0,0)
  p:SetActorHiddenInGame(true);p:SetActorEnableCollision(false)
 elseif c.same(self.hiddenPawn,p)then
  p:SetActorHiddenInGame(false);p:SetActorEnableCollision(true)
  p.CharacterMovement:SetMovementMode(self.hiddenMode,self.hiddenCustom)
  self.hiddenPawn=nil
 end
end
function N:cancel()
 local c=self.c;local p=c.driver.pawn
 if c.live(p)then
  self:hide(false)
  if self:ownsPose(p) then p.mAnimationOverrideComponent:StopAnimationSequenceOverride(true)end
 end
 self:joinHidden(nil,false)
 self:release()
 self.owned=nil
 self.joinAttempt=nil
end
function N:ownsPose(pawn)
 local c=self.c
 local owned=self.owned
 if not owned or not c.same(owned.pawn,pawn) then return false end
 local control=pawn.mAnimationControlComponent
 return c.live(control) and control:IsPlayingOverrideAnimation() and c.same(control.mCurrentAnimStateAsset,owned.asset)
end
function N:play(asset,loop,restriction)
 local c=self.c;local p=c.driver.pawn
 assert(c.live(p)and c.live(asset),'Secuencia de reaparicion no disponible')
 p.mAnimationOverrideComponent:PlayAnimationSequenceOverride2(asset,restriction,loop,0,0.15,0.15)
 self.owned={pawn=p,asset=asset}
 return asset.SequenceLength
end
function N:api()
 local self,c=self,self.c
 return {live=c.live,same=c.same,alive=function(p)return p:IsAlive()end,
  invalidate=function()self.checkpoint=nil end,
  waitingForRoom=function()
   local attempt=self.joinAttempt
   if not attempt then return end
   if attempt.floating then
    local pc=c.p1()
    return pc and c.clock(pc)-attempt.floating>=floatNotice
   end
   return attempt.reported and not attempt.placed
  end,
  -- Con Jugar como Six la aparición sigue como estaba: la Six de la historia tiene
  -- sus propios tiempos y P2 ya no espera suelo para tomarla.
  quick=function()return c.session.quickSpawn==true and not c.session.playAsSix end,
  hurry=function(quick)self.quick=quick==true end,
  level=function(first)return first:GetFullName():match('(/Game/Levels/[^%.]+)%.')end,
  position=function(first)return first:K2_GetActorLocation()end,
  primaryPose=function(first,plan)return self:primaryPose(first,plan)end,
  settled=function(first,now)return self:settled(first,now)end,
  cleanup=function()self:cancel();c.driver:stop();c.driver:remove()end,
  ensure=function()local pc=c.p1();return pc and c.driver:ensure(pc)end,
  present=function()return c.live(c.driver.pawn)and c.live(c.driver.pc)
   and c.same(c.driver.pc.Pawn,c.driver.pawn)end,
  born=function(first)self:born(first)end,
  plan=function(first,early,now)return self:plan(first,early,now)end,
  sleep=function(plan)
   local p=c.driver.pawn
   p:K2_SetActorRotation(plan.rotation,true)
   self:play(plan.sleep,true,1)
  end,
  wake=function(plan)return self:play(plan.wake,false,2)end,
  playing=function()
   local p=c.driver.pawn
   return c.live(p)and self:ownsPose(p)
  end,
  primaryFinished=function(first,plan)
   local pc=c.p1();local ac=first.mAnimationControlComponent
   return pc and not pc:IsMoveInputIgnored()and not c.same(ac.mCurrentAnimStateAsset,plan.sleep)
    and not c.same(ac.mCurrentAnimStateAsset,plan.wake)
  end,
  hide=function(hidden)self:hide(hidden)end,
  placeIntro=function(plan)self:placeIntro(plan)end,
  complete=function()self.owned=nil end,
  cancel=function()self:cancel()end}
end
return N
