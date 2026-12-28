-- El menú Multijugador por dentro: qué hace cada opción de cada página, el cursor, la espera de
-- una tecla nueva, los sombreros y los sonidos. Lo que se ve lo ponen native_page (con los
-- botones del juego) o coop_ui (dibujado); main.lua lo crea y llama a update en cada vuelta.
local Menu=require('coop_menu')
local Separation=require('coop_separation')
local UISound=require('ui_sound')
local Control={};Control.__index=Control

-- Deja de esperar la tecla o el botón que se iba a asignar.
local function cancelCapture(state)
 state.controls.capture,state.padControls.capture=nil,nil
 if state.tp.controls then state.tp.controls.capture=nil end
end
local function capturing(state)
 return state.controls.capture~=nil or state.padControls.capture~=nil
  or (state.tp.controls~=nil and state.tp.controls.capture~=nil)
end

-- Lo que el botón Multijugador del juego (game_menu) puede preguntar y pedir. Se crea antes que
-- el resto del menú: toggle se busca al usarlo.
function Control.entry(state,toggle)
 local function away() return state.menuPage=='hatsGame' or state.menuPage=='achievements' end
 return {
  open=function()if not state.menu then toggle()end end,
  close=function()if state.menu then toggle()end end,
  isOpen=function()return state.menu==true end,
  back=function()
   if not state.menu or state.menuPage=='home' or away() then return false end
   cancelCapture(state)
   state.menuPage=Menu.parentPage(state.menuPage)
   return true
  end,
  capturing=function()return capturing(state)end,
  busy=function()return state.menu==true and (away() or (state.native~=nil and state.native:busy()))end,
  achievementsClosed=function()if state.menu and state.menuPage=='achievements' then state.menuPage='home' end end}
end

-- o: state, live, log, p1, menuDown(pc,tecla), save, toggleCoop, clearSeparation, setSplit,
-- modCamera, syncAppearance y las piezas que el menú ajusta (native, ui, driver, controls,
-- tpControls, padControls, gamepad, hats, hatsMenu, charPanel, camera, separation,
-- sixAppearance, spawnNative, tpNative, online y gameMenu, que puede faltar).
function Control.new(o)
 local self=setmetatable({held={},homeCursor=1,heard={}},Control)
 for key,value in pairs(o) do self[key]=value end
 self.sound=UISound.new(o.live,o.log)
 if o.gameMenu then self:nativePages() end
 return self
end

-- El menú con los botones del propio juego: las mismas filas y acciones que el dibujado.
function Control:nativePages()
 local state=self.state
 state.native=require('native_page').new({kit=self.gameMenu,state=state,live=self.live,log=self.log,
  rows=Menu.rows,title=Menu.title,extra=Menu.extra,help=Menu.help,parent=Menu.parentPage,
  down=function(pc,name)return self.menuDown(pc,name) or self.gamepad:menuDown(name)end,
  pad=function(name)return state.menuPage=='controls' and state.controlsPad==true and self.gamepad:p2MenuDown(name)end,
  choose=function(action,pc)self:choose(action,self:bindingPage(),pc);self:syncControls(pc)end,
  adjust=function(turn,_,action)self:adjust(turn,action)end,
  capturing=function()return capturing(state)end,
  focused=function()return self.native:foreground()end})
end

function Control:toggle()
 local state=self.state
 state.menu,state.menuPage=not state.menu,'home'
 cancelCapture(state)
 self.driver:stop();self.log(state.menu and 'Menu abierto' or 'Menu cerrado')
end

function Control:on(page) return self.state.menu and self.state.menuPage==page end

function Control:go(page)
 self.state.menuPage=page
 self.driver:stop()
end

-------------------------------------------------------------------- Opciones de cada página
-- Six solo se puede elegir en el menú principal, sin partida cargada.
function Control:canSelectSix(pc)
 return self.spawnNative:gameState(pc)==4 -- EHeliosGameState::MainMenu
  and not (self.live(pc.Pawn) and pc.Pawn:GetFullName():find('BP_PlayerPawn_C',1,true))
