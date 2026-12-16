local Call={}
Call.__index=Call

function Call.new(live,same,log,canRequestRescue)
 return setmetatable({live=live,same=same,log=log,seen={},canRequestRescue=canRequestRescue},Call)
end

function Call:gesture(pawn)
 if self.live(pawn) and self.live(pawn.GestureInterface) then return pawn.GestureInterface end
end

function Call:invoke(gesture,start)
 if not self.live(gesture) or not self.live(gesture.mFlowControlComponent) then return false end
 local ok,err=pcall(function()
  if start then gesture:TryStartGesturing() else gesture:StopGesturing() end
 end)
 if not ok and err~=self.lastError then self.log('Grito P2: '..tostring(err)) end
 self.lastError=not ok and err or nil
 return ok
end

function Call:release()
 if self.owned then self:invoke(self.owned,false);self.owned=nil end
end

-- Objeto de la llamada: puede venir como referencia débil (con :Get()).
local function resolve(value)
 if value==nil then return nil end
 local ok,object=pcall(function()
  if value.Get then return value:Get() end
  return value
 end)
 if ok and object and object:IsValid() then return object end
end
Call.resolve=resolve

-- La llamada de P1 lleva a quién se dirige (Six, mGestureTarget); la de P2 no
-- lo tenía y sonaba «sola», así que Six no acudía. Antes de que P2 llame, si
-- P1 tiene destinatario y P2 no, P2 llama al mismo.
function Call:shareTarget(gesture,partner)
 local other=self:gesture(partner)
 if not (self.live(gesture) and other) then return end
 local theirs=resolve(other.mGestureTarget)
 local mine=resolve(gesture.mGestureTarget)
 local function name(object) return object and object:GetFullName():match('[^%.:]+$') or 'ninguno' end
 if not self.reported then
  self.reported=true
  self.log('Llamada: destinatario de P1 '..name(theirs)..', de P2 '..name(mine))
 end
 if not theirs or mine then return end
 local ok,err=pcall(function() gesture.mGestureTarget=theirs end)
 local now=resolve(gesture.mGestureTarget)
 if not self.shared then
  self.shared=true
  self.log('Llamada: P2 llama al destinatario de P1 ('..name(theirs)..'): '
   ..(ok and (now and 'hecho' or 'el juego no lo guardó') or tostring(err)))
 end
end

function Call:input(pawn,pressed,partner)
 local gesture=self:gesture(pawn)
 if self.owned and (not pressed or not self.same(self.owned,gesture)) then self:release() end
 if pressed and not self.pressed then
  if partner then pcall(self.shareTarget,self,gesture,partner) end
  if self.live(pawn) and self.canRequestRescue and self.canRequestRescue(pawn) then
   self.rescue=pawn
  elseif self.live(gesture) and not gesture.mGestureData.mIsGesturing and self:invoke(gesture,true) then
   self.owned=gesture
  end
 end
 self.pressed=not not pressed
end

function Call:observe(first,second)
 local rescue=self.rescue
 self.rescue=nil
 if not first or not second then self:release();self.seen[1],self.seen[2]=nil,nil;return end
 local role
 for index,pawn in ipairs({first,second}) do
  local gesture=self:gesture(pawn)
  local active=gesture and gesture.mGestureData.mIsGesturing
  if active then
   if not self.same(self.seen[index],gesture) then role=index end
   self.seen[index]=gesture
  else
   self.seen[index]=nil
  end
 end
 if self.live(rescue) and self.same(rescue,second) then return 2,true end
 return role,false
end

return Call
