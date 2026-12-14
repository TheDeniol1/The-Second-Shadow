local function check(v,s) assert(v,s) end
local Leash=require('coop_leash')

-- Six fuera de la vista: vuelve tras el tiempo indicado, una sola vez.
do
 local leash=Leash.new({offscreen=4,far=4000,farAfter=5})
 check(not leash:update(0,true,100),'offscreen Six does not return at once')
 check(not leash:update(.5,true,100) and not leash:update(3.5,false,100),'coming back into view resets the wait')
 for t=4,7.5,.5 do check(not leash:update(t,true,100),'the offscreen wait restarts after coming back') end
 check(leash:update(8,true,100) and leash.why=='fuera de la vista','four seconds offscreen bring Six back')
 check(not leash:update(8.5,true,100),'one regroup per wait')
end

-- Lejos de P1 (pantalla dividida, sin marcador): vuelve tras farAfter.
do
 local leash=Leash.new({offscreen=4,far=4000,farAfter=5})
 check(not leash:update(0,nil,5000),'far Six waits')
 for t=.5,4.5,.5 do leash:update(t,nil,5000) end
 check(leash:update(5,nil,5000) and leash.why:find('4000',1,true),'five seconds far away bring Six back')
end

-- Una pausa larga (escena, carga) reinicia la cuenta.
do
 local leash=Leash.new({offscreen=1})
 leash:update(0,true)
 check(not leash:update(5,true),'a long gap between updates does not count as offscreen time')
 check(leash:update(5.5,true) or leash:update(6,true),'the wait counts again after the gap')
end

-- Sin Six en la Ciudad Pálida: el Mono de P2 que se adelanta vuelve enseguida.
do
 local leash=Leash.new({offscreen=1,far=1500,farAfter=.5})
 check(not leash:update(0,false,1600),'P2 running ahead is noticed')
 check(not leash:update(.3,false,1600),'P2 can step past the limit briefly')
 check(leash:update(.6,false,1700),'half a second past 1500 units brings P2 back')
 check(not leash:update(.7,false,200),'back near P1 nothing more happens')
end

-- Si no se pudo reagrupar, se reintenta pasado un segundo mientras siga lejos.
do
 local leash=Leash.new({offscreen=1,far=1500,farAfter=.5})
 leash:update(0,false,2000);check(leash:update(.5,false,2000),'far P2 triggers')
 leash:retry(.5)
 check(not leash:update(1,false,2000),'retry waits a second')
 check(leash:update(1.5,false,2000),'retry fires while P2 is still far')
 leash:retry(1.5)
 check(not leash:update(2,false,100),'retry is dropped once P2 is back')
 check(not leash:update(3,false,100),'and does not fire later')
end

check(math.abs(Leash.distance({X=0,Y=0,Z=0},{X=3,Y=4,Z=0})-5)<1e-9 and Leash.distance(nil,{X=0,Y=0,Z=0})==nil,'leash distance')
print('PASS: Six vuelve si se queda atrás o fuera de la vista; sin Six en la Ciudad Pálida P2 no puede adelantarse a P1.')
