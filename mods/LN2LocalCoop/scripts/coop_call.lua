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
local function name(object) return object and object:GetFullName():match('[^%.:]+$') or 'ninguno' end
-- Six más cercana a quien llama (de la clase a la que va dirigida la llamada).
function Call:nearestTarget(gesture,pawn)
 local class=gesture.mGestureTargetClass
 local className=class and class:IsValid() and class:GetFName():ToString()
 if not className or not FindAllOf then return nil end
 local at=pawn:K2_GetActorLocation()
 local best,bestDistance
 for _,actor in ipairs(FindAllOf(className) or {}) do
  if actor:IsValid() and not self.same(actor,pawn) then
   local okWorld,sameWorld=pcall(function()return self.same(actor:GetWorld(),pawn:GetWorld())end)
   if okWorld and sameWorld then
    local there=actor:K2_GetActorLocation()
    local distance=(there.X-at.X)^2+(there.Y-at.Y)^2+(there.Z-at.Z)^2
    if not bestDistance or distance<bestDistance then best,bestDistance=actor,distance end
   end
  end
 end
 if best and bestDistance<=Call.reach^2 then return best end
end
Call.reach=5000

-- Lista de «sustitutos» de la llamada (mGestureOverriders): el nivel puede
-- registrar uno en la llamada de P1 (por ejemplo, para que Six monstruo acuda).
local function overriders(gesture)
 local list={}
 local array=gesture.mGestureOverriders
 if not array then return list end
 array:ForEach(function(_,element)
  local value=element:get()
  local object=resolve(value)
  if object then list[#list+1]=object end
 end)
 return list
end
Call.overriders=overriders

-- Copia en la llamada de P2 los sustitutos que el nivel dio a la de P1.
function Call:shareOverriders(gesture,other)
 local theirs=overriders(other)
 local mine=overriders(gesture)
 local added,errors=0,{}
 for _,object in ipairs(theirs) do
  local present=false
  for _,own in ipairs(mine) do if self.same(own,object) then present=true end end
  if not present then
   local ok,err=pcall(function() gesture:SetGestureOverrider(object) end)
   if ok then added=added+1 else errors[#errors+1]=tostring(err) end
  end
 end
 local key=#theirs..'/'..#mine..'/'..added..'/'..#errors
 if key~=self.overriderKey then
  self.overriderKey=key
  local names={}
  for _,object in ipairs(theirs) do names[#names+1]=name(object) end
  self.log('Llamada: sustitutos de P1 '..#theirs..' ('..table.concat(names,', ')..'), de P2 '..#mine
   ..', copiados '..added..(#errors>0 and (' | errores: '..table.concat(errors,'; ')) or ''))
 end
end

function Call:shareTarget(gesture,partner,pawn)
 local other=self:gesture(partner)
 if not (self.live(gesture) and other) then return end
 local okShare,shareError=pcall(self.shareOverriders,self,gesture,other)
 if not okShare and shareError~=self.shareError then self.shareError=shareError;self.log('Llamada: sustitutos: '..tostring(shareError)) end
 local theirs=resolve(other.mGestureTarget) or resolve(self.p1Target)
 local mine=resolve(gesture.mGestureTarget)
 if not theirs and pawn then
  local ok,found=pcall(self.nearestTarget,self,gesture,pawn)
  if ok then theirs=found elseif not self.searchError then self.searchError=true;self.log('Llamada: '..tostring(found)) end
 end
 if not self.reported then
  self.reported=true
  self.log('Llamada: destinatario de P1 '..name(resolve(other.mGestureTarget))..', recordado '..name(resolve(self.p1Target))
   ..', elegido '..name(theirs)..', de P2 '..name(mine))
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
  if partner then pcall(self.shareTarget,self,gesture,partner,pawn) end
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
  if active and index==1 then
   local okTarget,target=pcall(resolve,gesture.mGestureTarget)
   if okTarget and target then
    if not self.same(target,self.p1Target) then pcall(self.log,'Llamada: P1 llama a '..name(target)) end
    self.p1Target=target
   end
  end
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
