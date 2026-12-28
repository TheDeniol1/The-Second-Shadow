-- El menú Multijugador con los botones del propio juego.
--
-- Es un solo HeliosMenuWidget con HeliosButtons, apilado en el gestor de menús del juego
-- encima del menú principal o del de pausa. El fundido, el foco, las flechas, la cruceta, el
-- ratón y los sonidos son los del juego. Las páginas comparten esa pantalla: al pasar de una
-- a otra solo cambian los textos. Lo que dice cada fila y lo que hace sale de coop_menu y de
-- las mismas acciones que la página dibujada (coop_ui), que vuelve sola si algo falla.
--
-- El aspecto también es el del juego: el título y su raya salen de su aviso de confirmación
-- (WDG_ConfirmPrompt), los iconos de Confirmar y Atrás son su propia barra (WDG_InputIcons),
-- que cambia sola entre teclado y mando, y las filas copian el botón de Ajustes. Sin fondo
-- propio: detrás está el mismo que en el menú del que se viene.
local Locale=require('coop_locale')
local Page={}
Page.__index=Page

-- En línea se queda en la página dibujada.
Page.pages={home=true,play=true,camera=true,firstPerson=true,extras=true,compat=true,sixStyle=true,
 separation=true,gamepad=true,hats=true,teleport=true,controls=true}
-- Pantallas del juego que se abren encima. La página espera debajo, en la pila del juego.
local ABOVE={hatsGame=true,achievements=true}
local POOL=16 -- filas de la página más larga: las teclas de P2
local VISIBLE,COLLAPSED=0,1
local LEFT,CENTER,RIGHT=1,2,3               -- EHorizontalAlignment
local NAV_LEFT,NAV_RIGHT,NAV_UP,NAV_DOWN=0,1,2,3 -- EUINavigation
local STOP=3                                -- EUINavigationRule
local SIDE=720                              -- ancho de cada mitad de una fila
local ROW_SIZE=42                           -- letra de las filas: la del botón del juego, si no es mayor
local TOP=.195                              -- dónde empieza la lista, en altos de pantalla
local HEAD=.07                              -- y dónde el título del juego
local OPEN_LIMIT,CLOSE_LIMIT,SETTLE_LIMIT,FOCUS_LIMIT=1.5,1.5,1,2.5
local BACK_LIMIT=.15                        -- lo que se espera al «volver» del juego
local BLINK=.05                             -- fundido al volver de una página
-- Valores del menú del juego del que se viene: así la página se comporta igual.
local MENU_FIELDS={'mFadeTime','mShowMouseCursor','mShouldPlayBackSound','mForceFocusOnButtonPanel','mFlowDirection'}
local PROMPT='/Game/Blueprints/Widgets/Menues/WDG_ConfirmPrompt.WDG_ConfirmPrompt_C'
local ICONS='/Game/Blueprints/Widgets/SpecializedWidgets/WDG_InputIcons.WDG_InputIcons_C'
local CHOICES,FAINT=3,.38                   -- valores que caben en una fila; el que no está puesto

-- o: kit (game_menu), state, live, log, clock, focused()
--    rows(state), title(page), extra(state), help(state), parent(page): lo que se muestra
--    choose(accion,pc), adjust(sentido,pc), capturing(): lo que hace
--    down(pc,tecla), pad(boton): teclas y mando de P1, y mando de P2 donde también vale
function Page.new(o)
 return setmetatable({o=o,kit=o.kit,state=o.state,live=o.live,log=o.log or function()end,
  clock=o.clock or os.clock,held={},memory={},lost=0},Page)
end

local function ask(object,method)
 local ok,value=pcall(function() return object[method](object) end)
 if ok then return value end
end

-------------------------------------------------------------------- Estado
-- El menú Multijugador se puede abrir directamente con esta página.
function Page:ready() return self.state.nativeMenu==true and not self.failed end

