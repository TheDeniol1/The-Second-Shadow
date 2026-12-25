-- The Second Shadow: local co-op for Little Nightmares II.
-- La versión va lo primero en el registro, antes de cargar nada más, para que
-- cualquier UE4SS.log que llegue con un fallo diga qué versión era.
local Version=require('coop_version')
print('[LN2LocalCoop] The Second Shadow '..Version.label..' ('..Version.semver..')\n')
local UE=require('UEHelpers')
local Input=require('coop_input')
local Call=require('coop_call')
local Driver=require('mono_driver')
local Actions=require('mono_actions')
local PrimaryLink=require('primary_link')
local PrimaryRecovery=require('primary_recovery')
local Death=require('coop_death')
local Separation=require('coop_separation')
local SeparationFX=require('separation_fx')
local Spawn=require('coop_spawn')
local SpawnNative=require('spawn_native')
local UI=require('coop_ui')
local Menu=require('coop_menu')
local UISound=require('ui_sound')
local MenuSession=require('menu_session')
local NativeInput=require('native_input')
local Bindings=require('coop_bindings')
local PadBindings=require('coop_padbindings')
local TPBindings=require('tp_bindings')
local Teleport=require('coop_teleport')
local TPNative=require('tp_native')
local Gamepad=require('coop_gamepad')
local Hats=require('coop_hats')
local HatsMenu=require('hats_menu')
local SixAppearance=require('six_appearance')
local MonoSkin=require('mono_skin')
local CharPanel=require('char_panel')
local SixControl=require('six_control')
local SixCutaway=require('six_cutaway')
local Hoist=require('six_hoist')
local Camera=require('coop_camera')
local CinematicTrace=require('cinematic_trace')
local HunterTrace=require('hunter_trace')
local Cinematics=require('coop_cinematics')
local CinematicNative=require('cinematic_native')
local TVScene=require('cinematic_tv')
local StoryTV=require('cinematic_tv_story')
local LedgeRescue=require('hand_offer')
local RescueInput=require('rescue_input')
local Events=require('coop_events')
local SubjectTrace=require('subject_trace')
local StoryItems=require('coop_story_items')
local BullyHead=require('coop_bully_head')
local Weapons=require('coop_weapons')
local BullyRules=require('coop_bully_rules')
local MusicBox=require('music_box_transition')
local TowerAxe=require('tower_axe_transition')
local FinalBridge=require('final_bridge')
local Finale=require('finale_scene')
local FinaleNative=require('finale_native')
local SecretEnding=require('secret_ending')
local Lift=require('coop_lift')
local Leash=require('coop_leash')
local ledgeRescue,primaryRecovery,weapons
local state={enabled=false,menu=false,menuPage='home',preset=1,cameraMode=1,split=false,showStatus=true,status='Desactivado',appearance={},tp={effects=true},eventRedirect=true,quickSpawn=true}
local function log(s) print('[LN2LocalCoop] '..s..'\n') end
local function live(o) return o~=nil and o~=false and o:IsValid() and not o:HasAnyInternalFlags(EInternalObjectFlags.PendingKill) end
local function same(a,b) return live(a) and live(b) and a:GetAddress()==b:GetAddress() end
local function world(a,b) return live(a) and live(b) and same(a:GetWorld(),b:GetWorld()) end
local call=Call.new(live,same,log,function(pawn)
 return ledgeRescue and ledgeRescue.base:ledge(pawn)~=nil
end)
local previousSplitLayout
local appliedSplitLayout
local previousOcclusionQueries
local function setSplit(pc,enabled)
 local layout=state.cameraMode==4 and 1 or 0 -- TwoPlayerSplitscreenLayout: horizontal / vertical.
 local changed=state.split~=enabled or (enabled and appliedSplitLayout~=layout)
 if not changed and (enabled or previousOcclusionQueries==nil) then return false end
 local viewport=UE.GetGameViewportClient()
 local context=live(pc) and pc or (live(viewport) and viewport.World or nil)
 if changed then
  local settings=UE.GetGameMapsSettings()
  if enabled then
   if not state.split then previousSplitLayout=settings.TwoPlayerSplitscreenLayout end
   settings.TwoPlayerSplitscreenLayout=layout
   appliedSplitLayout=layout
  elseif previousSplitLayout~=nil then
   settings.TwoPlayerSplitscreenLayout=previousSplitLayout
   previousSplitLayout=nil
   appliedSplitLayout=nil
  end
  settings.bUseSplitscreen=enabled
  if live(context) then UE.GetGameplayStatics():SetForceDisableSplitscreen(context,false) end
  state.split=enabled
 end
 if live(context) then
  local system=StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
  local controller=live(pc) and pc or nil
  local variable='r.AllowOcclusionQueries'
  -- The original occlusion queries can incorrectly hide geometry in P1's split view.
  if enabled and previousOcclusionQueries==nil then
   previousOcclusionQueries=system:GetConsoleVariableIntValue(variable)
   if previousOcclusionQueries~=0 then system:ExecuteConsoleCommand(context,variable..' 0',controller) end
  elseif not enabled and previousOcclusionQueries~=nil then
   if previousOcclusionQueries~=0 then
    system:ExecuteConsoleCommand(context,variable..' '..previousOcclusionQueries,controller)
   end
   previousOcclusionQueries=nil
  end
 end
 return changed
end
local listenerError
local function restorePrimaryListener(first,second)
 if not (live(first) and live(second) and live(second.Player) and second.Player.ControllerId==1) then return end
 local visible,hidden=first.PlayerCameraManager,second.PlayerCameraManager
 if not world(visible,hidden) or same(visible,hidden) then return end
 local path=hidden:GetFullName():match('^%S+ (.+)$')
 if not path then return end
 local listener=StaticFindObject(path..'.DefaultListener')
 if not (live(listener) and same(listener:GetOuter(),hidden)) then return end
 local audio=StaticFindObject('/Script/Helios.Default__AudioSystemsBlueprintLibrary')
 if not live(audio) then return end
 local ok,err=pcall(audio.RegisterDefaultListener,audio,visible)
 if ok then
  listenerError=nil
  log('Audio espacial anclado a la camara de P1')
 elseif err~=listenerError then
  listenerError=err
  log('Oyente de audio: '..tostring(err))
 end
