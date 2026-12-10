#!/usr/bin/env python3
"""Arma el ZIP público de The Second Shadow que se instala solo descomprimiendo.

Uso:
  python3 tools/empaquetar.py --ue4ss zDEV-UE4SS_v3.0.1-1161-g6eb3d9bc.zip [--salida dist]
  python3 tools/empaquetar.py --version   (solo muestra la versión y comprueba que coincide en todas partes)

La versión sale de mods/LN2LocalCoop/scripts/coop_version.lua y da nombre al ZIP:
The-Second-Shadow-v1.0.0-beta.1.zip.

El ZIP lleva una carpeta Helios con la misma estructura que el juego. Quien juega la
arrastra a la carpeta del juego (la que abre Steam con «Ver archivos locales») y listo.
Incluye UE4SS (licencia MIT, con su aviso) y nunca incluye preferences.ini, para que
actualizar no pise los ajustes de nadie.
"""
import argparse
import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
COMPAT = json.loads((RAIZ / 'docs' / 'compatibilidad.json').read_text(encoding='utf-8'))
SEMVER = re.compile(r'^\d+\.\d+\.\d+(-(alpha|beta|rc)(\.\d+)?)?(\+dev\.\d+)?$')
WIN64 = 'Helios/Binaries/Win64/'
# Solo el runtime y los ayudantes compartidos de UE4SS: sin mods de ejemplo, PDB ni documentación.
UE4SS_INCLUIR = re.compile(r'^(dwmapi\.dll|ue4ss/UE4SS\.dll|ue4ss/(Mods/shared|UE4SS_Signatures|MemberVarLayoutTemplates|VTableLayoutTemplates)/.+)$')
# Archivos que se generan en el PC de cada jugador y no se publican.
EXCLUIR = {'preferences.ini', 'achievements.ini', 'achievement_runs.ini', 'final_oculto.ini', 'animaciones.txt',
           'online-diagnostico.txt'}


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def version():
    """Versión semántica del mod (1.0.0-beta.1, 1.0.0-rc.1, 1.0.0…), leída de coop_version.lua."""
    texto = (RAIZ / 'mods/LN2LocalCoop/scripts/coop_version.lua').read_text(encoding='utf-8')
    v = re.search(r"semver='([^']+)'", texto)
    if not v or not SEMVER.match(v.group(1)):
        sys.exit('No encontré una versión válida (semver=\'X.Y.Z[-beta.N]\') en coop_version.lua')
    v = v.group(1)
    # Las demás copias de la versión tienen que decir lo mismo, o el ZIP saldría mal etiquetado.
    otras = {
        'docs/compatibilidad.json (mod_version)': COMPAT.get('mod_version'),
        'package.json (version)': json.loads((RAIZ / 'package.json').read_text(encoding='utf-8')).get('version'),
    }
    for donde, valor in otras.items():
        if valor != v:
            sys.exit('La versión de %s es %r y la de coop_version.lua es %r.' % (donde, valor, v))
    return v


