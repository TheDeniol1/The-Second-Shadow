local Six=require('six_control')
local function live(o)return type(o)=='table' and not o.invalid end
local function same(a,b)return live(a) and a==b end
local world={}
local function component(enabled)
 return {tick=enabled,IsComponentTickEnabled=function(self)return self.tick end,
  SetComponentTickEnabled=function(self,value)self.tick=value end}
end
local function pawn(x)
 local p={world=world,position={X=x,Y=0,Z=10},bHidden=false,collision=true,alive=true}
 function p:IsAlive()return self.alive end
 function p:K2_GetActorLocation()return self.position end
 function p:K2_SetActorLocation(at)self.position=at end
 function p:SetActorHiddenInGame(value)self.bHidden=value end
 function p:SetActorEnableCollision(value)self.collision=value end
 function p:GetActorEnableCollision()return self.collision end
 function p:GetPlayerPickupInterface()return self.pickup end
 function p:GetFullName()return 'Pawn test' end
 p.CharacterMovement={MovementMode=1,StopMovementImmediately=function()end,
  SetMovementMode=function(self,value)self.MovementMode=value end}
 return p
end
local function connect(actor)
 local orders={GetFullName=function()return 'OrdersAnalyzer test'end,mQueuedScriptedOrders={}}
 local pattern={GetFullName=function()return 'ProcessScriptedOrdersPattern test'end}
 local brain=component(true)
 brain.mAllowEventDriven=true
 brain.mPatternLoadouts={{mPatterns={pattern},mAnalyzers={orders},
  GetFullName=function()return 'OrdersAILoadout_C test'end}}
 local navigator=component(false)
 function navigator:Stop()self.stops=(self.stops or 0)+1 end
 local a={mPawnSelf=actor,mFlowControl={},held={},speed=.5}
 function a:BlueprintStartAction(name)self.held[name]=true end
 function a:BlueprintHoldAction(name)assert(self.held[name])end
 function a:BlueprintStopAction(name)self.held[name]=nil end
 function a:ClearMoveInput()self.move=nil end
 function a:SetMoveInput(direction)self.move=direction end
 function a:SetRawMoveInput(direction)self.raw=direction end
 function a:GetMoveSpeedRate()return self.speed end
 function a:SetMoveSpeedRate(speed)self.speed=speed end
 actor.PlaypalOutOfBoundsManager=component(true)
 actor.mAnimationControlComponent={IsPlayingOverrideAnimation=function()return false end}
 actor.Controller={Pawn=actor,mBrain=brain,mNavigator=navigator,mBodyAnimator=a,
  IsMoveInputIgnored=function()return false end}
 return brain,navigator,a,orders,pattern
end
local proxy,story=pawn(1),pawn(12)
local second={Pawn=proxy,world=world,Player={ControllerId=1}}
local pc={Pawn=pawn(0),world=world}
proxy.Controller=second
local brain,navigator,animator,orders,pattern=connect(story)
local canon=story
local parkCount=0
local crouchAmount
local rescueOwnsAnimation=false
local six=Six.new({live=live,same=same,world=function(a,b)return a.world==b.world end,
 key=function(name)return name end,log=function()end,storyPawn=function()return canon end,
 ownsAssist=function(actor)return actor==canon and rescueOwnsAnimation end,
 crouch=function(a,held)
  assert(a.mPawnSelf==canon,'crouch belongs to the story pawn')
  crouchAmount=held and 1 or 0
 end,
 park=function()parkCount=parkCount+1 end})
assert(six:sync(second,proxy,pc,false,false,true)==story)
assert(story.Controller.mBrain==brain and not story.bHidden and story.collision and story:IsAlive())
assert(proxy.bHidden and not proxy.collision and proxy.CharacterMovement.MovementMode==0 and parkCount==1)
assert(proxy.position==story.position and animator.speed==1 and not brain.tick and not brain.mAllowEventDriven and not story.PlaypalOutOfBoundsManager.tick)
local direction={X=0,Y=1,Z=0}
six:update(direction,{x=1,y=0,jump=true,grab=true,sneak=true,sprint=true,use=true})
assert(animator.move==direction and animator.raw.X==0 and animator.raw.Y==1)
assert(animator.held.Jump and animator.held.Grab and animator.held.Sprint and crouchAmount==1)
assert(not animator.held.Sneak,'Six crouches through the float input')
six:update(direction,{x=1,y=0,sneak=false})
assert(crouchAmount==0,'releasing the button clears the input')
local dropped=false
local weapon={GetOwner=function()return {GetFullName=function()return 'BP_ItemWeapon_C h.BP_ItemWeapon2' end}end,
 GetHolderIfHeld=function()return canon end,ForceDrop=function(_,thrown)assert(thrown==false,'ForceDrop takes isThrown');dropped=true end,TryThrow=function()error('weapons are not thrown')end}
