# v1.0 Beta 1 (en preparación)

Sucede a la v0.9.0 Alpha. Es la primera beta del camino a la 1.0: toda la campaña tiene que poder terminarse en cooperativo. Lo que sigue es lo que ya está hecho; la lista crece hasta que salga.

## Versión

- La versión pasa a **1.0.0-beta.1** y se ve en **Multijugador → 4 · Extras**. También es la primera línea que el mod escribe en `UE4SS.log`, así que cada reporte dice qué versión era.
- La versión vive en un solo archivo, `coop_version.lua`. `tools/empaquetar.py` la lee de ahí, comprueba que `package.json` y `docs/compatibilidad.json` dicen lo mismo y, al terminar, abre el ZIP para confirmar que trae todo.

## Opciones

- El agarre en el aire, el impulso de compañero y los Eventos de P2 dejan de ser experimentales y vienen activados.
- Los Eventos de P2 forman parte del mod. Su interruptor pasa a **Multijugador → 4 → 4 · Compatibilidad**, para apagarlos solo si un evento se atasca.
- Si vienes de la 0.9.0, el impulso de compañero y los Eventos de P2 se encienden una vez al actualizar. Después se respeta lo que elijas.
- El modo en línea no entra en la 1.0 (llegará en la 1.1) y su opción ya no aparece en el menú.

## Jugar como Six

- **Red de seguridad para P2.** Si una orden de la historia o un bloqueo del juego deja a P2 sin controlar a Six durante 6 segundos mientras intenta moverse, fuera de una escena, P2 recupera el control. Cuando P2 suelta los controles 3 segundos, la orden vuelve al juego para que los puzles sigan funcionando.
- **Escaleras y paredes para trepar.** Si P2 empuja sin avanzar y P1 está más arriba y cerca, la IA de Six, que sí sabe subir, la lleva hasta P1 (como mucho 8 segundos) y después devuelve el control.
- El registro dice por qué el adaptador nativo no deja agacharse a Six y qué animación del juego tiene a Six sin control.
- Six ya no se queda mirando hacia abajo a un lado: al tomar P2 el control se suelta el punto al que miraba la IA (su Lookinator), que antes se quedaba fijo.
- Corregido un error del diagnóstico de agarres que aparecía en el registro al abrir el juego.
- **Six vuelve si cae al vacío.** Six no puede morir y, mientras P2 la controla, el gestor del juego que la devuelve está apagado. Ahora, si cae 5 m o más y queda 3 m por debajo de P1 durante 1 segundo (cayendo o ya en el suelo), o se queda parada a más de 30 m por debajo durante 3 segundos, vuelve junto a P1 y se ve el aviso «Este no es su final».
- El aviso «Este no es su final» a veces se quedaba en pantalla: se medía con el reloj del juego, que vuelve a 0 al cargar un punto de control, y solo se borraba si el mod llegaba a la cuenta atrás en ese momento. Ahora usa el reloj del sistema y se borra a los 4 segundos pase lo que pase.
- **Ciudad Pálida: el pasillo que se derrumba ya no vuelve al punto de control.** Tras empujar la puerta doble, la historia separa a Six de Mono y el juego la deja sin vida. El mod lo tomaba como una muerte de P2 y volvía al punto de control, así que el tramo no se podía pasar. Ahora, mientras P2 lleva a Six, ni Six ni el Mono aparcado de P2 cuentan como muerte, y cuando la historia retira a Six, P2 vuelve como Dark Six junto a P1 en lugar de aparecer donde estaba Six (en el pasillo, un sitio mortal).
- **Ciudad Pálida: el secuestro de Six ya no se rompe.** Cuando la tele hipnotiza a Six (animaciones `TVEvent`), la red de seguridad ya no devuelve Six a P2 aunque P2 siga moviéndose: la orden de la historia que la lleva hasta el Hombre Delgado termina siempre. Antes P2 la recuperaba a los 6 segundos, Six no era secuestrada y acababa cruzando la tele por su cuenta.
- **Teles de la historia.** La tele del final de la Ciudad Pálida, que absorbe a quien la sintoniza y lo deja caer lejos, solo se llevaba a ese jugador: el otro se quedaba atrás y, si era P1, además invisible. Ahora, cuando el que cruzó aterriza al otro lado, el compañero aparece junto a él y vuelve a verse. Vale con Dark Six y con dos Monos.
- **Six ya no se queda atrás.** Mientras P2 mueve a Six, el gestor del juego que la trae de vuelta está apagado, y Six se quedaba fuera al salir P1 por la ventana antes de la persecución del tren, al cruzar ciertas teles o al partirse el tren. Ahora, si Six pasa 4 segundos fuera de la vista compartida (o 5 segundos a más de 40 m de P1 en pantalla dividida), vuelve junto a P1 con el efecto de tele. No se aplica si está activada la opción «Al separarse», que ya decide qué hacer.
- **Ciudad Pálida: diagnóstico del combate con el Hombre Delgado.** Tras el secuestro de Six, P2 sigue como Dark Six y podía adelantarse hasta la Torre de la Señal, lo que saltaba el combate. Para encontrar qué lo dispara sin atar a P2, el registro anota el punto de control y las posiciones de P1 y P2 (líneas «Hombre Delgado:») hasta salir de la Ciudad Pálida.
- **Reaparición en la persecución del tren.** Al volver a un punto de control, P2 esperaba suelo libre junto a P1 antes de tomar a Six, y si P1 echaba a correr tardaba mucho. Con Jugar como Six el Mono de P2 va oculto con Six, así que ya no espera: P2 toma a Six en cuanto ella está en la partida.
- **Ciudad Pálida: la tele del callejón alto ya no se lleva a P1.** Al cruzar P2 la tele de `LVL_4_440_TallAlleyClimb`, la salida (que termina colgado de una cornisa) preguntaba por «el jugador» y el juego respondía P1: P1 aparecía colgado en la salida y caía al vacío, y P2 se quedaba sin animación. Ahora, mientras P2 cruza una tele y P1 no, el juego le responde a P2 (como con los candados). Solo con dos Monos y Eventos de P2 activados.
- **Ciudad Pálida: P2 puede sacar a Six de la tele.** La escena empieza sola al acercarse a la tele, y se la llevaba P1 aunque fuera P2 quien llegaba: P1 tiraba de la nada, lejos, y no se podía avanzar. Ahora, mientras P2 está a menos de 6 m de la tele de Six y más cerca que P1, y mientras P2 tira de Six, el juego le responde a P2. Dónde está la tele se aprende la primera vez que la escena le llega a P1 estando lejos de P2 (al recargar el punto de control ya funciona). Solo con dos Monos y Eventos de P2 activados.
- **Salto mantenido.** Si P2 mantenía pulsado saltar con Six, la animación del salto se quedaba atascada hasta volver a pulsar. Ahora el salto se suelta solo a los 0,25 s y no se repite hasta que P2 suelte el botón.
- **Escuela: la trampilla del callejón ya no deja a Six sin saltar.** La trampilla cooperativa tiene un asa para cada uno. Si Six agarraba la misma que P1, al abrirse el juego solo liberaba a P1, y Six se quedaba sin saltar ni agacharse hasta el siguiente punto de control. Ahora Six suelta el asa que ya tiene P1, con el aviso «Esa asa ya la tiene P1: agarra la otra» (si insiste, se le deja). Y si tras soltar un asa pasa 1,5 segundos de pie sin poder saltar o agacharse, el mod le quita la restricción que quedó puesta. **F8** dice qué le deja hacer el juego a Six.

