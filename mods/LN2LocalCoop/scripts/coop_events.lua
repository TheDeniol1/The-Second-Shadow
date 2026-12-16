-- A grab applies only to the object owned by its active grab interface.
-- Weapon hits use the instigator supplied by Helios during dispatch.
local E={};E.__index=E
local grabTypes={
 {'/Script/Helios.PlayerHangableInterface','mGrabbedHangable'},
 {'/Script/Helios.PlayerDragInterface','mGrabbedGrabHelper'},
 {'/Script/Helios.PlayerLeverGrabInterface','mGrabbedGrabHelper',true},
 {'/Script/Helios.PlayerPickupInterface'},
}
local tower='/Game/Levels/Transmission/PLVL_Transmission.'
local lastAxe='/Game/Levels/Transmission/SubLevels/LVL_6_000_Transmission_CLOs.LVL_6_000_Transmission_CLOs:PersistentLevel.BP_ItemWeapon_2'
local function atFinalBox(pawn)
 if not pawn:GetFullName():find(tower,1,true) then return end
 local at=pawn:K2_GetActorLocation()
 if at.Z>=27900 and at.Z<=28500 and at.Y>=-400 and at.Y<=1800 and at.X>=-1250 and at.X<=900 then
  return at
 end
end
local function isLastAxe(actor)
 return actor and actor:GetFullName():sub(-#lastAxe)==lastAxe
end
function E.new(api)
 return setmetatable({api=api,enabled=false,classes={}},E)
end
-- An actor of a streamed sublevel (the Tower's axes) can report the
-- sublevel's own world; its level's OwningWorld is the players' world.
function E:sameWorld(actor,pawn)
 local api=self.api
 if api.world(actor,pawn) then return true end
 if not (api.live(actor) and api.live(pawn)) then return false end
 local ok,owner=pcall(function()return actor:GetOuter().OwningWorld end)
 return ok and api.same(owner,pawn:GetWorld()) or false
end
function E:activeGrab(pawn)
 local api=self.api
 if not api.live(pawn) or not api.live(pawn.Mesh) then return end
 local anim=pawn.Mesh:GetAnimInstance()
 local iface=api.live(anim) and anim.mCurrentlyActiveGrabInterface or nil
 if api.live(iface) and api.same(iface.mControlledPawn,pawn) then return iface end
end
function E:matches(iface,index)
 local class=self.classes[index]
 if not self.api.live(class) then
  class=StaticFindObject(grabTypes[index][1])
  self.classes[index]=class
 end
 return iface and self.api.live(class) and iface:IsA(class)
end
function E:heldActor(pawn,iface)
 local api=self.api
 if not api.live(iface) then return end
 local item=iface:GetCurrentlyHeldPickup()
 if api.live(item) and api.same(item:GetHolderIfHeld(),pawn) then
  local actor=item:GetOwner()
  if self:sameWorld(actor,pawn) then return actor end
 end
end
function E:grabTarget(pawn,iface)
 if not iface then return end
 local api=self.api
 for index,kind in ipairs(grabTypes) do
  if self:matches(iface,index) then
   if kind[3] and not atFinalBox(pawn) then return end
   if not kind[2] then return self:heldActor(pawn,iface) end
   local component=iface[kind[2]]
   if api.live(component) then
    local actor=component:GetOwner()
    if self:sameWorld(actor,pawn) then return actor end
   end
   return
  end
 end
end
-- Any object a pawn holds through its active grab interface, for diagnostics.
function E:heldObject(pawn)
 local api=self.api
 local iface=self:activeGrab(pawn)
 if not iface then return end
 for _,field in ipairs({'mGrabbedHangable','mGrabbedGrabHelper'}) do
  local ok,component=pcall(function()return iface[field]end)
  if ok and api.live(component) then
   local actor=component:GetOwner()
   if self:sameWorld(actor,pawn) then return actor end
  end
 end
 local ok,actor=pcall(self.heldActor,self,pawn,iface)
 if ok then return actor end
end
-- A key lock is used through a lever grab with no grabbed component, and the
-- lock's Blueprint then asks for the player. As in the first version of P2
-- events, every lookup answers P2 while that grab lasts, through the short
-- window the DLL renews each tick (shared with the final music box). Only a
-- lever-type grab by P2 (locks and levers) opens it, never while P1 works one too.
function E:lockGrab(pawn,iface,primaryIface)
 return iface and self:matches(iface,3) and not atFinalBox(pawn)
  and not self:grabTarget(pawn,iface)
  and not (primaryIface and self:matches(primaryIface,3))
end
function E:lockRoute(pawn,iface,primaryIface)
 local api=self.api
 if not self:lockGrab(pawn,iface,primaryIface) then
  if self.lockHeld and not self.box and not self.tvHeld and not self.callHeld then api.native:routeMusicBox(false) end
  if self.lockHeld then
   api.log('Eventos P2: candado soltado; '..math.max(0,(self.lockReads or 0)-(self.lockBase or 0))..' consultas respondidas con P2')
  end
  self.lockHeld,self.lockBase,self.lockReads=nil,nil,nil
  return
 end
 local reads=api.native:routeMusicBox(true)
 if not self.lockHeld then
  self.lockHeld,self.lockBase=true,reads
  api.log('Eventos P2: P2 usa un candado; el juego le responde a P2')
 end
 self.lockReads=reads
end
function E:boxInteraction(pc,second,firstGrab,secondGrab,target,now,hit)
 local api=self.api
 local first=pc and pc.Pawn
 local at=now and api.world(first,second) and atFinalBox(second)
 if not at or (hit and hit.arrivedAt) then self.swingUntil=nil;return end
 if isLastAxe(self:heldActor(first,first:GetPlayerPickupInterface())) or self:matches(firstGrab,3) then
  self.swingUntil=nil
  return
 end
 local input=api.input(pc)
 local axe=isLastAxe(target) or isLastAxe(self:heldActor(second,second:GetPlayerPickupInterface()))
 if axe and input.use then self.swingUntil=now+3 end
 if self.swingUntil and (now<=self.swingUntil or (hit and hit.fromSecond
   and not hit.arrivedAt and now-hit.startedAt<25 and (not hit.endedAt or now-hit.endedAt<=2))) then
  return 'golpe'
 end
 self.swingUntil=nil
 local near=(at.X+493)^2+(at.Y-994)^2+(at.Z-28215)^2<=280^2
 if not axe and ((self:matches(secondGrab,3) and not target)
   or (near and input.grab and not secondGrab and not api.primaryGrab(first))) then
  return 'recogida'
 end
end
-- Lookups the DLL resolved to P2 because the asking script was handling P2.
function E:frameRule(clock)
 local reads=self.api.native.routeFrames and self.api.native:routeFrames(not self.framesOff)
 if not reads then return end
 local base=self.frameBase or reads
 self.frameBase=base
 local total=reads-base
 if total>(self.frameLogged or 0) and (not self.frameAt or clock-self.frameAt>=5) then
  local queries=self.api.native.readableQueries and self.api.native:readableQueries()
  self.api.log('Eventos P2: '..total..' consultas resueltas por contexto a P2'
   ..(queries and (' | comprobaciones de memoria a Windows: '..queries) or ''))
  self.frameLogged,self.frameAt=total,clock
 end
 self.frameTotal=total
end
-- Components with their own script (a weapon's audio, which reads the player's
-- speed for the drag sound) ask for the player from their own frame, so they
-- are routed with the object they belong to.
local scriptParts={'BP_WeaponAudio'}
function E:routeParts(actor)
 local api=self.api
 local routed={}
 for _,name in ipairs(scriptParts) do
  local ok,part=pcall(function()return actor[name]end)
  if ok and api.live(part) then
   local address=part:GetAddress()
   if api.native:routeActor(address,true) then routed[#routed+1]=address end
  end
 end
 return routed
end
-- Swingables (the TV hanging in the School's abandoned stairwell) never ask
-- for the player themselves: their level's script does, to push the swing and
-- raise the feet. While P2 hangs from one and P1 does not, that script is
-- routed with it. Found from the held object itself, never by searching.
function E:swingScript(actor)
 local api=self.api
 local ok,address=pcall(function()
  if not actor:GetFullName():find('^PP_SwingableTemplate_C ') then return end
  local script=actor:GetOuter().LevelScriptActor
  return api.live(script) and script:GetAddress() or nil
 end)
 return ok and address or nil
end
-- Monster Six's boss fight follows "the player" through every lookup: who
-- she sees, and the drag sound of the axe. While only P2 carries a weapon in
-- her room, every lookup answers P2, as in the first version of P2 events.
local bossClass='BP_MonsterSixBossPawn_C'
local bossRange=6000
function E:boss(pawn,clock)
 local api=self.api
 if not pawn:GetFullName():find(tower,1,true) then self.bossActor=nil;return end
 if not api.live(self.bossActor) and (not self.bossScan or clock<self.bossScan or clock-self.bossScan>=1) then
  self.bossScan=clock
  self.bossActor=nil
  for _,actor in ipairs(FindAllOf(bossClass) or {}) do
   if api.world(actor,pawn) then self.bossActor=actor;break end
  end
 end
 local actor=self.bossActor
 if not api.world(actor,pawn) or actor.bHidden then return end
 local a,b=actor:K2_GetActorLocation(),pawn:K2_GetActorLocation()
 if (a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2<=bossRange^2 then return actor end
end
local function weapon(actor)
 return actor and actor:GetFullName():find('ItemWeapon',1,true)~=nil
end
function E:bossRoute(first,second,clock)
 local api=self.api
 local ok,on=pcall(function()
  if not (api.world(first,second) and weapon(self:heldActor(second,second:GetPlayerPickupInterface()))) then return false end
  if weapon(self:heldActor(first,first:GetPlayerPickupInterface())) then return false end
  return self:boss(second,clock)~=nil
 end)
 on=ok and on or false
 if on then api.native:routeMusicBox(true)
 elseif self.bossHeld and not self.box and not self.lockHeld and not self.tvHeld and not self.callHeld then api.native:routeMusicBox(false) end
 if on~=(self.bossHeld==true) then
  api.log(on and 'Monster Six: P2 lleva el arma; el combate sigue a P2' or 'Monster Six: el combate vuelve a P1')
 end
 self.bossHeld=on or nil
end
-- Llamar a Six en la Torre: Six monstruo solo escucha la llamada de «el
-- jugador», que siempre era P1, así que la M de P2 no la hacía venir. Mientras
-- P2 llama (y P1 no), y un momento después para que la IA de Six lo procese,
-- todas las consultas responden P2, como en el combate.
E.callGrace=1.5
local function gesturing(pawn)
 local ok,on=pcall(function()
  local gesture=pawn.GestureInterface
  return gesture and gesture:IsValid() and gesture.mGestureData.mIsGesturing==true
 end)
 return ok and on or false
end
-- Diagnóstico (una vez por partida): qué guarda la llamada de cada jugador.
-- La de P2 suena «sola» (Call_PlayerAlone) junto a Six; la diferencia con la
-- de P1 dirá a quién escucha Six.
function E:dumpObject(label,object)
 local api=self.api
 if not api.live(object) then api.log(label..': no existe');return end
 local props,funcs={},{}
 local class=object:GetClass()
 local depth=0
 while class and class:IsValid() and depth<4 do
  local owner=class:GetFName():ToString()
  if owner=='Object' or owner=='ActorComponent' then break end
  class:ForEachProperty(function(property)
   local name=property:GetFName():ToString()
   local okValue,value=pcall(function()return object[name] end)
   local shown='?'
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
 api.log(label..' '..object:GetFullName()..' | propiedades: '..table.concat(props,', '))
 api.log(label..' funciones: '..table.concat(funcs,', '))
end
function E:callRoute(first,second,clock)
 local api=self.api
 local okPath,inTower=pcall(function()return api.live(second) and second:GetFullName():find(tower,1,true)~=nil end)
 inTower=okPath and inTower or false
 local mine=inTower and gesturing(second)
 if mine and not gesturing(first) then
  if not self.callUntil and not self.callDumped then
   self.callDumped=true
   pcall(self.dumpObject,self,'Llamada P1',first.GestureInterface)
   pcall(self.dumpObject,self,'Llamada P2',second.GestureInterface)
  end
  self.callUntil=clock+E.callGrace
 elseif self.callUntil and (clock>self.callUntil or clock<self.callUntil-E.callGrace-1 or not inTower or gesturing(first)) then
  self.callUntil=nil
 end
 local on=self.callUntil~=nil
 if on then api.native:routeMusicBox(true)
 elseif self.callHeld and not self.box and not self.lockHeld and not self.bossHeld and not self.tvHeld then api.native:routeMusicBox(false) end
 if on~=(self.callHeld==true) then
  api.log(on and 'Llamada de P2: la Torre escucha a P2 (Six puede venir a su llamada)' or 'Llamada de P2: fin; la Torre vuelve a P1')
 end
 self.callHeld=on or nil
end
-- El barro profundo del Bosque trata a cada jugador que entra guardándolo en
-- un local de su gráfica (0xa8) y luego pregunta por «el jugador», que siempre
-- era P1: P1 no quedaba sumergido y el sonido de sumergirse se repetía. Con esta
-- regla, mientras trata a P2 la consulta responde P2.
-- Desactivada: con ella el Cazador también veía a P2. Se deja la estructura
-- para cuando sepamos qué guarda de verdad ese local.
local slotRules={
 --{path='/Game/GameplayLogic/AbilitySetOverrides/SpecialCase/BP_DeepMudVolume.BP_DeepMudVolume_C:ExecuteUbergraph_BP_DeepMudVolume',offset=0xa8,label='barro profundo'},
}
function E:slots(clock)
 local api=self.api
 if not api.native.routeSlot then return end
 self.slotGraphs=self.slotGraphs or {}
 if self.slotScan and clock>=self.slotScan and clock-self.slotScan<1 then return end
 self.slotScan=clock
 for _,rule in ipairs(slotRules) do
  local graph=self.slotGraphs[rule.path]
  if not api.live(graph) then
   -- Una gráfica nueva sustituye a todas las anteriores (solo hay una regla).
   if self.slotGraphs[rule.path] then self.slotReads=(self.slotReads or 0)+(api.native:routeSlot() or 0) end
   graph=StaticFindObject(rule.path)
   if api.live(graph) and api.native:routeSlot(graph:GetAddress(),rule.offset) then
    self.slotGraphs[rule.path]=graph
    api.log('Eventos P2: '..rule.label..' responde a P2 mientras trata a P2')
   else self.slotGraphs[rule.path]=nil end
  end
 end
end
-- Teles de la Ciudad Pálida: algunas salidas (la del callejón alto,
-- LVL_4_440_TallAlleyClimb, que acaba colgado de una cornisa) preguntan por
-- «el jugador» al terminar el cruce, y el juego respondía P1 aunque cruzara
-- P2: P1 aparecía en la salida colgado y caía, y P2 se quedaba sin animación.
-- Mientras P2 cruza una tele (de meterse en la pantalla a terminar la salida)
-- y P1 no, todas las consultas responden P2, como con los candados.
local tvStart='ANIM_Player_TVPushThrough'
local tvCrossing={'ANIM_Player_TVPushThrough','ANIM_Player_ExitWaitLoop','TVExit','TvExit'}
E.tvGrace=.5
E.tvLimit=12
E.pullGrace=.3
local sixPull='PullSixOut'
local city='/Game/Levels/PaleCity/PLVL_PaleCIty.'
-- Dónde estaba P2 cuando la escena empezó (prueba de Daniel del 15-12 a las
-- 09:52; P1 seguía en el punto de control, a 16 m). Si en otra partida la
-- escena le llega a P1 lejos de P2, se apunta de nuevo dónde estaba P2.
E.sixTV={X=1849,Y=-48285,Z=65936}
E.sixTVReach=600
local function distanceTo(a,b)return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)end
function E:tvAsset(pawn)
 local api=self.api
 local ok,name=pcall(function()
  local control=pawn.mAnimationControlComponent
  if not (api.live(control) and control:IsPlayingOverrideAnimation()) then return end
  local asset=control.mCurrentAnimStateAsset
  return api.live(asset) and asset:GetFullName() or nil
 end)
 return ok and name or nil
end
local function crossing(name)
 if not name then return false end
 for _,part in ipairs(tvCrossing) do if name:find(part,1,true) then return true end end
 return false
end
function E:tvRoute(first,second,clock)
 local api=self.api
 local mine,theirs=self:tvAsset(second),self:tvAsset(first)
 local trip=self.tvTrip
 if not trip and mine and mine:find(tvStart,1,true) and not crossing(theirs) then
  trip={since=clock,seen=clock};self.tvTrip=trip
 end
 if trip then
  if crossing(mine) then trip.seen=clock end
  if crossing(theirs) or clock<trip.since or clock-trip.seen>E.tvGrace or clock-trip.since>E.tvLimit then
   self.tvTrip,trip=nil,nil
  end
 end
 -- Sacar a Six de la tele: la escena empieza sola al acercarse a la tele, y
 -- el juego se la daba a P1 aunque fuera P2 quien llegaba (P1 lejos tiraba de
 -- la nada y no se podía avanzar). Mientras P2 está junto a la tele de Six y
 -- más cerca que P1, o mientras P2 tira de Six, el juego le responde a P2.
 local pulling=mine and mine:find(sixPull,1,true)~=nil
 local theirPull=theirs and theirs:find(sixPull,1,true)~=nil
 local okName,name=pcall(function()return second:GetFullName()end)
 if okName and type(name)=='string' and name:find(city,1,true) then
  local okA,a=pcall(function()return first:K2_GetActorLocation()end)
  local okB,b=pcall(function()return second:K2_GetActorLocation()end)
  local near=false
  if okA and okB and a and b then
   local spot=E.sixTV
   local mineD,theirD=spot and distanceTo(b,spot) or math.huge,spot and distanceTo(a,spot) or math.huge
   near=spot~=nil and mineD<=E.sixTVReach and mineD<theirD
   if near and not self.nearNoted then
    self.nearNoted=true
    api.log(string.format('Televisores: P2 llega a la tele de Six (P2 a %.0f, P1 a %.0f); el juego le responde a P2',mineD,theirD))
   elseif not near then self.nearNoted=nil end
   if theirPull and not self.pullReported then
    self.pullReported=true
    api.log(string.format('Televisores: P1 empieza a sacar a Six; P1 (%.0f, %.0f, %.0f), P2 (%.0f, %.0f, %.0f)',
     a.X,a.Y,a.Z,b.X,b.Y,b.Z))
    if distanceTo(a,b)>E.sixTVReach and not near then
     E.sixTV={X=b.X,Y=b.Y,Z=b.Z}
     api.log('Televisores: la tele de Six está donde llegó P2; al recargar, el juego le responderá a P2 allí')
    end
   elseif not theirPull then self.pullReported=nil end
  end
  if (near and not theirPull) or pulling then self.tvPull=clock end
 end
 local pull=self.tvPull and clock>=self.tvPull and clock-self.tvPull<=E.pullGrace
 if not pull then self.tvPull=nil end
 if pulling and not self.pullLogged then
  self.pullLogged=true
  api.log('Televisores: P2 saca a Six de la tele')
 elseif not pulling then self.pullLogged=nil end
 local on=trip~=nil or pull or false
 if on then api.native:routeMusicBox(true)
 elseif self.tvHeld and not self.box and not self.lockHeld and not self.bossHeld and not self.callHeld then api.native:routeMusicBox(false) end
 if (trip~=nil)~=(self.tvTripLogged==true) then
  api.log(trip and 'Televisores: P2 cruza una tele; el juego le responde a P2' or 'Televisores: termina el cruce de P2')
  self.tvTripLogged=trip~=nil or nil
 end
 self.tvHeld=on or nil
end
function E:interact(now,hit,clock)
 if not self.enabled then return end
 local api=self.api
 self:frameRule(clock or now or 0)
 pcall(self.slots,self,clock or now or 0)
 local second=api.driver.pawn
 local pc=api.p1()
 local first=pc and pc.Pawn
 local firstGrab,secondGrab=self:activeGrab(first),self:activeGrab(second)
 local target=self:grabTarget(second,secondGrab)
 self:lockRoute(second,secondGrab,firstGrab)
 local primary=self:grabTarget(first,firstGrab)
 local box=self:boxInteraction(pc,second,firstGrab,secondGrab,target,now,hit)
 if box or self.box then
  local reads=api.native:routeMusicBox(box~=nil)
  if reads and self.boxReads and reads>self.boxReads and not self.boxLogged then
   api.log('Caja musical: script redirigido a P2 durante '..self.box)
   self.boxLogged=true
  end
  if self.box~=box then self.boxLogged=false end
  self.box,self.boxReads=box,reads
 end
 self:bossRoute(first,second,clock or now or 0)
 self:callRoute(first,second,clock or now or 0)
 self:tvRoute(first,second,clock or now or 0)
 local address=target and not api.same(target,primary) and target:GetAddress() or nil
 if self.actor==address then return end
 -- Only this object's route: lock routes stay in place.
 if self.actor then api.native:routeActor(self.actor,false) end
 for _,part in ipairs(self.parts or {}) do api.native:routeActor(part,false) end
 self.actor,self.parts=nil,nil
 if address and api.native:routeActor(address,true) then
  self.actor=address
  self.parts=self:routeParts(target)
  local script=self:swingScript(target)
  if script and api.native:routeActor(script,true) then
   self.parts[#self.parts+1]=script
   api.log('Eventos P2: P2 se balancea; el script del nivel le responde a P2')
  end
  api.log('Eventos P2: consultas de '..target:GetFullName()..' dirigidas a P2'
   ..(#self.parts>0 and (' (y '..#self.parts..' componentes)') or ''))
 end
end
-- Prueba de rendimiento (diag.events=1, F11): apaga o enciende solo la regla
-- de fotogramas, sin tocar el resto de Eventos de P2.
function E:toggleFrames()
 self.framesOff=not self.framesOff
 if self.enabled and self.api.native.routeFrames then self.api.native:routeFrames(not self.framesOff) end
 self.api.log('Eventos P2: regla de fotogramas '..(self.framesOff and 'APAGADA' or 'encendida')..' (F11)')
end
function E:setEnabled(on)
 if on==self.enabled then return end
 if on then
  self.enabled=self.api.native:routeActive(true)
  if self.enabled and self.api.native.routeFrames then self.frameBase=self.api.native:routeFrames(not self.framesOff) end
 else
  self.enabled=false
  if self.slotGraphs and self.api.native.routeSlot then
   self.slotReads=(self.slotReads or 0)+(self.api.native:routeSlot() or 0)
  end
  self.slotGraphs,self.slotScan=nil,nil
  self.actor,self.parts=nil,nil
  self.lockHeld,self.lockBase,self.lockReads=nil,nil,nil
  if self.api.native.routeFrames then self.api.native:routeFrames(false) end
  self.frameBase,self.frameLogged,self.frameAt=nil,nil,nil
  self.box,self.swingUntil,self.boxReads,self.boxLogged=nil,nil,nil,nil
  self.bossHeld,self.bossActor,self.bossScan=nil,nil,nil
  self.tvHeld,self.tvTrip,self.tvPull,self.tvTripLogged=nil,nil,nil,nil
  self.callHeld,self.callUntil=nil,nil
  self.api.native:routeActive(false)
 end
end
function E:mark()
 local mode=self.actor and 'objeto sujetado por P2' or 'esperando interaccion'
 self.api.log('Eventos P2: '..(self.enabled and mode or 'desactivado'))
 local hits=self.api.native:weaponHitRoutes()
 if hits then self.api.log('Eventos P2: consultas de golpe atribuidas al atacante P2: '..hits) end
 if self.box then self.api.log('Eventos P2: caja musical ('..self.box..')') end
 if self.enabled then self.api.log('Eventos P2: consultas resueltas por contexto a P2: '..(self.frameTotal or 0)) end
 if self.slotGraphs and next(self.slotGraphs) then
  self.api.log('Eventos P2: reglas de ranura activas (barro profundo)')
 end
end
return E
