-- Botones del mando del jugador 2: asignación, guardado y captura en el menú.
-- Sin objetos de Unreal; lo usan coop_gamepad.lua, main.lua y las pruebas.
local M={};M.__index=M
-- Botones de XInput que se pueden asignar. Start queda libre para cancelar.
M.buttons={
 {id='A',mask=0x1000,label='A'},{id='B',mask=0x2000,label='B'},
 {id='X',mask=0x4000,label='X'},{id='Y',mask=0x8000,label='Y'},
 {id='LB',mask=0x0100,label='LB'},{id='RB',mask=0x0200,label='RB'},
 {id='LT',trigger='left',label='LT'},{id='RT',trigger='right',label='RT'},
 {id='DPadUp',mask=0x0001,label='Cruceta arriba'},{id='DPadDown',mask=0x0002,label='Cruceta abajo'},
 {id='DPadLeft',mask=0x0004,label='Cruceta izquierda'},{id='DPadRight',mask=0x0008,label='Cruceta derecha'},
 {id='L3',mask=0x0040,label='L3'},{id='R3',mask=0x0080,label='R3'},
 {id='Back',mask=0x0020,label='Back'},
}
M.start=0x0010
local byId={}
for _,button in ipairs(M.buttons)do byId[button.id]=button end
M.actions={
 {id='jump',label='Saltar'},{id='grab',label='Agarrar'},
 {id='sneak',label='Agacharse'},{id='sprint',label='Correr'},
 {id='use',label='Usar / lanzar'},{id='gadget',label='Linterna / control remoto'},
 {id='call',label='Gritar / llamar'},{id='assist',label='Ofrecer la mano'},
}
M.defaults={jump='A',grab='RT',sneak='LT',sprint='X',use='Y',gadget='B',call='DPadUp',assist='LB'}
local threshold=30

function M.pretty(id)return byId[id] and byId[id].label or id end

-- Lectura cruda: {buttons=bitmask, left=gatillo, right=gatillo}.
function M.held(raw,id)
 local button=byId[id]
 if not raw or not button then return false end
 if button.trigger then return (raw[button.trigger] or 0)>threshold end
 return ((raw.buttons or 0)&button.mask)~=0
end
local function anyHeld(raw)
 if not raw then return false end
 for _,button in ipairs(M.buttons)do if M.held(raw,button.id) then return true end end
 return ((raw.buttons or 0)&M.start)~=0
end

function M.new(data)
 local self=setmetatable({bindings={},selected=1,revision=0,actions=M.actions},M)
 self:reset()
 local any=false
 for id,value in (data or ''):gmatch('pad%.p2%.([%w_]+)=([%w]+)')do
  local known=false
  for _,action in ipairs(M.actions)do if action.id==id then known=true end end
  if known and byId[value] then self.bindings[id]=value;any=true end
 end
 -- Dos acciones en el mismo botón: archivo dañado, se vuelve a lo predeterminado.
 local used={}
 for _,action in ipairs(M.actions)do
  local value=self.bindings[action.id]
  if used[value] then self:reset();any=false;break end
  used[value]=true
 end
 self.custom=any and not self:isDefault()
 return self
end
function M:isDefault()
 for _,action in ipairs(self.actions)do if self.bindings[action.id]~=M.defaults[action.id] then return false end end
 return true
end
function M:reset()
 for _,action in ipairs(self.actions)do self.bindings[action.id]=M.defaults[action.id] end
 self.custom=false;self.capture=nil;self.armed=false
 self.hint='Selecciona una acción y pulsa Enter';self.revision=self.revision+1