canon.pickup={GetCurrentlyHeldPickup=function()return weapon end}
assert(six:noticeText()==nil,'no refusal before trying a weapon')
six:update(direction,{x=1,y=0,use=false})
six:update(direction,{x=1,y=0,use=true})
assert(dropped and six:noticeText()==Six.refusal,'the story Six drops a weapon on use and says she refuses')
canon.pickup=nil
six:update(direction,{x=1,y=0,sneak=true})
six:sync(second,proxy,pc,true,false,true)
assert(not next(animator.held) and crouchAmount==0 and not animator.move and not brain.tick,
 'pause clears player input and keeps AI parked')
orders.mQueuedScriptedOrders={{}}
six:sync(second,proxy,pc,false,false,true)
assert(animator.speed==.5 and brain.tick and brain.mAllowEventDriven and not navigator.tick and story.PlaypalOutOfBoundsManager.tick)
assert(proxy.bHidden and not six.ai,'a story order must not reveal the spare pawn')
orders.mQueuedScriptedOrders={}
pattern.mOrderBeingProcessed={}
six:sync(second,proxy,pc,false,false,true)
assert(not six.ai,'an order already dequeued continues to own movement')
pattern.mOrderBeingProcessed=nil
story.bHidden=true
six:sync(second,proxy,pc,false,true,true)
assert(proxy.bHidden and not six.ai,'hidden cinematic Six must not cause Dark Six to pop in')
story.bHidden=false
six:sync(second,proxy,pc,false,false,true)
assert(six.ai and not brain.tick and navigator.stops==2 and parkCount==1)
local playingOverride=story.mAnimationControlComponent.IsPlayingOverrideAnimation
story.mAnimationControlComponent.IsPlayingOverrideAnimation=function()return true end
rescueOwnsAnimation=true
six:sync(second,proxy,pc,false,false,true)
assert(six.ai and not brain.tick,'Six keeps local control through a rescue pose or native climb')
rescueOwnsAnimation=false
six:sync(second,proxy,pc,false,false,true)
assert(not six.ai and brain.tick,'an unrelated animation still belongs to the game')
story.mAnimationControlComponent.IsPlayingOverrideAnimation=playingOverride
six:sync(second,proxy,pc,false,false,true)
local lift={GetFullName=function()return 'AnimSequence /Game/ANIM_Player_CoOp_WindowLong' end}
pc.Pawn.mAnimationControlComponent={mCurrentAnimStateAsset=lift,IsPlayingOverrideAnimation=function()return true end}
six:sync(second,proxy,pc,false,false,true)
assert(not six.ai and brain.tick and proxy.bHidden,'give the native partner control during a paired scene')
pc.Pawn.mAnimationControlComponent=nil
six:sync(second,proxy,pc,false,false,true)
canon=nil
assert(not six:sync(second,proxy,pc,false,false,true))
assert(not proxy.bHidden and proxy.collision and proxy.CharacterMovement.MovementMode==3)
assert(brain.tick and brain.mAllowEventDriven and not navigator.tick and story.PlaypalOutOfBoundsManager.tick)

