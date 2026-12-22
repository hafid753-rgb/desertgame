import bpy, numpy as np, math
from mathutils import Vector
def mesh(name,V,F,col=(.6,.5,.4,1),smooth=True):
    m=bpy.data.meshes.new(name); m.from_pydata([tuple(v) for v in V],[],F); m.update()
    o=bpy.data.objects.new(name,m); bpy.context.collection.objects.link(o)
    if smooth: m.polygons.foreach_set('use_smooth',[True]*len(m.polygons))
    o.color=col; return o
def shots(out,views,res=(560,1000)):
    sc=bpy.context.scene; sc.render.engine='BLENDER_WORKBENCH'; sc.render.resolution_x,sc.render.resolution_y=res
    sh=sc.display.shading; sh.light='STUDIO'; sh.color_type='OBJECT'; sh.show_cavity=True; sh.cavity_type='BOTH'; sh.show_shadows=False
    sc.display.render_aa='8'; sc.render.image_settings.file_format='JPEG'
    cam=bpy.data.objects.get('vc') or bpy.data.objects.new('vc',bpy.data.cameras.new('vc'))
    if cam.name not in bpy.context.collection.objects: bpy.context.collection.objects.link(cam)
    sc.camera=cam; cam.data.type='ORTHO'; fs=[]
    for i,(az,z,h) in enumerate(views):
        cam.data.ortho_scale=h; a=math.radians(az); p=Vector((math.sin(a)*4,-math.cos(a)*4,z)); cam.location=p
        cam.rotation_euler=(Vector((0,0,z))-p).to_track_quat('-Z','Y').to_euler(); f='%s_%d.jpg'%(out,i); sc.render.filepath=f; bpy.ops.render.render(write_still=True); fs.append(f)
    return fs
