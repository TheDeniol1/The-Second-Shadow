-- Sombrero de P2 con la pantalla de sombreros del propio juego (WDG_MaskMenu).
-- Mientras está abierta, el sombrero "actual" del MaskSystem pasa a ser el de P2,
-- así la marca y lo que se equipe son de P2. Al cerrarla se lee lo elegido, se
-- guarda para P2 y se devuelve a P1 exactamente el sombrero que llevaba.
local HatsMenu={}
HatsMenu.__index=HatsMenu

local CLASS_PATHS={
 '/Game/Blueprints/Widgets/Menues/WDG_MaskMenu.WDG_MaskMenu_C',
 '/Game/Blueprints/Widgets/Menues/Masks/WDG_MaskMenu.WDG_MaskMenu_C',
 '/Game/Blueprints/Widgets/Menues/Mask/WDG_MaskMenu.WDG_MaskMenu_C',
 '/Game/Blueprints/Widgets/Masks/WDG_MaskMenu.WDG_MaskMenu_C',
 '/Game/Blueprints/Widgets/Mask/WDG_MaskMenu.WDG_MaskMenu_C',
 '/Game/Blueprints/Widgets/WDG_MaskMenu.WDG_MaskMenu_C',
 '/Game/Blueprints/Masks/WDG_MaskMenu.WDG_MaskMenu_C',
 '/Game/Blueprints/Masks/Widgets/WDG_MaskMenu.WDG_MaskMenu_C',
 '/Game/Blueprints/Widgets/Menues/PauseMenu/WDG_MaskMenu.WDG_MaskMenu_C',
}

function HatsMenu.new(o)
 return setmetatable({o=o,live=o.live,log=o.log or function()end},HatsMenu)
end

local function name(id)
 local ok,v=pcall(function() return id:ToString() end)
 if ok and type(v)=='string' then return v end
 return tostring(id)
end

-- Id de P2 en formato del mod ('hat.X', 'bare' o 'follow') a FName del juego o nil.
function HatsMenu.toMask(choice)
 local id=type(choice)=='string' and choice:match('^hat%.(.+)$')
 return id
end

-- Lo que quedó elegido en el juego, en formato del mod.
function HatsMenu.fromMask(maskName)
 if not maskName or maskName=='' or maskName=='None' then return 'bare' end
 return 'hat.'..maskName
end

function HatsMenu:class()
 if self.live(self.cls) then return self.cls end
 local found
 pcall(function()
  local existing=FindFirstOf('WDG_MaskMenu_C')
  if self.live(existing) then found=existing:GetClass() end
 end)
 if not self.live(found) then
  if self.learned then table.insert(CLASS_PATHS,1,self.learned) self.learned=nil end
  for _,path in ipairs(CLASS_PATHS)do
   pcall(function()
    found=StaticFindObject(path)
    if not self.live(found) and LoadAsset then
     -- LoadAsset acepta según la versión la ruta del paquete, la del asset o la de la clase.
     local package=path:gsub('%.[^.]+$','')
     local asset=package..'.'..package:match('[^/]+$')
     for _,try in ipairs({path,asset,package})do
      pcall(LoadAsset,try)
      found=StaticFindObject(path)
      if self.live(found) then break end
     end
    end
   end)
   if self.live(found) then break end
  end
 end
 if not self.live(found) and ForEachUObject and (not self.scanned or os.clock()-self.scanned>20) then
  -- Si el juego ya la cargó (por ejemplo desde el menú de pausa), se busca en memoria.
  self.scanned=os.clock()
  pcall(ForEachUObject,function(obj)
   if found then return end
   local okN,n=pcall(function() return obj:GetFName():ToString() end)
   if okN and n=='WDG_MaskMenu_C' then
    local okC,c=pcall(function() return obj:GetClass():GetFName():ToString() end)
    if okC and c=='WidgetBlueprintGeneratedClass' then found=obj end
   end
  end)
 end
 if self.live(found) then
  self.cls=found
  pcall(function() self.log('Sombreros del juego: clase '..found:GetFullName()) end)
 end
 return self.live(found) and found or nil
