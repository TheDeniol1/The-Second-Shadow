local Version=require('coop_version')
local M={name='The Second Shadow',version=Version.label,semver=Version.semver}
local Bindings=require('coop_bindings')
local PadBindings=require('coop_padbindings')
local Locale=require('coop_locale')
local white={R=.93,G=.93,B=.93,A=1}
local dim={R=.93,G=.93,B=.93,A=.5}
local off={R=.93,G=.93,B=.93,A=.24}
local line={R=.93,G=.93,B=.93,A=.7}
local shade={R=0,G=0,B=0,A=.62}
local faded=dim
local cameraModes={[1]='Compartida',[3]='Dividida horizontal',[4]='Dividida',[5]='Dinámica'}
local numberKeys={'One','Two','Three','Four','Five','Six','Seven','Eight','Nine'}
M.numberKeys=numberKeys
-- Páginas que se recorren con arriba / abajo y se confirman con Enter o A.
M.cursorPages={home=true,play=true,camera=true,extras=true,gamepad=true,separation=true,compat=true,sixStyle=true,firstPerson=true}
-- Página a la que se vuelve con Atrás; las que no salen aquí vuelven a la principal.
local parents={online='play',compat='extras',firstPerson='camera'}
function M.parentPage(page) return parents[page] or 'home' end
local separationModes={[0]='Desactivado','Reiniciar al checkpoint','Reagrupar'}

-- Filas de una asignación de teclas o botones. Su acción es el número de la fila.
local function bindingRows(controls,pretty)
 local rows={}
 for i,action in ipairs(controls.actions)do
  rows[i]={action=i,label=action.label,note=controls.hint,
   value=controls.capture==action.id and '...' or pretty(controls.bindings[action.id])}
 end
 return rows
end

-- Filas de una página, como las del menú del juego: texto centrado o etiqueta y valor.
-- opens: la fila lleva a otra página o invita al jugador 2; izquierda y derecha no la activan.
-- toggle: Sí o No. choices e index: los valores posibles y el puesto; la página del juego los
-- enseña uno al lado del otro, como sus Ajustes, y la dibujada solo el elegido (value).
function M.rows(state)
 local rows=M.pageRows(state)
 for _,r in ipairs(rows)do
  if r.toggle~=nil then
   r.choices,r.index={Locale.text(state.language,'Sí'),Locale.text(state.language,'No')},r.toggle and 1 or 2
  end
  if r.choices then r.value=r.value or r.choices[r.index] end
 end
 return rows
