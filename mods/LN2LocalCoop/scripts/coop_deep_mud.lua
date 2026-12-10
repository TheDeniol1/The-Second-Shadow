-- Barro profundo del pantano del Bosque con dos Monos.
-- BP_DeepMudVolume sigue a un solo peón (ControlledPawn): solo ese se sumerge,
-- aguanta la respiración y queda escondido del Cazador. Con dos jugadores el
-- volumen saltaba de uno a otro (el sonido de sumergirse se repetía) y P1 no
-- quedaba escondido. El volumen del nivel sigue a P1 y una copia en el mismo
-- sitio sigue a P2; las consultas de jugador de la copia responden P2.
local Mud={};Mud.__index=Mud
local sourcePath='/Game/Levels/Wilderness/SubLevels/LVL_1_550_Swamp.LVL_1_550_Swamp:PersistentLevel.BP_DeepMudVolume_2'
local retry=3
local maxSpawns=3

function Mud.new(api)
 return setmetatable({api=api,spawns=0,pins={0,0}},Mud)
end

function Mud:who(pawn,first,second)
 local api=self.api
 if api.same(pawn,first) then return 'P1' end
 if api.same(pawn,second) then return 'P2' end
 return api.live(pawn) and 'otro' or 'nadie'
end

function Mud:spawn(source,first,now)
 local api=self.api
 if self.spawnedAt and now>=self.spawnedAt and now-self.spawnedAt<retry then return end
 if self.spawns>=maxSpawns then
  if not self.exhausted then
   self.exhausted=true
   api.log('Barro profundo: el juego quitó la copia de P2 '..maxSpawns..' veces; no se vuelve a crear')
  end
  return
 end
 self.spawnedAt=now
 self.spawns=self.spawns+1
 local copy=first:GetWorld():SpawnActor(source:GetClass(),source:K2_GetActorLocation(),source:K2_GetActorRotation())
 if not api.live(copy) then api.log('Barro profundo: el juego no creó la copia de P2');return end
 local ok,err=pcall(function()
  copy:SetActorScale3D(source:GetActorScale3D())
  local box,original=copy.BoxComponent,source.BoxComponent
  box:K2_SetRelativeLocation(original.RelativeLocation,false,{},true)
  box:SetBoxExtent(original:GetUnscaledBoxExtent(),true)
 end)
 self.copy=copy
 api.native:routeActor(copy:GetAddress(),true)
 api.log('Barro profundo: copia para P2 creada'..(ok and '' or (' (tamaño sin copiar: '..tostring(err)..')')))
end

-- Pone al volumen a seguir a pawn si pawn está dentro y sigue a otro.
function Mud:pin(volume,pawn,index,label)
 local api=self.api
 local box=volume.BoxComponent
 if not api.live(box) or not box:IsOverlappingActor(pawn) then return end
 if api.same(volume.ControlledPawn,pawn) then return end
 volume.ControlledPawn=pawn
 self.pins[index]=self.pins[index]+1
 local n=self.pins[index]
 if n<=3 or n%50==0 then api.log('Barro profundo: '..label..' vuelve a seguir a P'..index..' ('..n..' veces)') end
end

function Mud:step(first,second,now,events)
 local api=self.api
 local source=StaticFindObject(sourcePath)
 if not api.live(source) or not api.live(first) or not api.live(second) then return self:reset() end
 local address=source:GetAddress()
 if self.source~=address then
  self:reset()
  self.source,self.spawns,self.exhausted=address,0,nil
 end
 self:pin(source,first,1,'el barro del nivel')
 if not events then return self:release() end
 if not api.live(self.copy) then self.copy=nil;self:spawn(source,first,now) end
 if api.live(self.copy) then self:pin(self.copy,second,2,'la copia') end
end

function Mud:update(first,second,path,now,events)
 if not path or not path:find('/Game/Levels/Wilderness/',1,true) then
  if self.copy or self.source then self:reset() end
  return
 end
 local ok,err=pcall(self.step,self,first,second,now,events)
 if not ok and self.error~=err then
  self.error=err
  self.api.log('Barro profundo: '..tostring(err))
 end
end

function Mud:state(first,second)
 local api=self.api
 local parts={}
 local source=StaticFindObject(sourcePath)
 if api.live(source) then
  parts[#parts+1]='barro sigue a '..self:who(source.ControlledPawn,first,second)..' sumergido='..tostring(source.bSubmerged)
 end
 if api.live(self.copy) then
  parts[#parts+1]='copia sigue a '..self:who(self.copy.ControlledPawn,first,second)..' sumergido='..tostring(self.copy.bSubmerged)
 end
 return parts
end

function Mud:release()
 local api=self.api
 local copy=self.copy
 self.copy=nil
 if api.live(copy) then
  pcall(function()api.native:routeActor(copy:GetAddress(),false)end)
  pcall(function()copy:K2_DestroyActor()end)
  api.log('Barro profundo: copia de P2 retirada')
 end
end

function Mud:reset()
 self:release()
 self.source,self.spawnedAt=nil,nil
end

return Mud
