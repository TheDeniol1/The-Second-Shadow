local C={};C.__index=C
local maxZoom=math.tan(math.rad(40))/math.tan(math.rad(30))-1
-- Start opening while the farther player is still well inside the frame, and ease the lens with
-- a smooth curve so the camera breathes instead of pushing out at the last moment.
local openAt,closeAt=.65,.55
local rampFrom,rampTo=.6,.95
local openSpeed,closeSpeed=.36,.3
-- Shared framing: move the view towards the point between both players (world units, cm),
-- capped so the follow camera never strays far from where the level expects it.
local maxShift,shiftRate=250,2.5

function C.new(api,live,log)
 return setmetatable({api=api,live=live,log=log,amount=0},C)
end

function C:start(split)
 self.split=split
 if not self.api or not self.api.camera_tracks then return end
 if split and not self.api.split_camera_scan then return end
 local class=StaticFindObject('/Script/CameraSystemRuntime.DollhouseCameraActor')
 if not self.live(class) then return end
 local ok,err=pcall(self.api.shared_camera,split and 2 or 1,class:GetAddress())
 self.active=ok
 if not ok then self.log('Camara compartida: '..tostring(err)) end
end

function C:clear()
 if self.amount>0 or self.shifted then
  self.api.camera_zoom(0,0,0)
  if self.api.camera_offset then self.api.camera_offset(0,0,0) end
 end
 self.amount,self.open,self.last=0,false,nil
 self.shiftRight,self.shiftUp,self.shifted=0,0,false
end

function C:stop()
 if self.api and self.api.camera_fill then self.api.camera_fill(0) end
 self.shiftRight,self.shiftUp,self.shifted=0,0,false
 if self.active then self.api.shared_camera(0) end
 self.active,self.actor,self.otherActor,self.track,self.blend,self.scanAt=nil,nil,nil,nil,nil,nil
 self.amount,self.open,self.last=0,false,nil
 self.split,self.splitScanAt,self.splitReady=nil,nil,nil
end

-- Aspect of one horizontal split view (full width, half height). The native side widens the lens
-- only when this is wider than the game's own ratio, so the filled view keeps its original height.
function C:splitAspect(pc)
 self.layoutLib=self.layoutLib or StaticFindObject('/Script/UMG.Default__WidgetLayoutLibrary')
 if not self.live(self.layoutLib) then self.layoutLib=nil;return 0 end
 local ok,size=pcall(function()return self.layoutLib:GetViewportSize(pc)end)
 if not ok or not size or not (size.X>0 and size.Y>0) then return 0 end
 local aspect=size.X/(size.Y/2)
 return aspect<16 and aspect or 0
end

function C:syncSplit(now,pc,fill,horizontal)
 if not self.split then self:start(true) end
 if not self.active then return end
 if self.api.camera_fill then
  if fill then self.api.camera_fill(1,horizontal and self:splitAspect(pc) or 0)
  else self.api.camera_fill(0) end
 end
 if self.splitScanAt and now>=self.splitScanAt and now-self.splitScanAt<.5 then return end
 self.splitScanAt=now
 self.blendClass=self.blendClass or StaticFindObject('/Script/CameraSystemRuntime.CameraBlendVolume')
 if not self.live(self.blendClass) then self.blendClass=nil;return end
 local count=self.api.split_camera_scan(pc:GetWorld():GetAddress(),self.blendClass:GetAddress())
 if count and count>0 and not self.splitReady then
  self.splitReady=true
  self.log('Transiciones de pantalla dividida: '..count..' camaras registradas')
 end
end

function C:cameraActors(track,blend,now)
 if track~=self.track or blend~=self.blend then
  local function wasTracked(address)
   return address and (address==self.track or address==self.blend)
  end
  if not (wasTracked(track) or wasTracked(blend)) then self:clear() end
  local cached={}
  if self.track then cached[self.track]=self.actor end
  if self.blend then cached[self.blend]=self.otherActor end
  self.track,self.blend,self.scanAt=track,blend,nil
  self.actor,self.otherActor=cached[track],blend and cached[blend]
 end
 if not (self.live(self.actor) and (not blend or self.live(self.otherActor))) and
    (not self.scanAt or now<self.scanAt or now-self.scanAt>=.5) then
  self.scanAt=now
  for _,actor in pairs(FindAllOf('DollhouseCameraActor') or {}) do
   if self.live(actor) then
    local address=actor:GetAddress()
    if address==track then self.actor=actor end
    if address==blend then self.otherActor=actor end
   end
  end
 end
 return self.live(self.actor) and (not blend or self.live(self.otherActor))
end

