-- Execute the actual entry point with an engine boundary stub. In particular,
-- native hook arguments must survive the production safe() wrapper.
local hooks,keys,logs={},{},{}
local removals=0
local loop,view,saved;local clock=1;local pressed={}
local paused,mouseChoice=false,nil
local gameState=4
local sixFinale=false
local function obj(address)
 return {IsValid=function()return true end,HasAnyInternalFlags=function()return false end,
 GetAddress=function()return address end}
end
local world=obj(1);local pc=obj(2);local player=obj(3);local pawn=obj(4)
pc.Player=player;player.ControllerId=0;pc.Pawn=pawn
pc.GetWorld=function()return world end
pc.IsInputKeyDown=function(_,key)return pressed[key.KeyName]or false end
pawn.GetFullName=function()return 'BP_PlayerPawn_C test' end
local viewport=obj(5);viewport.World=world
local driver={stop=function()end,remove=function()removals=removals+1 end}
local menuOptions
local stubs={UEHelpers={GetGameViewportClient=function()return viewport end,
 GetGameplayStatics=function()return {GetPlayerController=function()return pc end,GetRealTimeSeconds=function()return clock end,
  IsGamePaused=function()return paused end,SetGamePaused=function(_,_,value)paused=value;return true end}end},
 mono_driver={new=function()return driver end},
 native_input={new=function()return {foreground=function()return true end}end},
 spawn_native={new=function(context)return {playingGame=function()return gameState==5 end,gameState=function()return gameState end,sixFinale=function()return sixFinale end,
 installCheckpointWatch=function()end,
 api=function()return {cancel=function()end,cleanup=function()driver:remove()end,
 live=context.live,same=context.same}end}end},
 game_menu={install=function(o)menuOptions=o;return {openFromMultiplayer=function()achievementsOpened=(achievementsOpened or 0)+1;return true end,registry={isUnlocked=function()return false end}}end},
 coop_ui={new=function()return {sync=function(_,_,state)view=state end,menuPointer=function()
  local choice=mouseChoice;mouseChoice=nil;return choice
 end}end}}
local function open(path,mode)
 if not path:find('preferences.ini',1,true)then return end
 if mode=='r'and saved then return {read=function()return saved end,close=function()end}end
 if mode=='w'then
  saved=''
  return {write=function(self,text)saved=saved..text;return self end,close=function()end}
 end