- **Paredes de la cabaña del Cazador.** Al salir del sótano con Six, las paredes y el techo tapaban la cámara. El volumen del juego que las oculta (`BP_SublevelHidingVolume`) las volvía a mostrar cuando «salía» el Mono invisible de P2, que no tiene colisión, aunque P1 siguiera dentro. Ahora, jugando como Six, si P1 está dentro y las paredes se ven, el mod le pide al volumen que las oculte otra vez.

- **Personalizar a Dark Six.** Con Jugar como Six activo, la opción 3 del menú Multijugador deja de ser «Sombrero del jugador 2 (solo Mono)» y pasa a **Personalizar a Dark Six**. Ahí P2 elige el **Aspecto** (Sombra, con el holograma de siempre, o Normal, sin efecto) y la **Ropa** (según el capítulo, ropa inicial o impermeable amarillo). Se aplica a P2 cuando va vestida de Six porque la Six de la historia no está; mientras P2 controla a la Six de la historia, ella conserva su ropa. Con aspecto Normal sigue contando como Dark Six para el final oculto.

## Personajes de P2

- **The Runaway Kid y Low.** Con dos Monos, la pantalla de sombreros de P2 tiene a la derecha una columna **Personaje**: Mono, The Runaway Kid (Little Nightmares) o Low (Little Nightmares III). Se elige con un clic o con **Q** / **E** (**LB** / **RB** en el mando) y se guarda como `appearance.character`. Los dos usan el esqueleto de Mono, así que se mueven con sus mismas animaciones. Con otro personaje, el sombrero de P2 no se muestra.
- Los modelos vienen en un pak aparte (`Helios-WindowsNoEditor_TheSecondShadowChars.pak`). Si falta, la columna lo dice y P2 sigue siendo Mono. Créditos en [CREDITOS.md](CREDITOS.md); herramientas para cocinarlo en `tools/personajes/`.
- **Sin la voz de Mono.** Cuando P2 es Dark Six, The Runaway Kid o Low ya no suenan los quejidos de esfuerzo, los sustos ni la llamada al compañero (eventos `Play_Voice_*`). Los pasos, la ropa y los golpes siguen sonando. Con P2 como Mono la voz se queda.

