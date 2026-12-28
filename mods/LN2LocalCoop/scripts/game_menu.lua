-- Botones del mod dentro del menú del propio juego (menú principal y pausa).
-- Añade botones al ButtonPanel de WDG_MainMenu y WDG_PauseMenu:
--  · Multijugador: abre el menú del cooperativo (antes F6) encima del menú del juego.
--  · Logros (opcional): pantalla con logros de Steam (solo lectura) y de The Second Shadow.
local Registry=require('coop_achievements')
local Runs=require('achievement_runs')
local M={}
M.__index=M

local HOSTS={WDG_MainMenu_C='ButtonCredits',WDG_PauseMenu_C='ButtonExit'} -- botón Logros va antes de este
local MULTIPLAYER_ANCHOR='ButtonSettings' -- Multijugador va justo antes de Ajustes
local FONT='/Game/Localization/Fonts/WesternAlphabet/Amorie-Modella-Bold_Font.Amorie-Modella-Bold_Font'
-- Solo blanco, como el menú del juego; el estado se marca con opacidad y texto.
local WHITE={R=1,G=1,B=1,A=1}
local BASE_SIZE=36
local ICON_DIR='achievement_icons/'        -- la DLL ln2_steam_icons escribe aquí los iconos de Steam
local PLACEHOLDER='logro_propio.png'       -- icono provisional de los logros del mod

local TEXT={
 button={es='Logros',en='Achievements'},
 multiplayer={es='Multijugador',en='Multiplayer'},
 title={es='Logros',en='Achievements'},
 steam={es='Steam',en='Steam'},
 mod={es='The Second Shadow',en='The Second Shadow'},
 overlay={es='Ver en Steam',en='Open in Steam'},
 back={es='Volver',en='Back'},
 unlocked={es='Desbloqueado',en='Unlocked'},
 locked={es='Bloqueado',en='Locked'},
 summary={es='%d de %d desbloqueados',en='%d of %d unlocked'},
 steamNote={es='Leídos de Steam. El mod no los desbloquea.',en='Read from Steam. The mod never unlocks them.'},
 modNote={es='Logros propios del mod. Se guardan en achievements.ini.',en="The mod's own achievements, saved in achievements.ini."},
 hint={es='Q / E o LB / RB  cambiar pestaña     Flechas  desplazar     Esc  volver',
  en='Q / E or LB / RB  switch tab     Arrows  scroll     Esc  back'},
 toast={es='Logro desbloqueado: %s',en='Achievement unlocked: %s'},
 empty={es='No se pudieron leer los logros de Steam.',en='Could not read the Steam achievements.'},
}
M.TEXT=TEXT

local function short(name) return (tostring(name):gsub('^.*::','')) end
local function str(v)
 if v==nil then return nil end
 if type(v)~='userdata' then return tostring(v) end
 local ok,r=pcall(function() return v:ToString() end)
 if ok and type(r)=='string' then return r end
 ok,r=pcall(function() return v:get() end)
 if ok then if type(r)=='userdata' then return str(r) end return r~=nil and tostring(r) or nil end
 return nil
end
-- UE4SS escribe cada parámetro de salida en una tabla pasada en su posición.
-- Se busca por nombre en todas las tablas y, si no, por posición.
local function out(tables,name,index)
 for _,t in ipairs(tables)do
  if type(t)=='table' and t[name]~=nil then return t[name] end
 end
 local t=index and tables[index]
 if type(t)=='table' then return t[1] end
 return nil
