-- Paredes de la cabaña con Jugar como Six. Los BP_SublevelHidingVolume del
-- juego ocultan los subniveles de paredes y techo cuando el jugador entra y los
-- vuelven a mostrar cuando sale. El Mono invisible de P2 (el que va pegado a
-- Six) no tiene colisión: al quitársela, o al moverlo, el volumen recibe que
-- "un jugador salió" y vuelve a mostrar las paredes aunque P1 siga dentro.
-- Aquí, mientras P1 esté dentro de un volumen que oculta al entrar y el
-- volumen no tenga nada oculto, se le pide que oculte otra vez.
local M={};M.__index=M
local interval=.5
local hideAction=1
local settle=2
local retry=5

function M.new(c)return setmetatable({c=c,errors={},asked={}},M)end

function M:fail(key,err)
 if self.errors[key]~=tostring(err) then
  self.errors[key]=tostring(err)
  self.c.log('Paredes de la cabaña: '..key..': '..tostring(err))
 end
end

local function count(list)
 if list==nil then return 0 end
 local ok,n=pcall(function()return #list end)
 return ok and n or 0
end

function M:update(primary,now,active)
 local c=self.c
 if not active or not c.live(primary) then self.scanAt,self.since,self.asked=nil,nil,{};return end
 -- Nada durante la carga: se espera a que la partida lleve un rato estable.
 if not self.since or now<self.since then self.since=now end
 if now-self.since<settle then return end
 if self.scanAt and now>=self.scanAt and now-self.scanAt<interval then return end
 self.scanAt=now
 local ok,volumes=pcall(FindAllOf,'BP_SublevelHidingVolume_C')
 if not ok or not volumes then return end
 for _,volume in ipairs(volumes) do
  -- Sin comprobar el mundo: los volúmenes viven en subniveles que dan su propio
  -- mundo; que P1 esté dentro ya dice que son de esta partida.
  if c.live(volume) then
   local okCheck,err=pcall(function()
    if not volume.mEnabled or volume.BeginOverlapAction~=hideAction then return end
    if not volume:IsPawnOverlapping(primary) then return end
    if count(volume.HidingRequestHandles)>0 then return end
    -- Una petición cada pocos segundos como mucho, por si el juego tarda en ocultar.
    local key=volume:GetAddress()
    local at=self.asked[key]
    if at and now>=at and now-at<retry then return end
    self.asked[key]=now
    volume:HideSubevels()
    c.log('Paredes de la cabaña: '..(volume:GetFullName():match('([^%.:]+)$') or 'volumen')..' vuelve a ocultar sus paredes con P1 dentro')
   end)
   if not okCheck then self:fail('volumen',err) end
  end
 end
end

return M
