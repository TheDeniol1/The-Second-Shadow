-- Otro personaje en lugar de Mono para P2 (The Runaway Kid, Low).
-- Las mallas vienen en Helios-WindowsNoEditor_TheSecondShadowChars.pak y usan el
-- esqueleto de Mono (SKEL_Player), así que copian su pose con SetMasterPoseComponent,
-- como la apariencia de Six. La malla de Mono se oculta sin ocultar lo que lleva unido.
local Skin={}
Skin.__index=Skin

local TEX='/Game/Mods/TheSecondShadow/Personajes/Texturas/'
local function tex(name) return TEX..name..'.'..name end
-- Materiales por ranura, en el orden de la malla. Los materiales cocinados aparte no
-- traen sombreadores válidos para el juego (se veían grises), así que cada ranura usa
-- un material de Mono (kind: piel, ropa o pelo) con las texturas del personaje.
Skin.characters={
 {id='mono',label='Mono'},
 {id='kid',label='The Runaway Kid',mesh='/Game/Mods/TheSecondShadow/Personajes/SKM_RunawayKid.SKM_RunawayKid',slots={
  {kind='skin',color=tex('T_RunawayKid_Body_D')},
  {kind='cloth',color=tex('T_RunawayKid_Clothes_D')},
  {kind='hair',color=tex('T_RunawayKid_Hair_D')},
 }},
 {id='low',label='Low',mesh='/Game/Mods/TheSecondShadow/Personajes/SKM_Low.SKM_Low',slots={
  {kind='cloth',color=tex('T_Low_Outfit_BC'),normal=tex('T_Low_Outfit_N')},
  {kind='cloth',color=tex('T_Low_Cape_BC'),normal=tex('T_Low_Cape_N')},
  {kind='skin',color=tex('T_Low_Skin_BC'),normal=tex('T_Low_Skin_N')},
  {kind='hair',color=tex('T_Low_Hair_BC'),normal=tex('T_Low_Hair_N')},
 }},
}
local byId={}
for _,c in ipairs(Skin.characters) do byId[c.id]=c end
Skin.byId=byId

-- style: tabla de preferencias de apariencia (appearance.character).
function Skin.new(live,same,log,style)
 return setmetatable({live=live,same=same,log=log or function()end,style=style or {},assets={}},Skin)
end

function Skin:selected()
 local id=self.style.character
 return byId[id] and id or 'mono'
end

function Skin:choose(id)
 if not byId[id] then return false end
 self.style.character=id
 return true
end