end

-- Ruta vista por el registro de menús del juego (game_menu), p. ej. al abrir los
-- sombreros del juego desde la pausa.
function HatsMenu:learn(fullName,object)
 if object and not self.live(self.cls) then
  pcall(function()
   local c=object:GetClass()
   if self.live(c) and c:GetFName():ToString()=='WDG_MaskMenu_C' then self.cls=c end
  end)
 end
 local path=type(fullName)=='string' and fullName:match('(/Game/[^%s]+)%.WidgetArchetype')
 if path then self.learned=path..'.WDG_MaskMenu_C';self.scanned=nil end
end

function HatsMenu:system()
 local ok,s=pcall(FindFirstOf,'MaskSystem')
 if not ok then return nil end
 return self.live(s) and s or nil
end

-- Abre la pantalla del juego para P2. Devuelve true si se abrió.
function HatsMenu:open(pc,current)
 if self.session then return true end
 local system=self:system()
 local cls=system and self:class()
 if not (system and cls) then
  self.log('Sombreros del juego no disponibles (sistema='..tostring(system~=nil)..', clase='..tostring(cls~=nil)..')')
  return false
 end
 local ok,err=pcall(function()
  local p1Mask=name(system:GetCurrentMaskUniqueId())
  local p2Mask=HatsMenu.toMask(current)
  if current=='follow' then p2Mask=p1Mask end
  local session={system=system,p1Mask=p1Mask,shownMask=p2Mask or 'None',choice=current,openedAt=os.clock()}
  if (p2Mask or 'None')~=p1Mask then
   system:SetCurrentMaskUniqueId(FName(p2Mask or 'None'))
   session.swapped=true
  end
  local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
  local widget=lib:Create(pc,cls,pc)
  assert(self.live(widget),'no se pudo crear WDG_MaskMenu')
  local manager=FindFirstOf('WidgetManager')
  assert(self.live(manager),'sin WidgetManager')
  manager:PushMenuWidget(widget)
  session.widget,session.world=widget,pc:GetWorld()
  self.session=session
 end)
 if not ok then
  self.log('No se pudo abrir la pantalla de sombreros del juego: '..tostring(err))
  self:restore()
  self.session=nil
  return false
 end
 self.log('Sombreros del juego abiertos para P2')
 return true
end

function HatsMenu:shown()
 local w=self.session and self.session.widget
 if not self.live(w) then return false end
 local ok,v=pcall(function() return w:IsVisible() end)
 return ok and v==true
end

-- Devuelve a P1 el sombrero que llevaba antes de abrir la pantalla.
function HatsMenu:restore()
 local s=self.session
 if not s then return end
 local system=s.system
 if not self.live(system) then return end
 pcall(function()
  local now=name(system:GetCurrentMaskUniqueId())
  if now==s.p1Mask then return end
  if s.p1Mask=='None' or s.p1Mask=='' then
   system:TakeOffCurrentMask()
   system:SetCurrentMaskUniqueId(FName('None'))
  else
   system:SetCurrentMaskUniqueId(FName(s.p1Mask))
   system:PutOnCurrentMask()
  end
 end)
end

-- Llamar en cada vuelta mientras está abierta. Devuelve nil mientras sigue abierta
-- o, al cerrarse, la elección para P2 (o false si no cambió).
function HatsMenu:tick()
 local s=self.session
 if not s then return false end
 if os.clock()-s.openedAt<.6 or self:shown() then return nil end
 local chosen=s.shownMask
 pcall(function() chosen=name(s.system:GetCurrentMaskUniqueId()) end)
 self:restore()
 self.session=nil
 self.log('Sombreros del juego cerrados: '..tostring(chosen))
 if chosen==s.shownMask then return false end
 return HatsMenu.fromMask(chosen)
end

function HatsMenu:active() return self.session~=nil end

return HatsMenu