## Armas

- Las armas duplicadas vuelven a aparecer al empezar una partida nueva sin cerrar el juego. El mod recordaba las armas de la partida anterior por su dirección de memoria, y el juego puede reutilizarla para otra arma: la nueva se daba por gastada o por copia. Ahora se olvida todo al cambiar de mundo y solo cuenta el mismo objeto.

## Escuela

- **Cabeza de abusón para los dos.** Si P1 se pone la cabeza y P2 no coge su copia en 3 segundos, P2 la recibe puesta, igual que al volver a un punto de control. Solo ocurre una vez: si a P2 se le rompe, no se le da otra.
- **Televisor que se balancea (escalera abandonada).** Con Mono P2, el balanceo solo reaccionaba a P1: el televisor no pregunta por el jugador, lo hace el script del nivel (el empujón del balanceo y los volúmenes de los pies). Mientras P2 cuelga del televisor y P1 no, ese script le responde a P2. Con Jugar como Six sigue pendiente.

## Elevadores

- **Ahora sí esperan a los dos jugadores.** La espera de la 0.9 no llegaba a funcionar: el mod preguntaba al personaje qué suelo pisaba, y eso el juego solo lo responde desde otra pieza; además descartaba los elevadores del juego porque están en un subnivel. Ahora se reconocen por dónde está de pie cada jugador.
- Si las puertas empiezan a cerrarse o la cabina arranca con un solo jugador dentro, se detiene con el aviso «Esperando al otro jugador en el elevador» y sigue en cuanto sube el otro. Espera 20 segundos con las puertas y 45 con la cabina; después sigue su camino. A los 6 segundos el aviso recuerda que se puede usar el teletransporte.
- Si la cabina se sigue moviendo, el mod pausa también la escena que la mueve y, si hace falta, su subnivel. Si nada la detiene, la deja ir y lo anota en el registro.
- **Con Jugar como Six, los del Hospital que no arrancaban.** Si con los dos dentro no se mueve nada durante 15 segundos (4 si la historia tiene una orden pendiente para Six), Six vuelve a la entrada y su IA la mete otra vez, que es lo que parece esperar la historia. P2 la recupera a los 8 segundos. Se hace una sola vez por viaje.
- Otros suelos que suben o bajan solos ya no se detienen: solo se anotan en el registro.

## Rendimiento

- La observación de consultas de jugador («Sujeto»), que solo sirve para investigar eventos nuevos, ya no está siempre encendida. Revisaba cada consulta del juego y coincidía con los tirones de la Escuela. Se activa a mano con `diag.subject=1` en `preferences.ini`.
- **Eventos de P2 sin tirones.** Para saber a qué jugador pregunta el juego, el adaptador nativo comprobaba con Windows miles de veces por segundo que cada dirección de memoria se podía leer. Ahora recuerda durante 0,1 segundos las zonas ya comprobadas. El registro de la regla de fotogramas dice cuántas comprobaciones hizo.
- **Escuela sin tirones (segunda parte).** Con Eventos de P2 la Escuela seguía dando tirones casi en todo el capítulo. Medido en partida: las reglas de los abusones buscaban cada 2 segundos 42 objetos por su ruta fija (casi todos inexistentes) y cada búsqueda congelaba el juego unos 280 ms. Ahora buscan por clase, que tarda menos de 1 ms. Con eso la Escuela va a 140 fps sin tirones.
- La lista de escenas del registro de cinemáticas comparaba el mundo como objeto, que nunca era igual, y recorría todos los objetos del juego 4 veces por segundo en lugar de cada 2 segundos. Ahora compara su dirección.
- El adaptador nativo ya no pide a Windows comprobar la memoria de la pila del juego, y recuerda las zonas comprobadas por bloque (1024 entradas en lugar de 8, que en la Escuela se pisaban entre sí). Las comprobaciones bajan a unas 60 por segundo.
- El adaptador nativo se compila ahora con MinGW (instrucciones en `tools/native-build/README.md`).

## Cámaras

Las tres se rehicieron a partir de las de Another Me, el mod de Little Nightmares. Se eligen en la primera página, con izquierda y derecha en **Cámara**, o en **Multijugador → 2**.

