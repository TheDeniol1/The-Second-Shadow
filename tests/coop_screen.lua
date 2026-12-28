-- Dynamic camera: when it splits, how it joins, and what it asks the native adapter for.
local Screen=require('coop_screen')
local function near(a,b)return math.abs(a-b)<1e-6 end
local logs,calls={},{}
local native_ok
local function valid()return true end
-- The same limits as split_aim in ln2_native.c.
local function aim(index,factor,...)
 if factor then
  if not (factor>=.1 and factor<=4) then error('Invalid split lens factor') end
  for i,v in ipairs({...}) do if not (math.abs(v)<=(i<3 and 45 or 1000)) then error('Invalid split aim') end end
 end
 calls[#calls+1]={'aim',index,factor,...}
end
local native={split_rect=function(viewport,...)calls[#calls+1]={'rect',viewport,...};return native_ok~=false end,
 split_aim=aim}
local lib={GetForwardVector=function()return {X=1,Y=0,Z=0}end,GetRightVector=function()return {X=0,Y=1,Z=0}end,
 GetUpVector=function()return {X=0,Y=0,Z=1}end}
local cleared,black=0,false
local function camera()
 return {IsValid=valid,GetCameraRotation=function()return {}end,GetCameraLocation=function()return {X=0,Y=0,Z=0}end,
  GetFOVAngle=function()return 90 end,
  StartCameraFade=function(_,_,to)black=true end,StopCameraFade=function()cleared,black=cleared+1,false end}
end
local function pawn(y,z)return {at={X=1000,Y=y,Z=z or 0},K2_GetActorLocation=function(self)return self.at end}end
local pc,pc2={PlayerCameraManager=camera()},{PlayerCameraManager=camera()}
local function new()
 return Screen.new({live=function(o)return o~=nil end,log=function(s)logs[#logs+1]=s end,native=function()return native end,
  math=function()return lib end,viewport=function()return {GetAddress=function()return 77 end}end,size=function()return {X=1600,Y=900}end})
end
local s,now=new(),10
local a,b=pawn(0),pawn(100)
local function step(seconds,options)
 local split
 for _=1,math.max(1,math.floor(seconds/.02+.5)) do
  now=now+.02
  local view={now=now,allowed=true,pc=pc,first=a,second=b}
  for k,v in pairs(options or {}) do view[k]=v end
  split=s:update(view)
 end
 return split
end
assert(not step(3),'together they share the camera')
b.at.Y=950;assert(not step(.1),'one bad frame does not split')
b.at.Y=100;step(.1);b.at.Y=950;assert(not step(.1),'the wait starts again')
assert(step(.2) and s.vertical and s.firstLeads and s.p>0 and s.p<1,'leaving by the right splits side by side with P1 on the left')
local before=s.p;assert(step(1,{frozen=true}) and s.p==before,'a pause keeps the line where it was')
assert(step(.6) and s.p==1,'the line finishes')
b.at.Y=300;assert(step(.1) and s.p<1,'the line leaves animated')
step(.36);assert(s.p==0 and step(.02),'the line on screen has time to arrive')
assert(not step(.24) and s.p==0,'and the screen is whole again')
b.at.Y=-950;assert(not step(.5),'it does not split again at once')
assert(step(1.5) and s.vertical and not s.firstLeads,'P2 on the left takes the left half')
b.at.Y=-100;assert(step(.3) and s.want,'coming straight back does not flicker')
b.at.Y=-950
assert(not step(.02,{allowed=false}) and s.p==0,'a scene goes straight to full screen')
b.at={X=1000,Y=100,Z=540};assert(step(.4) and not s.vertical and not s.firstLeads,'P2 above takes the top half')
s:reset();b.at={X=-500,Y=50,Z=0};assert(step(.4),'behind the camera also splits')
s:reset();a.at={X=1000,Y=940,Z=0};b.at={X=1000,Y=800,Z=0}
assert(not step(2),'both at the edge but together keep sharing')
a.at.Y=0
-- Layout and lens.
for _,vertical in ipairs({true,false}) do for _,leads in ipairs({true,false}) do for _,p in ipairs({0,.4,1}) do
 local x,y=Screen.rects(vertical,leads,p)
 assert(near(x[1]*x[2]+y[1]*y[2],1) and near(x[3]+x[4],leads and 0 or (vertical and y[1] or y[2])),'both views always cover the screen')
end end end
local x,y=Screen.rects(true,true,1);assert(x[1]==.5 and y[3]==.5,'halves end equal')
assert(near(Screen.factor(true,.98,0),.98) and near(Screen.factor(true,.5,1),.575) and near(Screen.factor(false,1,1),1.4),'the lens follows the line')
local turn=0
for _=1,200 do turn=Screen.aimStep(turn,.9,1,.02) end
assert(turn==Screen.aiming.max,'the turn towards the player is limited')
for _=1,600 do turn=Screen.aimStep(turn,0,1,.02) end
assert(turn<.5,'and it comes back when centred')
assert(Screen.aimStep(3,.3,1,.02)==3 and Screen.aimStep(3,nil,1,.02)==3,'in between it does not move')
-- Game side.
s:reset();b.at={X=1000,Y=950,Z=0};step(.4)
s:open({amount=.2},pc2);assert(cleared==1 and not black,"P2's half is never left under a black fade")
calls={};s:apply(now,pc,pc2,a,b)
assert(calls[1][1]=='rect' and calls[1][2]==77 and calls[1][3]==1,'the line is placed on the vertical layout')
assert(calls[2][2]==0 and calls[2][6]==0 and calls[2][3]>1,"P1's view starts with the lens of the shared camera")
assert(calls[3][2]==1 and calls[3][6]==0,'P2 has its own view')
for i=1,60 do now=now+.02;s:update({now=now,allowed=true,pc=pc,first=a,second=b});s:apply(now,pc,pc2,a,b) end
assert(near(calls[#calls-1][3],.575),'and eases into its own framing')
assert(calls[#calls][5]>0 and calls[#calls][4]==0,"P2's half turns towards P2")
native.split_report=function()return 60,2,0,3,1,'2e0','310' end
calls={};s:close();assert(#calls==3 and calls[3][1]=='rect' and #calls[3]==2 and not s.rect,'leaving restores the engine layout')
s:close();assert(#calls==3,'only once')
assert(logs[#logs]:find('60 fotogramas; vaivenes P1 2 y P2 3, saltos P1 0 y P2 1; por jugador [2e0], aún comunes [310]',1,true),'the log measures both views: '..logs[#logs])
native.split_report=nil
-- Unexpected engine data: the split still works, without the animated line.
native_ok=false;s:open({},pc2);s:apply(now,pc,pc2,a,b)
assert(s.rectFailed and s.rect[1][1]==.5 and s.firstLeads and logs[#logs]:find('sin línea animada',1,true),'fallback to fixed halves')
s:reset();step(.3);assert(s.p==1 and s:update({now=now,allowed=true,pc=pc,first=a,second=b}),'which come in at once')
native_ok=nil
-- Joining measures the whole screen, not the half: at 1000 cm P2 is on the edge of P1's half.
s=new();a.at.Y=0;b.at={X=1000,Y=950,Z=0};step(3);s.rect={Screen.rects(true,true,1)}
b.at.Y=1100;assert(step(2) and s.want,'far apart it stays split')
b.at.Y=1000;step(.1);assert(not s.want,'together again when both fit in the whole view')
-- What the main loop calls, with the real shared camera object.
s=new();a.at.Y=0;b.at={X=1000,Y=950,Z=0}
local modes={}
local cam=require('coop_camera').new({shared_camera=function(mode)modes[#modes+1]=mode end,camera_tracks=function()end,
 split_camera_scan=function()return 0 end,camera_fill=function(v)modes[#modes+1]='fill'..v end},function(o)return o~=nil end,function()end)
local findBefore=StaticFindObject
StaticFindObject=function()return {GetAddress=function()return 5 end}end
pc.GetWorld=function()return {GetAddress=function()return 9 end}end
cam:start();cam.amount=.1
local state,wants={},false
for i=1,40 do
 now=now+.02
 wants=s:wants(state,{now=now,allowed=true,pc=pc,first=a,second=b})
 if wants then s:drive(cam,now,pc,pc2,a,b) end
end
assert(wants and state.splitVertical and not state.splitFlipped and table.concat(modes,','):find('1,fill0,0,2,fill1',1,true),
 'the shared camera hands over to both views once: '..table.concat(modes,','))
assert(s.carry.zoom==.1 and not s.failed,'keeping its zoom, from the first sliver of the line')
native.split_aim=function()error('boom')end
now=now+.02;s:drive(cam,now,pc,pc2,a,b)
assert(s.failed and not s:wants(state,{now=now,allowed=true,pc=pc,first=a,second=b}) and not state.splitFlipped,'an error only turns this camera off')
StaticFindObject=findBefore
-- The fixed split uses the same halves, whole from the start.
native.split_aim=aim
StaticFindObject=function()return {GetAddress=function()return 5 end}end
s=new();a.at.Y,b.at.Y=-200,500;state.splitFlipped=nil
cam:stop();cam:start();cam.amount,modes,calls=0,{},{}
local before_open=cleared;black=true
logs={}
local function fixed(mode,seconds,frozen)
 for _=1,math.floor(seconds/.02+.5) do now=now+.02;s:drive(cam,now,pc,pc2,a,b,mode,frozen) end
end
fixed(Screen.LEFT_RIGHT,1.2)
assert(cleared==before_open+1 and not black and s.p==1 and s.vertical and s.firstLeads and not s.failed,'side by side at once, P1 on the left')
assert(table.concat(modes,','):find('2,fill1',1,true),'both views are filled')
assert(#logs==2 and logs[2]:find('la cámara de P2 está a 1118 cm de P2, lente 90',1,true),'the log says once what P2 sees: '..table.concat(logs,' | '))
for _,call in ipairs(calls)do assert(call[1]=='aim','the engine layout is not touched') end
assert(near(calls[#calls][3],.575) and calls[#calls][5]>0,'each half keeps the size of the characters and turns to its own')
local turned=calls[#calls][5]
fixed(Screen.LEFT_RIGHT,3,true)
assert(calls[#calls][5]==turned,'a pause does not turn the views')
s:close();cam:stop();s:reset();calls={}
fixed(Screen.TOP_BOTTOM,.1)
assert(not s.vertical and near(calls[#calls][3],1.4),'top and bottom has its own lens')
s:close();assert(calls[#calls][1]=='rect' and #calls[#calls]==2,'and gives the views back')
-- Back to dynamic: it starts from the whole screen.
cam:stop()
assert(not s:wants(state,{now=now,allowed=true,pc=pc,first=a,second=pawn(-100)}) and s.p==0 and not s.fixed,'the dynamic camera starts together')
native.split_aim=function()error('boom')end
s:close();logs={};fixed(Screen.LEFT_RIGHT,.2)
assert(s.failed and cam.split and #logs==3,'an error leaves the plain split, and nothing repeats in the log: '..table.concat(logs,' | '))
StaticFindObject=findBefore
print('PASS: dynamic camera split, join, sides, lens, aim, engine layout and fallback; fixed split on the same halves.')
