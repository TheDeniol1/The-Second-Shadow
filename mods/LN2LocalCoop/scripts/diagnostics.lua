-- Lo que el mod anota en UE4SS.log para investigar fallos: el informe de F8, las órdenes de
-- prueba que se dejan en native-request.txt y los registros de zonas concretas. Nada de aquí
-- cambia la partida, salvo las órdenes de prueba, que alguien tiene que escribir a mano.
local Leash=require('coop_leash')
local Menu=require('coop_menu')
local Diagnostics={};Diagnostics.__index=Diagnostics

-- o: state, live, world, log, p1, p2Input, io, request (ruta de native-request.txt),
-- toggleCoop, disable, marks (piezas con su propio registro, que F8 marca) y las piezas de las
-- que se informa: native, driver, spawn, sixControl, sixAppearance, ledgeRescue, hoist, camera,
-- gamepad, hats, tpControls, teleport, deepMud y ui.
function Diagnostics.new(o)
 local self=setmetatable({peak={z=-math.huge,p1=-math.huge,frames=0,jump=0,grab=0}},Diagnostics)
 for key,value in pairs(o) do self[key]=value end
 return self
end

function Diagnostics:name(o) return self.live(o) and o:GetFullName() or 'none' end
function Diagnostics:mono(pawn) return self.live(pawn) and pawn:GetFullName():find('BP_PlayerPawn_C',1,true)~=nil end