- **Compartida.** La cámara del propio juego sigue el punto medio entre los dos, en lugar de seguir a P1, y conserva sus raíles, sus topes y su suavidad. Antes el mod empujaba la imagen ya calculada, y por eso se salía del escenario, se movía aunque la cámara hubiera llegado a su tope y subía y bajaba con los saltos. El punto no sale de la zona del plano en el que está P1.
- La lente se abre poco a poco según lo lejos que estén, de 2,5 a 14 metros, y ya no da tirones cuando alguien roza el borde. A más de 22 metros vuelve con P1. Sustituye a «Compartida estable» y a «Encuadre compartido». El registro anota dónde queda cada uno en la pantalla (línea «Cámara compartida»).
- **Dividida**, lado a lado o arriba y abajo. Los personajes conservan casi el mismo tamaño que a pantalla completa, cada mitad gira un poco hacia su jugador si se acerca al borde. Nunca hay barras negras, así que la opción «Llenar pantalla» desaparece.
- **Dinámica.** Los dos comparten la cámara mientras caben en ella. Cuando uno se sale del cuadro la pantalla se divide sola, en vertical o en horizontal según hacia dónde se separaron, y se vuelve a unir cuando se reúnen. Cada jugador queda en el lado donde estaba.
- **La mitad de P2 ya no sale en negro.** El mod la hacía entrar con un fundido del motor que la cámara de este juego no hace avanzar, y se quedaba en negro. Ahora se ve desde el primer momento. El registro dice a qué distancia queda la cámara de P2.
- **La dinámica se divide a tiempo.** Usaba el mismo encuadre que la compartida, que se estira hasta tener a los dos lejísimos, y casi nunca llegaba a dividirse. Ahora solo los sigue juntos mientras están cerca, y se une cuando los dos caben de verdad en la pantalla completa.
- **La dinámica ya no se apaga al dividirse.** En el primer instante la mitad que entra es una rendija, el adaptador nativo rechazaba esa lente y el error dejaba la cámara compartida hasta reiniciar el juego.
- **La línea de la dinámica ahora sí entra y sale animada.** El mod no reconocía la pantalla dividida de este motor, que tiene más formas de repartir la pantalla de las que esperaba, y cortaba de golpe. Si no la reconoce, el registro dice qué encontró.
- **Cada mitad tiene su propia cámara.** Las dos vistas usan las mismas cámaras del nivel, y el juego guarda dentro de ellas hacia dónde va cada una: el movimiento de un jugador podía tirar de la vista del otro. El adaptador compara cada cámara antes y después de cada vista y guarda por separado para cada jugador los números que cambian. Nunca toca punteros ni listas.
- **La mitad de P2 entra ya en su sitio.** Empezaba donde se quedó la última vez y viajaba hasta P2 a la vista de todos. La línea y la lente avanzan ahora juntas en cada fotograma. Al volver a pantalla completa, el registro anota si las vistas temblaron o saltaron (línea «Pantalla dividida: … fotogramas»).
- Los movimientos de la cámara se suavizan en cada fotograma. Antes seguían el ritmo del mod y a muchos fps se notaban a saltos.
- En pausa las vistas no se mueven, y en escenas, muertes y cargas se vuelve a pantalla completa.
- La primera persona de P2 sigue disponible en las dos divididas.
- El adaptador nativo pasa a ser `ln2_native_33.dll`.

## Menús

- **El menú Multijugador se ve como los del juego.** El título y su raya, y los iconos de Confirmar y Atrás de abajo a la derecha, son los del propio juego (los iconos cambian solos entre teclado y mando). Ya no oscurece el fondo ni escribe ayudas en las esquinas. Si alguna pieza no se puede usar, el mod pone la suya y lo anota en el registro.
- **Los valores se ven uno al lado del otro**, con el elegido en blanco: Sí No, Compartida Dividida Dinámica. Izquierda y derecha los cambian.
- El cooperativo se enciende y se apaga en la primera fila, sin entrar en otra página.
- **El botón Multijugador del menú principal y de la pausa** copia el de Ajustes: letra, sombra, márgenes, y crece y se aclara igual al elegirlo.
- **Ese botón sale a la vez que los demás.** Se añade cuando el juego abre el menú, antes de dibujarlo. Antes el mod esperaba a que el menú estuviera a la vista y se veía aparecer tarde.

## Choque entre jugadores

- **Los dos Monos ya no se atraviesan.** Chocan entre sí, como Mono y Six. El juego cambia el perfil de choque de cada Mono al andar, saltar o agarrarse, y con eso borraba el choque que ponía el mod: ahora se repone en cada paso y, si aun así se meten uno en otro, el que se mueve se aparta.
- En escaleras, cornisas, escenas, rescates e impulsos no chocan. Después de saltar juntos se separan con suavidad en lugar de quedarse encajados.
- Se apaga en **Multijugador → 4 → 8 · Choque entre jugadores** (`players.collision` en `preferences.ini`), por ejemplo si se estorban en un paso estrecho.

## Puntos de control

