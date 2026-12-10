-- One weapon for each player. Every weapon of the game (axes, hammers, pipes,
-- sticks...) carries the native WeaponComponentCode, so the level's weapons are
-- found by that component instead of one by one. Each free weapon gets a copy
-- of the same class beside it, with the level's settings, mesh and pickup data,
-- so each player can carry one. The level's weapon stays the game's own: the
-- copy never joins the save system or the cross-level object list.
local Weapons={};Weapons.__index=Weapons
local scan=1.0
-- Searching every object of the game is the costly part: the list of the
-- level's weapons is reused between searches.
local search=4.0
local spacing=60
local lift=20
local maxSpawns=2
local keepNear=3000
-- Weapons a level script needs as the only one, with their own handling.
local scripted={
 'LVL_6_000_Transmission_CLOs:PersistentLevel.BP_ItemWeapon_Preboss',
 'LVL_6_000_Transmission_CLOs:PersistentLevel.BP_ItemWeapon_2',
 -- Monster Six's fight listens to its own three axes, never to a copy.
 ':PersistentLevel.BP_ItemWeapon_BossA',
 ':PersistentLevel.BP_ItemWeapon_BossB',
 ':PersistentLevel.BP_ItemWeapon_BossC',
}
-- Runtime state that belongs to the weapon in use, never to its copy.
local runtime={IsPickedUp=true,IsAttacking=true,FallcurveIsActive=true,AttackHitTarget=true,
 ObstacleIsBlockingRotation=true,mHolder=true,mSlotAttached=true,mIKComponent=true,
 CurrentWeaponMesh=true,UberGraphFrame=true}
local scalar={BoolProperty=true,FloatProperty=true,DoubleProperty=true,IntProperty=true,
 ByteProperty=true,EnumProperty=true,NameProperty=true,Int64Property=true,StrProperty=true}
local reference={ObjectProperty=true,SoftObjectProperty=true}
local parts={'PickupComponent','WeaponComponent'}

function Weapons.new(api)
 return setmetatable({api=api,errors={},sources={},copies={}},Weapons)
end