end
local env=setmetatable({io={open=open},FName=function(name)return name end,
 print=function(s)logs[#logs+1]=s end,require=function(name)return stubs[name]or require(name)end,
 Key=setmetatable({},{__index=function(_,name)return name end}),
 EInternalObjectFlags={PendingKill=1},EGameThreadMethod={ProcessEvent=1},
 RegisterHook=function(path,fn)hooks[path]=fn end,
 RegisterKeyBindAsync=function(key,fn)keys[key]=fn end,
 LoopInGameThreadWithDelay=function(_,fn)loop=fn end,
 ExecuteInGameThread=function(fn)fn()end,
 StaticFindObject=function()return {IsValid=function()return true end,
 HasAnyInternalFlags=function()return false end,GetHeliosGameState=function()return 4 end,
 SetInputMode_GameAndUIEx=function()end,SetInputMode_GameOnly=function()end,SetFocusToGameViewport=function()end}end},
 {__index=_G})
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
assert(logs[1] and logs[1]:find('The Second Shadow v1.0 Beta 1 (1.0.0-beta.1)',1,true),'the version is the first line the mod logs')
-- Public builds: no F6 key; the game's own menu gets a Multiplayer button instead.
assert(keys.F6==nil,'public builds do not bind F6')
assert(menuOptions and menuOptions.multiplayer and menuOptions.achievements~=false and not menuOptions.achievementsButton,
 'achievements are tracked and open from Multiplayer, not from a button in the game menu')
-- The rest of this test drives the menu through the Multiplayer button.
keys.F6=function()
 local mp=menuOptions.multiplayer
 if mp.isOpen() then mp.close() else mp.open() end
end
keys.F7()
local callback=assert(hooks['/Script/Helios.SpawningSystemsLibrary:RespawnPlayer'])
local context={get=function()return pc end}
callback(context,context)
assert(removals==1,'actual entry point must forward native event parameters and invalidate once')
callback(context,context)
assert(removals==1,'duplicate native notification must not repeat cleanup')
clock=2;keys.F7();keys.F6();keys.SIX()
pressed.Enter=true;loop();pressed={};loop();pressed.F11=true;loop();pressed={}
assert(saved and saved:find('tp.toP1=F11',1,true)and saved:find('tp.toP2=F10',1,true),'actual menu capture must write both TP keys')
assert(saved:find('bind.up=I',1,true),'saving TP keys must preserve P2 controls')
keys.THREE()
assert(saved:find('tp.effects=0',1,true),'effect toggle uses the production preference writer')
-- Logros: la novena opción de la primera página abre la pantalla de logros encima.
view.menuPage='home';keys.NINE()
assert(achievementsOpened==1,'Multiplayer row 9 opens the achievements screen')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
keys.F6();keys.SIX();loop()
assert(view.tp.controls.bindings.toP1=='F11'and view.tp.controls.bindings.toP2=='F10','fresh mod instance restores saved TP directions')
assert(not view.tp.effects and view.controls.bindings.up=='I','fresh instance restores effects without resetting P2 controls')
clock=3;keys.F6();clock=4;keys.F6();keys.SEVEN();keys.TWO();loop()
assert(view.menuPage=='gamepad' and view.gamepad.owner==2,'F6 gamepad selection assigns P2')
assert(saved:find('pad.owner=2',1,true) and saved:find('tp.toP1=F11',1,true),'gamepad preference preserves teleport settings')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.gamepad.owner==2,'gamepad assignment survives restart')
local previousFindFirstOf=FindFirstOf
FindFirstOf=function() return nil end
keys.F6();keys.THREE()
pressed.Down=true;loop();pressed={};loop();pressed.Enter=true;loop();pressed={}
FindFirstOf=previousFindFirstOf
assert(view.menuPage=='hats' and view.appearance.hat=='bare','F6 3 now selects the P2 hat')
assert(saved:find('appearance.hat=bare',1,true) and saved:find('pad.owner=2',1,true),
 'changing P2 appearance preserves the controller preference')
assert(not view.separation.enabled,'offscreen loss defaults to off')
clock=5;keys.F6();clock=6;keys.F6();keys.EIGHT();loop()
assert(view.menuPage=='separation' and not view.separation.enabled,'F6 8 opens Player distance without changing it')
clock=6.1;keys.TWO();loop()
assert(view.separation.tolerance==10,'tolerance stays locked while separation is off')
clock=6.2;keys.ONE();loop()
assert(view.separation.enabled and view.separation.mode==1 and saved:find('separation=1',1,true),'F6 8 1 picks checkpoint restart and saves it')
pressed={Down=true};loop();pressed={};loop()
pressed={Right=true};loop();pressed={};loop();pressed={Gamepad_DPad_Right=true};loop();pressed={};loop()
pressed={Left=true};loop();pressed={};loop()
assert(view.separation.tolerance==11 and saved:find('separation.tolerance=11',1,true),'left and right adjust and save the tolerance')
clock=6.5;keys.ONE();keys.FOUR();loop()
assert(view.separation.mode==2 and not view.separation.tv and saved:find('separation=2',1,true) and saved:find('separation.tv=0',1,true),
 'regroup mode and its TV effect are saved')
clock=6.8;keys.THREE();loop()
assert(not view.separation.notice and saved:find('separation.notice=0',1,true),'the on-screen countdown can be turned off')
pressed.BackSpace=true;loop();pressed={}
assert(view.menuPage=='home','Backspace leaves Player distance')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.separation.mode==2 and view.separation.tolerance==11 and not view.separation.tv and not view.separation.notice,
 'player distance preferences survive restart')
local current=saved
saved=current:gsub('separation=2','separation=1'):gsub('separation%.[%a]+=%d+\n','')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.separation.mode==1 and view.separation.tolerance==10 and view.separation.notice and view.separation.tv,
 'old dangerous separation on becomes checkpoint restart with the new defaults')
