local Story=require('cinematic_tv_story')
local function pawn(name,x)
 local p={name=name,position={X=x,Y=0,Z=0},mode=1,bHidden=false,asset=nil}
 p.K2_GetActorLocation=function(self)return self.position end
 p.CharacterMovement={}
 p.mAnimationControlComponent={IsPlayingOverrideAnimation=function()return p.asset~=nil end}
 setmetatable(p.mAnimationControlComponent,{__index=function(_,k)
  if k=='mCurrentAnimStateAsset' then return p.asset and {GetFullName=function()return p.asset end} or nil end end})
 return p
end
local first,second=pawn('P1',0),pawn('P2',100)
local logs,moved,shown={},{},{}
local story=Story.new({live=function(a)return a~=nil end,same=function(a,b)return a~=nil and a==b end,
 world=function()return true end,log=function(s)logs[#logs+1]=s end,
 grounded=function(p)return p.mode==1 end,canMove=function()return true end,
 landing=function(_,_,at)return {X=at.X+60,Y=at.Y,Z=at.Z}end,
 move=function(p,at)p.position=at;moved[#moved+1]=p;return true end,
 show=function(p)p.bHidden=false;shown[#shown+1]=p end})
local function sucked(p)p.asset='AnimSequence /Game/Characters/Player/Animations/ANIM_Player_TVSuckedIn.ANIM_Player_TVSuckedIn' end

-- P2 sintoniza la tele y la tele se lo lleva; P1 queda atrás e invisible.
sucked(second)
assert(story:update(first,second,0) and story.trip.role==2,'the TV absorbing P2 starts a trip')
first.bHidden=true
second.asset=nil;second.position={X=-8000,Y=0,Z=64900};second.mode=3
second.asset='ANIM_Player_TvExitToFallBack'
assert(story:update(first,second,5) and #moved==0,'falling out of the far TV still waits')
second.asset=nil;second.mode=1
assert(story:update(first,second,6) and #moved==0,'a fresh landing settles first')
assert(not story:update(first,second,6+Story.settle+.01) and moved[1]==first and shown[1]==first,'P1 comes out next to P2 and is visible again')
assert(first.position.X==-7940 and not first.bHidden and story.trip==nil)

-- Si el compañero también se mete en la tele, el juego se encarga.
first.position={X=0,Y=0,Z=0};second.position={X=100,Y=0,Z=0};moved={}
sucked(first)
assert(story:update(first,second,20) and story.trip.role==1)
sucked(second)
assert(not story:update(first,second,21) and story.trip==nil and #moved==0,'both crossing natively needs no help')

-- Un cruce que no llega a ninguna parte se cancela.
first.asset=nil;second.asset=nil
sucked(first)
story:update(first,second,30)
first.asset=nil
assert(story:update(first,second,31))
assert(not story:update(first,second,31+Story.timeout+1) and story.trip==nil and #moved==0,'a stalled trip times out')
print('PASS: story TVs bring the companion to whoever crossed and make P1 visible again.')
