#!/usr/bin/env python3
"""The game for the iPhone, as an Xcode project.

  python3 tools/phone/build.py copy      the files the shooter needs -> build/phone (a Godot project of its own)
  python3 tools/phone/build.py import    textures into the phone's format, and everything else
  python3 tools/phone/build.py bake      clips pressed, far shapes (tools/phone/press.gd, tools/ruins/far.gd)
  python3 tools/phone/build.py export    build/ios/*.xcodeproj

The project here stays as it is: what differs on the phone is written into the
copy. The copy holds AGLS's clips and the people, so it is never committed
(build/ is ignored).
"""
import os, re, shutil, subprocess, sys, glob, json

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, 'build', 'phone')
IOS = os.path.join(ROOT, 'build', 'ios')
NAME = 'Saragiphone'                       # (his name for it, 26 December)
GODOT = os.environ.get('GODOT', '/opt/godot/Godot_v4.7.2-stable_linux.x86_64')

# whole folders and files (sources of what is imported; Godot leaves the sources out of the pack)
TAKE = [
    'icon.svg', 'icon.svg.import',
    'game/shooter', 'game/agls', 'game/audio', 'game/autoload', 'game/camera', 'game/combat', 'game/fx', 'game/input', 'game/render', 'game/shaders', 'game/world', 'game/actors', 'game/journey',
    'game/art/shooter', 'game/art/zombie', 'game/art/survivor/Scavenger_tex',
    'game/art/third_party/polyhaven', 'game/art/third_party/vitruvian', 'game/art/third_party/zombie_voice', 'game/art/third_party/fonts', 'game/art/third_party/agls',
    'addons/godot-motion-blur', 'addons/easy-compositor',
]
# (names, anywhere in the path)
LEAVE = ['agls_mm.glb', 'agls_mm_index.json', 'agls_mm_curves.json', 'NorthRig', 'North.glb', '/journey/data/', '/actors/jinn/ai/', '.blend', '__pycache__', '/journey/art',
         '/town/pieces/', '/town/houses/']          # (the larger town, tools/town: not in the playable one)
# single assets the trace of a run showed (scratch: strace, see docs)
ALSO = [
    'game/art/survivor/Scavenger.glb', 'game/art/survivor/Scavenger.glb.import',
    'game/art/third_party/pbr/aerial_beach_01_diff_2k.jpg', 'game/art/third_party/pbr/aerial_beach_01_nor_gl_2k.png', 'game/art/third_party/pbr/aerial_beach_01_rough_2k.jpg',
]


def files():
    out = set()
    for t in TAKE:
        p = os.path.join(ROOT, t)
        if os.path.isfile(p):
            out.add(t)
        for d, _, fs in os.walk(p):
            for f in fs:
                out.add(os.path.relpath(os.path.join(d, f), ROOT))
    for t in ALSO:
        for q in (t, t + '.import'):
            if os.path.exists(os.path.join(ROOT, q)):
                out.add(q)
    # every script and shader of the game: the classes know each other by name
    for d, _, fs in os.walk(os.path.join(ROOT, 'game')):
        for f in fs:
            if f.endswith(('.gd', '.gdshader', '.gdshaderinc', '.uid')):
                out.add(os.path.relpath(os.path.join(d, f), ROOT))
    # what they preload has to be there, shown or not
    for f in list(out):
        if f.endswith('.gd'):
            for q in re.findall(r'preload\("res://([^"]+)"\)', open(os.path.join(ROOT, f)).read()):
                for r in (q, q + '.import'):
                    if os.path.exists(os.path.join(ROOT, r)):
                        out.add(r)
    # the pictures of props that stand nowhere in the town (props_seen.txt: what a whole game opens; props_seen.gd adds what is new)
    seen = set(open(os.path.join(ROOT, 'tools', 'phone', 'props_seen.txt')).read().split())
    tex = 'game/art/third_party/polyhaven/tex/'
    out = {f for f in out if not (f.startswith(tex) and f[len(tex):].replace('.import', '') not in seen)}
    return sorted(f for f in out if not any(x in '/' + f for x in LEAVE))