clock=7;keys.F6();keys.TWO();loop()
assert(view.menuPage=='camera' and view.cameraMode==1,'F6 2 opens camera modes with stabilized sharing by default')
clock=8;keys.TWO();loop()
assert(view.cameraMode==2 and saved:find('camera.mode=2',1,true) and saved:find('camera.original=0',1,true),
 'camera menu selects and saves shared framing')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.cameraMode==2 and not view.cameraOriginal,'shared framing is not mistaken for the old original mode')
clock=8.2;keys.F6();keys.TWO();keys.SIX();loop()
assert(view.cameraOriginal and saved:find('camera.original=1',1,true) and view.cameraMode==2,
 'camera option 6 turns on Original framing and keeps the chosen mode')
keys.THREE();keys.FIVE();loop()
assert(view.cameraMode==2 and not view.fillScreen and not view.split,'Original framing locks the other camera options')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.cameraOriginal,'Original framing survives restart')
clock=8.4;keys.F6();keys.TWO();keys.SIX();loop()
assert(not view.cameraOriginal and saved:find('camera.original=0',1,true),'camera option 6 turns Original framing off')
keys.THREE();loop()
assert(view.cameraMode==3 and not view.split and saved:find('camera.mode=3',1,true),
 'split is selected without dividing the viewport before P2 is ready')
assert(saved:find('bind.up=I',1,true) and saved:find('pad.owner=2',1,true),
 'changing camera mode preserves controls and controller assignment')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.cameraMode==3 and not view.split,'saved split preference returns without splitting the title screen')
clock=9;keys.F6();keys.TWO();keys.FOUR();loop()
assert(view.cameraMode==4 and not view.split and saved:find('camera.mode=4',1,true),
 'vertical split saves without dividing the title screen')
assert(not view.fillScreen,'fill screen is opt-in for existing preferences')
keys.FIVE();loop()
assert(view.fillScreen and saved:find('camera.fill=1',1,true) and view.cameraMode==4,
 'camera option 5 saves fill screen without changing orientation')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.cameraMode==4 and not view.split,'vertical split survives restart')
clock=clock+1;keys.F6();keys.TWO();keys.EIGHT();loop()
assert(view.cameraMode==5 and not view.split and saved:find('camera.mode=5',1,true),'camera option 8 selects the dynamic camera')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.cameraMode==5 and not view.split,'the dynamic camera survives restart')
clock=clock+1;keys.F6();keys.TWO();keys.FOUR();loop();keys.F6();loop()
assert(view.cameraMode==4,'and leaves the other modes available')
assert(view.fillScreen,'fill-screen preference survives restart')
-- Exercise the production layout switch with only the engine boundary replaced.
local function findUpvalue(fn,wanted,seen)
 seen=seen or {};if seen[fn] then return end;seen[fn]=true
 for i=1,100 do
  local name,value=debug.getupvalue(fn,i);if not name then break end
  if name==wanted then return value end
  if type(value)=='function' then
   local found=findUpvalue(value,wanted,seen);if found then return found end
  end
 end
end
local setSplit=assert(findUpvalue(loop,'setSplit'))
assert(not keys.F5 and not keys.F11,'hand rescue does not require selecting a ledge or take fullscreen')
local rescue=assert(findUpvalue(loop,'ledgeRescue'))
local sampleP2=assert(findUpvalue(loop,'p2Input'))
local nativeInput=assert(findUpvalue(loop,'native'))
local nativeAPI=nativeInput.api
local pad=assert(findUpvalue(loop,'gamepad'))
local oldPadInput=pad.input
pad.input=function()return nil end
nativeInput.api={key_down=function(code)return code==79 or code==73 end}
rescue.control.active={}
pressed={}
local physicalSample=sampleP2(pc)
assert(physicalSample.grab and physicalSample.y==1,'real entry point reads physical P2 input while P1 tick is suspended')
rescue.control.active=nil;nativeInput.api=nativeAPI;pad.input=oldPadInput
local settings={TwoPlayerSplitscreenLayout=1,bUseSplitscreen=false}
local refreshes=0
stubs.UEHelpers.GetGameMapsSettings=function()return settings end
local oldStatics=stubs.UEHelpers.GetGameplayStatics
stubs.UEHelpers.GetGameplayStatics=function()
 local result=oldStatics()
 result.SetForceDisableSplitscreen=function()refreshes=refreshes+1 end
 return result