end
function Control:sixLocked(pc) return self:on('extras') and not self:canSelectSix(pc) end

function Control:applyCamera()
 local state,camera=self.state,self.camera
 camera:stop()
 state.splitFlipped=false
 if state.cameraOriginal or (state.cameraMode~=3 and state.cameraMode~=4) then self.setSplit(self.p1(),false) end
 if camera.screen then camera.screen:close();camera.screen:reset();camera.screen.failed=nil end
 if self.modCamera() and state.enabled and self.native:ready() then camera:start() end
 self.clearSeparation()
 self.save()
end

local function go(page) return function(self) self:go(page) end end
local function flip(field)
 return function(self) self.state[field]=not self.state[field];self.save() end
end
local function cameraMode(mode)
 return function(self)
  -- Con el encuadre original puesto, las demás opciones de cámara quedan bloqueadas.
  if self.state.cameraOriginal or self.state.cameraMode==mode then return end
  self.state.cameraMode=mode
  self:applyCamera()
 end
end
-- Cámara desde la primera página: Compartida, Dividida (la última que se usó) o Dinámica.
function Control:turnCamera(turn)
 local state=self.state
 if state.cameraOriginal then return end
 local mode=state.cameraMode
 if mode==3 or mode==4 then self.lastSplit=mode end
 local choices={1,self.lastSplit or 4,5}
 local at=mode==1 and 1 or mode==5 and 3 or 2
 local new=choices[math.max(1,math.min(3,at+turn))]
 if new~=mode then cameraMode(new)(self) end
end
local function firstPerson(index)
 return function(self) if self.camera.firstPerson:option(index) then self.save() end end
end
local function padOwner(owner)
 return function(self) self.gamepad.owner=owner;self.save() end
end
local function sixStyle(field)
 return function(self) self.sixAppearance:cycle(field);self.state.sixAppearanceFailed=false;self.save() end
end
-- Todo menos «Al separarse» queda bloqueado con la distancia desactivada.
local function distance(allowed,change)
 return function(self)
  if not allowed(self.separation) then return end
  change(self.separation)
  self.clearSeparation();self.save()
 end
end

local pages={
 play={
  One=function(self) self.toggleCoop() end,
  Two=function(self) if self.state.online then self:go('online') end end},
 camera={One=cameraMode(1),Two=cameraMode(4),Three=cameraMode(3),Four=cameraMode(5),
  Five=function(self)
   self.state.cameraOriginal=not self.state.cameraOriginal
   self:applyCamera()
  end,
  Six=go('firstPerson')},
 firstPerson={One=firstPerson(1),Two=firstPerson(2),Three=firstPerson(3)},
 separation={
  One=distance(function()return true end,function(s)s:cycleMode()end),
  Two=distance(function(s)return s.enabled end,function(s)s:adjustTolerance(1,true)end),
  Three=distance(function(s)return s.enabled end,function(s)s.notice=not s.notice end),
  Four=distance(function(s)return s.mode==Separation.REGROUP end,function(s)s.tv=not s.tv end)},
 extras={One=flip('showStatus'),Two=flip('airRescue'),Three=flip('jumpAssist'),Four=go('compat'),
  Five=function(self,pc)
   local state=self.state
   if not self:canSelectSix(pc) then return end
   state.playAsSix=not state.playAsSix
   state.appearance.six=state.playAsSix and '1' or '0'
   state.sixAppearanceFailed=false
   self.save()
  end,
  Six=function(self)
   self.state.language=self.state.language=='en' and 'es' or 'en'
   self.save()
  end,
  Seven=flip('quickSpawn'),Eight=flip('collision')},
 compat={One=flip('eventRedirect'),
  Two=function(self)
   if self.state.native then self.state.native.failed=nil end
   flip('nativeMenu')(self)
  end},
 sixStyle={One=sixStyle('sixLook'),Two=sixStyle('sixOutfit')},
 gamepad={One=padOwner(1),Two=padOwner(2),Three=padOwner(3)},
 teleport={
  Three=function(self)
   if self.tpControls.capture then return end
   self.state.tp.effects=not self.state.tp.effects;self.save()
  end},
 home={One=function(self) if self.state.online then self:go('play') else self.toggleCoop() end end,Two=go('camera'),Four=go('extras'),Seven=go('gamepad'),Eight=go('separation'),
  Three=function(self,pc)
   -- Jugando como Six, la opción 3 personaliza a Dark Six en vez de los sombreros de Mono.
   if self.state.playAsSix then self:go('sixStyle') return end
   if not pc then return end
   if self.hatsMenu:open(pc,self.hats:selected()) then self:go('hatsGame') return end
   self:go('hats')
   self.hats:open(function(key)return self.menuDown(pc,key)end)
  end,
  Five=function(self,pc)
   -- «Controles del jugador 2»: botones del mando si P2 tiene uno asignado; si no, teclas.
   if pc then self.state.controlsPad=nil;self:go('controls') end
  end,
  Six=function(self,pc)
   if not pc then return end
   self.tpNative.primary=nil
   if self.tpControls:reconcile() then self.save() end
   self:go('teleport')
   self.tpControls:open(function(name)return self.menuDown(pc,name)end)
  end,
  Nine=function(self,pc)
   -- El menú Multijugador se cierra mientras está abierta la pantalla de logros
   -- y se vuelve a abrir al salir de ella.
   if pc and self.gameMenu and self.gameMenu:openFromMultiplayer(pc) then self.driver:stop() end
  end}}

