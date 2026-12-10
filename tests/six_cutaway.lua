local Cutaway=require('six_cutaway')
local logs={}
local function live(o)return type(o)=='table' and not o.invalid end
local c=Cutaway.new({live=live,world=function()return true end,log=function(s)logs[#logs+1]=s end})
local p1={}
local hides=0
local volume={GetAddress=function()return 1 end,mEnabled=true,BeginOverlapAction=1,HidingRequestHandles={},inside=true}
function volume:IsPawnOverlapping(p)return p==p1 and self.inside end
function volume:HideSubevels()hides=hides+1;self.HidingRequestHandles={1}end
function volume:GetFullName()return 'BP_SublevelHidingVolume_C x:PersistentLevel.BP_SublevelHidingVolume_InCabin'end
local kitchen={mEnabled=true,BeginOverlapAction=0,HidingRequestHandles={},IsPawnOverlapping=function()return true end,
 HideSubevels=function()error('kitchen does not hide on enter')end,GetFullName=function()return 'k'end}
local old=FindAllOf
FindAllOf=function(name)assert(name=='BP_SublevelHidingVolume_C');return {volume,kitchen}end
c:update(p1,-5,true)
assert(hides==0,'waits for the game to settle after loading')
c:update(p1,0,true)
assert(hides==1 and logs[1]:find('InCabin',1,true),'P1 inside with nothing hidden hides the walls again')
c:update(p1,1,true)
assert(hides==1,'already hidden: nothing to do')
volume.HidingRequestHandles={};volume.inside=false
c:update(p1,2,true)
assert(hides==0+1,'P1 outside: the game decides')
volume.inside=true
volume.HidingRequestHandles={}
c:update(p1,2.6,true)
assert(hides==1,'asks again only after a few seconds')
volume.HidingRequestHandles={1}
c:update(p1,3,false)
assert(hides==1,'only while P2 plays as Six')
volume.HidingRequestHandles={}
c:update(p1,4,true);c:update(p1,6,true);c:update(p1,6.1,true)
assert(hides==2,'scans are throttled')
FindAllOf=old
print('PASS: cabin walls stay hidden while P1 is inside with Play as Six.')