end
local oldFind=env.StaticFindObject
env.StaticFindObject=function(name)
 if name=='/Script/Engine.Default__KismetSystemLibrary' then
  return {GetConsoleVariableIntValue=function()return 0 end}
 end
 return oldFind(name)
end
assert(setSplit(pc,true) and settings.TwoPlayerSplitscreenLayout==1 and settings.bUseSplitscreen,
 'vertical mode applies the side-by-side layout')
view.cameraMode=3
assert(setSplit(pc,true) and settings.TwoPlayerSplitscreenLayout==0,'live switch to horizontal')
assert(not setSplit(pc,true) and refreshes==2,'unchanged layout does not refresh every frame')
view.cameraMode=4
assert(setSplit(pc,true) and settings.TwoPlayerSplitscreenLayout==1,'live switch back to vertical')
view.cameraMode=5
assert(setSplit(pc,true) and settings.TwoPlayerSplitscreenLayout==0,'the dynamic camera splits top and bottom')
view.splitVertical=true
assert(setSplit(pc,true) and settings.TwoPlayerSplitscreenLayout==1,'or side by side')
view.cameraMode=4
view.cameraMode=3;setSplit(pc,true)
assert(setSplit(pc,false) and settings.TwoPlayerSplitscreenLayout==1 and not settings.bUseSplitscreen,
 'leaving split restores the original layout after repeated switches')
env.StaticFindObject=oldFind
view.cameraMode=4
clock=10;keys.F6();keys.TWO();keys.ONE();loop()
assert(view.cameraMode==1 and saved:find('camera.mode=1',1,true),'first camera option restores stabilized sharing')
clock=11;keys.F6();clock=12;keys.F6();keys.FOUR();loop()
assert(view.menuPage=='extras' and view.showStatus and view.airRescue,'F6 4 opens Extras with current settings')
keys.ONE();keys.TWO();loop()
assert(not view.showStatus and not view.airRescue and saved:find('showStatus=0',1,true)
 and saved:find('rescue.air=0',1,true),'Extras saves both settings independently')
pressed.BackSpace=true;loop();pressed={}
assert(view.menuPage=='home','Backspace returns from Extras')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(not view.airRescue and not view.showStatus,'Extras preferences survive restart')
clock=13;keys.F6();keys.FOUR();keys.TWO();loop()
assert(view.airRescue and not view.showStatus and saved:find('rescue.air=1',1,true),
 're-enabling aerial rescue preserves the indicator setting')
assert(view.jumpAssist,'jump assist defaults to enabled')
keys.THREE();loop()
assert(not view.jumpAssist and saved:find('rescue.jump=0',1,true) and view.airRescue,
 'jump assist has its own Extras preference')
