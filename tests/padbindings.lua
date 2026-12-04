local PadBindings=require('coop_padbindings')
local Pad=require('coop_gamepad')
local Menu=require('coop_menu')

-- Defaults match the original fixed layout.
local pad=PadBindings.new('')
assert(pad.bindings.jump=='A' and pad.bindings.grab=='RT' and pad.bindings.assist=='LB' and not pad.custom)
assert(pad:serialize():find('pad.p2.jump=A\n',1,true),'bindings are saved under pad.p2')

-- Saved preferences load; a duplicated button resets the whole set.
local saved=PadBindings.new('preset=1\npad.p2.jump=RB\npad.p2.grab=A\n')
assert(saved.bindings.jump=='RB' and saved.bindings.grab=='A' and saved.custom)
local broken=PadBindings.new('pad.p2.jump=A\npad.p2.grab=A\n')
assert(broken.bindings.jump=='A' and broken.bindings.grab=='RT','duplicates fall back to the defaults')
local unknown=PadBindings.new('pad.p2.jump=Start\npad.p2.fly=A\n')
assert(unknown.bindings.jump=='A','Start and unknown actions are ignored')

-- Assigning a used button swaps the two actions.
assert(pad:assign('jump','Y'))
assert(pad.bindings.jump=='Y' and pad.bindings.use=='A' and pad.custom,'taken buttons swap')

-- Capture: wait for the A that opened it to be released, then take the next button.
local keys={}
local raw={buttons=0x1000,left=0,right=0}
local function down(name)return keys[name] or false end
pad=PadBindings.new('')
pad:open(down,raw)
assert(pad:tick(down,raw)==nil and not pad.capture,'A held while opening does not start a capture')
raw.buttons=0;pad:tick(down,raw)
raw.buttons=0x1000;pad:tick(down,raw)
assert(pad.capture=='jump','P2 presses A to change the selected action')
assert(pad:tick(down,raw)==nil and pad.capture=='jump','the held A is not taken as the new button')
raw.buttons=0;pad:tick(down,raw)
raw.right=255
assert(pad:tick(down,raw)=='saved' and pad.bindings.jump=='RT' and pad.bindings.grab=='A','RT is captured and swapped')
raw.right=0;pad:tick(down,raw)
-- Start or Esc cancel.
keys.Enter=true;pad:tick(down,raw);keys.Enter=false;pad:tick(down,raw)
assert(pad.capture=='jump')
raw.buttons=0x0010;pad:tick(down,raw)
assert(not pad.capture and pad.bindings.jump=='RT','Start cancels without changing anything')
raw.buttons=0;pad:tick(down,raw)
-- D-pad moves, B goes back, last row resets.
raw.buttons=0x0002;pad:tick(down,raw);raw.buttons=0;pad:tick(down,raw)
assert(pad.selected==2)
pad.selected=pad:rowCount()
raw.buttons=0x1000
assert(pad:tick(down,raw)=='saved' and pad.bindings.jump=='A' and not pad.custom,'reset row restores the defaults')
raw.buttons=0;pad:tick(down,raw)
raw.buttons=0x2000
assert(pad:tick(down,raw)=='back','B leaves the page')
raw.buttons=0;pad:tick(down,raw)
-- Unplugged pad during capture cancels.
keys.Enter=true;pad:tick(down,raw);keys.Enter=false
pad:tick(down,nil);pad:tick(down,nil)
assert(not pad.capture,'capture stops when the P2 controller disconnects')

-- Only P2's controller follows the custom layout.
local settings={bOffsetPlayerGamepadIds=false}
local physical={[0]={buttons=0,right=0},[1]={buttons=0,right=0}}
local dual=Pad.new(function(slot)
 local d=physical[slot]
 if d then return 0,0,d.buttons,0,d.right,0,0 end
end,function()return settings end,3,function()end)
dual.bindings=PadBindings.new('pad.p2.jump=RT\npad.p2.grab=A\n')
assert(dual:p2Slot()==nil)
dual:update(1,true,true,true)
assert(dual:p2Slot()==1,'the second device is P2 controller before routing')
dual:update(1.2,true,true,true)
physical[0]={buttons=0x1000,right=0}
physical[1]={buttons=0x1000,right=0}
dual:update(1.3,true,true,true)
assert(dual:forRole(1).jump and not dual:forRole(1).grab,'P1 keeps the native layout')
assert(dual:input().grab and not dual:input().jump,'P2 A grabs with the custom layout')
physical[1]={buttons=0,right=255}
dual:update(1.4,true,true,true)
assert(dual:input().jump and not dual:input().grab,'P2 RT jumps with the custom layout')
local single=Pad.new(function(slot)if slot==0 then return 0,0,0,0,0,0,0 end end,function()return settings end,1,function()end)
single:update(1,false,false,true)
assert(single:p2Slot()==nil);single.owner=2;assert(single:p2Slot()==0)

-- Menu: one entry for both, showing which device P2 uses.
local state={menuPage='home',gamepad=single,language='es'}
local five
for _,row in ipairs(Menu.rows(state))do if row.action=='Five' then five=row end end
assert(five.label=='Controles del jugador 2' and five.value=='Mando')
single.owner=1
for _,row in ipairs(Menu.rows(state))do if row.action=='Five' then five=row end end
assert(five.value=='Teclado')
print('PASS: P2 controller buttons remap, save, swap, cancel, reset and apply only to P2.')
