-- Páginas del menú Multijugador hechas con los botones del propio juego.
-- Prueba: Extras y su submenú Compatibilidad. Las demás páginas las dibuja coop_ui.
--
-- La página es un HeliosMenuWidget con HeliosButtons, apilado en el gestor de menús del
-- juego encima de la pantalla vacía de Multijugador (game_menu, buildShield). El fundido,
-- el foco, las flechas, la cruceta, el ratón y los sonidos son los del juego. Lo que dice
-- cada fila y lo que hace sale de coop_menu.rows y de las mismas acciones que la página
-- dibujada. Si algo falla, la página dibujada vuelve sola.
local Locale=require('coop_locale')
local Page={}
Page.__index=Page

Page.pages={extras=true,compat=true}
local POOL=9 -- filas de la página más larga del menú
local VISIBLE,COLLAPSED=0,1
local LEFT,CENTER,RIGHT=1,2,3               -- EHorizontalAlignment
local NAV_LEFT,NAV_RIGHT,NAV_UP,NAV_DOWN=0,1,2,3 -- EUINavigation
local STOP=3                                -- EUINavigationRule
local SIDE=640                              -- ancho de cada mitad de una fila
local ROW_SIZE=42                           -- letra de las filas: la del botón del juego, si no es mayor
local OPEN_LIMIT,CLOSE_LIMIT,SETTLE_LIMIT,FOCUS_LIMIT=1.5,1.5,1,2.5
-- Valores del menú del juego del que se viene: así la página se comporta igual.
local MENU_FIELDS={'mFadeTime','mShowMouseCursor','mShouldPlayBackSound','mForceFocusOnButtonPanel','mFlowDirection'}
local BUTTON_FIELDS={'mFadeTime','mMinScale','mMaxScale','mPressedScale','mPressedFadeTime','mMinOpacity','mMaxOpacity',
 'mShouldPlayClickSound'}

-- o: kit (game_menu), state, live, log, rows(state), title(page), choose(accion,pc),
--    down(pc,tecla), focused(), version, clock
function Page.new(o)
 return setmetatable({o=o,kit=o.kit,state=o.state,live=o.live,log=o.log or function()end,
  clock=o.clock or os.clock,held={},memory={},lost=0},Page)
end

local function ask(object,method)
 local ok,value=pcall(function() return object[method](object) end)
 if ok then return value end
end

-------------------------------------------------------------------- Estado
-- Página que toca mostrar con botones del juego, o nil.
function Page:wanted()
 local s=self.state
 if not (s.menu and s.nativeMenu and not self.failed and Page.pages[s.menuPage]) then return nil end
 -- Sin la pantalla de Multijugador apilada en el menú del juego no hay dónde ponerla.
 local multi=self.kit.multi
 if not multi or multi.failed or multi.overlay then return nil end
 return s.menuPage
end

-- Hay una página nativa en marcha: game_menu espera antes de tocar su pila.
function Page:busy() return self.phase~=nil end

-- coop_ui no dibuja y main no lee flechas ni Enter mientras la página nativa manda.
function Page:covers()
 if self.phase=='settling' then return self:wanted()~=nil end
 return self.phase~=nil
end

function Page:shown()
 local s=self.screen
 return s~=nil and self.live(s.widget) and self.kit.shown(s.widget)
end

-- ¿Está la página arriba del todo? nil si el juego no lo dice.
function Page:onTop()
 local ok,top=pcall(function()
  local layer=self.screen.widget:GetLayerWidget()
  local mine,count=self.screen.widget:GetAddress(),layer:WidgetCount()
  for _,i in ipairs({count-1,0})do
   local w=layer:GetWidgetAt(i)
   if self.live(w) and w:GetAddress()==mine then return true end
  end
  return false
 end)
 if ok then return top end
end