end
function M:serialize()
 local lines={}
 for _,action in ipairs(self.actions)do lines[#lines+1]='pad.p2.'..action.id..'='..self.bindings[action.id] end
 return table.concat(lines,'\n')..'\n'
end
-- Si el botón ya tenía otra acción, las dos se intercambian: con pocos botones
-- así nunca se queda una acción sin botón.
function M:assign(id,button)
 if not byId[button] then return false,'Botón no reconocido' end
 local previous=self.bindings[id]
 if previous==nil then return false,'Botón no reconocido' end
 for _,action in ipairs(self.actions)do
  if action.id~=id and self.bindings[action.id]==button then self.bindings[action.id]=previous end
 end
 self.bindings[id]=button
 self.custom=not self:isDefault()
 self.hint='Guardado: '..M.pretty(button);self.revision=self.revision+1
 return true
end
-- Lo que el juego espera de un mando, con los botones de este jugador.
function M:map(raw,sample)
 local out={x=sample.x,y=sample.y,aimX=sample.aimX,aimY=sample.aimY,neutral=sample.neutral}
 for _,action in ipairs(self.actions)do out[action.id]=M.held(raw,self.bindings[action.id]) end
 return out
end
-- Estado de las teclas del menú y del mando de P2 en este instante.
local function snapshot(down,raw)
 local current={}
 for _,name in ipairs({'Up','Down','Enter','Escape','BackSpace'})do current[name]=down and down(name) or false end
 local pad={Up=M.held(raw,'DPadUp'),Down=M.held(raw,'DPadDown'),Enter=M.held(raw,'A'),Back=M.held(raw,'B'),
  Start=raw~=nil and ((raw.buttons or 0)&M.start)~=0}
 for name,value in pairs(pad)do current['pad'..name]=value end
 for _,button in ipairs(M.buttons)do current['raw'..button.id]=M.held(raw,button.id) end
 return current
end
-- Lo que ya estaba pulsado al abrir la página no cuenta como pulsación nueva.
function M:open(down,raw)
 self.capture=nil;self.armed=false;self.previous=snapshot(down,raw)
 self.hint='Selecciona una acción y pulsa Enter';self.revision=self.revision+1
end
-- Última fila: volver a los botones predeterminados.
function M:rowCount()return #self.actions+1 end
function M:beginCapture(index)
 self.selected=index
 if index>#self.actions then
  self:reset();self.selected=index
  self.hint='Botones predeterminados';self.revision=self.revision+1
  return 'saved'
 end
 self.capture=self.actions[index].id;self.armed=false
 self.hint='Pulsa el nuevo botón en el mando del jugador 2; Esc o Start cancela';self.revision=self.revision+1
end
-- down(name): teclas del menú (Up, Down, Enter, Escape, BackSpace) ya combinadas
-- con el mando de P1. raw: lectura del mando de P2, o nil si no hay.
function M:tick(down,raw)
 -- El mando de P2 también recorre la lista: cruceta, A para cambiar y B para salir.
 local current=snapshot(down,raw)
 local previous=self.previous or {}
 local function edge(name)return current[name] and not previous[name] end
 local function padEdge(name)return current['pad'..name] and not previous['pad'..name] end
 local result
 if self.capture then
  if not self.armed then
   -- Espera a que se suelte todo, incluida la A que abrió la captura.
   if not anyHeld(raw) and not current.Enter then self.armed=true end
   if edge('Escape') then self.capture=nil;self.hint='Cambio cancelado';self.revision=self.revision+1 end
  elseif edge('Escape') or padEdge('Start') then
   self.capture=nil;self.hint='Cambio cancelado';self.revision=self.revision+1
  elseif raw==nil then
   self.capture=nil;self.hint='El mando del jugador 2 no está conectado';self.revision=self.revision+1
  else
   for _,button in ipairs(M.buttons)do
    if current['raw'..button.id] and not previous['raw'..button.id] then
     self:assign(self.capture,button.id)
     self.capture=nil;result='saved'
     break
    end
   end
  end
 elseif edge('Escape') or edge('BackSpace') or padEdge('Back') then result='back'
 elseif edge('Up') or padEdge('Up') then self.selected=(self.selected-2)%self:rowCount()+1;self.revision=self.revision+1
 elseif edge('Down') or padEdge('Down') then self.selected=self.selected%self:rowCount()+1;self.revision=self.revision+1
 elseif edge('Enter') or padEdge('Enter') then
  result=self:beginCapture(self.selected)
 end
 self.previous=current
 return result
end
return M