- **Aparición rápida de P2.** Al volver a un punto de control, P2 aparece junto a P1 en cuanto P1 está en la partida y se levanta a la vez que él, sin tener que pulsar nada (con una tecla suya puede levantarse antes). Antes P2 esperaba suelo libre, que casi siempre llegaba cuando P1 ya se estaba incorporando, y luego había que pulsar una tecla: entre 5,5 y 8 segundos en los registros. Si el suelo todavía no está, P2 espera sujeto al lado de P1 y no se levanta hasta pisarlo.
- Se apaga en **Multijugador → 4 → 7 · Aparición rápida de P2** (`spawn.quick` en `preferences.ini`). Al llegar a otra zona, en una partida nueva y con Jugar como Six la espera es la de antes.
- Cuando P2 no encuentra sitio, el registro dice qué ve en cada lado de P1 (línea «Aparicion de P2, por que espera»).
- **La muerte de P2 ya no corta a negro de golpe.** El cuerpo de P2 se queda donde murió, se ve su animación y las dos vistas se oscurecen a la vez, con la duración del fundido del propio juego, antes de volver al punto de control. En pantalla dividida la división se mantiene hasta el negro. Si el juego recarga por su cuenta o P1 muere mientras tanto, el mod no pide otra recarga. Reiniciar por distancia entre jugadores usa el mismo fundido.
- **P2 ya no desaparece cuando muere P1.** Se queda donde estaba, sin control, hasta que el juego vuelve al punto de control. En pantalla dividida se conservan las dos mitades y la de P2 se oscurece. Con Jugar como Six se limpia al momento, como antes.
- El registro dice cómo terminó cada muerte y cuánto tardó (líneas «Muerte de P1» y «Muerte de P2»).
- Corregido: P2 no llegaba a soltar el objeto al morir, porque su cuerpo ya se había retirado cuando el mod lo buscaba.
- Si alguien muere mientras P2 lleva un objeto, P2 lo suelta antes de volver al punto de control. Antes el objeto quedaba enganchado al cuerpo retirado de P2: no se podía volver a coger y un jugador quedaba en T-pose.
- Las copias de objetos que usa P2 se borran en cada muerte y se vuelven a crear, para que ninguna quede enganchada tras el punto de control. El registro dice qué llevaba P2 al morir.

## Menú

- **Menús nativos.** El menú **Multijugador** entero está hecho con los botones del propio juego y se abre como una pantalla más, con su mismo fundido, encima del menú principal o del de pausa. El foco, las flechas, la cruceta, el mouse y los sonidos son los del juego. **Izquierda** y **Derecha** también cambian el valor de la fila elegida, debajo de la lista se lee para qué sirve, y hay una fila **Atrás** para volver con el mouse. Al volver de una página, el foco queda en la opción de la que saliste.
- **Esc** y **B** dentro de una página suben un nivel en un parpadeo. Antes el menú entero se fundía hasta el del juego y volvía a abrirse, porque el juego atiende esas teclas por su cuenta y quita la pantalla.
- Los sombreros y los logros se abren encima del menú y al cerrarlos se vuelve a la misma fila, sin cerrar y abrir Multijugador.
- Si la pantalla no se muestra o sus botones no reciben el foco, vuelve sola la versión dibujada por el mod y el registro dice por qué (líneas «Página nativa»). También se puede apagar en **Multijugador → 4 → 4 → 2 · Menús nativos** (`menu.native` en `preferences.ini`).
- El botón Multijugador aparece en el menú de pausa y en el principal en cuanto el juego termina de poner sus botones, en lugar de esperar siempre 1,5 segundos.

## Por dentro

- `main.lua` baja de 2180 a unas 1500 líneas. El menú Multijugador pasa a `menu_control.lua` y los registros, el informe de **F8** y las órdenes de prueba a `diagnostics.lua`. Hacen lo mismo que antes.

## Pruebas

- Formulario de GitHub para reportar fallos, con versión, capítulo, modo, cámara, controles y `UE4SS.log`.
- [Hoja de recorrido](docs/RECORRIDO-BETA.md) por capítulo, con columnas para Six, dos Monos, cámara y controles.

# v0.9.0 Alpha

Sucede a la v0.8.1 Alpha. Trae los logros propios del mod, un arma para cada jugador, elevadores que esperan a los dos, opciones de distancia entre jugadores, más controles para P2 y mejoras de cámara.

## Logros

- **Multijugador → 9 · Logros.** Abre la pantalla de logros encima del menú, con dos pestañas: tus logros de Steam (solo lectura, el mod no los desbloquea) y los 15 logros propios de The Second Shadow. **Q** / **E** o **LB** / **RB** cambian de pestaña y **Esc** o **B** vuelven al menú Multijugador.
- Los logros se consiguen jugando en cooperativo: completar cada capítulo, terminar el juego, jugar como Six, llamar al compañero, ir de la mano, jugar en pantalla dividida, terminar capítulos sin teletransporte o sin que muera nadie y alguno más. Algunos son ocultos hasta conseguirlos.
- Cuentan las llamadas de los dos jugadores, y los coleccionables cuentan una sola vez aunque recargues la zona.
- Los recorridos largos (sin morir, sin teletransporte, contrarreloj) se guardan en `achievement_runs.ini`, así que puedes cerrar el juego y seguir. Empezar una partida nueva los reinicia.
- El progreso se guarda en `achievements.ini`. Al desbloquear uno sale un aviso en pantalla.

