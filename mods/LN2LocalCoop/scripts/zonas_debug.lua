-- Herramienta de pruebas: saltar a cualquier zona del capítulo cargado.
-- Solo existe en copias de desarrollo: tools/empaquetar.py no la mete en el ZIP público.
--
-- F4 abre o cierra la lista. Con la lista abierta:
--   RePág / AvPág  elegir zona (Mayús para saltar de 10 en 10)
--   Inicio / Fin   elegir capítulo (fila de arriba)
--   Enter          ir a la zona elegida, o abrir el capítulo si está elegida la fila de arriba
--
-- Cada zona es un subnivel del capítulo. Los puntos de control (BP_HeliosPlayerStart)
-- solo existen cuando su subnivel está cargado, así que la herramienta carga el subnivel,
-- busca sus puntos y le pide al juego que te reaparezca ahí con sus propias funciones
-- (SpawningSystemsLibrary:CreateCheckpoint y RespawnPlayer). Lo que aprende se guarda en
-- zonas_catalogo.txt para que la próxima vez la lista ya muestre los puntos.
-- Ojo: CreateCheckpoint guarda ese punto en la ranura de guardado activa.
local Z={}
Z.__index=Z

Z.CHAPTERS={
 {id='Wilderness',label='Bosque',map='PLVL_Wilderness'},
 {id='School',label='Escuela',map='PLVL_School'},
 {id='Hospital',label='Hospital',map='PLVL_Hospital'},
 {id='PaleCity',label='Ciudad Pálida',map='PLVL_PaleCIty'},
 {id='Transmission',label='Torre de la Señal',map='PLVL_Transmission'},
}
local VISIBLE_ROWS=16
local LOAD_TIMEOUT=30

-- ---------- Lógica pura (se prueba en tests/zonas_debug.lua) ----------

function Z.short(package)return package:match('([^/]+)$')or package end

-- Orden aproximado del recorrido: el último número de 3+ cifras del nombre
-- (LVL_1_550_Swamp -> 550, LVL_GC_570_ToolShed -> 570).
function Z.order(package)
 local key
 for n in Z.short(package):gmatch('%d+')do if #n>=3 then key=tonumber(n)end end
 return key or 99999
end

function Z.chapterOf(path)
 local id=path and path:match('/Game/Levels/([^/]+)/')
 for i,c in ipairs(Z.CHAPTERS)do if c.id==id then return i,c end end
end

-- Nombre legible de un subnivel: "550 Swamp".
function Z.pretty(package)
 local s=Z.short(package):gsub('^LVL_','')
 s=s:gsub('^GC_',''):gsub('^%d_','')
 s=s:gsub('_',' ')
 return s
end

