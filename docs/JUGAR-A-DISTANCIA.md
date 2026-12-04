# Jugar a distancia con Remote Play Together

> **Alternativa temporal** hasta que esté el modo en línea propio del mod.

Mientras termino el [modo en línea](EN-LINEA.md), puedes jugar con un amigo que esté en otra casa usando **Steam Remote Play Together**. Steam manda la imagen de tu partida a tu amigo y te manda de vuelta su mando o su teclado. Para el juego es como si tu amigo estuviera sentado a tu lado.

> **Sin probar todavía en partida.** Si lo pruebas, cuéntame en un [issue](https://github.com/TheDeniol1/The-Second-Shadow/issues) cómo te fue.

## Qué necesita cada uno

- **Anfitrión:** Little Nightmares II original de Steam con The Second Shadow instalado y la app gratuita que usarás como lanzador (ver abajo).
- **Invitado:** solo Steam y un mando o teclado. No necesita el juego ni el mod.

## Por qué hace falta un lanzador

Little Nightmares II no tiene Remote Play Together activado en Steam, así que Steam no deja invitar a nadie desde el juego. Lo que sí puedes hacer es abrir el juego **a través de otra app de Steam que sí lo tenga activado**. Steam cree que estás usando esa app y te deja invitar a tu amigo, aunque lo que se transmite es Little Nightmares II.

Sirve cualquier app gratuita de Steam con Remote Play Together. Por ejemplo, RetroArch.

## Pasos

1. Instala en Steam la app que vas a usar como lanzador.
2. Busca la ruta del juego: en Steam, clic derecho en **Little Nightmares II → Administrar → Ver archivos locales**. El ejecutable es `Helios\Binaries\Win64\Little Nightmares II.exe` dentro de esa carpeta.
3. En la biblioteca de Steam, clic derecho en la app lanzadora → **Propiedades → General → Opciones de lanzamiento**. Escribe la ruta completa del juego entre comillas, seguida de `%command%`:
   ```
   "D:\SteamLibrary\steamapps\common\Little Nightmares II\Helios\Binaries\Win64\Little Nightmares II.exe" %command%
   ```
4. Inicia la app lanzadora desde Steam. En lugar de la app se abre Little Nightmares II con el mod.
5. Abre la interfaz de Steam con **Shift + Tab**, ve a tus amigos y elige **Remote Play Together** con tu amigo. Cuando acepte, ya ve tu partida.
6. Pulsa **F7** (o **Multijugador → 1 → 1**) para activar a P2.
7. Elige los controles en **Multijugador → 7**:
   - Si tú juegas con teclado y tu amigo con mando: **2 · Mando para P2**.
   - Si los dos usan mando: **3 · Dos mandos**. Conecta tu mando antes de que entre tu amigo para que el tuyo sea el primero.
   - Si tu amigo usa teclado, usa las teclas de P2 (**I J K L**, etc.). En la ventana de Remote Play Together tienes que permitirle usar el teclado.

Cuando termines, borra el texto de **Opciones de lanzamiento** para que la app lanzadora vuelva a abrirse normal.

## Si algo falla

- **Tu amigo no puede mover a P2:** en Remote Play Together, comprueba que su mando o su teclado tengan permiso. Luego vuelve a elegir el modo en **Multijugador → 7**.
- **Los dos mueven al mismo personaje:** en **Multijugador → 7** asigna el mando de tu amigo a P2.
- **Al iniciar la app lanzadora se abre Little Nightmares II por su cuenta y no puedes invitar:** crea junto a `Little Nightmares II.exe` un archivo `steam_appid.txt` que solo diga `860510` y vuelve a intentarlo.
- **Se ve lento o con cortes:** baja la resolución del juego. En Steam → Configuración → Remote Play puedes ajustar la calidad de la transmisión.
- Los mandos de PlayStation funcionan si Steam Input los presenta como mando de Xbox, que es lo normal con Remote Play Together.
