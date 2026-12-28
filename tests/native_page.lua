-- El menú Multijugador con los botones del juego: páginas, foco, clics, asignación de teclas y
-- vuelta al menú, sobre un gestor de menús falso con fundidos como el del juego.
local Page=require('native_page')
local Menu=require('coop_menu')
local GameMenu=require('game_menu')
local saved={StaticFindObject,StaticConstructObject,FText,FName}

local Bindings=require('coop_bindings')
local PadBindings=require('coop_padbindings')
local keysP2={name='P2'}
for i,action in ipairs(Bindings.actions)do keysP2[action.id]=string.char(64+i) end

local address=1000
-- drawn: Multijugador se abrió con la página dibujada, sobre su pantalla vacía.
-- Como el juego de verdad, Esc y B quitan la pantalla de arriba (w.gameBack=false: no lo hace).
local function game(fadeTime,drawn)
 local w={t=0,keys={},was={},logs={},stack={},pops=0,actions={}}
 local focused
 local function brushes(normal,alpha)
  local style={}
  for _,name in ipairs({'Normal','Hovered','Pressed','Disabled'})do
   style[name]={DrawAs=normal,TintColor={SpecifiedColor={R=1,G=1,B=1,A=alpha}}}
  end
  return style
 end
 local function object(class)
  address=address+1
  local mine=address
  local self={class=class,visibility=0,children={},nav={},alive=true,WidgetStyle=brushes(2,1)}
  function self:GetAddress() return mine end
  function self:GetFName() return 'Widget'..mine end
  function self:SetVisibility(v) self.visibility=v end
  function self:SetText(v) self.text=v end
  function self:SetFont(v) self.font=v end
  function self:SetOpacity(v) self.opacity=v end
  function self:SetBackgroundColor(v) self.BackgroundColor=v end
  function self:GetParent() return self.parent end
  function self:RemoveFromParent() self.parent=nil end
  function self:GetChildrenCount() return self.count or #self.children end
  function self:SetContent(v) self.content=v end
  function self:SetNavigationRuleExplicit(d,to) self.nav[d]=to end
  function self:SetNavigationRuleBase(d,rule) self.nav[d]=rule end
  function self:SetKeyboardFocus() if not w.noFocus then focused=self end end
  function self:HasKeyboardFocus() return focused==self end
  function self:IsHovered() return w.hover==self end
  function self:IsPressed() return w.pressed==self end
  local function add(parent,child)
   parent.children[#parent.children+1]=child
   child.parent=parent
   return setmetatable({},{__index=function(slot,key)
    return key:match('^Set') and function(_,v) rawset(slot,key:sub(4),v) end or nil
   end})
  end
  self.AddChild,self.AddChildToCanvas,self.AddChildToVerticalBox,self.AddChildToHorizontalBox=add,add,add,add
  function self:SetColorAndOpacity() end
  function self:SetMaxDesiredHeight(v) self.room=v end
  for _,name in ipairs({'SetShadowColorAndOpacity','SetShadowOffset','SetWidthOverride','SetStretch','SetStretchDirection','SetJustification'})do
   self[name]=self.SetColorAndOpacity
  end
  return self
 end
 -- Capa del juego: al apilar se funde la de abajo y luego entra la nueva; al quitar, al revés.
 local layer={}
 function layer:WidgetCount() return #w.stack end
 function layer:GetWidgetAt(i) return w.stack[i+1] end
 local function menu()
  local m=object('/Script/Helios.HeliosMenuWidget')
  m.fade,m.alpha,m.mFadeTime=0,0,.2 -- fade: 0 fuera, 1 entrando, 2 puesta, 3 saliendo
  function m:GetLayerWidget() return layer end
  function m:GetFadeState() return self.fade end
  function m:IsVisible() return self.fade~=0 end
  function m:IsInViewport() return false end
  function m:RemoveFromParent() self.removed=true;self.fade=0 end
  return m
 end
 -- Cada pantalla se funde con su propio mFadeTime, desde la opacidad que tenga.
 local function enter(m) m.fade=1 end
 local function exit(m,after) m.fade,m.after=3,after end
 local manager={}
 function manager:PushMenuWidget(m)
  if w.refuse then return end
  local under=w.stack[#w.stack]
  w.stack[#w.stack+1]=m
  if under then exit(under,function() enter(m) end) else enter(m) end
 end
 function manager:PopMenuWidget()
  w.pops=w.pops+1
  local top=table.remove(w.stack)
  if not top then return end
  exit(top,function() if w.stack[#w.stack] then enter(w.stack[#w.stack]) end end)
 end
 w.manager,w.menus=manager,{}
 local shield,host=menu(),menu()
 host.mFadeTime,host.mShowMouseCursor,host.ButtonSettings=fadeTime or .25,true,object('settings')
 host.ButtonSettings.mMaxScale,host.ButtonSettings.WidgetStyle=1.2,brushes(0,0)
 host.ButtonSettings.BackgroundColor={R=1,G=1,B=1,A=0}
 w.menus={host,shield}
 if drawn then w.stack={host,shield};shield.fade=2 else w.stack={host};host.fade=2 end
 StaticFindObject=function(path)
  if w.bare and path:find('WDG_',1,true) then return nil end
  if path=='/Script/UMG.Default__WidgetBlueprintLibrary' then
   return {Create=function(_,_,class)
    if class:find('WDG_ConfirmPrompt',1,true) then
     w.headline=object('Headline');w.headline.parent=object('VerticalBox')
     local title=object('TitleText');title.parent=w.headline
     w.headline.GetDesiredSize=function() return {X=500,Y=w.tall or 0} end
     return {TitleText=title}
    elseif class:find('WDG_InputIcons',1,true) then
     w.icons=object('icons')
     w.icons.LTR_HorizontalBox,w.icons.RTL_HorizontalBox=object('ltr'),object('rtl')
     w.icons.LTR_HorizontalBox.count=w.noIcons and 0 or 2
     return w.icons
    end
    w.page=menu();w.menus[#w.menus+1]=w.page;return w.page end}
  end
  return path
 end
 StaticConstructObject=function(class) return object(class) end
 FText,FName=function(v) return v end,function(v) return v end
 local live=function(v) return v~=nil and (type(v)~='table' or v.alive~=false) end
 local kit=setmetatable({live=live,multi={host=host,native=not drawn or nil},shield={widget=shield},gameFont={size=48}},GameMenu)
 kit.widgetManager=function() return manager end
 local controls,tp,pad=Bindings.new(keysP2),Bindings.new({toP1='F9',toP2='F10'},nil,
  {actions={{id='toP1',label='Jugador 2 hacia jugador 1'},{id='toP2',label='Jugador 1 hacia jugador 2'}},prefix='tp'}),PadBindings.new()
 w.state={menu=true,menuPage='home',nativeMenu=true,language='es',airRescue=true,quickSpawn=true,eventRedirect=true,
  status='Cooperativo activo',enabled=true,cameraMode=4,controls=controls,padControls=pad,tp={controls=controls and tp,effects=true,notice=''},
  separation={mode=1,tolerance=10,notice=true},gamepad={owner=2},fp={enabled=true,fov=85,available=function() return true end},
  hats={options={{id='follow',label='Usar el mismo sombrero que el jugador 1'},{id='bare',label='Sin sombrero'},{id='hat.NOME',label='Nome'}},
   hint='Arriba / abajo para elegir. Enter para aplicar.',selected=function(self) return self.on or 'bare' end}}
 local s=w.state
 local function config() return s.menuPage=='controls' and (s.controlsPad and pad or controls) or s.menuPage=='teleport' and tp or nil end
 w.config=config
 local pages={home={Two='camera',Three='hatsGame',Four='extras',Five='controls',Six='teleport',Seven='gamepad',Eight='separation',Nine='achievements'},
  camera={Six='firstPerson'},extras={Four='compat'}}
 local doers={
  One=function() if s.menuPage=='home' then s.enabled=not s.enabled else s.showStatus=not s.showStatus end end,
  Two=function() if s.menuPage=='compat' then s.nativeMenu=not s.nativeMenu else s.airRescue=not s.airRescue end end,
  Three=function() s.tp.effects=not s.tp.effects end,
  Five=function() s.playAsSix=not s.playAsSix end,
  Six=function() s.language=s.language=='en' and 'es' or 'en' end,
  close=function() s.menu,s.menuPage=false,'home' end}
 function doers.back()
  controls.capture,tp.capture,pad.capture=nil,nil,nil
  if s.menuPage=='home' then doers.close() else s.menuPage=Menu.parentPage(s.menuPage) end
 end
 local function choose(action)
  w.actions[#w.actions+1]=action
  local page=(pages[s.menuPage] or {})[action]
  if page=='hatsGame' or page=='achievements' then w.over=w.menu();manager:PushMenuWidget(w.over) end
  if page then s.menuPage=page
  elseif type(action)=='number' then
   if config() then config():beginCapture(action) else s.hats.on=s.hats.options[action].id end
  else doers[action]() end
 end
 w.menu=function() local m=menu();w.menus[#w.menus+1]=m;return m end
 w.adjusted={}
 w.native=Page.new({kit=kit,extra=Menu.extra,help=Menu.help,parent=Menu.parentPage,
  adjust=function(turn,_,action) w.adjusted[#w.adjusted+1]=turn;w.adjustedRow=action;s.separation.tolerance=s.separation.tolerance+turn end,
  capturing=function() return (controls.capture or tp.capture or pad.capture)~=nil end,
  pad=function(name) return w.pad2==name end,state=s,live=live,log=function(m) w.logs[#w.logs+1]=m end,rows=Menu.rows,title=Menu.title,
  clock=function() return w.t end,down=function(_,key) return w.keys[key]==true end,
  focused=function() return w.away~=true end,choose=choose})
 s.native=w.native
 w.kit,w.host,w.shield=kit,host,shield
 local pc={GetWorld=function() return {} end}
 function w.step(seconds)
  for _=1,math.max(1,math.floor((seconds or 0)*60+.5)) do
   w.t=w.t+1/60
   for _,key in ipairs({'Escape','Gamepad_FaceButton_Right'})do
    local held=w.keys[key]==true or w.pad==key
    local top=w.stack[#w.stack]
    if held and not w.was[key] and w.gameBack~=false and #w.stack>1 and (top.fade==1 or top.fade==2) then manager:PopMenuWidget() end
    w.was[key]=held
   end
   for _,m in ipairs(w.menus)do
    local rate=1/60/math.max(m.mFadeTime,.001)
    if m.fade==1 then m.alpha=math.min(1,m.alpha+rate);if m.alpha>=1 then m.fade=2 end
    elseif m.fade==3 then
     m.alpha=math.max(0,m.alpha-rate)
     if m.alpha<=0 then m.fade=0;local after=m.after;m.after=nil;if after then after() end end
    elseif m.fade==2 then m.alpha=1
    elseif m.fade==0 then m.alpha=0 end
   end
   if w.watch then w.watch() end
   -- Como main: la espera de la tecla nueva va antes que la página.
   if config() and config().capture then config():tick(function(key) return w.keys[key]==true end,w.raw) end
   w.native:sync(pc)
  end
 end
 function w.button(i) local p=w.native.screen;return (i=='back' and p.back or p.rows[i]).button end
 -- Clic como el del juego: el botón avisa por Clicked al soltarlo.
 function w.click(i) local b=w.button(i);w.pressed=b;w.step();w.pressed=nil;w.native:clicked(b:GetAddress());w.step() end
 function w.tap(key,seconds) w.keys[key]=true;w.step(seconds or .05);w.keys[key]=nil;w.step() end
 function w.focused() return focused end
 function w.enter(page) s.menuPage=page or 'extras';w.step(1) end
 -- La pantalla que estaba encima se cierra: main o game_menu vuelven a la primera página.
 function w.closeOver() manager:PopMenuWidget();w.step(.3);s.menuPage='home';w.step(1) end
 return w
end
local function find(w,pattern) for _,l in ipairs(w.logs)do if l:find(pattern,1,true) then return l end end end

do -- Multijugador se abre ya con botones del juego, sin pasar por la página dibujada.
 local w=game()
 assert(w.native:covers() and not w.native:busy(),'the drawn page never shows while the native one is on its way')
 w.step()
 assert(w.native:busy() and w.native:covers() and w.native:moving() and w.stack[2]==w.page,'it goes straight on top of the game menu')
 w.step(1)
 assert(w.native.phase=='open' and not w.native:moving() and w.page.fade==2 and w.shield.fade==0,'without the empty screen in between')
 local s=w.native.screen
 assert(w.page.ButtonPanel==s.list and w.page.mFadeTime==.25 and w.page.mShowMouseCursor==true,'it behaves like the menu it came from')
 assert(s.rows[1].button.class=='/Script/Helios.HeliosButton' and s.rows[1].button.mMaxScale==1.2,"rows are the game's own buttons")
 assert(s.rows[1].button.WidgetStyle.Normal.DrawAs==0 and s.rows[1].button.BackgroundColor.A==0,'drawn like them too')
 assert(s.rows[1].label.font.Size==42 and s.title==w.headline.children[1] or s.title.class=='TitleText',"in the game's font")
 assert(w.headline.parent==w.page.WidgetTree.RootWidget and w.icons.parent==w.headline.parent and w.icons.visibility==3,
  "under the game's own headline and with its own prompt icons")
 assert(s.hint.visibility==1,'so the mod writes no prompts')
 assert(s.title.text=='Multijugador' and s.rows[1].label.text=='Cooperativo' and s.rows[2].label.text=='Cámara','the first page has the same rows as the drawn one')
 local r=s.rows[2]
 assert(r.options[1].text=='Compartida' and r.options[2].text=='Dividida' and r.options[3].text=='Dinámica' and r.value.visibility==1
  and r.options[2].opacity==1 and r.options[1].opacity<.5,'the choices are side by side, with the current one lit')
 assert(s.rows[1].options[3].visibility==1 and s.rows[1].options[1].opacity==1,'yes and no as well')
 assert(s.rows[9].on and not s.rows[10].on and s.note.text=='Cooperativo activo','nine of them, with the status as a note')
 assert(w.focused()==w.button(1) and w.page.mInitialFocusedItem==w.button(1):GetFName(),'the first row starts with the focus')
 w.state.menuPage='extras';w.step()
 assert(#w.stack==2 and s.title.text=='Extras' and s.rows[2].label.text=='Rescate aéreo' and s.rows[2].options[1].opacity==1,'another page only changes the texts')
 assert(s.rows[4].plain.text=='Compatibilidad' and s.rows[4].right.visibility==1,'a row without value is a single centered text')
 assert(s.rows[8].button.visibility==0 and s.rows[9].button.visibility==1,'spare rows and texts stay hidden')
 assert(w.button(1).nav[2]==w.button('back') and w.button(8).nav[3]==w.button('back') and w.button('back').nav[3]==w.button(1),
  'up and down go round the list, Back included')
 assert(w.button(1).nav[0]==3 and w.button(1).nav[1]==3,'left and right never move the focus')
 -- Todas las páginas, con su contenido y sin salir de la pantalla del juego.
 for page,row in pairs({play='Local',camera='Compartida',firstPerson='Activar',compat='Eventos de P2',sixStyle='Aspecto',separation='Al separarse',
   gamepad='Jugador 1',hats='Usar el mismo sombrero que el jugador 1',teleport='Jugador 2 hacia jugador 1',controls='Avanzar / subir'})do
  w.state.menuPage=page;w.step(.1)
  local r=s.rows[1]
  assert((s.note.text:find('saltar',1,true)~=nil)==(page=='gamepad'),'the pad buttons are listed only where they are chosen')
  assert(s.title.text==Menu.title(page) and (r.kind=='pair' and r.label or r.plain).text:find(row,1,true)==1,page..' is native')
 end
 assert(w.native.phase=='open' and #w.stack==2,'in one single screen')
end

do -- Atrás en la primera página cierra Multijugador y devuelve el menú del juego.
 for _,how in ipairs({'Escape','Gamepad_FaceButton_Right','back'})do
  local w=game()
  w.step(1)
  if how=='back' then w.click('back') else w.tap(how) end
  w.step(1)
  assert(not w.state.menu and #w.stack==1 and w.pops==1 and w.host.fade==2 and not w.native:busy(),how..' closes the menu')
  assert(w.focused()==w.host,'and hands the focus back to the game menu')
  w.state.menu=true;w.step(1)
  assert(w.native.phase=='open' and w.focused()==w.button(1),'it opens again from the first row')
 end
end

do -- Al entrar en una página, el foco va a lo que está puesto; al volver, a la fila de antes.
 local w=game()
 w.step(1);w.click(2)
 assert(w.state.menuPage=='camera' and w.focused()==w.button(2),'camera starts on the current mode')
 assert(w.native.screen.note.text:find('\nLa distancia entre jugadores',1,true),'with its extra note below')
 w.tap('Escape');w.step(.3)
 assert(w.state.menuPage=='home' and w.focused()==w.button(2),'and Back returns to the row it came from')
 w.click(4);w.tap('Escape');w.step(.3);w.click(2)
 assert(w.focused()==w.button(2),'entering again does not remember the last row')
 w.state.cameraOriginal=true;w.tap('Escape');w.step(.3);w.click(2)
 assert(w.focused()==w.button(5),'rows that are switched off are skipped')
end

do -- Sombreros y logros del juego: se abren encima y la página espera debajo.
 for _,row in ipairs({3,9})do
  local w=game()
  w.step(1);w.click(row);w.step()
  assert(w.native.phase=='parked' and w.native:busy() and not w.native:moving() and #w.stack==3 and w.pops==0,'the page waits below')
  w.step(1)
  assert(w.over.fade==2 and w.page.fade==0 and w.native.phase=='parked','as long as the other screen is open')
  w.keys.Escape=true;w.step(.3);w.state.menuPage='home';w.step(.3);w.keys.Escape=nil;w.step(1)
  assert(w.native.phase=='open' and w.state.menu and #w.stack==2 and w.pops==1 and w.focused()==w.button(row),'then comes back on the same row')
  w.click(4)
  assert(w.state.menuPage=='extras','and works as before')
 end
 -- El menú se cierra mientras tanto: la página se quita en cuanto vuelve.
 local w=game()
 w.step(1);w.click(3);w.step(1)
 w.state.menu,w.state.menuPage=false,'home';w.step(1)
 assert(w.native:busy() and #w.stack==3,'nothing is removed from under the other screen')
 w.manager:PopMenuWidget();w.step(2)
 assert(#w.stack==1 and w.pops==2 and w.host.fade==2 and not w.native:busy(),'the page leaves when it surfaces')
 assert(not w.native:clicked(w.button(1):GetAddress()),'and once closed its clicks are nobody else\'s')
 w=game()
 w.step(1);w.click(3);w.step(1)
 w.state.menu,w.state.menuPage=false,'home';w.step(8)
 assert(not w.native:busy(),'game_menu is not held up for ever')
 w.manager:PopMenuWidget();w.step(2)
 assert(#w.stack==1 and w.host.fade==2 and not w.native:busy(),'and the page still leaves by itself later')
 -- El juego lo cerró todo a la vez.
 w=game()
 w.step(1);w.click(3);w.step(1)
 w.stack={w.host};w.over.fade,w.host.fade=0,2;w.state.menuPage='home';w.step(4)
 assert(w.native.phase=='open' and #w.stack==2 and not w.native.failed,'a page lost under another screen is opened again')
end

do -- El juego cierra su menú entero (Start en la pausa): Multijugador se cierra con él.
 local w=game()
 w.enter('camera')
 w.stack={};w.page.fade,w.host.fade=0,0;w.step(3)
 assert(not w.state.menu and not w.native:busy() and w.pops==0,'nothing is left behind')
end

do -- Asignar una tecla: solo vale para eso, y el foco vuelve a su fila.
 local w=game()
 w.enter('controls')
 local s=w.native.screen
 assert(s.rows[16].on and s.rows[5].label.text=='Saltar' and s.rows[5].value.text=='E' and s.room<600+200,'all the P2 keys fit in one list')
 w.keys.Enter=true;w.step(.1);w.keys.Enter=nil;w.native:clicked(w.button(5):GetAddress());w.step()
 assert(w.config().capture=='jump' and s.rows[5].value.text=='...' and s.note.text:find('Pulsa la nueva tecla',1,true),'the row waits for the new key')
 w.step(.1)
 -- Una flecha también es una tecla: el juego mueve el foco, pero vuelve.
 w.keys.Down=true;w.button(6):SetKeyboardFocus();w.step(.1);w.keys.Down=nil;w.step(.1)
 assert(not w.config().capture and s.rows[5].value.text=='Flecha abajo' and w.focused()==w.button(5),'the arrow is assigned and the focus stays')
 -- Enter: el clic que manda el juego al soltarlo no abre otra vez la espera.
 w.click(5);w.step(.1);w.keys.Enter=true;w.step(.1);w.keys.Enter=nil;w.native:clicked(w.button(5):GetAddress());w.step(.2)
 assert(not w.config().capture and s.rows[5].value.text=='Enter','so is Enter, once')
 -- Esc y Retroceso.
 w.click(5);w.step(.1);w.tap('Escape');w.step(.5)
 assert(not w.config().capture and w.state.menuPage=='controls' and s.rows[5].value.text=='Enter','Esc cancels without leaving the page')
 assert(w.pops==1 and w.native.phase=='open' and w.focused()==w.button(5),'even if the game took the screen away for a moment')
 w.click(5);w.step(.1);w.tap('BackSpace');w.step(.5)
 assert(w.state.menuPage=='controls' and s.rows[5].value.text=='Retroceso','Backspace is just another key')
 -- Un clic en Atrás durante la espera sí sale.
 w.click(6);w.step(.1);w.hover=w.button('back');w.step();assert(w.native:overBack(),'main leaves that click to the page')
 w.click('back');w.step(.2)
 assert(w.state.menuPage=='home' and not w.state.controls.capture,'a click on Back leaves')
 w.hover=nil
 local before=#w.actions
 w.enter('controls');w.tap('Right')
 assert(#w.actions==before,'left and right do not start a capture')
end

do -- Botones del mando de P2, con el propio mando.
 local w=game()
 w.state.controlsPad,w.state.controlsSlot,w.raw=true,0,{buttons=0,left=0,right=0}
 w.enter('controls')
 local s=w.native.screen
 assert(s.rows[1].value.text=='A' and s.rows[9].plain.text=='Restablecer botones' and s.note.text:find('canal 1',1,true),'the pad page lists its buttons')
 local function pad(name,mask) w.pad2,w.raw.buttons=name,mask;w.step(.1);w.pad2,w.raw.buttons=nil,0;w.step(.1) end
 pad('Gamepad_DPad_Down',2)
 assert(w.focused()==w.button(2),'its D-pad moves along the list')
 pad('Gamepad_FaceButton_Bottom',0x1000)
 assert(w.config().capture=='grab','A starts the change')
 pad('Gamepad_FaceButton_Right',0x2000);w.step(.5)
 assert(not w.config().capture and s.rows[2].value.text=='B' and w.state.menuPage=='controls','B is the new button, not Back')
 pad('Gamepad_FaceButton_Right',0x2000);w.step(.5)
 assert(w.state.menuPage=='home','and Back the next time')
 -- Se desconecta con la página abierta: vuelve a haber teclas; y al revés sobran filas.
 w.state.controlsPad=nil;w.enter('controls');w.button(14):SetKeyboardFocus();w.step()
 w.state.controlsPad=true;w.step(.1)
 assert(not s.rows[14].on and w.focused()==w.button(1),'the focus never stays on a hidden row')
end

do -- El mando de P2 es también el que maneja el menú: B se asigna y no saca de la página.
 local w=game()
 w.state.controlsPad,w.state.controlsSlot,w.raw=true,0,{buttons=0,left=0,right=0}
 w.enter('controls');w.click(1);w.step(.1)
 w.pad,w.keys.Gamepad_FaceButton_Right,w.raw.buttons='Gamepad_FaceButton_Right',true,0x2000;w.step(.2)
 w.pad,w.keys.Gamepad_FaceButton_Right,w.raw.buttons=nil,nil,0;w.step(1)
 local s=w.native.screen
 assert(w.pops==1 and w.state.menuPage=='controls' and s.rows[1].value.text=='B' and w.focused()==w.button(1),'B is assigned and the page is still there')
end

do -- Valores que se ajustan, y filas que llevan a otra página.
 local w=game()
 w.enter('separation');w.button(2):SetKeyboardFocus();w.step()
 w.tap('Right');w.tap('Right');w.tap('Left')
 assert(table.concat(w.adjusted,',')=='1,1,-1' and w.native.screen.rows[2].value.text=='11 s','left and right adjust step by step')
 w.state.separation.mode=0;w.step();w.tap('Right')
 assert(#w.adjusted==3,'unless the row is switched off')
 local before=#w.actions
 w.enter('home');w.button(2):SetKeyboardFocus();w.step();w.tap('Right')
 assert(w.state.menuPage=='home' and #w.actions==before and w.adjustedRow=='Two','they change the camera without entering its page')
 w.button(5):SetKeyboardFocus();w.step();w.tap('Right')
 assert(w.state.menuPage=='home' and #w.actions==before,'and never enter a page')
 w.enter('teleport');w.button(3):SetKeyboardFocus();w.step();w.tap('Right')
 assert(not w.state.tp.effects,'but they do switch the interference effects')
 w.enter('hats')
 assert(w.focused()==w.button(2) and w.native.screen.rows[2].plain.text:find('·',1,true),'the hat list starts on the current hat')
 w.click(3)
 assert(w.native.screen.rows[3].plain.text=='Nome  ·' and w.state.menuPage=='hats','and marks the new one')
end

do -- Una pantalla baja: la lista tiene menos sitio, nunca menos filas.
 local w=game()
 w.enter('controls');local tall=w.native.screen.room
 w.native.height=720;w.step()
 assert(w.native.screen.room<tall and w.native.screen.rows[16].on,'the list shrinks to fit')
end

do -- Clics, valores y nota.
 local w=game()
 w.enter()
 local s=w.native.screen
 w.click(2)
 assert(w.state.airRescue==false and s.rows[2].options[2].opacity==1 and s.rows[2].options[1].opacity<.5 and #w.actions==1,'a click acts once and the row shows it')
 w.click(2)
 assert(w.state.airRescue==true and #w.actions==2,'and once again')
 w.button(2):SetKeyboardFocus();w.step()
 assert(s.note.text=='Permite atrapar al compañero mientras cae.\nThe Second Shadow '..Menu.version,'the note explains the focused row')
 w.hover=w.button(7);w.step()
 assert(s.note.text:find('Al volver al punto de control',1,true),'or the row under the mouse')
 w.hover=nil
 w.button(2):SetKeyboardFocus();w.step()
 w.tap('Right')
 assert(w.state.airRescue==false,'left and right change the focused value')
 w.tap('Right')
 assert(w.state.airRescue==false,'but do not go round')
 w.tap('Gamepad_DPad_Left')
 assert(w.state.airRescue==true,'with the D-pad too')
 w.click(6)
 assert(s.rows[2].label.text=='Midair rescue' and s.back.plain.text=='Back','the page follows the language at once')
 w.state.sixLocked=true;w.step()
 local before=#w.actions
 w.click(5)
 assert(#w.actions==before and s.rows[5].label.opacity==.35 and s.note.text~=nil,'a locked row is dimmed and does nothing')
end

do -- Sin las piezas del juego, la página pone las suyas.
 local w=game()
 w.bare=true;w.enter('home')
 local s=w.native.screen
 assert(w.native.phase=='open' and s.title.text=='Multijugador' and s.title.font.Size==66 and s.hint.visibility==0 and s.hint.text:find('Esc',1,true),
  'the page still opens, with its own title and prompts')
 assert(find(w,'sin título del juego') and find(w,'sin iconos del juego'),'and says so in the log')
 w=game()
 w.enter('controls');local room=w.native.screen.room
 w=game()
 w.tall=200;w.enter('controls')
 assert(w.native.screen.top>.28 and w.native.screen.room<room,'a taller title pushes the list down')
 w=game()
 w.noIcons=true;w.enter('home')
 assert(w.native.screen.hint.visibility==0 and find(w,'llegó vacía'),'an empty prompt bar is replaced by the text')
end

do -- El Enter que abrió la página no activa la primera fila.
 local w=game()
 w.keys.Enter=true;w.enter()
 w.native:clicked(w.button(1):GetAddress());w.step()
 assert(#w.actions==0,'the key that opened the page is ignored')
 w.keys.Enter=nil;w.step(.1);w.click(1)
 assert(#w.actions==1,'the next one counts')
end

do -- Sin el aviso Clicked vale soltar el botón.
 local w=game()
 w.enter()
 w.pressed=w.button(1);w.step();assert(#w.actions==0,'nothing on press')
 w.pressed=nil;w.step();assert(#w.actions==1,'the release acts')
 w.hover=w.button(3);w.pressed=w.button(1);w.button(2):SetKeyboardFocus();w.step();w.pressed=nil;w.step()
 assert(#w.actions==1,'a press released elsewhere is cancelled')
end

do -- Compatibilidad se abre en la misma pantalla y se vuelve a la fila de la que se salió.
 local w=game()
 w.enter()
 local pushed=w.page
 w.click(4)
 local s=w.native.screen
 assert(w.page==pushed and #w.stack==2 and s.title.text=='Compatibilidad' and s.rows[2].on and not s.rows[3].on,'the submenu reuses the screen')
 assert(w.focused()==w.button(1) and w.button(2).nav[3]==w.button('back'),'with its own focus and arrows')
 w.step(1)
 w.tap('Escape');w.step(.2)
 assert(w.state.menuPage=='extras' and #w.stack==2 and w.focused()==w.button(4),'Esc goes up one level, onto the row it came from')
 w.step(1)
 w.click('back');w.step(1)
 assert(w.state.menuPage=='home' and #w.stack==2 and w.pops==1 and w.native.phase=='open','Back leaves the first page in its place')
 w.enter()
 assert(w.page==pushed and w.focused()==w.button(1),'coming back in starts from the first row')
end

do -- Esc y B los atiende el juego, que quita la pantalla entera.
 for _,key in ipairs({'Escape','Gamepad_FaceButton_Right'})do
  for _,wait in ipairs({.05,.4,1})do
   local w=game()
   w.enter('compat');w.step(wait)
   -- En una página vuelve enseguida, un nivel más arriba y sin que se vea el menú de debajo.
   local gone,seen=0,0
   w.watch=function() if not w.native:shown() then gone=gone+1 end;seen=math.max(seen,w.host.alpha) end
   w.tap(key);w.step(.1);w.tap(key);w.step(1)
   assert(w.state.menuPage=='home' and w.pops==2,key..' goes up one level at a time, however fast')
   assert(gone/60<.25 and seen<.35,string.format('in a blink: %.2f s away, game menu at %.2f',gone/60,seen))
   assert(w.native.phase=='open' and #w.stack==2 and w.page.mFadeTime==.25,'and the first page keeps the fade of the game')
   w.watch=nil
   w.tap(key);w.step(1)
   assert(w.pops==3 and #w.stack==1 and not w.state.menu and not w.native:busy() and w.host.fade==2,'from the first page, only one screen is removed')
  end
 end
 local w=game()
 w.enter();w.click(4);w.step(1);w.tap('Escape');w.step(.5)
 assert(w.state.menuPage=='extras' and w.focused()==w.button(4),'from the submenu, Extras comes back on its row')
 w.click('back');w.step()
 assert(w.state.menuPage=='home' and w.pops==1 and w.page.fade==2,'the Back row never leaves the screen')
 w.click(4);w.tap('BackSpace')
 assert(w.state.menuPage=='home' and w.pops==1 and w.page.fade==2,'nor does Backspace')
 -- Encima de la pantalla vacía, igual.
 w=game(nil,true)
 w.enter('camera');w.tap('Escape');w.step(.5)
 assert(w.state.menuPage=='home' and #w.stack==3 and w.native.phase=='open','the same on top of the empty screen')
 -- Un juego que no hace nada con Esc: lo hace el mod.
 w=game()
 w.gameBack=false;w.enter('extras');w.tap('Escape');w.step(.3)
 assert(w.state.menuPage=='home' and w.pops==0 and w.native.phase=='open','if the game ignores Esc, the mod goes back')
 w.tap('Escape');w.step(1)
 assert(not w.state.menu and w.pops==1 and #w.stack==1,'and closes the menu')
 -- Uno que no admite la página mientras vuelve su menú: se intenta otra vez, con calma.
 w=game()
 w.enter('compat')
 local push,refused=w.manager.PushMenuWidget,0
 w.manager.PushMenuWidget=function(...) if w.host.fade==2 then return push(...) end;refused=refused+1 end
 w.tap('Escape');w.step(4)
 assert(refused==1 and w.state.menuPage=='extras' and w.native.phase=='open' and not w.native.failed and #w.stack==2,'a refused page is tried again')
 -- Y uno que llega tarde: la misma tecla no sube dos niveles.
 w=game()
 w.gameBack=false;w.enter('compat');w.keys.Escape=true;w.step(.25);w.manager:PopMenuWidget();w.step(.5);w.keys.Escape=nil;w.step(.5)
 assert(w.state.menuPage=='extras' and w.native.phase=='open','one key, one level')
 w=game()
 w.enter('home');w.manager:PopMenuWidget();w.step(1)
 assert(not w.state.menu and w.pops==1 and not w.native:busy(),'a screen removed without Esc also goes back')
end

do -- Con un fundido lento, volver a media entrada tampoco deja la página colgada.
 for _,at in ipairs({.3,.9,1.5,3})do
  for _,helps in ipairs({true,false})do
   local w=game(.8)
   w.gameBack=helps
   w.step(at)
   w.tap('Escape');w.step(4)
   assert(#w.stack==1 and w.pops==1 and not w.state.menu and not w.native:busy() and not w.native.failed,'Esc '..at..' s after opening')
  end
 end
end

do -- Cerrar todo el menú, apagar la opción y cambiar de nivel.
 local w=game()
 w.enter();w.state.menu=false;w.step()
 assert(w.native:busy(),'game_menu waits while the page leaves')
 w.step(1)
 assert(#w.stack==1 and not w.native:busy(),'then finds the game menu on top')
 w=game()
 w.enter('compat');w.click(2);w.step(1)
 assert(not w.state.nativeMenu and #w.stack==1 and not w.native:covers() and not w.native:ready() and w.state.menuPage=='compat','switching it off returns to the drawn page')
 -- Con la página dibujada, game_menu apila la pantalla vacía: al encenderla otra vez va encima.
 w=game(nil,true)
 w.state.nativeMenu=false;w.enter('compat')
 assert(not w.page,'nothing native while it is off')
 w.shield.fade=0;w.state.nativeMenu=true;w.step(.2)
 assert(not w.page and w.native:covers(),'the page waits for the empty screen')
 w.shield.fade=2;w.step(1)
 assert(w.native.phase=='open' and #w.stack==3 and w.shield.mFadeTime==.05,'and opens on top of it')
 w.state.menu=false;w.step(1)
 assert(#w.stack==2 and w.shield.fade==2 and not w.native:busy(),'leaving it for game_menu to remove')
 w=game()
 w.enter()
 w.page.alive=false;w.step()
 assert(not w.native:busy() and not w.native.failed,'a level change only drops the page')
 -- En línea no tiene página nativa.
 w=game()
 w.enter('online')
 assert(#w.stack==1 and not w.native:covers() and not w.native.failed,'the online page is still drawn')
end

do -- Fallos: vuelve la página dibujada.
 local w=game()
 w.refuse=true;w.step(1)
 assert(w.native:covers(),'the game has time to show it')
 w.step(2)
 assert(w.native.failed and not w.native:covers() and not w.native:busy() and w.pops==0 and find(w,'Se usa la página dibujada'),'a page never shown is given up')
 w=game()
 w.noFocus=true;w.enter();w.step(3)
 assert(w.native.failed and w.pops==1 and #w.stack==1 and not w.native:busy(),'so is one whose buttons never take the focus')
 w=game()
 w.noFocus,w.away=true,true;w.enter();w.step(3)
 assert(not w.native.failed,'but not while the game is in the background')
 w=game()
 w.kit.widgetManager=function() return nil end
 w.enter()
 assert(w.native.failed and not w.native:busy() and not w.native:covers(),'no menu manager, drawn page')
 w=game()
 w.kit.multi=nil;w.enter()
 assert(not w.page and not w.native:covers(),'opened without the game menu, the page is drawn')
end

do -- Si el foco se pierde, se recupera en la fila elegida.
 local w=game()
 w.enter();w.button(3):SetKeyboardFocus();w.step()
 w.host:SetKeyboardFocus();w.step(.5)
 assert(w.focused()==w.button(3),'the focus returns to the last row')
end

do -- coop_ui no pinta debajo de la página nativa y game_menu espera a que se vaya.
 local drawn=0
 local hud={DrawRect=function() drawn=drawn+1 end,DrawText=function() drawn=drawn+1 end}
 local covering=true
 local state={menuPage='extras',language='es',native={covers=function() return covering end}}
 Menu.draw(hud,1366,768,state,{})
 assert(drawn==0,'nothing is drawn under the native page')
 covering=false;Menu.draw(hud,1366,768,state,{})
 assert(drawn>0,'the drawn page is still there')
 local busy,closed,seen=true,0,nil
 local host=setmetatable({state={native={busy=function() return busy end,clicked=function(_,a) seen=a;return true end}},multi={},
  live=function(v) return v~=nil end,buttons={},o={multiplayer={isOpen=function() return false end}},closeMultiplayer=function() closed=closed+1 end},GameMenu)
 host:tickMultiplayer({})
 assert(closed==0,'the Multiplayer screen waits for the page above it')
 busy=false;host:tickMultiplayer({})
 assert(closed==1,'and closes afterwards')
 local hook
 local register,notify=RegisterHook,NotifyOnNewObject
 RegisterHook,NotifyOnNewObject=function(_,fn) hook=fn end,function() end
 host:watchMenus()
 RegisterHook,NotifyOnNewObject=register,notify
 hook({get=function() return {GetAddress=function() return 77 end} end})
 assert(seen==77 and host.queued==nil,'clicks on its buttons go to the page')
end

do -- Con el game_menu de verdad: el botón Multijugador, los logros y la página de reserva.
 local realClock=os.clock
 local function wired()
  local w=game()
  local s,kit=w.state,w.kit
  s.menu=false;os.clock=function() return w.t end
  kit.multi,kit.shield=nil,nil
  kit.state,kit.injected,kit.buttons,kit.keys,kit.lastHost=s,{},{},{},w.host
  kit.log=function(m) w.logs[#w.logs+1]=m end
  kit.registry={revision=1}
  kit.buildShield=function(self) self.shield={widget=w.menu(),holder={SetKeyboardFocus=function() end}};w.empty=self.shield.widget;return self.shield end
  kit.openScreen=function(self)
   if w.noScreen then return end
   self.screen={widget=w.menu(),scroll={}};self.open,self.openedAt,self.checkedPush=true,w.t,false
   self.world={};w.manager:PushMenuWidget(self.screen.widget)
  end
  kit.input,kit.refresh,kit.focusTabs=function() end,function() end,function() end
  kit.o={achievements=false,keyDown=function(key) return w.keys[key]==true end,multiplayer={
   open=function() s.menu,s.menuPage=true,'home' end,close=function() s.menu,s.menuPage=false,'home' end,
   isOpen=function() return s.menu end,back=function() if s.menuPage=='home' then return false end;s.menuPage=Menu.parentPage(s.menuPage);return true end,
   busy=function() return s.menu and (s.menuPage=='achievements' or w.native:busy()) end,
   achievementsClosed=function() if s.menuPage=='achievements' then s.menuPage='home' end end}}
  local pc={GetWorld=function() return {} end,IsInputKeyDown=function() return false end}
  local step,ticks=w.step,0
  function w.step(seconds)
   for _=1,math.max(1,math.floor((seconds or 0)*60+.5)) do
    step();ticks=ticks+1
    if ticks%3==0 then kit:tick(pc,.05) end
   end
  end
  function w.press() kit.queued='multiplayer';w.step(1) end
  w.pc=pc
  return w
 end
 local w=wired()
 w.press()
 assert(w.native.phase=='open' and #w.stack==2 and not w.empty and not find(w,'no se apiló'),'the Multiplayer button opens the native page, with no empty screen')
 w.tap('Escape');w.step(1)
 assert(not w.state.menu and not w.kit.multi and #w.stack==1 and w.pops==1,'Esc returns to the game menu and only once')
 w.press();assert(w.native.phase=='open','the button works again')
 w.click(4);w.step(1);w.tap('Escape');w.step(1)
 assert(w.state.menu and w.state.menuPage=='home' and w.focused()==w.button(4) and #w.stack==2,'Esc in a sub-page only goes up one level')
 -- Logros: encima de la página, y al cerrarlos se vuelve a su fila.
 assert(w.kit:openFromMultiplayer(w.pc) and w.state.menu and w.state.menuPage=='achievements','achievements open on top')
 w.step(1.5)
 assert(#w.stack==3 and w.kit.open and not w.kit.overlay and w.native.phase=='parked','stacked by the game, not as a layer of its own')
 w.kit:closeScreen();w.step(1)
 assert(#w.stack==2 and w.native.phase=='open' and w.state.menuPage=='home' and w.focused()==w.button(4) and not w.kit.fromMulti,'closing them returns to the page')
 w.noScreen=true
 assert(not w.kit:openFromMultiplayer(w.pc) and w.state.menuPage=='home','if they cannot open, nothing changes')
 w.step(1);w.tap('Escape');w.step(1)
 assert(#w.stack==1 and not w.kit.multi,'and the menu closes as usual')
 -- El menú del juego recupera el foco; si no, se le devuelve.
 local asked=0
 w.host.HasFocusedDescendants=function() asked=asked+1;return false end
 w.host.HasKeyboardFocus=function() return false end
 w.press();w.tap('Escape');w.step(2)
 assert(asked==1 and find(w,'se quedó sin foco'),'the focus of the game menu is checked once')
 -- La página falla: vuelve la pantalla vacía de siempre, con la página dibujada.
 w=wired()
 w.noFocus=true;w.press();w.step(4)
 assert(w.native.failed and w.state.menu and w.empty and w.stack[2]==w.empty and #w.stack==2 and not w.native:covers(),'a failure ends on the drawn menu')
 w.tap('Escape');w.step(1)
 assert(not w.state.menu and #w.stack==1,'which closes as before')
 w.press()
 assert(w.stack[2]==w.empty and not w.native:busy(),'and is used from then on')
 -- Se apagan desde el menú.
 w=wired()
 w.press();w.click(4);w.step(.2);w.click(4);w.step(.2);w.click(2);w.step(1.5)
 assert(not w.state.nativeMenu and w.state.menuPage=='compat' and w.stack[2]==w.empty and #w.stack==2,'switched off, the drawn page takes over in place')
 os.clock=realClock
end

StaticFindObject,StaticConstructObject,FText,FName=saved[1],saved[2],saved[3],saved[4]
print("PASS: the whole Multiplayer menu uses the game's own buttons, focus and back, and falls back to the drawn one.")
