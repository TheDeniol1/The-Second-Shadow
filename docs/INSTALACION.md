# Instalación — v0.9.0 Alpha

Aquí te explico cómo instalar el mod en Little Nightmares II **original de Steam, para Windows x64**. UE4SS ya viene dentro del ZIP, así que solo tienes que descomprimir.

Esta versión está preparada para la edición original. Todavía no he comprobado Enhanced Edition ni otras ediciones.

## Instalar o actualizar

1. Cierra Little Nightmares II.
2. Baja **`The-Second-Shadow-v0.9.0-alpha.zip`** de los archivos adjuntos de la [release](https://github.com/TheDeniol1/The-Second-Shadow/releases), no el ZIP **Source code**.
3. En Steam, haz clic derecho en **Little Nightmares II → Administrar → Ver archivos locales**. Se abre la carpeta del juego, la que tiene **Engine** y **Helios**.
4. Abre el ZIP y arrastra la carpeta **Helios** a esa ventana. Si Windows pregunta, elige **Reemplazar los archivos en el destino**.
5. Abre el juego desde Steam como siempre.

El ZIP no trae `preferences.ini`, así que al actualizar se conservan tus ajustes. La primera vez el mod usa los valores de `preferences-default.ini`: Eventos de P2 y agarre en el aire activados, impulso de compañero desactivado.

## Empezar

En el menú principal y en el de pausa aparece el botón **Multijugador**. Ahí está todo lo que antes estaba en F6. El cooperativo ya viene encendido, así que P2 sale contigo desde la introducción de una partida nueva. Si quieres jugar solo, apágalo en **Multijugador → 1 → 1** (o con **F7**); el mod recuerda tu elección. Si quieres jugar como Six, que es lo que te recomiendo, actívalo en **Multijugador → 4 → 5** desde el menú principal, antes de cargar la partida. Consulta la [guía de controles](CONTROLES.md).

## Si ya tienes otros mods

El ZIP trae su propio UE4SS y su propia lista de mods (`ue4ss/Mods/mods.txt`), con solo LN2LocalCoop activado. Antes de instalar, quita otros mods de cooperativo o de pantalla dividida que estén en `Helios\Binaries\Win64`, por ejemplo otro `dwmapi.dll`, un `xinput1_3.dll` o la carpeta `ue4ss` de otro mod. Si usabas SplitScreenMod, déjalo desactivado: The Second Shadow tiene su propia pantalla dividida.

Si vienes de la v0.8.1, la v0.8.0 o la v0.7.0 instalada con `Instalar.ps1`, basta con arrastrar la carpeta Helios encima. Tu `preferences.ini` se queda como está.

### Instalación limpia (si vienes de la v0.7.0 o algo falla)

Si instalaste UE4SS a mano en algún momento, pueden quedar archivos sueltos que el ZIP no reemplaza y que hacen que el mod funcione a medias. Con el juego cerrado:

1. Guarda una copia de `Helios\Binaries\Win64\ue4ss\Mods\LN2LocalCoop\scripts\preferences.ini` (tus ajustes).
2. En `Helios\Binaries\Win64`, borra `dwmapi.dll`, la carpeta `ue4ss` y, si existen, `UE4SS.dll`, `UE4SS-settings.ini`, `xinput1_3.dll` y la carpeta `Mods`.
3. Arrastra otra vez la carpeta **Helios** del ZIP y vuelve a poner tu `preferences.ini` en su sitio.

La primera línea de `UE4SS.log` con LN2LocalCoop dice la versión instalada: así compruebas que ya no es la anterior.

## Diagnóstico

Revisa `Helios\Binaries\Win64\ue4ss\UE4SS.log` buscando LN2LocalCoop, «Adaptador nativo cargado» y «Menú del juego». Si me reportas un fallo, dime el capítulo, checkpoint, controles y cámara que usabas, junto con los pasos para repetirlo. Elimina rutas personales del registro antes de compartirlo.

## Desinstalar

Con el juego cerrado, borra `dwmapi.dll` y la carpeta `ue4ss` de `Helios\Binaries\Win64`, y los dos archivos `Helios-WindowsNoEditor_TheSecondShadow` de `Helios\Content\Paks\~mods`. Si tienes otros mods de UE4SS, borra solo `ue4ss\Mods\LN2LocalCoop` y quita su línea de `mods.txt`.