-- Componentes de un actor. Según la versión de UE4SS llegan como tabla o como TArray.
function Diagnostics:components(actor,class)
 local list={}
 if not self.live(actor) then return list end
 local function add(part)
  if type(part)~='nil' and type(part.get)=='function' then part=part:get() end
  if self.live(part) then list[#list+1]=part end
 end
 local ok,found=pcall(function()return actor:K2_GetComponentsByClass(StaticFindObject(class))end)
 if not ok or not found then return list end
 if type(found)=='table' then for _,part in ipairs(found)do add(part) end
 else found:ForEach(function(_,element)add(element)end) end
 return list
end

-------------------------------------------------------------------- Informe de F8
function Diagnostics:inputState()
 local log=self.log
 local c=self.p1(); if not c then log('P1 controller absent'); return end
 log('P1 controller='..self:name(c)..' tick='..tostring(c:IsActorTickEnabled())..' ignored='..tostring(c:IsMoveInputIgnored()))
 log('P1 engine='..self:name(c.Pawn)..' native='..self:name(c.mPlayerPawn))
 local playable=self:mono(c.Pawn)
 if playable then log('P1 pawn owner='..self:name(c.Pawn.Controller)..' alive='..tostring(c.Pawn:IsAlive())) end
 local animator=c.mBodyAnimator
 log('P1 animator='..self:name(animator))
 if self.live(animator) then log('P1 animator pawn='..self:name(animator.mPawnSelf)) end
 log('P1 input component='..self:name(c.InputComponent)..' player input='..self:name(c.PlayerInput))
 if playable then
  log('P1 pawn input='..self:name(c.Pawn.InputComponent)..' isPlayer='..tostring(c.Pawn:IsPlayer()))
 end
end

-- Jugando como Six: quién la controla y qué recibe.
function Diagnostics:sixReport()
 local six,log=self.sixControl,self.log
 local ai=six.ai
 log('Control de Six: P2 '..(ai and 'la controla' or ('sin control ('..tostring(six.reason or 'sin Six en escena')..')')))
 if not ai then return end
 six.lookTraced=nil
 six:traceLook({Six=ai.actor,controlador=ai.actor.Controller,animador=ai.animator,cerebro=ai.brain})
 local class='/Script/Engine.ActorComponent'
 pcall(six.traceSneak,six,{{label='Six',list=self:components(ai.actor,class)},
  {label='su controlador',list=self:components(ai.actor.Controller,class)}})
 log('Jugar como Six: habilidades de Six: '..six.abilities:describe(ai))
 log('Jugar como Six: P2 pulsa agacharse='..tostring((self.p2Input(self.p1()) or {}).sneak==true))
end

-- Escondites del Bosque: qué decide si el Cazador te ve.
function Diagnostics:hidingReport(pc)
 local six=self.sixControl
 -- En el barro: las variables del volumen de barro profundo y del script del pantano.
 for _,class in ipairs({'BP_DeepMudVolume_C','LVL_1_550_Swamp_C'}) do
  pcall(function()
   for _,object in ipairs(FindAllOf(class) or {}) do
    local name=self.live(object) and object:GetFullName()
    if name and name:find('/Wilderness/',1,true) and not name:find('Default__',1,true) then six:traceObject('Escondite '..class,object) end
   end
  end)
 end
 -- En el agua: el estado de visibilidad de cada jugador.
 for _,entry in ipairs({{'P1',pc and pc.Pawn},{'P2',six.ai and six.ai.actor or self.driver.pawn}}) do
  if self.live(entry[2]) then
   pcall(function()
    local list=self:components(entry[2],'/Script/Helios.VisibilityComponent')
    for _,part in ipairs(list)do six:traceObject(entry[1]..' visibilidad',part) end
    if #list==0 then self.log('Escondite: '..entry[1]..' no tiene VisibilityComponent') end
   end)
  end
 end
end

-- Para los informes de «no me puedo mover»: el estado del control de cada jugador.
function Diagnostics:controlReport(pc)
 if self.live(pc) then
  self.log(string.format('Control P1: tick=%s entrada ignorada=%s ayuda de la mano=%s impulso=%s',
   tostring(pc:IsActorTickEnabled()),tostring(pc:IsMoveInputIgnored()),
   tostring(self.ledgeRescue.control.active~=nil),tostring(self.hoist.active~=nil)))
 end
 if self.state.playAsSix then self:sixReport()
 else self.log('Control P2: adaptador nativo '..(self.native:ready() and 'listo' or 'sin enlazar')) end
 self:hidingReport(pc)
end

function Diagnostics:climbReport(pc)
 local pawn=self.driver.pawn
 local anim=pawn.Mesh:GetAnimInstance()
 local climb,grab=anim.mCurrentClimbData,anim.mCurrentlyActiveGrabInterface
 local input=self.p2Input(pc)
 self.log(string.format('Six P2 escalada: agarre=%s trepando=%s ritmo=%.3f eje=%.2f altura=%.2f interfaz=%s',
  tostring(input.grab),tostring(climb.mIsTraversingClimbable),climb.mAnimPlayRate,input.y,pawn:K2_GetActorLocation().Z,
  self.live(grab) and grab:GetClass():GetFullName() or 'ninguna'))
end

function Diagnostics:hatReport(pawns)
 for index,pawn in pairs(pawns) do
  if self.live(pawn) and self.live(pawn.MaskComponent) then
   local component=pawn.MaskComponent.CurrentMask:Get()
   local actor=self.live(component) and component.ChildActor or nil
   if index==2 and self.live(self.hats.actor) then actor=self.hats.actor end
   self.log('Sombrero P'..index..' visible: '..(self.live(actor) and actor:GetClass():GetFullName() or 'ninguno'))
  end
 end
end

function Diagnostics:itemReport(pawns)
 for index,pawn in pairs(pawns) do
  local inventory=self:mono(pawn) and pawn:GetInventoryComponent()
  if self.live(inventory) then
   self.log('Equipo P'..index..': linterna='..tostring(inventory:HasInventoryItem(1))
    ..' linterna de transmision='..tostring(inventory:HasInventoryItem(2))..' control='..tostring(inventory:HasInventoryItem(3)))
  end
 end
end

function Diagnostics:placeReport(pawns)
 for index=1,2 do
  local pawn=pawns[index]
  if self.live(pawn) then
   local at=pawn:K2_GetActorLocation()
   self.log(string.format('P%d %s XYZ %.2f %.2f %.2f',index,pawn:GetFullName(),at.X,at.Y,at.Z))
  end
 end
 if not self.live(pawns[2]) then return end
 local animator=pawns[2].Controller.mBodyAnimator
 if self.live(animator) then local v=animator:GetMoveInput();self.log(string.format('P2 native input %.3f %.3f %.3f',v.X,v.Y,v.Z)) end
 local peak=self.peak
 self.log(string.format('P2 trial peakZ=%.2f peakP1Z=%.2f frames=%d jumpFrames=%d grabFrames=%d',peak.z,peak.p1,peak.frames,peak.jump,peak.grab))
end

function Diagnostics:inspect()
 local state,log=self.state,self.log
 for _,part in ipairs(self.marks) do part:mark() end
 self:inputState()
 local pc=self.p1()
 log(Menu.version..' | '..state.status..' | spawn='..self.spawn.phase)
 local pawns={[1]=pc and pc.Pawn,[2]=self.driver.pawn}
 local function report(what,fn,...)
  local ok,err=pcall(fn,self,...)
  if not ok then log('Diagnostico de '..what..': '..tostring(err)) end
 end
 report('control',self.controlReport,pc)
 local camera=self.camera
 if camera.active then
  log(string.format('Camara cooperativa: %.1f%% | %s',camera.amount*100,
   self.live(camera.actor) and camera.actor:GetFullName() or 'sin seguimiento compartido'))
 end
 log('Mandos: modo='..self.gamepad.owner..' | canal P1='..tostring(self.gamepad.primarySlot)
  ..' | canal P2='..tostring(self.gamepad.secondSlot)..' | desvio de Unreal='..tostring(self.gamepad.routed))
 log('Sombrero P2: preferencia '..self.hats:selected()..' | aplicado '..tostring(self.hats.applied))
 if state.playAsSix and self.live(self.driver.pawn) then report('escalada de Six',self.climbReport,pc) end
 report('sombreros',self.hatReport,pawns)
 self:itemReport(pawns)
 local keys=self.tpControls.bindings
 log('TP '..keys.toP1..' P2->P1 | '..keys.toP2..' P1->P2 | '..self.teleport.notice)
 self:placeReport(pawns)
end

-------------------------------------------------------------------- Registros durante la partida
-- Lo más alto que llegó cada uno y cuántos fotogramas saltó o se agarró P2, para F8.
function Diagnostics:track(first,second,input)
 local peak=self.peak
 peak.frames=peak.frames+1
 peak.z=math.max(peak.z,second:K2_GetActorLocation().Z)
 peak.p1=math.max(peak.p1,first:K2_GetActorLocation().Z)
 if input.jump then peak.jump=peak.jump+1 end
 if input.grab then peak.grab=peak.grab+1 end
end

-- El Cazador en el Bosque: si cada jugador está agachado (altura de cápsula) y si el juego lo
-- da por escondido. Se anota solo cuando cambia.
function Diagnostics:hiding(now,path,first,second,name)
 if not path:find('/Game/Levels/Wilderness/',1,true) then return end
 if self.hidingAt and now>=self.hidingAt and now-self.hidingAt<.5 then return end
 self.hidingAt=now
 local parts={}
 for _,entry in ipairs({{'P1',first},{name,second}}) do
  local ok,text=pcall(function()
   local height=entry[2].CapsuleComponent:GetScaledCapsuleHalfHeight()
   local foliage=entry[2].BPC_PlayerFoliageHandler
   local hidden,grass,alerted='?','?','?'
   if self.live(foliage) then
    hidden,grass,alerted=tostring(foliage.Hidden),tostring(foliage.InGrassLocomotion),tostring(foliage.AlertedAI)
   end
   return string.format('%s altura=%d escondido=%s hierba=%s alerta=%s',entry[1],math.floor(height+.5),hidden,grass,alerted)
  end)
  parts[#parts+1]=ok and text or (entry[1]..' ?')
 end
 pcall(function()
  for _,part in ipairs(self.deepMud:state(first,second)) do parts[#parts+1]=part end
 end)
 local line=table.concat(parts,' | ')
 if line~=self.hidingLine then self.hidingLine=line;self.log('Escondite: '..line) end
end

-- El combate con el Hombre Delgado: tras el secuestro de Six, P2 (Dark Six) podía adelantarse
-- y pasar al último capítulo sin combate. Para encontrar qué lo dispara, el registro anota el
-- punto de control y dónde está cada uno (cada segundo, si se movieron más de 1 m) hasta salir
-- de la Ciudad Pálida.
function Diagnostics:thinMan(now,path,first,second)
 local city=self.state.playAsSix and path and path:find('/Game/Levels/PaleCity/PLVL_PaleCIty.',1,true)
 if city and self:sixTaken(second) then pcall(self.traceTaken,self,now,first,second)
 elseif self.taken then
  self.taken=nil
  self.log('Hombre Delgado: fin del registro de posiciones ('..(path and path:match('/Game/Levels/([^/]+)/') or '?')..')')
 end
end

function Diagnostics:sixTaken(pawn)
 if self.sixControl.taken then return true end
 local story=self.sixAppearance:storyPawn(pawn)
 return not self.live(story) or story.bHidden
end

function Diagnostics:checkpoint(first)
 for _,start in ipairs(FindAllOf('BP_HeliosPlayerStart_C') or {}) do
  if self.live(start) and self.world(start,first) and start:IsCurrentCheckpoint() then return start:GetFullName():match('[^%.]+$') end
 end
 return '?'
end

function Diagnostics:traceTaken(now,first,second)
 local trace=self.taken
 if not trace then
  trace={at=0};self.taken=trace
  self.log('Hombre Delgado: sin Six en la Ciudad Pálida; se anotan posiciones de P1 y P2')
 end
 if now-trace.at<1 then return end
 trace.at=now
 local ok,checkpoint=pcall(self.checkpoint,self,first)
 checkpoint=ok and checkpoint or '?'
 if checkpoint~=trace.checkpoint then
  trace.checkpoint=checkpoint
  self.log('Hombre Delgado: punto de control '..checkpoint)
 end
 local a,b=first:K2_GetActorLocation(),second:K2_GetActorLocation()
 local last=trace.last
 if last and math.abs(a.X-last[1])+math.abs(a.Y-last[2])+math.abs(a.Z-last[3])
  +math.abs(b.X-last[4])+math.abs(b.Y-last[5])+math.abs(b.Z-last[6])<100 then return end
 trace.last={a.X,a.Y,a.Z,b.X,b.Y,b.Z}
 self.log(string.format('Hombre Delgado: P1 (%.0f, %.0f, %.0f) P2 (%.0f, %.0f, %.0f) distancia %.0f',
  a.X,a.Y,a.Z,b.X,b.Y,b.Z,Leash.distance(a,b)))
end

-------------------------------------------------------------------- Órdenes de prueba
-- Una palabra en la primera línea de native-request.txt, junto a la carpeta scripts.
local commands={
 menu=function(self)self.state.menu=not self.state.menu end,
 toggle=function(self)self.toggleCoop()end,
 disable=function(self)self.disable()end,
 inspect=function(self)self:inspect()end,
 inputstate=function(self)self:inputState()end,
 tp21=function(self)self.teleport:request('toP1')end,
 tp12=function(self)self.teleport:request('toP2')end,
 checkpoint=function(self,pc)
  if pc and self.state.enabled then StaticFindObject('/Script/Helios.Default__SpawningSystemsLibrary'):RespawnPlayer(pc) end
 end,
 dump=function(self)DumpAllObjects();self.log('Object metadata dumped')end,
 capture=function(_,pc)
  if pc then StaticFindObject('/Script/Engine.Default__KismetSystemLibrary'):ExecuteConsoleCommand(pc,'Shot ShowUI',pc) end
 end,
 enablepawn=function(self,pc)
  if pc and self.live(pc.Pawn) then pc.Pawn:EnableInput(pc);self.log('Pawn input enabled') end
 end,
 retryinput=function(self,pc)
  if pc and self.live(pc.Pawn) then pc:ClientRetryClientRestart(pc.Pawn);self.log('Client input retry requested') end
 end,
 enablelocomotion=function(self,pc)
  if pc and self.live(pc.Pawn) then pc.Pawn:GetLocomotionComponent():EnableInput();self.log('Locomotion input enabled') end
 end,
 restartinput=function(self,pc)
  if pc and self.live(pc.Pawn) then pc:ClientRestart(pc.Pawn) end
 end,
 repairpawn=function(self,pc)
  if pc and self.live(pc.Pawn) then pc.mPlayerPawn=pc.Pawn;self.log('P1 native pawn linked to engine pawn') end
 end,
 focus=function(_,pc)
  local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
  if pc then lib:SetInputMode_GameOnly(pc);lib:SetFocusToGameViewport() end
 end,
 hideui=function(self)self.state.menu,self.state.showStatus=false,false;self.ui:clear()end,
 modes=function(self)
  local pawn=self.driver.pawn
  if not self.live(pawn) then return end
  local animator=pawn.Controller.mBodyAnimator
  local setup=animator.mAnimSetupComponent
  for _,pair in ipairs({{'mPawnSelf',nil},{'mAnimSetupComponent','mAnimationSetupComponent'},{'mAnimControlComponent','mAnimationControlComponent'},{'mAnimOverrideComponent','mAnimationOverrideComponent'},{'mFlowControl','mFlowControlComponent'}}) do
   self.log('Animator '..pair[1]..'='..self:name(animator[pair[1]]))
   if pair[2] then self.log('Own '..pair[2]..'='..self:name(pawn[pair[2]])) end
  end
  self.log('Locomotion default='..setup.DefaultLocomotionMode:ToString())
  for i=1,#setup.LocomotionModes do self.log('Locomotion mode '..setup.LocomotionModes[i].LocomotionName:ToString()) end
 end,
 bindings=function(self,pc)
  local settings=StaticFindObject('/Script/Engine.Default__InputSettings')
  for i=1,#settings.ActionMappings do
   local m=settings.ActionMappings[i]
   self.log('BIND '..m.ActionName:ToString()..' '..m.Key.KeyName:ToString())
  end
  for i=1,#settings.AxisMappings do
   local m=settings.AxisMappings[i]
   self.log('AXIS '..m.AxisName:ToString()..' '..m.Key.KeyName:ToString()..' '..tostring(m.Scale))
  end
  if not pc then return end
  self.log('P1 tick='..tostring(pc:IsActorTickEnabled())..' ignored='..tostring(pc:IsMoveInputIgnored()))
  for _,key in ipairs({'LeftControl','RightControl','LeftShift','RightShift','LeftAlt','RightAlt','LeftWindows','RightWindows'}) do
   self.log('Modifier '..key..'='..tostring(pc:IsInputKeyDown({KeyName=FName(key)})))
  end
  self.log('P1 input='..self:name(pc.InputComponent))
  self.log('P1 native pawn='..self:name(pc.mPlayerPawn))
  if self.live(pc.Pawn) then self.log('P1 pawn tick='..tostring(pc.Pawn:IsActorTickEnabled())) end
 end,
 keytest=function(self)
  local lib=StaticFindObject('/Script/Helios.Default__ChalkboardBlueprintsLibrary')
  for _,name in ipairs({'Jump','Grab','Sneak','Sprint'}) do
   local key=lib:MakeChalkboardSectionKeyFromName(FName('/Input/'..name),{mType={PinCategory=FName('bool')}})
   self.log('Resolved '..name..' | '..tostring(key.mSectionKeyPath)..' | '..tostring(key.mKeyData.mSectionPath)..' | '..key.mKeyData.mKey:ToString())
  end
 end,
 actions=function(self)
  local count=0
  for _,action in pairs(FindAllOf('FlowControlAction') or {}) do
   if self.live(action) then
    local ok,result=pcall(function()return tostring(action.mCommand.mSectionKeyPath)end)
    if ok then self.log('Native action '..action:GetFullName()..' | '..result) end
    count=count+1;if count>=40 then break end
   end
  end
 end,
 reload=function(self)self.log('Reinicia el juego para cargar cambios; recarga en caliente deshabilitada')end}

function Diagnostics:poll(pc)
 local f=self.request and self.io.open(self.request,'r')
 if not f then return end
 local command=f:read('*l');f:close();os.remove(self.request)
 local run=commands[command]
 if run then run(self,pc) end
end

return Diagnostics