-- La opción número name (One…Nine) de la página abierta.
function Control:press(name)
 local page=self.state.menu and pages[self.state.menuPage]
 local option=page and page[name]
 if option then option(self,self.p1()) end
end

-- F7 activa el cooperativo jugando, y también en las páginas que hablan de él.
function Control:coopKey()
 if not self.state.menu or self:on('home') or self:on('play') or self:on('gamepad') then self.toggleCoop() end
end

function Control:chooseHat(pc)
 if self.hats:choose(self.driver.pc,self.driver.pawn,pc) then self.save() end
end

-- Elegir una fila o una de las indicaciones de abajo. config son las teclas de la página abierta.
function Control:choose(action,config,pc)
 local state,hats=self.state,self.hats
 if action=='confirm' then
  -- Botón «Confirmar» de las indicaciones: la fila elegida de la página.
  if Menu.cursorPages[state.menuPage] then
   local row=Menu.rows(state)[state.menuCursor or 1]
   if not row or row.disabled then return end
   action=row.action
  elseif config then
   if not config.capture then action=config.selected else return end
  elseif state.menuPage=='hats' then action=hats.cursor
  else return end
 end
 if action=='close' or (action=='back' and state.menuPage=='home') then self:toggle()
 elseif action=='back' then
  cancelCapture(state)
  state.menuPage=Menu.parentPage(state.menuPage)
 elseif type(action)=='number' then
  if config and not config.capture then
   if config:beginCapture(action)=='saved' then self.save() end
  elseif state.menuPage=='hats' then
   hats.cursor=action
   self:chooseHat(pc)
  end
 elseif action=='hatUp' or action=='hatDown' then
  local direction=action=='hatUp' and -1 or 1
  hats.cursor=(hats.cursor-1+direction)%#hats.options+1
  hats.revision=hats.revision+1
 else self:press(action) end
end

-- Izquierda / derecha en una fila que se ajusta poco a poco, sin dar la vuelta.
function Control:adjust(turn,action)
 if self.state.menuPage=='home' then
  if action=='Two' then self:turnCamera(turn) end
 elseif self.state.menuPage=='separation' then
  self.separation:adjustTolerance(turn,false);self.clearSeparation();self.save()
 elseif self.state.menuPage=='firstPerson' then
  self.camera.firstPerson:adjustFov(turn,false);self.save()
 end
end