-- Página que toca mostrar con botones del juego, o nil.
function Page:wanted()
 local s=self.state
 if not (s.menu and self:ready() and Page.pages[s.menuPage]) then return nil end
 -- Abierto sin pasar por el menú del juego no hay dónde apilarla.
 local multi=self.kit.multi
 if not multi or multi.failed or multi.overlay then return nil end
 return s.menuPage
end

-- Los sombreros o los logros del juego están encima.
function Page:away() return self.state.menu==true and ABOVE[self.state.menuPage]==true end

-- Hay una página nativa en marcha: game_menu espera antes de tocar la pila del juego.
function Page:busy() return self.phase~=nil end

-- Entrando o saliendo: las teclas de número esperan, para no apilar dos cosas a la vez.
function Page:moving() return self.phase~=nil and self.phase~='open' and self.phase~='parked' end

-- coop_ui no dibuja y main no lee flechas ni Enter mientras la página nativa manda.
function Page:covers()
 if self.phase==nil or self.phase=='settling' then return self:wanted()~=nil end
 return true
end

function Page:capturing() return self.o.capturing~=nil and self.o.capturing()==true end

-- El ratón está sobre Atrás: ese clic no es la tecla nueva que se está asignando.
function Page:overBack() return self.screen~=nil and self.lastHover==self.screen.back end

-- Pantalla que queda debajo de la página: el menú del juego o, si Multijugador se abrió con
-- la página dibujada, su pantalla vacía (game_menu, buildShield).
function Page:under()
 local kit=self.kit
 local multi=kit.multi
 if not multi then return nil,false end
 if multi.native then return multi.host,true end
 return kit.shield and kit.shield.widget,false
end

function Page:shown()
 local s=self.screen
 return s~=nil and self.live(s.widget) and self.kit.shown(s.widget)
end

-- ¿Está la página arriba del todo? nil si el juego no lo dice.
function Page:onTop() return self.kit:onTop(self.screen.widget) end

-------------------------------------------------------------------- Construcción
-- Alto de la pantalla en las unidades de la interfaz del juego.
local function screenHeight(pc)
 local ok,height=pcall(function()
  local layout=StaticFindObject('/Script/UMG.Default__WidgetLayoutLibrary')
  return layout:GetViewportSize(pc).Y/layout:GetViewportScale(pc)
 end)
 return ok and height>400 and height<10000 and height or 1080
end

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

-- Una clase del juego, cargándola si hace falta.
function Page:class(path)
 local class=StaticFindObject(path)
 if not self.live(class) then
  pcall(LoadAsset,(path:gsub('_C$','')))
  class=StaticFindObject(path)
 end
 return assert(self.live(class) and class,'no está '..path)
end