# textures that were kept uncompressed on the PC: into the graphics chip's own format (ASTC 4x4, 8 bits a point,
# a quarter of the memory, the same size), with the smaller pictures for the distance
def texture(imp):
    s = open(imp).read()
    if 'importer="texture"' not in s:
        return False
    src = re.search(r'source_file="res://(.*?)"', s).group(1)
    n = os.path.basename(src)
    # what is read as data by scripts, point by point, and pictures for the display stay as they are
    if any(k in src for k in ('ruins/city/', 'zeina/near_mask', 'zeina/far_mask', '/fonts/', 'icon.svg', 'polyhaven/sky/')):
        return False
    a = s
    s = re.sub(r'compress/mode=\d', 'compress/mode=2', s)
    if 'compress/mode=2' not in a:
        # his own colours in ASTC (8 bits a point); relief in two channels of 8 bits (EAC), the rest in ETC2
        if 'Scavenger_tex' in src and re.search(r'colour|hair|eye', n):
            s = re.sub(r'compress/high_quality=\w+', 'compress/high_quality=true', s)
        if re.search(r'(_n|_normal)\.png$', n):
            s = re.sub(r'compress/normal_map=\d', 'compress/normal_map=1', s)
    s = re.sub(r'mipmaps/generate=\w+', 'mipmaps/generate=true', s)
    if re.search(r'_orm\.png$', n):
        s = re.sub(r'compress/high_quality=\w+', 'compress/high_quality=false', s)
    limit = 0
    if 'polyhaven/tex/' in src and re.search(r'_(nor|arm|mask)\.jpg$', n) and not n.startswith(('m_', 'car_', 'palm_', 'street_tree')):
        limit = 512                        # relief and gloss of a thing the size of a chair; its colours stay whole
    if '/vitruvian/' in src:
        limit = 1024                       # the raiders: never nearer than across a street
    if ('Scavenger_tex' in src and n.endswith('_orm.png')) or (n.startswith('car_') and n.endswith('_nor.jpg')):
        limit = 1024                       # (their colours and folds keep 2048)
    if 'art/zombie/' in src and n.endswith('_r.png'):
        limit = 512
    if 'art/zombie/' in src and n.endswith('_n.png'):
        limit = 768
    if limit:
        s = re.sub(r'process/size_limit=\d+', 'process/size_limit=%d' % limit, s)
    if s != a:
        open(imp, 'w').write(s)
        return True
    return False


STUB_SKY = '''class_name Sky3D
extends Node
## Stands for addons/sky_3d (the ksar's sky, never shown on the phone), so that its pictures of moon and stars stay out.
var environment: Environment = Environment.new()
var tod: Variant = null
var sky: Variant = null
var sun: DirectionalLight3D
var fog_enabled := false
var game_time_enabled := false
var editor_time_enabled := false
var current_time := 0.0
var camera_exposure := 1.0
var sun_energy := 1.0
'''
STUB_BRAIN = '''class_name JinnBrain
extends RefCounted
## Stands for the jinn's behaviour tree (LimboAI, another game's enemy): not on the phone.
const HZ := 8.0
static func build_player(_agent: Node) -> Node:
\treturn null
'''

