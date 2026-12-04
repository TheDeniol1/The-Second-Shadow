-- Sonidos de los menús del propio juego (Wwise) para el menú Multijugador:
-- el de pasar por un botón (ButtonFocusedAudioEvent) y el de confirmar
-- (ButtonClickedAudioEvent), leídos de WidgetSettings.AudioAssets.
local Sound={}
Sound.__index=Sound

local FIELDS={focus='ButtonFocusedAudioEvent',click='ButtonClickedAudioEvent'}

function Sound.new(live,log)
 return setmetatable({live=live,log=log or function()end,events={},failed={}},Sound)
end

-- Ruta de un puntero suave, probando las formas que expone UE4SS.
local function softPath(soft,kis)
 local tries={
  function() return soft:ToString() end,
  function() return kis:Conv_SoftObjectReferenceToString(soft):ToString() end,
  function() return kis:Conv_SoftObjectReferenceToString(soft) end,
  function() return soft.AssetPathName:ToString() end,
  function() return soft.ObjectID.AssetPathName:ToString() end,
  function() return soft.SoftObjectPtr.ObjectID.AssetPathName:ToString() end,
 }
 for _,try in ipairs(tries)do
  local ok,path=pcall(try)
  if ok and type(path)=='string' and path:find('/',1,true) and path~='None' then return path end
 end
end

function Sound:event(kind)
 local cached=self.events[kind]
 if cached and self.live(cached) then return cached end
 if self.failed[kind] then return nil end
 local ok,result=pcall(function()
  local settings=StaticFindObject('/Script/Helios.Default__WidgetSettings')
  assert(self.live(settings),'sin WidgetSettings')
  local soft=settings.AudioAssets[FIELDS[kind]]
  local kis=StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
  local object
  pcall(function() object=kis:LoadAsset_Blocking(soft) end)
  if self.live(object) then return object end
  local path=softPath(soft,kis)
  assert(path,'no se pudo leer la ruta de '..FIELDS[kind])
  object=StaticFindObject(path)
  if not self.live(object) then pcall(LoadAsset,path) object=StaticFindObject(path) end
  assert(self.live(object),'no se cargó '..path)
  return object
 end)
 if ok then
  self.events[kind]=result
  self.log('Sonido de menú '..kind..': '..tostring(pcall(function() return result:GetFullName() end) and result:GetFullName() or '?'))
  return result
 end
 self.failed[kind]=true
 self.log('Sonido de menú '..kind..' no disponible: '..tostring(result))
end

function Sound:play(kind,pc)
 local event=self:event(kind)
 if not event then return false end
 local ok=pcall(function()
  StaticFindObject('/Script/Helios.Default__WidgetHelper'):PlayOneShotAudio(event)
 end)
 if ok then return true end
 ok=pcall(function()
  local audio=StaticFindObject('/Script/AkAudio.Default__AkGameplayStatics')
  local where=self.live(pc) and self.live(pc.PlayerCameraManager) and pc.PlayerCameraManager:GetCameraLocation() or {X=0,Y=0,Z=0}
  audio:PostEventAtLocation(event,where,{Pitch=0,Yaw=0,Roll=0},'',pc)
 end)
 if not ok and not self.playWarned then self.playWarned=true self.log('No se pudo reproducir el sonido de menú '..kind) end
 return ok
end

-- Clave de lo que está resaltado: suena al cambiar, no al abrir una página nueva.
function Sound.focusKey(state)
 if not state.menu then return nil end
 local page=state.menuPage or 'home'
 local lists={hats=state.hats and state.hats.cursor,controls=state.controls and state.controls.selected,
  teleport=state.tp and state.tp.controls and state.tp.controls.selected}
 return page,tostring(state.menuHover or '')..'|'..tostring(state.menuCursor or '')..'|'..tostring(lists[page] or '')
end

return Sound
