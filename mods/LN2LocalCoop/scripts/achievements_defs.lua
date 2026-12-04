-- Logros propios de The Second Shadow.
-- Para añadir uno, copia una entrada y cambia id, textos y eventos.
--  id      : nombre único, solo letras, números y _ (se usa en achievements.ini).
--  title   : nombre visible {es=..., en=...}.
--  desc    : descripción visible {es=..., en=...}.
--  events  : eventos que suman progreso. Los del juego son 'game:<EAchievement>'
--            (por ejemplo 'game:CompleteSchool'). Los del mod: 'coop:active',
--            'coop:call' (cada llamada de P1 o P2 en cooperativo),
--            'coop:hands' (segundos de la mano), y los de achievement_runs.lua:
--            'run:no_teleport', 'run:deathless', 'run:six_fast', 'run:beam'.
--            'split:seconds' (suma segundos en pantalla dividida).
--  target  : progreso necesario (1 si se omite).
--  coop    : true si solo cuenta con el cooperativo activo.
--  six     : true si solo cuenta jugando como Six.
--  hidden  : true para ocultar nombre y descripción hasta desbloquearlo.
--  unit    : 'minutes' muestra el progreso en minutos (target en segundos).
--  unique  : true para contar cada coleccionable del juego una sola vez.
--  icon    : PNG opcional en la carpeta scripts (por ejemplo 'mi_logro.png').
--            Sin él se busca logro_<id>.png (por ejemplo logro_eco.png). Mientras
--            el logro está bloqueado se muestra logro_propio.png (icono de bloqueado),
--            que también se usa si falta el icono propio.
--            Medida recomendada: 256x256 (o 128x128), fondo oscuro opaco.
return {
 {id='dos_sombras',title={es='Dos sombras',en='Two Shadows'},
  desc={es='Ya no tienes que caminar solo. (Juega con el cooperativo local activo.)',en='You no longer have to walk alone. (Play with local co-op enabled.)'},
  events={'coop:active'},coop=true},
 {id='bosque_a_dos',title={es='El Bosque, a dos',en='Two in the Wilderness'},
  desc={es='Él solo tenía una escopeta. Ustedes eran dos. (Completa el Bosque en cooperativo.)',en='He only had one shotgun. There were two of you. (Complete the Wilderness in co-op.)'},
  events={'game:CompleteWilderness'},coop=true},
 {id='recreo_compartido',title={es='Recreo compartido',en='Shared Recess'},
  desc={es='Dos cabezas piensan mejor que una... aunque ahí dentro las cabezas se rompían fácil. (Completa la Escuela en cooperativo.)',en='Two heads are better than one... though heads broke easily in there. (Complete the School in co-op.)'},
  events={'game:CompleteSchool'},coop=true},
 {id='turno_doble',title={es='Turno doble',en='Double Shift'},
  desc={es='Uno sostiene la linterna; el otro cuenta los maniquíes que se mueven. (Completa el Hospital en cooperativo.)',en='One holds the flashlight; the other counts the mannequins that move. (Complete the Hospital in co-op.)'},
  events={'game:CompleteHospital'},coop=true},
 {id='senal_compartida',title={es='Señal compartida',en='Shared Signal'},
  desc={es='Toda la ciudad pegada a la pantalla. Ustedes, pegados el uno al otro. (Completa la Ciudad Pálida en cooperativo.)',en='The whole city glued to the screen. You two, glued to each other. (Complete the Pale City in co-op.)'},
  events={'game:CompletePaleCity'},coop=true},
 {id='hasta_el_final',title={es='Hasta el final',en='To the End, Together'},
  desc={es='Esta vez nadie suelta la mano. (Termina el juego en cooperativo.)',en='This time, nobody lets go. (Finish the game in co-op.)'},
  events={'game:GameComplete'},coop=true},
 {id='la_otra_six',title={es='Yo ya estuve en tus zapatos',en='I Have Been in Your Shoes'},
  desc={es='Conozco este camino mejor que nadie. (Completa un capítulo con P2 jugando como Six.)',en='I know this path better than anyone. (Complete a chapter with Player 2 playing as Six.)'},
  events={'game:CompleteWilderness','game:CompleteSchool','game:CompleteHospital','game:CompletePaleCity','game:GameComplete'},
  coop=true,six=true,hidden=true},
 -- No cambies su id: otros módulos lo buscan por él.
 {id='ojos_de_mas',title={es='Ojos de más',en='Extra Eyes'},
  desc={es='Ellos también te estaban mirando. (Atrapa a los 18 niños fantasma en cooperativo.)',en='They were watching you too. (Catch all 18 Glitching Remains in co-op.)'},
  events={'game:FindAllPhantomKids'},target=18,unique=true,coop=true,hidden=true},
 {id='eco',title={es='Eco',en='Echo'},
  desc={es='¿Me oyes? Aquí sigo. (Llama 10 veces en cooperativo.)',en='Can you hear me? I am still here. (Call out 10 times in co-op.)'},
  events={'coop:call'},target=10,coop=true},
 {id='cada_uno_lo_suyo',title={es='Cada uno a lo suyo',en='Split Up'},
  desc={es='Cada quien en su mitad, pero en la misma pesadilla. (Juega 30 minutos en pantalla dividida.)',en='Each in their own half, but in the same nightmare. (Play for 30 minutes in split-screen.)'},
  events={'split:seconds'},target=1800,unit='minutes',coop=true},
 {id='conexion_trascendental',title={es='Conexión trascendental',en='Transcendent Bond'},
  desc={es='Nada podría romper este vínculo. (Vayan de la mano 10 minutos en total, jugando P2 como Six.)',
   en='Nothing could break this bond. (Hold hands for 10 minutes in total, with Player 2 as Six.)'},
  events={'coop:hands'},target=600,unit='minutes',coop=true},
 {id='nada_de_interferencias',title={es='Nada de interferencias',en='No Interference'},
  desc={es='No necesitamos interferencias si estamos juntos. (Termina un capítulo en cooperativo sin usar el teletransporte.)',
   en="We don't need interference if we're together. (Finish a chapter in co-op without teleporting.)"},
  events={'run:no_teleport'},coop=true},
 {id='rayo_de_mala_luz',title={es='Rayo de mala luz',en='Ray of Bad Light'},
  desc={es='Es tan molesto... ¿por qué sigues haciéndolo? (Como Mono, alumbra a Six con la linterna 10 segundos seguidos.)',
   en='It is so annoying... why do you keep doing it? (As Mono, shine the flashlight on Six for 10 seconds straight.)'},
  events={'run:beam'},coop=true},
 {id='bueno_malo_intermedio',title={es='El bueno, el malo y el intermedio',en='The Good, the Bad and the In-Between'},
  desc={es='Hacen tan buen equipo. Son tal para cual. (Termina los 5 capítulos en cooperativo sin que muera nadie.)',
   en='Such a good team. Made for each other. (Finish all 5 chapters in co-op without anyone dying.)'},
  events={'run:deathless'},coop=true},
 {id='ella_no_espera',title={es='Ella no espera a nadie',en='She Waits for No One'},
  desc={es='¿Qué te pasa? ¿Siempre eres así de agresiva? (Desde una partida nueva y jugando P2 como Six, termina el juego en menos de 3 horas de juego.)',
   en='What is wrong with you? Are you always this aggressive? (From a new game, with Player 2 as Six, finish in under 3 hours of play.)'},
  events={'run:six_fast'},coop=true},
}