SETTINGS = '''; The shooter on the iPhone (tools/phone/build.py wrote this; do not change it here)
config_version=5

[application]

config/name="@NAME@"
run/main_scene="res://game/shooter/phone/start.tscn"
config/features=PackedStringArray("4.7", "Mobile")
config/icon="res://icon.svg"
boot_splash/bg_color=Color(0.055, 0.045, 0.035, 1)
boot_splash/show_image=false
run/low_processor_mode=false

%s
[display]

window/size/viewport_width=1280
window/size/viewport_height=592
window/size/mode=3
window/stretch/mode="canvas_items"
window/stretch/aspect="expand"
window/handheld/orientation=4
window/ios/hide_home_indicator=true
window/ios/hide_status_bar=true
window/ios/suppress_ui_gesture=true
window/ios/allow_high_refresh_rate=false
window/energy_saving/keep_screen_on=true

[input_devices]

pointing/emulate_mouse_from_touch=false
pointing/emulate_touch_from_mouse=false

[physics]

3d/physics_engine="Jolt Physics"
common/physics_ticks_per_second=60
common/max_physics_steps_per_frame=4
common/physics_interpolation=true

[audio]

general/ios/session_category=0

[rendering]

viewport/hdr_2d=true
renderer/rendering_method="mobile"
renderer/rendering_method.mobile="mobile"
textures/vram_compression/import_etc2_astc=true
textures/vram_compression/import_s3tc_bptc=false
textures/default_filters/anisotropic_filtering_level=2
lights_and_shadows/directional_shadow/size=2048
lights_and_shadows/directional_shadow/size.mobile=2048
lights_and_shadows/directional_shadow/16_bits=true
lights_and_shadows/directional_shadow/soft_shadow_filter_quality=1
lights_and_shadows/directional_shadow/soft_shadow_filter_quality.mobile=1
lights_and_shadows/positional_shadow/atlas_size=512
lights_and_shadows/positional_shadow/atlas_size.mobile=512
reflections/reflection_atlas/reflection_size=64
reflections/reflection_atlas/reflection_size.mobile=64
reflections/reflection_atlas/reflection_count=12
reflections/reflection_atlas/reflection_count.mobile=12
anti_aliasing/quality/msaa_3d=1
occlusion_culling/use_occlusion_culling=true
occlusion_culling/occlusion_rays_per_thread=256
limits/global_shader_variables/buffer_size=524288
mesh_lod/lod_change/threshold_pixels=1.5

%s'''


def copy():
    fs = files()
    os.makedirs(OUT, exist_ok=True)
    lst = os.path.join(ROOT, 'build', 'phone_files.txt')
    open(lst, 'w').write('\n'.join(fs) + '\n')
    for f in fs:
        a, b = os.path.join(ROOT, f), os.path.join(OUT, f)
        if f.endswith('.import') and os.path.exists(b) and os.path.getmtime(b) > os.path.getmtime(a):
            continue                               # (its own settings, written below)
        if not os.path.exists(b) or os.path.getmtime(a) > os.path.getmtime(b) or os.path.getsize(a) != os.path.getsize(b):
            os.makedirs(os.path.dirname(b), exist_ok=True)
            shutil.copy2(a, b)
    # what is gone here goes there too
    keep = set(fs)
    for d, _, f2 in os.walk(os.path.join(OUT, 'game')):
        for f in f2:
            r = os.path.relpath(os.path.join(d, f), OUT)
            if r not in keep and not r.startswith('game/shooter/phone/baked/'):
                os.remove(os.path.join(OUT, r))
    # the imports of this project, for what stays the same
    os.makedirs(os.path.join(OUT, '.godot', 'imported'), exist_ok=True)
    n = 0
    for f in fs:
        if not f.endswith('.import'):
            continue
        p = os.path.join(OUT, f)
        if texture(p):
            n += 1
            continue
        for q in re.findall(r'res://(\.godot/imported/[^"]+)"', open(p).read()):
            a, b = os.path.join(ROOT, q), os.path.join(OUT, q)
            if os.path.exists(a) and (not os.path.exists(b) or os.path.getmtime(a) > os.path.getmtime(b)):
                shutil.copy2(a, b)
            m = re.sub(r'(-[0-9a-f]{32}).*$', r'\1.md5', q)
            if os.path.exists(os.path.join(ROOT, m)):
                shutil.copy2(os.path.join(ROOT, m), os.path.join(OUT, m))
    # stand-ins
    os.makedirs(os.path.join(OUT, 'addons', 'sky_3d'), exist_ok=True)
    open(os.path.join(OUT, 'addons', 'sky_3d', 'stand_in.gd'), 'w').write(STUB_SKY)
    os.makedirs(os.path.join(OUT, 'game', 'actors', 'jinn', 'ai'), exist_ok=True)
    open(os.path.join(OUT, 'game', 'actors', 'jinn', 'ai', 'jinn_brain.gd'), 'w').write(STUB_BRAIN)
    j = os.path.join(OUT, 'game', 'actors', 'jinn', 'jinn.gd')
    s = open(j).read().replace('BTPlayer', 'Node')
    open(j, 'w').write(s)
    p = open(os.path.join(ROOT, 'project.godot')).read()
    auto = re.search(r'\[autoload\]\n.*?(?=\n\[)', p, re.S).group(0)
    glob_ = p[p.index('[shader_globals]'):]
    open(os.path.join(OUT, 'project.godot'), 'w').write((SETTINGS % (auto + '\n', glob_)).replace('@NAME@', NAME))
    print('%d files, %d textures change their format' % (len(fs), n))