end
function M.pageRows(state)
 local tr=function(m,...) return Locale.text(state.language,m,...) end
 local yes=function(v) return tr(v and 'Sí' or 'No') end
 local page=state.menuPage or 'home'
 if page=='play' then
  local online=state.online
  local rows={
   {action='One',label='Local',value=tr(state.enabled and 'Activo' or 'Inactivo'),opens=true,
    note=state.enabled and 'Cooperativo activo. Confirma para retirar al jugador 2.' or 'Confirma para invitar al jugador 2.'},
  }
  -- El modo en línea no entra en la 1.0: sin su adaptador, la opción no se muestra.
  if online then
   rows[2]={action='Two',label=online:tr('En línea'),note=online:tr('Juega con un amigo de Steam (en pruebas).')}
  end
  return rows
 elseif page=='camera' then
  local original=state.cameraOriginal
  local locked='Desactiva Encuadre original para elegir.'
  local function mode(key,id,note)
   return {action=key,label=cameraModes[id],chosen=not original and id==(state.cameraMode or 1),disabled=original,note=original and locked or note}
  end
  local divided=not original and (state.cameraMode==3 or state.cameraMode==4)
  local fp=state.fp
  return {
   mode('One',1,'Sigue el punto medio entre los dos y se abre cuando se alejan.'),
   mode('Two',4,'Siempre dos mitades: jugador 1 a la izquierda y jugador 2 a la derecha.'),
   mode('Three',3,'Siempre dos mitades: jugador 1 arriba y jugador 2 abajo.'),
   mode('Four',5,'Juntos comparten la cámara; al separarse, la pantalla se divide sola.'),
   {action='Five',label='Encuadre original',toggle=not not original,
    note='La cámara del juego tal cual. Desactiva las demás opciones de cámara.'},
   {action='Six',label='Primera persona P2 (experimental)',value=yes(fp and fp.enabled),opens=true,
    note=divided and 'Prototipo: P2 ve desde los ojos de su Mono. Palanca derecha para mirar.' or state.cameraMode==5 and 'No disponible con la cámara dinámica.' or 'Solo con pantalla dividida.'},
  }
 elseif page=='firstPerson' then
  local fp=state.fp or {}
  local missing=not (fp.available and fp:available())
  local lock='El adaptador nativo no está disponible.'
  return {
   {action='One',label='Activar',toggle=not not fp.enabled,disabled=missing,
    note=missing and lock or 'Solo con la cámara Dividida. Palanca derecha para mirar.'},
   {action='Two',label='Campo de visión',value=tr('%d°',fp.fov or 85),disabled=missing,adjust=true,
    note=missing and lock or 'Izquierda y derecha para ajustar.'},
   {action='Three',label='Ver brazos',toggle=not not fp.arms,disabled=missing,
    note=missing and lock or 'Muestra el cuerpo de P2 con la cámara delante de la cara; la cabeza queda detrás.'},
  }
 elseif page=='extras' then
  local boostKey=state.controls and state.controls.bindings.boost or 'F4'
  local sixNote='Acompaña a Mono como Six.'
  if state.sixAppearanceFailed then sixNote='Bloqueado en partida. Apariencia de Six no disponible.'
  elseif state.sixLocked then sixNote='Bloqueado durante la partida.' end
  return {
   {action='One',label='Indicador de estado',choices={tr('Visible'),tr('Oculto')},index=state.showStatus and 1 or 2},
   {action='Two',label='Rescate aéreo',toggle=not not state.airRescue,note='Permite atrapar al compañero mientras cae.'},
   {action='Three',label='Impulso de compañero',toggle=not not state.jumpAssist,
    note=tr('P1 F3 · P2 %s · El compañero pulsa agarre.',tr(Bindings.pretty(boostKey)))},
   {action='Four',label='Compatibilidad',note='Ajustes para cuando una parte del juego falla en cooperativo.'},
   {action='Five',label='Jugar como Six',toggle=not not state.playAsSix,disabled=state.sixLocked,note=sixNote},
   {action='Six',label='Idioma',choices={'Español','English'},index=state.language=='en' and 2 or 1},
   {action='Seven',label='Aparición rápida de P2',toggle=not not state.quickSpawn,
    note=state.quickSpawn and 'Al volver al punto de control, P2 aparece y se levanta a la vez que P1.'
     or 'P2 espera suelo libre junto a P1 y se levanta cuando pulsa una de sus teclas.'},
   {action='Eight',label='Choque entre jugadores',toggle=not not state.collision,
    note=state.collision and 'Los dos Monos no pueden ocupar el mismo sitio, como Mono y Six.' or 'Los dos Monos se atraviesan.'},
  }
 elseif page=='sixStyle' then
  -- Personalizar a Dark Six: P2 vestida de Six cuando la Six de la historia no está.
  local style=state.appearance or {}
  local looks={dark='Sombra',normal='Normal'}
  local outfits={auto='Según el capítulo',jumper='Ropa inicial',raincoat='Impermeable amarillo'}
  local look=looks[style.sixLook] and style.sixLook or 'dark'
  local outfit=outfits[style.sixOutfit] and style.sixOutfit or 'auto'
  return {
   {action='One',label='Aspecto',choices={tr(looks.dark),tr(looks.normal)},index=look=='dark' and 1 or 2,
    note=look=='dark' and 'La Six de sombra, con el efecto de holograma.' or 'Six sin efecto de sombra, como la de la historia.'},
   {action='Two',label='Ropa',value=tr(outfits[outfit]),
    note=outfit=='auto' and 'La misma ropa que lleva Six en ese punto de la historia.' or 'Siempre esta ropa. La Six de la historia conserva la suya.'},
  }
 elseif page=='compat' then
  -- Eventos de P2 viene encendido. Apagarlo es una salida para cuando un evento se atasca.
  return {
   {action='One',label='Eventos de P2',toggle=not not state.eventRedirect,
    note=state.eventRedirect and 'P2 puede usar llaves, palancas y pasillos. Desactívalo solo si un evento se atasca.'
     or 'Llaves, palancas y pasillos solo responden al jugador 1, como en el juego original.'},
   {action='Two',label='Menús nativos',toggle=not not state.nativeMenu,
    note=state.nativeMenu and 'El menú Multijugador usa los botones del propio juego. Desactívalo si algo no responde.'
     or 'El menú Multijugador lo dibuja el mod, como en versiones anteriores.'},
  }
 elseif page=='separation' then
  local sep=state.separation or {mode=0,tolerance=10}
  local off=(sep.mode or 0)==0
  local modeNotes={[0]='Los jugadores pueden separarse sin límite.',
   'Si uno sigue fuera de cámara, ambos vuelven al último punto de control.',
   'Si uno sigue fuera de cámara, el jugador 2 aparece junto al jugador 1.'}
  local locked='Elige primero qué pasa al separarse.'
  return {
   {action='One',label='Al separarse',value=tr(separationModes[sep.mode or 0]),note=modeNotes[sep.mode or 0]},
   {action='Two',label='Tolerancia',value=tr('%d s',sep.tolerance or 10),disabled=off,adjust=true,
    note=off and locked or 'Segundos fuera de cámara antes de actuar. Izquierda y derecha para ajustar.'},
   {action='Three',label='Aviso en pantalla',toggle=not not sep.notice,disabled=off,
    note=off and locked or 'Muestra una cuenta atrás antes de actuar.'},
   {action='Four',label='Efecto de TV',toggle=not not sep.tv,disabled=sep.mode~=2,
    note=sep.mode~=2 and 'Solo al reagrupar.' or 'Interferencia y sonido de televisor al reagrupar.'},
  }
 elseif page=='gamepad' then
  local pad=state.gamepad or {owner=1}
  local hint='Mando conectado.'
  if not pad.read then hint='No se puede usar el mando en este momento.'
  elseif pad.slot==nil then hint='No se detecta ningún mando. Comprueba la conexión.'
  elseif pad.owner~=1 and not state.enabled then hint='Mando conectado. Activa al jugador 2 con F7.'
  elseif state.enabled and pad.pendingRoute then hint='Suelta los botones del mando para aplicar el cambio.'
  elseif pad.owner==3 then
   if pad.primarySlot and pad.secondSlot then hint='Un mando para cada jugador.'
   elseif pad.secondSlot then hint='P1 usa el teclado. P2 tiene mando.'
   elseif pad.primarySlot then hint='P1 tiene mando. P2 usa el teclado.' end
  end
  return {
   {action='One',label='Jugador 1',chosen=pad.owner==1,note=hint},
   {action='Two',label='Jugador 2',chosen=pad.owner==2,note=hint},
   {action='Three',label='Dos mandos',chosen=pad.owner==3,note=hint},
  }
 elseif page=='hats' then
  local hats,rows=state.hats,{}
  for i,option in ipairs(hats.options)do
   rows[i]={action=i,label=option.label,chosen=option.id==hats:selected(),note=hats.hint}
  end
  return rows
 elseif page=='teleport' then
  local tp=state.tp
  local rows=bindingRows(tp.controls,function(key)return tr(Bindings.pretty(key))end)
  rows[#rows+1]={action='Three',label='Efectos de interferencia',toggle=not not tp.effects,note=tp.controls.hint}
  return rows
 elseif page=='controls' then
  local pad=state.controlsPad and state.padControls
  if not pad then return bindingRows(state.controls,function(key)return tr(Bindings.pretty(key))end) end
  local rows=bindingRows(pad,function(button)return tr(PadBindings.pretty(button))end)
  rows[#rows+1]={action=pad:rowCount(),label='Restablecer botones',note=pad.hint}
  return rows
 end
 local padOwner=state.gamepad and state.gamepad.owner or 1
 local p2Pad=state.gamepad and state.gamepad.p2Slot and state.gamepad:p2Slot()
 local mode=state.cameraMode or 1
 local coop={action='One',label='Cooperativo',toggle=state.enabled==true,
  note=state.enabled and state.status or 'Confirma para invitar al jugador 2.'}
 -- Con el modo en línea hay más de una modalidad: esa fila lleva a su página.
 if state.online then coop={action='One',label='Modalidad de juego',note=state.status} end
 return {
  coop,
  {action='Two',label='Cámara',opens=true,adjust=true,value=tr(state.cameraOriginal and 'Encuadre original' or cameraModes[mode]),
   choices=not state.cameraOriginal and {tr(cameraModes[1]),tr(cameraModes[4]),tr(cameraModes[5])} or nil,
   index=mode==1 and 1 or mode==5 and 3 or 2,note='Izquierda y derecha para cambiarla. Confirma para ver todas las opciones.'},
  {action='Three',label=state.playAsSix and 'Personalizar a Dark Six' or 'Sombrero del jugador 2',note=state.status},
  {action='Four',label='Extras',note='Ayudas, idioma y compatibilidad.'},
  {action='Five',label='Controles del jugador 2',opens=true,value=tr(p2Pad and 'Mando' or 'Teclado'),note=state.status},
  {action='Six',label='Opciones de teletransporte',note=state.status},
  {action='Seven',label='Mandos',opens=true,value=padOwner==3 and tr('Dos mandos') or tr('Jugador %d',padOwner),note=state.status},
  {action='Eight',label='Distancia entre jugadores',opens=true,value=tr(separationModes[state.separation and state.separation.mode or 0]),
   note='Qué pasa cuando un jugador se queda fuera de cámara.'},
  {action='Nine',label='Logros',note='Logros de Steam y logros propios de The Second Shadow.'},
 }
end

local titles={home='Multijugador',play='Modalidad de juego',camera='Modos de cámara',extras='Extras',
 hats='Sombrero del jugador 2',gamepad='Asignar mando',separation='Distancia entre jugadores',teleport='Teletransporte',controls='Controles del jugador 2',online='En línea',compat='Compatibilidad',sixStyle='Personalizar a Dark Six',firstPerson='Primera persona P2'}

function M.title(page) return titles[page] or 'Multijugador' end

-- Avisos fijos de una página, ya traducidos: van debajo de la nota de la fila elegida.
function M.extra(state)
 local page=state.menuPage or 'home'
 if page=='camera' and not state.cameraOriginal and (state.cameraMode or 1)>=3 then
  return {Locale.notice(state.language,'La distancia entre jugadores no se vigila en pantalla dividida.')}
 elseif page=='extras' then
  return {M.name..' '..M.version} -- para que cada captura de un fallo diga cuál era
 elseif page=='teleport' then
  local message=state.tp.notice
  return {Locale.notice(state.language,message and message~='' and message or 'Para reunirse, ambos deben estar libres y en suelo firme.')}
 elseif page=='controls' and state.controlsPad and state.padControls then
  return {Locale.text(state.language,'Mando del jugador 2 (canal %d) · palanca izquierda para moverse, derecha para apuntar',(state.controlsSlot or 0)+1)}
 end
 return {}
end

-- Resumen de los controles de P2 en la primera página y en Mandos, ya traducido.
function M.help(state,keys)
 local function tr(message,...) return Locale.text(state.language,message,...) end
 local page=state.menuPage or 'home'
 if page=='home' then
  keys=keys or state.controls.bindings
  local function key(id) return tr(Bindings.pretty(keys[id])) end
  return {
   tr('%s  mover / escaleras    %s  saltar    %s  agarrar',
    table.concat({key('up'),key('left'),key('down'),key('right')},' '),key('jump'),key('grab')),
   tr('%s  agacharse    %s  correr    %s  usar / lanzar    %s  linterna / control',key('sneak'),key('sprint'),key('use'),key('gadget')),
   tr('%s  gritar / llamar al compañero',key('call'))..'     '..tr('F7  activar o retirar jugador 2'),
  }
 elseif page=='gamepad' then
  -- Botones actuales de P2, con su propia asignación.
  local b=state.padControls and state.padControls.bindings or PadBindings.defaults
  local function button(id) return tr(PadBindings.pretty(b[id])) end
  return {
   tr('Jugador 2: palanca izquierda para moverse y escalar, derecha para apuntar.'),
   tr('%s  saltar     %s  agarrar     %s  agacharse',button('jump'),button('grab'),button('sneak')),
   tr('%s  correr    %s  usar o lanzar    %s  linterna / control remoto',button('sprint'),button('use'),button('gadget')),
   tr('%s  gritar / llamar     %s  ofrecer la mano',button('call'),button('assist')),
   tr('Cambia los botones en Controles del jugador 2.'),
  }
 end
 return {}
end

-- Estilo de los menús de Little Nightmares II: fondo oscurecido, título centrado y
-- subrayado, opciones centradas (la elegida en blanco, el resto atenuadas) y las
-- indicaciones Confirmar / Atrás abajo a la derecha.
function M.draw(hud,w,h,state,preset,font)
 local u=math.min(w/1366,h/768)
 local cx=w/2
 local function tr(message,...) return Locale.text(state.language,message,...) end
 local function notice(message) return Locale.notice(state.language,message) end
 local function text(t,x,y,size,color,align)
  hud:DrawText(tr(t),color or white,x,y,font,size*u,false,align)
 end
 local function rect(color,x,y,width,height) hud:DrawRect(color,x,y,width,height) end
 local function target(action,y,height)
  if hud.MenuTarget then hud:MenuTarget(action,cx-330*u,y,660*u,height) end
 end
 -- Pantalla de sombreros, de logros o página nativa encima: aquí no se dibuja nada.
 if state.menuPage=='hatsGame' or state.menuPage=='achievements' or (state.native and state.native:covers()) then return end
 rect(shade,0,0,w,h)
 local page=state.menuPage or 'home'
 local title=tr(M.title(page))
 text(title,cx,62*u,1.5,white,.5)
 rect(line,cx-90*u,122*u,180*u,2*u)
 -- Versión arriba a la derecha, para que cada captura de un fallo diga cuál era.
 text(M.version,w-40*u,24*u,.6,dim,1)
 -- Una fila: texto centrado, o etiqueta a la izquierda del centro y valor a la derecha.
 local rowH,top=50*u,150*u
 local function row(i,r,selected,count)
  local y=top+(i-1)*rowH
  local size=1.12
  if count and count>8 then y=top+(i-1)*rowH*8/count;size=1.12*math.max(.62,8/count) end
  local color=r.disabled and off or (selected and white or dim)
  if not r.disabled then target(r.action,y,rowH) end
  local label=tr(r.label)..(r.chosen and '  ·' or '')
  if r.value then
   text(label,cx-18*u,y,size,color,1)
   text(r.value,cx+18*u,y,size,r.disabled and off or (selected and white or dim),0)
  else
   text(label,cx,y,size,color,.5)
  end
  return y
 end
 local function prompts(confirm)
  local y=h-66*u
  local x=w-60*u
  local function key(label,action,cap)
   local width=(#cap*11+26)*u
   text(label,x,y,.95,white,1)
   x=x-(#tr(label)*12+16)*u
   rect(white,x-width,y+8*u,width,1.5*u);rect(white,x-width,y+38*u,width,1.5*u)
   rect(white,x-width,y+8*u,1.5*u,31*u);rect(white,x,y+8*u,1.5*u,31*u)
   text(cap,x-width/2,y+12*u,.62,white,.5)
   if hud.MenuTarget then hud:MenuTarget(action,x-width,y,w-x+width,48*u) end
   x=x-width-44*u
  end
  key('Atrás','back','ESC')
  if confirm then key('Confirmar','confirm','ENTER') end
 end
 local function note(t,y)
  if t and t~='' then text(notice(t),cx,y or (h-150*u),.7,dim,.5) end
 end

 if page=='online' and state.online then
  local x0=cx-260*u
  state.online:draw({text=function(t,dx,dy,size,faint)text(t,x0+dx*u,top+(dy-140)*u,size,faint and dim or white,0)end,
   option=function(key,label,dy,disabled)
    if not disabled then hud:MenuTarget(numberKeys[tonumber(key)],x0-12*u,top+(dy-143)*u,540*u,39*u) end
    text(label,x0,top+(dy-140)*u,1,disabled and off or white,0)
   end,
   footer=function() prompts(false) end})
  return
 end
 if M.cursorPages[page] then
  local rows=M.rows(state)
  local cursor=math.max(1,math.min(state.menuCursor or 1,#rows))
  local selected
  for i,r in ipairs(rows)do
   local on=(state.menuHover and state.menuHover==r.action) or (not state.menuHover and i==cursor)
   if on then selected=r end
   row(i,r,on)
  end
  note(selected and selected.note)
  if page=='camera' then note(M.extra(state)[1],h-118*u) end
  local under={{0,.72},{30,.66},{56,.66},{82,.66},{112,.62}}
  for i,line in ipairs(M.help(state,preset))do
   if page=='home' then text(line,60*u,h-(120-24*i)*u,.6,dim,0)
   else text(line,cx,top+3.4*rowH+under[i][1]*u,under[i][2],dim,.5) end
  end
  prompts(true)
  return
 end
 if page=='hats' then
  local hats,rows=state.hats,M.rows(state)
  local first=math.max(1,math.min(hats.cursor-3,#rows-6))
  for i=first,math.min(first+6,#rows) do row(i-first+1,rows[i],i==hats.cursor) end
  if #rows>7 then text(hats.cursor..' / '..#rows,cx,top+7.2*rowH,.66,dim,.5) end
  note(hats.hint)
  prompts(true)
  return
 end
 if page=='teleport' then
  local controls=state.tp.controls
  for i,r in ipairs(M.rows(state))do
   row(i,r,i==controls.selected or (i>#controls.actions and state.menuHover==r.action))
  end
  note(controls.hint,h-182*u)
  note(M.extra(state)[1])
  prompts(true)
  return
 end
 if page=='controls' then
  local controls=state.controlsPad and state.padControls or state.controls
  local rows=M.rows(state)
  for i,r in ipairs(rows)do row(i,r,i==controls.selected,#rows) end
  local extra=M.extra(state)[1]
  if extra then text(extra,cx,h-196*u,.66,dim,.5) end
  note(controls.hint)
  prompts(true)
 end
end
function M.badge(hud,state,font)
 local message=state.rescueNotice or (state.tp and state.tp.notice~=''and state.tp.notice or state.status)
 hud:DrawRect(state.enabled and white or faded,22,26,2,22)
 hud:DrawText(Locale.notice(state.language,message),white,32,23,font,.68,false)
end
-- Cuenta atrás de Distancia entre jugadores, centrada arriba («Reagrupando en 3…»).
local countdownText={restart='Volviendo al punto de control en %d…',regroup='Reagrupando en %d…',
 sixfall='Este no es su final'}
function M.countdown(hud,w,h,state,font)
 local kind,seconds=tostring(state.separationCountdown or ''):match('^(%a+):(%d+)$')
 if not kind or not countdownText[kind] then return end
 local u=math.min(w/1366,h/768)
 hud:DrawText(Locale.text(state.language,countdownText[kind],tonumber(seconds)),white,w/2,h*.12,font,.95*u,false,.5)
end
function M.static(hud,w,h,frame)
 for i=1,16 do
  local seed=(frame*7919+i*104729)%65521
  local shade=(seed%100)/100
  local x=(seed%1000)/1000*w
  local y=((seed*37)%1000)/1000*h
  hud:DrawRect({R=shade,G=shade,B=shade,A=.12},x,y,w*(.03+(seed%180)/1000),1+seed%3)
 end
 hud:DrawRect({R=.8,G=.85,B=.9,A=.035},0,(frame*47)%h,w,3)
end
function M.separationStatic(hud,view,side,amount,frame)
 local w,h=view.right-view.left,view.bottom-view.top
 local reach=.16+.84*amount
 local left,top=view.left,view.top
 if side=='left' or side=='right' then
  if side=='right' then left=left+w*(1-reach) end
  w=w*reach
 else
  if side=='bottom' then top=top+h*(1-reach) end
  h=h*reach
 end
 for i=1,64 do
  local seed=(frame*7919+i*104729)%65521
  local width=w*(.03+(seed%360)/1000)
  local height=1+seed%5
  local x=left+((seed*19)%1000)/1000*(w-width)
  local y=top+((seed*37)%1000)/1000*math.max(0,h-height)
  local shade=.12+(seed%100)*.007
  hud:DrawRect({R=shade,G=shade,B=shade,A=.1+.32*amount},x,y,width,math.min(h,height))
 end
end
return M
