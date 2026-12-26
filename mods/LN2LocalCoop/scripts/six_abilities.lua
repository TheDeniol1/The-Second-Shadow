-- Lo que el juego le deja hacer a Six (saltar, agacharse...) alrededor de un agarre.
-- Al tirar de un asa, el juego le pone a quien la sujeta una restricción que
-- quita saltar y agacharse, y se la quita al soltar. En la trampilla cooperativa
-- del callejón de la Escuela (PP_PullOpenVentCo-op, un asa por jugador), si Six y
-- P1 sujetan la misma asa, al abrirse solo se libera a P1 y Six se queda con ella.
-- 1. Un asa de un objeto cooperativo que ya sujeta P1 no la puede sujetar Six.
-- 2. Si aun así Six suelta un asa y sigue sin saltar o sin agacharse, se le quita
--    la restricción de ese agarre.
local Abilities={};Abilities.__index=Abilities

Abilities.notice='Esa asa ya la tiene P1: agarra la otra'
Abilities.settle=1.5 -- segundos sueltos antes de dar la restricción por olvidada
Abilities.every=.1
Abilities.retry=1
Abilities.refusals=2 -- después se deja pasar, para no bloquear el avance
Abilities.forget=20
local noticeTime=3
local dragClass='/Script/Helios.PlayerDragInterface'
local fromGround,crouching,sprinting,moving=2,2,0,1 -- EAbilitySetJump y EAbilitySetLocomotion
local grabbers={'PlayerDragInterface','PlayerLeverGrabInterface','PlayerEntityGrabInterface',
 'PlayerHangableInterface','PlayerHandholdingInterface','PlayerPickupInterface'}

function Abilities.new(c)
 return setmetatable({c=c,drags={},refused={}},Abilities)
end

function Abilities:part(pawn,path)
 local c=self.c
 local class=StaticFindObject(path)
 if not (c.live(pawn) and c.live(class)) then return end
 local part=pawn:GetComponentByClass(class)
 return c.live(part) and part or nil
end

function Abilities:drag(pawn,who)
 local c=self.c
 local known=self.drags[who]
 if known and c.same(known.pawn,pawn) then
  if not known.part then return end
  if c.live(known.part) then return known.part end
 end
 local part=self:part(pawn,dragClass)
 self.drags[who]={pawn=pawn,part=part}
 return part
end

-- EGrabbingStates: 1 a 3 mientras se acerca al asa y la sujeta.
local function gripping(drag)
 local state=drag.mGrabbingState
 return type(state)=='number' and state>=1 and state<=3
end

local function cooperative(actor)
 local class,name=actor:GetFullName():match('^(%S+).-([^%.]+)$')
 for _,text in ipairs({class or '',name or ''}) do
  if text:find('[Cc]o[%-_]?[Oo]p') and not text:find('[Ss]coop') then return true end
 end
 return false
end

-- El asa de un objeto cooperativo que Six y P1 sujetan a la vez, si la hay.
function Abilities:shared(six,primary)
 local c=self.c
 local mine=self:drag(six,'six')
 local helper=mine and mine.mGrabbedGrabHelper
 if not c.live(helper) or not gripping(mine) then return end
 local theirs=self:drag(primary,'p1')
 if not theirs or not c.same(theirs.mGrabbedGrabHelper,helper) or not gripping(theirs) then return end
 local owner=helper:GetOwner()
 if c.live(owner) and cooperative(owner) then return helper:GetFullName() end
end

-- La entrada de P2 para Six: sin el agarre mientras siga pulsado sobre el asa de P1.
function Abilities:grip(six,primary,input,now)
 if not input.grab then self.holding=nil;return input end
 if not self.holding then
  local name=self:shared(six,primary)
  if not name then return input end
  local seen=self.refused[name]
  if not seen or now<seen.at or now-seen.at>Abilities.forget then seen={times=0};self.refused[name]=seen end
  seen.at=now
  if seen.times>=Abilities.refusals then
   if not seen.allowed then
    seen.allowed=true
    self.c.log('Jugar como Six: Six insiste en el asa de P1; se le deja sujetarla ('..name..')')
   end
   return input
  end
  seen.times=seen.times+1
  self.holding,self.noticeAt=true,os.clock()
  if self.pull then self.pull.drag=true end
  self.c.log('Jugar como Six: Six suelta el asa que ya sujeta P1 ('..name..')')
 end
 local copy={}
 for key,value in pairs(input) do copy[key]=value end
 copy.grab=false
 return copy
end

function Abilities:noticeText()
 local at,now=self.noticeAt,os.clock()
 if at and now>=at and now-at<noticeTime then return Abilities.notice end
end

