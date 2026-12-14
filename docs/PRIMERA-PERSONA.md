# Primera persona en pantalla dividida (función prevista)

Idea para después de la 1.0: con la pantalla dividida activa, que cada jugador pueda ver su mitad desde los ojos de su personaje en lugar de con la cámara lateral del juego. Aún no está empezada; aquí apunto cómo la haría, en qué orden y qué puede salir mal.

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

## Lo primero que haría

Un prototipo de un día para responder la pregunta que decide si vale la pena: cómo se ven dos o tres zonas conocidas (la Escuela, el pasillo del Hospital, una calle de la Ciudad Pálida) con la cámara en la cabeza de P2, una niebla sencilla y el desenfoque de lo lejano. Si con eso los huecos del escenario son pocos, se sigue con los pasos 2 a 9; si son muchos, la función se puede dejar como modo experimental o descartar.