## Distancia entre jugadores

- **Multijugador → 8 · Distancia entre jugadores** sustituye a «Separación peligrosa» y abre un submenú:
  - **Al separarse**: *Desactivado*, *Reiniciar al checkpoint* (la separación peligrosa de antes) o *Reagrupar*, que lleva a P2 junto a P1 sin las comprobaciones del teletransporte manual (suelo firme, agarre, espacio libre).
  - **Tolerancia**: segundos fuera de cámara antes de actuar, de 3 a 30. Por defecto 10. Se ajusta con **Izquierda** / **Derecha** o la cruceta, y **Enter** suma un segundo.
  - **Aviso en pantalla**: cuenta atrás centrada, «Reagrupando en 3…» o «Volviendo al punto de control en 3…».
  - **Efecto de TV**: interferencia y sonido de tele al reagrupar, como con F9 y F10.
- Si tenías la separación peligrosa activada, pasa a *Reiniciar al checkpoint*. Los efectos de distorsión y latidos ocupan los últimos 5 segundos de la tolerancia.
- **Latido nuevo.** El aviso de separación usa un latido grave y apagado, grabado, que se oye mejor y se repite en bucle mientras dura el aviso.

## Armas

- **Un arma para cada jugador.** Cada arma que el juego deja en el suelo (hachas, martillos, tuberías, palos…) aparece duplicada a su lado, con la misma forma y los mismos ajustes, para que cada jugador pueda coger la suya. El mod las encuentra todas por su componente de arma al cargar cada zona, sin una lista arma por arma.
- Si un jugador gasta o rompe su copia, no vuelve a aparecer hasta el siguiente punto de control. Tras un punto de control, si el juego devuelve el arma a un jugador, el otro recibe la suya a su lado.
- Las hachas de la Torre que forman parte de sus escenas siguen siendo únicas.
- En el combate de la Torre, si solo P2 lleva un arma, la Six monstruosa va a por P2.
- El sonido del arma, también al arrastrarla, sale de donde está quien la lleva.
- Con la Six del juego, Six no sabe golpear: si P2 pulsa usar objeto con un arma en la mano, la suelta y aparece «Six se niega a usar el arma».

## Elevadores

- **Los elevadores esperan a los dos jugadores.** Si un elevador que arranca solo al subirte se pone en marcha con un solo jugador encima, se queda quieto con el aviso «Esperando al otro jugador en el elevador» y sigue en cuanto el otro jugador se sube. Si el otro está lejos, puede usar el teletransporte para reunirse.
- Funciona con cualquier plataforma que estaba quieta, tenía a un jugador encima y empieza a subir o bajar sola. Las balsas y lo que se mueve de lado, los objetos con físicas y los viajes que empezaron con los dos a bordo no se tocan.
- Reconoce directamente los elevadores del juego (como el del aula de la Escuela): cuenta como dentro a quien está en la cabina y frena la cabina si empieza a subir o bajar con uno solo. Las puertas que se deslizan no cuentan como arranque.
- Si los dos jugadores se alejan mucho, el elevador sigue su camino. Si algún elevador no se puede detener, el mod lo deja ir y lo anota en el registro.

## Controles de P2

- **Multijugador → 5 · Controles del jugador 2** reúne el teclado y el mando de P2. Si P2 tiene un mando asignado en **Multijugador → 7**, la página muestra sus botones; si no, sus teclas. La opción indica a la derecha si P2 usa **Mando** o **Teclado**.
- **Los botones del mando de P2 se pueden cambiar.** Elige la acción y pulsa el botón nuevo en el mando de P2. Se puede recorrer la lista con la cruceta del propio mando de P2: **A** cambia la acción elegida y **B** vuelve atrás. **Esc** o **Start** cancelan un cambio. Si el botón ya tenía otra acción, las dos se intercambian. La última fila, **Restablecer botones**, vuelve a la distribución de siempre.
- La asignación se guarda con el resto de preferencias y solo afecta al mando de P2: el de P1 sigue con los botones del juego. La palanca izquierda sigue moviendo a P2.
- **P2 apunta y mueve la cámara.** Con la palanca derecha de su mando, o con sus nuevas teclas de apuntar (por defecto **Num 8 4 5 6**), P2 hace lo mismo que P1 en el juego original. En pantalla dividida mueve su propia vista y apunta la linterna cuando la lleva. En cámara compartida solo apunta la linterna: la cámara sigue a P1 como siempre.
- El apuntado y la cámara de P2 solo funcionan cuando P2 juega como Mono. Con **Jugar como Six** no tienen efecto.
- Las cuatro teclas de apuntar aparecen en **Multijugador → 5** y se pueden cambiar como las demás. Si tus preferencias ya usaban alguna de esas teclas para otra acción, esa se conserva y la de apuntar toma otra libre.
- **P2 ya puede barrerse.** Corre y pulsa agacharse (**P** en el teclado, **LT** en el mando) para deslizarte como P1.

