-- Una misma asa para dos y las habilidades de Six al soltarla.
local Abilities=require('six_abilities')
local previousFind=StaticFindObject
local classes={}
StaticFindObject=function(path)
 classes[path]=classes[path] or {path=path}
 return classes[path]
end
local function live(o)return type(o)=='table' and not o.invalid end
local function same(a,b)return live(a) and a==b end
local logs={}
local function logged(text)
 for _,line in ipairs(logs) do if line:find(text,1,true) then return true end end
 return false
end
local function pawn()
 local p={parts={},CharacterMovement={MovementMode=1},override=false}
 p.mAnimationControlComponent={IsPlayingOverrideAnimation=function()return p.override end}
 p.drag={mGrabbingState=0,mGrabbingAbilitySetOverride={},ReleaseGrab=function(self,option)
  assert(option==0,'ReleaseGrab takes the release option');self.released=true;self.mGrabbingState=0 end}
 p.parts['/Script/Helios.PlayerDragInterface']=p.drag
 function p:GetComponentByClass(class)self.lookups=(self.lookups or 0)+1;return self.parts[class.path] end
 function p:GetPlayerPickupInterface()return self.pickup end
 return p
end
local function handle(actor,name)
 local owner={GetFullName=function()return actor end}
 return {GetOwner=function()return owner end,GetFullName=function()return 'GrabHelper '..actor:match('%S+$')..'.'..name end}
end
local vent='PP_PullOpenVentCo-op_C /Game/Levels/School/SubLevels/LVL_2_600_BackAlleyWallClimb.LVL_2_600_BackAlleyWallClimb:PersistentLevel.PP_PullOpenVentCo-op2'
local left,right=handle(vent,'GrabHelper_Handle_L'),handle(vent,'GrabHelper_Handle_R')

