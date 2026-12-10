local Skin=require('mono_skin')
local previousFind,previousFName,previousLoad=StaticFindObject,FName,LoadAsset
local skeleton={}
local monoMesh={Skeleton=skeleton}
local kidPath='/Game/Mods/TheSecondShadow/Personajes/SKM_RunawayKid.SKM_RunawayKid'
local lowPath='/Game/Mods/TheSecondShadow/Personajes/SKM_Low.SKM_Low'
local kid={Skeleton=skeleton}
local low={Skeleton=skeleton}
local installed=false
local class={}
StaticFindObject=function(path)
 if path==kidPath then return installed and kid or nil end
 if path==lowPath then return installed and low or nil end
 assert(path=='/Script/Engine.SkeletalMeshActor',path)
 return class
end
LoadAsset=function()end
FName=function(name)return name end
local component={SkeletalMesh=monoMesh,bVisible=true,VisibilityBasedAnimTickOption=1}
function component:K2_GetComponentLocation()return {} end
function component:K2_GetComponentRotation()return {} end
function component:SetVisibility(visible,propagate)
 assert(not propagate,'hiding Mono must leave attachments visible')
 self.bVisible=visible
end
local actor,spawns=nil,0
local world={}
function world:SpawnActor(kind)
 assert(kind==class)
 local visual={Mobility=0}
 function visual:SetMobility(m)self.Mobility=m end
 function visual:SetCollisionEnabled(m)self.collision=m end
 function visual:SetSkeletalMesh(mesh)self.SkeletalMesh=mesh end
 function visual:SetMasterPoseComponent(master)self.master=master end
 function visual:K2_AttachToComponent(parent)self.parent=parent;return true end
 function visual:GetAttachParent()return self.parent end
 actor={SkeletalMeshComponent=visual,bHidden=false}
 function actor:SetOwner(o)self.owner=o end
 function actor:SetActorEnableCollision(e)self.collision=e end
 function actor:SetActorHiddenInGame(h)self.bHidden=h end
 function actor:K2_DestroyActor()self.destroyed=true end
 spawns=spawns+1
 return actor
end
local p1={Pawn={}}
local p2={Player={ControllerId=1}}
local pawn={Mesh=component,Controller=p2,GetWorld=function()return world end}
p2.Pawn=pawn
local style={}
local skin=Skin.new(function(v)return v~=nil and not v.destroyed end,function(a,b)return a~=nil and a==b end,function()end,style)
assert(skin:selected()=='mono' and not skin:sync(p2,pawn,p1) and spawns==0,'Mono by default adds nothing')
style.character='kid'
local worn,reason=skin:sync(p2,pawn,p1)
assert(not worn and reason and reason:find('paquete',1,true) and spawns==0 and component.bVisible,
 'without the character pack P2 stays Mono and says why')
assert(not skin:available('kid') and skin:available('mono'),'availability follows the installed pack')
installed=true
skin.assets={};skin.failedPawn=nil
skin:choose('low');skin:choose('kid')
assert(skin:sync(p2,pawn,p1) and spawns==1 and actor.SkeletalMeshComponent.SkeletalMesh==kid
 and actor.SkeletalMeshComponent.master==component and not component.bVisible and component.VisibilityBasedAnimTickOption==0,
 'Runaway Kid copies Mono poses with Mono hidden')
assert(skin:sync(p2,pawn,p1) and spawns==1,'sync keeps the same actor')
assert(skin:step(1)=='low' and skin:sync(p2,pawn,p1) and spawns==1 and actor.SkeletalMeshComponent.SkeletalMesh==low,
 'switching to Low swaps the mesh on the same actor')
pawn.bHidden=true;skin:syncVisibility()
assert(actor.bHidden,'the character follows checkpoint visibility');pawn.bHidden=false
assert(skin:step(1)=='mono' and not skin:sync(p2,pawn,p1) and actor.destroyed and component.bVisible
 and component.VisibilityBasedAnimTickOption==1,'back to Mono removes the character and restores Mono')
assert(skin:step(-1)=='low','stepping back wraps to Low')
style.character='bogus'
assert(skin:selected()=='mono','unknown saved values fall back to Mono')
style.character='kid'
low.Skeleton={}
skin:choose('low')
assert(not skin:sync(p2,pawn,p1),'a mesh on another skeleton is refused')
low.Skeleton=skeleton
assert(not skin:sync(p2,{Mesh=component,Controller=p2,GetWorld=pawn.GetWorld},p1),'only the owned P2 pawn is changed')
StaticFindObject,FName,LoadAsset=previousFind,previousFName,previousLoad
print('PASS: P2 character swap (Runaway Kid, Low) with Mono poses, missing pack fallback and restore.')