end
local ui=UI.new(live,Menu,log)
local menuSession=MenuSession.new(UE.GetGameplayStatics,
 function()return StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')end,live,same)
local function p1()
 local viewport=UE.GetGameViewportClient()
 if not live(viewport) or not live(viewport.World) then return end
 local pc=UE.GetGameplayStatics():GetPlayerController(viewport.World,0)
 if live(pc) and live(pc.Player) and pc.Player.ControllerId==0 then return pc end
end
local function down(pc,key) return pc:IsInputKeyDown({KeyName=FName(key)}) end
local root=debug.getinfo(1,'S').source:match('^@(.+[\\/])')
local preferences=root and (root..'preferences.ini')
local native=NativeInput.new(root,live,log)
local function menuDown(pc,key)
 local code=RescueInput.code(key)
 if code and native.api and native.api.key_down then return native.api.key_down(code) end
 return down(pc,key)
end
local camera=Camera.new(native.api,live,log)
-- Sin local nuevo: main.lua está en el límite de 200 variables locales.
camera.firstPerson=require('first_person').new(native.api,live,log)
state.fp=camera.firstPerson
local savedPreferences=''
if preferences then
 -- El ZIP no trae preferences.ini para no pisar tus ajustes al actualizar:
 -- la primera vez se usan los valores de preferences-default.ini.
 local f=io.open(preferences,'r') or io.open(root..'preferences-default.ini','r')
 if f then local data=f:read('*a'); f:close()
  local n=tonumber(data:match('preset=(%d+)')); if n and Input.presets[n] then state.preset=n end
  state.showStatus=data:match('showStatus=(%d)')~='0'
  savedPreferences=data
 end
end
-- separation= guarda el modo de «Al separarse». Las versiones anteriores solo
-- escribían 0 o 1 (separación peligrosa), que coinciden con Desactivado y Reiniciar.
local separation
do
 local saved='\n'..savedPreferences..'\n'
 separation=Separation.new(tonumber(saved:match('\nseparation=([012])\r?\n')) or 0,
  tonumber(saved:match('\nseparation%.tolerance=(%d+)\r?\n')))
 separation.notice=saved:match('\nseparation%.notice=0\r?\n')==nil
 separation.tv=saved:match('\nseparation%.tv=0\r?\n')==nil
end
state.language=('\n'..savedPreferences..'\n'):match('\nui%.language=en\r?\n') and 'en' or 'es'
state.cameraMode=tonumber(('\n'..savedPreferences..'\n'):match('\ncamera%.mode=([1234])\r?\n')) or 1
do
 local original=('\n'..savedPreferences..'\n'):match('\ncamera%.original=([01])\r?\n')
 if original then state.cameraOriginal=original=='1'
 elseif state.cameraMode==2 then
  -- Older preferences: mode 2 was the game's own camera. Keep it, now as the Original framing switch.
  state.cameraOriginal,state.cameraMode=true,1
 end
end
-- The mod drives the shared camera in stable (1) and shared framing (2), unless Original is on.
local function modCamera()return not state.cameraOriginal and (state.cameraMode==1 or state.cameraMode==2)end
camera.framing=state.cameraMode==2
state.fillScreen=('\n'..savedPreferences..'\n'):match('\ncamera%.fill=1\r?\n')~=nil
camera.firstPerson:load(savedPreferences)
-- La observación de consultas de jugador (Sujeto) es solo para investigar
-- eventos nuevos: revisa cada consulta del juego y daba tirones en la Escuela.
-- Se enciende a mano con diag.subject=1 en preferences.ini.
state.subjectTrace=('\n'..savedPreferences..'\n'):match('\ndiag%.subject=1\r?\n')~=nil
state.eventsDiag=('\n'..savedPreferences..'\n'):match('\ndiag%.events=1\r?\n')~=nil
-- Registro de los sonidos de P2 (para quitar su voz si no es Mono): diag.voice=1.
state.voiceDiag=('\n'..savedPreferences..'\n'):match('\ndiag%.voice=1\r?\n')~=nil
-- Desde la 1.0 Beta 1 todas las ayudas vienen encendidas y Eventos de P2 forma parte
-- del juego. Los ajustes de antes (sin prefs.version=2) guardaban el impulso y los
-- eventos como experimentos apagados: se encienden una vez y luego se respeta lo que elijas.
do
 local saved='\n'..savedPreferences..'\n'
 local current=saved:match('\nprefs%.version=(%d+)\r?\n')
 state.prefsMigrated=savedPreferences~='' and tonumber(current or '0')<2
 state.airRescue=saved:match('\nrescue%.air=0\r?\n')==nil
 state.quickSpawn=saved:match('\nspawn%.quick=0\r?\n')==nil
 state.nativeMenu=saved:match('\nmenu%.native=0\r?\n')==nil
 state.jumpAssist=state.prefsMigrated or saved:match('\nrescue%.jump=0\r?\n')==nil
 state.eventRedirect=state.prefsMigrated or saved:match('\nevents%.redirect=0\r?\n')==nil
end
if state.prefsMigrated then log('Ajustes de una versión anterior: impulso de compañero y Eventos de P2 encendidos') end
state.separation=separation
local controls=Bindings.new(Input.presets[state.preset],savedPreferences)
local tpControls
state.controls=controls
local gamepad=Gamepad.new(native.api and native.api.gamepad,
 function() return UE.GetGameMapsSettings() end, tonumber(savedPreferences:match('pad%.owner=(%d+)')),log)
state.gamepad=gamepad
local padControls=PadBindings.new(savedPreferences)
gamepad.bindings=padControls
state.padControls=padControls
local function p2Input(pc)
 return gamepad:input() or Input.sample(controls.bindings,function(key)
  if ledgeRescue and ledgeRescue.control.active and native.api and native.api.key_down then
   local code=RescueInput.code(key)
   return code and native.api.key_down(code)or false
  end
  return pc and down(pc,key)
 end)
end
-- Modo online (coop_online.lua): en el anfitrion, los controles de P2 llegan
-- del invitado por la red de Steam; en el invitado, se envian los suyos.
local Online=require('coop_online')
local localP2Input=p2Input
local online=Online.new({root=root,log=log,version=Menu.version,
 sample=function()return localP2Input(p1())end,pad=native.api and native.api.gamepad,
 foreground=function()return native:foreground()end,language=function()return state.language end})
state.online=Online.enabled and online or nil
p2Input=function(pc)return online:remoteInput() or localP2Input(pc)end
state.tp.effects=savedPreferences:match('tp%.effects=(%d)')~='0'
-- El cooperativo viene encendido y el mod recuerda si lo dejaste apagado.
state.coopWanted=savedPreferences:match('coop%.enabled=(%d)')~='0'
local autoCoop=state.coopWanted
for key,value in ('\n'..savedPreferences):gmatch('\nappearance%.([%w_]+)=([^\r\n]*)')do
 state.appearance[key]=value
end
local hats=Hats.new(live,same,state.appearance,log)
state.hats=hats
-- Pantalla de sombreros del propio juego para P2; si no se puede abrir se usa la lista.
local hatsMenu=HatsMenu.new({live=live,log=log})
state.playAsSix=state.appearance.six=='1'
-- Botón Multijugador en el menú principal y de pausa del juego: abre el menú del
-- cooperativo (antes F6). Los logros del mod se abren desde el menú Multijugador.
-- F6 solo se activa para pruebas con dev.f6=1 en preferences.ini.
local devF6=('\n'..savedPreferences..'\n'):match('\ndev%.f6=1\r?\n')~=nil
local toggleMenu
local gameMenu
local okAchievements,errAchievements=pcall(function()
 gameMenu=require('game_menu').install({state=state,log=log,live=live,root=root,p1=p1,focused=function()return native:foreground()end,
  seen=function(cls,full,object)if cls=='WDG_MaskMenu_C' then hatsMenu:learn(full,object)end end,
  multiplayer={
   open=function()if not state.menu then toggleMenu()end end,
   close=function()if state.menu then toggleMenu()end end,
   isOpen=function()return state.menu==true end,
   back=function()
    if not state.menu or state.menuPage=='home' or state.menuPage=='hatsGame' or state.menuPage=='achievements' then return false end
    controls.capture=nil;if tpControls then tpControls.capture=nil end
    if state.padControls then state.padControls.capture=nil end
    state.menuPage=Menu.parentPage(state.menuPage)
    return true
   end,
   capturing=function()return controls.capture~=nil or (tpControls~=nil and tpControls.capture~=nil)
    or (state.padControls~=nil and state.padControls.capture~=nil)end,
   busy=function()return state.menu==true and (state.menuPage=='hatsGame' or state.menuPage=='achievements' or (state.native~=nil and state.native:busy()))end,
   achievementsClosed=function()if state.menu and state.menuPage=='achievements' then state.menuPage='home' end end},
  keyDown=function(key)local code=RescueInput.code(key)return code and native.api and native.api.key_down and native.api.key_down(code)or false end,
  playing=function()local pc=p1();local pawn=pc and pc.Pawn
   return live(pawn) and pawn:GetFullName():find('BP_PlayerPawn_C',1,true)~=nil and not UE.GetGameplayStatics():IsGamePaused(pc)end})
end)
if not okAchievements then log('Botón Multijugador no disponible: '..tostring(errAchievements)) end
local sixAppearance=SixAppearance.new(live,same,log,state.appearance)
local monoSkin=MonoSkin.new(live,same,log,state.appearance)
local charPanel=CharPanel.new({live=live,log=log,skin=monoSkin,language=function()return state.language end})
local hoist=Hoist.new({live=live,same=same,log=log,math=UE.GetKismetMathLibrary})
local function actionKey(name)
 local lib=StaticFindObject('/Script/Helios.Default__ChalkboardBlueprintsLibrary')
 return lib:MakeChalkboardSectionKeyFromName(FName('/FlowControl/'..name),{mType={PinCategory=FName('bool')}})
end
local sixCutaway=SixCutaway.new({live=live,world=world,log=log})
local sixControl=SixControl.new({live=live,same=same,world=world,key=actionKey,log=log,
 storyPawn=function(pawn)return sixAppearance:storyPawn(pawn)end,
 crouch=function(animator,held)native:sixCrouch(animator,held)end,
 ownsAssist=function(pawn)
  return hoist:ownsPawn(pawn) or (ledgeRescue and ledgeRescue:ownsAnimation(pawn))
 end,
 park=function()sixAppearance:restore()end})
local function syncAppearance(second,pawn,first)
 if state.playAsSix then
  if monoSkin.worn then monoSkin:restore() end
  local applied,reason
  local story=sixControl:actor()
  if story and world(pawn,story) then
   sixAppearance:observeOutfit(pawn,story)
  elseif not story then applied,reason=sixAppearance:sync(second,pawn,first,true) end
  state.sixAppearanceFailed=not applied and reason~=nil
  local ok,err=pcall(hats.hideForSix,hats,second,pawn,first)
  if not ok and err~=sixAppearance.hatError then log('Sombrero en modo Six: '..tostring(err)) end
  sixAppearance.hatError=not ok and err or nil
 else
  if sixAppearance.original then sixAppearance:restore() end
  -- Con otro personaje en lugar de Mono, el sombrero de P2 se oculta como con Six.
  local okSkin,other=pcall(monoSkin.sync,monoSkin,second,pawn,first)
  if not okSkin then log('Personaje P2: '..tostring(other)) end
  -- Con la pantalla de sombreros abierta, el juego cambia la máscara de P2: no se toca
  -- su sombrero hasta que se cierre (leerlo a medio cambio cerraba el juego).
  if hatsMenu:active() then
  elseif okSkin and other then
   pcall(hats.hideForSix,hats,second,pawn,first)
  else
   hats:sync(second,pawn,first)
  end
 end
end
local function save()
 local f=preferences and io.open(preferences,'w')
 if f then
  f:write('preset='..state.preset..'\nshowStatus='..(state.showStatus and '1' or '0')..'\n'..controls:serialize())
  if tpControls then f:write(tpControls:serialize()..'tp.effects='..(state.tp.effects and '1'or'0')..'\n')end
  f:write(padControls:serialize())
  f:write('pad.owner='..gamepad.owner..'\nseparation='..separation.mode..'\ncamera.mode='..state.cameraMode..'\n')
  f:write('separation.tolerance='..separation.tolerance..'\nseparation.notice='..(separation.notice and '1' or '0')
   ..'\nseparation.tv='..(separation.tv and '1' or '0')..'\n')
  f:write('camera.original='..(state.cameraOriginal and '1' or '0')..'\n')
  f:write('camera.fill='..(state.fillScreen and '1' or '0')..'\n')
  f:write(camera.firstPerson:serialize())
  f:write('ui.language='..state.language..'\n')
  f:write('rescue.air='..(state.airRescue and '1' or '0')..'\n')
  f:write('rescue.jump='..(state.jumpAssist and '1' or '0')..'\n')
  f:write('events.redirect='..(state.eventRedirect and '1' or '0')..'\n')
  f:write('spawn.quick='..(state.quickSpawn and '1' or '0')..'\n')
  f:write('menu.native='..(state.nativeMenu and '1' or '0')..'\n')
  f:write('coop.enabled='..(state.coopWanted==false and '0' or '1')..'\n')
  f:write('prefs.version=2\n')
  if devF6 then f:write('dev.f6=1\n') end
  if state.subjectTrace then f:write('diag.subject=1\n') end
  if state.eventsDiag then f:write('diag.events=1\n') end
  if state.voiceDiag then f:write('diag.voice=1\n') end
  local appearanceKeys={}
  for key,value in pairs(state.appearance)do
   if type(key)=='string'and key:match('^[%w_]+$')and type(value)=='string'and not value:find('[\r\n]')then appearanceKeys[#appearanceKeys+1]=key end
  end
  table.sort(appearanceKeys)
  for _,key in ipairs(appearanceKeys)do f:write('\nappearance.'..key..'='..state.appearance[key])end
  f:write('\n');f:close()
 end
end
local function restartLocalPawn(pc,pawn,first,at)
 if not(live(pc.Player)and pc.Player.ControllerId==1 and same(pc.Pawn,pawn)
  and same(pawn.Controller,pc)and not same(pawn,first.Pawn))then return false end
 local mode=first:GetWorld().AuthorityGameMode
 if not live(mode)then return false end
 local transform=UE.GetKismetMathLibrary():MakeTransform(at,first.Pawn:K2_GetActorRotation(),{X=1,Y=1,Z=1})
 pc:UnPossess()
 pawn:K2_DestroyActor()
 mode:RestartPlayerAtTransform(pc,transform)
 return true
end
local nativeActions=Actions.new({
 key=actionKey,
 start=function(a,key) a:BlueprintStartAction(key) end,
 hold=function(a,key) a:BlueprintHoldAction(key) end,
 stop=function(a,key) a:BlueprintStopAction(key) end,
 jump=function(held,wasHeld) return native:jump(held,wasHeld) end,
 crouch=function(a,held) native:crouch(held) end,
 use=function(a,held) native:use(held) end,
 gadget=function(held) native:gadget(held) end,
})
local cinematics,finalBridge,spawnNative,tpNative
local driver=Driver.new({live=live,same=same,sameWorld=world,
 prepare=function(pc,pawn,first)
  local placed=finalBridge:prepare(pc,pawn,first)
  if placed~=nil then return placed end
  return spawnNative:prepareJoin(pc,pawn,first)
 end,
 existing=function(pc)
  local second=UE.GetGameplayStatics():GetPlayerController(pc,1)
  return live(second) and second or nil
 end,
 identity=function(pc) return pc.Player end,
 resolve=function(player)
  local pc=player.PlayerController
  return live(pc) and same(pc.Player,player) and pc or nil
 end,
 clock=function(pc) return UE.GetGameplayStatics():GetRealTimeSeconds(pc) end,
 restart=function(pc,first)
  local mode=first:GetWorld().AuthorityGameMode
  if live(mode) then mode:RestartPlayer(pc) end
 end,
 create=function(pc)
  UE.GetGameMapsSettings().bUseSplitscreen=false
  local second=UE.GetGameplayStatics():CreatePlayer(pc,1,true)
  restorePrimaryListener(pc,second)
  return second
 end,
 configure=function(second,pawn,first)
   local animator=second.mBodyAnimator
   if not live(second.Player)or second.Player.ControllerId~=1
    or not same(pawn.Controller,second)or not live(animator)or not same(animator.mPawnSelf,pawn)
    or not live(pawn.CharacterMovement)or not live(pawn.mAnimationControlComponent)then return false end
   PrimaryLink.ensure(second,{live=live,same=same,isMono=function(pawn)
    return pawn:GetFullName():find('BP_PlayerPawn_C',1,true)~=nil
   end})
   if native.api and not native:bind(second,first)then return false end
   if primaryRecovery then primaryRecovery:invalidate() end
   nativeActions:release(nil)
   second:SetActorTickEnabled(false)
   camera:stop()
   if native.api and modCamera() then camera:start() end
   syncAppearance(second,pawn,first)
 end,
 park=function(pc)
  hoist:reset()
  if ledgeRescue then ledgeRescue:reset()end
  sixControl:restore()
  call:release()
  if cinematics then cinematics:reset()end
  native:vent(false)
  native:cage()
  camera:stop()
  assert(live(pc.Player) and pc.Player.ControllerId==1,'No se retirara un personaje ajeno al jugador 2')
  local first=p1()
  setSplit(first,false)
  local pawn=pc.Pawn
  assert(not(first and same(pawn,first.Pawn)),'No se retirara al primer Mono')
  hats:cleanup()
  sixAppearance:restore()
  monoSkin:restore()
  if live(pawn) then
   pc:UnPossess()
   pawn:K2_DestroyActor()
  end
 end,
 isMono=function(pawn) return pawn:GetFullName():find('BP_PlayerPawn_C',1,true)~=nil end,
 stop=function(pawn)
  native:vent(false)
  native.direction={X=0,Y=0,Z=0}
  native:move(0,0)
  native.faceDirection={X=0,Y=0,Z=0}
  native:face(0,0)
  if live(pawn.Controller) then
   local animator=pawn.Controller.mBodyAnimator
   if live(animator) then nativeActions:release(animator); animator:ClearMoveInput()
   else nativeActions:release(nil) end
  else nativeActions:release(nil)
  end
  if pawn.CharacterMovement.MovementMode==1 then pawn.CharacterMovement:StopMovementImmediately() end
 end,
 move=function(pawn,direction)
  native.direction=direction
  -- LN2's locomotion reads its animation/input chalkboard, not only Pawn input.
  local animator=pawn.Controller.mBodyAnimator
  assert(live(animator),'El segundo Mono no tiene su adaptador de locomocion')
  animator:SetMoveInput(direction)
 end,
 actions=function(pawn,input)
  native:move(input.x or 0,input.y or 0)
  native:face(input.aimX or 0,input.aimY or 0)
  nativeActions:update(pawn.Controller.mBodyAnimator,input,os.clock())
  native:vent(input.grab and native:foreground())
 end,
})
local events=Events.new({live=live,same=same,world=world,p1=p1,driver=driver,native=native,log=log,
 input=p2Input,primaryGrab=function(pawn)return ledgeRescue.base:held(pawn)end})
-- La voz de Mono solo suena si P2 es Mono: con Dark Six, Runaway Kid o Low se calla.
local P2Voice=require('p2_voice')
local p2Voice=P2Voice.new({live=live,same=same,log=log,
 pawn=function(index)
  if index==1 then local pc=p1();return pc and pc.Pawn end
  return driver.pawn
 end,
 -- En modo Six, P2 puede llevar a la Six del juego: Dark Six tampoco habla.
 also=function()
  if not state.playAsSix then return nil end
  local ok,six=pcall(sixControl.actor,sixControl)
  return ok and six or nil
 end,
 muted=function()return state.playAsSix or monoSkin.worn~=nil end,
 trace=function()return state.voiceDiag end})
pcall(p2Voice.install,p2Voice)
local DeepMud=require('coop_deep_mud')
local deepMud=DeepMud.new({live=live,same=same,native=native,log=log,trace=function()return state.subjectTrace end})
local subjects=SubjectTrace.new({native=native,log=log,
 name=function(index)
  local ok,text=pcall(function()return FName(index):ToString()end)
  -- UE4SS builds these names with Number 1, which prints a spurious _0.
  if ok and type(text)=='string' and text~='None' then return (text:gsub('_0$','')) end
 end,
 distances=function(path)
  local pc=p1()
  if not (pc and live(pc.Pawn) and live(driver.pawn)) then return end
  local ok,first,second=pcall(function()
   local actor=StaticFindObject(path)
   if not world(actor,pc.Pawn) then return end
   local at,a,b=actor:K2_GetActorLocation(),pc.Pawn:K2_GetActorLocation(),driver.pawn:K2_GetActorLocation()
   return math.sqrt((at.X-a.X)^2+(at.Y-a.Y)^2+(at.Z-a.Z)^2),math.sqrt((at.X-b.X)^2+(at.Y-b.Y)^2+(at.Z-b.Z)^2)
  end)
  if ok then return first,second end
 end})
local previous
local function status(s) state.status=s; if previous~=s then previous=s; log(s) end end
local separationFX=SeparationFX.new(live,same,log,native.api)
-- Suelta lo que lleva un jugador antes de retirar su cuerpo. Si el cuerpo de
-- P2 desaparece con un objeto en la mano, el objeto queda enganchado a un
-- cuerpo que ya no existe: no se puede volver a coger y la animación de quien
-- lo lleve después se rompe (T-pose).
local function dropHeld(pawn,who)
 if not live(pawn) then log(who..' no tiene cuerpo al volver al punto de control');return end
 local ok,err=pcall(function()
  local interface=pawn:GetPlayerPickupInterface()
  local pickup=live(interface) and interface:GetCurrentlyHeldPickup() or nil
  if not (live(pickup) and same(pickup:GetHolderIfHeld(),pawn)) then
   if live(pickup) then log(who..' tenía '..pickup:GetFullName()..' pero ya no lo sujetaba') end
   return
  end
  pickup:ForceDrop(false)
  log(who..' suelta '..pickup:GetFullName()..' antes de volver al punto de control')
 end)
 if not ok then log('No se pudo soltar el objeto de '..who..': '..tostring(err)) end
end
local function clearSeparation()
 separation:reset();separationFX:clear();state.separationCountdown=nil
end
spawnNative=SpawnNative.new({live=live,same=same,world=world,driver=driver,p1=p1,log=log,session=state,
 clock=function(pc)return UE.GetGameplayStatics():GetTimeSeconds(pc)end,
 landing=function(...)return finalBridge:destination(...)end,clear=function(...)return tpNative:clear(...)end,
 restartLocal=restartLocalPawn,
 -- Efecto de TV del TP al aparecer P2 en la introducción de una partida nueva.
 introEffect=function(pawn,at)tpNative:effects(pawn,at,at,UE.GetGameplayStatics():GetRealTimeSeconds(pawn),true)end,
 storySix=function(pawn)
  if not state.playAsSix then return false end
  local story=sixAppearance:storyPawn(pawn)
  return live(story) and not story.bHidden and story:IsAlive()
 end})
local spawn=Spawn.new(spawnNative:api())
local cinematicTrace=CinematicTrace.new({live=live,same=same,world=world,p1=p1,
 driver=driver,state=state,log=log,phase=function()return spawn.phase end})
cinematicTrace:install()
local hunterTrace=HunterTrace.new({live=live,same=same,world=world,p1=p1,driver=driver,state=state,log=log})
hunterTrace:install()
-- Con Jugar como Six, la Six de la historia no muere: si el juego la deja sin
-- vida es la historia la que la retira (en la Ciudad Pálida, el pasillo que se
-- derrumba la separa de Mono). Contarlo como muerte de P2 volvía al punto de
-- control en bucle. Solo el cuerpo propio de P2 (Mono o Dark Six) cuenta.
local storySixGone
-- Mientras P2 lleva a Six, su Mono está aparcado, oculto y sin colisión en la
-- posición de Six: tampoco cuenta, aunque la historia lo arrastre con ella.
local function deathSecond(six)
 if live(six) then
  local gone=not six:IsAlive()
  if gone and not storySixGone then log('Jugar como Six: la historia retira a Six; no se vuelve al punto de control') end
  storySixGone=gone
  return nil
 end
 storySixGone=nil
 return driver.pawn
end
-- Cuando la historia retira a Six, P2 recupera su Mono (Dark Six) donde estaba
-- Six. En el pasillo que se derrumba ese sitio es mortal y P2 moría al
-- aparecer. Se lleva junto a P1, que es quien sigue la historia.
local function storySixRetired(six,first)
 local retired=not live(six) or six.bHidden or not six:IsAlive()
 local pawn=driver.pawn
 if not (retired and live(pawn) and live(first) and world(first,pawn)) then return end
 local at=first:K2_GetActorLocation()
 pawn.CharacterMovement:StopMovementImmediately()
 if pawn:K2_SetActorLocation({X=at.X,Y=at.Y,Z=at.Z+25},false,{},true)~=false then
  log('Jugar como Six: la historia retiro a Six; P2 vuelve junto a P1')
 end
end
local death=Death.new({live=live,same=same,sameWorld=world,
 alive=function(pawn)return pawn:IsAlive()end,
 begin=function(who,_,lost)
  state.deaths=(state.deaths or 0)+1 -- logros: cuenta cada muerte o pérdida fuera de cámara
  clearSeparation()
  state.menu=false;state.menuPage='home';controls.capture=nil
  local pc=p1();spawn:invalidate(pc and pc.Pawn)
  driver:stop()
  dropHeld(driver.pawn,'P2')
  driver:remove()
  -- El punto de control devuelve las armas del nivel. Las copias de P2 se
  -- retiran aquí: si no, la que P2 llevaba se quedaba enganchada a su cuerpo
  -- retirado y ya no servía.
  if weapons then weapons:reset() end
  log(who..(lost and ' se perdio fuera de camara' or ' murio')..'; esperando el checkpoint para ambos')
 end,
 restart=function(pc,who)
  local lib=StaticFindObject('/Script/Helios.Default__SpawningSystemsLibrary')
  assert(live(lib),'No se encontro el sistema de reaparicion')
  lib:RespawnPlayer(pc)
  log('Reinicio compartido solicitado para '..who)
 end})
tpNative=TPNative.new({UE=UE,live=live,same=same,world=world,p1=p1,driver=driver,
 state=state,spawn=spawn,death=death,log=log,input=function() return p2Input(p1()) end,
 playpal=function()return sixControl:actor(),sixControl.ai~=nil end,
 stopPlaypal=function()sixControl:stop()end})
finalBridge=FinalBridge.new({live=live,same=same,log=log,
 playAsSix=function()return state.playAsSix end,
 clock=function(pc)return UE.GetGameplayStatics():GetTimeSeconds(pc)end,
 clear=function(...)return tpNative:clear(...)end,
 restartLocal=restartLocalPawn})
 local function moveToArrival(pawn,at)
  if same(pawn,driver.pawn) then driver:stop() end
  pawn.CharacterMovement:StopMovementImmediately()
  return pawn:K2_SetActorLocation(at,false,{},true)~=false
 end
 -- Despertar de P2 tras la caja musical y su estado para el registro.
 -- Guardado en el módulo para no pasar del límite de locales de main.lua.
 MusicBox.p2Wake={path='/Game/Characters/Player/Animations/ANIM_Player_HittingMusicBox_SpawnWakeUp.ANIM_Player_HittingMusicBox_SpawnWakeUp'}
 -- Tras golpear con un arma de la historia (caja musical, puerta del hacha) el
 -- juego no le quita el arma a P2: P2 seguía «sujetándola», en T, sin andar y
 -- repitiendo el golpe al caer. Lo único que lo arregla en partida es volver a
 -- crear a P2 (volver al punto de control lo hacía): se le suelta el arma y se
 -- recrea su cuerpo donde está, junto a P1.
 function MusicBox.p2Wake.recreate(pawn,label)
  pcall(function()
   local interface=pawn:GetPlayerPickupInterface()
   local pickup=live(interface) and interface:GetCurrentlyHeldPickup() or nil
   if live(pickup) then pickup:ForceDrop(false);log(label..': P2 suelta '..pickup:GetFullName():match('[^%.:]+$')) end
  end)
  local ok,restarted=pcall(function()
   local first=p1()
   return live(driver.pc) and live(first) and restartLocalPawn(driver.pc,pawn,first,pawn:K2_GetActorLocation())
  end)
  if ok and restarted then log(label..': cuerpo de P2 recreado junto a P1')
  else log(label..': no se pudo recrear a P2 ('..tostring(restarted)..')') end
  return ok,restarted
 end
 function MusicBox.p2Wake.state(pawn)
  local mesh=pawn.Mesh
  local control=pawn.mAnimationControlComponent
  local anim=live(mesh) and mesh:GetAnimInstance()
  local movement=pawn.CharacterMovement
  local pc=pawn.Controller
  local skeletal=live(mesh) and live(mesh.SkeletalMesh) and mesh.SkeletalMesh:GetFullName():match('[^%.]+$') or '?'
  local animClass=live(anim) and anim:GetClass():GetFName():ToString() or '?'
  return 'malla='..skeletal..' modo='..tostring(live(mesh) and mesh.AnimationMode)..' anim='..animClass..' '..string.format('pausa=%s tick=%s tickPose=%s visible=%s oculto=%s animacion=%s clip=%s movimiento=%s sinMover=%s',
   tostring(live(mesh) and mesh.bPauseAnims),tostring(live(mesh) and mesh:IsComponentTickEnabled()),
   tostring(live(mesh) and mesh.VisibilityBasedAnimTickOption),tostring(live(mesh) and mesh.bVisible),
   tostring(pawn.bHidden),tostring(live(anim)),tostring(live(control) and control:IsPlayingOverrideAnimation()),
   tostring(live(movement) and movement.MovementMode),
   tostring(live(pc) and pc:IsMoveInputIgnored()))
 end
 local musicBox=MusicBox.new({live=live,same=same,log=log,
 destination=function(first,second,at)return finalBridge:destination(first,second,at)end,
 canMove=function(pawn)return tpNative:blocked(pawn)==nil end,
  move=moveToArrival,
  wake=function(pawn)
   local mesh=pawn.Mesh
   local before=MusicBox.p2Wake.state(pawn)
   if live(mesh) then
    if mesh.bPauseAnims then mesh.bPauseAnims=false end
    if not mesh:IsComponentTickEnabled() then mesh:SetComponentTickEnabled(true) end
    -- La escena del golpe anima la malla en modo «una sola animación»; al
    -- terminar en P2 no se devolvía al modo de animación normal, y como Mono
    -- se mueve con la animación, P2 quedaba en T y sin moverse.
    local first=p1() and p1().Pawn
    local firstMesh=live(first) and first.Mesh
    log('Caja musical: modo de animación P1='..tostring(live(firstMesh) and firstMesh.AnimationMode)
     ..' P2='..tostring(mesh.AnimationMode))
    if mesh.AnimationMode~=0 then
     mesh:SetAnimationMode(0)
     log('Caja musical: P2 vuelve al modo de animación normal ('..tostring(mesh.AnimationMode)..')')
    end
    -- Con Dark Six la malla de Mono está oculta y la de Six copia su pose.
    if state.playAsSix and mesh.VisibilityBasedAnimTickOption~=0 then mesh.VisibilityBasedAnimTickOption=0 end
   end
   -- Tras golpear la caja, el juego retira el arma a quien golpea, pero a P2
   -- no: P2 seguía «sujetando» el arma, sin animación de andar (en T) y al
   -- caer de un salto repetía el golpe. Se suelta el arma de P2.
   pcall(function()
    local interface=pawn:GetPlayerPickupInterface()
    local pickup=live(interface) and interface:GetCurrentlyHeldPickup() or nil
    log('Caja musical: arma de P2 '..(live(pickup) and pickup:GetFullName() or 'ninguna')
     ..(live(pickup) and (' sujeta='..tostring(same(pickup:GetHolderIfHeld(),pawn))) or ''))
    if live(pickup) then
     pickup:ForceDrop(false)
     log('Caja musical: P2 suelta el arma tras su golpe')
    end
    if not MusicBox.p2Wake.dumped then
     MusicBox.p2Wake.dumped=true
     pcall(events.dumpObject,events,'Caja musical: recogida de P2',interface)
    end
   end)
   local okRestart,restarted=MusicBox.p2Wake.recreate(pawn,'Caja musical')
   if okRestart and restarted then return end
   local movement=pawn.CharacterMovement
   if live(movement) and movement.MovementMode==0 then movement:SetMovementMode(1,0) end
   local pc=pawn.Controller
   if live(pc) and pc:IsMoveInputIgnored() then pc:ResetIgnoreMoveInput() end
   local asset=StaticFindObject(MusicBox.p2Wake.path)
   if not live(asset) then LoadAsset(MusicBox.p2Wake.path);asset=StaticFindObject(MusicBox.p2Wake.path) end
   if live(asset) and live(pawn.mAnimationOverrideComponent) then
    pawn.mAnimationOverrideComponent:PlayAnimationSequenceOverride2(asset,1,false,0,.05,.15)
    log('Caja musical: P2 se despierta en la sala nueva ('..before..')')
   else
    log('Caja musical: falta el despertar de P2 ('..before..')')
   end
   -- Dark Six es otra malla que copia la pose de la de Mono; tras la caja
   -- quedaba en T: se vuelve a enlazar a la pose de P2.
   if state.playAsSix then
    local ok,result=pcall(sixAppearance.refreshPose,sixAppearance,pawn)
    log('Caja musical: pose de Dark Six '..(ok and tostring(result) or ('error: '..tostring(result))))
   end
   MusicBox.p2Wake.pawn,MusicBox.p2Wake.checkAt=pawn,nil
  end})
 local function heldAtTowerDoor(pawn)
  return events:heldActor(pawn,pawn:GetPlayerPickupInterface())
 end
 local towerAxe=TowerAxe.new({same=same,log=log,held=heldAtTowerDoor,
  secondCrossed=function(pawn)MusicBox.p2Wake.recreate(pawn,'Puerta del hacha')end,
  trace=function(first,second,a,b)
   local function anim(pawn)
    local control=pawn.mAnimationControlComponent
    local asset=live(control) and control:IsPlayingOverrideAnimation() and control.mCurrentAnimStateAsset
    return live(asset) and asset:GetFullName():match('%.([^%.]+)$') or '-'
   end
   local function axe(pawn) return TowerAxe.isAxe(heldAtTowerDoor(pawn)) and ' con hacha' or '' end
   log(string.format('Puerta del hacha: P1 (%.0f, %.0f, %.0f) %s%s vivo=%s | P2 (%.0f, %.0f, %.0f) %s%s vivo=%s',
    a.X,a.Y,a.Z,anim(first),axe(first),tostring(first:IsAlive()),b.X,b.Y,b.Z,anim(second),axe(second),tostring(second:IsAlive())))
  end,
  grounded=function(pawn)return live(pawn.CharacterMovement) and pawn.CharacterMovement.MovementMode==1 end,
  canMove=function(pawn)
   if not TowerAxe.isAxe(heldAtTowerDoor(pawn)) then return tpNative:blocked(pawn)==nil end
   local control=pawn.mAnimationControlComponent
   local anim=live(pawn.Mesh) and pawn.Mesh:GetAnimInstance()
   local grab=live(anim) and anim.mCurrentlyActiveGrabInterface or nil
   return live(pawn.CharacterMovement) and pawn.CharacterMovement.MovementMode==1
    and live(control) and not control:IsPlayingOverrideAnimation()
    and live(anim) and (not live(grab) or same(grab,pawn:GetPlayerPickupInterface()))
  end,
  destination=function(anchor,follower,at)
   local start={X=at.X,Y=at.Y,Z=at.Z+4}
   return finalBridge:destination(anchor,follower,at,function(candidate)
    return tpNative:clear(follower,anchor,start,candidate)
   end,{{0,-100},{0,100},{-100,0},{100,0},{-72,-72},{72,-72},{-72,72},{72,72}})
  end,
  move=moveToArrival})
tpControls=TPBindings.new(controls,savedPreferences,function(key)return tpNative:primaryKeys()[key]end)
state.tp.controls=tpControls
local teleport=Teleport.new(tpNative:api())
local cinematicNative=CinematicNative.new({UE=UE,live=live,same=same,world=world,
 p1=p1,driver=driver,state=state,spawn=spawn,death=death,log=log,
 landing=function(first,second,at,accepts)return finalBridge:destination(first,second,at,accepts)end,
 sequence=function(name,pawn)return cinematicTrace:sequence(name,pawn)end,
 clear=function(...)return tpNative:clear(...)end,active=function()return cinematics and cinematics.active end})
local storyItems=StoryItems.new({live=live,same=same,world=world,native=native,log=log,gameplay=UE.GetGameplayStatics,
 canEquip=function(pawn)return cinematicNative:available(pawn)end})
local bullyHead=BullyHead.new({live=live,same=same,world=world,native=native,log=log,
 input=function()return p2Input(p1())end,six=function()return state.playAsSix==true end,
 hideMask=function()
  local ok,err=pcall(hats.hideForSix,hats,driver.pc,driver.pawn,p1())
  if not ok then log('Cabeza de P2: mascara en modo Six: '..tostring(err)) end
 end})
weapons=Weapons.new({live=live,same=same,world=world,log=log})
local bullyRules=BullyRules.new({live=live,same=same,world=world,native=native,log=log})
local pawnClass,elevatorCache
local lift=Lift.new({log=log,
 base=function(p)
  local ok,b=pcall(function()return p:GetMovementBase()end)
  if ok and live(b)then return b end
 end,
 key=function(c)return c:GetAddress()end,
 at=function(o)
  if not live(o)then return nil end
  if o.K2_GetComponentLocation then return o:K2_GetComponentLocation()end
  return o:K2_GetActorLocation()
 end,
 physics=function(c)
  local ok,on=pcall(function()return c:IsSimulatingPhysics(FName('None'))end)
  return ok and on==true
 end,
 pawnFloor=function(c)
  pawnClass=live(pawnClass)and pawnClass or StaticFindObject('/Script/Engine.Pawn')
  local owner=c:GetOwner()
  return not live(owner)or (live(pawnClass)and owner:IsA(pawnClass))
 end,
 name=function(c)
  local owner=live(c)and c:GetOwner()
  return live(owner)and owner:GetFullName()or (live(c)and c:GetFullName()or '-')
 end,
 -- The floor's actor and the actors it hangs from stop ticking their timelines.
 freeze=function(c)
  local list,actor={},c:GetOwner()
  while live(actor)and #list<4 do
   list[#list+1]={actor=actor,dilation=actor.CustomTimeDilation}
   actor.CustomTimeDilation=0
   actor=actor:GetAttachParentActor()
  end
  return #list>0 and list or nil
 end,
 unfreeze=function(list)
  for _,entry in ipairs(list or {})do
   if live(entry.actor)then entry.actor.CustomTimeDilation=entry.dilation or 1 end
  end
 end,
 sequences=function()return cinematicTrace.sequences end,
 -- The game's elevator actors, looked up again every five seconds.
 elevators=function()
  local now=os.clock()
  if not elevatorCache or now>=elevatorCache.at then
   local list,pc={},p1()
   for _,class in ipairs({'PP_ElevatorSimple_C','PP_Elevator_C'})do
    local ok,found=pcall(FindAllOf,class)
    for _,actor in ipairs(ok and found or {})do
     if pc and world(actor,pc)then list[#list+1]=actor end
    end
   end
   elevatorCache={at=now+5,list=list}
  end
  local list={}
  for _,actor in ipairs(elevatorCache.list)do if live(actor)then list[#list+1]=actor end end
  return list
 end,
 parts=function(actor)
  local class=StaticFindObject('/Script/Engine.PrimitiveComponent')
  local list,found={},actor:K2_GetComponentsByClass(class)
  if type(found)=='table' then
   for _,part in ipairs(found)do if live(part)then list[#list+1]=part end end
  else
   found:ForEach(function(_,element)
    local part=element:get()
    if live(part)then list[#list+1]=part end
   end)
  end
  return list
 end,
 bounds=function(actor)
  local origin,extent={},{}
  local ok=pcall(function()actor:GetActorBounds(false,origin,extent,false)end)
  if not ok then actor:GetActorBounds(false,origin,extent)end
  if origin.X and extent.X then
   return {origin={X=origin.X,Y=origin.Y,Z=origin.Z},extent={X=extent.X,Y=extent.Y,Z=extent.Z}}
  end
 end,
 pause=function(actor)
  local player=live(actor)and actor.SequencePlayer
  if live(player)and player:IsPlaying()then player:Pause();return true end
 end,
 resume=function(actor)
  local player=live(actor)and actor.SequencePlayer
  if live(player)and player:IsPaused()then player:Play()end
 end})
cinematics=Cinematics.new(cinematicNative:api())
cinematicNative:install()
local finaleNative=FinaleNative.new({UE=UE,p1=p1,live=live,same=same,world=world,driver=driver,log=log,
 clear=function(p,from,to)return tpNative:clear(p,nil,from,to)end,
 playPose=function(...)return cinematicNative:playLocalPose(...)end,
 stopPose=function(pawn,clip)cinematicNative:stopLocalPose(pawn,clip,true)end})
local finaleApi=finaleNative:api()
local finale=Finale.new(finaleApi)
-- El final oculto «Tú y yo» queda fuera de la Beta 1 hasta pulirlo.
local secretEnding=SecretEnding.new({disabled=true,live=live,same=same,log=log,
 animation=function(p)return finaleNative:animation(p)end,
 holdsWeapon=function(p)return finaleNative:holdsWeapon(p)end,
 p2Swing=function()return events and events.box=='golpe' end,
 unlocked=function()
  local registry=gameMenu and gameMenu.registry
  return registry and registry:isUnlocked(SecretEnding.achievement) or false
 end,
 pull=function(p)return finaleApi.pull(p)end,
 secretGrab=function(p)return finaleApi.secretGrab(p)end,
 secretPull=function(p)return finaleApi.secretPull(p)end,
 secretSixPose=function(kind,p)return finaleApi.secretSixPose(kind,p)end,
 secretHug=function(p)finaleApi.secretHug(p)end,
 secretRelease=function(p)finaleApi.secretRelease(p)end,
 frame=function(p,progress)finaleApi.frameRescue(p);finaleApi.pushIn(progress)end,
 fade=function(duration)finaleApi.fade(duration)end,
 card=function()
  finaleApi.card(state.language=='en' and 'You and Me\nWe are in this together now'
   or 'Tú y yo\nAhora estamos juntos en esto')
 end,
 credits=function()return finaleNative:credits()end,
 hug=function(p,now)finaleApi.hug(p,now)end,
 release=function()finaleApi.clearHug();finaleApi.releaseCamera();finaleApi.clearFade()end,
 restore=function()
  local f=root and io.open(root..'final_oculto.ini','r')
  if not f then return false end
  local text=f:read('*a') or ''
  f:close()
  return text:find('armado=1',1,true)~=nil
 end,
 store=function(on)
  local f=root and io.open(root..'final_oculto.ini','w')
  if not f then return end
  f:write('# The Second Shadow - final oculto pendiente del puente.\narmado='..(on and '1' or '0')..'\n')
  f:close()
 end})
local television=TVScene.new({live=live,same=same,world=world,log=log,
 enabled=function()return state.enabled end,
 pair=function()
  if spawn.phase~='active' or spawn.pending or death.pending or sixControl:actor() then return end
  local first,second,pc=cinematicNative:pair()
  if first and first:IsAlive() and second:IsAlive() then
   return first,second,UE.GetGameplayStatics():GetTimeSeconds(pc)
  end
 end,
 grounded=function(pawn)return live(pawn.CharacterMovement) and pawn.CharacterMovement.MovementMode==1 end,
 canMove=function(pawn)
  local pc=p1()
  return (not pc or not same(pawn,pc.Pawn) or not pc:IsMoveInputIgnored()) and cinematicNative:available(pawn)
 end,
 owns=function(pawn,clip)return cinematicNative:owns(pawn,clip)end,
 stop=function(pawn,clip)cinematicNative:stopLocalPose(pawn,clip,true)end,
 play=function(...)return cinematicNative:playLocalPose(...)end,
 landing=function(...)return finalBridge:destination(...)end,
 move=function(pawn,at)
  if same(pawn,driver.pawn) then driver:stop() end
  pawn.CharacterMovement:StopMovementImmediately()
  return pawn:K2_SetActorLocation(at,false,{},true)~=false
 end})
local storyTV=StoryTV.new({live=live,same=same,world=world,log=log,
 grounded=function(pawn)return live(pawn.CharacterMovement) and pawn.CharacterMovement.MovementMode==1 end,
 canMove=function(pawn)return live(pawn.CharacterMovement)end,
 landing=function(...)return finalBridge:destination(...)end,
 move=function(pawn,at)
  if same(pawn,driver.pawn) then driver:stop() end
  pawn.CharacterMovement:StopMovementImmediately()
  return pawn:K2_SetActorLocation(at,false,{},true)~=false
 end,
 -- Solo el actor y la malla principal: las piezas de ropa o sombrero ocultas a propósito siguen igual.
 show=function(pawn)
  if pawn.bHidden then pawn:SetActorHiddenInGame(false) end
  local mesh=pawn.Mesh
  if live(mesh) then
   if mesh.bHiddenInGame then mesh:SetHiddenInGame(false,false) end
   if not mesh.bVisible then mesh:SetVisibility(true,false) end
  end
 end})
ledgeRescue=LedgeRescue.new({UE=UE,live=live,same=same,world=world,p1=p1,driver=driver,
 state=state,spawn=spawn,death=death,gamepad=gamepad,log=log,
 playpal=function()return sixControl:actor(),sixControl.ai~=nil end,
 ownsPrimary=function(pawn)return ledgeRescue:ownsAnimation(pawn)end,
 cameraYaw=function(pawn)
  local pc=p1()
  local manager=state.split and not same(pawn,pc.Pawn) and driver.pc.PlayerCameraManager or pc.PlayerCameraManager
  return manager:GetCameraRotation().Yaw
 end,
 clock=function()local pc=p1();return pc and UE.GetGameplayStatics():GetRealTimeSeconds(pc)or os.clock()end,
 physicalKey=native.api and native.api.key_down,
 offerHeld=function(role)
  local key=role==1 and 'F1' or 'F2'
  local conflict=false
  for _,value in pairs(controls.bindings)do if value==key then conflict=true end end
  for _,value in pairs(tpControls.bindings)do if value==key then conflict=true end end
  local keyboard=not conflict and native.api and native.api.key_down and native.api.key_down(role==1 and 112 or 113)
  local pad=gamepad:forRole(role)
  return keyboard==true or (pad and pad.assist==true) or (role==2 and online:remoteAssist()) or false
 end,
 foreground=function()return native:foreground()end,input=function()return p2Input(p1())end})
local sixFinaleStatus='Dark Six ha desaparecido'
local function disable(reason)
 events:setEnabled(false)
 pcall(subjects.setEnabled,subjects,false)
 storyItems:reset()
 bullyHead:reset()
 weapons:reset()
 bullyRules:reset()
 lift:reset('co-op desactivado')
 musicBox:reset()
  towerAxe:reset()
 television:reset()
 storyTV:reset()
 hoist:reset()
 ledgeRescue:reset()
 sixControl:restore()
 finalBridge:reset()
 finale:reset()
 state.enabled=false; setSplit(p1(),false); clearSeparation();gamepad:restore(); death:reset();spawn:disable(); driver:stop(); if live(driver.pawn) then dropHeld(driver.pawn,'P2') end; driver:remove(); status(reason or 'Desactivado')
end
local function retireDarkSix(pc,lastHit)
 local okSecret,secretError=pcall(secretEnding.darkSixRetired,secretEnding,state.playAsSix)
 if not okSecret then log('Final oculto: '..tostring(secretError)) end
 if lastHit then
  local visual=sixAppearance:darkVisual(driver.pawn)
  if pc and world(visual,pc.Pawn) then
   local ok,effect=pcall(finaleNative.dissolveAt,finaleNative,visual)
   if not ok then log('Dark Six: error al reproducir la desaparicion: '..tostring(effect))
   elseif live(effect) then log('Dark Six: efecto de desaparicion tras el ultimo golpe') end
  end
 end
 disable(sixFinaleStatus)
end
local function toggle()
 autoCoop=false -- una elección del jugador manda sobre el encendido automático
 local pc=p1()
 local playing=spawnNative:playingGame(pc)
 local soloFinale,lastHit=spawnNative:sixFinale(pc,playing)
 if soloFinale then
  if state.enabled then retireDarkSix(pc,lastHit) else status(sixFinaleStatus) end
  return
 end
 if state.enabled then disable();state.coopWanted=false;save() else
  state.enabled=true;state.coopWanted=true;save()
  local early=not playing or not(pc and live(pc.Pawn)and pc.Pawn:GetFullName():find('BP_PlayerPawn_C',1,true))
  spawn:enable(early);status('Esperando una partida')
  if state.tp.effects then pcall(function()tpNative:prepareEffects()end)end
 end
end
local function safe(fn)
 return function(...)
  local ok,err=pcall(fn,...)
  if not ok then
   state.menu=false;pcall(menuSession.close,menuSession)
   clearSeparation()
   pcall(function() gamepad:restore() end)
   pcall(function() setSplit(p1(),false) end)
   pcall(function() finale:reset() end)
   events:setEnabled(false)
   pcall(storyItems.reset,storyItems)
   pcall(bullyHead.reset,bullyHead)
   pcall(weapons.reset,weapons)
   pcall(bullyRules.reset,bullyRules)
   pcall(ledgeRescue.reset,ledgeRescue)
   pcall(musicBox.reset,musicBox)
   pcall(towerAxe.reset,towerAxe)
   pcall(television.reset,television)
   pcall(storyTV.reset,storyTV)
   pcall(hoist.reset,hoist)
   pcall(function() sixControl:restore() end)
   state.enabled=false; pcall(function() spawn:disable();driver:stop(); driver:remove() end)
   pcall(subjects.setEnabled,subjects,false)
   status('No se pudo activar el cooperativo'); log(tostring(err))
  end
 end
end
RegisterHook('/Script/Helios.SpawningSystemsLibrary:RespawnPlayer',safe(function(_,context)
 local pc=p1();local caller=context:get()
 if state.enabled and not finale.route and pc and (same(caller,pc)or world(caller,pc))then
  events:setEnabled(false)
  pcall(storyItems.reset,storyItems)
  pcall(bullyHead.reset,bullyHead)
  pcall(weapons.reset,weapons)
  pcall(bullyRules.reset,bullyRules)
  musicBox:reset()
  towerAxe:reset()
  television:reset()
  storyTV:reset()
  sixAppearance:resetWardrobe()
  clearSeparation();spawn:invalidate(pc.Pawn)
 end
end))
local keys,recent,held={},{},{}
local callUntil,callFirst,callSecond
-- Hasta cuándo se ve el aviso de Six tras volver de un abismo.
local sixFallUntil=0
-- Jugar como Six: Six vuelve junto a P1 si se queda fuera de la vista (el
-- gestor de límites del juego está apagado mientras P2 la mueve).
local sixCatchUp=Leash.new({offscreen=4,far=4000,farAfter=5})
-- Diagnóstico del combate con el Hombre Delgado: tras el secuestro de Six, P2
-- (Dark Six) podía adelantarse y pasar al último capítulo sin combate. Para
-- encontrar qué lo dispara, el registro anota el punto de control y dónde
-- está cada uno (cada segundo, si se movieron más de 1 m) hasta salir de la
-- Ciudad Pálida.
local takenTrace
local function sixTaken(pawn)
 if sixControl.taken then return true end
 local story=sixAppearance:storyPawn(pawn)
 return not live(story) or story.bHidden
end
local function checkpointName(first)
 for _,start in ipairs(FindAllOf('BP_HeliosPlayerStart_C') or {}) do
  if live(start) and world(start,first) and start:IsCurrentCheckpoint() then return start:GetFullName():match('[^%.]+$') end
 end
 return '?'
end
local function traceTaken(now,first,second)
 local trace=takenTrace
 if not trace then
  trace={at=0};takenTrace=trace
  log('Hombre Delgado: sin Six en la Ciudad Pálida; se anotan posiciones de P1 y P2')
 end
 if now-trace.at<1 then return end
 trace.at=now
 local okC,checkpoint=pcall(checkpointName,first)
 checkpoint=okC and checkpoint or '?'
 if checkpoint~=trace.checkpoint then
  trace.checkpoint=checkpoint
  log('Hombre Delgado: punto de control '..checkpoint)
 end
 local a,b=first:K2_GetActorLocation(),second:K2_GetActorLocation()
 local last=trace.last
 if last and math.abs(a.X-last[1])+math.abs(a.Y-last[2])+math.abs(a.Z-last[3])
  +math.abs(b.X-last[4])+math.abs(b.Y-last[5])+math.abs(b.Z-last[6])<100 then return end
 trace.last={a.X,a.Y,a.Z,b.X,b.Y,b.Z}
 log(string.format('Hombre Delgado: P1 (%.0f, %.0f, %.0f) P2 (%.0f, %.0f, %.0f) distancia %.0f',
  a.X,a.Y,a.Z,b.X,b.Y,b.Z,Leash.distance(a,b)))
end
-- Devuelve a P2 junto a P1 cuando la correa lo pide; registra el motivo.
local function pullBack(leash,now,out,first,partner,what)
 local at,from=live(first) and first:K2_GetActorLocation(),live(partner) and partner:K2_GetActorLocation()
 if not leash:update(now,out,Leash.distance(at,from)) then return false end
 local back=teleport:regroup(true)
 if back then log('Jugar como Six: '..what..' '..leash.why..'; vuelve junto a P1')
 else leash:retry(now) end
 return back
end
local function trigger(name,fn)
 if not native:foreground() or (state.native and state.native:moving()) then return end
 local pc=p1()
 local level=pc and pc:GetWorld()
 local address=live(level) and level:GetAddress() or nil
 local t=pc and UE.GetGameplayStatics():GetRealTimeSeconds(pc) or os.clock()
 local last=recent[name]
 if last and last.world==address and t>=last.time and t-last.time<.25 then return end
 recent[name]={world=address,time=t}
 fn()
end
local function bind(key,name,fn)
 keys[name]=fn
 RegisterKeyBindAsync(key,function() ExecuteInGameThread(safe(function() trigger(name,fn) end),EGameThreadMethod.ProcessEvent) end)
end
local function homeMenu()return state.menu and state.menuPage=='home'end
local function playMenu()return state.menu and state.menuPage=='play'end
local function cameraMenu()return state.menu and state.menuPage=='camera'end
local function extrasMenu()return state.menu and state.menuPage=='extras'end
local function compatMenu()return state.menu and state.menuPage=='compat'end
local function sixStyleMenu()return state.menu and state.menuPage=='sixStyle'end
local function sixStyle(field)sixAppearance:cycle(field);state.sixAppearanceFailed=false;save()end
local function separationMenu()return state.menu and state.menuPage=='separation'end
-- Filas de Distancia entre jugadores: 1 Al separarse, 2 Tolerancia, 3 Aviso, 4 Efecto de TV.
local function separationOption(index)
 if index==1 then separation:cycleMode()
 elseif index==2 and separation.enabled then separation:adjustTolerance(1,true)
 elseif index==3 and separation.enabled then separation.notice=not separation.notice
 elseif index==4 and separation.mode==Separation.REGROUP then separation.tv=not separation.tv
 else return end
 clearSeparation();save()
end
local function canSelectSix(pc)
 return spawnNative:gameState(pc)==4 -- EHeliosGameState::MainMenu
  and not (live(pc.Pawn) and pc.Pawn:GetFullName():find('BP_PlayerPawn_C',1,true))
end
local function applyCamera()
 camera:stop()
 camera.framing=state.cameraMode==2
 if state.cameraOriginal or (state.cameraMode~=3 and state.cameraMode~=4) then setSplit(p1(),false) end
 if modCamera() and state.enabled and native:ready() then camera:start() end
 clearSeparation()
 save()
end
local function selectCamera(mode)
 -- With Original framing on, the other camera options stay locked.
 if state.cameraOriginal or state.cameraMode==mode then return end
 state.cameraMode=mode
 applyCamera()
end
local function assignGamepad(owner)
 if state.menu and state.menuPage=='gamepad' then
  gamepad.owner=owner
  save()
 end
end
toggleMenu=function()
 state.menu=not state.menu;state.menuPage='home';controls.capture=nil;tpControls.capture=nil;padControls.capture=nil
 driver:stop(); log(state.menu and 'Menu abierto' or 'Menu cerrado')
end
if devF6 then bind(Key.F6,'F6',toggleMenu) end
bind(Key.F7,'F7',function()if not state.menu or homeMenu() or playMenu() or state.menuPage=='gamepad' then toggle()end end)
bind(Key.ONE,'One',function()
 if state.menu and state.menuPage=='firstPerson' then if camera.firstPerson:option(1) then save() end return end
 if separationMenu() then separationOption(1);return end
 if homeMenu() then state.menuPage='play';driver:stop()
 elseif playMenu() then toggle()
 elseif cameraMenu() then selectCamera(1)
 elseif extrasMenu() then state.showStatus=not state.showStatus;save()
 elseif compatMenu() then state.eventRedirect=not state.eventRedirect;save()
 elseif sixStyleMenu() then sixStyle('sixLook')
 else assignGamepad(1) end
end)
bind(Key.TWO,'Two',function()
 if state.menu and state.menuPage=='firstPerson' then if camera.firstPerson:option(2) then save() end return end
 if separationMenu() then separationOption(2);return end
 if homeMenu() then
  state.menuPage='camera'
  driver:stop()
 elseif playMenu() and state.online then
  state.menuPage='online'
  driver:stop()
 elseif cameraMenu() then
  selectCamera(2)
 elseif extrasMenu() then
  state.airRescue=not state.airRescue;save()
 elseif compatMenu() then
  state.nativeMenu=not state.nativeMenu
  if state.native then state.native.failed=nil end
  save()
 elseif sixStyleMenu() then
  sixStyle('sixOutfit')
 else
  assignGamepad(2)
 end
end)
bind(Key.THREE,'Three',function()
 if state.menu and state.menuPage=='firstPerson' then if camera.firstPerson:option(3) then save() end return end
 if separationMenu() then separationOption(3);return end
 local pc=p1()
 if homeMenu() and state.playAsSix then
  -- Jugando como Six, la opción 3 personaliza a Dark Six en vez de los sombreros de Mono.
  state.menuPage='sixStyle'
  driver:stop()
 elseif homeMenu() and pc then
  if hatsMenu:open(pc,hats:selected()) then
   state.menuPage='hatsGame'
  else
   state.menuPage='hats'
   hats:open(function(key) return menuDown(pc,key) end)
  end
  driver:stop()
 elseif cameraMenu() then selectCamera(3)
 elseif extrasMenu() then state.jumpAssist=not state.jumpAssist;save()
 elseif state.menu and state.menuPage=='teleport'and not tpControls.capture then state.tp.effects=not state.tp.effects;save()
 else assignGamepad(3) end
end)
bind(Key.SEVEN,'Seven',function()
 if cameraMenu() then
  state.menuPage='firstPerson';driver:stop()
  return
 end
 if extrasMenu() then state.quickSpawn=not state.quickSpawn;save();return end
 if homeMenu() then
  state.menuPage='gamepad'
  driver:stop()
 end
end)
bind(Key.EIGHT,'Eight',function()
 if homeMenu() then
  state.menuPage='separation'
  driver:stop()
 end
end)
bind(Key.NINE,'Nine',function()
 local pc=p1()
 if homeMenu() and pc and gameMenu and gameMenu:openFromMultiplayer(pc) then
  -- El menú Multijugador se cierra mientras está abierta la pantalla de logros
  -- y se vuelve a abrir al salir de ella.
  driver:stop()
 end
end)
bind(Key.FOUR,'Four',function()
 if separationMenu() then separationOption(4);return end
 if homeMenu() then state.menuPage='extras';driver:stop()
 elseif cameraMenu() then selectCamera(4)
 elseif extrasMenu() then state.menuPage='compat';driver:stop()
 end
end)
bind(Key.FIVE,'Five',function()
 if cameraMenu() then
  if not state.cameraOriginal then state.fillScreen=not state.fillScreen;save() end
  return
 end
 local pc=p1()
 if extrasMenu() then
  if canSelectSix(pc) then
   state.playAsSix=not state.playAsSix
   state.appearance.six=state.playAsSix and '1' or '0'
   state.sixAppearanceFailed=false
   save()
  end
  return
 end
 if homeMenu() and pc then
  -- «Controles del jugador 2»: botones del mando si P2 tiene uno asignado; si no, teclas.
  state.menuPage='controls';state.controlsPad=nil
  driver:stop()
 end
end)
bind(Key.SIX,'Six',function()
 if cameraMenu() then
  state.cameraOriginal=not state.cameraOriginal
  applyCamera()
  return
 end
 if extrasMenu() then
  state.language=state.language=='en' and 'es' or 'en'
  save()
  return
 end
 local pc=p1()
 if homeMenu()and pc then
  tpNative.primary=nil
  if tpControls:reconcile()then save()end
  state.menuPage='teleport';tpControls:open(function(name)return menuDown(pc,name)end)
  driver:stop()
 end
end)
local navHeld,lastMenuPage,homeCursor={},nil,1
local uiSound,soundState=UISound.new(live,log),{}
-- El mando también recorre las listas (sombreros, teclas, teletransporte).
local padAlias={Up={'Gamepad_DPad_Up','Gamepad_LeftStick_Up'},Down={'Gamepad_DPad_Down','Gamepad_LeftStick_Down'},
 Enter={'Gamepad_FaceButton_Bottom'}}
local function menuKey(pc,name,capturing)
 if menuDown(pc,name) then return true end
 if capturing then return false end
 for _,alias in ipairs(padAlias[name] or {})do if menuDown(pc,alias) then return true end end
 return false
end
local function menuClick(action,config,pc)
 if action=='confirm' then
  -- Botón «Confirmar» de las indicaciones: la fila elegida de la página.
  if Menu.cursorPages[state.menuPage] then
   local row=Menu.rows(state)[state.menuCursor or 1]
   if row and not row.disabled then action=row.action else return end
  elseif config and not config.capture then
   if config:beginCapture(config.selected)=='saved' then save() end
   return
  elseif state.menuPage=='hats' then
   if hats:choose(driver.pc,driver.pawn,pc) then save() end
   return
  else return end
 end
 if action=='close' or (action=='back' and state.menuPage=='home') then toggleMenu()
 elseif action=='back'then
  controls.capture,tpControls.capture,padControls.capture=nil,nil,nil
  state.menuPage=Menu.parentPage(state.menuPage)
 elseif type(action)=='number'then
  if config and not config.capture then
   if config:beginCapture(action)=='saved' then save() end
  elseif state.menuPage=='hats' then
   hats.cursor=action
   if hats:choose(driver.pc,driver.pawn,pc) then save() end
  end
 elseif action=='hatUp' or action=='hatDown'then
  local direction=action=='hatUp' and -1 or 1
  hats.cursor=(hats.cursor-1+direction)%#hats.options+1
  hats.revision=hats.revision+1
 elseif keys[action] then keys[action]() end
end
-- Lo que comparten el menú dibujado y el nativo. Sin local nuevo: main.lua está en el límite.
-- Teclas o botones que se asignan en la página abierta.
state.bindingPage=function()
 if state.menuPage=='controls' then return state.controlsPad and padControls or controls end
 return state.menuPage=='teleport' and tpControls or nil
end
-- «Controles del jugador 2»: botones si P2 tiene mando y teclas si no. Se revisa al entrar y
-- si el mando se conecta o desconecta con la página abierta.
state.syncControls=function(pc)
 local slot=state.menu and state.menuPage=='controls' and gamepad:p2Slot() or nil
 state.controlsSlot=slot
 if not (state.menu and state.menuPage=='controls') or state.controlsPad==(slot~=nil) then return end
 state.controlsPad=slot~=nil
 controls.capture,padControls.capture=nil,nil
 local function key(name)return menuKey(pc,name)end
 if state.controlsPad then padControls:open(key,gamepad:raw(slot)) else controls:open(key) end
end
-- Izquierda / derecha en una fila que se ajusta poco a poco, sin dar la vuelta.
state.adjustRow=function(turn)
 if state.menuPage=='separation' then separation:adjustTolerance(turn,false);clearSeparation();save()
 elseif state.menuPage=='firstPerson' then camera.firstPerson:adjustFov(turn,false);save() end
end
-- El menú Multijugador con los botones del propio juego (native_page): las mismas filas y
-- acciones que el dibujado.
if gameMenu then
 state.native=require('native_page').new({kit=gameMenu,state=state,live=live,log=log,version=Menu.version,
  rows=Menu.rows,title=Menu.title,extra=Menu.extra,help=Menu.help,parent=Menu.parentPage,
  down=function(pc,name)return menuDown(pc,name) or gamepad:menuDown(name)end,
  pad=function(name)return state.menuPage=='controls' and state.controlsPad==true and gamepad:p2MenuDown(name)end,
  choose=function(action,pc)menuClick(action,state.bindingPage(),pc);state.syncControls(pc)end,adjust=state.adjustRow,
  capturing=function()return (controls.capture or tpControls.capture or padControls.capture)~=nil end,
  focused=function()return native:foreground()end})
end
local trial={peakZ=-math.huge,peakP1Z=-math.huge,frames=0,jumpFrames=0,grabFrames=0}
local function inputState()
 local c=p1(); if not c then log('P1 controller absent'); return end
 local function name(o) return live(o) and o:GetFullName() or 'none' end
 log('P1 controller='..name(c)..' tick='..tostring(c:IsActorTickEnabled())..' ignored='..tostring(c:IsMoveInputIgnored()))
 log('P1 engine='..name(c.Pawn)..' native='..name(c.mPlayerPawn))
 local playable=live(c.Pawn) and c.Pawn:GetFullName():find('BP_PlayerPawn_C',1,true)
 if playable then log('P1 pawn owner='..name(c.Pawn.Controller)..' alive='..tostring(c.Pawn:IsAlive())) end
 local animator=c.mBodyAnimator
 log('P1 animator='..name(animator))
 if live(animator) then log('P1 animator pawn='..name(animator.mPawnSelf)) end
 log('P1 input component='..name(c.InputComponent)..' player input='..name(c.PlayerInput))
 if playable then
  log('P1 pawn input='..name(c.Pawn.InputComponent)..' isPlayer='..tostring(c.Pawn:IsPlayer()))
 end
end
local function inspect()
 cinematicTrace:mark()
 hunterTrace:mark()
 events:mark()
 subjects:mark()
 storyItems:mark()
 bullyHead:mark()
 weapons:mark()
 inputState()
 local pc=p1(); log(Menu.version..' | '..state.status..' | spawn='..spawn.phase)
 -- Para los informes de "no me puedo mover": estado del control de cada jugador.
 local okControl,errControl=pcall(function()
  if live(pc) then
   log(string.format('Control P1: tick=%s entrada ignorada=%s ayuda de la mano=%s impulso=%s',
    tostring(pc:IsActorTickEnabled()),tostring(pc:IsMoveInputIgnored()),
    tostring(ledgeRescue.control.active~=nil),tostring(hoist.active~=nil)))
  end
  if state.playAsSix then
   log('Control de Six: P2 '..(sixControl.ai and 'la controla' or ('sin control ('..tostring(sixControl.reason or 'sin Six en escena')..')')))
   local ai=sixControl.ai
   if ai then
    sixControl.lookTraced=nil
    sixControl:traceLook({Six=ai.actor,controlador=ai.actor.Controller,animador=ai.animator,cerebro=ai.brain})
    local components=function(actor)
     local list={}
     if not live(actor) then return list end
     local ok,found=pcall(function()return actor:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.ActorComponent'))end)
     if not ok or not found then return list end
     if type(found)=='table' then
      for _,part in ipairs(found)do
       if type(part)~='nil' and type(part.get)=='function' then part=part:get() end
       if live(part)then list[#list+1]=part end
      end
     else
      found:ForEach(function(_,element)local part=element:get();if live(part)then list[#list+1]=part end end)
     end
     return list
    end
    pcall(sixControl.traceSneak,sixControl,{{label='Six',list=components(ai.actor)},
     {label='su controlador',list=components(ai.actor.Controller)}})
    log('Jugar como Six: P2 pulsa agacharse='..tostring((p2Input(p1()) or {}).sneak==true))
   end
  else
   log('Control P2: adaptador nativo '..(native:ready() and 'listo' or 'sin enlazar'))
  end
  -- Escondite en el barro del Bosque: variables del volumen de barro profundo
  -- y del script del pantano, para saber qué decide si el Cazador te ve.
  for _,class in ipairs({'BP_DeepMudVolume_C','LVL_1_550_Swamp_C'}) do
   pcall(function()
    for _,object in ipairs(FindAllOf(class) or {}) do
     if live(object) and object:GetFullName():find('/Wilderness/',1,true) and not object:GetFullName():find('Default__',1,true) then sixControl:traceObject('Escondite '..class,object) end
    end
   end)
  end
  -- Escondite en el agua del Bosque: el estado de visibilidad de cada jugador.
  local visibilityClass=StaticFindObject('/Script/Helios.VisibilityComponent')
  for _,entry in ipairs({{'P1',pc.Pawn},{'P2',sixControl.ai and sixControl.ai.actor or driver.pawn}}) do
   pcall(function()
    local found=entry[2]:K2_GetComponentsByClass(visibilityClass)
    local list={}
    if type(found)=='table' then
     for _,part in ipairs(found)do if type(part.get)=='function' then part=part:get() end;list[#list+1]=part end
    else found:ForEach(function(_,element)list[#list+1]=element:get()end) end
    for _,part in ipairs(list)do sixControl:traceObject(entry[1]..' visibilidad',part) end
    if #list==0 then log('Escondite: '..entry[1]..' no tiene VisibilityComponent') end
   end)
  end
 end)
 if not okControl then log('Diagnostico de control: '..tostring(errControl)) end
 if camera.active then
  local name=live(camera.actor) and camera.actor:GetFullName() or 'sin seguimiento compartido'
  log(string.format('Camara cooperativa: %.1f%% | %s',camera.amount*100,name))
 end
 log('Mandos: modo='..gamepad.owner..' | canal P1='..tostring(gamepad.primarySlot)
  ..' | canal P2='..tostring(gamepad.secondSlot)..' | desvio de Unreal='..tostring(gamepad.routed))
 log('Sombrero P2: preferencia '..hats:selected()..' | aplicado '..tostring(hats.applied))
 if state.playAsSix and live(driver.pawn) then
  local ok,err=pcall(function()
   local pawn=driver.pawn
   local mesh=pawn.Mesh
   local anim=mesh:GetAnimInstance()
   local climb=anim.mCurrentClimbData
   local grab=anim.mCurrentlyActiveGrabInterface
   local input=p2Input(pc)
   log(string.format('Six P2 escalada: agarre=%s trepando=%s ritmo=%.3f eje=%.2f altura=%.2f interfaz=%s',
    tostring(input.grab),tostring(climb.mIsTraversingClimbable),climb.mAnimPlayRate,input.y,pawn:K2_GetActorLocation().Z,
    live(grab) and grab:GetClass():GetFullName() or 'ninguna'))
  end)
  if not ok then log('Diagnostico de escalada de Six: '..tostring(err)) end
 end
 local ok,err=pcall(function()
  for index,pawn in pairs({[1]=pc and pc.Pawn,[2]=driver.pawn}) do
   if live(pawn) and live(pawn.MaskComponent) then
    local component=pawn.MaskComponent.CurrentMask:Get()
    local actor=live(component) and component.ChildActor or nil
    if index==2 and live(hats.actor) then actor=hats.actor end
    log('Sombrero P'..index..' visible: '..(live(actor) and actor:GetClass():GetFullName() or 'ninguno'))
   end
  end
 end)
 if not ok then log('Diagnostico de sombreros: '..tostring(err)) end
 for index,pawn in pairs({[1]=pc and pc.Pawn,[2]=driver.pawn})do
  if live(pawn) and pawn:GetFullName():find('BP_PlayerPawn_C',1,true)then
   local inventory=pawn:GetInventoryComponent()
   if live(inventory) then
    log('Equipo P'..index..': linterna='..tostring(inventory:HasInventoryItem(1))
     ..' linterna de transmision='..tostring(inventory:HasInventoryItem(2))..' control='..tostring(inventory:HasInventoryItem(3)))
   end
  end
 end
 log('TP '..tpControls.bindings.toP1..' P2->P1 | '..tpControls.bindings.toP2..' P1->P2 | '..teleport.notice)
 if pc and live(pc.Pawn) then
  local at=pc.Pawn:K2_GetActorLocation(); log(string.format('P1 %s XYZ %.2f %.2f %.2f',pc.Pawn:GetFullName(),at.X,at.Y,at.Z))
 end
 if live(driver.pawn) then
  local at=driver.pawn:K2_GetActorLocation(); log(string.format('P2 %s XYZ %.2f %.2f %.2f',driver.pawn:GetFullName(),at.X,at.Y,at.Z))
  local a=driver.pawn.Controller.mBodyAnimator
  if live(a) then local v=a:GetMoveInput(); log(string.format('P2 native input %.3f %.3f %.3f',v.X,v.Y,v.Z)) end
  log(string.format('P2 trial peakZ=%.2f peakP1Z=%.2f frames=%d jumpFrames=%d grabFrames=%d',trial.peakZ,trial.peakP1Z,trial.frames,trial.jumpFrames,trial.grabFrames))
 end
end
bind(Key.F8,'F8',inspect)
-- Prueba de rendimiento: con diag.events=1, F11 apaga o enciende la regla de
-- fotogramas de Eventos de P2.
if state.eventsDiag then
 -- La prueba empieza con la regla apagada, por si F11 no llega al juego.
 events.framesOff=true
 bind(Key.F11,'F11',function()events:toggleFrames()end)
 log('Prueba de rendimiento: la regla de fotogramas de Eventos de P2 empieza APAGADA; F11 la enciende o apaga')
end
local movementKeys={'W','A','S','D'}
pcall(function()
 local settings=StaticFindObject('/Script/Engine.Default__InputSettings')
 local mappings=settings.ActionMappings
 for i=1,#mappings do
  local mapping=mappings[i]
  if mapping.ActionName:ToString():match('^ActionLocomotion') then
   movementKeys[#movementKeys+1]=mapping.Key.KeyName:ToString()
  end
 end
end)
primaryRecovery=PrimaryRecovery.new({live=live,same=same,
 world=function(pc)
  local level=pc:GetWorld()
  return live(level) and level:GetAddress() or nil
 end,
 clock=function(pc)return UE.GetGameplayStatics():GetRealTimeSeconds(pc)end,
 intent=function(pc)
  local pad=gamepad.foreground and gamepad:forRole(1)
  if pad and (pad.x~=0 or pad.y~=0) then return true end
  for _,key in ipairs(movementKeys) do if menuDown(pc,key) then return true end end
 end,
 restore=function(pc,refocus)
  if refocus then
   local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
   lib:SetInputMode_GameOnly(pc);lib:SetFocusToGameViewport()
   log('Foco de P1 restaurado tras cargar la partida')
  end
  if not (native.api and native.api.primary_input) then return true end
  local second=world(pc,driver.pc) and same(driver.pc.Player,driver.player) and driver.pc:GetAddress() or 0
  local result=native.api.primary_input(pc:GetAddress(),second)
  if result==1 then log('Contexto nativo del teclado de P1 reconstruido') end
  if result==nil and refocus then log('Contexto nativo de P1 pendiente; se reintentará con movimiento') end
  return result~=nil
 end,
 -- P1 intenta moverse fuera de menús y escenas. Si una ayuda del mod dejó su
 -- controlador congelado sin estar activa, o su entrada nativa quedó vacía,
 -- se recupera aquí en lugar de obligar a reiniciar el juego.
 check=function(pc)
  if not pc:IsActorTickEnabled() and not (ledgeRescue and ledgeRescue.control.active) then
   pc:SetActorTickEnabled(true)
   log('P1 seguía congelado sin ninguna ayuda activa; se le devuelve el control')
  end
  if not (native.api and native.api.primary_input) then return end
  local second=world(pc,driver.pc) and same(driver.pc.Player,driver.player) and driver.pc:GetAddress() or 0
  if native.api.primary_input(pc:GetAddress(),second)==1 then
   log('P1 había perdido su entrada durante la partida; contexto reconstruido')
  end
 end})
local function confirmCheckpoint(first)
 local spawning=spawn:confirmReload(first)
 local restarting=death:confirmReload(first)
 if spawning or restarting then log('Punto de control: el juego confirmo la reaparicion de P1') end
end
-- Herramienta de pruebas para saltar entre zonas (F5). Solo existe en copias de
-- desarrollo: zonas_debug.lua no está en el repositorio ni en el ZIP público.
local devZones
do
 local f=root and io and io.open(root..'zonas_debug.lua','r')
 if f then
  f:close()
  local ok,err=pcall(function()
   devZones=require('zonas_debug').install({log=log,live=live,p1=p1,root=root,bind=bind,
    down=function(key)local pc=p1();return pc and down(pc,key)end,
    gameplay=function()local pc=p1();return pc and spawnNative:playingGame(pc) and not UE.GetGameplayStatics():IsGamePaused(pc)end})
  end)
  if not ok then log('Zonas de prueba no disponibles: '..tostring(err)) end
 end
end
local hideWatchAt,hideWatchLine
local requestCountdown=0
LoopInGameThreadWithDelay(16,safe(function()
 -- El aviso de Six se borra aunque este tick no llegue a la cuenta atrás
 -- (pausa, escena, recarga): antes podía quedarse en pantalla.
 if state.separationCountdown=='sixfall:0' and os.clock()>=sixFallUntil then state.separationCountdown=nil end
 if devZones then
  local ok,err=pcall(devZones.tick,devZones)
  if not ok and devZones.tickError~=err then log('Zonas de prueba: '..tostring(err)) end
  devZones.tickError=not ok and err or nil
 end
 local pc=p1()
 if autoCoop and pc then
  autoCoop=false
  if not state.enabled then toggle();log('Cooperativo encendido al iniciar (preferencia guardada)') end
 end
 local now=pc and UE.GetGameplayStatics():GetRealTimeSeconds(pc)or os.clock()
 local fg=native:foreground()
 online:update()
 if state.enabled then spawnNative:installCheckpointWatch(now,confirmCheckpoint) end
 if PrimaryLink.ensure(pc,{live=live,same=same,isMono=function(pawn)
  return pawn:GetFullName():find('BP_PlayerPawn_C',1,true)~=nil
 end,stale=function(old,current)return not world(old,current)end}) then log('Referencia nativa del primer Mono recuperada') end
 local firstPath=pc and live(pc.Pawn) and pc.Pawn:GetFullName()
 local playable=firstPath and firstPath:find('BP_PlayerPawn_C',1,true)
 local playing=spawnNative:playingGame(pc)
 if state.enabled and playable then
  local okSecret,secretError=pcall(secretEnding.observe,secretEnding,pc.Pawn,driver.pawn,true,state.playAsSix)
  if not okSecret then log('Final oculto: '..tostring(secretError)) end
 end
 local soloFinale,lastHit=spawnNative:sixFinale(pc,playing)
 if soloFinale and state.enabled then retireDarkSix(pc,lastHit) end
 if secretEnding.armed then
  local okSecret,secretError=pcall(function()
   local statics=UE.GetGameplayStatics()
   return secretEnding:update(playable and pc.Pawn or nil,playing and statics:GetTimeSeconds(pc) or 0,
    playing,playing and statics:IsGamePaused(pc))
  end)
  if not okSecret then
   log('Final oculto: error, se cancela: '..tostring(secretError))
   pcall(secretEnding.reset,secretEnding,true)
  end
 end
 if finale.route and not playing and spawnNative:gameState(pc)==4 then finale:reset()end
 local trackFinale=state.enabled and not state.playAsSix and (finale.route or (playable and live(driver.pawn)))
 local ending=finale:update(playable and pc.Pawn or nil,driver.pawn,
  trackFinale and playing and UE.GetGameplayStatics():GetTimeSeconds(pc)or 0,
  trackFinale,playing,state.menu or (trackFinale and playing and UE.GetGameplayStatics():IsGamePaused(pc)))
 if ending=='restart' then
  local first=pc.Pawn
  log('Puente final: termino el rescate de P2; reinicio de ambos')
  death:begin(pc,first,first:IsAlive()and 'P2'or 'P1',true)
  status('Volviendo al punto de control')
  return
 end
 if gamepad.read then
  local inCoop=state.enabled and ending~='hold' and pc and (playable or spawn.pending or death.pending) and playing
  local second=live(driver.player) and driver.player.ControllerId==1
  if gamepad.owner==3 then
   -- The native controller still receives viewport events. Use only the
   -- mod's polling for P2 once its normal input tick has been disabled.
   second=second and live(driver.pc) and same(driver.pc,native.pc)
    and native:ready() and not driver.pc:IsActorTickEnabled()
  end
  gamepad:update(now,inCoop,second,fg)
 end
 if pc then
  for name,fn in pairs(keys) do
   -- Con la pantalla de sombreros o de logros abierta, las teclas son del juego.
   local away=state.menu and (state.menuPage=='hatsGame' or state.menuPage=='achievements')
   local pressed=not away and ((state.menu or name=='F6') and menuDown or down)(pc,name)
   if pressed and not held[name] then trigger(name,fn) end; held[name]=pressed
  end
  local page=state.menuPage
  -- La página nativa se ocupa de las flechas, Enter, el ratón y los sonidos.
  local nativePage=state.native and state.native:covers()
  local choice=ui:menuPointer(pc,state,state.menu and menuDown(pc,'LeftMouseButton'),fg,native.api and native.api.menu_pointer)
  if state.menu and page~=lastMenuPage then
   -- Al volver a la primera página se recupera la opción de la que se salió.
   if lastMenuPage=='home' then homeCursor=state.menuCursor end
   state.menuCursor=page=='home' and homeCursor or 1
   lastMenuPage=page
  elseif not state.menu then lastMenuPage,homeCursor=nil,1 end
  if state.menu and fg and Menu.cursorPages[page] and not nativePage then
   -- Arriba / abajo y Enter (o cruceta / palanca y A), como en el menú del juego.
   local rows=Menu.rows(state)
   if state.menuHover then
    for i,row in ipairs(rows)do if row.action==state.menuHover then state.menuCursor=i end end
   end
   local function edge(name,pressed)
    local was=navHeld[name];navHeld[name]=pressed
    return pressed and not was
   end
   local function any(...)for _,key in ipairs({...})do if menuDown(pc,key) then return true end end return false end
   local cursor=math.max(1,math.min(state.menuCursor or 1,#rows))
   local step=(edge('down',any('Down','Gamepad_DPad_Down','Gamepad_LeftStick_Down')) and 1 or 0)
    -(edge('up',any('Up','Gamepad_DPad_Up','Gamepad_LeftStick_Up')) and 1 or 0)
   if step~=0 then
    for _=1,#rows do
     cursor=(cursor-1+step)%#rows+1
     if not rows[cursor].disabled then break end
    end
   end
   state.menuCursor=cursor
   -- Izquierda / derecha cambian la tolerancia sin dar la vuelta.
   local turn=(edge('right',any('Right','Gamepad_DPad_Right','Gamepad_LeftStick_Right')) and 1 or 0)
    -(edge('left',any('Left','Gamepad_DPad_Left','Gamepad_LeftStick_Left')) and 1 or 0)
   if turn~=0 and rows[cursor] and rows[cursor].adjust and not rows[cursor].disabled then state.adjustRow(turn) end
   if edge('confirm',any('Enter','Gamepad_FaceButton_Bottom')) and not choice then
    local row=rows[cursor]
    if row and not row.disabled then choice=row.action end
   end
  end
  state.syncControls(pc)
  local config=state.bindingPage()
  -- Con la página nativa solo queda aquí la espera de la tecla o el botón nuevo.
  if state.menu and config and fg and (config.capture or not nativePage) then
   -- La fila bajo el mouse queda elegida al momento, como en las demás páginas.
   local hover=state.menuHover
   if type(hover)=='number' and not config.capture and hover<=(config.rowCount and config:rowCount() or #config.actions)
    and config.selected~=hover then
    config.selected=hover;config.revision=config.revision+1
   end
   local function keyDown(name)
    if name=='LeftMouseButton' and (state.menuHover=='back' or state.menuHover=='close'
     or (nativePage and state.native:overBack())) then return false end
    return menuKey(pc,name,config.capture~=nil)
   end
   local result
   if config==padControls then result=config:tick(keyDown,gamepad:raw(state.controlsSlot))
   else result=config:tick(keyDown) end
   if result=='saved' then save()
   elseif result=='back' then state.menuPage='home' end
  end
  if state.menu and (state.menuPage=='gamepad' or playMenu() or cameraMenu() or extrasMenu() or compatMenu() or sixStyleMenu() or separationMenu() or state.menuPage=='firstPerson') and fg and not nativePage and menuDown(pc,'BackSpace') then
   state.menuPage=Menu.parentPage(state.menuPage)
  end
  if state.menu and state.menuPage=='online' and fg
   and online:menuTick(function(key)return menuDown(pc,key)end)=='back' then state.menuPage='play' end
  if state.menu and state.menuPage=='hatsGame' then
   -- Columna «Personaje» a la derecha de los sombreros.
   if charPanel:show(pc) then
    local character=charPanel:tick(function(key)return menuDown(pc,key)end)
    if character then
     log('Personaje P2 guardado: '..character)
     if live(driver.pawn) then syncAppearance(driver.pc,driver.pawn,pc) end
     save()
    end
   end
   local result=hatsMenu:tick()
   if result~=nil then
    if result then
     hats.preferences.hat=result
     log('Sombrero P2 guardado: '..result)
     if live(driver.pawn) then syncAppearance(driver.pc,driver.pawn,pc) end
     save()
    end
    state.menuPage='home'
   end
  end
  if not (state.menu and state.menuPage=='hatsGame') then charPanel:hide() end
  if state.menu and state.menuPage=='hatsGame' then
  elseif not state.menu and hatsMenu:active() then
   -- Menú cerrado con la pantalla abierta: se devuelve a P1 su sombrero.
   hatsMenu:restore();hatsMenu.session=nil
  end
  if state.menu and state.menuPage=='hats' and fg and not nativePage then
   local result=hats:tick(function(key) return menuKey(pc,key) end)
   if result=='back' then state.menuPage='home'
   elseif result=='apply' and hats:choose(driver.pc,driver.pawn,pc) then save() end
  end
  -- Sonidos del menú del juego: al pasar el mouse por otra opción o moverse con
  -- flechas / cruceta, y al confirmar.
  local sPage=state.menu and state.menuPage or nil
  local sSel=sPage and table.concat({tostring(state.menuCursor),tostring(hats.cursor),tostring(controls.selected),
   tostring(tpControls and tpControls.selected),tostring(padControls.selected)},'|')
  if sPage and sPage==soundState.page and fg and not nativePage then
   local hover=state.menuHover
   if (hover and hover~=soundState.hover) or (not hover and not soundState.hover and sSel~=soundState.sel) then
    uiSound:play('focus',pc)
   end
  end
  soundState={page=sPage,hover=state.menuHover,sel=sSel}
  if state.menu and state.menuPage==page and choice then
   if choice~='close' then uiSound:play('click',pc) end
   menuClick(choice,config,pc)
  end
  if state.native then state.native:sync(pc) end
 end
 teleport:poll(function(key)return pc and down(pc,key)end,tpControls.bindings,state.enabled and not state.menu and fg)
 requestCountdown=requestCountdown-1
 if requestCountdown<=0 then
  requestCountdown=30
  restorePrimaryListener(pc,driver.pc)
  syncAppearance(driver.pc,driver.pawn,pc)
  -- Playing as Six, dress P2 while it waits for clear ground too. The sync
  -- above skips that body until P2's controller possesses it.
  if state.playAsSix and spawn.phase=='waiting' and pc and live(driver.pawn) and live(pc.Pawn)
   and not same(driver.pawn,pc.Pawn) and driver.pawn:GetFullName():find('BP_PlayerPawn_C',1,true) then
   local ok,applied=pcall(sixAppearance.apply,sixAppearance,driver.pawn,true)
   pcall(hats.hideForSix,hats,driver.pc,driver.pawn,pc)
   if ok and applied and not state.waitingSixLogged then log('Apariencia P2: Six mientras espera suelo libre') end
   state.waitingSixLogged=ok and applied or nil
  end
  local path=root and (root..'../native-request.txt'); local f=path and io.open(path,'r')
  if f then
   local command=f:read('*l'); f:close(); os.remove(path)
   if command=='menu' then state.menu=not state.menu end
   if command=='toggle' then toggle() end
   if command=='disable' then disable() end
   if command=='inspect' then inspect() end
   if command=='inputstate' then inputState() end
   if command=='tp21'then teleport:request('toP1')end
   if command=='tp12'then teleport:request('toP2')end
   if command=='checkpoint' and pc and state.enabled then
    StaticFindObject('/Script/Helios.Default__SpawningSystemsLibrary'):RespawnPlayer(pc)
   end
   if command=='dump' then DumpAllObjects(); log('Object metadata dumped') end
   if command=='capture' and pc then
    StaticFindObject('/Script/Engine.Default__KismetSystemLibrary'):ExecuteConsoleCommand(pc,'Shot ShowUI',pc)
   end
   if command=='enablepawn' then local c=p1(); if c and live(c.Pawn) then c.Pawn:EnableInput(c); log('Pawn input enabled') end end
   if command=='retryinput' then local c=p1(); if c and live(c.Pawn) then c:ClientRetryClientRestart(c.Pawn); log('Client input retry requested') end end
   if command=='enablelocomotion' then local c=p1(); if c and live(c.Pawn) then c.Pawn:GetLocomotionComponent():EnableInput(); log('Locomotion input enabled') end end
   if command=='modes' and live(driver.pawn) then
    local a=driver.pawn.Controller.mBodyAnimator
    local setup=a.mAnimSetupComponent
    local pawn=driver.pawn
    for _,pair in ipairs({{'mPawnSelf',nil},{'mAnimSetupComponent','mAnimationSetupComponent'},{'mAnimControlComponent','mAnimationControlComponent'},{'mAnimOverrideComponent','mAnimationOverrideComponent'},{'mFlowControl','mFlowControlComponent'}}) do
     local v=a[pair[1]]
     log('Animator '..pair[1]..'='..(live(v) and v:GetFullName() or 'none'))
     if pair[2] then local own=pawn[pair[2]]; log('Own '..pair[2]..'='..(live(own) and own:GetFullName() or 'none')) end
    end
    log('Locomotion default='..setup.DefaultLocomotionMode:ToString())
    for i=1,#setup.LocomotionModes do
     local mode=setup.LocomotionModes[i]
     log('Locomotion mode '..mode.LocomotionName:ToString())
    end
   end
   if command=='bindings' then
    local settings=StaticFindObject('/Script/Engine.Default__InputSettings')
    for i=1,#settings.ActionMappings do
     local m=settings.ActionMappings[i]
     log('BIND '..m.ActionName:ToString()..' '..m.Key.KeyName:ToString())
    end
    for i=1,#settings.AxisMappings do
     local m=settings.AxisMappings[i]
     log('AXIS '..m.AxisName:ToString()..' '..m.Key.KeyName:ToString()..' '..tostring(m.Scale))
    end
    local c=p1()
    if c then
     log('P1 tick='..tostring(c:IsActorTickEnabled())..' ignored='..tostring(c:IsMoveInputIgnored()))
     for _,key in ipairs({'LeftControl','RightControl','LeftShift','RightShift','LeftAlt','RightAlt','LeftWindows','RightWindows'}) do
      log('Modifier '..key..'='..tostring(c:IsInputKeyDown({KeyName=FName(key)})))
     end
     log('P1 input='..(live(c.InputComponent) and c.InputComponent:GetFullName() or 'none'))
     log('P1 native pawn='..(live(c.mPlayerPawn) and c.mPlayerPawn:GetFullName() or 'none'))
     if live(c.Pawn) then log('P1 pawn tick='..tostring(c.Pawn:IsActorTickEnabled())) end
    end
   end
   if command=='focus' then
    local c=p1(); local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
    if c then lib:SetInputMode_GameOnly(c); lib:SetFocusToGameViewport() end
   end
   if command=='hideui' then state.menu=false; state.showStatus=false; ui:clear() end
   if command=='restartinput' then
    local c=p1()
    if c and live(c.Pawn) then c:ClientRestart(c.Pawn) end
   end
   if command=='repairpawn' then
    local c=p1()
    if c and live(c.Pawn) then c.mPlayerPawn=c.Pawn; log('P1 native pawn linked to engine pawn') end
   end
   if command=='keytest' then
    local lib=StaticFindObject('/Script/Helios.Default__ChalkboardBlueprintsLibrary')
    for _,name in ipairs({'Jump','Grab','Sneak','Sprint'}) do
     local key=lib:MakeChalkboardSectionKeyFromName(FName('/Input/'..name),{mType={PinCategory=FName('bool')}})
     log('Resolved '..name..' | '..tostring(key.mSectionKeyPath)..' | '..tostring(key.mKeyData.mSectionPath)..' | '..key.mKeyData.mKey:ToString())
    end
   end
   if command=='actions' then
    local count=0
    for _,action in pairs(FindAllOf('FlowControlAction') or {}) do
     if live(action) then
      local ok,result=pcall(function() return tostring(action.mCommand.mSectionKeyPath) end)
      if ok then log('Native action '..action:GetFullName()..' | '..result) end
      count=count+1; if count>=40 then break end
     end
    end
   end
   if command=='reload' then log('Reinicia el juego para cargar cambios; recarga en caliente deshabilitada') end
  end
 end
 local nativeSix=sixControl:actor()
 local storyPair=not ending and state.enabled and spawn.phase=='active'
  and not spawn.pending and not death.pending and playable and native:ready()
  and same(pc.Pawn.Controller,pc) and world(pc.Pawn,driver.pawn)
  and (not nativeSix or (sixControl.ai and world(pc.Pawn,nativeSix))) and pc.Pawn:IsAlive()
  and (nativeSix or driver.pawn):IsAlive()
 local eventPair=storyPair and not nativeSix
 local eventsPaused=state.menu or (storyPair and UE.GetGameplayStatics():IsGamePaused(pc))
 local tvBlocked=false
 if eventPair and playing and firstPath:find('/Game/Levels/PaleCity/PLVL_PaleCIty.',1,true) then
  television:install(now)
  local locked,follower=television:update(pc.Pawn,driver.pawn,UE.GetGameplayStatics():GetTimeSeconds(pc),eventsPaused)
  tvBlocked=locked and same(follower,driver.pawn)
 else television:reset() end
 -- Teles de la historia (la del final de la Ciudad Pálida): el compañero sale junto a quien cruzó.
 if eventPair and playing and not eventsPaused then
  storyTV:update(pc.Pawn,driver.pawn,now)
 elseif not eventPair then storyTV:reset() end
 -- También durante las órdenes y escenas de la historia, cuando P2 no lleva a Six.
 pcall(sixCutaway.update,sixCutaway,pc.Pawn,now,state.playAsSix and state.enabled and playing and playable
  and spawn.phase=='active' and not spawn.pending and not death.pending and native:ready()
  and live(driver.pawn) and world(pc.Pawn,driver.pawn) and not UE.GetGameplayStatics():IsGamePaused(pc))
 if storyPair and playing then
  storyItems:update(pc.Pawn,nativeSix or driver.pawn,firstPath,now,eventsPaused,eventPair)
  weapons:update(pc.Pawn,nativeSix or driver.pawn,now,eventsPaused)
 else storyItems:reset() end
 local watchBox=eventPair and playing
  and firstPath:find('/Game/Levels/Transmission/PLVL_Transmission.',1,true)
 local boxTime=watchBox and UE.GetGameplayStatics():GetTimeSeconds(pc)
 local musicBoxRecovering=musicBox:update(pc and pc.Pawn,driver.pawn,boxTime or 0,
  watchBox,watchBox,eventsPaused,state.eventRedirect)
  towerAxe:update(pc and pc.Pawn,driver.pawn,boxTime or 0,watchBox,eventsPaused)
 -- Registro: cómo queda P2 unos segundos después de despertar tras la caja.
 if MusicBox.p2Wake.pawn then
  MusicBox.p2Wake.checkAt=MusicBox.p2Wake.checkAt or now+4
  if now>=MusicBox.p2Wake.checkAt then
   local pawn=MusicBox.p2Wake.pawn;MusicBox.p2Wake.pawn=nil
   if live(pawn) then
    local ok,text=pcall(MusicBox.p2Wake.state,pawn)
    log('Caja musical: P2 tras despertar ('..(ok and text or tostring(text))..')')
    pcall(function()
     if live(pawn.Mesh) and pawn.Mesh.AnimationMode~=0 then
      pawn.Mesh:SetAnimationMode(0)
      log('Caja musical: P2 vuelve al modo de animación normal al comprobar')
     end
    end)
    if state.playAsSix then
     local okPose,result=pcall(sixAppearance.refreshPose,sixAppearance,pawn)
     log('Caja musical: pose de Dark Six al comprobar '..(okPose and tostring(result) or ('error: '..tostring(result))))
    end
   end
  end
 end
 local musicBoxLocked=musicBoxRecovering and musicBox.hit.fromSecond and not musicBox.hit.nativeSecond
 events:setEnabled(not not (eventPair and playing and state.eventRedirect and not eventsPaused and not musicBoxLocked))
 if events.enabled then events:interact(boxTime,musicBox.hit,now) end
 if events.enabled then events:doorRoute(watchBox and towerAxe:secondBreaks(boxTime or 0)) end
 if eventPair and playing then
  bullyHead:update(pc.Pawn,driver.pawn,firstPath,now,events.enabled)
  bullyRules:update(pc.Pawn,driver.pawn,firstPath,now,events.enabled)
 else bullyRules:reset() end
 -- En modo Six el barro del nivel también debe seguir a P1 (sin copia).
 if storyPair and playing then
  deepMud:update(pc.Pawn,nativeSix or driver.pawn,firstPath,now,eventPair and events.enabled)
 else deepMud:reset() end
 local liftOk,liftError=pcall(lift.update,lift,storyPair and playing and not ending and not musicBoxLocked
  and {now=now,first=pc.Pawn,second=nativeSix or driver.pawn,paused=eventsPaused} or nil)
 if not liftOk and lift.error~=tostring(liftError)then log('Elevador: '..tostring(liftError))end
 lift.error=not liftOk and tostring(liftError)or nil
 subjects:setEnabled(state.subjectTrace and eventPair and playing and state.eventRedirect,now)
 if subjects.enabled then
  local held=function(pawn)
   local ok,actor=pcall(events.heldObject,events,pawn)
   return ok and live(actor) and actor:GetAddress() or 0
  end
  subjects:holding(held(pc.Pawn),held(driver.pawn))
 end
 subjects:update(now)
 -- Diagnóstico del Cazador en el Bosque: si cada jugador está agachado (altura
 -- de cápsula) y si el juego lo da por escondido. Se anota solo cuando cambia.
 if storyPair and playing and firstPath:find('/Game/Levels/Wilderness/',1,true)
   and (not hideWatchAt or now<hideWatchAt or now-hideWatchAt>=.5) then
  hideWatchAt=now
  local parts={}
  for _,entry in ipairs({{'P1',pc.Pawn},{nativeSix and 'Six' or 'P2',nativeSix or driver.pawn}}) do
   local ok,text=pcall(function()
    local pawn=entry[2]
    local height=pawn.CapsuleComponent:GetScaledCapsuleHalfHeight()
    local foliage=pawn.BPC_PlayerFoliageHandler
    local hidden,grass,alerted='?','?','?'
    if live(foliage) then
     hidden,grass,alerted=tostring(foliage.Hidden),tostring(foliage.InGrassLocomotion),tostring(foliage.AlertedAI)
    end
    return string.format('%s altura=%d escondido=%s hierba=%s alerta=%s',entry[1],math.floor(height+.5),hidden,grass,alerted)
   end)
   parts[#parts+1]=ok and text or (entry[1]..' ?')
  end
  pcall(function()
   for _,part in ipairs(deepMud:state(pc.Pawn,nativeSix or driver.pawn)) do parts[#parts+1]=part end
  end)
  local line=table.concat(parts,' | ')
  if line~=hideWatchLine then hideWatchLine=line;log('Escondite: '..line) end
 end
 local film=not ending and cinematicNative:snapshot(firstPath)or nil
 local localSceneBlocked=cinematics:update(not nativeSix and film or nil)
 local storyBlocked=(nativeSix and film and film.key~=nil and not film.allowInput)
  or ending~=nil or musicBoxLocked or tvBlocked
 local cinematicBlocked=localSceneBlocked or storyBlocked
 local cameraBlocked=storyBlocked or (localSceneBlocked and not cinematics:keepsSplit())
 local waitingForBoarding=cinematics:waitingForBoarding()
 if playing and playable then
  primaryRecovery:update(pc,fg and not state.menu and not cinematicBlocked and not death.pending and not menuSession.pc
   and same(pc.Pawn.Controller,pc) and pc.Pawn:IsAlive()
   and not UE.GetGameplayStatics():IsGamePaused(pc) and not pc:IsMoveInputIgnored())
 else
  primaryRecovery:update(nil,false)
 end
 ledgeRescue:interrupt(cinematicBlocked)
 cinematicTrace:update(now,playing and playable and finalBridge:watchEnding(pc.Pawn))
 tpNative:update(now)
 state.tp.notice=teleport.notice
 state.rescueNotice=ledgeRescue:noticeText() or lift:noticeText() or sixControl:noticeText()
 local split=not cameraBlocked and not state.cameraOriginal and (state.cameraMode==3 or state.cameraMode==4) and state.enabled and spawn.phase=='active' and not spawn.pending and not death.pending
  and pc and world(pc,driver.pc) and world(pc.Pawn,driver.pawn) and same(driver.pc.Pawn,driver.pawn)
  and live(pc.PlayerCameraManager) and live(driver.pc.PlayerCameraManager)
  and pc.Pawn:IsAlive() and driver.pawn:IsAlive() and (waitingForBoarding or not pc:IsMoveInputIgnored())
 if setSplit(pc,not not split) then clearSeparation() end
 if state.split then camera:syncSplit(now,pc,state.fillScreen,state.cameraMode==3)
 elseif camera.split then camera:stop() end
 -- Primera persona experimental: solo P2 con su Mono y la pantalla dividida en juego.
 local fpInput=state.split and camera.firstPerson.enabled and not cinematicBlocked and p2Input(pc) or nil
 local fpYaw=camera.firstPerson:update(now,fpInput~=nil and not state.playAsSix and not nativeSix,driver.pawn,
  fpInput and fpInput.aimX,fpInput and fpInput.aimY,driver.pc)
 local first,second
 if not cinematicBlocked and state.enabled and spawn.phase=='active' and not spawn.pending and not death.pending
  and not state.menu and pc and live(pc.Pawn) and world(pc.Pawn,driver.pawn)
  and not UE.GetGameplayStatics():IsGamePaused(pc) and not pc:IsMoveInputIgnored()
  and pc.Pawn:IsAlive() and driver.pawn:IsAlive() then
  first,second=pc.Pawn,nativeSix or driver.pawn
 end
 local pendingCall,rescueCall
 if fg then pendingCall,rescueCall=call:observe(first,second) else call:observe(nil,nil) end
 if fg and first and second and (pendingCall or state.call) then
  local firstAddress,secondAddress=first:GetAddress(),second:GetAddress()
  if pendingCall then
   state.call,state.callRescue,callUntil=pendingCall,rescueCall,now+2.5
   callFirst,callSecond=firstAddress,secondAddress
  elseif now>=callUntil or firstAddress~=callFirst or secondAddress~=callSecond then
   state.call=nil
  end
 else
  state.call=nil
 end
 if state.split then first,second=nil,nil end
 if state.menu or menuSession.pc then
  menuSession:update(pc,state.menu,state.menu and not not (playable or spawnNative:playingGame(pc)))
 end
 state.sixLocked=extrasMenu() and not canSelectSix(pc)
 local view,lost,side=ui:sync(pc,state,controls.bindings,first,second)
 camera:update(now,view,pc)
 if not(separation.enabled and view and fg and playing and not musicBox:protectsSeparation()
   and not towerAxe:protectsSeparation() and not cinematics:protectsSeparation()
   and not television:protectsSeparation() and not storyTV:protectsSeparation()) then view=nil end
 local expired=separation:update(now,lost,side,view~=nil,first and first:GetAddress(),second and second:GetAddress())
 if expired then view=nil end
 -- Reagrupar no usa la distorsión ni los latidos: solo la cuenta atrás y el efecto de TV.
 local dangerous=separation.mode==Separation.RESTART
 state.separationCountdown=view and separation.notice and separation:remaining()
  and (dangerous and 'restart' or 'regroup')..':'..separation:remaining() or nil
 -- Mismo aviso centrado que la cuenta atrás de Distancia entre jugadores.
 if not state.separationCountdown and os.clock()<sixFallUntil then state.separationCountdown='sixfall:0' end
 local amount=view and dangerous and separation.amount or 0
 local distorted=separationFX:visual(pc,amount,now)
 local fallback=not distorted and view or nil
 if (fallback and amount>0) or ui.interferenceFrame then
  local ok,err=pcall(ui.syncInterference,ui,fallback,separation)
  if not ok and ui.interferenceError~=err then log('Estatica de separacion: '..tostring(err)) end
  ui.interferenceError=not ok and err or nil
 end
 separationFX:warningFor(pc,dangerous and not expired and separation.warning and separation.elapsed,separation:limit())
 if expired and separation.mode==Separation.REGROUP then
  if teleport:regroup(separation.tv) then separation:reset() else separation:retry(1) end
 elseif expired and death:lose(pc,first,'P'..expired) then
  status('Volviendo al punto de control');return
 end
 if not state.enabled then
  hoist:reset()
  ledgeRescue:reset()
  sixControl:restore()
  death:reset()
  if driver.pc or driver.player then driver:remove() end
  return
 end
 if ending then status('Secuencia del juego');return end
 if musicBoxLocked then driver:stop();status('Secuencia del juego');return end
 if not pc or not live(pc.Pawn) or not pc.Pawn:GetFullName():find('BP_PlayerPawn_C',1,true) then
  hoist:reset()
  ledgeRescue:reset()
  sixControl:restore()
  spawn:update(nil,false,false,false,0)
  if pc and spawnNative:gameState(pc)==4 and spawn:rearm() then
   log('Menú principal con cooperativo activo: P2 esperará la introducción de la próxima partida')
  end
  driver:remove(); status('Esperando una partida'); return
 end
 spawn:observe(pc.Pawn)
 if (not spawn.pending or death.pending)and not death:update(pc,pc.Pawn,deathSecond(nativeSix)) then
  status('Volviendo al punto de control');return
 end
 local input=p2Input(pc)
 local paused=state.menu or UE.GetGameplayStatics():IsGamePaused(pc)
 local intent=input.x~=0 or input.y~=0 or input.jump or input.grab or input.sneak or input.sprint or input.use or input.gadget
 local gameTime=UE.GetGameplayStatics():GetTimeSeconds(pc)
 local ready=spawn:update(pc.Pawn,spawnNative:ready(pc),paused,intent,gameTime)
 local locked=cinematicBlocked or pc:IsMoveInputIgnored()
 local rescueOwnsPrimary=ledgeRescue:ownsAnimation(pc.Pawn)
 local stageReady=playing and spawn.phase=='active' and not spawn.pending and not death.pending
 if state.playAsSix then
  local story
  if ready or sixControl:actor() then
   story=sixControl:sync(driver.pc,driver.pawn,pc,paused or not fg,
    cinematicBlocked or (locked and not (hoist:ownsPawn(pc.Pawn) or rescueOwnsPrimary)),stageReady,
    intent and fg and not paused,now)
  end
  if story and not nativeSix then
   sixAppearance:observeOutfit(driver.pawn,story)
   ledgeRescue:reset();driver:stop();call:release()
  elseif nativeSix and not story then
   ledgeRescue:reset()
   local okRetire,retireError=pcall(storySixRetired,nativeSix,pc.Pawn)
   if not okRetire then log('Jugar como Six: no se pudo llevar a P2 junto a P1: '..tostring(retireError)) end
   syncAppearance(driver.pc,driver.pawn,pc)
  end
  nativeSix=story
  if not nativeSix then sixAppearance:syncVisibility() end
 end
 local partner=nativeSix or driver.pawn
 local manual
 if state.jumpAssist then
  manual={held={menuDown(pc,'F3'),menuDown(pc,controls.bindings.boost)},moving=math.abs(input.x)+math.abs(input.y)>.22,
   grab=function(role)if role==2 then return input.grab==true end;return ledgeRescue.base:held(pc.Pawn)end}
 end
 local hoisting=hoist:update(pc.Pawn,partner,manual,gameTime,paused or not fg,
  not stageReady or not world(pc.Pawn,partner) or cinematicBlocked or (locked and not hoist:ownsPawn(pc.Pawn))
   or (nativeSix and not sixControl.ai) or ledgeRescue.control.active~=nil)
 if not ready then
  driver:stop();status(paused and 'Pausa' or spawn:status());return
 end
 if paused then driver:stop();status('Pausa');return end
 if cinematicBlocked or (locked and not rescueOwnsPrimary and not waitingForBoarding) then
  if not cinematics:driving() then driver:stop() end
  status('Secuencia del juego');return
 end
 if not death:update(pc,pc.Pawn,deathSecond(nativeSix)) then
  status('Volviendo al punto de control');return
 end
 local movementCamera=state.split and driver.pc.PlayerCameraManager or pc.PlayerCameraManager
 local yaw=fpYaw or movementCamera:GetCameraRotation().Yaw
 local direction=Input.direction(input.x,input.y,yaw)
 local rescuing=ledgeRescue:update(hoisting)
 local routedDirection,routedInput=ledgeRescue:route(direction,input,yaw)
 if nativeSix then
  local holding=hoist:blocks(nativeSix)
  call:input(nativeSix,fg and not holding and sixControl.ai~=nil and routedInput.call)
  if holding then sixControl:stop()
  elseif fg then sixControl:update(routedDirection,routedInput,now) end
  -- Six no puede morir: si cae al vacío, vuelve junto a P1.
  if sixControl:fell(now) then
   local back=teleport:regroup(state.tp.effects)
   sixControl:landed(back,now)
   -- Reloj del sistema: el tiempo del juego vuelve a 0 al cargar un punto de control.
   if back then sixFallUntil=os.clock()+4 end
  elseif sixControl.ai and not separation.enabled then
   pullBack(sixCatchUp,now,not state.split and lost==2 and same(second,nativeSix),pc.Pawn,nativeSix,'Six se quedó atrás,')
  else sixCatchUp:reset() end
  status(rescuing and 'Ayuda de la mano: pulsa F1 / F2 o LB para retirarla' or
   (sixControl.ai and 'Cooperativo activado' or 'Secuencia del juego'))
  return
 end
 sixCatchUp:reset()
 if state.playAsSix and firstPath and firstPath:find('/Game/Levels/PaleCity/PLVL_PaleCIty.',1,true)
  and sixTaken(driver.pawn) then
  pcall(traceTaken,now,pc.Pawn,driver.pawn)
 elseif takenTrace then
  takenTrace=nil
  log('Hombre Delgado: fin del registro de posiciones ('..(firstPath and firstPath:match('/Game/Levels/([^/]+)/') or '?')..')')
 end
 if hoisting and hoist:blocks(driver.pawn) then
  call:release();driver:stop();return
 end
 call:input(driver.pawn,fg and routedInput.call)
 -- Apuntado de P2 relativo a la cámara que ve: la suya en pantalla dividida, la de P1 si la comparten.
 -- En primera persona la palanca derecha gira la mirada, no la linterna.
 native.faceDirection=fpYaw and Input.direction(0,0,yaw) or Input.direction(routedInput.aimX or 0,routedInput.aimY or 0,yaw)
 driver:update(routedDirection,routedInput)
 native:cage(now)
 trial.frames=trial.frames+1
 trial.peakZ=math.max(trial.peakZ,driver.pawn:K2_GetActorLocation().Z)
 trial.peakP1Z=math.max(trial.peakP1Z,pc.Pawn:K2_GetActorLocation().Z)
 if input.jump then trial.jumpFrames=trial.jumpFrames+1 end
 if input.grab then trial.grabFrames=trial.grabFrames+1 end
 status(rescuing and 'Ayuda de la mano: pulsa F1 / F2 o LB para retirarla' or (waitingForBoarding and 'P2: acércate a la balsa')
  or (native.api and 'Cooperativo activado' or 'Jugador 2 activo; algunas acciones no están disponibles'))
end))
log(Menu.name..' · '..Menu.version..' | Multijugador en el menú del juego'..(devF6 and ' (F6 de pruebas activo)' or '')..' | F7 activar cooperativo')