PRESET = '''[preset.0]

name="iOS"
platform="iOS"
runnable=true
advanced_options=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="*.json, *.bin, *.ruin, *.lod, *.lut"
exclude_filter="tools_phone/*, game/art/third_party/agls/agls_mmdb_*, %s"
export_path="../ios/@NAME@.xcodeproj"
patches=PackedStringArray()
encryption_include_filters=""
encryption_exclude_filters=""
seed=0
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.0.options]

custom_template/debug=""
custom_template/release=""
architectures/arm64=true
application/app_store_team_id="0000000000"
application/export_method_debug=1
application/export_method_release=1
application/bundle_identifier="com.hafid753.saragiphone"
application/short_version="1.0"
application/version="1"
application/min_ios_version="16.0"
application/targeted_device_family=0
application/export_project_only=true
application/delete_old_export_files_unconditionally=true
capabilities/access_wifi=false
icons/icon_1024x1024="res://icon_1024.png"
storyboard/image_scale_mode=0
storyboard/use_custom_bg_color=true
storyboard/custom_bg_color=Color(0.055, 0.045, 0.035, 1)
shader_baker/enabled=%s
'''
# pressed, or never loaded by the shooter
PRESSED = ['agls_%s.glb' % n for n in ('pistol', 'vehicle', 'work', 'melee', 'loot', 'react', 'climb', 'traversal', 'loco')]


def preset(baker):
    ex = ', '.join('game/art/third_party/agls/' + n for n in PRESSED)
    icon = os.path.join(ROOT, 'build', 'phone_icon.png')          # (1024 x 1024, cut from a picture of the game)
    if os.path.exists(icon):
        shutil.copy2(icon, os.path.join(OUT, 'icon_1024.png'))
    open(os.path.join(OUT, 'export_presets.cfg'), 'w').write((PRESET % (ex, 'true' if baker else 'false')).replace('@NAME@', NAME))


def tools():
    t = os.path.join(OUT, 'tools_phone')
    os.makedirs(t, exist_ok=True)
    for f in glob.glob(os.path.join(ROOT, 'tools', 'phone', '*.gd')) + glob.glob(os.path.join(ROOT, 'tools', 'phone', '*.tscn')):
        shutil.copy2(f, t)


README = """SARAGIPHONE
(iPhone 12 or newer, iOS 16 or newer; Xcode 26 or newer)

1. On the iPhone: Settings > Privacy & Security > Developer Mode: on (the phone restarts).
   If the switch is not there yet, plug the phone in and open Xcode once.
2. Unzip, and open @NAME@.xcodeproj.
3. Click "@NAME@" at the top of the list on the left, then "Signing & Capabilities".
   Team: your Apple ID ("Add an Account" if there is none).
   If Xcode says the bundle identifier is taken, add a few letters to its end.
4. Plug the iPhone in and choose it at the top of the window (not a simulator).
5. Press Run. The first time, the iPhone asks you to trust the developer:
   Settings > General > VPN & Device Management.

The first start takes about a minute: the phone makes its own graphics programs.
With a free Apple ID the app runs for seven days; then press Run again.

CONTROLS
Left thumb: walk, run; pushed to the rim: sprint.    Right thumb: look.
Round the right thumb: fire (hold), aim (tap on, tap off), jump or climb, crouch (hold: lie down),
roll, reload, strike, change weapon. The hand: take, open a door, get into the car, take cover.
A tap in the upper left corner hides the line of numbers.
"""


