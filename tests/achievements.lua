-- Logros: registro propio, lectura de Steam solo lectura y botón en el menú del juego.
local Registry=require('coop_achievements')
local tmp='achievements-test.ini'
local files={}
local memio={open=function(path,mode)
 if mode=='r' then
  local data=files[path]
  if not data then return nil end
  return {lines=function() return data:gmatch('[^\n]+') end,close=function() end}
 end
 local buf={}
 return {write=function(_,...) for _,v in ipairs({...})do buf[#buf+1]=v end end,close=function() files[path]=table.concat(buf) end}
end}
local function remove(path) files[path]=nil end
local notified={}
local defs={
 {id='uno',title={es='Uno',en='One'},desc={es='D',en='D'},events={'coop:active'},coop=true},
 {id='kids',title={es='Niños',en='Kids'},desc={es='D',en='D'},events={'game:FindAllPhantomKids'},target=5,coop=true},
 {id='six',title={es='Six',en='Six'},desc={es='S',en='S'},events={'game:CompleteSchool'},coop=true,six=true,hidden=true},
 {id='split',title={es='Div',en='Split'},desc={es='S',en='S'},events={'split:seconds'},target=120,unit='minutes'},
}
local function registry() return Registry.new({defs=defs,path=tmp,io=memio,clock=function()return 42 end,notify=function(d)notified[#notified+1]=d.id end}) end
remove(tmp)
local r=registry()
assert(r:event('coop:active',1,{coop=false})==0 and not r.unlocked.uno,'co-op achievements ignore solo play')
assert(r:event('coop:active',1,{coop=true})==1 and r.unlocked.uno and notified[1]=='uno','co-op activation unlocks and notifies once')
assert(r:event('coop:active',1,{coop=true})==0 and #notified==1,'an unlocked achievement is not repeated')
for _=1,4 do r:event('game:FindAllPhantomKids',1,{coop=true}) end
local rows=r:rows('es')
assert(rows[2].progress=='4/5' and not rows[2].unlocked,'counter shows its progress')
r:event('game:CompleteSchool',1,{coop=true,six=false})
assert(not r.unlocked.six and rows[3].hidden and rows[3].title=='Logro oculto','Six-only achievement stays hidden without Six')
r:event('split:seconds',61,{})
r:flush()
local again=registry()
assert(again.unlocked.uno and again.progress.kids==4 and again.times.uno==42,'progress survives a restart')
assert(again:rows('en')[4].progress=='1/2 min','minutes progress is formatted in English')
again:event('game:FindAllPhantomKids',3,{coop=true})
assert(again.unlocked.kids and again.progress.kids==5,'progress is capped at the target when it unlocks')
again:event('game:CompleteSchool',1,{coop=true,six=true})
local _,done,total=again:rows('en')
assert(again.unlocked.six and again:rows('en')[3].title=='Six' and done==3 and total==4,'Six chapter unlock reveals the hidden entry')
remove(tmp)
local ok=pcall(Registry.new,{defs={{id='a'},{id='a'}}})
assert(not ok,'duplicate ids are rejected')
local real=Registry.new({path=nil})
local eyes=real.byId.ojos_de_mas
assert(#real.defs==15 and eyes and eyes.hidden and eyes.unique and eyes.coop and real:target(eyes)==18,
 'v0.9.0 ships the 15 own achievements, with the hidden Glitching Remains one counting all 18')
for _,row in ipairs(real:rows('es'))do
 if row.id=='ojos_de_mas' then assert(row.title=='Logro oculto','the hidden achievement stays secret until unlocked') end
end
assert(real.byId.eco.events[1]=='coop:call','Echo counts the co-op calls of both players')

-- Niños fantasma: cada referencia cuenta una vez, también tras reiniciar.
remove(tmp)
local kidsDefs={{id='ojos_de_mas',title={es='Ojos',en='Eyes'},desc={es='D',en='D'},
 events={'game:FindAllPhantomKids'},target=3,unique=true,coop=true,hidden=true}}
local function kidsRegistry() return Registry.new({defs=kidsDefs,path=tmp,io=memio,clock=function()return 7 end}) end
local k=kidsRegistry()
k:event('game:FindAllPhantomKids',1,{coop=true,ref='PK_Wilderness_01'})
k:event('game:FindAllPhantomKids',1,{coop=true,ref='PK_Wilderness_01'})
k:event('game:FindAllPhantomKids',1,{coop=false,ref='PK_School_01'})
assert(k.progress.ojos_de_mas==1,'a repeated Glitching Remain counts once and solo catches do not count')
k:event('game:FindAllPhantomKids',1,{coop=true,ref='PK School 02!'})
local k2=kidsRegistry()
assert(k2.progress.ojos_de_mas==2 and k2.refs.ojos_de_mas.PK_Wilderness_01 and k2.refs.ojos_de_mas.PKSchool02,
 'collected references survive a restart')
k2:event('game:FindAllPhantomKids',1,{coop=true,ref='PK_Wilderness_01'})
assert(not k2:isUnlocked('ojos_de_mas'),'a reloaded zone cannot repeat a remain after a restart')
k2:event('game:FindAllPhantomKids',1,{coop=true,ref='PK_Hospital_01'})
assert(k2:isUnlocked('ojos_de_mas') and k2:rows('es')[1].title=='Ojos','the last remain unlocks and reveals the achievement')
remove(tmp)

-- Steam: solo lectura, con textos opcionales y logros ocultos.
local engine={
 list=function() return {{enum=0,id='CompleteWilderness',name='CompleteWilderness',target=0},
  {enum=5,id='FindAllPhantomKids',name='FindAllPhantomKids',target=18},{enum=9,id='ThinmanHat',name='ThinmanHat',target=0}} end,
 unlocked=function(e) return e==0 end,
 progress=function(e) return e==5 and 7 or 0 end,
 describe=function(id) if id=='ThinmanHat' then return 'Secret','x',true end if id=='CompleteWilderness' then return 'Wilderness','Done',false end end,
}
local srows,sdone,stotal=Registry.steamRows(engine,'es')
assert(stotal==3 and sdone==1,'Steam summary counts unlocked entries')
assert(srows[1].title=='Wilderness' and srows[1].unlocked,'Steam texts are used when cached')
assert(srows[2].title=='Find All Phantom Kids' and srows[2].progress=='7/18','missing texts fall back to the readable id')
assert(srows[3].hidden and srows[3].title=='Logro oculto' and srows[3].desc=='','locked hidden Steam achievements stay secret')
local broken={list=engine.list,unlocked=function() error('x') end,progress=engine.progress}
local brows,bdone=Registry.steamRows(broken,'en')
assert(#brows==3 and bdone==0,'a failing Steam query shows entries as locked')

-- Botón en el ButtonPanel: entra antes del ancla y los demás conservan su ranura.
local GameMenu=require('game_menu')
local nextAddress=100
local function widget(name)
 nextAddress=nextAddress+1
 local w={name=name,address=nextAddress}
 function w:GetAddress() return self.address end
 function w:GetParent() return self.parent end
 return w
end
local function panel()
 local p=widget('panel');p.children={}
 function p:GetChildrenCount() return #self.children end
 function p:GetChildAt(i) return self.children[i+1] end
 function p:AddChild(c)
  local slot={Padding={Left=c.pad or 0},Size={SizeRule=0},HorizontalAlignment=0,VerticalAlignment=0}
  function slot:SetPadding(v) self.Padding=v end
  function slot:SetSize(v) self.Size=v end
  function slot:SetHorizontalAlignment(v) self.HorizontalAlignment=v end
  function slot:SetVerticalAlignment(v) self.VerticalAlignment=v end
  c.Slot,c.parent=slot,self;table.insert(self.children,c);return slot
 end
 function p:RemoveChild(c)
  for i,x in ipairs(self.children)do if x==c then table.remove(self.children,i) c.Slot,c.parent=nil,nil return true end end
 end
 return p
end
local live=function(o) return o~=nil end
local p=panel()
local names={'ButtonResumeGame','ButtonNewGame','ButtonSettings','ButtonCredits','ButtonExit'}
local byName={}
for i,n in ipairs(names)do local w=widget(n);w.pad=i;p:AddChild(w);byName[n]=w end
byName.ButtonCredits.Slot.Padding={Left=99}
local mine=widget('Logros')
GameMenu.insertBefore(p,mine,byName.ButtonCredits,live)
local order={}
for _,c in ipairs(p.children)do order[#order+1]=c.name end
assert(table.concat(order,',')=='ButtonResumeGame,ButtonNewGame,ButtonSettings,Logros,ButtonCredits,ButtonExit','Achievements goes right after Settings')
assert(byName.ButtonCredits.Slot.Padding.Left==99 and mine.Slot.Padding.Left==99,'moved buttons keep their slot and ours copies it')
local q=panel()
for _,n in ipairs({'A','B'})do q:AddChild(widget(n)) end
GameMenu.insertBefore(q,widget('Logros'),nil,live)
assert(q.children[3].name=='Logros','without an anchor the button is appended')
local failing=panel()
local a,b=widget('A'),widget('B')
failing:AddChild(a);failing:AddChild(b)
local realAdd=failing.AddChild
local calls=0
function failing:AddChild(c) calls=calls+1 if calls==1 then error('boom') end return realAdd(self,c) end
local okFail=pcall(GameMenu.insertBefore,failing,widget('Logros'),a,live)
assert(not okFail and a.parent==failing and b.parent==failing,'a failed insertion restores the original buttons')

-- El botón Multijugador entra en cuanto el juego ha puesto Ajustes en el panel.
do
 local ready=GameMenu.new({state={language='es'},live=live,log=function()end,registry=registry(),multiplayer={}})
 local host=widget('menu')
 host.ButtonPanel=panel()
 function host:GetClass() return {GetFName=function() return {ToString=function() return 'WDG_PauseMenu_C' end} end} end
 assert(not ready:panelReady(host),'an empty panel is not ready')
 host.ButtonSettings=widget('ButtonSettings')
 assert(not ready:panelReady(host),'the anchor must already be in the panel')
 host.ButtonPanel:AddChild(host.ButtonSettings)
 assert(ready:panelReady(host),'ready once the game placed its buttons')
 -- Se pone cuando el juego apila el menú, antes de dibujarlo, y una sola vez por menú.
 local injections,hooks,failing=0,{},false
 function ready:inject(menu)
  injections=injections+1
  local button=widget('Multijugador')
  if not failing then menu.ButtonPanel:AddChild(button) end
  self.injected[menu:GetAddress()]={menu=menu,failed=failing or nil,added={{button=button}}}
 end
 local realHook=RegisterHook
 RegisterHook=function(path,fn) hooks[path]=fn end
 ready:watchShowing()
 RegisterHook=realHook
 local pushed=hooks['/Script/Helios.HeliosMenuWidget:OnMenuPushed']
 local ctx={get=function() return host end}
 host.IsVisible=function() return false end
 ready.pending={host}
 pushed(ctx)
 assert(injections==1 and ready:has(host),'added as the game pushes the menu, while it is still hidden')
 hooks['/Script/Helios.HeliosMenuWidget:OnStartFadingIn'](ctx);ready:drainPending()
 assert(injections==1 and not ready.pending,'only once')
 -- Otra pausa en la misma dirección de memoria: es un menú nuevo sin botón.
 host.ButtonPanel=panel();host.ButtonPanel:AddChild(host.ButtonSettings)
 assert(not ready:has(host),'a new menu at an old address does not count as done')
 ready.pending={host};ready:drainPending()
 assert(injections==2 and not ready.pending,'the next frame adds it without any notice from the game')
 -- El panel aún vacío espera; un menú que falla no se reintenta en cada fotograma.
 host.ButtonPanel=panel();ready.pending={host};ready:drainPending()
 assert(injections==2 and #ready.pending==1,'it waits for the buttons of the game')
 host.ButtonPanel:AddChild(host.ButtonSettings);failing=true
 for _=1,3 do ready:drainPending() end
 assert(injections==3 and not ready.pending,'a failure is not repeated')
end
-- Clic del botón del juego abre la pantalla; Esc la cierra. Textos en el idioma del mod.
local state={language='es',enabled=true,playAsSix=false,split=true}
local menu=GameMenu.new({state=state,live=live,log=function()end,registry=registry(),keyDown=function(k) return k==pressed end,
 playing=function() return true end})
assert(menu:t('button')=='Logros','Spanish label')
state.language='en'
assert(menu:t('button')=='Achievements' and menu:t('title')=='Achievements','English label')
local opened,closed=0,0
menu.openScreen=function(self) self.open=true opened=opened+1 self.openedAt=os.clock() self.checkedPush=true end
menu.closeScreen=function(self) self.open=false closed=closed+1 end
menu.inViewport=function() return true end
menu.refresh=function() end
menu.ensureVisible=function() end
menu.buttons[555]='open'
menu.queued='open'
local pc={IsInputKeyDown=function() return false end}
remove(tmp)
menu.registry=registry()
menu:tick(pc,.05)
assert(opened==1 and menu.open,'a click on the injected button opens the achievements screen')
assert(menu.registry.unlocked.uno and menu.registry.progress.split>0,'state-driven co-op achievements progress while playing')
pressed='Escape'
menu:tick(pc,.05)
pressed=nil
local t0=os.clock() while os.clock()-t0<.25 do end
menu:tick(pc,.05)
assert(closed==1 and not menu.open,'Esc closes the screen after the game had a chance to handle it')
-- Iconos: Steam por nombre de API, logros propios con icono opcional o provisional.
local disk={['R/achievement_icons/CompleteTransmission.png']=true,['R/logro_propio.png']=true,['R/mi_logro.png']=true}
local has=function(path) return disk[path]==true end
assert(GameMenu.iconPath('R/','steam',{id='CompleteTransmission'},has)=='R/achievement_icons/CompleteTransmission.png','Steam rows use the icon exported for their API name')
assert(GameMenu.iconPath('R/','steam',{id='CompleteSchool'},has)==nil,'a Steam row without an exported icon has none')
assert(GameMenu.iconPath('R/','steam',{id='../x'},has)==nil,'Steam ids never escape the icon folder')
assert(GameMenu.iconPath('R/','mod',{unlocked=true,id='a'},has)=='R/logro_propio.png','custom rows fall back to the placeholder')
assert(GameMenu.iconPath('R/','mod',{unlocked=true,id='a',icon='mi_logro.png'},has)=='R/mi_logro.png','custom rows may name their own icon')
assert(GameMenu.iconPath('R/','mod',{unlocked=true,id='a',icon='../evil.png'},has)=='R/logro_propio.png','custom icons stay inside the scripts folder')
assert(GameMenu.iconPath(nil,'mod',{id='a'},has)==nil,'no icon without a mod folder')
disk['R/logro_eco.png']=true
assert(GameMenu.iconPath('R/','mod',{unlocked=true,id='eco'},has)=='R/logro_eco.png','unlocked custom rows pick logro_<id>.png automatically')
assert(GameMenu.iconPath('R/','mod',{unlocked=false,id='eco'},has)=='R/logro_propio.png','locked custom rows always show the shared locked icon')
assert(rows[1].icon==nil or type(rows[1].icon)=='string','registry rows carry the optional icon field')
-- Multijugador: botón propio, abre y cierra el menú del cooperativo.
local mpOpen,mpCapture=false,false
local mpState={language='es'}
local mpPressed
local mp=GameMenu.new({state=mpState,live=live,log=function()end,registry=registry(),achievements=false,
 keyDown=function(k) return k==mpPressed end,
 multiplayer={open=function() mpOpen=true end,close=function() mpOpen=false end,
  isOpen=function() return mpOpen end,capturing=function() return mpCapture end}})
assert(#mp.entries==1 and mp.entries[1].action=='multiplayer','without achievements only Multiplayer is added')
assert(mp.entries[1].anchor('WDG_PauseMenu_C')=='ButtonSettings','Multiplayer sits right before Settings')
assert(mp:t('multiplayer')=='Multijugador','Spanish Multiplayer label')
mpState.language='en'
assert(mp:t('multiplayer')=='Multiplayer','English Multiplayer label')
local tracked=GameMenu.new({state=mpState,live=live,log=function()end,registry=registry(),multiplayer={}})
assert(#tracked.entries==1 and tracked.entries[1].action=='multiplayer','achievements are tracked but open from Multiplayer, with no extra game-menu button')
local both=GameMenu.new({state=mpState,live=live,log=function()end,registry=registry(),multiplayer={},achievementsButton=true})
assert(#both.entries==2 and both.entries[2].action=='open','achievements can still be added after Multiplayer')
-- Logros desde el menú Multijugador: se cierra el menú Multijugador (su pantalla se
-- desapila), la de logros queda encima del menú del juego y al cerrarla vuelve Multijugador.
local mpIsOpen=true
local events={}
local fromMp=GameMenu.new({state=mpState,live=function(o) return o~=nil end,log=function()end,registry=registry(),achievements=false,
 multiplayer={open=function() mpIsOpen=true events[#events+1]='mp-open' end,close=function() mpIsOpen=false events[#events+1]='mp-close' end,
  isOpen=function() return mpIsOpen end}})
local host={}
fromMp.multi={host=host}
fromMp.closeMultiplayer=function(self) self.multi=nil self.o.multiplayer.close() end
fromMp.openMultiplayer=function(self,_,h) self.multi={host=h,failed=true,openedAt=os.clock()} self.reopenedOn=h self.o.multiplayer.open() end
fromMp.openScreen=function(self) events[#events+1]='screen' self.open=true end
assert(fromMp:openFromMultiplayer({}),'Multiplayer opens the achievements screen')
assert(events[1]=='mp-close' and events[2]=='screen' and not mpIsOpen,'the Multiplayer screen is closed before the achievements screen opens')
assert(fromMp.lastHost==host,'the achievements screen sits on the game menu that hosted Multiplayer')
fromMp.open=false
fromMp:tick({IsInputKeyDown=function() return false end},.05)
assert(mpIsOpen and fromMp.reopenedOn==host and not fromMp.fromMulti,'closing the achievements screen reopens Multiplayer on the same game menu')
local count=#events
fromMp:tick({IsInputKeyDown=function() return false end},.05)
assert(#events==count,'Multiplayer is reopened only once')
local pcStub={IsInputKeyDown=function() return false end,GetWorld=function() return {} end}
mp.buildShield=function(self) self.shield={widget={},holder={SetKeyboardFocus=function()end}} return self.shield end
mp.widgetManager=function() return nil end
mp.queued='multiplayer'
mp:tick(pcStub,.05)
assert(mpOpen and mp.multi,'a click on Multiplayer opens the co-op menu')
mp.multi.checked=true mp.multi.overlay=true
mpCapture=true mpPressed='Escape'
mp:tick(pcStub,.05)
local t1=os.clock() while os.clock()-t1<.25 do end
mp:tick(pcStub,.05)
assert(mpOpen,'Esc while assigning a key does not close the menu')
mpCapture=false mpPressed=nil
mp:tick(pcStub,.05)
mpPressed='Escape'
mp:tick(pcStub,.05)
mpPressed=nil
local t2=os.clock() while os.clock()-t2<.25 do end
mp:tick(pcStub,.05)
assert(not mpOpen and not mp.multi,'Esc returns to the game menu and closes the co-op menu')
local onSubpage=true
mp.o.multiplayer.back=function() if onSubpage then onSubpage=false return true end return false end
mp.queued='multiplayer'
mp:tick(pcStub,.05)
mp.multi.checked=true mp.multi.overlay=true
mpPressed='Escape' mp:tick(pcStub,.05) mpPressed=nil
local t3=os.clock() while os.clock()-t3<.25 do end
mp:tick(pcStub,.05)
assert(mpOpen and mp.multi and not onSubpage,'Esc on a sub-page goes back one level and keeps the menu open')
mpPressed='Escape' mp:tick(pcStub,.05) mpPressed=nil
local t4=os.clock() while os.clock()-t4<.25 do end
mp:tick(pcStub,.05)
assert(not mpOpen and not mp.multi,'Esc on the first page returns to the game menu')
mp.o.multiplayer.back=nil
mp.queued='multiplayer'
mp:tick(pcStub,.05)
assert(mpOpen and mp.multi,'Multiplayer opens again')
mpOpen=false
mp:tick(pcStub,.05)
assert(mp.multi==nil,'closing the co-op menu from inside removes the Multiplayer screen')
remove(tmp)
print('PASS: custom achievements, Steam read-only rows, game menu button insertion and screen open/close.')
print('PASS: Multiplayer button in the game menu opens and closes the co-op menu.')