-- Una pieza del juego. Si no se puede usar, la página pone la suya.
function Page:piece(name,make)
 local ok,result=pcall(make)
 if ok and result then return result end
 self.log('Página nativa: sin '..name..' del juego: '..tostring(result))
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
 local function pin(widget,x,y,align,bottom)
  local slot=root:AddChildToCanvas(widget)
  slot:SetAnchors({Minimum={X=x,Y=y},Maximum={X=x,Y=y}})
  slot:SetAlignment({X=align,Y=bottom and 1 or 0})
  slot:SetAutoSize(true)
  return slot
 end
 local screen={widget=w,tree=tree,rows={},byAddress={}}
 local headline=self:piece('título',function()
  local prompt=lib:Create(pc,self:class(PROMPT),pc)
  local title=prompt.TitleText
  local box=title:GetParent()
  assert(self.live(title) and self.live(box),'aviso sin título')
  box:RemoveFromParent()
  pin(box,.5,HEAD,.5)
  screen.title,screen.headline=title,box
  return box
 end)
 if not headline then
  screen.title=text(66)
  pin(screen.title,.5,.075,.5)
  local line=new('Image')
  line:SetColorAndOpacity({R=.93,G=.93,B=.93,A=.7})
  local under=pin(line,.5,.162,.5)
  under:SetAutoSize(false)
  under:SetSize({X=250,Y=3})
 end
 screen.icons=self:piece('iconos',function()
  local icons=lib:Create(pc,self:class(ICONS),pc)
  assert(self.live(icons),'no se creó')
  icons:SetVisibility(3) -- se ve, pero no recibe el ratón
  local slot=root:AddChildToCanvas(icons)
  slot:SetAnchors({Minimum={X=0,Y=0},Maximum={X=1,Y=1}})
  slot:SetOffsets({Left=0,Top=0,Right=0,Bottom=0})
  return icons
 end)
 -- La nota va debajo de la lista, en la misma columna: así nunca se pisan. En la lista solo
 -- hay botones, porque es el ButtonPanel que recorre el juego. Una lista más alta que su
 -- marco se encoge hasta caber.
 local column,frame,scale,list=new('VerticalBox'),new('SizeBox'),new('ScaleBox'),new('VerticalBox')
 screen.columnSlot=pin(column,.5,TOP,.5)
 column:AddChildToVerticalBox(frame):SetHorizontalAlignment(CENTER)
 frame:AddChild(scale)
 scale:SetStretch(2)          -- EStretch::ScaleToFit
 scale:SetStretchDirection(1) -- EStretchDirection::DownOnly
 local fitted=scale:AddChild(list)
 pcall(function() fitted:SetHorizontalAlignment(CENTER) end)
 pcall(function() fitted:SetVerticalAlignment(1) end) -- arriba
 screen.list,screen.frame=list,frame
 screen.note=text(28,.55)
 pcall(function() screen.note:SetJustification(1) end) -- centrada
 local below=column:AddChildToVerticalBox(screen.note)
 below:SetHorizontalAlignment(CENTER)
 below:SetPadding({Left=0,Top=18,Right=0,Bottom=0})
 screen.hint=text(28,.85)
 pin(screen.hint,.955,.915,1)
 screen.hint:SetVisibility(COLLAPSED)

 local host=kit.multi and kit.multi.host
 local model
 pcall(function() model=host.ButtonSettings end)
 local look=self.live(model) and kit.buttonLook(model) or nil
 local function half(box,align,pad)
  local size=new('SizeBox')
  size:SetWidthOverride(align==CENTER and SIDE*2 or SIDE)
  box:AddChildToHorizontalBox(size)
  local line=new('HorizontalBox')
  local slot=size:AddChild(line)
  pcall(function() slot:SetHorizontalAlignment(align) end)
  pcall(function() slot:SetPadding(pad) end)
  local function add(gap)
   local block=text(math.min(ROW_SIZE,base))
   local place=line:AddChildToHorizontalBox(block)
   if gap then place:SetPadding({Left=0,Top=0,Right=gap,Bottom=0}) end
   return block
  end
  return size,add(),add
 end
 local function row(index,gap)
  local button=StaticConstructObject(StaticFindObject('/Script/Helios.HeliosButton'),tree)
  assert(self.live(button),'no se creó el botón '..index)
  if look then kit.applyLook(button,look) end
  local box=new('HorizontalBox')
  local r={index=index,button=button}
  r.left,r.label=half(box,RIGHT,{Left=0,Top=0,Right=24,Bottom=0})
  local option
  r.right,r.value,option=half(box,LEFT,{Left=24,Top=0,Right=0,Bottom=0})
  r.options={}
  for i=1,CHOICES do
   r.options[i]=option(36)
   r.options[i]:SetVisibility(COLLAPSED)
  end
  r.whole,r.plain=half(box,CENTER,{Left=0,Top=0,Right=0,Bottom=0})
  button:SetContent(box)
  if look and look.padding then pcall(function() box.Slot:SetPadding(look.padding) end) end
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
 self.log(string.format('Página nativa: creada; menú del juego: %s; botón del juego: %s; letra %s; alto %.0f; título %s; iconos %s',
  from,look and table.concat(look.parts,' ') or 'no',tostring(base),screenHeight(pc),
  headline and 'del juego' or 'del mod',screen.icons and 'del juego' or 'del mod'))
 return screen