end
local function keys(tables)
 local parts={}
 for i,t in ipairs(tables)do
  local names={}
  if type(t)=='table' then for k,v in pairs(t)do names[#names+1]=tostring(k)..'='..tostring(v) end end
  parts[#parts+1]=i..':{'..table.concat(names,',')..'}'
 end
 return table.concat(parts,' ')
end

function M.new(o)
 local self=setmetatable({o=o,state=o.state,live=o.live,log=o.log or function()end,
  injected={},buttons={},hooked={},tab='steam',open=false,keys={},enumNames={}},M)
 -- Botones que se añaden a cada menú, en orden. Sin opciones: solo Logros (compatibilidad).
 self.entries={}
 if o.multiplayer then self.entries[#self.entries+1]={key='multiplayer',action='multiplayer',anchor=function() return MULTIPLAYER_ANCHOR end} end
 -- Desde la v0.9.0 los logros se abren desde el menú Multijugador; el botón propio
 -- en el menú del juego solo se añade con achievementsButton=true.
 if o.achievements~=false and o.achievementsButton then self.entries[#self.entries+1]={key='button',action='open',anchor=function(cls) return HOSTS[cls] end} end
 self.registry=o.registry or Registry.new({path=o.root and (o.root..'achievements.ini'),log=self.log,
  notify=function(d) self:toast(d) end})
 self.runs=o.runs or Runs.new({path=o.root and (o.root..'achievement_runs.ini'),log=self.log})
 return self
end

function M:lang() return self.state.language=='en' and 'en' or 'es' end
function M:t(key) return Registry.pick(TEXT[key],self:lang()) end
function M:ctx(ref) return {coop=self.state.enabled==true,six=self.state.playAsSix==true,ref=ref} end

-------------------------------------------------------------------- Steam (solo lectura)
function M:steamSystem()
 if not self.live(self.system) then self.system=FindFirstOf('AchievementSystem') end
 return self.live(self.system) and self.system or nil
end

function M:loadEnum()
 if next(self.enumNames) then return end
 local e=StaticFindObject('/Script/Helios.EAchievement')
 if not self.live(e) then return end
 pcall(function() e:ForEachName(function(n,v) self.enumNames[v]=short(str(n) or '') end) end)
end

function M:steamList()
 if self.steamCache then return self.steamCache end
 self:loadEnum()
 local set=StaticFindObject('/Script/Helios.Default__AchievementsProjectSettings')
 if not self.live(set) then return {} end
 local list={}
 local ok,err=pcall(function()
  set.AchievementList:ForEach(function(_,el)
   local d=el:get()
   local e=d.AchievementEnum
   list[#list+1]={enum=e,id=str(d.AchievementID) or tostring(e),name=self.enumNames[e],target=tonumber(d.TargetCount) or 0}
  end)
 end)
 if not ok then self.log('Logros: no se pudo leer AchievementList: '..tostring(err)) end
 if #list>0 then self.steamCache=list end
 return list
end

function M:cacheSteamTexts(pc)
 if self.textsRequested or not self.live(pc) then return end
 self.textsRequested=true
 local proxy=StaticFindObject('/Script/OnlineSubsystemUtils.Default__AchievementQueryCallbackProxy')
 if not self.live(proxy) then return end
 for _,fn in ipairs({'CacheAchievements','CacheAchievementDescriptions'})do
  local ok,err=pcall(function()
   local p=proxy[fn](proxy,pc,pc)
   if self.live(p) then p:Activate() end
  end)
  if not ok then self.log('Logros: '..fn..' '..tostring(err)) end
 end
end

function M:steamEngine(pc)
 local sys=self:steamSystem()
 local lib=StaticFindObject('/Script/OnlineSubsystemUtils.Default__AchievementBlueprintLibrary')
 local engine={}
 function engine.list() return self:steamList() end
 function engine.unlocked(e)
  if not sys then return false end
  local ok,v=pcall(function() return sys:IsAchievementUnlockedPlatform(e) end)
  if ok and v then return true end
  return false
 end
 function engine.progress(e)
  if not sys then return nil end
  local t={{},{}}
  sys:GetAchievementProgress(e,t[1],t[2])
  return tonumber(str(out(t,'Count',1)))
 end
 if self.live(lib) and self.live(pc) then
  function engine.describe(id)
   local t={{},{},{},{},{}}
   lib:GetCachedAchievementDescription(pc,pc,FName(id),t[1],t[2],t[3],t[4],t[5])
   local found=out(t,'bFoundID',1)
   if found==false then return nil end
   local title=str(out(t,'Title',2))
   local desc=str(out(t,'UnlockedDescription',4)) or str(out(t,'LockedDescription',3))
   local hidden=out(t,'bHidden',5)
   if not self.describedOnce then
    self.describedOnce=true
    self.log('Logros: texto de Steam para '..id..' -> '..tostring(title)..' | '..tostring(desc)..' | '..keys(t))
   end
   return title,desc,hidden==true
  end
 end
 return engine
end

-- Deja constancia en UE4SS.log de los eventos de logro que manda el juego, para
-- comprobar en una partida real que llegan los de cada capítulo y el del final.
local NOTED={CompleteWilderness=true,CompleteSchool=true,CompleteHospital=true,CompletePaleCity=true,GameComplete=true}
function M:noteGameEvent(name)
 self.noted=self.noted or {}
 if NOTED[name] or not self.noted[name] then
  self.noted[name]=true
  local ctx=self:ctx()
  self.log('Logros: evento del juego '..tostring(name)..' (coop='..tostring(ctx.coop)..', six='..tostring(ctx.six)..')')
 end
end

function M:hookGameAchievements()
 if self.gameHooks then return end
 self.gameHooks=true
 local function nameOf(param)
  local ok,v=pcall(function() return param:get() end)
  if not ok then return nil end
  self:loadEnum()
  return self.enumNames[v]
 end
 local function hook(path,amountOf)
  local ok,err=pcall(RegisterHook,path,function(_,a,b)
   local name=nameOf(a)
   if not name then return end
   local amount,ref=1,nil
   if amountOf then amount,ref=amountOf(b) end
   self:noteGameEvent(name)
   local okE,errE=pcall(self.registry.event,self.registry,'game:'..name,amount or 1,self:ctx(ref))
   if not okE then self.log('Logros: evento '..name..' '..tostring(errE)) end
   if Runs.CHAPTERS[name] then self:chapterDone(name) end
   self.dirtyScreen=true
  end)
  if not ok then self.log('Logros: no se pudo enganchar '..path..' '..tostring(err)) end
 end
 hook('/Script/Helios.AchievementSystem:RequestUnlockAchievement')
 hook('/Script/Helios.AchievementSystem:IncrementAchievementCount',function(b)
  local ok,v=pcall(function() return b:get() end)
  return ok and tonumber(v) or 1
 end)
 -- La referencia identifica qué coleccionable se recogió (cada niño fantasma tiene la suya).
 hook('/Script/Helios.AchievementSystem:IncrementAchievementReference',function(b)
  return 1,str(b)
 end)
end

-------------------------------------------------------------------- Botón en el menú del juego
-- Los menús del juego viven dentro de un HeliosLayerWidget, no directamente en el
-- viewport, así que IsInViewport() es falso para ellos: se usa la visibilidad de Slate.
local function shown(w)
 local ok,v=pcall(function() return w:IsInViewport() end)
 if ok and v then return true end
 ok,v=pcall(function() return w:IsVisible() end)
 return ok and v==true
end
M.shown=shown

local function className(w)
 local ok,n=pcall(function() return w:GetClass():GetFName():ToString() end)
 return ok and n or nil
end

function M:font()
 if not self.live(self.fontObject) then
  self.fontObject=StaticFindObject(FONT)
  if not self.live(self.fontObject) then pcall(LoadAsset,FONT); self.fontObject=StaticFindObject(FONT) end
 end
 return self.live(self.fontObject) and self.fontObject or nil
end

-- Aplica la fuente del menú del juego (si ya se copió) a escala de su tamaño,
-- en blanco con la opacidad indicada.
function M:style(text,scale,alpha)
 local g=self.gameFont
 local base=(g and tonumber(g.size)) or BASE_SIZE
 local size=math.max(14,math.floor(base*scale+.5))
 local object=g and self.live(g.object) and g.object or self:font()
 if object then pcall(function() text:SetFont({FontObject=object,Size=size,TypefaceFontName=FName('None')}) end) end
 local c=g and g.color or WHITE
 pcall(function() text:SetColorAndOpacity({SpecifiedColor={R=c.R,G=c.G,B=c.B,A=alpha or 1},ColorUseRule=0}) end)
 self:shadow(text)
 return text
end

-- La sombra de la letra, igual que en los botones del juego.
function M:shadow(text)
 local shadow=self.gameFont and self.gameFont.shadow
 if not shadow then return end
 pcall(function() text:SetShadowOffset(shadow.offset);text:SetShadowColorAndOpacity(shadow.color) end)
end

function M:makeText(tree,source,label,size,color)
 local cls=StaticFindObject(source and '/Script/Helios.HeliosTextBlock' or '/Script/UMG.TextBlock')
 local text=StaticConstructObject(cls,tree)
 if source then
  pcall(function() text.mUseCultureFont=source.mUseCultureFont end)
  pcall(function() text:SetFont(source.Font) end)
  pcall(function() text:SetColorAndOpacity(source.ColorAndOpacity) end)
  pcall(function() text:SetShadowOffset(source.ShadowOffset) end)
  pcall(function() text:SetShadowColorAndOpacity(source.ShadowColorAndOpacity) end)
  pcall(function() text:SetJustification(source.Justification) end)
 else
  local font=self:font()
  if font then text:SetFont({FontObject=font,Size=size or 22,TypefaceFontName=FName('None')}) end
  text:SetColorAndOpacity({SpecifiedColor=color or WHITE,ColorUseRule=0})
  text:SetShadowColorAndOpacity({R=0,G=0,B=0,A=.9})
  text:SetShadowOffset({X=1,Y=1})
 end
 if size and source then pcall(function() text:SetFontSize(size) end) end
 text:SetText(FText(label))
 return text
end

-- El aspecto y la animación de un botón del juego (crecer y aclararse al elegirlo, hundirse al
-- pulsarlo, fondo, márgenes) para los del mod. Se leen números sueltos: pasar estructuras del
-- juego enteras de un objeto a otro lo cerraba.
local BUTTON_FIELDS={'mFadeTime','mMinScale','mMaxScale','mPressedScale','mPressedFadeTime','mMinOpacity','mMaxOpacity',
 'mShouldPlayClickSound'}
local COLOR,MARGIN={'R','G','B','A'},{'Left','Top','Right','Bottom'}
local function numbers(from,names)
 local result={}
 for _,name in ipairs(names)do
  local value=from[name]
  assert(type(value)=='number',name)
  result[name]=value
 end
 return result
end
function M.buttonLook(button)
 local look={fields={},brushes={},parts={}}
 for _,name in ipairs(BUTTON_FIELDS)do
  pcall(function()
   local value=button[name]
   if type(value)=='number' or type(value)=='boolean' then
    look.fields[name]=value
    look.parts[#look.parts+1]=name..'='..tostring(value)
   end
  end)
 end
 pcall(function() look.background=numbers(button.BackgroundColor,COLOR) end)
 for _,name in ipairs({'Normal','Hovered','Pressed','Disabled'})do
  pcall(function()
   local brush=button.WidgetStyle[name]
   look.brushes[name]={draw=brush.DrawAs,tint=numbers(brush.TintColor.SpecifiedColor,COLOR)}
   look.parts[#look.parts+1]=name..'='..tostring(brush.DrawAs)..'/'..tostring(look.brushes[name].tint.A)
  end)
 end
 pcall(function() look.padding=numbers(button:GetContent().Slot.Padding,MARGIN) end)
 return look
end
function M.applyLook(button,look)
 for name,value in pairs(look.fields)do pcall(function() button[name]=value end) end
 if look.background then pcall(function() button:SetBackgroundColor(look.background) end) end
 for name,brush in pairs(look.brushes)do
  pcall(function()
   local mine=button.WidgetStyle[name]
   if type(brush.draw)=='number' and mine.DrawAs~=brush.draw then mine.DrawAs=brush.draw end
   local tint=mine.TintColor.SpecifiedColor
   for _,channel in ipairs(COLOR)do if tint[channel]~=brush.tint[channel] then tint[channel]=brush.tint[channel] end end
  end)
 end
end

local function copySlot(from,to)
 if not (from and to) then return end
 pcall(function() to:SetPadding(from.Padding) end)
 pcall(function() to:SetSize(from.Size) end)
 pcall(function() to:SetHorizontalAlignment(from.HorizontalAlignment) end)
 pcall(function() to:SetVerticalAlignment(from.VerticalAlignment) end)
end

-- Inserta child antes de anchor en un VerticalBox moviendo al final los que van detrás.
function M.insertBefore(panel,child,anchor,live)
 local count=panel:GetChildrenCount()
 local index
 for i=0,count-1 do
  local c=panel:GetChildAt(i)
  if anchor and live(c) and c:GetAddress()==anchor:GetAddress() then index=i break end
 end
 if not index then
  local slot=panel:AddChild(child)
  return slot,count
 end
 local tail={}
 for i=index,count-1 do
  local c=panel:GetChildAt(i)
  local s=c.Slot
  tail[#tail+1]={widget=c,slot={Padding=s.Padding,Size=s.Size,HorizontalAlignment=s.HorizontalAlignment,VerticalAlignment=s.VerticalAlignment}}
 end
 local mine
 local ok,err=pcall(function()
  for _,item in ipairs(tail)do panel:RemoveChild(item.widget) end
  mine=panel:AddChild(child)
  copySlot(tail[1].slot,mine)
  for _,item in ipairs(tail)do copySlot(item.slot,panel:AddChild(item.widget)) end
 end)
 if not ok then
  -- Recupera cualquier botón original que haya quedado fuera del panel.
  for _,item in ipairs(tail)do
   local parent
   pcall(function() parent=item.widget:GetParent() end)
   if not live(parent) then pcall(function() copySlot(item.slot,panel:AddChild(item.widget)) end) end
  end
  error(err)
 end
 return mine,index
end

-- Copia tamaño, tipografía y color del texto de un botón original (Settings) leyendo
-- sus campos y construyendo estructuras nuevas, sin pasar estructuras del juego.
function M:matchGameText(menu,text)
 local ok,err=pcall(function()
  local src=menu.ButtonSettings:GetContent()
  local font=src.Font
  local size=tonumber(font.Size)
  local object=font.FontObject
  if size and size>0 and self.live(object) then
   text:SetFont({FontObject=object,Size=size,TypefaceFontName=font.TypefaceFontName})
  end
  local c=src.ColorAndOpacity.SpecifiedColor
  text:SetColorAndOpacity({SpecifiedColor={R=c.R,G=c.G,B=c.B,A=c.A},ColorUseRule=0})
  self.gameFont={object=object,size=size,color={R=c.R,G=c.G,B=c.B}}
  pcall(function()
   local offset,shade=src.ShadowOffset,src.ShadowColorAndOpacity
   self.gameFont.shadow={offset={X=offset.X,Y=offset.Y},color={R=shade.R,G=shade.G,B=shade.B,A=shade.A}}
  end)
  self:shadow(text)
 end)
 if not ok then self.log('Logros: no se copió el estilo del texto: '..tostring(err)) end
end

-- Versión prudente: botón con estilo propio, añadido al final del panel y con un
-- registro por paso para localizar cualquier fallo del motor.
-- El panel del menú ya tiene los botones del juego delante de los que va el nuestro.
function M:panelReady(menu)
 local ok,ready=pcall(function()
  local panel=menu.ButtonPanel
  if not self.live(panel) then return false end
  local cls=className(menu)
  local present={}
  for i=0,panel:GetChildrenCount()-1 do
   local c=panel:GetChildAt(i)
   if self.live(c) then present[c:GetAddress()]=true end
  end
  for _,entry in ipairs(self.entries)do
   local anchor=menu[entry.anchor(cls)]
   if not (self.live(anchor) and present[anchor:GetAddress()]) then return false end
  end
  return true
 end)
 return ok and ready==true
end

-- ¿Este menú ya tiene el botón? El juego crea una pausa nueva cada vez y puede reutilizar la
-- dirección de la anterior: solo cuenta si el botón sigue en el panel de este menú.
function M:has(menu)
 local entry=self.injected[menu:GetAddress()]
 if not entry then return false end
 if entry.failed then return self.live(entry.menu) end
 local ok,same=pcall(function()
  local button=entry.added[1].button
  return self.live(button) and button:GetParent():GetAddress()==menu.ButtonPanel:GetAddress()
 end)
 return ok and same==true
end

function M:inject(menu)
 if not self.live(menu) then return end
 local key=menu:GetAddress()
 if self:has(menu) then return end
 local cls=className(menu)
 if not (cls and HOSTS[cls]) then return end
 self.injected[key]={menu=menu,failed=true}
 local function step(n) self.log('Menú del juego: paso '..n..' ('..cls..')') end
 local added={}
 local ok,err=pcall(function()
  step('1 panel')
  local panel=menu.ButtonPanel
  assert(self.live(panel),'sin ButtonPanel')
  local tree=menu.WidgetTree
  assert(self.live(tree),'sin WidgetTree')
  for _,entry in ipairs(self.entries)do
   step('2 boton '..entry.key)
   local btn=StaticConstructObject(StaticFindObject('/Script/Helios.HeliosButton'),tree)
   assert(self.live(btn),'no se creó el botón')
   local text=self:makeText(tree,nil,self:t(entry.key),30,WHITE)
   self:matchGameText(menu,text)
   local anchor
   pcall(function() anchor=menu[entry.anchor(cls)] end)
   local look=self.live(anchor) and M.buttonLook(anchor) or nil
   if look then
    M.applyLook(btn,look)
    if not self.lookLogged then self.lookLogged=true;self.log('Menú del juego: botón copiado de '..entry.anchor(cls)..': '..table.concat(look.parts,' ')) end
   end
   btn:SetContent(text)
   if look and look.padding then pcall(function() text.Slot:SetPadding(look.padding) end) end
   local okInsert,errInsert=pcall(M.insertBefore,panel,btn,self.live(anchor) and anchor or nil,self.live)
   if not okInsert then
    self.log('Menú del juego: inserción ordenada falló ('..tostring(errInsert)..'), se añade al final')
    local parent
    pcall(function() parent=btn:GetParent() end)
    if not self.live(parent) then panel:AddChild(btn) end
   end
   added[#added+1]={button=btn,text=text,key=entry.key,action=entry.action}
   self.buttons[btn:GetAddress()]=entry.action
   self.hostOf=self.hostOf or {}
   self.hostOf[btn:GetAddress()]=menu
  end
  self.injected[key]={menu=menu,added=added,language=self:lang()}
  -- Nueva partida reinicia los logros de capítulo y el contrarreloj como Six.
  pcall(function()
   local newGame=menu.ButtonNewGame
   if self.live(newGame) then self.buttons[newGame:GetAddress()]='newgame' end
  end)
  self.log('Menú del juego: '..#added..' botón(es) añadidos a '..cls)
 end)
 if not ok then self.log('Menú del juego: no se pudo añadir el botón a '..tostring(cls)..': '..tostring(err)) end
end

-- El botón se pone antes de que el menú se dibuje por primera vez, para que salga con los del
-- juego: cuando el juego lo apila o empieza a mostrarlo y, si esos avisos no llegan, en el
-- siguiente fotograma (drainPending).
M.SHOWING={'/Script/Helios.HeliosMenuWidget:OnMenuPushed','/Script/Helios.HeliosMenuWidget:OnStartFadingIn'}
function M:prepare(menu,via)
 if not (self.live(menu) and HOSTS[className(menu) or '']) then return false end
 if self:has(menu) or not self:panelReady(menu) then return false end
 self:inject(menu)
 local placed=not self.injected[menu:GetAddress()].failed
 if placed then self.log('Menú del juego: botón puesto '..via) end
 return placed
end
function M:watchShowing()
 for _,path in ipairs(M.SHOWING)do
  local ok,err=pcall(RegisterHook,path,function(ctx)
   pcall(function() self:prepare(ctx:get(),'al abrirse') end)
  end)
  if not ok then self.log('Menú del juego: sin aviso '..path..': '..tostring(err)) end
 end
end
-- Menús nuevos que aún no tienen el botón. Barato si no hay ninguno: corre en cada fotograma.
function M:drainPending()
 if not self.pending then return end
 local keep={}
 self.waiting=self.waiting or {}
 for _,menu in ipairs(self.pending)do
  if self.live(menu) and not self:has(menu) and not self:prepare(menu,'antes de mostrarse') then
   local key=menu:GetAddress()
   self.waiting[key]=self.waiting[key] or os.clock()
   -- Si no se pueden leer los botones del juego, se añade igual con el menú ya a la vista.
   if os.clock()-self.waiting[key]>1.5 and shown(menu) then self:inject(menu) else keep[#keep+1]=menu end
  end
 end
 if #keep==0 then self.pending,self.waiting=nil,nil else self.pending=keep end
end

function M:watchMenus()
 pcall(NotifyOnNewObject,'/Script/Helios.HeliosMenuWidget',function(o)
  local cls=className(o)
  -- Registro de los menús del juego que se abren (una vez por clase), para
  -- poder reutilizarlos, por ejemplo la pantalla de sombreros.
  self.seenClasses=self.seenClasses or {}
  if cls and not self.seenClasses[cls] then
   self.seenClasses[cls]=true
   local full=''
   pcall(function() full=o:GetFullName() end)
   if not full:find('Default__',1,true) then self.log('Menú del juego visto: '..cls..' | '..full) end
   if self.o.seen then pcall(self.o.seen,cls,full,o) end
  end
  if not (cls and HOSTS[cls]) then return end
  local name=''
  pcall(function() name=o:GetFullName() end)
  if name:find('WidgetArchetype',1,true) or name:find('Default__',1,true) then return end
  self.pending=self.pending or {}
  self.pending[#self.pending+1]=o
  self.log('Logros: menú detectado '..cls)
 end)
 pcall(RegisterHook,'/Script/Helios.HeliosButton:Clicked',function(ctx)
  local ok,btn=pcall(function() return ctx:get() end)
  if not (ok and self.live(btn)) then return end
  local page=self.state.native
  if page and page:clicked(btn:GetAddress()) then return end
  local action=self.buttons[btn:GetAddress()]
  if action then
   self.queued=action
   if self.hostOf and self.hostOf[btn:GetAddress()] then self.lastHost=self.hostOf[btn:GetAddress()] end
  end
 end)
end

-------------------------------------------------------------------- Pantalla de logros
local function full(slot)
 slot:SetAnchors({Minimum={X=0,Y=0},Maximum={X=1,Y=1}})
 slot:SetOffsets({Left=0,Top=0,Right=0,Bottom=0})
end

function M:buildScreen(pc)
 local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
 local cls=StaticFindObject('/Script/Helios.HeliosMenuWidget')
 self.log('Logros: pantalla paso 1 crear')
 local w=lib:Create(pc,cls,pc)
 assert(self.live(w),'no se pudo crear la pantalla de logros')
 self.log('Logros: pantalla paso 2 arbol')
 local tree=w.WidgetTree
 if not self.live(tree) then
  tree=StaticConstructObject(StaticFindObject('/Script/UMG.WidgetTree'),w)
  w.WidgetTree=tree
 end
 local function new(class) return StaticConstructObject(StaticFindObject('/Script/UMG.'..class),tree) end
 local root=new('CanvasPanel')
 tree.RootWidget=root
 local bg=new('Image')
 bg:SetColorAndOpacity({R=0,G=0,B=0,A=.6})
 full(root:AddChildToCanvas(bg))
 local column=new('VerticalBox')
 local cs=root:AddChildToCanvas(column)
 cs:SetAnchors({Minimum={X=.16,Y=.07},Maximum={X=.84,Y=.93}})
 cs:SetOffsets({Left=0,Top=0,Right=0,Bottom=0})
 local function add(widget,pad,fill,center)
  local s=column:AddChildToVerticalBox(widget)
  if pad then s:SetPadding({Left=0,Top=pad,Right=0,Bottom=0}) end
  if fill then s:SetSize({SizeRule=1,Value=1}) end
  if center then s:SetHorizontalAlignment(2) end
  return s
 end
 self.log('Logros: pantalla paso 3 contenido')
 local title=self:style(self:makeText(tree,nil,self:t('title'),44),1.25)
 add(title,0,false,true)
 local tabs=new('HorizontalBox')
 add(tabs,18,false,true)
 local function tab(action,key)
  local b=StaticConstructObject(StaticFindObject('/Script/Helios.HeliosButton'),tree)
  local t=self:style(self:makeText(tree,nil,self:t(key),26),.8)
  b:SetContent(t)
  local s=tabs:AddChildToHorizontalBox(b)
  s:SetPadding({Left=18,Top=0,Right=18,Bottom=0})
  self.buttons[b:GetAddress()]=action
  return b,t
 end
 local screen={widget=w,tree=tree,tabs={}}
 screen.tabs.steam={tab('tab:steam','steam')}
 screen.tabs.mod={tab('tab:mod','mod')}
 screen.overlayButton={tab('overlay','overlay')}
 screen.backButton={tab('back','back')}
 pcall(function() w.ButtonPanel=tabs end)
 screen.summary=self:style(self:makeText(tree,nil,'',20),.72)
 add(screen.summary,14,false,true)
 screen.note=self:style(self:makeText(tree,nil,'',16),.55,.85)
 add(screen.note,4,false,true)
 local scroll=new('ScrollBox')
 add(scroll,18,true,false)
 local list=new('VerticalBox')
 scroll:AddChild(list)
 screen.scroll,screen.list,screen.rows=scroll,list,{}
 screen.hint=self:style(self:makeText(tree,nil,self:t('hint'),15),.5,.85)
 add(screen.hint,10,false,true)
 self.screen=screen
 self.log('Logros: pantalla paso 4 lista')
 return screen
end

-------------------------------------------------------------------- Iconos
-- Ruta del icono de una fila. Steam: el PNG que escribió ln2_steam_icons.dll con el
-- nombre de API del logro. Mod: el campo icon de la definición o el provisional.
function M.iconPath(root,tab,data,exists)
 if not root or not data then return nil end
 if tab=='steam' then
  local id=tostring(data.id or '')
  if not id:match('^[%w_%-]+$') then return nil end
  local path=root..ICON_DIR..id..'.png'
  return exists(path) and path or nil
 end
 -- Bloqueado: siempre el icono común de logro bloqueado (logro_propio.png).
 if data.unlocked then
  local custom=data.icon and tostring(data.icon)
  if custom and custom:match('^[%w_%-%.]+%.png$') and not custom:find('..',1,true) and exists(root..custom) then return root..custom end
  local id=tostring(data.id or '')
  if id:match('^[%w_]+$') and exists(root..'logro_'..id..'.png') then return root..'logro_'..id..'.png' end
 end
 local path=root..PLACEHOLDER
 return exists(path) and path or nil
end

local function fileExists(path)
 if not (io and io.open) then return false end
 local f=io.open(path,'rb')
 if f then f:close() return true end
 return false
end

function M:exists(path)
 self.seen=self.seen or {}
 if self.seen[path] then return true end
 local ok=fileExists(path)
 if ok then self.seen[path]=true end
 return ok
end

function M:texture(path,pc)
 self.textures=self.textures or {}
 local tex=self.textures[path]
 if self.live(tex) then return tex end
 self.textures[path]=nil
 local ok,result=pcall(function()
  local lib=StaticFindObject('/Script/Engine.Default__KismetRenderingLibrary')
  return lib:ImportFileAsTexture2D(pc,path)
 end)
 if ok and self.live(result) then self.textures[path]=result return result end
 if not (self.iconErrors and self.iconErrors[path]) then
  self.iconErrors=self.iconErrors or {}
  self.iconErrors[path]=true
  self.log('Logros: no se pudo cargar el icono '..path..': '..tostring(result))
 end
 return nil
end

function M:setIcon(r,data,pc)
 if not r.icon then return end
 local path=M.iconPath(self.o.root,self.tab,data,function(p) return self:exists(p) end)
 local tex=path and pc and self:texture(path,pc)
 if not tex then r.icon:SetVisibility(2) r.iconPath=nil return end
 if r.iconPath~=path then
  local side=r.iconSide
  pcall(function() r.icon:SetBrushFromTexture(tex,false) end)
  pcall(function() r.icon:SetBrushSize({X=side,Y=side}) end)
  r.iconPath=path
 end
 -- Steam ya entrega el icono gris si está bloqueado; los del mod usan su icono de bloqueado.
 local alpha=1
 pcall(function() r.icon:SetColorAndOpacity({R=1,G=1,B=1,A=alpha}) end)
 r.icon:SetVisibility(0)
end

-- Carga la DLL que pide a Steam los iconos. Solo lectura: no desbloquea nada.
function M:loadIconHelper()
 local root=self.o.root
 if not root or not fileExists(root..'ln2_steam_icons.dll') then self.log('Logros: sin ln2_steam_icons.dll, filas sin icono de Steam') return end
 local ok,a,b=pcall(package.loadlib,root..'ln2_steam_icons.dll','*')
 if ok and a then self.log('Logros: lector de iconos de Steam cargado')
 else self.log('Logros: no se cargó ln2_steam_icons.dll: '..tostring(ok and b or a)) end
end

function M:row(i)
 local s=self.screen
 local r=s.rows[i]
 if r then return r end
 local box=StaticConstructObject(StaticFindObject('/Script/UMG.HorizontalBox'),s.tree)
 local slot=s.list:AddChildToVerticalBox(box)
 slot:SetPadding({Left=8,Top=i==1 and 0 or 20,Right=8,Bottom=0})
 local base=(self.gameFont and tonumber(self.gameFont.size)) or BASE_SIZE
 local side=math.max(48,math.floor(base*1.9+.5))
 local icon
 pcall(function()
  icon=StaticConstructObject(StaticFindObject('/Script/UMG.Image'),s.tree)
  icon:SetBrushSize({X=side,Y=side})
  local is=box:AddChildToHorizontalBox(icon)
  is:SetPadding({Left=0,Top=0,Right=18,Bottom=0})
  is:SetVerticalAlignment(1)
  icon:SetVisibility(2)
 end)
 local textBox=StaticConstructObject(StaticFindObject('/Script/UMG.VerticalBox'),s.tree)
 local ts=box:AddChildToHorizontalBox(textBox)
 pcall(function() ts:SetSize({SizeRule=1,Value=1}) ts:SetVerticalAlignment(2) end)
 local head=self:style(self:makeText(s.tree,nil,'',23),.72)
 local desc=self:style(self:makeText(s.tree,nil,'',17),.56,.9)
 pcall(function() desc:SetAutoWrapText(true) end)
 textBox:AddChildToVerticalBox(head)
 textBox:AddChildToVerticalBox(desc)
 r={box=box,head=head,desc=desc,icon=icon,iconSide=side}
 s.rows[i]=r
 return r
end

function M:refresh(pc)
 local s=self.screen
 if not s then return end
 local language=self:lang()
 local rows,done,total
 if self.tab=='steam' then
  local ok,a,b,c=pcall(Registry.steamRows,self:steamEngine(pc),language)
  if ok then rows,done,total=a,b,c else self.log('Logros: lectura de Steam falló: '..tostring(a)) rows,done,total={},0,0 end
 else
  rows,done,total=self.registry:rows(language)
 end
 for key,pair in pairs(s.tabs)do
  local active=self.tab==key
  self:style(pair[2],.8,active and 1 or .45)
 end
 if total==0 and self.tab=='steam' then
  s.summary:SetText(FText(self:t('empty')))
 else
  s.summary:SetText(FText(string.format(self:t('summary'),done,total)))
 end
 s.note:SetText(FText(self:t(self.tab=='steam' and 'steamNote' or 'modNote')))
 for i,data in ipairs(rows)do
  local r=self:row(i)
  local status=data.unlocked and self:t('unlocked') or (data.progress or self:t('locked'))
  r.head:SetText(FText(data.title..'   ·   '..status))
  self:style(r.head,.72,data.unlocked and 1 or .8)
  r.desc:SetText(FText(data.desc or ''))
  self:setIcon(r,data,pc)
  r.box:SetVisibility(0)
 end
 for i=#rows+1,#s.rows do s.rows[i].box:SetVisibility(2) end
 self.shownRevision=self.registry.revision
 self.dirtyScreen=false
end

function M:focusTabs()
 local s=self.screen
 if not s then return end
 local b=s.tabs[self.tab] and s.tabs[self.tab][1]
 if self.live(b) then pcall(function() b:SetKeyboardFocus() end) end
end

function M:widgetManager()
 if not self.live(self.manager) then self.manager=FindFirstOf('WidgetManager') end
 return self.live(self.manager) and self.manager or nil
end

-- ¿Está esta pantalla arriba del todo en la pila del juego? nil si el juego no lo dice. Con
-- Esc y B el juego quita él mismo la de arriba: antes de quitar otra hay que mirarlo.
function M:onTop(w)
 local ok,top=pcall(function()
  local layer=w:GetLayerWidget()
  local mine,count=w:GetAddress(),layer:WidgetCount()
  for _,i in ipairs({count-1,0})do
   local other=layer:GetWidgetAt(i)
   if self.live(other) and other:GetAddress()==mine then return true end
  end
  return false
 end)
 if ok then return top end
end

function M:openScreen(pc)
 if self.open then return end
 self:cacheSteamTexts(pc)
 local ok,err=pcall(function()
  if not (self.screen and self.live(self.screen.widget)) then self:buildScreen(pc) end
  self:refresh(pc)
  local w=self.screen.widget
  local manager=self:widgetManager()
  self.pushed=false
  self.log('Logros: pantalla paso 5 apilar')
  if manager then
   local okPush,errPush=pcall(function() manager:PushMenuWidget(w) end)
   self.pushed=okPush
   if not okPush then self.log('Logros: PushMenuWidget falló: '..tostring(errPush)) end
  end
  self.log('Logros: pantalla abierta (apilada='..tostring(self.pushed)..')')
  self.open=true
  self.openedAt=os.clock()
  self.checkedPush=false
  self:focusTabs()
  self.world=pc:GetWorld()
  pcall(function() self.screen.scroll:SetScrollOffset(0) end)
 end)
 if not ok then self.log('Logros: no se pudo abrir la pantalla: '..tostring(err)) self.open=false end
end

-- Abre la pantalla de logros desde el menú Multijugador. Primero se cierra el menú
-- Multijugador (se desapila su pantalla), así la de logros queda directamente encima
-- del menú del juego, como cuando tenía su propio botón. Al cerrarla se vuelve a abrir
-- el menú Multijugador sobre el mismo menú del juego.
-- Con la página nativa no hace falta cerrar nada: espera debajo y vuelve por la misma fila.
function M:openFromMultiplayer(pc)
 local host=(self.multi and self.multi.host) or self.lastHost
 local page=self.state.native
 if self.multi and page and page:busy() then
  if page.phase~='open' then return false end
  self.lastHost=host
  self:openScreen(pc)
  if not self.open then return false end
  self.fromMulti={host=host,parked=true}
  self.state.menuPage='achievements'
  return true
 end
 if self.multi then self:closeMultiplayer() end
 self.lastHost=host
 self:openScreen(pc)
 self.fromMulti=self.open and {host=host} or nil
 if not self.open and self.o.multiplayer then self:openMultiplayer(pc,host) end
 return self.open
end

function M:inViewport()
 local s=self.screen
 if not (s and self.live(s.widget)) then return false end
 return shown(s.widget)
end

function M:closeScreen()
 if not self.open then return end
 self.open=false
 self.log('Logros: pantalla cerrada (capa propia='..tostring(self.overlay==true)..', visible='..tostring(self:inViewport())..')')
 local s=self.screen
 if not (s and self.live(s.widget)) then return end
 if self.overlay then
  pcall(function() s.widget:RemoveFromParent() end)
  if self.hiddenHost and self.live(self.hiddenHost) then pcall(function() self.hiddenHost:SetVisibility(4) end) end
  self.overlay,self.hiddenHost=false,nil
 elseif self:inViewport() and self:onTop(s.widget)~=false then
  local manager=self:widgetManager()
  local ok=manager and self.live(self.world) and pcall(function() manager:PopMenuWidget(self.world) end)
  if not ok then pcall(function() s.widget:RemoveFromParent() end) end
 end
end

-- Si el juego no mostró la pantalla al apilarla, se muestra encima del menú.
function M:ensureVisible(host)
 -- La página nativa se funde antes de dejarle el sitio: se le da más tiempo.
 local wait=self.fromMulti and self.fromMulti.parked and .8 or .35
 if not self.open or self.overlay or self.checkedPush or os.clock()-self.openedAt<wait then return end
 self.checkedPush=true
 if self:inViewport() then return end
 pcall(function() self.screen.widget:AddToViewport(9500) end)
 self.overlay=true
 if self.live(host) then self.hiddenHost=host pcall(function() host:SetVisibility(2) end) end
 self:focusTabs()
 self.log('Logros: la pantalla se muestra como capa propia')
end

function M:toast(d)
 local text=string.format(self:t('toast'),Registry.pick(d.title,self:lang()))
 local ok=false
 local manager=self:widgetManager()
 local viewport=FindFirstOf('GameViewportClient')
 local world=self.live(viewport) and viewport.World or nil
 if manager and self.live(world) then
  ok=pcall(function() manager:ShowHintWidget(world,FText(text),4.0) end)
 end
 if not ok then self.log(text) end
 self.dirtyScreen=true
end

-------------------------------------------------------------------- Multijugador
-- El menú del cooperativo es una pantalla más del juego (native_page), apilada encima de su
-- menú. Si esa página no se puede usar, lo dibuja coop_ui en su propia capa y aquí se apila
-- una pantalla vacía que recibe el foco: así el menú del juego queda debajo, no reacciona a
-- Enter ni a las flechas y su «volver» (Esc / B) nos cierra.
function M:buildShield(pc)
 local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
 local w=lib:Create(pc,StaticFindObject('/Script/Helios.HeliosMenuWidget'),pc)
 assert(self.live(w),'no se pudo crear la pantalla de Multijugador')
 local tree=w.WidgetTree
 if not self.live(tree) then
  tree=StaticConstructObject(StaticFindObject('/Script/UMG.WidgetTree'),w)
  w.WidgetTree=tree
 end
 local root=StaticConstructObject(StaticFindObject('/Script/UMG.CanvasPanel'),tree)
 tree.RootWidget=root
 -- Botón invisible que solo guarda el foco del teclado y del mando.
 local holder=StaticConstructObject(StaticFindObject('/Script/Helios.HeliosButton'),tree)
 pcall(function() holder:SetRenderOpacity(0) end)
 root:AddChildToCanvas(holder)
 self.shield={widget=w,holder=holder}
 return self.shield
end

function M:openMultiplayer(pc,host)
 local mp=self.o.multiplayer
 if self.multi or not mp then return end
 local page=self.state.native
 if page and page:ready() then
  -- La apila native_page en su siguiente vuelta, directamente sobre el menú del juego.
  self.multi={host=host,world=pc:GetWorld(),native=true,openedAt=os.clock(),checked=true}
  self.keys.mpBack=true
  mp.open()
  self.log('Multijugador: menú abierto')
  return
 end
 local ok,err=pcall(function()
  self.multi={host=host,world=pc:GetWorld()}
  self:pushShield(pc)
 end)
 if not ok then self.log('Multijugador: no se apiló la pantalla ('..tostring(err)..'), se abre igual') self.multi={openedAt=os.clock(),host=host,checked=true,failed=true} end
 self.keys.mpBack=true -- ignora la tecla que siga pulsada al abrir
 mp.open()
 self.log('Multijugador: menú abierto')
end

function M:pushShield(pc)
 local m=self.multi
 if not (self.shield and self.live(self.shield.widget)) then self:buildShield(pc) end
 local manager=self:widgetManager()
 m.pushed=false
 if manager then m.pushed=pcall(function() manager:PushMenuWidget(self.shield.widget) end) end
 m.openedAt,m.checked,m.overlay=os.clock(),false,false
 pcall(function() self.shield.holder:SetKeyboardFocus() end)
end

function M:closeMultiplayer()
 local m=self.multi
 if not m then return end
 self.multi=nil
 -- La página nativa ya se quitó sola y le devolvió el foco al menú del juego.
 if m.native then self.returned={host=m.host,at=os.clock()} end
 local w=not m.native and self.shield and self.shield.widget
 if w and self.live(w) then
  if m.overlay then pcall(function() w:RemoveFromParent() end)
  elseif shown(w) and self:onTop(w)~=false then
   local manager=self:widgetManager()
   local ok=manager and self.live(m.world) and pcall(function() manager:PopMenuWidget(m.world) end)
   if not ok then pcall(function() w:RemoveFromParent() end) end
  end
 end
 if m.hidden and self.live(m.host) then pcall(function() m.host:SetVisibility(m.hidden) end) end
 if self.live(m.host) and not m.native then pcall(function() m.host:SetKeyboardFocus() end) end
 local mp=self.o.multiplayer
 if mp and mp.isOpen() then mp.close() end
 self.log('Multijugador: menú cerrado')
end

-- Un momento después de volver al menú del juego, comprueba que alguno de sus botones tiene
-- el foco: sin él no responderían las flechas ni el mando.
function M:checkReturn()
 local r=self.returned
 if not r or os.clock()-r.at<.6 then return end
 self.returned=nil
 if self.multi or self.open or not (self.live(r.host) and shown(r.host)) then return end
 local ok,focused=pcall(function() return r.host:HasFocusedDescendants() or r.host:HasKeyboardFocus() end)
 if not ok or focused then return end
 self.log('Multijugador: el menú del juego se quedó sin foco, se le devuelve')
 pcall(function() r.host:SetKeyboardFocus() end)
end

function M:tickMultiplayer(pc)
 local m,mp=self.multi,self.o.multiplayer
 -- Cerrado desde dentro (botón de cerrar, muerte, error): se quita la pantalla.
 if not mp.isOpen() then
  -- La página nativa va encima de esta pantalla: primero se quita ella.
  if self.state.native and self.state.native:busy() then return end
  self:closeMultiplayer()
  return
 end
 -- Otra pantalla del juego encima (sombreros de P2, página nativa): se deja al juego.
 if mp.busy and mp.busy() then
  m.wasBusy=true
  local okPad,padBack=pcall(function() return pc:IsInputKeyDown({KeyName=FName('Gamepad_FaceButton_Right')}) end)
  self.keys.mpBack=(self.o.keyDown and self.o.keyDown('Escape')) or (okPad and padBack) or false
  m.backAt=nil
  return
 end
 if m.native then
  -- La página nativa se abre en un instante. Si no va a hacerlo (falló, se apagó o toca una
  -- página que solo se dibuja), la sustituye la pantalla vacía de siempre.
  if self.state.native and self.state.native:wanted() then return end
  m.native,m.wasBusy=nil,nil
  self.keys.mpBack=true
  local ok,err=pcall(self.pushShield,self,pc)
  if not ok then self.log('Multijugador: no se apiló la pantalla ('..tostring(err)..'), se abre igual') m.failed=true end
  return
 end
 if m.wasBusy then
  m.wasBusy=nil
  m.handledAt=os.clock()
  pcall(function() self.shield.holder:SetKeyboardFocus() end)
 end
 if m.failed then
 elseif not m.checked and os.clock()-m.openedAt>.35 then
  m.checked=true
  if not shown(self.shield.widget) then
   -- El juego no mostró la pantalla apilada: capa propia y menú del juego oculto.
   pcall(function() self.shield.widget:AddToViewport(9400) end)
   m.overlay=true
   if self.live(m.host) then
    local okV,v=pcall(function() return m.host:GetVisibility() end)
    m.hidden=okV and v or 4
    pcall(function() m.host:SetVisibility(2) end)
   end
   pcall(function() self.shield.holder:SetKeyboardFocus() end)
  end
 elseif m.checked and not m.overlay and os.clock()-m.openedAt>.6 and not shown(self.shield.widget) then
  -- El juego quitó la pantalla con su propio «volver». En un submenú solo se
  -- vuelve a la primera página y se apila de nuevo; en la primera página se cierra.
  local recent=m.handledAt and os.clock()-m.handledAt<1
  if recent or (mp.back and mp.back()) then
   m.backAt,m.handledAt=nil,os.clock()
   self.keys.mpBack=true
   pcall(function() self:pushShield(pc) end)
   return
  end
  m.overlay=true -- nada que desapilar
  self:closeMultiplayer()
  return
 end
 -- Esc o B: volver al menú del juego (salvo mientras se asigna una tecla).
 local o=self.o
 local function key(k) return o.keyDown and o.keyDown(k) or false end
 local okPad,padBack=pcall(function() return pc:IsInputKeyDown({KeyName=FName('Gamepad_FaceButton_Right')}) end)
 local back=key('Escape') or (okPad and padBack)
 if mp.capturing and mp.capturing() then self.keys.mpBack=back return end
 if self:edge('mpBack',back) then m.backAt=os.clock() end
 if m.backAt and os.clock()-m.backAt>.2 then
  m.backAt=nil
  -- Como en el juego: Esc / B vuelven un nivel; en la primera página, al menú del juego.
  if mp.back and mp.back() then m.handledAt=os.clock() else self:closeMultiplayer() end
 end
end

-------------------------------------------------------------------- Bucle
function M:edge(name,down)
 local was=self.keys[name]
 self.keys[name]=down
 return down and not was
end

function M:input(pc)
 local o=self.o
 local function key(k) return o.keyDown and o.keyDown(k) or false end
 local function pad(k)
  local ok,v=pcall(function() return pc:IsInputKeyDown({KeyName=FName(k)}) end)
  return ok and v
 end
 local focused=not o.focused or o.focused()
 if not focused then return end
 if self:edge('back',key('Escape') or key('BackSpace') or pad('Gamepad_FaceButton_Right')) then
  self.backAt=os.clock()
 end
 if self.backAt and os.clock()-self.backAt>.2 then
  self.backAt=nil
  if self.open and (self:inViewport() or self.overlay) then self:closeScreen() else self.open=false end
 end
 local nextTab=self:edge('next',key('E') or pad('Gamepad_RightShoulder'))
 local prevTab=self:edge('prev',key('Q') or pad('Gamepad_LeftShoulder'))
 if nextTab or prevTab then self.tab=self.tab=='steam' and 'mod' or 'steam' self:refresh(pc) end
 local delta=0
 if key('Down') or key('S') or pad('Gamepad_DPad_Down') or pad('Gamepad_RightStick_Down') then delta=delta+22 end
 if key('Up') or key('W') or pad('Gamepad_DPad_Up') or pad('Gamepad_RightStick_Up') then delta=delta-22 end
 if self:edge('pgdn',key('PageDown')) then delta=delta+400 end
 if self:edge('pgup',key('PageUp')) then delta=delta-400 end
 if delta~=0 then
  pcall(function()
   local s=self.screen.scroll
   local offset=math.max(0,math.min(s:GetScrollOffset()+delta,s:GetScrollOffsetOfEnd()))
   s:SetScrollOffset(offset)
  end)
 end
end

function M:act(action,pc)
 if action=='multiplayer' then self:openMultiplayer(pc,self.lastHost)
 elseif action=='newgame' then
  self.runs:onNewGame(self.state.playAsSix==true)
  self.log('Logros: nueva partida (como Six='..tostring(self.state.playAsSix==true)..')')
 elseif action=='open' then self:openScreen(pc)
 elseif action=='back' then self:closeScreen()
 elseif action=='tab:steam' then self.tab='steam' self:refresh(pc)
 elseif action=='tab:mod' then self.tab='mod' self:refresh(pc)
 elseif action=='overlay' then
  pcall(function() StaticFindObject('/Script/Engine.Default__KismetSystemLibrary'):ShowPlatformSpecificAchievementsScreen(pc) end)
 end
end

function M:tick(pc,dt)
 local state=self.state
 self:drainPending()
 -- Idioma del botón.
 for key,entry in pairs(self.injected)do
  if entry.failed then
  elseif not (entry.added[1] and self.live(entry.added[1].button)) then self.injected[key]=nil
  elseif entry.language~=self:lang() then
   for _,b in ipairs(entry.added)do pcall(function() b.text:SetText(FText(self:t(b.key))) end) end
   entry.language=self:lang()
  end
 end
 -- Respaldo para clics: IsPressed del botón inyectado.
 for _,entry in pairs(self.injected)do
  for _,b in ipairs(entry.added or {})do
   local ok,pressed=pcall(function() return b.button:IsPressed() end)
   local id='press'..b.button:GetAddress()
   if ok and self:edge(id,pressed) then self.queued=self.queued or b.action self.lastHost=entry.menu end
  end
 end
 if self.queued then local a=self.queued self.queued=nil self:act(a,pc) end
 if self.open then
  self:ensureVisible(self.lastHost)
  if not self.overlay and self.checkedPush and os.clock()-self.openedAt>.6 and not self:inViewport() then self.open=false end
  self:input(pc)
  -- Los iconos de Steam llegan en segundo plano: se reintenta hasta que la DLL termina.
  if self.tab=='steam' and not self.iconsDone and os.clock()-(self.iconCheck or 0)>2 then
   self.iconCheck=os.clock()
   self.iconsDone=self.o.root~=nil and fileExists(self.o.root..ICON_DIR..'index.txt')
   self.dirtyScreen=true
  end
  if self.dirtyScreen or self.shownRevision~=self.registry.revision then self:refresh(pc) end
 end
 if self.fromMulti and not self.open then
  -- Pantalla de logros cerrada: se vuelve al menú Multijugador.
  local from=self.fromMulti
  self.fromMulti=nil
  local mp=self.o.multiplayer
  if mp and not from.parked and not mp.isOpen() then self:openMultiplayer(pc,from.host) end
  if mp and mp.achievementsClosed then mp.achievementsClosed() end
 end
 if self.multi then self:tickMultiplayer(pc) end
 if self.returned then self:checkReturn() end
 if self.o.achievements==false then return end
 -- Logros propios basados en el estado del mod.
 self:trackCall(state.call)
 local playing=self.o.playing and self.o.playing()
 if playing and state.enabled then
  self.registry:event('coop:active',1,self:ctx())
  if state.split and dt and dt>0 and dt<5 then self.registry:event('split:seconds',dt,self:ctx()) end
 end
 self:trackRuns(pc,dt,playing)
 self.flushTimer=(self.flushTimer or 0)+(dt or 0)
 if self.flushTimer>30 then self.flushTimer=0 self.registry:flush() self.runs:flush() end
end

-------------------------------------------------------------------- Logros de capítulo
function M:fire(event,amount)
 self.registry:event(event,amount or 1,self:ctx())
 self.dirtyScreen=true
end

function M:chapterDone(name)
 local ok,events=pcall(self.runs.onComplete,self.runs,name,self:ctx())
 if not ok then self.log('Logros: capítulo '..tostring(name)..' '..tostring(events)) return end
 for _,e in ipairs(events)do self:fire(e) end
end

local function statics() return StaticFindObject('/Script/Engine.Default__GameplayStatics') end

-- Nivel persistente actual, por ejemplo PLVL_Wilderness.
function M:levelName(pc)
 local ok,name=pcall(function() return statics():GetCurrentLevelName(pc,true):ToString() end)
 return ok and name or nil
end

local function vec(a,b) return {X=b.X-a.X,Y=b.Y-a.Y,Z=b.Z-a.Z} end
local function len(v) return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z) end

-- Cono de luz: ¿el punto queda dentro del haz (ángulo y alcance)?
function M.inBeam(origin,forward,target,coneDegrees,range)
 local d=vec(origin,target)
 local dist=len(d)
 if dist<1 or dist>range then return false end
 local f=len(forward)
 if f<1e-6 then return false end
 local cos=(d.X*forward.X+d.Y*forward.Y+d.Z*forward.Z)/(dist*f)
 return cos>=math.cos(math.rad(coneDegrees))
end

function M:sixPawn()
 if self.live(self.six) then return self.six end
 if os.clock()-(self.sixSearch or 0)<10 then return nil end
 self.sixSearch=os.clock()
 for _,cls in ipairs({'BP_SixPawn_C','BP_SixPawn_WithCoat_C'})do
  local ok,six=pcall(FindFirstOf,cls)
  if ok and self.live(six) then self.six=six return six end
 end
 return nil
end

-- Linterna de P2: un SpotLight cuyo actor es P2 o va enganchado a P2.
function M:p2Light(p2)
 local key=p2:GetAddress()
 if self.live(self.light) and self.lightOwner==key then return self.light end
 self.light=nil
 if os.clock()-(self.lightSearch or 0)<10 then return nil end
 self.lightSearch=os.clock()
 local ok,lights=pcall(FindAllOf,'SpotLightComponent')
 if not ok or not lights then return nil end
 for _,spot in ipairs(lights)do
  local found=pcall(function()
   local owner=spot:GetOwner()
   local parent=self.live(owner) and owner:GetAttachParentActor() or nil
   if (self.live(owner) and owner:GetAddress()==key) or (self.live(parent) and parent:GetAddress()==key) then
    self.light,self.lightOwner=spot,key
    if not self.lightLogged then self.lightLogged=true self.log('Logros: linterna de P2 encontrada en '..owner:GetFullName()) end
   end
  end)
  if self.light then break end
 end
 return self.light
end

function M:beamOnSix(pc)
 local state=self.state
 if state.playAsSix or not state.enabled then return false end
 local p2
 pcall(function() local c=statics():GetPlayerController(pc,1) p2=c and c.Pawn end)
 if not self.live(p2) then return false end
 local light=self:p2Light(p2)
 local six=self:sixPawn()
 if not (light and six) then return false end
 local ok,hit=pcall(function()
  if not light:IsVisible() or (tonumber(light.Intensity) or 0)<=0 then return false end
  local range=tonumber(light.AttenuationRadius) or 0
  if range<=0 then range=1500 end
  local cone=tonumber(light.OuterConeAngle) or 30
  return M.inBeam(light:K2_GetComponentLocation(),light:GetForwardVector(),six:K2_GetActorLocation(),cone,range)
 end)
 return ok and hit==true
end

function M:trackRuns(pc,dt,playing)
 local state,runs=self.state,self.runs
 -- Capítulo actual (una vez por segundo).
 self.levelTimer=(self.levelTimer or 0)+(dt or 0)
 if self.levelTimer>1 then
  self.levelTimer=0
  local name=self:levelName(pc)
  if name and name~=self.lastLevel then self.lastLevel=name self.log('Logros: nivel '..name) end
  runs:onLevel(name)
 end
 -- Teletransporte con la tecla: el aviso de éxito dice "se reunió".
 local notice=state.tp and state.tp.notice or ''
 if notice~=self.lastNotice then
  if notice:find('se reuni',1,true) then runs:onTeleport() self.log('Logros: teletransporte usado en este capítulo') end
  self.lastNotice=notice
 end
 -- Muertes (main.lua cuenta cada muerte o pérdida fuera de cámara en state.deaths).
 local deaths=state.deaths or 0
 if self.lastDeaths and deaths>self.lastDeaths and state.enabled then
  runs:onDeath()
  self.log('Logros: muerte en cooperativo, se reinicia "El bueno, el malo y el intermedio"')
 end
 self.lastDeaths=deaths
 -- Contrarreloj como Six (solo tiempo jugando, sin pausa ni menús).
 runs:tick(dt,playing,state.enabled and state.playAsSix==true)
 if not (playing and state.enabled) then runs:beamTick(0,false) return end
 -- De la mano (solo con P2 como Six: es la única pareja que se da la mano).
 if state.playAsSix and dt and dt>0 and dt<5 then
  local ok,holding=pcall(function() return pc.Pawn.PlayerHandholdingInterface:IsHoldingHands() end)
  if ok and holding then self:fire('coop:hands',dt) end
 end
 -- Linterna de P2 (como Mono) apuntando a Six, comprobado cada 0,1 s.
 self.beamTimer=(self.beamTimer or 0)+(dt or 0)
 if self.beamTimer>=.1 then
  local step=self.beamTimer
  self.beamTimer=0
  if runs:beamTick(step,self:beamOnSix(pc)) then self:fire('run:beam') end
 end
end

-- Llamadas en cooperativo: main.lua pone state.call en 1 (P1) o 2 (P2) cuando
-- empieza una llamada y lo mantiene unos 2,5 s. Cada inicio cuenta una vez.
function M:trackCall(call)
 if call and call~=self.lastCall then
  self.registry:event('coop:call',1,self:ctx())
  self.dirtyScreen=true
 end
 self.lastCall=call
end

function M.install(o)
 local self=M.new(o)
 if o.achievements~=false then
  self:hookGameAchievements()
  pcall(function() self:loadIconHelper() end)
 end
 self:watchMenus()
 self:watchShowing()
 local last=os.clock()
 -- Mismo hilo que el bucle principal del mod: LoopAsync ejecuta Lua en otro hilo
-- a la vez que el juego y corrompía el estado de Lua (cierres del juego).
 LoopInGameThreadWithDelay(50,function()
  local ok,err=pcall(function()
   local now=os.clock()
   local dt=now-last
   last=now
   local pc=o.p1 and o.p1()
   if pc then self:tick(pc,dt) end
  end)
  if not ok and err~=self.lastError then self.lastError=err self.log('Menú del juego: '..tostring(err)) end
 end)
 LoopInGameThreadWithDelay(1,function()
  if not self.pending then return end
  local ok,err=pcall(self.drainPending,self)
  if not ok and err~=self.lastError then self.lastError=err self.log('Menú del juego: '..tostring(err)) end
 end)
 self.log('Menú del juego: botones listos')
 return self
end

return M
