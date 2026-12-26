-- P1 uses Unreal's native controller input. P2 uses the existing Mono driver.
local Pad = {}
Pad.__index = Pad

local function stick(x, y, deadzone)
 local magnitude = math.sqrt(x*x + y*y)
 deadzone = deadzone or 7849
 if magnitude <= deadzone then return 0, 0 end
 local strength = (math.min(magnitude, 32767) - deadzone) / (32767 - deadzone)
 return strength*x/magnitude, strength*y/magnitude
end

function Pad.new(read, mapsSettings, owner, log)
 return setmetatable({read=read, mapsSettings=mapsSettings, owner=(owner==2 or owner==3) and owner or 1,
  log=log, nextScan=0, devices={}}, Pad)
end

function Pad:restore()
 if self.originalOffset ~= nil then
  self.mapsSettings().bOffsetPlayerGamepadIds = self.originalOffset
  self.originalOffset = nil
 end
 self.routed,self.primarySlot,self.secondSlot=nil,nil,nil
 self.pendingRoute,self.neutralSince=nil,nil
end

local function readDevice(read,slot)
 local x,y,buttons,left,right,cameraX,cameraY=read(slot)
 if x==nil then return end
 local moveX, moveY = stick(x, y)
 -- Palanca derecha: apuntar (zona muerta de XInput para el pulgar derecho).
 local aimX, aimY = stick(cameraX or 0, cameraY or 0, 8689)
 return {
  x=moveX, y=moveY, aimX=aimX, aimY=aimY, jump=(buttons & 0x1000)~=0,
  sprint=(buttons & 0x4000)~=0, use=(buttons & 0x8000)~=0, gadget=(buttons & 0x2000)~=0,
  sneak=left>30, grab=right>30, assist=(buttons & 0x0100)~=0, call=(buttons & 0x0001)~=0,
  neutral=moveX==0 and moveY==0 and buttons==0 and left<=30 and right<=30
   and cameraX*cameraX+cameraY*cameraY<=8689*8689,
  raw={buttons=buttons,left=left,right=right},
 }
end

local function firstConnected(devices,from)
 for slot=from,3 do if devices[slot] then return slot end end
end

function Pad:poll(now)
 local discover=now>=self.nextScan
 if discover then self.nextScan=now+.5 end
 local devices=self.devices
 for slot=0,3 do
  local old=devices[slot]
  if discover or old then
   local sample=readDevice(self.read,slot)
   devices[slot]=sample
   if (sample~=nil)~=(old~=nil) then
    self.log((sample and 'Mando XInput detectado, canal ' or 'Mando XInput desconectado, canal ')..(slot+1))
   end
  end
 end
 if not devices[self.slot] then self.slot=firstConnected(devices,0) end
 if not devices[self.primarySlot] then self.primarySlot=nil end
 if not devices[self.secondSlot] then self.secondSlot=nil end
end