-- Filas de la lista: un subnivel por fila mientras no se sabe qué tiene;
-- una fila por punto de control cuando ya se exploró. Los que no tienen
-- puntos se esconden.
function Z.rows(packages,catalog)
 local sorted={}
 for _,p in ipairs(packages)do sorted[#sorted+1]=p end
 table.sort(sorted,function(a,b)
  local x,y=Z.order(a),Z.order(b)
  if x~=y then return x<y end
  return a<b
 end)
 local rows={}
 for _,p in ipairs(sorted)do
  local starts=catalog[p]
  if starts==nil then
   rows[#rows+1]={package=p,label=Z.pretty(p)..'  (sin explorar)'}
  else
   for _,name in ipairs(starts)do
    rows[#rows+1]={package=p,start=name,label=Z.pretty(p)..'  ·  '..name}
   end
  end
 end
 return rows
end

function Z.parseCatalog(text)
 local catalog={}
 for line in (text or ''):gmatch('[^\r\n]+')do
  local package,name=line:match('^([^|]+)|(.*)$')
  if package then
   catalog[package]=catalog[package] or {}
   if name~='-' and name~='' then table.insert(catalog[package],name)end
  end
 end
 return catalog
end

function Z.serializeCatalog(catalog)
 local keys={}
 for k in pairs(catalog)do keys[#keys+1]=k end
 table.sort(keys)
 local out={}
 for _,k in ipairs(keys)do
  if #catalog[k]==0 then out[#out+1]=k..'|-' end
  for _,name in ipairs(catalog[k])do out[#out+1]=k..'|'..name end
 end
 return table.concat(out,'\n')..(#out>0 and '\n' or '')
end

-- Ventana de filas alrededor de la selección.
function Z.window(count,selected,size)
 if count<=size then return 1,count end
 local first=math.max(1,math.min(selected-math.floor(size/2),count-size+1))
 return first,first+size-1
end

-- ---------- Parte del juego ----------

function Z.new(o)
 local self=setmetatable({log=o.log,live=o.live,p1=o.p1,root=o.root,down=o.down,
  gameplay=o.gameplay,open=false,selected=0,chapter=1,rows={},catalog={},message=''},Z)
 self.catalogPath=o.root and (o.root..'zonas_catalogo.txt')
 local f=self.catalogPath and io.open(self.catalogPath,'r')
 if f then self.catalog=Z.parseCatalog(f:read('*a'));f:close()end
 return self
end

function Z:say(text)
 self.message=text
 self.log('Zonas: '..text)
end

function Z:saveCatalog()
 local f=self.catalogPath and io.open(self.catalogPath,'w')
 if f then f:write(Z.serializeCatalog(self.catalog));f:close()end
end

function Z:world()
 local pc=self.p1()
 local world=pc and pc:GetWorld()
 if self.live(world)then return world,pc end
end

-- Subniveles del mundo actual: {package=LevelStreaming}
function Z:streaming(world)
 local found,list={},{}
 local levels=world.StreamingLevels
 for i=1,#levels do
  local ls=levels[i]
  if self.live(ls)then
   local package=ls:GetWorldAssetPackageFName():ToString()
   if package:find('/Game/Levels/',1,true)and not found[package]then
    found[package]=ls;list[#list+1]=package
   end
  end
 end
 return found,list
end

-- Puntos de control de los subniveles cargados: {package={name=actor}}
function Z:loadedStarts()
 local byLevel={}
 local seen={}
 for _,class in ipairs({'BP_HeliosPlayerStart_C','HeliosPlayerStart'})do
  for _,actor in ipairs(FindAllOf(class)or{})do
   if self.live(actor)and not seen[actor:GetAddress()]then
    seen[actor:GetAddress()]=true
    local full=actor:GetFullName()
    local package,name=full:match(' (/Game/[^.]+)%.[^:]+:PersistentLevel%.(.+)$')
    if package then
     byLevel[package]=byLevel[package]or {}
     byLevel[package][name]=actor
    end
   end
  end
 end
 return byLevel
end

-- Aprende qué puntos tiene cada subnivel cargado.
function Z:learn(levels)
 local starts=self:loadedStarts()
 local changed=false
 for package,ls in pairs(levels)do
  if ls:IsLevelLoaded()then
   local names={}
   for name in pairs(starts[package]or{})do names[#names+1]=name end
   table.sort(names)
   local old=self.catalog[package]
   if not old or table.concat(old,'|')~=table.concat(names,'|')then
    self.catalog[package]=names;changed=true
   end
  end
 end
 if changed then self:saveCatalog()end
 return starts
end

function Z:refresh()
 local world=self:world()
 if not world then self.rows={};return end
 local levels,list=self:streaming(world)
 self.levels=levels
 self.starts=self:learn(levels)
 local keep=self.rows[self.selected]
 self.rows=Z.rows(list,self.catalog)
 if keep then
  for i,row in ipairs(self.rows)do
   if row.package==keep.package and (row.start==keep.start or (not row.start and not keep.start))then self.selected=i;break end
  end
 end
 if self.selected>#self.rows then self.selected=#self.rows end
end

function Z:toggle()
 self.open=not self.open
 if self.open then
  local world=self:world()
  local index=world and Z.chapterOf(world:GetFullName())
  if index then self.chapter=index end
  self:refresh()
  if self.selected==0 and #self.rows>0 then self.selected=1 end
  if #self.rows==0 then self:say('No hay zonas: entra primero a un capítulo')end
 end
 self:draw()
end

function Z:move(step)
 if not self.open then return end
 self.selected=math.max(0,math.min(#self.rows,self.selected+step))
 self:draw()
end

function Z:changeChapter(step)
 if not self.open then return end
 self.chapter=(self.chapter-1+step)%#Z.CHAPTERS+1
 self.selected=0
 self:draw()
end

function Z:confirm()
 if not self.open then return end
 if self.selected==0 then return self:openChapter()end
 local row=self.rows[self.selected]
 if not row then return end
 if not self.gameplay()then return self:say('Solo funciona jugando, con el juego sin pausa')end
 self.pending={package=row.package,start=row.start,since=os.clock()}
 self:say('Cargando '..Z.pretty(row.package)..'…')
 self:draw()
end

function Z:openChapter()
 local world,pc=self:world()
 if not world then return end
 local c=Z.CHAPTERS[self.chapter]
 self:say('Abriendo '..c.label..' (experimental; si falla, usa la selección de capítulos del juego)')
 self.open=false;self:draw()
 local statics=StaticFindObject('/Script/Engine.Default__GameplayStatics')
 statics:OpenLevel(pc,FName(c.map),true,'')
end

function Z:jump(actor,package,name)
 local world,pc=self:world()
 local lib=StaticFindObject('/Script/Helios.Default__SpawningSystemsLibrary')
 if not (world and self.live(lib))then return self:say('No encontré el sistema de puntos de control')end
 lib:CreateCheckpoint(actor)
 lib:RespawnPlayer(pc)
 self:say('Reapareciendo en '..Z.pretty(package)..' · '..name)
 self.open=false
end

-- Se llama en cada vuelta del bucle del mod.
function Z:tick()
 local p=self.pending
 if not p then return end
 local levels=self.levels or {}
 local ls=levels[p.package]
 if not (ls and self.live(ls))then
  self.pending=nil;return self:say('Ese subnivel ya no existe en este mundo')
 end
 if not ls:IsLevelLoaded()then
  -- El sistema de streaming del juego puede volver a descargarlo; se insiste.
  ls:SetShouldBeLoaded(true);ls:SetShouldBeVisible(true)
  if os.clock()-p.since>LOAD_TIMEOUT then
   self.pending=nil;self:say('El subnivel no terminó de cargar');self:draw()
  end
  return
 end
 self.pending=nil
 self:refresh()
 local found=self.starts[p.package]or{}
 local name=p.start
 if not name then
  local names=self.catalog[p.package]or{}
  if #names==0 then self:say(Z.pretty(p.package)..' no tiene puntos de control');return self:draw()end
  if #names>1 then self:say('Ese subnivel tiene '..#names..' puntos: elige uno');return self:draw()end
  name=names[1]
 end
 local actor=found[name]
 if not self.live(actor)then self:say('No encontré el punto '..name);return self:draw()end
 self:jump(actor,p.package,name)
 self:draw()
end

-- ---------- Dibujo (un TextBlock propio, sin tocar el menú del mod) ----------

function Z:text()
 local c=Z.CHAPTERS[self.chapter]
 local lines={'ZONAS DE PRUEBA   (F4 cerrar · RePág/AvPág elegir · Inicio/Fin capítulo · Enter ir)'}
 lines[#lines+1]=(self.selected==0 and '> ' or '   ')..'Capítulo: < '..c.label..' >   (Enter abre el capítulo)'
 local first,last=Z.window(#self.rows,math.max(1,self.selected),VISIBLE_ROWS)
 if first>1 then lines[#lines+1]='   …'end
 for i=first,last do
  local row=self.rows[i]
  if row then lines[#lines+1]=(i==self.selected and '> ' or '   ')..i..'. '..row.label end
 end
 if last<#self.rows then lines[#lines+1]='   …'end
 if self.message~=''then lines[#lines+1]='';lines[#lines+1]=self.message end
 return table.concat(lines,'\n')
end

function Z:draw()
 local ok,err=pcall(function()
  if not self.open then
   if self.live(self.widget)then self.widget:SetVisibility(1)end
   return
  end
  local _,pc=self:world()
  if not pc then return end
  if not (self.live(self.widget)and self.live(self.block))then
   local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
   local widget=lib:Create(pc,StaticFindObject('/Script/Helios.HeliosWidget'),pc)
   local tree=widget.WidgetTree
   if not self.live(tree)then
    tree=StaticConstructObject(StaticFindObject('/Script/UMG.WidgetTree'),widget)
    widget.WidgetTree=tree
   end
   local canvas=StaticConstructObject(StaticFindObject('/Script/UMG.CanvasPanel'),tree)
   tree.RootWidget=canvas
   local block=StaticConstructObject(StaticFindObject('/Script/UMG.TextBlock'),tree)
   local slot=canvas:AddChildToCanvas(block)
   slot:SetAutoSize(true)
   slot:SetPosition({X=40,Y=40})
   local fontPath='/Game/Localization/Fonts/WesternAlphabet/Amorie-Modella-Bold_Font.Amorie-Modella-Bold_Font'
   local font=StaticFindObject(fontPath)
   if not self.live(font)then LoadAsset(fontPath);font=StaticFindObject(fontPath)end
   if self.live(font)then block:SetFont({FontObject=font,Size=18,TypefaceFontName=FName('None')})end
   block:SetColorAndOpacity({SpecifiedColor={R=1,G=.95,B=.8,A=1},ColorUseRule=0})
   block:SetShadowColorAndOpacity({R=0,G=0,B=0,A=1})
   block:SetShadowOffset({X=1,Y=1})
   widget:AddToViewport(10001)
   self.widget,self.block=widget,block
  end
  self.widget:SetVisibility(3)
  self.block:SetText(FText(self:text()))
 end)
 if not ok and self.drawError~=err then self.drawError=err;self.log('Zonas: no se pudo dibujar la lista: '..tostring(err))end
end

-- Registra las teclas. bind(key,name,fn) es el de main.lua.
function Z.install(o)
 local self=Z.new(o)
 o.bind(Key.F4,'F4',function()self:toggle()end)
 local function shift()return self.down and (self.down('LeftShift')or self.down('RightShift'))end
 o.bind(Key.PAGE_UP,'PageUp',function()self:move(shift()and -10 or -1)end)
 o.bind(Key.PAGE_DOWN,'PageDown',function()self:move(shift()and 10 or 1)end)
 o.bind(Key.HOME,'Home',function()self:changeChapter(-1)end)
 o.bind(Key.END,'End',function()self:changeChapter(1)end)
 o.bind(Key.RETURN,'Enter',function()self:confirm()end)
 o.log('Zonas de prueba activas: F4 abre la lista')
 return self
end

return Z
