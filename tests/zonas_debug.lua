-- Herramienta de pruebas para saltar entre zonas (solo desarrollo).
local Z=require('zonas_debug')
local function check(v,m)assert(v,m)end
check(Z.order('/Game/Levels/Wilderness/SubLevels/LVL_1_550_Swamp')==550,'orden por número de sección')
check(Z.order('/Game/Levels/Wilderness/GamescomSublevels/LVL_GC_1_521_HuntingRange_Shorter')==521,'subniveles de la demo también')
check(Z.order('/Game/Levels/Wilderness/SubLevels/ALVL_Wilderness')==99999,'sin número va al final')
check(Z.pretty('/Game/Levels/Wilderness/SubLevels/LVL_1_550_Swamp')=='550 Swamp','nombre legible')
local i,c=Z.chapterOf('World /Game/Levels/PaleCity/PLVL_PaleCIty.PLVL_PaleCIty')
check(i==4 and c.map=='PLVL_PaleCIty','capítulo desde la ruta del mundo')
local swamp,lake,shed='/Game/Levels/Wilderness/SubLevels/LVL_1_550_Swamp','/Game/Levels/Wilderness/SubLevels/LVL_1_580_DesolateLake02','/Game/Levels/Wilderness/GamescomSublevels/LVL_GC_570_ToolShed'
local cat=Z.parseCatalog(swamp..'|HeliosPlayerStart_KillingFields\r\n'..swamp..'|BP_HeliosPlayerStart_Swamp\n'..lake..'|-\n')
check(#cat[swamp]==2 and #cat[lake]==0,'catálogo leído, con subniveles sin puntos')
local rows=Z.rows({lake,shed,swamp},cat)
check(#rows==3,'sin puntos se esconde; sin explorar aparece una vez')
check(rows[1].package==swamp and rows[1].start=='HeliosPlayerStart_KillingFields' and rows[3].package==shed and not rows[3].start,'orden 550 antes que 570')
check(Z.serializeCatalog(Z.parseCatalog(Z.serializeCatalog(cat)))==Z.serializeCatalog(cat),'catálogo ida y vuelta')
local a,b=Z.window(40,1,16);check(a==1 and b==16,'ventana al inicio')
a,b=Z.window(40,40,16);check(a==25 and b==40,'ventana al final')
a,b=Z.window(5,3,16);check(a==1 and b==5,'lista corta completa')

-- Motor de mentira: cargar un subnivel, aprender sus puntos y reaparecer ahí.
local function obj(t)t=t or {};t.IsValid=function()return true end;return t end
local loaded,checkpoint,respawned=false,nil,0
local ls=obj({GetWorldAssetPackageFName=function()return {ToString=function()return swamp end}end,
 IsLevelLoaded=function()return loaded end,SetShouldBeLoaded=function(_,v)loaded=v end,SetShouldBeVisible=function()end})
local start=obj({GetAddress=function()return 7 end,
 GetFullName=function()return 'BP_HeliosPlayerStart_C '..swamp..'.LVL_1_550_Swamp:PersistentLevel.BP_HeliosPlayerStart_Swamp'end})
local world=obj({StreamingLevels={ls},GetFullName=function()return 'World /Game/Levels/Wilderness/PLVL_Wilderness.PLVL_Wilderness'end})
local pc=obj({GetWorld=function()return world end})
local lib=obj({CreateCheckpoint=function(_,s)checkpoint=s end,RespawnPlayer=function(_,p)check(p==pc,'reaparece P1');respawned=respawned+1 end})
local saved={FindAllOf=FindAllOf,StaticFindObject=StaticFindObject,Key=Key}
FindAllOf=function(class)if loaded and class=='BP_HeliosPlayerStart_C' then return {start}end end
StaticFindObject=function(path)if path:find('SpawningSystemsLibrary',1,true)then return lib end end
Key=setmetatable({},{__index=function(_,k)return k end})
local binds={}
local z=Z.install({log=function()end,live=function(o)return o~=nil and o:IsValid()end,p1=function()return pc end,
 bind=function(_,name,fn)binds[name]=fn end,gameplay=function()return true end})
z.draw=function()end
binds.F4()
check(z.open and #z.rows==1 and not z.rows[1].start,'sin explorar al abrir')
binds.Enter();z:tick()
check(loaded and respawned==0,'primero pide cargar el subnivel')
z:tick()
check(checkpoint==start and respawned==1 and not z.open,'con un solo punto salta directo')
check(z.catalog[swamp][1]=='BP_HeliosPlayerStart_Swamp','aprende el punto para la próxima vez')
FindAllOf,StaticFindObject,Key=saved.FindAllOf,saved.StaticFindObject,saved.Key
print('PASS: test zone list loads a sublevel, learns its checkpoints and respawns there.')
