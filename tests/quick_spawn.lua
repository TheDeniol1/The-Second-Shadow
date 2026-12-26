-- Aparición rápida de P2 con las piezas reales (ciclo, adaptador, dueño del peón y
-- búsqueda de suelo) sobre un motor simulado, a 60 fotogramas por segundo.
local Spawn=require('coop_spawn')
local SpawnNative=require('spawn_native')
local Driver=require('mono_driver')
local Bridge=require('final_bridge')
local savedStatic,savedFind=StaticFindObject,FindAllOf
local dt=1/60

local function asset(name)return {valid=true,SequenceLength=2.6,GetFullName=function()return 'AnimSequence /Game/Characters/Player/Animations/'..name..'.'..name end}end
local sleeping,waking=asset('ANIM_Player_SleepingIdle'),asset('ANIM_Player_SleepingAwakening')

-- terrain: floorAt(world,x,y) devuelve la altura a la que descansa un Mono de pie.
local function scene(options)
 local w={now=0,logs={},restarts=0,destroyed=0,effects=0,level='Wilderness',option=options.quick,bump=options.bump,
  floor=options.floor or function()return 0 end,walls=options.walls or function()return false end}
 local function live(o)return o~=nil and o~=false and o.valid==true end
 local function same(a,b)return live(a)and live(b)and a==b end
 local world={valid=true}
 function w.log(s)w.logs[#w.logs+1]=string.format('%.3f %s',w.now,s)end
 function w.logged(text)
  local n=0
  for _,l in ipairs(w.logs)do if l:find(text,1,true)then n=n+1 end end
  return n
 end
 function w.mono(x,y,z)
  local p={valid=true,alive=true,at={X=x,Y=y,Z=z},world=world}
  p.IsAlive=function(self)return self.alive end
  p.GetWorld=function()return world end
  p.GetFullName=function()return 'BP_PlayerPawn_C /Game/Levels/'..w.level..'/PLVL_'..w.level..'.PLVL_'..w.level..':PersistentLevel.BP_PlayerPawn_C_1'end
  p.K2_GetActorLocation=function(self)return {X=self.at.X,Y=self.at.Y,Z=self.at.Z}end
  p.K2_GetActorRotation=function()return {Yaw=0}end
  p.K2_SetActorRotation=function()end
  p.K2_SetActorLocation=function(self,at)self.at={X=at.X,Y=at.Y,Z=at.Z};self.moves=(self.moves or 0)+1;return true end
  p.SetActorHiddenInGame=function(self,v)self.hidden=v end
  p.SetActorEnableCollision=function(self,v)self.collision=v end
  p.GetActorEnableCollision=function(self)return self.collision~=false end
  p.CapsuleComponent={valid=true,GetScaledCapsuleRadius=function()return 32 end,GetScaledCapsuleHalfHeight=function()return 63 end}
  p.CharacterMovement={valid=true,MovementMode=1,StopMovementImmediately=function()end,
   SetMovementMode=function(self,mode)self.MovementMode=mode end,
   K2_FindFloor=function(self,probe,floor)
    local height=w.floor(w,probe.X,probe.Y)
    if self.blind or not height then return end
    local distance=probe.Z-height
    floor.bBlockingHit=distance>=0 and distance<=60;floor.bWalkableFloor=floor.bBlockingHit
    floor.FloorDist=distance
   end}
  p.mAnimationControlComponent={valid=true,IsPlayingOverrideAnimation=function(self)return self.mCurrentAnimStateAsset~=nil end}
  p.mAnimationOverrideComponent={PlayAnimationSequenceOverride2=function(_,clip,_,loop)
    p.mAnimationControlComponent.mCurrentAnimStateAsset=clip
    p.clipEnds=not loop and w.now+clip.SequenceLength or nil
    w.log('P2 '..(loop and 'duerme' or 'se levanta'))
   end,StopAnimationSequenceOverride=function()p.mAnimationControlComponent.mCurrentAnimStateAsset=nil end}
  return p
 end
 w.pc={valid=true,Player={valid=true},PlayerCameraManager={valid=true,GetCameraRotation=function()return {Yaw=0}end},
  IsMoveInputIgnored=function()return false end}
 local second={valid=true,Player={valid=true}}
 w.second=second
 local function clear(mover,target,from,to)
  if mover==target then return true end
  if w.walls(w,from,to)then return false end
  -- Un bulto del terreno junto a P1 tapa el camino a ras de suelo, no por encima.
  if to and w.bump then return from.Z+(to.Z-from.Z)/4>=w.bump(w)end
  return true
 end
 local bridge=Bridge.new({live=live,same=same,clear=clear})
 local native
 local driver=Driver.new({live=live,same=same,sameWorld=function()return true end,
  prepare=function(pc,pawn,first)return native:prepareJoin(pc,pawn,first)end,
  existing=function()end,identity=function(pc)return pc.Player end,resolve=function()return second end,
  clock=function()return w.now end,isMono=function()return true end,
  configure=function()w.configured=(w.configured or 0)+1;return not (options.slowAnimator and w.configured%3~=0) end,
  create=function()second.Pawn=w.mono(0,0,900);return second end,
  restart=function()w.restarts=w.restarts+1;second.Pawn=w.mono(0,0,900);w.log('P2 creado')end,
  park=function(pc)if live(pc.Pawn)then pc.Pawn.valid=false;w.destroyed=w.destroyed+1 end;pc.Pawn=nil end,
  stop=function()end,rescue=function()end})
 w.driver=driver
 w.session={enabled=true,quickSpawn=w.option,playAsSix=options.six}
 native=SpawnNative.new({live=live,same=same,world=function(a,b)return live(a)and live(b)end,driver=driver,
  p1=function()return w.pc end,log=w.log,session=w.session,clock=function()return w.now end,
  landing=function(...)return bridge:destination(...)end,clear=clear,restartLocal=function()error('no dead births here')end,
  introEffect=function()w.effects=w.effects+1 end})
 w.native=native
 w.spawn=Spawn.new(native:api())
 StaticFindObject=function(path)
  if path:find('ANIM_Player_SleepingIdle.',1,true)then return sleeping end
  if path:find('ANIM_Player_SleepingAwakening.',1,true)then return waking end
 end
 FindAllOf=function()return nil end
 function w.primary(clip,z)
  local p=w.mono(0,0,z or 0)
  p.mAnimationControlComponent.mCurrentAnimStateAsset=clip
  w.pc.Pawn=p
  return p
 end
 function w.pose(clip)w.pc.Pawn.mAnimationControlComponent.mCurrentAnimStateAsset=clip end
 -- Avanza hasta que se cumpla la condición; devuelve los segundos que pasaron.
 function w.run(done,limit,intent)
  local start=w.now
  while w.now-start<(limit or 10)do
   if w.each then w.each(w)end
   local p2=driver.pawn
   if p2 and p2.clipEnds and w.now>=p2.clipEnds then p2.clipEnds=nil;p2.mAnimationControlComponent.mCurrentAnimStateAsset=nil end
   w.ready=w.spawn:update(w.pc.Pawn,true,false,intent and intent(w)or false,w.now)
   if done and done(w)then return w.now-start end
   w.now=w.now+dt
  end
  if done then error('timed out in phase '..w.spawn.phase..'\n'..table.concat(w.logs,'\n'))end
  return w.now-start
 end
 -- Primera entrada en la zona: P2 ya jugando.
 function w.join()
  w.primary();w.spawn:enable(false);w.run(function()return w.ready end)
 end
 function w.die(clip,z)
  w.spawn:invalidate(w.pc.Pawn);w.logs={};w.bornAt=w.now
  return w.primary(clip,z)
 end
 return w
end
local visible=function(w)return w.driver.pawn and not w.driver.pawn.hidden and w.spawn.phase~='waiting'end
local active=function(w)return w.ready end
-- P1 duerme 2,1 s, se levanta en 2,6 s y queda en pie, como en el Bosque.
local function forest(w)
 local t=w.now-w.bornAt
 w.pose(t<2.1 and sleeping or t<4.7 and waking or nil)
 w.pc.Pawn.at.Z=t<2.1 and 0 or t<4.7 and 21 or 0
end
-- El suelo irregular tapa todos los lados mientras P1 está tumbado a ras de suelo.
local function uneven()return 10 end

do -- Con la opción apagada, el mismo punto de control tarda lo que en los registros.
 local w=scene({quick=false,bump=uneven});w.bump=nil;w.join();w.bump=uneven
 w.die(sleeping);w.each=forest
 local shown=w.run(visible)
 assert(shown>2.1 and shown<2.7,'the normal wait still depends on P1 getting up: '..shown)
 assert(w.logged('por que espera')==1 and w.logged('camino tapado, por encima libre')==1,'the log says what blocks each side')
 local up=w.run(active,10,function()return true end)
 assert(shown+up>5,'the normal wake-up is unchanged: '..shown+up)
 assert(w.spawn.quick==false and w.driver.pawn.CharacterMovement.MovementMode==1,'nothing of the quick path runs')
end
do -- Aparición rápida en el mismo sitio.
 local w=scene({quick=true});w.join();w.bump=uneven
 assert(w.spawn.quick==false,'joining a zone keeps the normal wait')
 local restarts=w.restarts
 w.die(sleeping);w.each=forest
 local shown=w.run(visible)
 assert(shown<.2,'P2 is there while the screen is still loading: '..shown)
 assert(w.spawn.phase=='sleeping' and w.driver.pawn.at.X==0 and w.driver.pawn.at.Y==100 and w.driver.pawn.at.Z==4,'asleep beside P1 on checked ground')
 local rises=shown+w.run(function()return w.spawn.phase=='waking'end)
 assert(rises>=2.1 and rises<2.2,'P2 gets up with P1 without pressing anything: '..rises)
 local ready=rises+w.run(active)
 assert(ready<4.9,'P2 has control when P1 does: '..ready)
 assert(w.restarts==restarts+1 and w.driver.pawn.CharacterMovement.MovementMode==1 and w.effects==0,'one pawn, on its feet, no effects')
 assert(w.logged('Reaparicion P2 a partir')==1,'the pose is worked out once')
 -- Otra muerte, y P2 se levanta antes con su tecla.
 w.die(sleeping)
 local early=w.run(function()return w.spawn.phase=='waking'end,10,function()return true end)
 assert(early>=.2 and early<.45,'P2 can still get up first with a key: '..early)
end
do -- Punto de control de pie: P2 aparece de pie y con control casi a la vez.
 local w=scene({quick=true});w.join()
 w.die(nil)
 local ready=w.run(active)
 assert(ready<1 and w.logged('P2 duerme')==0,'a standing checkpoint does not invent a nap: '..ready)
 local slow=scene({quick=false});slow.join();slow.die(nil)
 assert(slow.run(active)>3,'the old path waits three seconds for a checkpoint actor')
end
do -- El suelo todavía no está: P2 espera sujeto, no cae y no se levanta hasta tenerlo.
 local w=scene({quick=true});w.join()
 w.floor=function(s)return s.now-s.bornAt>1 and 0 or nil end
 w.die(sleeping);w.each=forest
 assert(w.run(visible)<.2 and w.driver.pawn.CharacterMovement.MovementMode==0,'P2 waits beside P1 without gravity')
 assert(not w.spawn.api.settled(w.pc.Pawn,w.now),'no control without ground')
 local rises=w.run(function()return w.spawn.phase=='waking'end)
 assert(rises<2.2 and w.driver.pawn.CharacterMovement.MovementMode==1 and w.driver.pawn.at.Z==4,'ground arrives before P1 gets up: P2 is not late')
 assert(w.logged('suelo P1 no, suelo P2 no, hueco libre')==1 and w.logged('suelo encontrado tras')==1 and w.effects==0,'the log tells how long the ground took')
end
do -- El suelo no llega: P2 no se levanta nunca en el vacío y P1 recibe el aviso.
 local w=scene({quick=true});w.join()
 w.floor=function(s)return s.pc.Pawn.at.X>500 and 0 or nil end
 w.die(sleeping);w.each=forest
 w.run(nil,6,function()return true end)
 assert(w.spawn.phase=='sleeping' and w.driver.pawn.CharacterMovement.MovementMode==0,'still held after six seconds')
 assert(w.spawn:status()=='P1: busca suelo libre para el jugador 2','P1 is told to look for ground')
 assert(w.driver.pawn.hidden==true,'P2 does not float in sight once P1 is up')
 w.each=function(s)s.pose(nil);s.pc.Pawn.at={X=600,Y=0,Z=0}end
 w.run(active)
 assert(w.driver.pawn.at.X==600 and w.effects==1 and not w.driver.pawn.hidden and w.driver.pawn.collision,'P2 joins P1 on the first good ground, with the TV effect')
end
do -- P1 no puede medir el suelo (cápsula sin colisión): lo mide P2.
 local w=scene({quick=true});w.join()
 w.die(sleeping).CharacterMovement.blind=true;w.each=forest
 w.run(visible)
 assert(w.driver.pawn.CharacterMovement.MovementMode==1 and w.logged('esperando suelo libre')==0,'P2 measures the ground itself')
end
do -- Paredes alrededor: P2 no aparece dentro ni al otro lado, espera oculto como siempre.
 local w=scene({quick=true});w.join()
 w.walls=function(s,from,to)return to~=nil and s.now-s.bornAt<1 end
 w.die(sleeping);w.each=forest
 w.run(nil,.8)
 assert(w.spawn.phase=='waiting' and w.second.Pawn.hidden and w.spawn:status()=='P1: busca suelo libre para el jugador 2','no room keeps P2 hidden')
 w.run(visible)
 assert(w.driver.pawn.collision==true and w.driver.pawn.at.Y==100,'P2 shows up as soon as there is room')
 w.run(active)
end
do -- El adaptador de animación de P2 puede tardar unos fotogramas: no se recoloca ni se oculta.
 local w=scene({quick=true,slowAnimator=true});w.join()
 w.die(sleeping);w.each=forest
 assert(w.run(visible)<.25 and w.driver.pawn.moves==1,'an unfinished animator keeps the same place')
end
do -- La comprobación falla dormido (la cápsula cambia): una recolocación y sigue.
 local w=scene({quick=true});w.join()
 w.die(sleeping);w.each=forest
 w.run(visible)
 w.each=function(s)forest(s);if s.spawn.phase=='sleeping' then s.driver.pawn.CharacterMovement.blind=true end end
 local rises=w.run(function()return w.spawn.phase=='waking'end)
 assert(rises<2.4 and w.logged('se busca otro')==1,'a failed check never leaves P2 asleep forever: '..rises)
end
do -- Otra zona, partida nueva y Jugar como Six mantienen la espera normal.
 local w=scene({quick=true});w.join()
 w.spawn:invalidate(w.pc.Pawn);w.level='School';w.primary(sleeping)
 w.run(visible);assert(w.spawn.quick==false,'another zone waits as before')
 w.run(active,10,function()return true end)
 w.die(sleeping);w.run(visible);assert(w.spawn.quick==true,'the next checkpoint in that zone is quick')
 w.run(active,10,function()return true end)
 w.spawn:rearm();w.primary(sleeping)
 w.run(nil,.05);assert(w.spawn.quick==false,'a game loaded from the main menu waits as before')
 local six=scene({quick=true,six=true});six.join();six.die(sleeping);six.run(visible)
 assert(six.spawn.quick==false,'Six mode is untouched')
end
do -- Cambiar la opción vale para la siguiente reaparición.
 local w=scene({quick=true});w.join()
 w.session.quickSpawn=false
 w.die(sleeping);w.run(visible);assert(w.spawn.quick==false,'switched off in the menu')
 w.run(active,10,function()return true end)
 w.session.quickSpawn=true
 w.die(sleeping);w.run(visible);assert(w.spawn.quick==true,'and on again')
end
do -- Desactivar el cooperativo con P2 sujeto no deja nada a medias.
 local w=scene({quick=true});w.join()
 w.floor=function()return nil end
 w.die(sleeping);w.run(visible)
 local body=w.driver.pawn
 w.spawn:disable()
 assert(body.CharacterMovement.MovementMode==1 and w.native.held==nil and w.native.joinAttempt==nil,'P2 is let go')
end
StaticFindObject,FindAllOf=savedStatic,savedFind
print('PASS: quick P2 respawn beside P1, shared wake-up, held without ground, walls, zone changes and Six mode.')