local function allowed(flow)
 return {jump=flow:IsJumpAbilityActive(fromGround),crouch=flow:IsLocomotionAbilityActive(crouching)}
end

local function missing(base,now)
 local names={}
 if base.jump and not now.jump then names[#names+1]='saltar' end
 if base.crouch and not now.crouch then names[#names+1]='agacharse' end
 return #names>0 and table.concat(names,' ni ') or nil
end

-- De pie, sin animación del juego y sin nada en las manos: aquí debería poder todo.
function Abilities:idle(six)
 local c=self.c
 local movement,control=six.CharacterMovement,six.mAnimationControlComponent
 if not c.live(movement) or (movement.MovementMode~=1 and movement.MovementMode~=2) then return false end
 if c.live(control) and control:IsPlayingOverrideAnimation() then return false end
 local pickup=six:GetPlayerPickupInterface()
 return not (c.live(pickup) and c.live(pickup:GetCurrentlyHeldPickup()))
end

function Abilities:free(six,flow,lost)
 local c=self.c
 local drag=self:drag(six,'six')
 if not drag then return end
 local state=drag.mGrabbingState
 c.log('Jugar como Six: tras soltar el asa Six no puede '..lost..'; se le quita la restricción del agarre (estado '..tostring(state)..')')
 if type(state)=='number' and state~=0 then drag:ReleaseGrab(0) end
 flow:RemoveAbilitySetOverride(drag.mGrabbingAbilitySetOverride,drag)
end

function Abilities:watch(ai,grab,now)
 local c=self.c
 local six,flow=ai.actor,ai.animator.mFlowControl
 local grip=self.pull
 if grip and not c.same(grip.six,six) then grip=nil;self.pull=nil end
 if grab then
  if not grip then
   if not c.live(flow) then return end
   grip={six=six,base=allowed(flow)};self.pull=grip
  end
  grip.at,grip.seen,grip.tried=now,now,nil
  if not grip.drag then
   local drag=self:drag(six,'six')
   grip.drag=drag and gripping(drag) or false
  end
  return
 end
 if not grip then return end
 if not grip.drag then self.pull=nil;return end
 if grip.checked and now>=grip.checked and now-grip.checked<Abilities.every then return end
 grip.checked=now
 -- Tras una escena (Six la tuvo la historia) se empieza a contar de nuevo.
 if now<grip.seen or now-grip.seen>.5 then grip.at=now end
 grip.seen=now
 if not c.live(flow) then return end
 local lost=missing(grip.base,allowed(flow))
 if not lost then
  if grip.tried then c.log('Jugar como Six: Six vuelve a poder saltar y agacharse') end
  self.pull=nil
  return
 end
 if grip.tried then
  if now-grip.tried>=Abilities.retry then
   self.pull=nil
   c.log('Jugar como Six: Six sigue sin poder '..lost..' ('..self:describe(ai)..')')
  end
  return
 end
 if not self:idle(six) then grip.at=now;return end
 if now-grip.at<Abilities.settle then return end
 grip.tried=now
 self:free(six,flow,lost)
end

-- La entrada que recibe Six en este fotograma. Un fallo aquí nunca le quita el control a P2.
function Abilities:update(ai,primary,input,now)
 local ok,result=pcall(function()
  local routed=self:grip(ai.actor,primary,input,now)
  self:watch(ai,routed.grab==true,now)
  return routed
 end)
 if ok then return result end
 if self.error~=result then
  self.error=result
  self.c.log('Jugar como Six: agarre de Six: '..tostring(result))
 end
 return input
end

-- Para F8 y el registro: qué le deja hacer el juego a Six y qué cree que sujeta.
function Abilities:describe(ai)
 local c=self.c
 local flow=ai.animator.mFlowControl
 local parts={}
 local function add(name,fn)
  local ok,value=pcall(fn)
  parts[#parts+1]=name..'='..(ok and tostring(value) or '?')
 end
 add('saltar',function()return flow:IsJumpAbilityActive(fromGround)end)
 add('agacharse',function()return flow:IsLocomotionAbilityActive(crouching)end)
 add('correr',function()return flow:IsLocomotionAbilityActive(sprinting)end)
 add('andar',function()return flow:IsLocomotionAbilityActive(moving)end)
 for _,entry in ipairs({{'conjunto','mAbilitySetData'},{'transicion','mTransitionAbilitySetOverride'}}) do
  add(entry[1],function()
   local object=flow[entry[2]]
   return c.live(object) and object:GetFullName():match('[^%.]+$') or 'ninguno'
  end)
 end
 for _,name in ipairs(grabbers) do
  add(name,function()
   local part=self:part(ai.actor,'/Script/Helios.'..name)
   return part and part.mGrabbingState or 'no'
  end)
 end
 return table.concat(parts,' ')
end

return Abilities