def tidy():
    """Only the iPhone's half of the engine, and a page that says what to do."""
    for d in glob.glob(os.path.join(IOS, '*visionos*')):
        shutil.rmtree(d)
    for fw in glob.glob(os.path.join(IOS, '*.xcframework')):
        for d in glob.glob(os.path.join(fw, '*simulator*')):
            shutil.rmtree(d)
        p = os.path.join(fw, 'Info.plist')
        s = open(p).read()
        s = re.sub(r'\s*<dict>\s*<key>(?:BinaryPath|LibraryIdentifier)</key>(?:(?!</dict>).)*simulator(?:(?!</dict>).)*</dict>', '', s, flags=re.S)
        open(p, 'w').write(s)
    # Run in Xcode builds "Release" here, and an app that goes onto one's own phone is signed for development: with the
    # template's "Apple Distribution" Xcode stops at "conflicting provisioning settings". The team is his to choose.
    p = os.path.join(IOS, NAME + '.xcodeproj', 'project.pbxproj')
    s = open(p).read()
    s = s.replace('"Apple Distribution"', '"Apple Development"').replace('= 0000000000;', '= "";')
    open(p, 'w').write(s)
    # Started from Xcode the app also runs under Xcode's own checks of the graphics calls, and those stop the engine while
    # it loads (opened from its icon it runs): Metal API Validation and GPU Frame Capture off in the scheme.
    p = os.path.join(IOS, NAME + '.xcodeproj', 'xcshareddata', 'xcschemes', NAME + '.xcscheme')
    s = open(p).read()
    if 'enableGPUValidationMode' not in s:
        s = re.sub(r'(<LaunchAction\n(\s*))', r'\1enableGPUFrameCaptureMode = "3"\n\2enableGPUValidationMode = "1"\n\2', s, count=1)
        open(p, 'w').write(s)
    open(os.path.join(IOS, 'READ ME FIRST.txt'), 'w').write(README.replace('@NAME@', NAME))


def pack():
    """build/Saragiphone.zip, as tight as an ordinary zip gets (libdeflate where it is installed: pip install deflate)."""
    import struct, zlib
    try:
        import deflate
        press = lambda d: deflate.deflate_compress(d, 12)
    except ImportError:
        def press(d):
            z = zlib.compressobj(9, zlib.DEFLATED, -15)
            return z.compress(d) + z.flush()
    out = os.path.join(ROOT, 'build', NAME + '.zip')
    cd = b''
    n = 0
    with open(out, 'wb') as f:
        for d, _, fs in sorted(os.walk(IOS)):
            for x in sorted(fs):
                p = os.path.join(d, x)
                name = os.path.join(NAME, os.path.relpath(p, IOS)).encode()
                raw = open(p, 'rb').read()
                crc, size = zlib.crc32(raw), len(raw)
                z = bytes(press(raw)) if raw else b''
                how = 8
                if len(z) >= size:
                    z, how = raw, 0
                mode = 0o100755 if os.access(p, os.X_OK) else 0o100644
                at = f.tell()
                f.write(struct.pack('<IHHHHHIIIHH', 0x04034b50, 20, 0x800, how, 0, 0x5d9a, crc, len(z), size, len(name), 0) + name)
                f.write(z)
                cd += struct.pack('<IHHHHHHIIIHHHHHII', 0x02014b50, 0x0314, 20, 0x800, how, 0, 0x5d9a, crc, len(z), size, len(name), 0, 0, 0, 0, mode << 16, at) + name
                n += 1
                del raw, z
        at = f.tell()
        f.write(cd + struct.pack('<IHHHHIIH', 0x06054b50, 0, 0, n, n, len(cd), at, 0))
    print('%s: %d files, %.1f MiB' % (out, n, os.path.getsize(out) / 1048576))


def run(*a, **k):
    print('+', ' '.join(a))
    return subprocess.run(a, **k)


if __name__ == '__main__':
    for step in sys.argv[1:]:
        if step == 'copy':
            copy()
        elif step == 'import':
            run(GODOT, '--headless', '--path', OUT, '--import')
        elif step == 'bake':
            tools()
            run(GODOT, '--headless', '--path', OUT, 'res://tools_phone/press.tscn')
        elif step == 'export':
            preset(False)
            for f in ('override.cfg',):
                if os.path.exists(os.path.join(OUT, f)):
                    os.remove(os.path.join(OUT, f))
            shutil.rmtree(IOS, ignore_errors=True)
            os.makedirs(IOS)
            run(GODOT, '--headless', '--path', OUT, '--export-release', 'iOS', os.path.join(IOS, NAME + '.xcodeproj'))
            tidy()
        elif step == 'zip':
            pack()
        elif step == 'pack':
            preset(False)
            run(GODOT, '--headless', '--path', OUT, '--export-pack', 'iOS', os.path.join(ROOT, 'build', 'phone.pck'))