-------------------------------------------------------------------- Construcción
local function copy(from,to,fields)
 local parts={}
 for _,name in ipairs(fields)do
  pcall(function()
   local value=from[name]
   if type(value)=='number' or type(value)=='boolean' then
    to[name]=value
    parts[#parts+1]=name..'='..tostring(value)
   end
  end)
 end
 return table.concat(parts,' ')
end

function Page:build(pc)
 local kit=self.kit
 local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
 local w=lib:Create(pc,StaticFindObject('/Script/Helios.HeliosMenuWidget'),pc)
 assert(self.live(w),'no se pudo crear la página')
 local tree=w.WidgetTree
 if not self.live(tree) then
  tree=StaticConstructObject(StaticFindObject('/Script/UMG.WidgetTree'),w)
  w.WidgetTree=tree
 end
 local function new(class) return StaticConstructObject(StaticFindObject('/Script/UMG.'..class),tree) end
 local base=kit.gameFont and tonumber(kit.gameFont.size) or 36
 local function text(size,alpha) return kit:style(kit:makeText(tree,nil,'',size),size/base,alpha) end
 local root=new('CanvasPanel')
 tree.RootWidget=root
 -- Un elemento suelto en el lienzo: punto de la pantalla (0 a 1) y lado por el que se ancla.
 local function pin(widget,x,y,align)
  local slot=root:AddChildToCanvas(widget)
  slot:SetAnchors({Minimum={X=x,Y=y},Maximum={X=x,Y=y}})
  slot:SetAlignment({X=align,Y=0})
  slot:SetAutoSize(true)
  return slot
 end
 local shade=new('Image')
 shade:SetColorAndOpacity({R=0,G=0,B=0,A=.62})
 local full=root:AddChildToCanvas(shade)
 full:SetAnchors({Minimum={X=0,Y=0},Maximum={X=1,Y=1}})
 full:SetOffsets({Left=0,Top=0,Right=0,Bottom=0})
 local screen={widget=w,tree=tree,rows={},byAddress={}}
 screen.title=text(66)
 pin(screen.title,.5,.075,.5)
 local line=new('Image')
 line:SetColorAndOpacity({R=.93,G=.93,B=.93,A=.7})
 local under=pin(line,.5,.162,.5)
 under:SetAutoSize(false)
 under:SetSize({X=250,Y=3})
 local version=text(26,.5)
 version:SetText(FText(self.o.version or ''))
 pin(version,.97,.03,1)
 -- La nota va debajo de la lista, en la misma columna: así nunca se pisan. En la lista solo
 -- hay botones, porque es el ButtonPanel que recorre el juego.
 local column,list=new('VerticalBox'),new('VerticalBox')
 pin(column,.5,.195,.5)
 column:AddChildToVerticalBox(list):SetHorizontalAlignment(CENTER)
 screen.list=list
 screen.note=text(28,.55)
 local below=column:AddChildToVerticalBox(screen.note)
 below:SetHorizontalAlignment(CENTER)
 below:SetPadding({Left=0,Top=18,Right=0,Bottom=0})
 screen.hint=text(28,.85)
 pin(screen.hint,.955,.915,1)

 local host=kit.multi and kit.multi.host
 local model
 pcall(function() model=host.ButtonSettings end)
 if not self.live(model) then model=nil end
 local look=''
 local function half(box,align,pad)
  local size=new('SizeBox')
  size:SetWidthOverride(align==CENTER and SIDE*2 or SIDE)
  box:AddChildToHorizontalBox(size)
  local block=text(math.min(ROW_SIZE,base))
  local slot=size:AddChild(block)
  pcall(function() slot:SetHorizontalAlignment(align) end)
  pcall(function() slot:SetPadding(pad) end)
  return size,block
 end
 local function row(index,gap)
  local button=StaticConstructObject(StaticFindObject('/Script/Helios.HeliosButton'),tree)
  assert(self.live(button),'no se creó el botón '..index)
  if model then look=copy(model,button,BUTTON_FIELDS) end
  local box=new('HorizontalBox')
  local r={index=index,button=button}
  r.left,r.label=half(box,RIGHT,{Left=0,Top=0,Right=24,Bottom=0})
  r.right,r.value=half(box,LEFT,{Left=24,Top=0,Right=0,Bottom=0})
  r.whole,r.plain=half(box,CENTER,{Left=0,Top=0,Right=0,Bottom=0})
  button:SetContent(box)
  local slot=list:AddChildToVerticalBox(button)
  slot:SetHorizontalAlignment(CENTER)
  slot:SetPadding({Left=0,Top=gap or 2,Right=0,Bottom=2})
  screen.byAddress[button:GetAddress()]=r
  return r
 end
 for i=1,POOL do screen.rows[i]=row(i) end
 screen.back=row(POOL+1,26)
 screen.back.data={action='back'}
 w.ButtonPanel=list
 local from=self.live(host) and copy(host,w,MENU_FIELDS) or ''
 pcall(function() screen.fadeTime=w.mFadeTime end)
 self.screen=screen
 self.log('Página nativa: creada; menú del juego: '..from..'; botón del juego: '..look)
 return screen
end

-------------------------------------------------------------------- Contenido
local function put(block,cache,key,value)
 if cache[key]==value then return end
 cache[key]=value
 block:SetText(FText(value))
end

function Page:fill(r,data,label,value)
 r.data=data
 local kind=value and 'pair' or 'plain'
 if r.kind~=kind then
  r.kind=kind
  r.left:SetVisibility(value and VISIBLE or COLLAPSED)
  r.right:SetVisibility(value and VISIBLE or COLLAPSED)
  r.whole:SetVisibility(value and COLLAPSED or VISIBLE)
 end
 if value then put(r.label,r,'labelText',label);put(r.value,r,'valueText',value)
 else put(r.plain,r,'plainText',label) end
 local dim=data.disabled==true
 if r.dim~=dim then
  r.dim=dim
  for _,block in ipairs({r.label,r.value,r.plain})do
   block:SetOpacity(dim and .35 or 1)
  end
 end
 if not r.on then r.on=true;r.button:SetVisibility(VISIBLE) end
end

function Page:refresh()
 local s,o=self.screen,self.o
 local language=self.state.language
 local function tr(message) return Locale.text(language,message) end
 local rows=o.rows(self.state)
 for i=1,POOL do
  local r,data=s.rows[i],rows[i]
  if data then self:fill(r,data,tr(data.label)..(data.chosen and '  ·' or ''),data.value)
  elseif r.on~=false then r.on=false;r.button:SetVisibility(COLLAPSED) end
 end
 self:fill(s.back,s.back.data,tr('Atrás'))
 put(s.title,s,'titleText',tr(o.title(self.page)))
 put(s.hint,s,'hintText','Enter / A  '..tr('Confirmar')..'      Esc / B  '..tr('Atrás'))
 local chosen=self.selected
 local note=chosen and chosen.on and chosen.data.note
 put(s.note,s,'noteText',note and Locale.notice(language,note) or '')
 if s.count~=#rows then s.count=#rows;self:link() end
end

-- Filas visibles, con Atrás al final.
function Page:order()
 local list={}
 for _,r in ipairs(self.screen.rows)do if r.on then list[#list+1]=r end end
 list[#list+1]=self.screen.back
 return list
end

-- Arriba y abajo en círculo. Izquierda y derecha no mueven el foco: cambian el valor.
function Page:link()
 local list=self:order()
 for i,r in ipairs(list)do
  local up,down=list[i-1] or list[#list],list[i+1] or list[1]
  local ok,err=pcall(function()
   r.button:SetNavigationRuleExplicit(NAV_UP,up.button)
   r.button:SetNavigationRuleExplicit(NAV_DOWN,down.button)
   r.button:SetNavigationRuleBase(NAV_LEFT,STOP)
   r.button:SetNavigationRuleBase(NAV_RIGHT,STOP)
  end)
  if not ok and not self.linkWarned then
   self.linkWarned=true
   self.log('Página nativa: flechas sin enlazar, quedan las del juego: '..tostring(err))
  end
 end
end

function Page:focus(r)
 if not r then return end
 self.selected=r
 pcall(function() r.button:SetKeyboardFocus() end)
end

-- Cambia de página sin tocar la pila del juego (Extras y Compatibilidad comparten pantalla).
function Page:turn(page)
 if self.page and self.selected then self.memory[self.page]=self.selected.index end
 self.page=page
 self.armed,self.pick,self.lastHover,self.lastFocus=false,nil,nil,nil
 local s=self.screen
 self.selected=nil
 self:refresh()
 local start=s.rows[self.memory[page] or 1]
 if not (start and start.on) then start=s.rows[1] end
 self:focus(start)
end

-------------------------------------------------------------------- Abrir y cerrar
function Page:open(pc,page)
 local now=self.clock()
 if not (self.screen and self.live(self.screen.widget)) then self:build(pc) end
 local w=self.screen.widget
 self.phase,self.openedAt,self.world='opening',now,pc:GetWorld()
 self.backAt,self.lostAt,self.hadFocus,self.tries,self.ticks,self.relinked,self.steady=nil,nil,false,0,0,false,nil
 self.fade,self.fadeAt=nil,now
 self.held={back=self:backDown(pc)}
 self:turn(page)
 self:link()
 pcall(function() w.mInitialFocusedItem=self.selected.button:GetFName() end)
 -- La pantalla vacía de Multijugador no se ve: que no retrase la entrada de la página.
 pcall(function() self.kit.shield.widget.mFadeTime=.05 end)
 local manager=self.kit:widgetManager()
 assert(manager,'sin WidgetManager')
 manager:PushMenuWidget(w)
end

-- La desapila el gestor del juego, solo si es la de arriba: así nunca se quita otra.
function Page:pop()
 local top=self:onTop()
 if top==nil then top=self:shown() end
 local manager=self.kit:widgetManager()
 return top and manager~=nil and self.live(self.world)
  and pcall(function() manager:PopMenuWidget(self.world) end)
end

function Page:fail(why)
 self.failed=true
 self.log('Página nativa: '..tostring(why)..'. Se usa la página dibujada.')
 local s=self.screen
 if s and self.live(s.widget) and not self:pop() then pcall(function() s.widget:RemoveFromParent() end) end
 self.screen=nil
 if self.phase then self.phase,self.closingAt='settling',self.clock() end
end

-- Quita la página. Con byGame la está quitando ya el juego con su propio «volver».
function Page:leave(byGame)
 self.phase,self.closingAt,self.forced='closing',self.clock(),false
 -- Si no se pudo desapilar, puede que el juego ya la esté fundiendo: se espera a que
 -- desaparezca y solo se arranca a la fuerza al pasar CLOSE_LIMIT.
 if not byGame then byGame=not self:pop() end
 self.log('Página nativa: '..tostring(self.page)..' cerrada '..(byGame and 'por el juego' or 'por el mod'))
end

-------------------------------------------------------------------- Entrada
function Page:any(pc,names)
 for _,name in ipairs(names)do if self.o.down(pc,name) then return true end end
 return false
end
local BACK={'Escape','BackSpace','Gamepad_FaceButton_Right'}
local ACCEPT={'Enter','SpaceBar','LeftMouseButton','Gamepad_FaceButton_Bottom'}
local SIDES={'Left','Right','Gamepad_DPad_Left','Gamepad_DPad_Right','Gamepad_LeftStick_Left','Gamepad_LeftStick_Right'}
function Page:backDown(pc) return self:any(pc,BACK) end

function Page:edge(name,now)
 local was=self.held[name]
 self.held[name]=now
 return now and not was
end

-- Aviso del gancho de HeliosButton:Clicked (game_menu). Devuelve true si el botón es de aquí.
function Page:clicked(address)
 local r=self.screen and self.screen.byAddress[address]
 if not r then return false end
 if not self.hooked then self.hooked=true;self.log('Página nativa: los clics llegan por el botón del juego') end
 self.pick=r
 return true
end

function Page:choose(r,pc)
 self.selected=r
 if r.data.disabled then return end
 self.o.choose(r.data.action,pc)
end

-- Fila elegida: la última que tomó el foco o la que se acaba de señalar con el ratón.
-- Si el aviso de clic del juego no llega nunca, vale soltar el botón (IsPressed).
function Page:watch(now,fg)
 local hover,focus
 for _,r in ipairs(self:order())do
  if ask(r.button,'IsHovered') then hover=r end
  if ask(r.button,'HasKeyboardFocus') then focus=r end
  local pressed=ask(r.button,'IsPressed')==true
  if r.pressed and not pressed and not self.hooked and (hover==r or focus==r) then self.pick=self.pick or r end
  r.pressed=pressed
 end
 if focus and focus~=self.lastFocus then self.selected=focus end
 if hover and hover~=self.lastHover then self.selected=hover
 elseif self.lastHover and not hover and focus then self.selected=focus end
 self.lastHover,self.lastFocus=hover,focus
 if focus then self.hadFocus,self.lostAt=true,nil
 elseif not fg then self.lostAt=nil
 elseif not self.lostAt then self.lostAt=now
 elseif now-self.lostAt>.25 then
  self.lostAt=now
  self.tries=self.tries+1
  if self.tries<=3 then self.log('Página nativa: sin foco, se vuelve a dar (intento '..self.tries..')') end
  self:focus(self.selected or self.screen.rows[1])
 end
end

function Page:input(pc,now,fg)
 local accept=self:any(pc,ACCEPT)
 local back=self:edge('back',self:backDown(pc))
 local side=self:edge('side',self:any(pc,SIDES))
 local pick=self.pick
 self.pick=nil
 if not fg then return end
 if back and not self.backAt then self.backAt,self.backTicks=now,0 end
 if not self.armed then
  -- El Enter o el clic que abrió la página no puede activar su primera fila.
  self.armed=not accept and now-self.shownAt>.1
  return
 end
 if self.backAt then return end
 -- Izquierda y derecha actúan sobre la fila con el foco, no sobre la que señala el ratón.
 local focus=self.lastFocus
 if not pick and side and focus and focus.data.value and not focus.data.adjust then pick=focus end
 if pick then self:choose(pick,pc) end
end

-- Volver un nivel. Si el juego ya está quitando la página con su propio «volver», se le deja.
function Page:back(pc,now)
 local waited=now-self.backAt
 self.backTicks=(self.backTicks or 0)+1
 local fade=ask(self.screen.widget,'GetFadeState')
 local byGame=self.steady~=nil and fade~=nil and fade~=self.steady
 -- El mod puede ver la tecla un fotograma antes que el juego: se le dan varios.
 if not byGame and (self.backTicks<4 or waited<(self.steady~=nil and .05 or .2)) then return end
 self.backAt=nil
 self.o.choose('back',pc)
 if byGame then self:leave(true) end
end

-- Estado de fundido con la página quieta: el que lleva un rato sin cambiar. Al volver, si ya
-- es otro, es que el juego la está quitando.
function Page:settle(now)
 local fade=ask(self.screen.widget,'GetFadeState')
 if fade~=self.fade then self.fade,self.fadeAt=fade,now
 elseif not self.backAt and now-self.fadeAt>math.max(.6,1.5*(tonumber(self.screen.fadeTime) or 0)) then self.steady=fade end
end

-------------------------------------------------------------------- Bucle
function Page:step(pc)
 local now=self.clock()
 local want=self:wanted()
 local phase=self.phase
 if not phase then
  if want then self:open(pc,want) else self.memory={} end
  return
 end
 if phase=='settling' then
  -- Hasta que vuelve la pantalla de Multijugador no se toca la pila del juego.
  local shield=self.kit.shield and self.kit.shield.widget
  if now-self.closingAt>SETTLE_LIMIT or (self.live(shield) and self.kit.shown(shield)) then self.phase=nil end
  return
 end
 if not self.live(self.screen and self.screen.widget) then
  self.screen=nil
  if phase=='closing' then self.phase,self.closingAt='settling',now return end
  -- Cambio de nivel con la página abierta: el juego la destruyó.
  self.phase=nil
  self.lost=self.lost+1
  if self.lost>=3 then self:fail('el juego la destruyó '..self.lost..' veces') end
  return
 end
 local shown=self:shown()
 if phase=='closing' then
  if not shown then self.phase,self.closingAt='settling',now
  elseif now-self.closingAt>CLOSE_LIMIT then
   self.closingAt=now
   if self.forced or not self:pop() then
    pcall(function() self.screen.widget:RemoveFromParent() end)
    self.phase='settling'
   end
   self.log('Página nativa: seguía visible al cerrarla, se quita')
   self.forced=true
  end
  return
 end
 local fg=not self.o.focused or self.o.focused()
 if phase=='opening' then
  self.ticks=self.ticks+1
  if self:edge('back',self:backDown(pc)) and fg then self.backAt=now end
  if shown then
   self.phase,self.shownAt='open',now
   self:focus(self.selected)
   self.log(string.format('Página nativa: %s abierta en %.2f s (fundido %s)',
    self.page,now-self.openedAt,tostring(ask(self.screen.widget,'GetFadeState'))))
  elseif now-self.openedAt>OPEN_LIMIT and self.ticks>30 then
   if not want then self:leave(true)
   elseif self.backAt then self.o.choose('back',pc);self:leave(true)
   else self:fail('el juego no la mostró') end
  end
  return
 end
 -- phase=='open'
 if not shown then
  -- La quitó el juego: se vuelve un nivel, como hace su «volver».
  if want then self.o.choose('back',pc) end
  self:leave(true)
  return
 end
 if not want then self:leave(false) return end
 if want~=self.page then self:turn(want) end
 self:watch(now,fg)
 if not self.relinked and now-self.shownAt>.6 then
  -- El juego monta su propia navegación al mostrar la página: la nuestra va después.
  self.relinked=true
  self:link()
 end
 self:settle(now)
 if not self.hadFocus and fg and now-self.shownAt>FOCUS_LIMIT then self:fail('los botones no reciben el foco') return end
 self:input(pc,now,fg)
 if self.backAt then self:back(pc,now) end
 -- Lo que se acaba de cambiar se ve en este mismo fotograma.
 want=self:wanted()
 if self.phase~='open' or not want then return end
 if want~=self.page then self:turn(want) else self:refresh() end
end

function Page:sync(pc)
 local ok,err=pcall(self.step,self,pc)
 if not ok then self:fail(err) end
end

return Page
