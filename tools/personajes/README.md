# Personajes de P2

Con dos Monos, P2 puede cambiar a Mono por **The Runaway Kid** (Little Nightmares) o
**Low** (Little Nightmares III) desde la columna «Personaje» de la pantalla de sombreros.
El código está en `mono_skin.lua` y `char_panel.lua`.

Los dos modelos usan el mismo esqueleto que Mono (`SKEL_Player`): mismos huesos, mismos
nombres y misma posición. Por eso el mod solo cambia la malla y copia la pose de Mono con
`SetMasterPoseComponent`, sin animaciones propias.

## Cocinar el pak

Con Unreal 4.24 instalado, en PowerShell:

```powershell
.\cocinar_personajes.ps1 -Fuente "D:\documentos\ln2\personajes-p2"
```

`-Fuente` lleva `esqueleto\SKM_Orden_0..4.fbx` (las mallas de relleno de la escena del
puente), `runaway-kid\` y `low\` con su FBX y sus texturas, con los nombres de
`unreal/personajes.json`. El script importa todo sobre `SKEL_Player`, crea los materiales,
cocina, empaqueta `Helios-WindowsNoEditor_TheSecondShadowChars.pak` en formato v3 y lo
copia a `~mods`. Copia el pak (y su `.sig`) a `paks/` del repositorio para que entre en el ZIP.

## Créditos

- "Runaway kid" (https://skfb.ly/oEAS6) by Gavin Bou - Official, CC BY 4.0.
- "Little Nightmares 3 - Low" (https://skfb.ly/pBDWB) by Drawn out Rips, CC BY-NC 4.0.
