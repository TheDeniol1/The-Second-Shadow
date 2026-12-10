# -*- coding: utf-8 -*-
# The Second Shadow - importa los personajes de P2 (The Runaway Kid, Low) en el
# proyecto Helios (UE 4.24), con sus texturas y materiales, sobre SKEL_Player.
#   UE4Editor-Cmd.exe Helios.uproject -run=pythonscript -script="<ruta>\importar_personajes.py"
# Lee personajes.json; los archivos van en la carpeta fuente\ junto a este archivo.
# Unreal 4.24 usa Python 2.7: nada de f-strings ni open(encoding=...).
import io
import json
import os
import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG = json.load(io.open(os.path.join(HERE, 'personajes.json'), encoding='utf-8'))
SRC = os.path.join(HERE, 'fuente')
tools = unreal.AssetToolsHelpers.get_asset_tools()
assets = unreal.EditorAssetLibrary
MEL = unreal.MaterialEditingLibrary
DEST = CONFIG['destino']


def log(text):
    unreal.log('[SecondShadow] ' + text)


def run(filename, folder, name, options=None):
    if not os.path.exists(filename):
        raise RuntimeError('falta ' + filename)
    task = unreal.AssetImportTask()
    task.filename = filename
    task.destination_path = folder
    task.destination_name = name
    task.automated = True
    task.replace_existing = True
    task.save = True
    if options is not None:
        task.options = options
    tools.import_asset_tasks([task])
    asset = unreal.load_asset(folder + '/' + name)
    if not asset:
        raise RuntimeError('no se importo ' + filename)
    return asset


def mesh_options(skeleton):
    ui = unreal.FbxImportUI()
    ui.import_mesh = True
    ui.import_as_skeletal = True
    ui.import_animations = False
    ui.import_materials = False
    ui.import_textures = False
    ui.create_physics_asset = False
    ui.mesh_type_to_import = unreal.FBXImportType.FBXIT_SKELETAL_MESH
    if skeleton:
        ui.skeleton = skeleton
    data = ui.skeletal_mesh_import_data
    data.set_editor_property('import_morph_targets', False)
    data.set_editor_property('update_skeleton_reference_pose', False)
    return ui


def build_skeleton():
    """SKEL_Player con los huesos en el orden del juego (ver personajes.json)."""
    target = CONFIG['esqueleto']
    folder = target.rsplit('/', 1)[0]
    skeleton = None
    for fbx in CONFIG['mallas_esqueleto']:
        name = 'MOD_' + os.path.splitext(fbx)[0]
        mesh = run(os.path.join(SRC, 'esqueleto', fbx), folder, name, mesh_options(skeleton))
        if skeleton is None:
            made = mesh.get_editor_property('skeleton')
            assets.rename_asset(made.get_path_name().split('.')[0], target)
            skeleton = unreal.load_asset(target)
        elif mesh.get_editor_property('skeleton') != skeleton:
            raise RuntimeError(fbx + ' no se unio a ' + target)
    log('esqueleto listo: ' + target)
    return skeleton


def texture(path, name, normal):
    tex = run(os.path.join(SRC, path), DEST + '/Texturas', name)
    if normal:
        tex.set_editor_property('srgb', False)
        tex.set_editor_property('compression_settings', unreal.TextureCompressionSettings.TC_NORMALMAP)
    tex.set_editor_property('max_texture_size', 2048)
    assets.save_loaded_asset(tex)
    return tex


def material(spec):
    name = spec['nombre']
    path = DEST + '/Materiales/' + name
    if assets.does_asset_exist(path):
        assets.delete_asset(path)
    mat = tools.create_asset(name, DEST + '/Materiales', unreal.Material, unreal.MaterialFactoryNew())
    mat.set_editor_property('used_with_skeletal_mesh', True)
    color = texture(spec['color'], spec.get('textura') or ('T_' + name[2:] + '_BC'), False)
    sample = MEL.create_material_expression(mat, unreal.MaterialExpressionTextureSample, -420, -120)
    sample.set_editor_property('texture', color)
    MEL.connect_material_property(sample, 'RGB', unreal.MaterialProperty.MP_BASE_COLOR)
    if spec.get('mascara'):
        mat.set_editor_property('blend_mode', unreal.BlendMode.BLEND_MASKED)
        MEL.connect_material_property(sample, 'A', unreal.MaterialProperty.MP_OPACITY_MASK)
    if spec.get('normal'):
        ntex = texture(spec['normal'], 'T_' + name[2:] + '_N', True)
        nsample = MEL.create_material_expression(mat, unreal.MaterialExpressionTextureSample, -420, 200)
        nsample.set_editor_property('sampler_type', unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL)
        nsample.set_editor_property('texture', ntex)
        MEL.connect_material_property(nsample, 'RGB', unreal.MaterialProperty.MP_NORMAL)
    rough = MEL.create_material_expression(mat, unreal.MaterialExpressionConstant, -200, 80)
    rough.set_editor_property('r', 0.85)
    MEL.connect_material_property(rough, '', unreal.MaterialProperty.MP_ROUGHNESS)
    if spec.get('dos_caras'):
        mat.set_editor_property('two_sided', True)
    MEL.recompile_material(mat)
    assets.save_loaded_asset(mat)
    return mat


skeleton = build_skeleton()
for character in CONFIG['personajes']:
    mesh = run(os.path.join(SRC, character['fbx']), DEST, character['malla'], mesh_options(skeleton))
    if mesh.get_editor_property('skeleton') != skeleton:
        raise RuntimeError(character['malla'] + ' no se unio a SKEL_Player')
    # get_editor_property devuelve copias de las ranuras: se arma una lista nueva con
    # cada ranura ya cambiada y se asigna entera (si no, la malla queda sin materiales).
    done = []
    slots = []
    for slot in mesh.get_editor_property('materials'):
        key = str(slot.get_editor_property('material_slot_name'))
        spec = character['materiales'].get(key)
        if not spec:
            raise RuntimeError('%s: ranura sin material en personajes.json: %s' % (character['malla'], key))
        slot.set_editor_property('material_interface', material(spec))
        slots.append(slot)
        done.append(key)
    mesh.set_editor_property('materials', slots)
    for slot in mesh.get_editor_property('materials'):
        if not slot.get_editor_property('material_interface'):
            raise RuntimeError('%s: la ranura %s quedo sin material' % (character['malla'], slot.get_editor_property('material_slot_name')))
    assets.save_loaded_asset(mesh)
    log('%s: materiales %s' % (character['malla'], ', '.join(done)))

assets.save_directory('/Game', only_if_is_dirty=False, recursive=True)
log('listo')
