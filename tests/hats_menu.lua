-- Sombreros de P2 con la pantalla del juego: se presta el sombrero actual del
-- MaskSystem a P2 mientras está abierta y se devuelve a P1 al cerrarla.
local HatsMenu=dofile('mods/LN2LocalCoop/scripts/hats_menu.lua')
local saved={FindFirstOf=FindFirstOf,StaticFindObject=StaticFindObject,FName=FName,LoadAsset=LoadAsset}
local function live(o) return o~=nil and o~=false end
local current,putOn,takenOff='MASK_TINCAN',0,0
local system={
 GetCurrentMaskUniqueId=function() return {ToString=function() return current end} end,
 SetCurrentMaskUniqueId=function(_,id) current=id end,
 PutOnCurrentMask=function() putOn=putOn+1 end,
 TakeOffCurrentMask=function() takenOff=takenOff+1 end,
}
local visible,pushed=true,nil
local widget={IsVisible=function() return visible end}
local cls={GetFullName=function() return 'WidgetBlueprintGeneratedClass WDG_MaskMenu_C' end}
FName=function(s) return s end
FindFirstOf=function(name)
 if name=='MaskSystem' then return system end
 if name=='WidgetManager' then return {PushMenuWidget=function(_,w) pushed=w end} end
 if name=='WDG_MaskMenu_C' then return {GetClass=function() return cls end} end
end
StaticFindObject=function() return {Create=function() return widget end} end
local clock=0
local realClock=os.clock
os.clock=function() return clock end
local pc={GetWorld=function() return {} end}

local menu=HatsMenu.new({live=live})
assert(menu:open(pc,'hat.MASK_NOME') and pushed==widget,'opens the game hat screen')
assert(current=='MASK_NOME','the screen shows P2 hat as the current one')
assert(menu:tick()==nil,'still open')
current='MASK_SCOUT' -- elegido en la pantalla del juego
clock=1;visible=false
assert(menu:tick()=='hat.MASK_SCOUT','closing returns the chosen hat for P2')
assert(current=='MASK_TINCAN' and putOn==1,'P1 gets their own hat back')
assert(not menu:active(),'session ends')

-- Sin cambios: se mantiene la preferencia (seguir a P1 incluido).
clock=2;visible=true
assert(menu:open(pc,'follow'))
assert(current=='MASK_TINCAN','follow shows P1 hat')
clock=3;visible=false
assert(menu:tick()==false,'unchanged choice keeps the preference')

-- Quitarse el sombrero en la pantalla: P2 sin sombrero y P1 recupera el suyo.
clock=4;visible=true
assert(menu:open(pc,'bare') and current=='None')
current='None';clock=5;visible=false
assert(menu:tick()==false,'bare stays bare')
assert(current=='MASK_TINCAN','P1 hat restored after bare')

-- P1 sin sombrero.
current='None';putOn=0
clock=6;visible=true
assert(menu:open(pc,'hat.MASK_NOME') and current=='MASK_NOME')
clock=7;visible=false
assert(menu:tick()==false)
assert(current=='None' and takenOff>=1,'P1 stays bare')

-- Sin MaskSystem no se abre y se usa la lista del mod.
FindFirstOf=function() return nil end
assert(not HatsMenu.new({live=live}):open(pc,'follow'),'falls back when the game screen is unavailable')

os.clock=realClock
for k,v in pairs(saved) do _G[k]=v end
print('PASS hats_menu: game hat screen for P2')
