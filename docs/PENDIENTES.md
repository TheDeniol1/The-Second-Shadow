# Fallos pendientes

Aquí apunto los fallos que conozco y todavía no he resuelto, para que sepas qué esperar y no hace falta que me los reportes otra vez. Si encuentras uno que no está en la lista, [abre un issue](https://github.com/TheDeniol1/The-Second-Shadow/issues/new/choose) y lo añado.

| Dónde | Qué pasa | Estado |
| --- | --- | --- |
| Escuela | El empujón de un abusón tumba también a P1 aunque el abusón empuje a P2. | Corrección incluida, falta comprobarla en partida |
| Escuela | El objeto que se balancea en las escaleras no está adaptado para P2. | Pendiente |
| Trampa de la jaula | La trampa puede asignarse al jugador equivocado al cruzar la cuerda después de cargar la zona. | Corrección incluida, falta comprobarla en partida |
| Puntos de control | Si el mod no encuentra la animación de despertar, P2 aparece de pie junto a P1 en lugar de sentado. | Pendiente de localizar dónde ocurre |
| Pantalla dividida | Algunos cruces entre planos o recargas con los jugadores en tramos distintos no están revisados. | En pruebas |
| Mandos | Jugar con dos mandos a la vez solo está probado en simulación. | Falta probar con dos mandos físicos |
| Campaña | Puzles, persecuciones y escenas del Hospital, la Ciudad Pálida y la Torre pueden bloquear el progreso o dejar a P2 quieto. | En pruebas |
| Jugar como Six | Six no se agacha salvo cuando Mono le da la mano (y entonces la ve el Cazador). | Reportado de nuevo en la 0.9; la Beta 1 registra el motivo, en investigación |
| Jugar como Six | Algunas escaleras y superficies para trepar no funcionan con Six. | Ayuda automática incluida (la IA de Six la lleva hasta P1); falta comprobarla y hacer la lista por capítulo |
| Jugar como Six | Six se queda mirando hacia abajo a un lado cuando P2 la controla. | Corrección incluida, falta comprobarla en partida |
| Jugar como Six | Six no puede morir: si cae por un precipicio, puede quedarse fuera del nivel. El juego tiene un gestor que la devuelve cuando se sale de los límites, pero el mod lo apaga mientras P2 la controla. Opciones: dejar ese gestor encendido o llevarla junto a P1 si cae muy por debajo. | Observación, sin probar |
| Escuela | El rendimiento baja mucho en la zona de los pupitres apilados cuando P2 juega como Mono. | Causa confirmada (Eventos de P2). Corrección incluida, falta comprobarla en partida |
| Cámara | La cámara se queda atrás cuando un jugador reaparece o Six sale del cuadro. | Reportado, en investigación |
| Bosque | Fallo visual al principio, cuando Six ayuda a Mono a subir. | Reportado, falta una captura |
| Jugar como Six | Al interactuar con objetos de la historia, la animación la hace Mono en lugar de Six, o Mono la repite. | Reportado, en investigación |
| Jugar como Six | Al pausar, abrir el menú o cambiar de ventana, a veces Mono se queda quieto y el menú no se abre. | Reportado, en investigación |
| Armas | Las armas duplicadas no aparecieron al empezar una partida nueva con dos Monos, y la copia no se podía usar. | Reportado, en investigación |
| Controles | Si P2 mantiene pulsado saltar, la animación del salto se queda atascada; hay que pulsarlo de nuevo. | Reportado, en investigación |
| Controles | A veces un jugador deja de poder moverse hasta reiniciar el juego. | Red de seguridad incluida para P1 y para Six (P2); falta confirmarlas en partida |

## Funciones previstas

- **Modo en línea.** No entra en la 1.0; llegará en la 1.1. [Cómo va a funcionar](EN-LINEA.md).
- **Audio independiente** para cada vista en pantalla dividida.
