# Créditos

## The Second Shadow

Soy **TheDalex**, autor de The Second Shadow. Este es mi proyecto para adaptar el cooperativo local a Little Nightmares II.

Usé herramientas de inteligencia artificial como apoyo durante la elaboración de este mod.

## Base de pantalla dividida

Quiero agradecer a los autores de **SplitScreenMod**, distribuido con **UE4SS**, por la base de pantalla dividida con la que empecé este proyecto. A partir de ella trabajé en la adaptación para Little Nightmares II.

Si ya tienes SplitScreenMod instalado, déjalo desactivado cuando uses The Second Shadow: el mod gestiona su propia pantalla dividida.

- [Código original de SplitScreenMod](https://github.com/UE4SS-RE/RE-UE4SS/blob/7cb23a0d07c96015066d3c4334c623195bde8b2a/assets/Mods/SplitScreenMod/Scripts/main.lua).
- [Historial de contribuciones al archivo](https://github.com/UE4SS-RE/RE-UE4SS/commits/main/assets/Mods/SplitScreenMod/Scripts/main.lua).
- **Narknon y colaboradores de UE4SS** — mantenimiento y contribuciones al proyecto de origen. Se conserva su [aviso de licencia MIT](licenses/UE4SS-MIT.txt).

## Dependencias y herramientas

- [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS): plataforma que permite ejecutar el mod y biblioteca UEHelpers. Licencia MIT. El ZIP para jugar incluye el runtime de UE4SS (`dwmapi.dll`, `UE4SS.dll` y sus archivos de firmas y plantillas) sin cambios, con su [aviso de licencia](licenses/UE4SS-MIT.txt).
- [Fengari](https://github.com/fengari-lua/fengari): pruebas automatizadas de Lua. Copyright de Benoit Giannangeli, Daurnimator y Lua.org/PUC-Rio, según el [aviso MIT original](licenses/Fengari-MIT.txt). Dependencia de desarrollo; no forma parte del ZIP para jugar.
- [Tiny C Compiler](https://bellard.org/tcc/): herramienta de compilación del adaptador nativo. No se distribuye el compilador en este proyecto.

## Sonido

- **Latido de separación** (`latido.wav`): "Heartbeat 01", efecto de sonido de **BRVHRTZ** en [Pixabay](https://pixabay.com/), bajo la [Licencia de contenido de Pixabay](https://pixabay.com/service/license-summary/). Convertido a mono y recortado para repetirse en bucle. Esta licencia no es MIT: el audio se incluye solo como parte del mod y no puede redistribuirse por separado.

## Modelos de personajes

Personajes de P2 en `Helios-WindowsNoEditor_TheSecondShadowChars.pak`. Se reexportaron sobre el esqueleto de Mono, con materiales nuevos, y se cocinaron para Unreal 4.24.

- **The Runaway Kid**: "[Runaway kid](https://skfb.ly/oEAS6)" de **Gavin Bou - Official**, bajo [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/).
- **Low**: "[Little Nightmares 3 - Low](https://skfb.ly/pBDWB)" de **Drawn out Rips**, bajo [CC BY-NC 4.0](http://creativecommons.org/licenses/by-nc/4.0/). Uso no comercial: el mod es gratuito.

Los personajes pertenecen a Little Nightmares y Little Nightmares III (Tarsier Studios, Supermassive Games y Bandai Namco Entertainment). Estas licencias cubren el trabajo de quien publicó cada modelo, no los derechos sobre los personajes.

## Juego original

**Little Nightmares II**, desarrollado por **Tarsier Studios** y publicado por **Bandai Namco Entertainment**. Los personajes, nombres, marcas y recursos del juego pertenecen a sus respectivos titulares. [Página oficial del juego](https://en.bandainamcoent.eu/little-nightmares/little-nightmares-ii).

The Second Shadow es un proyecto de fans no oficial, sin afiliación ni respaldo de sus titulares. No incluye el juego ni sus recursos; los únicos modelos de personajes que trae son los de la sección anterior.

## Alcance de la licencia

Publico el código propio y la documentación de The Second Shadow bajo [MIT](LICENSE), copyright 2026 TheDalex. Los componentes de terceros, incluido el audio de `latido.wav`, conservan sus propios avisos y licencias. Esta licencia no concede derechos sobre Little Nightmares II, sus recursos ni sus marcas.