local function setup()
 logs={}
 local six,mono=pawn(),pawn()
 local flow={jump=true,crouch=true,removed=0}
 function flow:IsJumpAbilityActive(ability)assert(ability==2);return self.jump end
 function flow:IsLocomotionAbilityActive(ability)if ability==2 then return self.crouch end;return true end
 function flow:RemoveAbilitySetOverride(data,caller)
  assert(data==six.drag.mGrabbingAbilitySetOverride and caller==six.drag,'the grab restriction belongs to the drag interface')
  self.removed=self.removed+1
  if not self.stubborn then self.jump,self.crouch=true,true end
 end
 local abilities=Abilities.new({live=live,same=same,log=function(line)logs[#logs+1]=line end})
 local ai={actor=six,animator={mFlowControl=flow}}
 return abilities,ai,six,mono,flow
end
local function grips(p,helper,state)p.drag.mGrabbedGrabHelper,p.drag.mGrabbingState=helper,state or (helper and 3 or 0) end

do -- El asa de P1 no la puede sujetar Six; la otra, sí.
 local abilities,ai,six,mono,flow=setup()
 local input={x=1,y=0,grab=true,jump=false}
 grips(mono,left)
 assert(abilities:noticeText()==nil)
 assert(abilities:update(ai,mono,input,1)==input,'reaching for a handle is allowed')
 grips(six,left,1)
 local routed=abilities:update(ai,mono,input,1.02)
 assert(routed~=input and routed.grab==false and routed.x==1 and input.grab==true,'only the grab is taken out of the input')
 assert(abilities:noticeText()==Abilities.notice,'P2 is told to use the other handle')
 grips(six,nil)
 assert(abilities:update(ai,mono,input,1.5).grab==false,'holding the button does not grab again')
 abilities:update(ai,mono,{x=0,y=0},1.6)
 grips(six,right)
 assert(abilities:update(ai,mono,input,3)==input,'the other handle belongs to Six')
 -- Un asa que P1 ya soltó queda apuntada en su interfaz, pero está libre.
 abilities:update(ai,mono,{x=0,y=0},3.5)
 grips(mono,left,0);grips(six,left)
 assert(abilities:update(ai,mono,input,4)==input,'a handle P1 already released is free')
end

do -- Si P2 insiste, se le deja: nunca se bloquea el avance.
 local abilities,ai,six,mono=setup()
 grips(mono,left);grips(six,left)
 for i=1,Abilities.refusals do
  assert(abilities:update(ai,mono,{x=0,y=0,grab=true},i).grab==false)
  abilities:update(ai,mono,{x=0,y=0},i+.5)
 end
 assert(abilities:update(ai,mono,{x=0,y=0,grab=true},5).grab,'insisting is allowed')
 assert(logged('Six insiste'))
 abilities:update(ai,mono,{x=0,y=0},5.5)
 assert(abilities:update(ai,mono,{x=0,y=0,grab=true},6+Abilities.forget).grab==false,'the count is forgotten after a while')
end

do -- Un objeto normal lo pueden arrastrar los dos por el mismo sitio.
 local abilities,ai,six,mono=setup()
 local box=handle('PP_PushBox_C /Game/Levels/School/SubLevels/LVL_2_CoOpRoom.LVL_2_CoOpRoom:PersistentLevel.PP_PushBox_4','GrabHelper')
 grips(mono,box);grips(six,box)
 assert(abilities:update(ai,mono,{x=0,y=0,grab=true},1).grab)
end

-- Six tira del asa, el juego le quita saltar y agacharse y no se lo devuelve.
local function pull(abilities,ai,six,mono,flow,from)
 abilities:update(ai,mono,{x=0,y=0,grab=true},from)
 grips(six,left)
 for i=1,60 do
  flow.jump,flow.crouch=false,false
  abilities:update(ai,mono,{x=0,y=0,grab=true},from+i*.016)
 end
 grips(six,nil)
 return from+1
end
local function wait(abilities,ai,mono,from,seconds)
 for i=1,math.floor(seconds/.016) do abilities:update(ai,mono,{x=0,y=0},from+i*.016) end
 return from+seconds
end

do
 local abilities,ai,six,mono,flow=setup()
 local t=pull(abilities,ai,six,mono,flow,10)
 t=wait(abilities,ai,mono,t,Abilities.settle-.3)
 assert(flow.removed==0,'the game gets time to give the abilities back')
 t=wait(abilities,ai,mono,t,.8)
 assert(flow.removed==1 and flow.jump and flow.crouch,'a forgotten grab restriction is removed once')
 assert(logged('no puede saltar ni agacharse') and logged('Six vuelve a poder saltar'))
 wait(abilities,ai,mono,t,5)
 assert(flow.removed==1 and abilities.pull==nil)
 assert(six.lookups==1,'the drag interface is looked up once per body')
end

do -- El caso normal: el juego lo devuelve solo al soltar.
 local abilities,ai,six,mono,flow=setup()
 local t=pull(abilities,ai,six,mono,flow,10)
 flow.jump,flow.crouch=true,true
 wait(abilities,ai,mono,t,4)
 assert(flow.removed==0 and abilities.pull==nil and #logs==0,'a normal release is left alone')
end

do -- Tras la escena de la trampilla se espera otra vez; en el aire, animada o cargada, también.
 local abilities,ai,six,mono,flow=setup()
 local t=pull(abilities,ai,six,mono,flow,10)+8
 abilities:update(ai,mono,{x=0,y=0},t)
 t=wait(abilities,ai,mono,t,1)
 assert(flow.removed==0,'after a scene the wait starts over')
 six.override=true;t=wait(abilities,ai,mono,t,3);six.override=false
 six.CharacterMovement.MovementMode=3;t=wait(abilities,ai,mono,t,3);six.CharacterMovement.MovementMode=1
 six.pickup={GetCurrentlyHeldPickup=function()return {} end};t=wait(abilities,ai,mono,t,3);six.pickup=nil
 assert(flow.removed==0,'only a free, standing Six is fixed')
 wait(abilities,ai,mono,t,2)
 assert(flow.removed==1)
end

do -- El agarre se quedó a medias dentro del juego: también se suelta.
 local abilities,ai,six,mono,flow=setup()
 local t=pull(abilities,ai,six,mono,flow,10)
 six.drag.mGrabbingState=4
 wait(abilities,ai,mono,t,2)
 assert(six.drag.released and flow.removed==1)
end

do -- Si no se arregla se dice una vez, con el estado para el informe.
 local abilities,ai,six,mono,flow=setup()
 flow.stubborn=true
 local t=pull(abilities,ai,six,mono,flow,10)
 t=wait(abilities,ai,mono,t,10)
 assert(flow.removed==1 and logged('Six sigue sin poder saltar ni agacharse') and logged('PlayerDragInterface=0'))
 -- Una habilidad que Six no tenía antes del agarre no se echa en falta.
 abilities,ai,six,mono,flow=setup()
 flow.crouch=false
 t=pull(abilities,ai,six,mono,flow,10)
 flow.jump=true
 wait(abilities,ai,mono,t,4)
 assert(flow.removed==0)
end

do -- Un fallo del motor no le quita la entrada a P2 y se anota una vez.
 local abilities,ai,six,mono,flow=setup()
 flow.IsJumpAbilityActive=function()error('sin función')end
 local input={x=0,y=0,grab=true}
 assert(abilities:update(ai,mono,input,1)==input and abilities:update(ai,mono,input,1.1)==input)
 assert(#logs==1 and logged('agarre de Six'))
 assert(abilities:describe(ai):find('saltar=? agacharse=true',1,true))
end
StaticFindObject=previousFind
print('PASS: Six leaves P1\'s cooperative handle and gets jump and crouch back after a grab the game forgot.')
