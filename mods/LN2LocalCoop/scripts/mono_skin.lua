-- Otro personaje en lugar de Mono para P2 (The Runaway Kid, Low).
-- Las mallas vienen en Helios-WindowsNoEditor_TheSecondShadowChars.pak y usan el
-- esqueleto de Mono (SKEL_Player), así que copian su pose con SetMasterPoseComponent,
-- como la apariencia de Six. La malla de Mono se oculta sin ocultar lo que lleva unido.
local Skin={}
Skin.__index=Skin

-- Cada malla lleva sus propios materiales cocinados en el pak (los materiales de Mono
-- son UMaterial sin parámetros de textura, así que no se pueden reutilizar).
Skin.characters={
 {id='mono',label='Mono'},
 {id='kid',label='The Runaway Kid',mesh='/Game/Mods/TheSecondShadow/Personajes/SKM_RunawayKid.SKM_RunawayKid'},
 {id='low',label='Low',mesh='/Game/Mods/TheSecondShadow/Personajes/SKM_Low.SKM_Low'},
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

-- ¿Está instalado el paquete con la malla de ese personaje?
function Skin:available(id)
 local c=byId[id]
 if not c then return false end
 if not c.mesh then return true end
 return self:asset(c.mesh)~=nil
end

-- Una línea con los materiales que quedaron en la malla, para ver si cargaron los del pak.
function Skin:logMaterials(visual,label)
 local names={}
 pcall(function()
  for i=0,visual:GetNumMaterials()-1 do
   local m=visual:GetMaterial(i)
   -- Un material nulo no se puede leer: UE4SS cierra el juego en vez de dar un error.
   if self.live(m) then
    local ok,n=pcall(function() return m:GetFName():ToString() end)
    names[#names+1]=ok and n or '?'
   else
    names[#names+1]='ninguno'
   end
  end
 end)
 self.log('Personaje P2: '..label..' materiales '..table.concat(names,', '))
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
  -- Vuelve a los materiales propios de la malla nueva.
  pcall(function() for i=0,visual:GetNumMaterials()-1 do visual:SetMaterial(i,nil) end end)
  worn.id=id
  self:syncVisibility()
  self.log('Personaje P2: '..c.label)
  self:logMaterials(visual,c.label)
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
 component.VisibilityBasedAnimTickOption=0 -- AlwaysTickPoseAndRefreshBones con la malla de Mono oculta.
 component:SetVisibility(false,false)
 self:syncVisibility()
 self.log('Personaje P2: '..c.label)
 self:logMaterials(visual,c.label)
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
