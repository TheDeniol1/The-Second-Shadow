-- What coop_lift needs from the game: what each player stands on, which of it is
-- an elevator, and how to stop it and let it go.
local N={}

function N.new(c)
 local live,same,six=c.live,c.same,c.six
 local pawnClass
 local api={log=c.log,sequences=c.sequences}

 -- The game only answers this on the movement component, not on the pawn.
 function api.base(pawn)
  local ok,base=pcall(function()return pawn.CharacterMovement:GetMovementBase()end)
  if ok and live(base)then return base end
 end

 function api.key(object)return object:GetAddress()end

 function api.at(component)
  return live(component)and component:K2_GetComponentLocation()or nil
 end

 function api.place(pawn)return pawn:K2_GetActorLocation()end

 function api.physics(component)
  local ok,on=pcall(function()return component:IsSimulatingPhysics(FName('None'))end)
  return ok and on==true
 end

 function api.pawnFloor(component)
  pawnClass=live(pawnClass)and pawnClass or StaticFindObject('/Script/Engine.Pawn')
  local owner=component:GetOwner()
  return not live(owner)or (live(pawnClass)and owner:IsA(pawnClass))
 end

 function api.name(object)
  if not live(object)then return '-'end
  local owner=object:GetOwner()
  return live(owner)and owner:GetFullName()or object:GetFullName()
 end

 -- 'car' and the elevator actor under these feet, or 'floor' for any other
 -- movable floor of an elevator sublevel.
 function api.elevator(component)
  if component.Mobility==0 then return end
  local owner=component:GetOwner()
  local actor=owner
  for _=1,4 do
   if not live(actor)then break end
   local class,name=actor:GetFullName():match('^(%S+).-([^%.:]+)$')
   if class and not class:find('^LVL_')and (class..' '..name):lower():find('elevator',1,true)then return 'car',actor end
   actor=actor:GetAttachParentActor()
  end
  if live(owner)and owner:GetFullName():lower():find('elevator',1,true)then return 'floor'end
 end

 function api.parts(actor)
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
 end

 -- The part's actor and the actors it hangs from stop ticking their timelines.
 function api.freeze(component)
  local list,actor={},component:GetOwner()
  while live(actor)and #list<4 do
   list[#list+1]={actor=actor,dilation=actor.CustomTimeDilation}
   actor.CustomTimeDilation=0
   actor=actor:GetAttachParentActor()
  end
  return #list>0 and list or nil
 end

 -- Some elevators are moved by the timelines of their level's own script.
 function api.freezeLevel(component,list)
  local script=component:GetOwner():GetOuter().LevelScriptActor
  if not live(script)then return false end
  list[#list+1]={actor=script,dilation=script.CustomTimeDilation}
  script.CustomTimeDilation=0
  return true
 end

 function api.unfreeze(list)
  for _,entry in ipairs(list or {})do
   if live(entry.actor)then entry.actor.CustomTimeDilation=entry.dilation or 1 end
  end
 end

 function api.pause(actor)
  local player=live(actor)and actor.SequencePlayer
  if live(player)and player:IsPlaying()then player:Pause();return true end
 end

 function api.resume(actor)
  local player=live(actor)and actor.SequencePlayer
  if live(player)and player:IsPaused()then player:Play()end
 end

 -- In the air, in a scene or without input: whoever is busy is not waiting.
 function api.busy(first,second)
  for _,pawn in ipairs({first,second})do
   local control,controller=pawn.mAnimationControlComponent,pawn.Controller
   if pawn.CharacterMovement.MovementMode~=1 or (live(controller)and controller:IsMoveInputIgnored())
    or (live(control)and control:IsPlayingOverrideAnimation())then return true end
  end
  return false
 end

 -- Six goes back to where she stood before boarding, and her AI leads her for a while.
 function api.coax(pawn,at,seconds,now)
  if not same(pawn,six:actor())then return false end
  pawn.CharacterMovement:StopMovementImmediately()
  if pawn:K2_SetActorLocation({X=at.X,Y=at.Y,Z=at.Z+2},false,{},true)==false then return false end
  return six:lend(seconds,'vuelve a entrar en el elevador',now)
 end

 return api
end

return N