-------------------------------------------------------------------- Teclas y botones que se asignan
-- El mando también recorre las listas (sombreros, teclas, teletransporte).
local padAlias={Up={'Gamepad_DPad_Up','Gamepad_LeftStick_Up'},Down={'Gamepad_DPad_Down','Gamepad_LeftStick_Down'},
 Enter={'Gamepad_FaceButton_Bottom'}}
function Control:any(pc,names)
 for _,name in ipairs(names)do if self.menuDown(pc,name) then return true end end
 return false
end
function Control:listKey(pc,name,capture)
 return self.menuDown(pc,name) or (not capture and self:any(pc,padAlias[name] or {}))
end

-- Teclas o botones que se asignan en la página abierta.
function Control:bindingPage()
 local state=self.state
 if state.menuPage=='controls' then return state.controlsPad and self.padControls or self.controls end
 return state.menuPage=='teleport' and self.tpControls or nil
end

-- «Controles del jugador 2»: botones si P2 tiene mando y teclas si no. Se revisa al entrar y
-- si el mando se conecta o desconecta con la página abierta.
function Control:syncControls(pc)
 local state=self.state
 local slot=self:on('controls') and self.gamepad:p2Slot() or nil
 state.controlsSlot=slot
 if not self:on('controls') or state.controlsPad==(slot~=nil) then return end
 state.controlsPad=slot~=nil
 self.controls.capture,self.padControls.capture=nil,nil
 local function key(name)return self:listKey(pc,name)end
 if state.controlsPad then self.padControls:open(key,self.gamepad:raw(slot)) else self.controls:open(key) end
end

