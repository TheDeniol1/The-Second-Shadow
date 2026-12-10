# Gira los huesos de reposo de un personaje para que tengan la misma orientación que
# los de Mono (SKEL_Player) sin mover la malla. Con SetMasterPoseComponent el juego copia
# las rotaciones de los huesos de Mono: si el reposo del personaje está orientado de otra
# forma (The Runaway Kid de LN1), la malla se retuerce alrededor de cada hueso.
# Se cambia el reposo en modo edición: los vértices y los pesos no se tocan.
# Después hay que pasarlo por a_centimetros.py.
# Uso: blender --background --python reorientar.py -- <personaje.fbx> <salida.fbx> <SKM_Orden_0.fbx> [... SKM_Orden_4.fbx]
import sys, math
import bpy
args = sys.argv[sys.argv.index('--') + 1:]
src, dst, refs = args[0], args[1], args[2:]

bpy.ops.wm.read_factory_settings(use_empty=True)
target = {}
for ref in refs:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=ref)
    new = [o for o in bpy.data.objects if o not in before]
    ref_arm = [o for o in new if o.type == 'ARMATURE'][0]
    for b in ref_arm.data.bones:
        target.setdefault(b.name, (ref_arm.matrix_world @ b.matrix_local).copy())
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)

bpy.ops.import_scene.fbx(filepath=src)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
inv = arm.matrix_world.inverted()
for eb in arm.data.edit_bones:
    eb.use_connect = False
for eb in arm.data.edit_bones:
    if eb.name in target:
        m = (inv @ target[eb.name]).to_3x3().normalized().to_4x4()
        m.translation = eb.head.copy()
        eb.matrix = m
bpy.ops.object.mode_set(mode='OBJECT')

worst = 0
for b in arm.data.bones:
    if b.name in target:
        a = math.degrees((arm.matrix_world @ b.matrix_local).to_quaternion().rotation_difference(target[b.name].to_quaternion()).angle)
        worst = max(worst, min(a, 360 - a))
print('[reorientar] diferencia maxima %.3f grados' % worst)
bpy.ops.export_scene.fbx(filepath=dst, add_leaf_bones=False, object_types={'ARMATURE', 'MESH'},
    mesh_smooth_type='FACE', bake_anim=False, path_mode='STRIP')
print('[reorientar] escrito', dst)