paused,pc.bShowMouseCursor=false,false
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(not view.jumpAssist and view.airRescue,'jump assist preference survives restart')
clock=14;keys.F6();keys.ONE();loop()
assert(view.menuPage=='play' and not view.enabled,'F6 1 opens the mode selector without starting local coop')
keys.TWO();loop()
assert(view.menuPage=='play' and not view.enabled and view.online==nil,'online stays out of the 1.0')
clock=15;keys.ONE()
assert(view.enabled,'Local enables the existing coop')
clock=16;keys.ONE()
assert(not view.enabled,'Local can also remove P2')
pressed.BackSpace=true;loop();pressed={}
assert(view.menuPage=='home','Backspace returns from the mode selector')
keys.FOUR();loop()
assert(view.sixLocked,'Extras locks Six while a playable pawn is present')
local previousPrefs=saved
keys.FIVE();loop()
assert(view.menuPage=='extras' and not view.playAsSix and saved==previousPrefs,'the Six option cannot change during gameplay')
assert(paused and pc.bShowMouseCursor,'opening F6 pauses the engine and shows the pointer')
mouseChoice='back';loop()
assert(view.menuPage=='home','mouse can go back')
mouseChoice='Two';loop()
assert(view.menuPage=='camera','mouse opens a submenu')
mouseChoice='Four';loop()
assert(view.cameraMode==4,'mouse selects a camera mode')
mouseChoice='back';loop();mouseChoice='Five';loop();mouseChoice=2;loop()
assert(view.menuPage=='controls' and view.controls.capture==view.controls.actions[2].id,'clicking a binding starts capture')
mouseChoice='close';loop()
assert(not view.menu and not paused and not pc.bShowMouseCursor and not view.controls.capture,'closing cancels capture and restores gameplay')
paused=true;pc.bShowMouseCursor=true
clock=17;keys.F6();loop();clock=18;keys.F6();loop()
assert(not view.menu and paused and pc.bShowMouseCursor,'closing F6 preserves pre-existing pause and cursor')
paused,pc.bShowMouseCursor=false,false
world=obj(7);viewport.World=world
clock=1;keys.F6();loop()
assert(view.menu and paused,'F6 accepts a new press after loading a world with a reset clock')
clock=1.4;keys.F6();loop()
assert(not view.menu and not paused,'F6 closes again in the new world')
clock=2;keys.F6();keys.FOUR();loop()
assert(view.language=='es','existing preferences default to Spanish')
keys.SIX();loop()
assert(view.language=='en' and saved:find('ui.language=en',1,true),'Extras language shortcut saves English')
clock=3;keys.F6();loop()
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.language=='en','English survives a fresh mod instance')
clock=4;keys.F6();keys.FOUR();loop()
mouseChoice='Six';loop()
assert(view.language=='es' and saved:find('ui.language=es',1,true),'the language row also switches by mouse')
pc.Pawn=nil
gameState=5;clock=5;loop()
keys.FIVE();loop()
assert(view.sixLocked and not view.playAsSix,'Six stays locked during gameplay without a pawn')
gameState=4;clock=6;loop()
mouseChoice='Five';loop()
assert(not view.sixLocked and view.playAsSix and saved:find('appearance.six=1',1,true),
 'the main menu can select Six and save the choice')
mouseChoice='back';loop();keys.THREE();loop()
assert(view.menuPage=='sixStyle','Six mode turns the hat entry into Customize Dark Six')
keys.ONE();keys.TWO();loop()
assert(saved:find('appearance.sixLook=normal',1,true) and saved:find('appearance.sixOutfit=jumper',1,true),
 'Dark Six look and outfit are saved')
mouseChoice='back';loop()
assert(view.menuPage=='home','Back leaves Customize Dark Six')
clock=7;keys.F6();loop()
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.playAsSix,'Six appearance survives a fresh mod instance')
clock=8;keys.F6();keys.FOUR();keys.FIVE();loop()
assert(not view.playAsSix and saved:find('appearance.six=0',1,true)
 and saved:find('appearance.hat=bare',1,true),'returning to Mono keeps the saved hat')
clock=9;keys.F6();keys.F7();loop()
assert(view.enabled,'co-op is armed before the ending')
sixFinale=true;loop()
assert(not view.enabled and view.status=='Dark Six ha desaparecido','the ending retires P2 before the death and spawn checks')
clock=10;keys.F7();loop()
assert(not view.enabled and view.status=='Dark Six ha desaparecido','F7 cannot recreate P2 in the solo finale')
sixFinale=false;clock=11;keys.F6();keys.SEVEN();mouseChoice='Three';loop()
assert(view.menuPage=='gamepad' and view.gamepad.owner==3 and saved:find('pad.owner=3',1,true),
 'the mouse selects and saves two controllers in the production menu')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.gamepad.owner==3,'two-controller assignment survives a fresh instance')
