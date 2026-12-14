# Fallos pendientes

Aquí apunto los fallos que conozco y todavía no he resuelto, para que sepas qué esperar y no hace falta que me los reportes otra vez. Si encuentras uno que no está en la lista, [abre un issue](https://github.com/TheDeniol1/The-Second-Shadow/issues/new/choose) y lo añado.

| Dónde | Qué pasa | Estado |
| --- | --- | --- |
| Escuela y Hospital | Los elevadores no esperan a que suba el otro jugador. En la Escuela, en el que se desbloquea con la llave de encima del mueble, P1 subió y dejó atrás a P2. En el Hospital, con Jugar como Six, los de los rayos X y el incinerador no arrancan si Six sube primero, y a veces tampoco si suben a la vez: probablemente esperan a que la IA de Six cumpla su orden de entrar. Para salir: P2 se aleja un poco del ascensor, entra P1, Six pasa a secuencia de juego y la IA la mete; entonces arranca. | Urgencia alta |
| Escuela | En la llave sobre el mueble, si P2 sigue agarrado al mueble cuando se cae, P2 acaba en un sitio desconocido. Se sale con el teletransporte o esperando a que vuelva solo junto a P1 (unos 8 s). | Leve, pendiente |
| Jugar como Six | En el callejón del final de la Escuela (600 BackAlleyWallClimb), la trampilla cooperativa (`PP_PullOpenVentCo-op2`) tiene un asa para cada uno. Si Six agarra la misma asa que P1 (`GrabHelper_Handle_L`), al abrirse Six se queda sin saltar ni agacharse (sí se mueve y agarra): el asa solo libera a P1 y a Six no se le quita la restricción de tirar. Se sale volviendo al punto de control. Idea: quitar esa restricción a Six al terminar el agarre o la escena (falta un F8 en ese estado para ver su nombre). | **Grave** |
| Jugar como Six | En el Hospital, si Six recoge la linterna del suelo, la lleva encendida y no la puede apagar. Cuando hace una animación de la historia (por ejemplo, taparse los oídos con la tele), se apaga y ya no se puede volver a encender: Six la lleva como objeto en la mano, no en el inventario, así que el botón de linterna no le sirve. Idea: impedir que Six la recoja o que el botón de P2 la encienda y apague. | Urgencia baja |
| Jugar como Six | El televisor colgado que se balancea en la escalera abandonada de la Escuela no reacciona a Six. Lo tiene que empujar P1. Con Mono P2 ya funciona. | Pendiente |
| Jugar como Six | En el pasillo que se derrumba de la Ciudad Pálida (tras la puerta doble), si la IA llevaba a Six durante la escena, P2 reaparecía donde cayó Six, moría y se volvía al punto de control una y otra vez. Para salir: tomar el control de Six y adelantarse hasta donde cae P1. | Corrección incluida, falta comprobarla en partida |
| Jugar como Six | Al final de la Ciudad Pálida, si P2 sigue moviéndose cuando la tele hipnotiza a Six, la red de seguridad le devolvía el control y el secuestro de Six no ocurría: Six cruzaba la tele por su cuenta y Mono quedaba invisible. Para salir: volver al punto de control y soltar los controles de P2 durante la escena. | Corrección incluida, falta comprobarla en partida |
| Ciudad Pálida | En la tele del final (la que absorbe a quien la sintoniza y lo deja caer lejos), si la sintoniza P2 la cámara de la escena sigue a P1 aunque quien sale por la tele es P2. Al terminar, P1 aparece junto a P2 (antes se quedaba atrás e invisible; ya corregido). | Leve, cosmético |
| Ciudad Pálida | Con P2 como Mono, el combate con el Hombre Delgado no cuenta con P2: se mueve libre y, si se adelanta hacia la Torre de la Señal, el combate se salta y se pasa al último capítulo. | **Grave** |
| Ciudad Pálida | Con P2 como Mono, la ventana por la que se sale justo antes de la persecución del tren solo funciona para P1. P2 se queda atrás y, si intenta salir por la ventana, muere por la caída. Para salir: teletransporte. | **Grave** |
| Ciudad Pálida | En la persecución del tren, al volver al punto de control P2 tarda en aparecer si P1 echa a correr, y luego aparece en sitios incómodos. Cuando el tren se separa, si P2 se queda en la parte de atrás, se queda fuera. | Urgencia media |
| Ciudad Pálida | Con P2 como Mono, en teles concretas (por ejemplo la que hay que tumbar y que al entrar lanza una escena) P2 se queda fuera, y si entra primero se rompe el cruce. | Urgencia media |
| Ciudad Pálida | En los cruces por tele la cámara tiembla mucho en vertical. | Urgencia media |
| Trampa de la jaula | La trampa puede asignarse al jugador equivocado al cruzar la cuerda después de cargar la zona. | Corrección incluida, falta comprobarla en partida |
| Puntos de control | Si el mod no encuentra la animación de despertar, P2 aparece de pie junto a P1 en lugar de sentado. | Pendiente de localizar dónde ocurre |
| Pantalla dividida | Algunos cruces entre planos o recargas con los jugadores en tramos distintos no están revisados. | En pruebas |
| Mandos | Jugar con dos mandos a la vez solo está probado en simulación. | Falta probar con dos mandos físicos |
| Campaña | Puzles, persecuciones y escenas del Hospital, la Ciudad Pálida y la Torre pueden bloquear el progreso o dejar a P2 quieto. | En pruebas |
| Jugar como Six | Six no se agacha salvo cuando Mono le da la mano (y entonces la ve el Cazador). | Reportado de nuevo en la 0.9; la Beta 1 registra el motivo, en investigación |
| Jugar como Six | Algunas escaleras y superficies para trepar no funcionan con Six. | Ayuda automática incluida (la IA de Six la lleva hasta P1); falta comprobarla y hacer la lista por capítulo. En el Hospital (zona del doctor) la ayuda se agotó 6 veces seguidas sin subir a Six; se salió con el teletransporte |
| Jugar como Six | Six se queda mirando hacia abajo a un lado cuando P2 la controla. | Corrección incluida, falta comprobarla en partida |
| Escuela | La cabeza de abusón no se duplica para P2 al recogerla: solo P1 la lleva. Si mueres y vuelves a un punto de control donde ya la tenías, P2 sí aparece con la suya puesta. | Urgencia media: revisar antes de publicar |
| Cámara | La cámara se queda atrás cuando un jugador reaparece o Six sale del cuadro. | Reportado, en investigación |
| Jugar como Six | Al interactuar con objetos de la historia, la animación la hace Mono en lugar de Six, o Mono la repite. | Urgencia media: revisar antes de publicar. Esperando capturas del usuario que lo reportó |
| Jugar como Six | Al pausar, abrir el menú o cambiar de ventana, a veces Mono se queda quieto y el menú no se abre. | Reportado, en investigación |
| Armas | Las armas duplicadas no aparecieron al empezar una partida nueva con dos Monos, y la copia no se podía usar. | Aparecen bien en partida nueva (comprobado). Que la copia no se pueda usar: urgencia media, revisar antes de publicar; esperando capturas del usuario que lo reportó |
| Controles | A veces un jugador deja de poder moverse hasta reiniciar el juego. | Red de seguridad incluida para P1 y para Six (P2); falta confirmarlas en partida |

## Funciones previstas

- **Modo en línea.** No entra en la 1.0; llegará en la 1.1. [Cómo va a funcionar](EN-LINEA.md).
- **Six puede morir** (opción del menú, después de la Beta 1). Con Jugar como Six, los enemigos podrían atrapar a Six igual que a Mono, empezando por los maniquíes del Hospital. Haría falta detectar el golpe y reiniciar a los dos en el punto de control, buscar una muerte que se vea bien en Six (el juego no trae animaciones de muerte para ella), meter a Six entre los objetivos de los enemigos que hoy la ignoran y decidir a qué enemigos se aplica.
- **Cruzar las teles de la mano** (idea de pulido). Quien llega primero a una tele se para delante, se gira y ofrece la mano; cuando el otro la toma, los dos cruzan juntos con una animación compartida. Hoy el compañero solo aparece junto a quien cruzó.
- **Teletransporte propio de Dark Six.** Cuando P2 juega como Dark Six y usa el teletransporte, se verá una animación distinta del efecto de televisor que se usa normalmente.
- **Audio independiente** para cada vista en pantalla dividida.