function Weapons.scripted(name)
 for _,suffix in ipairs(scripted) do
  if name:sub(-#suffix)==suffix then return true end
 end
 return false
end

local function distance2(a,b)
 return (a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2
end

local function vector(v)
 return {X=v.X,Y=v.Y,Z=v.Z}
end

function Weapons:class(path)
 self.classCache=self.classCache or {}
 local class=self.classCache[path]
 if not self.api.live(class) then
  class=StaticFindObject(path)
  self.classCache[path]=class
 end
 return self.api.live(class) and class or nil
end

-- Level assets (weapon type data, meshes, animations) are shared; actors and
-- components are not, or the copy would drive the level's weapon or its holder.
function Weapons:shareable(value)
 local api=self.api
 if not api.live(value) then return false end
 for _,path in ipairs({'/Script/Engine.Actor','/Script/Engine.ActorComponent'}) do
  local class=self:class(path)
  if class and value:IsA(class) then return false end
 end
 return true
end

local function propertyName(property)
 local ok,name=pcall(function()return property:GetFName():ToString()end)
 return ok and name or nil
end

local function propertyType(property)
 local ok,kind=pcall(function()return property:GetClass():GetFName():ToString()end)
 return ok and kind or '?'
end

-- Copies the settings a level gives its weapon: simple values and shared assets.
function Weapons:copyProperties(source,copy)
 local count=0
 local ok,err=pcall(function()
  source:GetClass():ForEachProperty(function(property)
   local name=propertyName(property)
   if not name or runtime[name] then return end
   local kind=propertyType(property)
   local value=source[name]
   if scalar[kind] or (reference[kind] and self:shareable(value)) then
    if pcall(function()copy[name]=value end) then count=count+1 end
   end
  end)
 end)
 if not ok then self:fail('propiedades',err) end
 return count
end

function Weapons:copyMesh(source,copy)
 local api=self.api
 local from,to=source.SM_Weapon,copy.SM_Weapon
 if not (api.live(from) and api.live(to)) then return end
 to:SetStaticMesh(from.StaticMesh)
 for index=0,(from:GetNumMaterials() or 0)-1 do
  to:SetMaterial(index,from:GetMaterial(index))
 end
 to:SetRelativeScale3D(vector(from.RelativeScale3D))
end

-- The copy must not register as a cross-level object: the game would carry it,
-- save it or answer the level's weapon with it.
function Weapons:detachFromLevel(copy)
 local api=self.api
 local component=copy.MajorCrossLevelObject
 if api.live(component) then component:K2_DestroyComponent(component) end
end

function Weapons:fail(feature,err)
 if self.errors[feature]~=err then
  self.errors[feature]=err
  self.api.log('Armas de P2: '..feature..': '..tostring(err))
 end
end

-- A streamed sublevel's actor can report its own world; its level's
-- OwningWorld is the one the players are in.
function Weapons:inWorld(actor,first)
 local api=self.api
 if api.world(actor,first) then return true end
 local ok,owner=pcall(function()return actor:GetOuter().OwningWorld end)
 return ok and api.same(owner,first:GetWorld()) or false
end

function Weapons:holder(actor)
 local api=self.api
 local ok,holder=pcall(function()return actor.PickupComponent:GetHolderIfHeld()end)
 if ok and api.live(holder) then return holder end
 ok,holder=pcall(function()return actor:GetAttachParentActor()end)
 if ok and api.live(holder) then return holder end
end

-- A copy is known by its address, but after a new game or a level change the
-- game can put another actor at the same address: only the same object counts.
function Weapons:isCopy(actor)
 local entry=self.copies[actor:GetAddress()]
 return entry~=nil and self.api.same(entry.copy,actor)
end

-- Every weapon of the loaded levels, found through the weapon component.
function Weapons:find(first,now)
 local api=self.api
 local cache=self.found
 if cache and now and now>=cache.at and now-cache.at<search and api.same(cache.first,first) then
  local list={}
  for _,actor in ipairs(cache.list) do
   if api.live(actor) and not self:isCopy(actor) then list[#list+1]=actor end
  end
  return list
 end
 local found,seen={},{}
 for _,component in ipairs(FindAllOf('WeaponComponentCode') or {}) do
  local ok,actor=pcall(function()return component:GetOwner()end)
  if ok and api.live(actor) then
   local address=actor:GetAddress()
   if not seen[address] and not self:isCopy(actor) and self:inWorld(actor,first) then
    seen[address]=true
    found[#found+1]=actor
   end
  end
 end
 self.found={at=now or 0,first=first,list=found}
 return found
end

function Weapons:place(anchor,toward)
 local at=anchor:K2_GetActorLocation()
 local to=toward:K2_GetActorLocation()
 local dx,dy=to.X-at.X,to.Y-at.Y
 local length=math.sqrt(dx*dx+dy*dy)
 if length<1 then dx,dy,length=1,0,1 end
 return {X=at.X+dx/length*spacing,Y=at.Y+dy/length*spacing,Z=at.Z+lift}
end

-- anchor: the level's weapon when it is free, or the player left without one.
function Weapons:spawn(entry,source,first,anchor,toward)
 local api=self.api
 local label=entry.label
 entry.spawns=entry.spawns+1
 local at=self:place(anchor,toward)
 local copy=first:GetWorld():SpawnActor(source:GetClass(),at,source:K2_GetActorRotation())
 if not api.world(copy,first) then
  api.log('Armas de P2: el juego no creo la copia de '..label)
  return
 end
 pcall(function()copy:SetActorScale3D(vector(source:GetActorScale3D()))end)
 local count=self:copyProperties(source,copy)
 for _,part in ipairs(parts) do
  local from,to=source[part],copy[part]
  if api.live(from) and api.live(to) then count=count+self:copyProperties(from,to) end
 end
 local ok,err=pcall(self.copyMesh,self,source,copy)
 if not ok then self:fail('malla',err) end
 ok,err=pcall(self.detachFromLevel,self,copy)
 if not ok then self:fail('objeto entre niveles',err) end
 local address=copy:GetAddress()
 entry.copy,entry.copyAddress=copy,address
 self.copies[address]=entry
 api.log(string.format('Armas de P2: copia de %s creada %s (%.0f, %.0f, %.0f), %d ajustes copiados',
  label,api.same(anchor,source) and 'junto a la del nivel' or 'junto al jugador sin arma',at.X,at.Y,at.Z,count))
end

function Weapons:release(entry,reason)
 local api=self.api
 if api.live(entry.copy) then
  pcall(function()entry.copy:K2_DestroyActor()end)
  api.log('Armas de P2: copia de '..entry.label..' retirada ('..reason..')')
 end
 if entry.copyAddress then self.copies[entry.copyAddress]=nil end
 entry.copy,entry.copyAddress,entry.held=nil,nil,nil
end

local function nearAny(actor,first,second)
 local at=actor:K2_GetActorLocation()
 return distance2(at,first:K2_GetActorLocation())<=keepNear^2
  or distance2(at,second:K2_GetActorLocation())<=keepNear^2
end

-- One source weapon: keep its copy alive, or make one when it is missing.
function Weapons:follow(entry,source,first,second)
 local api=self.api
 local copy=entry.copy
 if copy and not api.live(copy) then
  -- A copy used up in someone's hands (a weapon that breaks) stays spent.
  if entry.held then
   entry.spent=true
   api.log('Armas de P2: la copia de '..entry.label..' se gasto')
  end
  self:release(entry,'desaparecio')
  copy=nil
 end
 if copy then
  local holder=self:holder(copy)
  if holder then entry.held=true end
  return
 end
 if entry.spent or entry.spawns>=maxSpawns or not api.live(source) then return end
 if source.bHidden then return end
 local holder=self:holder(source)
 if not holder then
  self:spawn(entry,source,first,source,second)
 elseif api.same(holder,first) then
  -- After a checkpoint the game gives the level's weapon back to its holder.
  self:spawn(entry,source,first,second,first)
 elseif api.same(holder,second) then
  self:spawn(entry,source,first,first,second)
 end
end

function Weapons:step(first,second,now,paused)
 local api=self.api
 if paused then return end
 if self.scanAt and now>=self.scanAt and now-self.scanAt<scan then return end
 self.scanAt=now
 local canHold,pickup=pcall(function()return second:GetPlayerPickupInterface()end)
 if not canHold or not api.live(pickup) then return end
 local present={}
 for _,source in ipairs(self:find(first,now)) do
  local name=source:GetFullName()
  local address=source:GetAddress()
  present[address]=true
  local entry=self.sources[address]
  if entry and not api.same(entry.source,source) then
   -- Otro arma ocupa la dirección de una que ya no existe (partida nueva o
   -- nivel recargado): sus copias y sus usos no son de esta.
   if api.live(entry.copy) and not self:holder(entry.copy) then self:release(entry,'su arma ya no existe') end
   api.log('Armas de P2: '..entry.label..' ya no existe; se empieza de cero con '..name)
   entry=nil
  end
  if not entry then
   local label=name:match('([^%.:]+)$') or name
   entry={source=source,label=label,spawns=0,skip=Weapons.scripted(name)}
   self.sources[address]=entry
   api.log('Armas de P2: '..label..(entry.skip and ' es unica en su escena; sin copia' or ' encontrada'))
  end
  entry.source=source
  if not entry.skip then
   local ok,err=pcall(self.follow,self,entry,source,first,second)
   if not ok then self:fail(entry.label,err) end
  end
 end
 -- A level that unloads takes its weapons. A free copy left behind goes with
 -- them; one in a player's hands, or near the players, stays.
 for address,entry in pairs(self.sources) do
  if not present[address] then
   local copy=entry.copy
   if api.live(copy) and not self:holder(copy) and not nearAny(copy,first,second) then
    self:release(entry,'su nivel se descargo')
   end
   if not api.live(entry.copy) then
    if entry.copyAddress then self.copies[entry.copyAddress]=nil end
    self.sources[address]=nil
   end
  end
 end
end

function Weapons:update(first,second,now,paused)
 local api=self.api
 if not api.world(first,second) then self:reset();return end
 -- Partida nueva o cambio de mundo: nada de lo anterior vale.
 local ok,current=pcall(function()return first:GetWorld()end)
 if ok and api.live(current) and not api.same(self.world,current) then
  if self.world then
   api.log('Armas de P2: mundo nuevo; se olvidan las armas anteriores')
   self:reset()
  end
  self.world=current
 end
 local ok,err=pcall(self.step,self,first,second,now,paused)
 if not ok then self:fail('actualizacion',err) end
end

-- Deaths and checkpoints restore the level's weapons, so copies are made again.
function Weapons:reset()
 for _,entry in pairs(self.sources) do
  pcall(self.release,self,entry,'reinicio')
 end
 self.sources,self.copies,self.scanAt,self.found={},{},nil,nil
end

function Weapons:mark()
 local sources,copies,held=0,0,0
 for _,entry in pairs(self.sources) do
  sources=sources+1
  if self.api.live(entry.copy) then
   copies=copies+1
   if self:holder(entry.copy) then held=held+1 end
  end
 end
 if sources>0 then
  self.api.log('Armas de P2: '..sources..' armas del nivel, '..copies..' copias ('..held..' en manos de un jugador)')
 end
end

return Weapons