-- Siguiente o anterior personaje de la lista (para Q / E o LB / RB).
function Skin:step(delta)
 local list=Skin.characters
 local at=1
 for i,c in ipairs(list) do if c.id==self:selected() then at=i end end
 local id=list[(at-1+delta)%#list+1].id
 self:choose(id)
 return id
end

-- LoadAsset de UE4SS solo encuentra lo que está en el registro de assets del juego, y el
-- pak de personajes no está ahí. Como con la escena del puente (finale_native), se carga
-- por la ruta con AssetRegistryHelpers:GetAsset y datos armados a mano.
function Skin:loadByPath(path,class)
 local helpers=StaticFindObject('/Script/AssetRegistry.Default__AssetRegistryHelpers')
 if not self.live(helpers) then return nil end
 local package,name=path:match('^(.-)%.([^%.]+)$')
 if not package then return nil end
 local object=helpers:GetAsset({ObjectPath=FName(path),PackageName=FName(package),
  PackagePath=FName(package:match('^(.*)/') or package),AssetName=FName(name),AssetClass=FName(class or 'SkeletalMesh')})
 if self.live(object) then return object end
end

function Skin:asset(path,class)
 local asset=self.assets[path]
 if not self.live(asset) then
  asset=StaticFindObject(path)
  if not self.live(asset) and LoadAsset then
   local ok,loaded=pcall(LoadAsset,path)
   asset=StaticFindObject(path)
   if not self.live(asset) and ok and self.live(loaded) then asset=loaded end
  end
  if not self.live(asset) then
   local ok,loaded=pcall(self.loadByPath,self,path,class)
   if ok then asset=loaded elseif not self.loadError then self.loadError=true;self.log('Personaje P2: carga directa de '..path..' falló: '..tostring(loaded)) end
  end
  self.assets[path]=asset
 end
 return self.live(asset) and asset or nil
end

local function fname(v)
 local ok,r=pcall(function() return v:ToString() end)
 return ok and r or tostring(v)
end
local function full(o)
 local ok,r=pcall(function() return o:GetFullName() end)
 return ok and r or '?'
end

-- Parámetros de textura de un material del juego: {nombre=textura}.
-- Si el material no es una instancia (UE4SS devuelve un TrivialObject), se sube por
-- Parent hasta la primera instancia con parámetros.
local PROBE={'BaseColor','Base Color','BaseColorTexture','BaseColorMap','Albedo','AlbedoTexture','Diffuse','DiffuseTexture',
 'Color','ColorTexture','Texture','MainTexture','Tex_BaseColor','T_BaseColor','D','BC',
 'Normal','NormalMap','NormalTexture','Normal Map','Tex_Normal','N'}
function Skin:textureParams(material)
 local out={}
 local m=material
 for _=1,6 do
  if not self.live(m) then break end
  pcall(function()
   local list=m.TextureParameterValues
   local n=list:GetArrayNum()
   for i=1,n do
    local e=list[i]
    out[#out+1]={name=fname(e.ParameterInfo.Name),texture=e.ParameterValue}
   end
  end)
  if #out>0 then break end
  local ok,parent=pcall(function() return m.Parent end)
  m=ok and parent or nil
 end
 return out
end

-- Respaldo: pregunta a la instancia dinámica por nombres habituales de parámetros.
function Skin:probeParams(mid)
 local out={}
 for _,name in ipairs(PROBE) do
  local ok,t=pcall(function() return mid:K2_GetTextureParameterValue(FName(name)) end)
  if ok and self.live(t) then out[#out+1]={name=name,texture=t} end
 end
 return out
end

local function pick(params,patterns)
 for _,pattern in ipairs(patterns) do
  for _,p in ipairs(params) do
   local n=p.name:lower()
   local t=full(p.texture):lower()
   if n:find(pattern) or t:match(pattern) then return p.name end
  end
 end
end

-- Material de Mono para cada tipo de ranura, por el nombre de su material.
function Skin:monoMaterials(component)
 local found={}
 local list={}
 for i=0,component:GetNumMaterials()-1 do
  local m=component:GetMaterial(i)
  if self.live(m) then
   list[#list+1]=m
   local n=full(m):lower()
   if not found.hair and n:find('hair') then found.hair=m end
   if not found.skin and (n:find('skin') or n:find('body') or n:find('head')) then found.skin=m end
   if not found.cloth and (n:find('cloth') or n:find('coat') or n:find('jacket') or n:find('trench')) then found.cloth=m end
  end
 end
 found.any=list[1]
 if not self.loggedMono then
  self.loggedMono=true
  for i,m in ipairs(list) do
   local names={}
   for _,p in ipairs(self:textureParams(m)) do names[#names+1]=p.name..'='..(full(p.texture):match('[^%.]+$') or '?') end
   local cls='?'
   pcall(function() cls=m:GetClass():GetFName():ToString() end)
   self.log('Personaje P2: material de Mono '..(i-1)..' ['..cls..'] '..full(m)..' | '..table.concat(names,', '))
  end
 end
 return found
end

function Skin:dress(visual,component,c)
 local mono=self:monoMaterials(component)
 local lib=StaticFindObject('/Script/Engine.Default__KismetMaterialLibrary')
 for i,slot in ipairs(c.slots or {}) do
  local parent=mono[slot.kind] or mono.cloth or mono.any
  if self.live(parent) then
   local mid=visual:CreateDynamicMaterialInstance(i-1,parent,FName('None'))
   if self.live(mid) then
    local params=self:textureParams(parent)
    if #params==0 then params=self:probeParams(mid) end
    local colorParam=pick(params,{'basecolor','albedo','diffuse','color','_d$','_bc$','_d%.','_bc%.'})
    local normalParam=pick(params,{'normal','_n$','_n%.'})
    local color=self:asset(slot.color,'Texture2D')
    local normal=slot.normal and self:asset(slot.normal,'Texture2D')
    if colorParam and color then mid:SetTextureParameterValue(FName(colorParam),color) end
    if normalParam and normal then mid:SetTextureParameterValue(FName(normalParam),normal) end
    self.log(string.format('Personaje P2: %s ranura %d (%s) sobre %s, color %s=%s, normal %s=%s',c.label,i-1,slot.kind,
     full(parent):match('[^%.]+$') or '?',tostring(colorParam),tostring(color~=nil),tostring(normalParam),tostring(normal~=nil)))
   end
  end
 end
end

-- ¿Está instalado el paquete con la malla de ese personaje?
function Skin:available(id)
 local c=byId[id]
 if not c then return false end
 if not c.mesh then return true end
 return self:asset(c.mesh)~=nil
end

function Skin:restore()
 local worn=self.worn
 self.worn=nil
 if not worn then return end
 if self.live(worn.actor) then worn.actor:K2_DestroyActor() end
 if self.live(worn.component) then
  worn.component.VisibilityBasedAnimTickOption=worn.tick
  worn.component:SetVisibility(worn.visible,false)
 end
end

function Skin:syncVisibility()
 local worn=self.worn
 if not worn or not (self.live(worn.actor) and self.live(worn.pawn) and self.live(worn.component)) then return end
 local hidden=not not (worn.pawn.bHidden or worn.component.bHiddenInGame)
 if worn.actor.bHidden~=hidden then worn.actor:SetActorHiddenInGame(hidden) end
end

function Skin:apply(pawn,id)
 local component=pawn.Mesh
 if not self.live(component) or not self.live(component.SkeletalMesh) then return false end
 local worn=self.worn
 if worn and not (self.same(worn.component,component) and self.live(worn.actor)) then
  self:restore()
  worn=nil
 end
 local c=byId[id]
 if not c or not c.mesh then
  if worn then self:restore() end
  return true
 end
 if worn and worn.id==id then
  if component.bVisible then component:SetVisibility(false,false) end
  self:syncVisibility()
  return true
 end
 local mesh=self:asset(c.mesh)
 if not mesh then return false,'falta el paquete de personajes ('..c.label..')' end
 if not self.same(component.SkeletalMesh.Skeleton,mesh.Skeleton) then
  return false,c.label..' no usa el esqueleto de Mono'
 end
 if worn then
  local visual=worn.actor.SkeletalMeshComponent
  visual:SetSkeletalMesh(mesh,false)
  assert(self.same(visual.SkeletalMesh,mesh),'el motor rechazó la malla de '..c.label)
  visual:SetMasterPoseComponent(component,true)
  pcall(function() for i=0,visual:GetNumMaterials()-1 do visual:SetMaterial(i,nil) end end)
  local okDress,why=pcall(self.dress,self,visual,component,c)
  if not okDress then self.log('Personaje P2: materiales: '..tostring(why)) end
  worn.id=id
  self:syncVisibility()
  self.log('Personaje P2: '..c.label)
  return true
 end
 local class=StaticFindObject('/Script/Engine.SkeletalMeshActor')
 assert(self.live(class),'no se encontró SkeletalMeshActor')
 local actor=pawn:GetWorld():SpawnActor(class,component:K2_GetComponentLocation(),component:K2_GetComponentRotation())
 assert(self.live(actor),'no se pudo crear el personaje de P2')
 self.worn={actor=actor,pawn=pawn,component=component,tick=component.VisibilityBasedAnimTickOption,
  visible=component.bVisible,id=id}
 actor:SetOwner(pawn)
 actor:SetActorEnableCollision(false)
 local visual=actor.SkeletalMeshComponent
 assert(self.live(visual),'el actor del personaje no tiene malla')
 if visual.Mobility~=2 then visual:SetMobility(2) end -- Movable
 visual:SetCollisionEnabled(0)
 local attached=visual:K2_AttachToComponent(component,FName('None'),2,2,2,false)
 assert(attached and self.same(visual:GetAttachParent(),component),'no se pudo unir el personaje a P2')
 visual:SetSkeletalMesh(mesh,false)
 assert(self.same(visual.SkeletalMesh,mesh),'el motor rechazó la malla de '..c.label)
 visual:SetMasterPoseComponent(component,true)
 local okDress,why=pcall(self.dress,self,visual,component,c)
 if not okDress then self.log('Personaje P2: materiales: '..tostring(why)) end
 component.VisibilityBasedAnimTickOption=0 -- AlwaysTickPoseAndRefreshBones con la malla de Mono oculta.
 component:SetVisibility(false,false)
 self:syncVisibility()
 self.log('Personaje P2: '..c.label)
 return true
end

-- Solo para el Mono propio de P2. Devuelve true si P2 lleva otro personaje.
function Skin:sync(second,pawn,first)
 if not (self.live(second) and self.live(second.Player) and second.Player.ControllerId==1
  and self.live(pawn) and self.live(first) and not self.same(first.Pawn,pawn)
  and self.same(second.Pawn,pawn) and self.same(pawn.Controller,second)) then return false end
 local id=self:selected()
 if self.same(self.failedPawn,pawn) and self.failedId==id then return false,self.lastError end
 local ok,applied,reason=pcall(self.apply,self,pawn,id)
 if not ok then
  reason=applied
  pcall(self.restore,self)
  self.failedPawn,self.failedId=pawn,id
 elseif not applied then
  self.failedPawn,self.failedId=pawn,id
 end
 if reason and self.lastError~=reason then self.log('Personaje P2: '..tostring(reason)) end
 self.lastError=reason
 return ok and applied and id~='mono' and self.worn~=nil,reason
end

return Skin
