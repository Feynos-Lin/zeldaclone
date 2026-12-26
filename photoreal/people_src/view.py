import bpy, math, numpy as np, cv2
def stage(samples=20):
    sc=bpy.context.scene; w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; b=w.node_tree.nodes['Background']; b.inputs[0].default_value=(.55,.6,.7,1); b.inputs[1].default_value=.55
    for loc,e,s,c in (((-2.2,-3,3.2),190,1.2,(1,.93,.84)),((2.6,1.6,2.6),120,1.,(.8,.88,1)),((2.5,-3,1.4),45,2.,(1,1,1))):
        l=bpy.data.lights.new('k','AREA'); l.energy=e; l.size=s; l.color=c; o=bpy.data.objects.new('k',l); o.location=loc; from mathutils import Vector; o.rotation_euler=(Vector((0,0,1.1))-Vector(loc)).to_track_quat('-Z','Y').to_euler(); sc.collection.objects.link(o)
    c=bpy.data.cameras.new('c'); o=bpy.data.objects.new('c',c); sc.collection.objects.link(o); sc.camera=o; sc.render.engine='CYCLES'; sc.cycles.samples=samples; sc.cycles.use_denoising=True; sc.view_settings.view_transform='AgX'; sc.view_settings.look='AgX - Medium High Contrast'
def shot(path,az,h,dist,look,fov,rx,ry):
    from mathutils import Vector
    sc=bpy.context.scene; o=sc.camera; o.data.angle=math.radians(fov); o.data.clip_start=.01; o.location=(dist*math.sin(az),-dist*math.cos(az),h); o.rotation_euler=(Vector(look)-o.location).to_track_quat('-Z','Y').to_euler(); sc.render.resolution_x=rx; sc.render.resolution_y=ry; sc.render.filepath=path; bpy.ops.render.render(write_still=True); return cv2.imread(path)
def mat(name,col,rough=.8,metal=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(*col,1); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal; return m
