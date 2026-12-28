-- Fundido a negro de las dos vistas con la cámara del propio juego.
-- El mod marca la oscuridad en cada paso desde que P2 muere. Así, si el juego empieza
-- un fundido propio en una sola mitad, las dos siguen oscureciéndose a la vez.
local F={}
function F.new(live)
 local self={}
 local black={R=0,G=0,B=0,A=1}
 local function settings(name)
  local ok,value=pcall(function()
   return StaticFindObject('/Script/Helios.Default__SpawningAndDeathSystemsProjectSettings')[name]
  end)
  return ok and type(value)=='number' and value>0 and value or nil
 end
 local function manager(pc)
  local value=live(pc) and pc.PlayerCameraManager or nil
  return live(value) and value or nil
 end
 -- La misma duración que usa el juego al morir P1.
 function self.seconds()
  return math.max(.4,math.min(2,settings('mDeathAndRespawnFadeTime') or 1))
 end
 -- Lo que tarda el juego en aclarar la pantalla al reaparecer, con un margen.
 function self.grace()
  return math.min(4,self.seconds()+math.min(2,settings('mPostRespawnDelayBeforeFadeToGame') or 0)+.5)
 end
 function self.set(amount,...)
  for _,pc in pairs({...}) do
   local camera=manager(pc)
   if camera then camera:SetManualCameraFade(amount,black,false) end
  end
 end
 function self.clear(pc)
  local camera=manager(pc)
  if camera then camera:StopCameraFade() end
 end
 -- Lo que el juego tiene previsto para esta muerte.
 local function plan(pc)
  for _,handler in pairs(FindAllOf('DeathHandler') or {}) do
   local data=live(handler) and handler.mDeathHandlingData
   if live(data) then
    local target=handler.mControllerToRespawnPlayerWith
    if not live(target) or target:GetAddress()==pc:GetAddress() then return data end
   end
  end
 end
 -- Lo que espera el juego antes de oscurecer; nil si no se sabe.
 function self.wait(pc)
  local ok,seconds=pcall(function()return plan(pc).mTimeBeforeRespawn end)
  return ok and type(seconds)=='number' and seconds>=0 and seconds or nil
 end
 function self.describe(pc)
  local ok,text=pcall(function()
   local data=plan(pc)
   if data then return string.format('%s, fundido %s, reaparece %s, espera %s s',data:GetFName():ToString(),
    tostring(data.mTriggerDeathFade),tostring(data.mRespawnAfterTimeout),tostring(data.mTimeBeforeRespawn)) end
   return 'sin datos del juego'
  end)
  return ok and text or 'sin datos del juego'
 end
 return self
end
return F