end

-------------------------------------------------------------------- Contenido
local function put(block,cache,key,value)
 if cache[key]==value then return end
 cache[key]=value
 block:SetText(FText(value))
end

-- Los valores posibles, uno al lado del otro: el que está puesto en blanco y los demás tenues.
function Page:offer(r,data)
 local choices=data.choices and #data.choices<=CHOICES and data.choices or nil
 for i,block in ipairs(r.options)do
  local word=choices and choices[i]
  if word then
   put(block,r,'option'..i,word)
   local alpha=(i==data.index and 1 or FAINT)*(data.disabled and .35 or 1)
   if r['alpha'..i]~=alpha then r['alpha'..i]=alpha;block:SetOpacity(alpha) end
  end
  local visible=word~=nil
  if (r['shown'..i] or false)~=visible then r['shown'..i]=visible;block:SetVisibility(visible and VISIBLE or COLLAPSED) end
 end
 local single=choices==nil
 if r.single~=single then r.single=single;r.value:SetVisibility(single and VISIBLE or COLLAPSED) end
end

function Page:fill(r,data,label,value)
 r.data=data
 self:offer(r,data)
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

-- Alto que puede ocupar la lista sin que la nota llegue a los iconos de abajo.
function Page:fit(notes)
 local s,height=self.screen,self.height or 1080
 local room=math.floor(height*(.905-(s.top or TOP))-26-notes*45)
 if s.room~=room then s.room=room;s.frame:SetMaxDesiredHeight(room) end
end

