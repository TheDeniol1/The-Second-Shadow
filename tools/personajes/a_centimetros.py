# Reexporta un FBX de personaje en centímetros, Z arriba y UnitScaleFactor 1, como las
# mallas de relleno de SKEL_Player. Con metros y el nodo Armature escalado x100, Unreal
# dejaba los huesos de la malla a 1/100 y en el juego solo se veían «palitos».
# Uso: blender --background --python a_centimetros.py -- <entrada.fbx> <salida.fbx>
import sys
import bpy
args = sys.argv[sys.argv.index('--') + 1:]
src, dst = args[0], args[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=src)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
arm.data.pose_position = 'REST'
for o in bpy.data.objects:
    o.select_set(o.type in ('ARMATURE', 'MESH'))
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
arm.name = 'Armature'
arm.data.name = 'Armature'
arm.scale = (100, 100, 100)
bpy.context.view_layer.update()
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
bpy.context.scene.unit_settings.scale_length = 0.01
for m in bpy.data.materials:
    if m.node_tree:
        for n in m.node_tree.nodes:
            if n.type == 'BSDF_PRINCIPLED':
                n.inputs['Metallic'].default_value = 0.0
bpy.ops.export_scene.fbx(filepath=dst, add_leaf_bones=False, object_types={'ARMATURE', 'MESH'},
    mesh_smooth_type='FACE', apply_unit_scale=True, apply_scale_options='FBX_SCALE_NONE',
    axis_up='Z', axis_forward='Y', bake_space_transform=True, bake_anim=False, path_mode='STRIP')
print('[a_centimetros] escrito', dst)