canon=pawn(27)
local nextBrain=connect(canon)
assert(six:sync(second,proxy,pc,false,false,true)==canon and proxy.position==canon.position)
canon.world={}
local lookup=six.c.storyPawn
six.c.storyPawn=function()return nil end -- Canonical lookup excludes the previous world.
assert(not six:sync(second,proxy,pc,false,false,true))
assert(nextBrain.tick and not proxy.bHidden,'world travel releases the old actor and restores the proxy')
six.c.storyPawn=lookup
canon=story
second.Player.ControllerId=0
assert(not six:sync(second,proxy,pc,false,false,true))
assert(brain.tick and not proxy.bHidden,'a reused P1 controller cannot become an input owner')
do
 -- Red de seguridad: una orden de la historia que no termina no deja a P2 sin Six.
 local proxy2,story2=pawn(1),pawn(12)
 local second2={Pawn=proxy2,world=world,Player={ControllerId=1}}
 proxy2.Controller=second2
 local first2={Pawn=pawn(0),world=world}
 local brain2,_,animator2,orders2=connect(story2)
 local logs={}
 local guard=Six.new({live=live,same=same,world=function(a,b)return a.world==b.world end,
  key=function(name)return name end,log=function(s)logs[#logs+1]=s end,storyPawn=function()return story2 end,
  crouch=function()end,park=function()end})
 local lookinator={stops=0,StopLooking=function(self)self.stops=self.stops+1 end}
 story2.Controller.mLookinator=lookinator
 orders2.mQueuedScriptedOrders={{}}
 guard:sync(second2,proxy2,first2,false,false,true,true,0)
 assert(lookinator.stops==0,'the AI keeps looking while it owns Six')
 guard:sync(second2,proxy2,first2,false,false,true,true,Six.rescueAfter-1)
 assert(not guard.ai,'a story order keeps Six for a while')
 guard:sync(second2,proxy2,first2,false,true,true,true,Six.rescueAfter+1)
 assert(not guard.ai,'never during a scene')
 guard:sync(second2,proxy2,first2,false,false,true,true,Six.rescueAfter+2)
 guard:sync(second2,proxy2,first2,false,false,true,true,2*Six.rescueAfter+3)
 assert(guard.ai and not brain2.tick,'P2 takes Six back after trying to move through a stuck order')
 assert(lookinator.stops==1,'the frozen AI gaze is released when P2 takes Six')
 guard:sync(second2,proxy2,first2,false,false,true,false,2*Six.rescueAfter+4)
 assert(guard.ai,'a short pause keeps control')
 guard:sync(second2,proxy2,first2,false,false,true,false,2*Six.rescueAfter+3+Six.idleReturn+.1)
 assert(not guard.ai and brain2.tick,'when P2 lets go the order returns to the story')
 -- Six hipnotizada por la tele: la orden que sigue (el secuestro) no se interrumpe.
 local control2=story2.mAnimationControlComponent
 local tvAsset={GetFullName=function()return 'AnimSequence /Game/Characters/Six/Animations/ANIM_Six_TVEvent_ExitHallwayPaleCity'end}
 control2.IsPlayingOverrideAnimation=function()return true end
 control2.mCurrentAnimStateAsset=tvAsset
 orders2.mQueuedScriptedOrders={}
 local t0=30
 guard:sync(second2,proxy2,first2,false,false,true,true,t0)
 assert(guard.entranced and not guard.ai,'the TV event entrances Six')
 control2.IsPlayingOverrideAnimation=function()return false end
 control2.mCurrentAnimStateAsset=nil
 orders2.mQueuedScriptedOrders={{}}
 guard:sync(second2,proxy2,first2,false,false,true,true,t0+1)
 guard:sync(second2,proxy2,first2,false,false,true,true,t0+1+2*Six.rescueAfter)
 assert(guard.entranced and not guard.ai,'the safety net never takes an entranced Six from her story order')
 orders2.mQueuedScriptedOrders={}
 guard:sync(second2,proxy2,first2,false,false,true,true,t0+2+2*Six.rescueAfter)
 guard:sync(second2,proxy2,first2,false,false,true,true,t0+3+2*Six.rescueAfter+Six.entrancedClear)
 assert(not guard.entranced and guard.ai,'once the order ends P2 keeps Six as usual')
 orders2.mQueuedScriptedOrders={}
 -- Escaleras: P2 empuja sin avanzar con P1 encima; la IA de Six la lleva.
 first2.Pawn.position={X=100,Y=0,Z=10+Six.climbHeight+80}
 local t=50
 guard:sync(second2,proxy2,first2,false,false,true,true,t)
 assert(guard.ai)
 guard:update({X=1,Y=0,Z=0},{x=0,y=1},t)
 guard:update({X=1,Y=0,Z=0},{x=0,y=1},t+Six.climbAfter-.1)
 assert(guard.ai,'a short push is not a stuck climb')
 guard:update({X=1,Y=0,Z=0},{x=0,y=1},t+Six.climbAfter+.1)
 assert(not guard.ai and brain2.tick,'a stuck climb hands Six to her AI')
 guard:sync(second2,proxy2,first2,false,false,true,true,t+3)
 assert(not guard.ai,'the AI keeps Six while she climbs')
 story2.position={X=90,Y=0,Z=first2.Pawn.position.Z-20}
 guard:sync(second2,proxy2,first2,false,false,true,true,t+4)
 assert(guard.ai,'control returns once Six reaches P1')
 assert(logs[#logs]:find('junto a P1',1,true) or logs[#logs-1]:find('junto a P1',1,true))
 -- Sin P1 encima no hay ayuda: empujar contra una pared es cosa de P2.
 first2.Pawn.position={X=100,Y=0,Z=story2.position.Z}
 guard:update({X=1,Y=0,Z=0},{x=0,y=1},t+10)
 guard:update({X=1,Y=0,Z=0},{x=0,y=1},t+20)
 assert(guard.ai,'no AI help on flat ground')
 -- Salto mantenido: la acción se suelta sola tras el pulso y no se repite.
 local a2=guard.ai.animator
 guard:update({X=0,Y=0,Z=0},{x=0,y=0,jump=true},t+30)
 assert(a2.held.Jump,'jump starts on press')
 guard:update({X=0,Y=0,Z=0},{x=0,y=0,jump=true},t+30.3)
 assert(not a2.held.Jump,'a held jump is released after its pulse')
 guard:update({X=0,Y=0,Z=0},{x=0,y=0,jump=true},t+31)
 assert(not a2.held.Jump,'holding does not jump again')
 guard:update({X=0,Y=0,Z=0},{x=0,y=0,jump=false},t+31.1)
 guard:update({X=0,Y=0,Z=0},{x=0,y=0,jump=true},t+31.2)
 assert(a2.held.Jump,'releasing and pressing jumps again')
 guard:update({X=0,Y=0,Z=0},{x=0,y=0,jump=false},t+31.3)
 -- Prestada a su IA unos segundos (elevadores): P2 la recupera después, y una escena lo corta.
 assert(guard:lend(8,'vuelve a entrar en el elevador',t+32))
 guard:sync(second2,proxy2,first2,false,false,true,true,t+32.1)
 assert(not guard.ai and brain2.tick and guard.reason=='vuelve a entrar en el elevador','her AI leads Six for a while')
 orders2.mQueuedScriptedOrders={{}}
 guard:sync(second2,proxy2,first2,false,false,true,true,t+36)
 assert(not guard.ai and guard.ordered and guard.reason=='orden de la historia','a story order keeps its own name')
 orders2.mQueuedScriptedOrders={}
 guard:sync(second2,proxy2,first2,false,false,true,true,t+40.1)
 assert(guard.ai and not guard.assist and not guard.ordered,'and P2 gets her back')
 guard:lend(8,'vuelve a entrar en el elevador',t+40.2)
 guard:sync(second2,proxy2,first2,false,true,true,true,t+40.3)
 guard:sync(second2,proxy2,first2,false,false,true,true,t+40.4)
 assert(guard.ai,'a scene ends the loan')
 -- Caída al vacío: Six vuelve junto a P1.
 first2.Pawn.position={X=100,Y=0,Z=10}
 story2.position={X=100,Y=0,Z=10}
 story2.CharacterMovement.MovementMode=3
 assert(not guard:fell(t+40.5),'a fall starts')
 story2.position={X=100,Y=0,Z=10-Six.dropDepth-10}
 assert(not guard:fell(t+40.7),'a deep fall starts the count')
 story2.CharacterMovement.MovementMode=1
 assert(not guard:fell(t+40.7+Six.fallTime-.1),'landing does not forget the fall')
 assert(guard:fell(t+40.7+Six.fallTime+.1),'landing far below after a deep fall brings Six back')
 guard:landed(false,t+40.7+Six.fallTime+.1)
 assert(not guard:fell(t+40.7+Six.fallTime+.2),'a refused move waits before retrying')
 guard:landed(true,t+43)
 story2.position={X=100,Y=0,Z=10}
 guard:fell(t+44)
 -- Una caída corta (saltar un escalón) no cuenta, aunque luego baje por una escalera.
 story2.CharacterMovement.MovementMode=3
 guard:fell(t+45)
 story2.position={X=100,Y=0,Z=-100}
 guard:fell(t+45.2)
 story2.CharacterMovement.MovementMode=1
 guard:fell(t+45.3)
 story2.position={X=100,Y=0,Z=-800}
 assert(not guard:fell(t+46) and not guard:fell(t+50),'walking down after a short drop is not lost')
 story2.position={X=100,Y=0,Z=10-Six.lostDepth-10}
 assert(not guard:fell(t+70) and guard:fell(t+70+Six.lostTime+.1),'standing far below P1 for a while is lost')
 story2.CharacterMovement.MovementMode=1
end
-- Secuestro: Six desaparece tras la tele y queda marcada como llevada por la historia.
do
 local proxy3,story3=pawn(1),pawn(12)
 local second3={Pawn=proxy3,world=world,Player={ControllerId=1}}
 local pc3={Pawn=pawn(0),world=world}
 proxy3.Controller=second3
 connect(story3)
 local taken=Six.new({live=live,same=same,world=function(a,b)return a.world==b.world end,
  key=function(name)return name end,log=function()end,storyPawn=function()return story3 end,park=function()end})
 assert(taken:sync(second3,proxy3,pc3,false,false,true)==story3 and not taken.taken,'visible Six is not taken')
 taken.entranced=os.clock()
 story3.bHidden=true
 taken:sync(second3,proxy3,pc3,false,false,true)
 assert(taken.taken and not taken:actor(),'Six hidden right after the TV trance is a kidnapping')
 story3.bHidden=false
 taken:sync(second3,proxy3,pc3,false,false,true)
 assert(not taken.taken,'Six back in the game clears the kidnapping')
 story3.bHidden=true
 taken:sync(second3,proxy3,pc3,false,false,true)
 assert(not taken.taken,'Six hidden without the TV trance is not a kidnapping')
end
print('PASS: story Six is the only active body, with reversible controls, story orders, pause, and Dark Six handoff.')

