-- Translate held buttons into the game's chalkboard actions. Keep each button
-- independent so jump + grab can be held together.
local M={}; M.__index=M
-- Cuánto dura como mucho el salto por la pizarra (Six y P2 sin adaptador).
-- Si P2 mantiene saltar, la acción se mantenía viva y la animación del salto
-- se quedaba atascada hasta volver a pulsar. Pasado este tiempo se suelta
-- aunque siga pulsado, y no vuelve a saltar hasta que P2 suelte el botón.
M.jumpPulse=.25
function M.new(api) return setmetatable({api=api,keys={},held={},since={},spent={}},M) end
function M:update(animator,input,now)
 for _,name in ipairs({'Jump','Grab','Sprint'}) do
  local pressed=input[({Jump='jump',Grab='grab',Sprint='sprint'})[name]] or false
  if not self.keys[name] then self.keys[name]=self.api.key(name) end
  local nativeJump=name=='Jump' and self.api.jump and self.api.jump(pressed,self.held[name])
  if not nativeJump then
   if pressed then
    if not self.held[name] then
     self.api.start(animator,self.keys[name])
     self.since[name],self.spent[name]=now,nil
    end
    if name=='Jump' and now and self.since[name] and now-self.since[name]>=M.jumpPulse then
     if not self.spent[name] then self.spent[name]=true;self.api.stop(animator,self.keys[name]) end
    elseif not self.spent[name] then self.api.hold(animator,self.keys[name]) end
   elseif self.held[name] then
    if not self.spent[name] then self.api.stop(animator,self.keys[name]) end
    self.spent[name]=nil
   end
  end
  self.held[name]=pressed
 end
 local crouch=input.sneak or false
 if self.api.crouch then self.api.crouch(animator,crouch)
 elseif self.api.locomotion and self.held.crouch~=crouch then self.api.locomotion(animator,crouch) end
 self.held.crouch=crouch
 local use=input.use or false
 if self.api.use and self.held.use~=use then self.api.use(animator,use) end
 self.held.use=use
 local gadget=input.gadget or false
 if self.api.gadget and self.held.gadget~=gadget then self.api.gadget(gadget) end
 self.held.gadget=gadget
end
function M:release(animator)
 for name,pressed in pairs(self.held) do
  if pressed and animator then
   if name=='crouch' then
    if self.api.crouch then self.api.crouch(animator,false)
    elseif self.api.locomotion then self.api.locomotion(animator,false) end
   elseif name=='use' then
    if self.api.use then self.api.use(animator,false) end
   elseif name=='gadget' then
    if self.api.gadget then self.api.gadget(false) end
   elseif self.spent[name] then -- ya soltado al acabar el pulso de salto
   elseif name~='Jump' or not self.api.jump or not self.api.jump(false,true) then
    self.api.stop(animator,self.keys[name])
   end
  end
 end
 self.held,self.since,self.spent={},{},{}
end
return M