function C:playersInVolume(actor,first,second)
 local playerVolume=actor.mEditablePlayerVolume
 if not self.live(playerVolume) then playerVolume=actor.mPlayerVolume end
 if not self.live(playerVolume) then return false,false end
 self.mathLib=self.mathLib or StaticFindObject('/Script/Engine.Default__KismetMathLibrary')
 if not self.live(self.mathLib) then self.mathLib=nil;return false,false end
 local bounds=playerVolume:GetUnscaledBoxExtent()
 local transform=playerVolume:K2_GetComponentToWorld()
 local function inside(point)
  local p=self.mathLib:InverseTransformLocation(transform,point)
  return math.abs(p.X)<bounds.X and math.abs(p.Y)<bounds.Y and math.abs(p.Z)<bounds.Z
 end
 return inside(first),inside(second)
end

-- Camera right and up axes, from the displayed view of P1.
function C:axes(pc)
 local camera=pc and pc.PlayerCameraManager
 if not self.live(camera) then return end
 self.mathLib=self.mathLib or StaticFindObject('/Script/Engine.Default__KismetMathLibrary')
 if not self.live(self.mathLib) then self.mathLib=nil;return end
 local rotation=camera:GetCameraRotation()
 return self.mathLib:GetRightVector(rotation),self.mathLib:GetUpVector(rotation)
end

-- Half of the P1 to P2 vector, on the camera plane: where the view centre should move.
function C:shiftTarget(view,pc)
 local right,up=self:axes(pc)
 if not right then return 0,0 end
 local a,b=view.firstLocation,view.secondLocation
 local half={X=(b.X-a.X)/2,Y=(b.Y-a.Y)/2,Z=(b.Z-a.Z)/2}
 local function along(axis)
  local v=half.X*axis.X+half.Y*axis.Y+half.Z*axis.Z
  return math.max(-maxShift,math.min(maxShift,v))
 end
 return along(right),along(up),right,up
end

function C:frame(now,view,pc)
 local track,applied,blend=self.api.camera_tracks()
 -- Fixed shots and unrelated cameras keep the original lens: there is nothing to ease on them.
 if not track then self:clear();return end
 local dt=self.last and math.max(0,math.min(.05,now-self.last)) or 0
 self.last=now
 local framing=self.framing and self.api.camera_offset
 -- Measure against the original lens so opening it cannot undo its own trigger.
 local edge=view and view.edge and view.edge*(1+applied/10000)
 if self.amount==0 and not self.shifted and not (edge and (framing or edge>=openAt)) then self.open=false;return end
 -- A cut to an unrelated follow camera resets the lens; adjacent cameras keep it.
 if not self:cameraActors(track,blend,now) then self:clear();return end
 local target,both=0,false
 if edge then
  local first,second=self:playersInVolume(self.actor,view.firstLocation,view.secondLocation)
  if blend and not (first and second) then
   local otherFirst,otherSecond=self:playersInVolume(self.otherActor,view.firstLocation,view.secondLocation)
   first,second=first or otherFirst,second or otherSecond
  end
  both=first and second or false
  self.open=both and edge>=(self.open and closeAt or openAt) or false
  if self.open then
   local t=math.min(1,math.max(0,(edge-rampFrom)/(rampTo-rampFrom)))
   target=maxZoom*t*t*(3-2*t)
  end
 else
  self.open=false
 end
 -- Leaving the zone, hiding a player or moving inward all ease back instead of snapping.
 local amount=math.max(self.amount-dt*closeSpeed,math.min(self.amount+dt*openSpeed,target))
 local moved=false
 if framing then
  local goalRight,goalUp,right,up=0,0
  if both then goalRight,goalUp,right,up=self:shiftTarget(view,pc) else right,up=self:axes(pc) end
  local k=1-math.exp(-dt*shiftRate)
  self.shiftRight=(self.shiftRight or 0)+(goalRight-(self.shiftRight or 0))*k
  self.shiftUp=(self.shiftUp or 0)+(goalUp-(self.shiftUp or 0))*k
  if math.abs(self.shiftRight)<.5 and math.abs(self.shiftUp)<.5 and goalRight==0 and goalUp==0 then
   self.shiftRight,self.shiftUp=0,0
  end
  moved=right and (self.shiftRight~=0 or self.shiftUp~=0) or false
  if moved or self.shifted then
   self.api.camera_zoom(amount,track,blend or 0);self.amount=amount
   if moved then
    local r,u=self.shiftRight,self.shiftUp
    self.world={right.X*r+up.X*u,right.Y*r+up.Y*u,right.Z*r+up.Z*u}
    self.api.camera_offset(self.world[1],self.world[2],self.world[3])
   else
    self.api.camera_offset(0,0,0)
   end
   self.shifted=moved
   return
  end
 end
 if amount>0 or self.amount>0 then self.api.camera_zoom(amount,track,blend or 0);self.amount=amount end
end

function C:update(now,view,pc)
 if not self.active or self.split or self.failed then return end
 local ok,err=pcall(self.frame,self,now,view,pc)
 if not ok then
  self:clear()
  self.failed=true
  self.log('Zoom cooperativo: '..tostring(err))
 end
end

return C