def comprobar(destino, scripts):
    """Abre el ZIP terminado y confirma que trae todo lo necesario para jugar."""
    mod = WIN64 + 'ue4ss/Mods/LN2LocalCoop/scripts/'
    necesarios = [WIN64 + 'dwmapi.dll', WIN64 + 'ue4ss/UE4SS.dll', WIN64 + 'ue4ss/UE4SS-settings.ini',
                  WIN64 + 'ue4ss/Mods/mods.txt', mod + 'preferences-default.ini', 'LEEME.txt', 'README.txt']
    necesarios += [mod + f.name for f in scripts.iterdir() if f.is_file() and f.name not in EXCLUIR]
    necesarios += ['Helios/Content/Paks/~mods/' + f.name for f in (RAIZ / 'paks').iterdir() if f.suffix in ('.pak', '.sig')]
    with zipfile.ZipFile(destino) as z:
        if z.testzip() is not None:
            sys.exit('El ZIP está dañado: ' + z.testzip())
        nombres = set(z.namelist())
        faltan = [n for n in necesarios if n not in nombres]
        if faltan:
            sys.exit('Al ZIP le faltan archivos:\n  ' + '\n  '.join(faltan))
        sobran = [n for n in nombres if n.rsplit('/', 1)[-1] in EXCLUIR]
        if sobran:
            sys.exit('El ZIP trae archivos de un jugador: ' + ', '.join(sobran))
        if sha256(z.read(mod + COMPAT['native_adapter']['file'])) != COMPAT['native_adapter']['sha256']:
            sys.exit('La DLL nativa del ZIP no coincide con docs/compatibilidad.json.')
    return len(necesarios)


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--ue4ss', help='ZIP zDEV de UE4SS, sin extraer')
    p.add_argument('--salida', default=str(RAIZ / 'dist'))
    p.add_argument('--version', action='store_true', help='muestra la versión y sale')
    a = p.parse_args()
    if a.version:
        print(version())
        return
    if not a.ue4ss:
        p.error('falta --ue4ss')

    runtime = Path(a.ue4ss).read_bytes()
    if sha256(runtime) != COMPAT['archive_sha256']:
        sys.exit('El ZIP de UE4SS no es el esperado (%s).' % COMPAT['local_archive'])

    nombre = 'The-Second-Shadow-v%s.zip' % version()
    salida = Path(a.salida)
    salida.mkdir(parents=True, exist_ok=True)
    destino = salida / nombre
    vistos = set()

    with zipfile.ZipFile(destino, 'w', zipfile.ZIP_DEFLATED) as z:
        def poner(ruta, datos):
            ruta = ruta.replace('\\', '/')
            if ruta in vistos:
                sys.exit('Ruta repetida en el paquete: ' + ruta)
            vistos.add(ruta)
            z.writestr(ruta, datos)

        # 1. UE4SS
        with zipfile.ZipFile(Path(a.ue4ss)) as u:
            for info in u.infolist():
                nombre_u = info.filename.replace('\\', '/')
                if info.is_dir() or not UE4SS_INCLUIR.match(nombre_u):
                    continue
                datos = u.read(info)
                if nombre_u == 'ue4ss/UE4SS.dll' and sha256(datos) != COMPAT['runtime']['sha256']:
                    sys.exit('UE4SS.dll no coincide con la versión verificada.')
                poner(WIN64 + nombre_u, datos)
        poner(WIN64 + 'ue4ss/UE4SS-settings.ini', (RAIZ / 'configuracion/UE4SS-settings.ini').read_bytes())
        poner(WIN64 + 'ue4ss/LICENSE', (RAIZ / 'licenses/UE4SS-MIT.txt').read_bytes())
        poner(WIN64 + 'ue4ss/Mods/mods.txt', (RAIZ / 'configuracion/mods.txt').read_bytes())

        # 2. El mod
        scripts = RAIZ / 'mods/LN2LocalCoop/scripts'
        for f in sorted(scripts.iterdir()):
            if f.is_file() and f.name not in EXCLUIR:
                poner(WIN64 + 'ue4ss/Mods/LN2LocalCoop/scripts/' + f.name, f.read_bytes())
        poner(WIN64 + 'ue4ss/Mods/LN2LocalCoop/scripts/preferences-default.ini',
              (RAIZ / 'configuracion/preferences-default.ini').read_bytes())
        nativa = scripts / COMPAT['native_adapter']['file']
        if sha256(nativa.read_bytes()) != COMPAT['native_adapter']['sha256']:
            sys.exit('La DLL nativa no coincide con docs/compatibilidad.json.')

        # 3. Pak del mod (animaciones propias), en la carpeta ~mods del juego
        for f in sorted((RAIZ / 'paks').iterdir()):
            if f.suffix in ('.pak', '.sig'):
                poner('Helios/Content/Paks/~mods/' + f.name, f.read_bytes())

        # 4. Instrucciones, licencias y créditos (fuera de Helios)
        for doc in ['LEEME.txt', 'README.txt']:
            poner(doc, (RAIZ / 'tools/paquete' / doc).read_bytes())
        for f in ['LICENSE', 'CREDITOS.md', 'licenses/UE4SS-MIT.txt']:
            poner('licencias/' + Path(f).name, (RAIZ / f).read_bytes())
        for f in ['CONTROLES.md', 'LIMITACIONES.md', 'PENDIENTES.md', 'JUGAR-A-DISTANCIA.md']:
            poner('guias/' + f, (RAIZ / 'docs' / f).read_bytes())

    comprobar(destino, scripts)
    datos = destino.read_bytes()
    (salida / 'SHA256SUMS.txt').write_text('%s  %s\n' % (sha256(datos), nombre), encoding='utf-8')
    print('%s (%d archivos, %d KB)' % (destino, len(vistos), len(datos) // 1024))


if __name__ == '__main__':
    main()