## Correcciones tras las primeras pruebas

- **P1 recupera el control solo.** Si P1 intenta moverse y no responde (su entrada se quedó vacía o una ayuda del mod lo dejó congelado), el mod se lo devuelve en un segundo en lugar de obligar a reiniciar el juego.
- Si el mod se detiene por un error, P1 siempre queda descongelado.
- **Rendimiento.** El mod busca mucho menos a menudo entre todos los objetos del juego (escenas, armas, elevadores, Six y la linterna de P2), que era lo que más costaba en cada fotograma. Las comprobaciones rápidas siguen igual.
- **F8** anota ahora el estado del control de cada jugador. Con **Jugar como Six**, el registro dice por qué P2 no controla a Six cuando pasa más de 4 segundos sin hacerlo, y avisa si Six no puede agacharse.

## Cámara

- **Encuadre compartido** (Multijugador → 2 → 2) sustituye a «Compartida original». Enfoca a ambos jugadores: la cámara se desplaza con suavidad hacia el punto entre los dos y abre el encuadre si hace falta.
- **Encuadre original** (Multijugador → 2 → 6) es ahora un Sí/No. Con Sí queda la cámara del juego tal cual y se desactivan las demás opciones de cámara; la flecha del compañero fuera de cuadro sigue. Si tenías elegida la «Compartida original», se activa sola.
- **Cámara compartida estable más suave.** Empieza a abrirse cuando el jugador más lejano pasa de más o menos el 65% del encuadre, en lugar del 83%, y sigue una curva suave. Si P2 sale de la zona de cámara o se oculta, el encuadre vuelve poco a poco en lugar de cortar de golpe.
- **Llenar pantalla en dividida horizontal.** Ya no hace zoom ni deja fuera de cuadro lo que hay arriba y abajo. Cada vista conserva la altura original de la cámara y el espacio extra de los lados muestra más escena. La dividida vertical se queda igual.

# v0.8.1 Alpha

Parche sobre la v0.8.0 Alpha pública para que el mod sea más fácil de instalar y se sienta parte del juego. No trae las novedades de la v0.9, que siguen en preparación.

## Instalar solo descomprimiendo

- El ZIP ya trae **UE4SS**. Ya no hay que descargarlo aparte ni usar PowerShell.
- En Steam, **Administrar → Ver archivos locales**, arrastra la carpeta **Helios** del ZIP y listo. Para actualizar se hace igual.
- El ZIP no trae `preferences.ini`, así que tus ajustes se conservan al actualizar. La primera vez se usan los valores de `preferences-default.ini`.

## Botón Multijugador en el menú del juego

- **El cooperativo viene encendido.** Se apaga o enciende en **Multijugador → Jugar → Local**, y el mod recuerda cómo lo dejaste.
- **F6 desaparece.** Todo su menú está ahora en el botón **Multijugador** del menú principal y del menú de pausa, justo antes de Ajustes.
- El menú tiene el aspecto de los menús del juego: título centrado y subrayado, opciones centradas que se iluminan al elegirlas, la descripción de la opción abajo y las indicaciones **Confirmar** y **Atrás** abajo a la derecha.
- Se maneja con **flechas** o **cruceta** y **Enter** o **A**, además del mouse. **Esc**, **B** o **Retroceso** vuelven un nivel y, desde la primera página, al menú del juego. Mientras asignas una tecla, Esc solo cancela la asignación.
- El indicador de estado ya no muestra «[F6]».
- Al pasar el mouse por una opción o moverte con flechas o cruceta suena el mismo sonido que en los botones del juego, y al confirmar suena el clic del juego.
- **Sombreros de P2** abre la pantalla de sombreros del propio juego, con su cuadrícula y sus sombreros desbloqueados (también los de mods de sombreros). Lo que elijas ahí es para P2, y P1 conserva su sombrero. Si esa pantalla no se puede abrir, se usa la lista de antes.
- Para pruebas, `dev.f6=1` en `preferences.ini` vuelve a activar la tecla F6.

## Otros cambios