-- Game-style navigation: arrows / D-pad move, Enter / A confirm, Back returns one level.
if view.menu then keys.F6() end
keys.F6();loop()
assert(view.menu and view.menuPage=='home' and view.menuCursor==1,'Multiplayer opens on the first option')
pressed={Down=true};loop();pressed={};loop()
assert(view.menuCursor==2,'Down moves to the next option')
pressed={Gamepad_FaceButton_Bottom=true};loop();pressed={};loop()
assert(view.menuPage=='camera' and view.menuCursor==1,'A confirms the selected option and opens its page')
pressed={Gamepad_DPad_Up=true};loop();pressed={};loop()
assert(view.menuCursor==8,'Up wraps to the last option')
assert(menuOptions.multiplayer.back(),'Back is handled on a sub-page');loop()
assert(view.menuPage=='home' and view.menuCursor==2,'Back returns to the option it came from')
assert(not menuOptions.multiplayer.back(),'Back on the first page lets the game menu close it')
mouseChoice='back';loop()
assert(not view.menu,'the Back prompt on the first page closes the menu')
-- Testers can turn the F6 key back on, and saving keeps the flag.
local devKeys=keys
keys={}
saved=(saved or '')..'dev.f6=1\n'
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
assert(keys.F6,'dev.f6=1 binds F6 for testing')
clock=30;keys.F6();loop()
assert(view.menu,'the F6 test key opens the menu')
clock=30.1;keys.F6();loop()
assert(view.menu,'same-world duplicate F6 presses are still filtered')
keys.EIGHT();keys.THREE();loop()
assert(saved:find('dev.f6=1',1,true),'saving preferences keeps the F6 test flag')
keys=devKeys
-- Co-op is on by default and the mod remembers the player's choice.
saved='coop.enabled=0\n'
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop();loop()
assert(not view.enabled,'co-op stays off when the player left it off')
saved='preset=1\n'
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.enabled,'co-op starts on by default')
clock=clock+1;keys.F7();loop()
assert(not view.enabled and saved:find('coop.enabled=0',1,true),'turning co-op off is remembered')
clock=clock+1;keys.F7();loop()
assert(view.enabled and saved:find('coop.enabled=1',1,true),'turning it back on is remembered')
-- Beta 1: every helper is on by default and P2 events live under Extras → Compatibility.
saved=nil
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.airRescue and view.jumpAssist and view.eventRedirect,'a fresh install starts with every helper on')
clock=clock+1;keys.F6();keys.FOUR();loop()
assert(view.menuPage=='extras','Extras opens')
clock=clock+1;keys.FOUR();loop()
assert(view.menuPage=='compat' and view.eventRedirect,'Extras 4 opens Compatibility')
keys.ONE();loop()
assert(not view.eventRedirect and saved:find('events.redirect=0',1,true) and saved:find('prefs.version=2',1,true),
 'Compatibility switches P2 events off and saves it')