function Page:refresh()
 local s,o=self.screen,self.o
 local language=self.state.language
 local function tr(message) return Locale.text(language,message) end
 local rows=o.rows(self.state)
 if #rows>POOL and not self.longWarned then
  self.longWarned=true
  self.log('Página nativa: '..tostring(self.page)..' tiene '..#rows..' filas y caben '..POOL)
 end
 for i=1,POOL do
  local r,data=s.rows[i],rows[i]
  if data then self:fill(r,data,tr(data.label)..(data.chosen and '  ·' or ''),data.value)
  elseif r.on~=false then r.on=false;r.button:SetVisibility(COLLAPSED) end
 end
 self:fill(s.back,s.back.data,tr('Atrás'))
 put(s.title,s,'titleText',tr(o.title(self.page)))
 self:prompts()
 self:measure()
 put(s.hint,s,'hintText','Enter / A  '..tr('Confirmar')..'      Esc / B  '..tr('Atrás'))
 -- La fila elegida puede desaparecer: al conectar el mando de P2 hay menos botones que teclas.
 if self.selected and not self.selected.on then self:focus(s.rows[1]) end
 local extra=o.extra and o.extra(self.state) or {}
 -- Los botones de P2, en Mandos. Las teclas tienen su propia página.
 local help=self.page=='gamepad' and o.help and o.help(self.state) or {}
 local note=self.selected and self.selected.data and self.selected.data.note
 local lines={note and Locale.notice(language,note) or ''}
 for _,line in ipairs(extra)do lines[#lines+1]=line end
 for _,line in ipairs(help)do lines[#lines+1]=line end
 put(s.note,s,'noteText',table.concat(lines,'\n'))
 self:fit(#lines)
 if s.count~=#rows then s.count=#rows;self:link() end
end

-- El título del juego es más o menos alto según el idioma: la lista empieza debajo de su raya.
function Page:measure()
 local s=self.screen
 if s.measured or not s.headline or self.phase~='open' then return end
 local ok,size=pcall(function() return s.headline:GetDesiredSize().Y end)
 if ok and type(size)=='number' and size<=0 and self.clock()-self.shownAt<1 then return end -- aún sin medir
 s.measured=true
 if not (ok and type(size)=='number' and size>0) then return end
 local top=math.min(.32,HEAD+size/(self.height or 1080)+.03)
 if top>TOP then
  s.top=top
  s.columnSlot:SetAnchors({Minimum={X=.5,Y=top},Maximum={X=.5,Y=top}})
 end
 self.log(string.format('Página nativa: título de %.0f de alto, la lista empieza en %.3f',size,s.top or TOP))
end

-- La barra de iconos del juego se rellena sola al mostrarse. Si llega vacía, va el texto.
function Page:prompts()
 local s=self.screen
 if s.prompted or (s.icons and (self.phase~='open' or self.clock()-self.shownAt<.5)) then return end
 s.prompted=true
 local ok,count=pcall(function() return s.icons.LTR_HorizontalBox:GetChildrenCount()+s.icons.RTL_HorizontalBox:GetChildrenCount() end)
 if ok and count>0 then return end
 s.hint:SetVisibility(VISIBLE)
 self.log('Página nativa: la barra de iconos del juego llegó vacía ('..tostring(count)..'), va el texto')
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

-- Cambia de página sin tocar la pila del juego. Al volver, el foco queda en la fila de la que
-- se salió; al entrar, en la opción que está puesta o en la primera que se puede usar.
function Page:turn(page)
 local from=self.page
 if from and self.selected then self.memory[from]=self.selected.index end
 local returning=from==page or (from~=nil and self.o.parent~=nil and self.o.parent(from)==page)
 self.page=page
 self.armed,self.pick,self.lastHover,self.lastFocus,self.captured=false,nil,nil,nil,nil
 local s=self.screen
 self.selected=nil
 self:refresh()
 local start=returning and s.rows[self.memory[page] or 0]
 if not (start and start.on) then
  start=nil
  for _,r in ipairs(s.rows)do
   if r.on and r.data.chosen then start=r break end
   if r.on and not r.data.disabled then start=start or r end
  end
 end
 self:focus(start or s.rows[1])
end

-------------------------------------------------------------------- Abrir y cerrar
-- La pantalla está por aparecer: por primera vez, o al cerrarse la que tenía encima.
function Page:appear(now,held)
 self.phase,self.openedAt,self.ticks,self.held='opening',now,0,held
 self.backAt,self.lostAt,self.hadFocus,self.tries,self.relinked=nil,nil,false,0,false
 self.armed,self.pick,self.wasTop,self.sameKey=false,nil,false,nil
end

-- Esc y B los atiende el juego: quita la pantalla entera. En la primera página es justo lo que
-- toca, con su fundido. En las demás hay que volver a ponerla en la página anterior, así que
-- se va y vuelve en un parpadeo, sin que dé tiempo a ver el menú de debajo.
function Page:pace()
 local s=self.screen
 local fade=self.quick and BLINK or (self.page=='home' and (tonumber(s.fadeTime) or .3) or .02)
 if s.pace==fade then return end
 s.pace=fade
 pcall(function() s.widget.mFadeTime=fade end)
end

function Page:startAt(r)
 pcall(function() self.screen.widget.mInitialFocusedItem=r.button:GetFName() end)
end

function Page:open(pc,page)
 self.stray=nil
 if not (self.screen and self.live(self.screen.widget)) then self:build(pc) end
 self.world,self.height,self.resumed=pc:GetWorld(),screenHeight(pc),false
 self:appear(self.clock(),{back=self:backDown(pc)})
 self:turn(page)
 self:pace()
 self:link()
 self:startAt(self.selected)
 local under,direct=self:under()
 -- La pantalla vacía de Multijugador no se ve: que no retrase la entrada de la página.
 if not direct then pcall(function() under.mFadeTime=.05 end) end
 local manager=self.kit:widgetManager()
 assert(manager,'sin WidgetManager')
 manager:PushMenuWidget(self.screen.widget)
end

-- El juego puso otra pantalla encima: al cerrarla, esta vuelve por la misma fila.
function Page:park()
 self.phase='parked'
 self:startAt(self.selected or self.screen.rows[1])
 self.log('Página nativa: espera debajo de '..tostring(self.state.menuPage))
end

function Page:resume(now)
 self.resumed=true
 self:appear(now,{back=true,left=true,right=true})
 self:refresh()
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
 if self.phase then self:settleDown(self.clock()) end
end

function Page:settleDown(now) self.phase,self.closingAt,self.backShown='settling',now,nil end

-- Quita la página. Con byGame la está quitando ya el juego con su propio «volver».
function Page:leave(byGame)
 self.phase,self.closingAt,self.forced='closing',self.clock(),false
 if not byGame then self.quick=false end
 -- Si no se pudo desapilar, puede que el juego ya la esté fundiendo: se espera a que
 -- desaparezca y solo se arranca a la fuerza al pasar CLOSE_LIMIT.
 if not byGame then byGame=not self:pop() end
 -- Al cerrar el menú Multijugador, el foco vuelve al menú del juego.
 local under,direct=self:under()
 if direct and not self.state.menu and self.live(under) then pcall(function() under:SetKeyboardFocus() end) end
 self.log('Página nativa: '..tostring(self.page)..' cerrada '..(byGame and 'por el juego' or 'por el mod'))
end

-- Hasta que vuelve la pantalla de debajo no se toca la pila del juego.
function Page:rest(pc,now)
 local under,direct=self:under()
 local back=self.live(under) and self.kit.shown(under)
 self.backShown=back and (self.backShown or now) or nil
 if back then
  if self.quick or now-self.backShown>=.1 or (direct and not self.state.menu) then self.phase=nil end
  return
 end
 if now-self.closingAt<=SETTLE_LIMIT then return end
 self.phase=nil
 if direct and self.state.menu then
  self.log('Página nativa: el juego cerró su menú, se cierra Multijugador')
  self.o.choose('close',pc)
 end
end

-------------------------------------------------------------------- Entrada
function Page:any(pc,names)
 for _,name in ipairs(names)do if self.o.down(pc,name) then return true end end
 return false
end
local GAME_BACK={'Escape','Gamepad_FaceButton_Right'} -- el juego también las ve
local BACK={'Escape','BackSpace','Gamepad_FaceButton_Right'}
local ACCEPT={'Enter','SpaceBar','LeftMouseButton','Gamepad_FaceButton_Bottom'}
local LESS={'Left','Gamepad_DPad_Left','Gamepad_LeftStick_Left'}
local MORE={'Right','Gamepad_DPad_Right','Gamepad_LeftStick_Right'}
function Page:backDown(pc) return self:any(pc,BACK) end
function Page:goBack(pc,now) self.backAt,self.backTicks,self.byGame=now,0,self:any(pc,GAME_BACK) end

function Page:edge(name,now)
 local was=self.held[name]
 self.held[name]=now
 return now and not was
end

-- Aviso del gancho de HeliosButton:Clicked (game_menu). Devuelve true si el botón es de aquí.
function Page:clicked(address)
 -- Cerrada, sus direcciones pueden ser ya de otro botón del juego.
 local r=self.phase and self.screen and self.screen.byAddress[address]
 if not r then return false end
 if not self.hooked then self.hooked=true;self.log('Página nativa: los clics llegan por el botón del juego') end
 self.pick=r
 return true
end

function Page:choose(r,pc)
 self.selected=r
 if r.data.disabled then return end
 self.o.choose(r.data.action,pc)
 -- Empezó a asignarse una tecla: al terminar, el foco vuelve a esta fila.
 if self:capturing() then self.captured=r end
end

-- Mando de P2 en su página de controles, cuando el juego no se lo da a los menús.
function Page:second()
 local pad=self.o.pad or function() return false end
 local step=(self:edge('padDown',pad('Gamepad_DPad_Down') or pad('Gamepad_LeftStick_Down')) and 1 or 0)
  -(self:edge('padUp',pad('Gamepad_DPad_Up') or pad('Gamepad_LeftStick_Up')) and 1 or 0)
 return step,self:edge('padAccept',pad('Gamepad_FaceButton_Bottom')),self:edge('padBack',pad('Gamepad_FaceButton_Right'))
end

function Page:move(step)
 local list=self:order()
 for i,r in ipairs(list)do
  if r==self.selected then self:focus(list[(i-1+step)%#list+1]) return end
 end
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
 local less,more=self:edge('left',self:any(pc,LESS)),self:edge('right',self:any(pc,MORE))
 local step,padAccept,padBack=self:second()
 local pick=self.pick
 self.pick=nil
 if not fg then return end
 if self:capturing() then
  -- Se asigna una tecla: todo lo que se pulse es para ella, menos el clic en Atrás.
  self.captured,self.armed=self.captured or self.selected,false
  if pick and pick==self.screen.back and self:overBack() then self:choose(pick,pc) end
  return
 end
 if self.captured then
  -- La tecla recién asignada no puede además mover, activar ni cerrar nada.
  self:focus(self.captured)
  self.captured,self.sameKey=nil,now
  return
 end
 if (back or padBack) and not self.backAt then self:goBack(pc,now) end
 if not self.armed then
  -- El Enter o el clic que abrió la página no puede activar su primera fila.
  self.armed=not accept and now-self.shownAt>.1
  return
 end
 if self.backAt then return end
 if step~=0 then self:move(step) return end
 if padAccept then pick=pick or self.selected end
 -- Izquierda y derecha actúan sobre la fila con el foco, no sobre la que señala el ratón.
 local focus=self.lastFocus
 if not pick and (less or more) and focus and focus.data.value and not focus.data.disabled then
  local data=focus.data
  if data.adjust then
   if self.o.adjust then self.o.adjust(more and 1 or -1,pc,data.action) end
  elseif data.choices and data.index==(more and #data.choices or 1) then return -- ya está en ese extremo
  elseif type(data.action)=='string' and not data.opens then pick=focus end
 end
 if pick then self:choose(pick,pc) end
end

-- Volver un nivel sin salir de la pantalla: con el ratón, Retroceso o el mando de P2. Con Esc
-- y B se espera un momento al juego, que la quita él mismo (removed).
function Page:back(pc,now)
 self.backTicks=self.backTicks+1
 if self.byGame and (now-self.backAt<BACK_LIMIT or self.backTicks<4) then return end
 self.backAt,self.sameKey=nil,now
 self.o.choose('back',pc)
end

-- El juego quitó la página con su propio «volver»: se sube un nivel. Si la tecla era para
-- asignarla, para cancelar o ya había hecho subir de nivel, se queda en la misma página.
function Page:removed(pc,now)
 local stay=self:capturing() or self.captured~=nil or (self.sameKey~=nil and now-self.sameKey<.3)
 self.selected,self.backAt=self.captured or self.selected,nil
 if not stay and self:wanted() then self.o.choose('back',pc) end
 self.quick=self:wanted()~=nil
 self:leave(true)
end

-------------------------------------------------------------------- Bucle
function Page:step(pc)
 local now=self.clock()
 if self.phase=='closing' then self:closing(now) end
 if self.phase=='settling' then self:rest(pc,now) end
 local want=self:wanted()
 local phase=self.phase
 if not phase then
  if want then
   -- Encima de la pantalla vacía solo cuando el juego ya la mostró.
   local under,direct=self:under()
   if direct or (self.live(under) and self.kit.shown(under)) then self:open(pc,want) end
  elseif self.stray and self:shown() then
   -- Quedó en la pila debajo de otra pantalla cuando se cerró el menú: se quita al volver.
   self.stray=nil
   self:leave(false)
  else self.memory,self.page,self.quick={},nil,false end
  return
 end
 if phase=='closing' or phase=='settling' then return end
 if not self.live(self.screen and self.screen.widget) then
  self.screen=nil
  -- Cambio de nivel con la página abierta: el juego la destruyó.
  self.phase=nil
  self.lost=self.lost+1
  if self.lost>=3 then self:fail('el juego la destruyó '..self.lost..' veces') end
  return
 end
 local shown=self:shown()
 if phase=='parked' then
  if self:away() then self.awayAt=now return end
  -- Si además se cerró el menú, se espera a que se vaya lo de encima para quitar la página.
  if not self.state.menu and not shown then
   if now-(self.awayAt or now)>5 then self.phase,self.stray=nil,true end
   return
  end
  self:resume(now)
  return
 end
 if self:away() then self.awayAt=now;self:park() return end
 local fg=not self.o.focused or self.o.focused()
 if phase=='opening' then
  self.ticks=self.ticks+1
  if self:edge('back',self:backDown(pc)) and fg then self:goBack(pc,now) end
  if shown then
   self.phase,self.shownAt='open',now
   self:focus(self.selected)
   self.log(string.format('Página nativa: %s abierta en %.2f s (fundido %s)',
    self.page,now-self.openedAt,tostring(ask(self.screen.widget,'GetFadeState'))))
  elseif now-self.openedAt>OPEN_LIMIT and self.ticks>30 then
   if not want then self:leave(true)
   elseif self.backAt then self.o.choose('back',pc);self:leave(true)
   -- Con prisa puede que el juego no la admita: otra vez, esperando a la pantalla de debajo.
   elseif self.quick then self:leave(false)
   elseif self.resumed and self.lost<3 then self.lost=self.lost+1;self:leave(true)
   else self:fail('el juego no la mostró') end
  end
  return
 end
 -- phase=='open'
 if not want then self:leave(false) return end
 -- Fuera de la pila, el juego ya la está quitando aunque todavía se vea.
 local top=self:onTop()
 self.wasTop=self.wasTop or top==true
 if not shown or (top==false and self.wasTop) then self:removed(pc,now) return end
 if self.quick and now-self.shownAt>3*BLINK then self.quick=false end
 if want~=self.page then self:turn(want) end
 self:watch(now,fg)
 if not self.relinked and now-self.shownAt>.6 then
  -- El juego monta su propia navegación al mostrar la página: la nuestra va después.
  self.relinked=true
  self:link()
 end
 if not self.hadFocus and fg and now-self.shownAt>FOCUS_LIMIT then self:fail('los botones no reciben el foco') return end
 self:input(pc,now,fg)
 if self.backAt then self:back(pc,now) end
 -- Lo que se acaba de cambiar se ve en este mismo fotograma.
 want=self:wanted()
 if self.phase~='open' or not want then return end
 if want~=self.page then self:turn(want) else self:refresh() end
 self:pace()
end

-- Se está fundiendo: cuando deja de verse, queda esperar a la pantalla de debajo.
function Page:closing(now)
 if not self.live(self.screen and self.screen.widget) then self.screen=nil;self:settleDown(now) return end
 if not self:shown() then self:settleDown(now) return end
 if now-self.closingAt<=CLOSE_LIMIT then return end
 self.closingAt=now
 if self.forced or not self:pop() then
  pcall(function() self.screen.widget:RemoveFromParent() end)
  self:settleDown(now)
 end
 self.log('Página nativa: seguía visible al cerrarla, se quita')
 self.forced=true
end

function Page:sync(pc)
 local ok,err=pcall(self.step,self,pc)
 if not ok then self:fail(err) end
end

return Page
