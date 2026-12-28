# Primera persona en pantalla dividida (función prevista)

Idea para después de la 1.0: con la pantalla dividida activa, que cada jugador pueda ver su mitad desde los ojos de su personaje en lugar de con la cámara lateral del juego. Ya hay un **prototipo experimental solo para P2** (ver [Estado actual](#estado-actual-prototipo-experimental)); el resto del documento es el plan para llegar a la versión completa, las ideas para mejorarla y qué puede salir mal.

## Estado actual (prototipo experimental)

### Cómo se usa

1. **Multijugador → 2 → 2 o 3** (pantalla dividida lado a lado o arriba y abajo).
2. **Multijugador → 2 → 6 · Primera persona P2 (experimental)** abre el submenú:
   - **1 · Activar**: Sí / No.
   - **2 · Campo de visión**: de 60° a 120°, de 5 en 5, con Izquierda / Derecha (la tecla 2 da la vuelta). Por defecto 85°.
   - **3 · Ver brazos**: Sí / No.
3. P2 mira con la palanca derecha (o las teclas de apuntar) y avanza hacia donde mira. Las tres opciones se guardan en `preferences.ini` como `fp.on`, `fp.fov` y `fp.arms`.

Probado en partida por Daniel: el movimiento funciona bien y, ocultando el cuerpo de P2 en su vista, ya no estorba.

### Cómo funciona por dentro

- **DLL (`tools/native-build/ln2_native.c`).** `first_person(vista, x, y, z, pitch, yaw, roll, fov)` guarda una pose para la vista 0 (P1) o 1 (P2); `first_person(vista)` sin más la apaga. `apply_first_person` la escribe en la vista ya calculada por el juego (`CameraCachePrivate`, POV en `0x1a20`: posición `+0x0`, giro `+0xc`, lente `+0x18`), en el mismo gancho de cámara que usan **Llenar pantalla** y **Encuadre compartido**. Solo actúa en modo dividido (`camera_mode==2`) y se apaga sola con `shared_camera(0)`. La vista 0 ya está preparada en la DLL aunque Lua todavía no la usa.
- **`first_person.lua`.** Cada fotograma toma el hueso `skinned_c_head_bn` del Mono de P2 (si no existe, la cápsula + 40), lo suaviza, lo adelanta un poco según la mirada (6 cm; 16 cm con **Ver brazos**) y se lo pasa a la DLL con el giro que lleva la palanca derecha (140°/s horizontal, 90°/s vertical, límite ±70°). Si la cabeza salta más de 3 m (teletransporte, punto de control), la cámara salta con ella en vez de cruzar el nivel.
- **Ocultar a P2 en su vista.** `SetOwnerNoSee` no sirve: la cámara de Helios no tiene al Mono como dueño de la vista. Lo que funciona es añadir el Mono y lo que lleva enganchado (sombrero) a `HiddenActors` del controlador de P2, que solo afecta a su mitad. Si un día esa lista no se pudiera ampliar desde Lua, se oculta la cabeza con `HideBoneByName` (en las dos vistas). Con **Ver brazos** solo se ocultan los accesorios y la cámara se adelanta para dejar la cabeza detrás.
- **`main.lua`.** Después de decidir si hay pantalla dividida, llama a `camera.firstPerson:update(...)`. Solo se activa con la pantalla dividida en juego, sin escena bloqueando y sin Jugar como Six; en cualquier otro caso se apaga y vuelve la cámara normal. El giro que devuelve sustituye al de la cámara para mover a P2, y en primera persona la palanca derecha deja de apuntar la linterna. El objeto vive en `camera.firstPerson` (y `state.fp` para el menú) porque `main.lua` está en el límite de 200 variables locales: no añadas `local` nuevos al nivel superior.
- **Menú.** Página `firstPerson` en `coop_menu.lua` (vuelve a `camera` con Atrás); textos en inglés en `coop_locale.lua`.
- **Pruebas.** `npm run test:native` comprueba que la pose solo se escribe en la vista elegida y en modo dividido. `tests/main_hooks.lua` cuenta las opciones en la página de cámara.

### Qué apunta el log

- `Primera persona de P2: activada (experimental)` al entrar.
- `Primera persona: P2 oculto solo en su vista` o `brazos visibles, ocultos solo los accesorios de P2`: método de ocultado en uso. Si sale `se oculta la cabeza en las dos vistas`, la lista de ocultos no funcionó.
- `Primera persona: piezas de P2: …` (una vez): las piezas visibles del Mono. Sirve para ver si la cabeza o la capucha son una pieza aparte que se pueda ocultar sola.
- `Primera persona: no se encontró el hueso de la cabeza` si el esqueleto no es el del Mono.

### Límites conocidos

- Solo P2 y solo con Mono; con Jugar como Six no se aplica.
- Sin niebla ni desenfoque: los recortes del escenario se ven tal cual.
- Con **Ver brazos** puede verse algo de pelo o capucha al mirar hacia abajo o al correr.
- La palanca derecha no apunta la linterna mientras está activa.
- No hay transición suave al entrar o salir (escenas, muerte, teletransporte): la cámara cambia de golpe.

## Ideas para mejorarlo

Por orden de lo que más se notaría:

1. **Niebla y desenfoque** (sección de abajo). Es lo que más ayuda con los escenarios recortados.
2. **Ocultar solo la cabeza en la vista de P2.** Si el log de piezas muestra la cabeza o la capucha como pieza aparte, añadirla a `HiddenPrimitiveComponents` del controlador de P2 en lugar de ocultar todo el Mono. Si no, crear una copia del cuerpo sin cabeza solo visible para P2 (con `bOnlyOwnerSee` en una pieza que sí sea de su controlador) y ocultar la original en su vista. Así se ven brazos, manos y pies sin estorbos.
3. **La linterna sigue la mirada.** Pasar la dirección de la mirada como apuntado de la linterna (`native.faceDirection`), para que ilumine hacia donde mira P2 en vez de quedar apagada en la palanca.
4. **Transiciones suaves.** Mezclar medio segundo entre la vista del juego y la de la cabeza al entrar y salir, en lugar del cambio de golpe.
5. **Menos balanceo.** Separar el movimiento de la cabeza en dos: seguir rápido la altura (saltos, agacharse) y suavizar más el vaivén lateral al correr. Opción de **Balanceo: Normal / Suave / Ninguno**.
6. **P1 en primera persona.** La DLL ya acepta la vista 0. Falta saber si el juego mueve a P1 respecto a su cámara; si no, girar su dirección como se hace con P2. La mirada de P1 iría con el ratón o con la palanca derecha de su mando.
7. **Six.** Mismo esqueleto con otro tamaño: ajustar altura y adelanto, y comprobar que la IA de Six no gire la cabeza en contra de la mirada.
8. **Agarrarse y trepar.** En bordes, cuerdas y escaleras la cabeza gira mucho. Pasar a tercera persona cercana mientras dure el agarre, o fijar la mirada hacia la pared.
9. **Lista de tramos.** Ir anotando dónde no funciona (persecuciones, puzles de vista lateral) para forzar ahí la cámara normal con un aviso, y la distancia de niebla de cada tramo.
10. **Pequeños extras.** Una marca discreta en el centro para saber a dónde mira P2, el indicador del compañero adaptado a primera persona y una tecla rápida para alternar sin entrar al menú.

## Cómo se vería

- Nueva opción en **Multijugador → 2 · Cámara**, solo disponible con **Dividida horizontal** o **Dividida vertical**: **Primera persona: No / P1 / P2 / Los dos**. Se guarda como el resto de opciones de cámara.
- Cada jugador mira con la palanca derecha (P2 ya la usa para apuntar la linterna y mover su cámara) o con **Num 8 / 4 / 5 / 6** en teclado. Moverse adelante es hacia donde mira.
- En escenas, muertes, vuelta al punto de control, teletransporte y cruces por tele se vuelve sola a la cámara normal y luego regresa a primera persona con una transición suave.
- Si un tramo no funciona bien en primera persona, el mod lo sabe por una lista y usa ahí la cámara normal, con un aviso en pantalla.

## En qué se apoya lo que ya existe

La pantalla dividida ya tiene casi todo lo necesario:

- **Una cámara por jugador.** Cada vista tiene su propio `PlayerCameraManager` (el de P1 y el del controlador de P2). El mod ya sabe cuál es cuál y usa su orientación para mover a cada uno (`main.lua`, `movementCamera`).
- **Un punto donde retocar la imagen final.** La DLL (`tools/native-build/ln2_native.c`) ya sustituye la función que actualiza la cámara de Helios (`shared_camera`) y, después de que el juego calcule cada vista, cambia su campo de visión para **Llenar pantalla** (`apply_aspect`) y su posición para el **Encuadre compartido** (`camera_offset`). La primera persona sería lo mismo, pero escribiendo posición, rotación y campo de visión completos en esa vista.
- **Cámaras del nivel separadas por vista.** `split_camera_scan` ya guarda por separado las mezclas de cámaras del nivel para P2. En primera persona esas cámaras siguen calculándose (sirven para volver a la vista normal sin saltos), solo que su resultado se sustituye.
- **Saber cuándo no tocar la cámara.** `main.lua` ya decide cuándo quitar la pantalla dividida (escenas de la historia, muerte, aparición de P2, menú). La primera persona usaría las mismas condiciones.

## Cómo se haría

1. **Prototipo con P2.** En la DLL, una función nueva (por ejemplo `first_person(vista, activo)`) que, tras la actualización original de esa vista, coloque la cámara en la cabeza del personaje. Desde Lua se le pasa cada fotograma la posición del hueso o socket de la cabeza del Mono (`GetSocketLocation`; hay que confirmar el nombre con F8) y la rotación de la mirada. Solo P2, solo con la pantalla dividida y una tecla de prueba.
2. **Mirar y moverse.** La palanca derecha gira la mirada (con límite arriba y abajo y algo de suavizado), y el movimiento de P2 se calcula ya con la orientación de su cámara, así que debería funcionar sin cambios. Para P1 hay que comprobar si el juego mueve a Mono respecto a su cámara o respecto al nivel; si es lo segundo, el mod tendrá que girar la dirección de P1 igual que hace con P2.
3. **Que el personaje no se tape la vista.** Ocultar el cuerpo del jugador solo en su propia vista con `SetOwnerNoSee` (cada personaje pertenece a su controlador, así que el compañero lo sigue viendo en la otra mitad). Lo mismo para la bolsa o el sombrero (`coop_hats.lua`). Ajustar el plano de corte cercano para no ver por dentro de las paredes al pegarse a ellas.
4. **Estabilizar.** El hueso de la cabeza se mueve mucho con las animaciones (correr, trepar, caer). Suavizar la posición y quitar parte del balanceo para que no maree. Probar un campo de visión algo más abierto que el de la cámara lateral.
5. **Transiciones.** Entrar y salir de la primera persona mezclando durante medio segundo con la cámara que el juego calcula, y desactivarla en los mismos casos en que hoy se quita la pantalla dividida, además de al agarrarse a bordes, en el rescate de la mano y en los elevadores.
6. **Menú y opción guardada.** Añadir la opción en `coop_menu.lua`, los textos en `coop_locale.lua` y la clave en las preferencias. Explicarla en `CONTROLES.md`.
7. **Jugar como Six.** Repetir con la cabeza de Six (otro esqueleto y otra altura) y comprobar que la IA de Six no pelea con la mirada cuando la toma P2.
8. **Niebla y desenfoque para tapar los recortes.** Una niebla cercana y un desenfoque de lo lejano en la vista de primera persona, para esconder lo que hay a unos metros, donde el escenario se acaba (ver abajo).
9. **Recorrido por la campaña.** Jugar cada capítulo en primera persona y apuntar los tramos donde se rompe la ilusión o el puzle no se entiende, para la lista de tramos con cámara normal forzada.

## Niebla y desenfoque para los escenarios recortados

Para que los huecos del escenario no se noten, la vista en primera persona llevaría una niebla oscura que empieza a pocos metros y lo cubre todo a una distancia corta. Encaja con el ambiente del juego y además reduce lo que hay que dibujar.

- **Solo en la mitad de primera persona.** Una niebla normal del nivel (`ExponentialHeightFog`) afecta a las dos vistas, así que taparía también la cámara lateral del compañero. Por eso iría como efecto de posprocesado en la propia cámara de ese jugador: un material que oscurece según la profundidad de cada píxel, aplicado en los ajustes de posprocesado de esa vista desde el mismo punto de la DLL donde se coloca la cámara.
- **Distancia por zona.** En salas cerradas la niebla puede empezar más lejos; en zonas abiertas como la Ciudad Pálida, más cerca. La lista de tramos del paso 9 guardaría también la distancia de niebla de cada uno, y si en un tramo no basta, se fuerza la cámara normal.
- **La linterna sigue sirviendo.** La niebla sería oscura, así que la linterna ilumina dentro de ella y se ve un poco más lejos al apuntar, como pasa ya en las zonas a oscuras del juego.
- **Desenfoque de lo lejano.** Junto a la niebla, cada cámara desenfocaría lo que está lejos (profundidad de campo). Aquí no hace falta material propio: el motor ya trae este efecto en los ajustes de posprocesado de cada cámara (distancia de enfoque, zona de transición y cuánto se desenfoca lo lejano), así que se puede activar solo en la vista de primera persona. Lo cercano queda nítido y los bordes del escenario, borrosos antes de que la niebla los cubra del todo. Dos cosas a vigilar: que el desenfoque no tape enemigos o pistas a media distancia, y su coste con dos vistas a la vez.
- **Pendiente de comprobar.** El juego no trae un material de niebla así; habría que crearlo y cocinarlo en un `.pak` (como la escena del puente), o buscar entre los efectos del juego uno que sirva. El prototipo del primer día debería probar ya una versión sencilla para ver cuánto tapa.

## Riesgos

- **Los escenarios están hechos para verse de lado.** Muchas salas no tienen pared trasera, techo o caras completas, hay decorados planos y objetos que se ocultan según la cámara del nivel. En primera persona se verán huecos y fondos vacíos. Es el riesgo principal; la niebla cercana tapa buena parte, pero puede que haya que forzar la cámara normal en algunos tramos.
- **Puzles, persecuciones y enemigos pensados para la vista lateral.** El Cazador, los maniquíes o la persecución del tren pueden ser injugables si no se ve lo que viene de lado o por detrás.
- **Mareo.** Las animaciones de Mono balancean mucho la cabeza. Sin buen suavizado puede ser incómodo.
- **Distancias y saltos.** Calcular un salto en primera persona sin ver los pies es difícil, sobre todo en plataformas estrechas.
- **Rendimiento.** Dos vistas en primera persona ven más escenario que la cámara lateral, y en pantalla dividida ya se desactivan las consultas de oclusión (`r.AllowOcclusionQueries`) para evitar fallos de visibilidad.
- **Interfaz.** La flecha que señala al compañero fuera de cuadro, los avisos y el efecto de distancia entre jugadores están pensados para la cámara lateral y habrá que revisarlos.
- **Direcciones de memoria.** La DLL escribe en la cámara por posiciones de memoria fijas de esta versión del juego. Si el juego se actualiza, hay que volver a localizarlas, igual que con **Llenar pantalla**.

## Lo primero que haría (hecho)

Ya está hecho, sin niebla ni desenfoque todavía (ver [Estado actual](#estado-actual-prototipo-experimental)). La idea era un prototipo de un día para responder la pregunta que decide si vale la pena: cómo se ven dos o tres zonas conocidas (la Escuela, el pasillo del Hospital, una calle de la Ciudad Pálida) con la cámara en la cabeza de P2, una niebla sencilla y el desenfoque de lo lejano. Si con eso los huecos del escenario son pocos, se sigue con los pasos 2 a 9; si son muchos, la función se puede dejar como modo experimental o descartar.
