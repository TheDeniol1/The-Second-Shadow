-- Diagnostics: the F8 report, the test commands and the zone logs, with fake game objects.
local Diagnostics=require('diagnostics')
local GLOBALS={'StaticFindObject','FindAllOf','FName','DumpAllObjects'}
local before={}
for _,name in ipairs(GLOBALS)do before[name]=_G[name] end

local function object(name,fields)
 local o=fields or {}
 o.IsValid=function()return true end
 o.GetFullName=function()return name end
 o.GetClass=function()return {GetFullName=function()return 'Class '..name end}end
 return o
end
-- Unreal hands over components wrapped, as UE4SS does.
local function array(list) for i,part in ipairs(list)do list[i]={get=function()return part end} end return list end

local function scene()
 local w={logs={},asked={},files={},found={},t=1}
 local function log(s)w.logs[#w.logs+1]=s end
 local function note(...)w.asked[#w.asked+1]=table.concat({...},' ')end
 local function live(o)return o~=nil and o~=false and o:IsValid()end
 local function pawn(name,x)
  local p=object('BP_PlayerPawn_C '..name)
  p.at={X=x,Y=0,Z=0}
  p.K2_GetActorLocation=function()return p.at end
  p.IsAlive=function()return true end
  p.IsPlayer=function()return true end
  p.IsActorTickEnabled=function()return true end
  p.parts={['/Script/Helios.VisibilityComponent']=array({object('Visibility '..name)})}
  p.K2_GetComponentsByClass=function(_,class)return p.parts[class] end
  p.GetInventoryComponent=function()
   return object('Inventory',{HasInventoryItem=function(_,item)return name=='Mono' and item==1 end})
  end
  p.CapsuleComponent={GetScaledCapsuleHalfHeight=function()return p.height or 40 end}
  p.BPC_PlayerFoliageHandler=object('Foliage',{Hidden=false,InGrassLocomotion=false,AlertedAI=false})
  p.Controller=object('Controller '..name,{mBodyAnimator=object('Animator '..name,{GetMoveInput=function()return {X=1,Y=0,Z=0}end})})
  p.Mesh={GetAnimInstance=function()return {mCurrentClimbData={mIsTraversingClimbable=true,mAnimPlayRate=1},mCurrentlyActiveGrabInterface=nil}end}
  return p
 end
 w.first,w.second=pawn('Mono',0),pawn('P2',300)
 w.pc=object('Controller P1',{Pawn=w.first,mPlayerPawn=w.first,
  IsActorTickEnabled=function()return true end,IsMoveInputIgnored=function()return false end,
  ClientRestart=function(_,p)note('restart',p:GetFullName())end})
 local function mark(name)return {mark=function()note('mark',name)end}end
 w.state={status='Cooperativo activado',menu=true,showStatus=true,enabled=true}
 w.six={traceObject=function(_,label,o)note(label,o:GetFullName())end,
  traceLook=function(_,parts)note('look',parts.Six:GetFullName())end,
  traceSneak=function(_,parts)note('sneak',#parts[1].list,#parts[2].list)end,
  abilities={describe=function()return 'saltar=true agacharse=true'end}}
 w.d=Diagnostics.new({state=w.state,live=live,log=log,world=function()return true end,
  p1=function()return w.pc end,p2Input=function()return {grab=true,sneak=true,y=1}end,
  io={open=function(path)
   local text=w.files[path];w.files[path]=nil
   return text and {read=function()return text end,close=function()end}
  end},request='tests/no-such-request.txt',
  toggleCoop=function()note('toggle')end,disable=function()note('disable')end,
  marks={mark('cinematics'),mark('events')},
  native={ready=function()return true end},driver={pawn=w.second},spawn={phase='active'},sixControl=w.six,
  sixAppearance={storyPawn=function()return w.story end},ledgeRescue={control={}},hoist={},camera={active=false},
  gamepad={owner=2},hats={selected=function()return 'bare'end,applied='bare'},
  tpControls={bindings={toP1='F9',toP2='F10'}},
  teleport={notice='listo',request=function(_,where)note('teleport',where)end},
  deepMud={state=function()return {'barro=no'}end},ui={clear=function()note('clear')end}})
 StaticFindObject=function(path)
  if path:find('SpawningSystems',1,true) then return {RespawnPlayer=function()note('respawn')end} end
  return path
 end
 FindAllOf=function(class)return w.found[class] end
 FName=function(name)return name end
 DumpAllObjects=function()note('dump')end
 function w.has(text)for _,line in ipairs(w.logs)do if line:find(text,1,true) then return true end end return false end
 function w.did(text)for _,line in ipairs(w.asked)do if line==text then return true end end return false end
 function w.command(text)w.files['tests/no-such-request.txt']=text;w.d:poll(w.pc)end
 return w
end

do -- F8: everything a report needs, in one go.
 local w=scene()
 w.found.BP_DeepMudVolume_C={object('BP_DeepMudVolume_C /Game/Levels/Wilderness/Mud'),object('BP_DeepMudVolume_C /Game/Wilderness/Default__Mud'),object('BP_DeepMudVolume_C /Game/School')}
 w.d:track(w.first,w.second,{jump=true});w.second.at.Z=120;w.d:track(w.first,w.second,{grab=true});w.second.at.Z=0
 w.d:inspect()
 assert(w.did('mark cinematics') and w.did('mark events'),'the other logs are marked')
 for _,text in ipairs({'P1 controller=Controller P1 tick=true ignored=false','P1 pawn owner=Controller Mono alive=true',
  'Cooperativo activado | spawn=active','Control P1: tick=true','Control P2: adaptador nativo listo','Mandos: modo=2','Sombrero P2: preferencia bare',
  'Equipo P1: linterna=true','Equipo P2: linterna=false','TP F9 P2->P1 | F10 P1->P2 | listo','P1 BP_PlayerPawn_C Mono XYZ 0.00 0.00 0.00',
  'P2 BP_PlayerPawn_C P2 XYZ 300.00 0.00 0.00','P2 native input 1.000 0.000 0.000',
  'P2 trial peakZ=120.00 peakP1Z=0.00 frames=2 jumpFrames=1 grabFrames=1'})do assert(w.has(text),text) end
 assert(w.did('Escondite BP_DeepMudVolume_C BP_DeepMudVolume_C /Game/Levels/Wilderness/Mud') and #w.asked==5,'only the mud of the woods, and both players')
 assert(w.did('P1 visibilidad Visibility Mono') and w.did('P2 visibilidad Visibility P2'),'each player\'s visibility')
 assert(not w.has('Diagnostico de'),'without errors')
end

do -- F8 playing as Six, without P2, and without a game.
 local w=scene()
 w.state.playAsSix=true
 w.d:inspect()
 assert(w.has('sin control (sin Six en escena)') and w.has('Six P2 escalada: agarre=true trepando=true'),'Six is not in the scene')
 local six=object('Six',{Controller=object('Brain'),K2_GetComponentsByClass=function()return {object('A'),object('B')}end})
 w.six.ai={actor=six};w.logs={}
 w.d:inspect()
 assert(w.has('P2 la controla') and w.did('look Six') and w.did('sneak 2 0') and w.has('P2 pulsa agacharse=true')
  and w.has('habilidades de Six: saltar=true'),'Six\'s controller, components and abilities')
 w=scene();w.d.driver.pawn=nil;w.d:inspect()
 assert(w.has('P1 BP_PlayerPawn_C Mono XYZ') and not w.has('P2 BP_') and not w.has('Diagnostico de'),'without P2')
 w=scene();w.pc=nil;w.d.driver.pawn=nil;w.d:inspect()
 assert(w.has('P1 controller absent') and w.has('Mandos: modo=2'),'without a controller the report still comes out')
end

do -- Test commands: one word in a file, read once.
 local w=scene()
 w.d:poll(w.pc);assert(#w.asked==0 and #w.logs==0,'nothing to do')
 w.command('toggle');w.command('disable');w.command('tp21');w.command('checkpoint');w.command('restartinput');w.command('dump')
 for _,text in ipairs({'toggle','disable','teleport toP1','respawn','restart BP_PlayerPawn_C Mono','dump'})do assert(w.did(text),text) end
 w.command('hideui');assert(not w.state.menu and not w.state.showStatus and w.did('clear'))
 w.command('menu');assert(w.state.menu)
 w.state.enabled=false;w.asked={};w.command('checkpoint');w.command('no-such-command');w.command('')
 assert(#w.asked==0,'an unknown word does nothing')
end

do -- The Hunter: one line each time something changes, at most twice a second.
 local w=scene()
 local woods='BP_PlayerPawn_C /Game/Levels/Wilderness/PLVL_Wilderness'
 local function look(path)w.d:hiding(w.t,path or woods,w.first,w.second,'P2')end
 look('/Game/Levels/School/');assert(#w.logs==0,'only in the woods')
 look();assert(w.has('Escondite: P1 altura=40 escondido=false hierba=false alerta=false | P2 altura=40') and w.has('| barro=no'))
 w.first.height=20;w.t=1.2;look();assert(#w.logs==1,'not yet')
 w.t=1.6;look();assert(#w.logs==2 and w.has('P1 altura=20'));w.t=3;look();assert(#w.logs==2,'nothing changed')
 w.first.height=40;w.t=.1;look();assert(#w.logs==3,'the clock goes back after a load')
end

do -- The Thin Man: positions while Six is gone, playing as Six in the Pale City.
 local w=scene()
 local city,later='/Game/Levels/PaleCity/PLVL_PaleCIty.PLVL','/Game/Levels/Transmission/PLVL_Transmission.PLVL'
 w.found.BP_HeliosPlayerStart_C={object('Start One',{IsCurrentCheckpoint=function()return false end}),object('Level.Start_9',{IsCurrentCheckpoint=function()return true end})}
 local function walk(path)w.d:thinMan(w.t,path or city,w.first,w.second)end
 walk();assert(#w.logs==0,'only playing as Six')
 w.state.playAsSix=true;w.story=object('Six');walk();assert(#w.logs==0,'and once Six is gone')
 w.story=nil;walk();assert(w.has('punto de control Start_9') and w.has('P2 (300, 0, 0) distancia 300') and #w.logs==3)
 w.t=1.5;w.second.at.X=900;walk();assert(#w.logs==3,'once a second')
 w.t=2.1;walk();assert(#w.logs==4);w.t=3.5;w.second.at.X=950;walk();assert(#w.logs==4,'and only after moving')
 walk(later);assert(w.has('fin del registro de posiciones (Transmission)') and #w.logs==5);walk(later);assert(#w.logs==5,'it ends once')
end

for _,name in ipairs(GLOBALS)do _G[name]=before[name] end
print('PASS: diagnostics report, test commands, and the Hunter and Thin Man logs.')