function Control:bindingTick(pc,config,nativePage)
 local state=self.state
 local hover=state.menuHover
 -- La fila bajo el mouse queda elegida al momento, como en las demás páginas.
 if type(hover)=='number' and not config.capture and hover<=(config.rowCount and config:rowCount() or #config.actions)
  and config.selected~=hover then
  config.selected=hover;config.revision=config.revision+1
 end
 local function down(name)
  if name=='LeftMouseButton' and (hover=='back' or hover=='close' or (nativePage and state.native:overBack())) then return false end
  return self:listKey(pc,name,config.capture~=nil)
 end
 local result=config:tick(down,config==self.padControls and self.gamepad:raw(state.controlsSlot) or nil)
 if result=='saved' then self.save()
 elseif result=='back' then state.menuPage='home' end
end

-------------------------------------------------------------------- Cursor
function Control:edge(name,now)
 local was=self.held[name]
 self.held[name]=now
 return now and not was
end

-- Arriba / abajo y Enter (o cruceta / palanca y A), como en el menú del juego. Devuelve lo elegido.
function Control:cursor(pc,choice)
 local state=self.state
 local rows=Menu.rows(state)
 if state.menuHover then
  for i,row in ipairs(rows)do if row.action==state.menuHover then state.menuCursor=i end end
 end
 local function turn(more,less)
  return (self:edge(more,self:any(pc,{more,'Gamepad_DPad_'..more,'Gamepad_LeftStick_'..more})) and 1 or 0)
   -(self:edge(less,self:any(pc,{less,'Gamepad_DPad_'..less,'Gamepad_LeftStick_'..less})) and 1 or 0)
 end
 local cursor=math.max(1,math.min(state.menuCursor or 1,#rows))
 local step=turn('Down','Up')
 if step~=0 then
  for _=1,#rows do
   cursor=(cursor-1+step)%#rows+1
   if not rows[cursor].disabled then break end
  end
 end
 state.menuCursor=cursor
 local row=rows[cursor]
 local usable=row and not row.disabled
 local side=turn('Right','Left')
 if side~=0 and usable and row.adjust then self:adjust(side,row.action) end
 if self:edge('confirm',self:any(pc,{'Enter','Gamepad_FaceButton_Bottom'})) and not choice and usable then return row.action end
 return choice
end

-------------------------------------------------------------------- Sombreros
function Control:dressed(pc,what)
 self.log(what)
 if self.live(self.driver.pawn) then self.syncAppearance(self.driver.pc,self.driver.pawn,pc) end
 self.save()
end

-- La pantalla de sombreros del propio juego, con la columna «Personaje» a su derecha.
function Control:hatsScreen(pc)
 if not self:on('hatsGame') then
  self.charPanel:hide()
  -- Menú cerrado con la pantalla abierta: se devuelve a P1 su sombrero.
  if not self.state.menu and self.hatsMenu:active() then self.hatsMenu:restore();self.hatsMenu.session=nil end
  return
 end
 if self.charPanel:show(pc) then
  local character=self.charPanel:tick(function(key)return self.menuDown(pc,key)end)
  if character then self:dressed(pc,'Personaje P2 guardado: '..character) end
 end
 local result=self.hatsMenu:tick()
 if result==nil then return end
 if result then
  self.hats.preferences.hat=result
  self:dressed(pc,'Sombrero P2 guardado: '..result)
 end
 self.state.menuPage='home'
 self.charPanel:hide()
end

function Control:hatsList(pc)
 local result=self.hats:tick(function(key)return self:listKey(pc,key)end)
 if result=='back' then self.state.menuPage='home'
 elseif result=='apply' then self:chooseHat(pc) end
end

-------------------------------------------------------------------- Bucle
-- Sonido del menú del juego al pasar el mouse por otra opción o moverse con flechas / cruceta.
function Control:focusSound(pc,quiet)
 local state,was=self.state,self.heard
 local page,hover=state.menu and state.menuPage or nil,state.menuHover
 local selected=page and table.concat({tostring(state.menuCursor),tostring(self.hats.cursor),tostring(self.controls.selected),
  tostring(self.tpControls.selected),tostring(self.padControls.selected)},'|')
 if page and page==was.page and not quiet
  and ((hover and hover~=was.hover) or (not hover and not was.hover and selected~=was.selected)) then
  self.sound:play('focus',pc)
 end
 self.heard={page=page,hover=hover,selected=selected}
end

-- fg: el juego tiene el foco de Windows.
function Control:update(pc,fg)
 local state=self.state
 local page=state.menuPage
 -- La página nativa se ocupa de las flechas, Enter, el ratón y los sonidos.
 local nativePage=state.native and state.native:covers()
 local drawn=fg and not nativePage
 local choice=self.ui:menuPointer(pc,state,state.menu and self.menuDown(pc,'LeftMouseButton'),fg,
  self.native.api and self.native.api.menu_pointer)
 if not state.menu then self.lastPage,self.homeCursor=nil,1
 elseif page~=self.lastPage then
  -- Al volver a la primera página se recupera la opción de la que se salió.
  if self.lastPage=='home' then self.homeCursor=state.menuCursor end
  state.menuCursor=page=='home' and self.homeCursor or 1
  self.lastPage=page
 end
 if state.menu and drawn and Menu.cursorPages[page] then choice=self:cursor(pc,choice) end
 self:syncControls(pc)
 local config=self:bindingPage()
 -- Con la página nativa solo queda aquí la espera de la tecla o el botón nuevo.
 if state.menu and config and fg and (config.capture or not nativePage) then self:bindingTick(pc,config,nativePage) end
 if state.menu and drawn and Menu.cursorPages[state.menuPage] and state.menuPage~='home' and self.menuDown(pc,'BackSpace') then
  state.menuPage=Menu.parentPage(state.menuPage)
 end
 if self:on('online') and fg and self.online:menuTick(function(key)return self.menuDown(pc,key)end)=='back' then state.menuPage='play' end
 self:hatsScreen(pc)
 if self:on('hats') and drawn then self:hatsList(pc) end
 self:focusSound(pc,not drawn)
 if state.menu and state.menuPage==page and choice then
  if choice~='close' then self.sound:play('click',pc) end
  self:choose(choice,config,pc)
 end
 if state.native then state.native:sync(pc) end
end

return Control