function Pad:update(now, inCoop, hasSecond, foreground)
 if not self.read then return end
 if self.lastTime and now < self.lastTime then
  self.nextScan = 0
  self.neutralSince = nil
 end
 self.lastTime = now
 self.foreground = foreground
 self:poll(now)
 if not inCoop then
  self:restore()
  return
 end

 local primary,secondary,offset
 local devices=self.devices
 if self.owner==3 then
  primary=devices[0] and 0 or nil
  if hasSecond then
   secondary=(self.secondSlot and self.secondSlot>0 and self.secondSlot) or firstConnected(devices,1)
  end
  offset=false
 else
  offset=self.owner==2 and not not hasSecond
  if offset then secondary=self.slot else primary=self.slot end
 end
 if not hasSecond then self.secondSlot=nil end
 if self.routed==offset and self.primarySlot==primary and self.secondSlot==secondary then
  self.pendingRoute,self.neutralSince=nil,nil
  return
 end
 local pending=self.pendingRoute
 if not pending or pending.primary~=primary or pending.second~=secondary or pending.offset~=offset then
  self.pendingRoute={primary=primary,second=secondary,offset=offset}
  self.neutralSince=nil
 end
 local oldFirst,oldSecond=devices[self.primarySlot],devices[self.secondSlot]
 local newFirst,newSecond=devices[primary],devices[secondary]
 local primaryChanges=self.routed~=offset or self.primarySlot~=primary
 local secondChanges=self.routed~=offset or self.secondSlot~=secondary
 -- Wait only for the affected pads, so reconnecting P2 does not interrupt P1.
 if (primaryChanges and ((oldFirst and not oldFirst.neutral) or (newFirst and not newFirst.neutral)))
  or (secondChanges and ((oldSecond and not oldSecond.neutral) or (newSecond and not newSecond.neutral))) then
  self.neutralSince = nil
  return
 end
 self.neutralSince = self.neutralSince or now
 if (oldFirst or oldSecond or newFirst or newSecond) and now-self.neutralSince<.1 then return end

 local settings = self.mapsSettings()
 if self.originalOffset == nil then self.originalOffset = settings.bOffsetPlayerGamepadIds end
 settings.bOffsetPlayerGamepadIds=offset
 self.routed,self.primarySlot,self.secondSlot=offset,primary,secondary
 self.pendingRoute,self.neutralSince=nil,nil
 if primary or secondary then
  self.log('Mandos: P1='..(primary and (primary+1) or 'teclado')..' P2='..(secondary and (secondary+1) or 'teclado'))
 end
end

-- Canal del mando que tendrá P2 según la asignación, aunque el cooperativo
-- todavía no lo haya desviado. nil: P2 juega con el teclado.
function Pad:p2Slot()
 if not self.read then return nil end
 if self.owner==2 then return self.slot end
 if self.owner==3 then
  if self.secondSlot and self.devices[self.secondSlot] then return self.secondSlot end
  return firstConnected(self.devices,1)
 end
end
function Pad:raw(slot)
 local sample=slot and self.devices[slot]
 return sample and sample.raw
end

-- Botones de los menús, leídos del mando sin pasar por el juego: con una pantalla abierta el
-- juego se los da a ella y el jugador no siempre los ve pulsados.
local menuButtons={Gamepad_FaceButton_Bottom=0x1000,Gamepad_FaceButton_Right=0x2000,
 Gamepad_DPad_Up=0x0001,Gamepad_DPad_Down=0x0002,Gamepad_DPad_Left=0x0004,Gamepad_DPad_Right=0x0008}
local menuStick={Gamepad_LeftStick_Up={'y',1},Gamepad_LeftStick_Down={'y',-1},
 Gamepad_LeftStick_Left={'x',-1},Gamepad_LeftStick_Right={'x',1}}
local function menuHeld(sample,name)
 if not sample then return false end
 local axis=menuStick[name]
 if axis then return sample[axis[1]]*axis[2]>.5 end
 return menuButtons[name]~=nil and (sample.raw.buttons & menuButtons[name])~=0
end
-- El mando que maneja los menús del juego: el primero, si no está desviado a P2.
function Pad:menuDown(name) return menuHeld(not self.routed and self.devices[0],name) end
-- El de P2 cuando el juego ya no se lo da a los menús de P1.
function Pad:p2MenuDown(name)
 local slot=(self.routed or self.owner==3) and self:p2Slot()
 return menuHeld(slot and self.devices[slot],name)
end

function Pad:forRole(role)
 if role==1 then return self.devices[self.primarySlot] end
 local sample=self.devices[self.secondSlot]
 -- Los botones de P2 siguen su propia asignación (coop_padbindings.lua).
 if sample and self.bindings and sample.raw then
  sample.mapped=sample.mapped or self.bindings:map(sample.raw,sample)
  return sample.mapped
 end
 return sample
end

function Pad:input()
 local sample=self:forRole(2)
 if not sample then return nil end
 if not self.foreground then return {x=0,y=0,aimX=0,aimY=0} end
 return sample
end

return Pad