- Corregido: al empezar una partida nueva con el cooperativo ya activo (por ejemplo, tras volver al menú principal), P2 aparecía lejos de P1. Ahora espera la introducción y aparece a la izquierda de P1 con el efecto de TV del teletransporte.
- Corregido: mientras P1 busca suelo libre para P2, P2 ya no aparece encima de P1 (ni con el modelo de Mono en Jugar como Six): queda oculto hasta tener sitio y aparece con el efecto de TV del teletransporte.

- El botón **Logros** se retira hasta la v0.9, cuando llegarán los logros propios del mod.
- Nueva guía para [jugar a distancia con Remote Play Together](docs/JUGAR-A-DISTANCIA.md).
- README en inglés.

# v0.8.0 Alpha

Esta versión lleva el cooperativo más allá del Bosque y te recomiendo jugarla con **Jugar como Six**: P2 controla a la Six de la historia, con sus escenas y su ropa originales, y es la forma más fiel y estable de jugar el mod. Revisa los [fallos pendientes](docs/PENDIENTES.md) antes de empezar.

## Acciones en pareja

- **Ofrecer la mano, rehecha.** Basta con pulsar una vez **F1**, **F2** o **LB**. El ayudante agarra solo al compañero que entra al alcance, colgado de un borde o en el aire, y lo sube. Funciona en ambos sentidos, con dos Monos y jugando como Six.
- **Impulso de compañero.** **F3** o **F4** preparan la postura y el compañero pulsa agarrar para salir lanzado hacia arriba. Se activa en **F6 → 4 → 3**.

## Eventos de P2

Activados de serie en **F6 → 4 → 4**. P2 abre candados con llaves, mueve palancas, inicia eventos de zona cuando llega primero, recoge y se pone su propia cabeza de abusón en la Escuela y la conserva al volver a un punto de control. Los pasillos estrechos rompen la cabeza de quien pasa, no la de P1.

## P2 en la historia

- Reacciones y participación en la caída de Six, la escotilla, el tronco y la madriguera del Bosque, el derrumbe del granero, el pantano y la balsa.
- Colocación anticipada en la caseta del Cazador.
- Descenso en la Escuela y protección de la mano en la cafetería.
- Linterna propia en el Hospital y mando a distancia propio en la Ciudad Pálida.
- Cruces por televisores enlazados en los que cualquiera de los dos entra primero.
- Caja de música de la Torre, puerta del hacha, puente final y epílogo con la sombra de P2 desvaneciéndose.

## Jugar como Six

P2 toma el control de la Six de la historia mientras acompaña a Mono y pasa a Dark Six cuando ella se va. Ya se viste de Six mientras espera sitio para aparecer y no enseña la máscara de Mono al ponerse la cabeza de abusón.

## Mandos y cámara

- **Dos mandos**, uno por jugador, en **F6 → 7 → 3**. Si se desconecta uno, su jugador sigue con el teclado.
- La pantalla dividida se mantiene en reacciones breves cuando el juego permite las dos vistas.
- Mejor recuperación de P2 en los puntos de control: comprueba el suelo y el espacio libre antes de devolverle el control.

## Menú del juego

Nuevo botón **Logros** en el menú principal y en el de pausa. La pestaña de Steam muestra tus logros; la de The Second Shadow está vacía por ahora. Estoy preparando los logros propios del mod.

## En desarrollo

- **Modo en línea.** Aparece como «En desarrollo» en **F6 → 1 → 2** y todavía no hace nada. [Cómo va a funcionar](docs/EN-LINEA.md).

## Ajustes por defecto

Los Eventos de P2 y el agarre en el aire vienen activados. El impulso de compañero viene desactivado. Si vienes de la v0.7.0 Alpha conservas tu preferences.ini; activa los Eventos de P2 en F6 → 4 → 4.

## Fallo conocido

El empujón de un abusón todavía puede tumbar también a P1. La corrección está incluida pero falta comprobarla en partida.

# v0.7.0 Alpha

Esta es la primera versión pública de The Second Shadow. Puedes jugar en cooperativo local con dos Monos o elegir la apariencia de Six para P2, compartir cámara o dividir la pantalla y configurar los controles desde el menú en español o inglés.

También incluye teletransporte, muerte compartida y ayudas experimentales. Antes de jugar, revisa la [instalación](docs/INSTALACION.md) y las [limitaciones](docs/LIMITACIONES.md).

## Recuperación del teclado de P1

El adaptador `ln2_native_21.dll` recupera el teclado de P1 si deja de responder después de una carga. Confirmé en partida que P1 volvió a responder tras probar la corrección.

## Qué he probado

Probé teclado y mando, que los ajustes se guarden al reiniciar, el capítulo uno hasta la muerte del Cazador y el grito para llamar al compañero. También confirmé el cambio de apariencia de P2 entre Dark Six, la ropa inicial de Six y el impermeable amarillo. La campaña completa sigue pendiente.
