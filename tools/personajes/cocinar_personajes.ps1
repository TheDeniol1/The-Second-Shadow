# The Second Shadow - cocina los personajes de P2 (The Runaway Kid, Low) y crea su pak.
# Uso (PowerShell):
#   .\cocinar_personajes.ps1 -Fuente "D:\documentos\ln2\personajes-p2"
#      [-Engine "D:\Epicgames\JUEGOS\UE_4.24"] [-Juego "D:\SteamLibrary\steamapps\common\Little Nightmares II"]
#      [-Blender "D:\Program Files\New Folder\blender.exe"]
# -Fuente tiene: esqueleto\SKM_Orden_0..4.fbx, runaway-kid\ (fbx y texturas) y low\ (fbx y texturas).
param(
  [Parameter(Mandatory=$true)][string]$Fuente,
  [string]$Engine = "D:\Epicgames\JUEGOS\UE_4.24",
  [string]$Juego = "D:\SteamLibrary\steamapps\common\Little Nightmares II",
  [string]$Blender = "D:\Program Files\New Folder\blender.exe",
  [string]$Trabajo = "$env:LOCALAPPDATA\TheSecondShadow\personajes"
)
$ErrorActionPreference = 'Stop'
$editor = Join-Path $Engine 'Engine\Binaries\Win64\UE4Editor-Cmd.exe'
$pakTool = Join-Path $Engine 'Engine\Binaries\Win64\UnrealPak.exe'
foreach ($tool in @($editor, $pakTool)) { if (-not (Test-Path $tool)) { throw "No encuentro $tool. Esta instalado Unreal 4.24?" } }
$nombre = 'Helios-WindowsNoEditor_TheSecondShadowChars'

# Proyecto limpio llamado Helios, para que las rutas cocinadas sean las del juego.
$proyecto = Join-Path $Trabajo 'Helios'
if (Test-Path $proyecto) { Remove-Item $proyecto -Recurse -Force }
New-Item -ItemType Directory -Force -Path $proyecto | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'unreal\*') $proyecto -Recurse -Force
Copy-Item $Fuente (Join-Path $proyecto 'fuente') -Recurse -Force
$uproject = Join-Path $proyecto 'Helios.uproject'
$logEditor = Join-Path $proyecto 'Saved\Logs\Helios.log'

Write-Host '1/4 Importando mallas, texturas y materiales...'
& $editor $uproject -run=pythonscript -script="$(Join-Path $proyecto 'importar_personajes.py')" -unattended -nop4 -nosplash -stdout | Tee-Object -FilePath (Join-Path $Trabajo 'importar.log')
if (-not ((Test-Path $logEditor) -and (Select-String -Path $logEditor -Pattern '\[SecondShadow\] listo' -Quiet))) { throw "La importacion fallo; revisa $logEditor" }
Select-String -Path $logEditor -Pattern '\[SecondShadow\]' | ForEach-Object { Write-Host $_.Line }

Write-Host '2/4 Cocinando para Windows...'
& $editor $uproject -run=cook -targetplatform=WindowsNoEditor -unversioned -unattended -nop4 -nosplash -stdout | Tee-Object -FilePath (Join-Path $Trabajo 'cocinar.log')
$base = Join-Path $proyecto 'Saved\Cooked\WindowsNoEditor\Helios\Content'
$cocinado = Join-Path $base 'Mods\TheSecondShadow\Personajes'
$archivos = Get-ChildItem $cocinado -File -Recurse -Include *.uasset,*.uexp,*.ubulk
if (-not $archivos) { throw "No hay archivos cocinados en $cocinado; revisa cocinar.log" }

Write-Host '3/4 Creando el pak...'
$lista = Join-Path $Trabajo 'lista.txt'
$archivos | ForEach-Object {
  $rel = $_.FullName.Substring($base.Length + 1).Replace('\', '/')
  '"{0}" "../../../Helios/Content/{1}"' -f $_.FullName, $rel
} | Set-Content -Encoding ASCII $lista
$pak8 = Join-Path $Trabajo "$nombre.v8.pak"
& $pakTool $pak8 -create="$lista"
if (-not (Test-Path $pak8)) { throw 'UnrealPak no creo el pak' }
# Los mods del juego usan el formato de pak v3.
$pak = Join-Path $Trabajo "$nombre.pak"
$python = Get-Command python -ErrorAction SilentlyContinue
if ($python) { & $python.Source (Join-Path $PSScriptRoot 'pak3b.py') $pak8 $pak }
elseif (Test-Path $Blender) { & $Blender --background --python (Join-Path $PSScriptRoot 'pak3b.py') -- $pak8 $pak }
else { throw 'Hace falta Python o Blender para convertir el pak a v3' }
if (-not (Test-Path $pak)) { throw 'No se pudo convertir el pak a v3' }

Write-Host '4/4 Instalando en el juego...'
$mods = Join-Path $Juego 'Helios\Content\Paks\~mods'
New-Item -ItemType Directory -Force -Path $mods | Out-Null
# Copia por bytes: el pak de %LOCALAPPDATA% puede quedar cifrado con EFS y Copy-Item falla en otra unidad.
function Copiar($de,$a) { [IO.File]::WriteAllBytes($a,[IO.File]::ReadAllBytes($de)) }
Copiar $pak (Join-Path $mods "$nombre.pak")
# El juego espera un .sig junto a cada pak; vale el del pak del mod.
$sig = Join-Path $mods 'Helios-WindowsNoEditor_TheSecondShadow.sig'
if (Test-Path $sig) { Copiar $sig (Join-Path $mods "$nombre.sig") }
Write-Host "Listo: $pak copiado a $mods"