pressed.BackSpace=true;loop();pressed={};loop()
assert(view.menuPage=='extras','Back from Compatibility returns to Extras')
mouseChoice='Four';loop();mouseChoice='back';loop()
assert(view.menuPage=='extras','the mouse Back also returns to Extras')
assert(view.quickSpawn,'quick respawn is on in a fresh install')
clock=clock+1;keys.SEVEN();loop()
assert(view.menuPage=='extras' and not view.quickSpawn and saved:find('spawn.quick=0',1,true),'Extras 7 switches quick respawn off and saves it')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(not view.eventRedirect and view.jumpAssist,'switching P2 events off survives restart')
assert(not view.quickSpawn,'switching quick respawn off survives restart')
clock=clock+1;keys.F6();keys.FOUR();keys.SEVEN();loop()
assert(view.quickSpawn and saved:find('spawn.quick=1',1,true),'and back on')
assert(view.collision,'player collision is on by default')
clock=clock+1;keys.EIGHT();loop()
assert(not view.collision and saved:find('players.collision=0',1,true),'Extras 8 switches player collision off and saves it')
clock=clock+1;keys.EIGHT();loop()
assert(view.collision and saved:find('players.collision=1',1,true),'and back on')
-- Native menus: on by default, switched off in Compatibility, and in charge of the input while open.
assert(view.nativeMenu and view.native and not view.native:covers(),'native menus are on, and wait for the game menu')
clock=clock+1;keys.FOUR();loop();keys.TWO();loop()
assert(view.menuPage=='compat' and not view.nativeMenu and saved:find('menu.native=0',1,true),'Compatibility 2 switches native menus off and saves it')
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(not view.nativeMenu,'switching native menus off survives restart')
clock=clock+1;keys.F6();keys.FOUR();loop()
clock=clock+1;keys.FOUR();loop()
view.native.failed=true;keys.TWO();loop()
assert(view.nativeMenu and not view.native.failed and saved:find('menu.native=1',1,true),'switching them back on tries again after a failure')
menuOptions.multiplayer.back();loop()
local synced,page=0,view.native
view.native=setmetatable({covers=function()return true end,busy=function()return true end,sync=function()synced=synced+1 end},{__index=page})
assert(menuOptions.multiplayer.busy(),'the game menu is told to wait')
pressed.Enter=true;loop();pressed={};loop();pressed.Down=true;loop();pressed={};loop();pressed.BackSpace=true;loop();pressed={};loop()
assert(view.menuPage=='extras' and view.menuCursor==1 and synced==6,'arrows, Enter and Backspace belong to the native page')
page.o.choose('One',pc);assert(not view.showStatus and saved:find('showStatus=0',1,true),'its rows run the same actions')
page.o.choose('back',pc);assert(view.menuPage=='home','and its Back goes up one level')
-- P2 keys on the native page: only the wait for the new key stays in main.
clock=clock+1;keys.FIVE();loop()
assert(view.menuPage=='controls' and view.controlsPad==false and not view.controls.capture,'P2 controls open on the keyboard page')
pressed.Down=true;loop();pressed={};loop()
assert(view.controls.selected==1 and view.menuPage=='controls','the drawn list no longer moves')
page.o.choose(5,pc)
assert(page.o.capturing() and view.controls.capture=='jump' and menuOptions.multiplayer.capturing(),'choosing a row waits for a key')
loop();pressed.X=true;loop();pressed={};loop()
assert(not page.o.capturing() and view.controls.bindings.jump=='X' and saved:find('bind.jump=X',1,true),'the next key is assigned and saved')
page.o.choose(5,pc);loop();view.native.overBack=function()return true end
pressed.LeftMouseButton=true;loop();pressed={};loop()
assert(page.o.capturing() and view.controls.bindings.jump=='X','a click on Back is not taken as the new key')
page.o.choose('back',pc)
assert(view.menuPage=='home' and not page.o.capturing(),'it leaves the page')
clock=clock+1;keys.EIGHT();loop();page.o.choose('One',pc)
local tolerance=view.separation.tolerance
page.o.adjust(1,pc);assert(view.separation.tolerance==tolerance+1 and saved:find('separation.tolerance='..(tolerance+1),1,true),'left and right adjust the tolerance')
page.o.choose('back',pc)
view.native.moving=function()return true end
clock=clock+1;keys.TWO();loop();assert(view.menuPage=='home','number keys wait while the page comes and goes')
view.native.moving=nil
clock=clock+1;keys.TWO();loop();assert(view.menuPage=='camera','and work once it is still')
page.o.choose('back',pc)
view.native=page;loop()
-- Settings from 0.9.0 kept partner boost and P2 events off as experiments: turn them on once.
saved='preset=1\nrescue.air=1\nrescue.jump=0\nevents.redirect=0\ncoop.enabled=1\n'
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(view.jumpAssist and view.eventRedirect and view.airRescue,'0.9.0 settings get partner boost and P2 events on')
saved='preset=1\nrescue.jump=0\nevents.redirect=0\nprefs.version=2\n'
assert(loadfile('mods/LN2LocalCoop/scripts/main.lua','t',env))()
loop()
assert(not view.jumpAssist and not view.eventRedirect,'after the migration the player\'s choice is kept')
for _,line in ipairs(logs)do assert(not line:find('Error:',1,true),table.concat(logs,'\n'))end
print('PASS: production entry point forwards native hook arguments and deduplicates reload notifications.')
print('PASS: production TP menu capture, preference writer and restoration in a fresh mod instance.')
print('PASS: production camera menu selection, persistence and split readiness.')
print('PASS: production Extras menu navigation, independent toggles and preference restoration.')
print('PASS: mode selector, local toggle, and disabled online option.')
print('PASS: F6 pause ownership and mouse navigation.')
print('PASS: F6 accepts presses after a world change and clock reset.')
print('PASS: Extras language selection by keyboard and mouse, including persistence.')
print('PASS: Six selection only at the main menu, disabled hats, and persistence.')
print('PASS: game-style menu navigation with arrows, D-pad, Enter, A and Back.')
print('PASS: co-op on by default, remembered when turned off or on.')
print('PASS: version first in the log, every helper on by default, P2 events under Compatibility, 0.9.0 settings migrated once.')
print('PASS: public builds open the menu from the game menu Multiplayer button; F6 only with dev.f6=1.')
