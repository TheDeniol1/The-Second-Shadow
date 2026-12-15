-- Televisores de la historia (no son PuzzleTVActor): la tele que absorbe a
-- quien la sintoniza (ANIM_Player_TVSuckedIn) y lo deja caer lejos, como la del
-- final de la Ciudad Pálida. Solo cruza quien la sintoniza; el otro jugador se
-- quedaba atrás y, si era P1, el juego además lo dejaba invisible. Cuando el
-- que cruzó aterriza al otro lado, el compañero sale junto a él y vuelve a verse.
local Story={};Story.__index=Story
local suckedIn='ANIM_Player_TVSuckedIn'
Story.timeout=25 -- segundos desde que la tele absorbe al primero
Story.travel=1500 -- distancia mínima para dar el cruce por hecho
Story.settle=.6 -- segundos en el suelo al otro lado antes de traer al compañero

local function distanceSquared(a,b)
 return (a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2
end

function Story.new(api) return setmetatable({api=api},Story) end

function Story:reset() self.trip=nil end

function Story:protectsSeparation() return self.trip~=nil end

-- Nombre de la animación de la historia que reproduce un pawn, o nil.
function Story:asset(pawn)
 local api=self.api
 local control=api.live(pawn) and pawn.mAnimationControlComponent or nil
 if not (api.live(control) and control:IsPlayingOverrideAnimation()) then return nil end
 local asset=control.mCurrentAnimStateAsset
 return api.live(asset) and asset:GetFullName() or nil
end

function Story:absorbed(pawn)
 local name=self:asset(pawn)
 return name~=nil and name:find(suckedIn,1,true)~=nil
end

function Story:advance(first,second,now)
 local api=self.api
 local trip=self.trip
 if trip and (not api.same(trip.first,first) or not api.same(trip.second,second)
  or not api.world(first,second) or now<trip.at or now-trip.at>Story.timeout) then
  if trip.landedAt==nil then api.log('Televisores de la historia: el cruce de P'..trip.role..' no terminó; se cancela') end
  self.trip=nil;trip=nil
 end
 if not trip then
  local role
  if self:absorbed(first) and not self:absorbed(second) then role=1
  elseif self:absorbed(second) and not self:absorbed(first) then role=2 end
  if not role then return false end
  local lead=role==1 and first or second
  local follower=role==1 and second or first
  self.trip={first=first,second=second,role=role,lead=lead,follower=follower,
   origin=lead:K2_GetActorLocation(),at=now}
  api.log('Televisores de la historia: la tele absorbe a P'..role..'; P'..(3-role)..' lo seguirá al otro lado')
  return true
 end
 local lead,follower=trip.lead,trip.follower
 -- El compañero también se metió en la tele: el juego se ocupa de los dos.
 if self:absorbed(follower) then
  api.log('Televisores de la historia: P'..(3-trip.role)..' cruza la tele por su cuenta')
  self.trip=nil;return false
 end
 local at=lead:K2_GetActorLocation()
 if distanceSquared(at,trip.origin)<Story.travel^2 then return true end
 -- Ya está al otro lado. Se espera a que termine la caída y quede de pie.
 if self:asset(lead) or not api.grounded(lead) then trip.landedAt=nil;return true end
 trip.landedAt=trip.landedAt or now
 if now-trip.landedAt<Story.settle then return true end
 if not api.canMove(follower) then return true end
 local destination=api.landing(lead,follower,at,function(spot)return distanceSquared(spot,at)<=530^2 end) or at
 if not api.move(follower,{X=destination.X,Y=destination.Y,Z=destination.Z}) then return true end
 api.show(follower)
 api.log('Televisores de la historia: P'..(3-trip.role)..' sale junto a P'..trip.role)
 self.trip=nil
 return false
end

function Story:update(first,second,now)
 local api=self.api
 if not (api.live(first) and api.live(second)) then self.trip=nil;return false end
 local ok,result=pcall(self.advance,self,first,second,now)
 if ok then return result end
 api.log('Televisores de la historia: '..tostring(result))
 self.trip=nil
 return false
end

return Story
