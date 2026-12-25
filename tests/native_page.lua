-- Página nativa de Extras y Compatibilidad: filas, foco, clics y vuelta al menú, sobre un
-- gestor de menús falso con fundidos como el del juego.
local Page=require('native_page')
local Menu=require('coop_menu')
local GameMenu=require('game_menu')
local saved={StaticFindObject,StaticConstructObject,FText,FName}

local address=1000
local function game(fadeTime)
 local w={t=0,keys={},logs={},stack={},pops=0,actions={}}
 local focused
 local function object(class)
  address=address+1
  local mine=address
  local self={class=class,visibility=0,children={},nav={},alive=true}
  function self:GetAddress() return mine end
  function self:GetFName() return 'Widget'..mine end
  function self:SetVisibility(v) self.visibility=v end
  function self:SetText(v) self.text=v end
  function self:SetFont(v) self.font=v end
  function self:SetOpacity(v) self.opacity=v end
  function self:SetContent(v) self.content=v end
  function self:SetNavigationRuleExplicit(d,to) self.nav[d]=to end
  function self:SetNavigationRuleBase(d,rule) self.nav[d]=rule end
  function self:SetKeyboardFocus() if not w.noFocus then focused=self end end
  function self:HasKeyboardFocus() return focused==self end
  function self:IsHovered() return w.hover==self end
  function self:IsPressed() return w.pressed==self end
  local function add(parent,child)
   parent.children[#parent.children+1]=child
   return setmetatable({},{__index=function(slot,key)
    return key:match('^Set') and function(_,v) rawset(slot,key:sub(4),v) end or nil
   end})
  end
  self.AddChild,self.AddChildToCanvas,self.AddChildToVerticalBox,self.AddChildToHorizontalBox=add,add,add,add
  function self:SetColorAndOpacity() end
  self.SetShadowColorAndOpacity,self.SetShadowOffset,self.SetWidthOverride=self.SetColorAndOpacity,self.SetColorAndOpacity,self.SetColorAndOpacity
  return self
 end
 -- Capa del juego: al apilar se funde la de abajo y luego entra la nueva; al quitar, al revés.
 local layer={}
 function layer:WidgetCount() return #w.stack end
 function layer:GetWidgetAt(i) return w.stack[i+1] end
 local function menu()
  local m=object('/Script/Helios.HeliosMenuWidget')
  m.fade=0 -- 0 fuera, 1 entrando, 2 puesta, 3 saliendo
  function m:GetLayerWidget() return layer end
  function m:GetFadeState() return self.fade end
  function m:IsVisible() return self.fade~=0 end
  function m:IsInViewport() return false end
  function m:RemoveFromParent() self.removed=true;self.fade=0 end
  return m
 end
 local FADE=fadeTime or .2
 local function enter(m) m.fade=1;m.until_=w.t+FADE end
 local function exit(m,after) m.fade=3;m.until_=w.t+FADE;m.after=after end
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
  exit(top,function() if w.stack[#w.stack] then enter(w.stack[#w.stack]) end end)
 end
 w.manager,w.menus=manager,{}
 local shield,host=menu(),menu()
 host.mFadeTime,host.mShowMouseCursor,host.ButtonSettings=fadeTime or .25,true,object('settings')
 host.ButtonSettings.mMaxScale=1.2
 w.menus={host,shield}
 w.stack={host,shield};shield.fade=2
 StaticFindObject=function(path)
  if path=='/Script/UMG.Default__WidgetBlueprintLibrary' then
   return {Create=function() w.page=menu();w.menus[#w.menus+1]=w.page;return w.page end}
  end
  return path
 end
 StaticConstructObject=function(class) return object(class) end
 FText,FName=function(v) return v end,function(v) return v end
 local live=function(v) return v~=nil and (type(v)~='table' or v.alive~=false) end
 local kit=setmetatable({live=live,multi={host=host},shield={widget=shield},gameFont={size=48}},GameMenu)
 kit.widgetManager=function() return manager end
 w.state={menu=true,menuPage='home',nativeMenu=true,language='es',airRescue=true,quickSpawn=true,eventRedirect=true}
 local s=w.state
 local doers={One=function() s.showStatus=not s.showStatus end,Two=function()
   if s.menuPage=='compat' then s.nativeMenu=not s.nativeMenu else s.airRescue=not s.airRescue end end,
  Four=function() s.menuPage='compat' end,Five=function() s.playAsSix=not s.playAsSix end,
  Six=function() s.language=s.language=='en' and 'es' or 'en' end,
  back=function() s.menuPage=Menu.parentPage(s.menuPage) end}
 w.native=Page.new({kit=kit,state=s,live=live,log=function(m) w.logs[#w.logs+1]=m end,rows=Menu.rows,title=Menu.title,
  version='v',clock=function() return w.t end,down=function(_,key) return w.keys[key]==true end,
  focused=function() return w.away~=true end,choose=function(action) w.actions[#w.actions+1]=action;doers[action]() end})
 s.native=w.native
 w.kit,w.host,w.shield=kit,host,shield
 local pc={GetWorld=function() return {} end}
 function w.step(seconds)
  for _=1,math.max(1,math.floor((seconds or 0)*60+.5)) do
   w.t=w.t+1/60
   for _,m in ipairs(w.menus)do
    if m.until_ and w.t>=m.until_ then
     m.until_=nil
     if m.fade==1 then m.fade=2 else m.fade=0;local after=m.after;m.after=nil;if after then after() end end
    end
   end
   w.native:sync(pc)
  end
 end
 function w.button(i) local p=w.native.screen;return (i=='back' and p.back or p.rows[i]).button end
 -- Clic como el del juego: el botón avisa por Clicked al soltarlo.
 function w.click(i) local b=w.button(i);w.pressed=b;w.step();w.pressed=nil;w.native:clicked(b:GetAddress());w.step() end
 function w.tap(key,seconds) w.keys[key]=true;w.step(seconds or .05);w.keys[key]=nil;w.step() end
 function w.focused() return focused end
 function w.enter(page) s.menuPage=page or 'extras';w.step(1) end
 return w
end
local function find(w,pattern) for _,l in ipairs(w.logs)do if l:find(pattern,1,true) then return l end end end

do -- Se abre encima de Multijugador, con el contenido y el aspecto del juego.
 local w=game()
 w.step(.1)
 assert(not w.page and not w.native:busy() and not w.native:covers(),'nothing native on the first page')
 w.state.menuPage='extras';w.step()
 assert(w.native:busy() and w.native:covers(),'the drawn page goes away as soon as the native one is on its way')
 w.step(1)
 assert(w.native.phase=='open' and w.stack[3]==w.page and w.page.fade==2,'the page sits on top of the Multiplayer screen')
 local s=w.native.screen
 assert(w.page.ButtonPanel==s.list and w.page.mFadeTime==.25 and w.page.mShowMouseCursor==true,'it behaves like the menu it came from')
 assert(s.rows[1].button.class=='/Script/Helios.HeliosButton' and s.rows[1].button.mMaxScale==1.2,"rows are the game's own buttons")
 assert(s.rows[1].label.font.Size==42 and s.title.font.Size==66,"in the game's font")
 assert(s.title.text=='Extras' and s.rows[2].label.text=='Rescate aéreo' and s.rows[2].value.text=='Sí','same rows as the drawn page')
 assert(s.rows[4].plain.text=='Compatibilidad' and s.rows[4].right.visibility==1,'a row without value is a single centered text')
 assert(s.rows[7].button.visibility==0 and s.rows[8].button.visibility==1,'spare rows stay hidden')
 assert(w.focused()==w.button(1) and w.page.mInitialFocusedItem==w.button(1):GetFName(),'the first row starts with the focus')
 assert(w.button(1).nav[2]==w.button('back') and w.button(7).nav[3]==w.button('back') and w.button('back').nav[3]==w.button(1),
  'up and down go round the list, Back included')
 assert(w.button(1).nav[0]==3 and w.button(1).nav[1]==3,'left and right never move the focus')
end

do -- Clics, valores y nota.
 local w=game()
 w.enter()
 local s=w.native.screen
 w.click(2)
 assert(w.state.airRescue==false and s.rows[2].value.text=='No' and #w.actions==1,'a click acts once and the row shows it')
 w.click(2)
 assert(w.state.airRescue==true and #w.actions==2,'and once again')
 w.button(2):SetKeyboardFocus();w.step()
 assert(s.note.text=='Permite atrapar al compañero mientras cae.','the note explains the focused row')
 w.hover=w.button(7);w.step()
 assert(s.note.text:find('Al volver al punto de control',1,true),'or the row under the mouse')
 w.hover=nil
 w.button(2):SetKeyboardFocus();w.step()
 w.tap('Right')
 assert(w.state.airRescue==false,'left and right change the focused value')
 w.tap('Gamepad_DPad_Left')
 assert(w.state.airRescue==true,'with the D-pad too')
 w.click(6)
 assert(s.rows[2].label.text=='Midair rescue' and s.back.plain.text=='Back','the page follows the language at once')
 w.state.sixLocked=true;w.step()
 local before=#w.actions
 w.click(5)
 assert(#w.actions==before and s.rows[5].label.opacity==.35 and s.note.text~=nil,'a locked row is dimmed and does nothing')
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
 assert(w.page==pushed and #w.stack==3 and s.title.text=='Compatibilidad' and s.rows[2].on and not s.rows[3].on,'the submenu reuses the screen')
 assert(w.focused()==w.button(1) and w.button(2).nav[3]==w.button('back'),'with its own focus and arrows')
 w.step(1)
 w.tap('Escape');w.step(.2)
 assert(w.state.menuPage=='extras' and #w.stack==3 and w.focused()==w.button(4),'Esc goes up one level, onto the row it came from')
 w.step(1)
 w.click('back');w.step(1)
 assert(w.state.menuPage=='home' and #w.stack==2 and w.pops==1 and not w.native:busy() and w.shield.fade==2,
  'Back leaves the Multiplayer screen on top again')
 w.enter()
 assert(w.page==pushed and w.focused()==w.button(1),'coming back in starts from the first row')
end

do -- Un juego que quita la pantalla él mismo con Esc: el mod no quita otra.
 for _,early in ipairs({false,true})do
  local w=game()
  w.enter()
  if early then w.native.steady=nil end
  w.keys.Escape=true;w.manager:PopMenuWidget();w.step(.05);w.keys.Escape=nil;w.step(1)
  assert(w.pops==1 and #w.stack==2 and w.state.menuPage=='home' and not w.native:busy(),'only one screen is removed')
 end
 local w=game()
 w.enter();w.click(4);w.step(1)
 w.keys.Escape=true;w.manager:PopMenuWidget();w.step(.05);w.keys.Escape=nil;w.step(1.5)
 assert(w.state.menuPage=='extras' and w.native.phase=='open' and #w.stack==3 and w.focused()==w.button(4),'from the submenu, Extras comes back')
 w=game()
 w.enter();w.manager:PopMenuWidget();w.step(1)
 assert(w.state.menuPage=='home' and w.pops==1 and not w.native:busy(),'a screen removed without Esc also goes back')
end

do -- Con un fundido lento, volver a media entrada tampoco deja la página colgada.
 for _,at in ipairs({.3,.9,1.5,3})do
  local w=game(.8)
  w.state.menuPage='extras';w.step(at)
  w.tap('Escape');w.step(4)
  assert(#w.stack==2 and w.pops==1 and w.state.menuPage=='home' and not w.native:busy() and not w.native.failed,'Esc '..at..' s after opening')
 end
 -- El juego anuncia que la quita y no lo hace: la desapila el mod al cabo de un momento.
 local w=game()
 w.enter();w.step(1);w.page.fade=9;w.tap('Escape');w.step(.5)
 assert(w.pops==0,'the game gets its chance')
 w.step(2.5)
 assert(w.pops==1 and #w.stack==2 and not w.native:busy(),'then the page is removed properly')
end

do -- Cerrar todo el menú, apagar la opción y cambiar de nivel.
 local w=game()
 w.enter();w.state.menu=false;w.step()
 assert(w.native:busy(),'game_menu waits while the page leaves')
 w.step(1)
 assert(#w.stack==2 and not w.native:busy(),'then finds its own screen on top')
 w=game()
 w.enter('compat');w.click(2);w.step(1)
 assert(not w.state.nativeMenu and #w.stack==2 and not w.native:covers() and w.state.menuPage=='compat','switching it off returns to the drawn page')
 w.state.nativeMenu=true;w.step(1)
 assert(w.native.phase=='open','and back on')
 w.page.alive=false;w.step()
 assert(not w.native:busy() and not w.native.failed,'a level change only drops the page')
end

do -- Fallos: vuelve la página dibujada.
 local w=game()
 w.refuse=true;w.state.menuPage='extras';w.step(1)
 assert(w.native:covers(),'the game has time to show it')
 w.step(2)
 assert(w.native.failed and not w.native:covers() and not w.native:busy() and w.pops==0 and find(w,'Se usa la página dibujada'),'a page never shown is given up')
 w=game()
 w.noFocus=true;w.enter();w.step(3)
 assert(w.native.failed and w.pops==1 and #w.stack==2 and not w.native:busy(),'so is one whose buttons never take the focus')
 w=game()
 w.noFocus,w.away=true,true;w.enter();w.step(3)
 assert(not w.native.failed,'but not while the game is in the background')
 w=game()
 w.kit.widgetManager=function() return nil end
 w.enter()
 assert(w.native.failed and not w.native:busy() and not w.native:covers(),'no menu manager, drawn page')
 w=game()
 w.kit.multi=nil;w.enter()
 assert(not w.page and not w.native:covers(),'without the Multiplayer screen the page is drawn')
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

StaticFindObject,StaticConstructObject,FText,FName=saved[1],saved[2],saved[3],saved[4]
print("PASS: Extras and Compatibility open with the game's own buttons, focus and back, and fall back to the drawn page.")
