"""AGLS's sounds -> game/art/third_party/agls/sounds/*.wav (mono, 44.1 kHz).
The gun cues (SoundCue: switch by Type, mixers, pitch / volume modulators,
random picks) are rendered as they are written, four takes of each near shot
and two of the far one; the rest are single recordings. Only waves the project
keeps as plain WAV are read. Usage: python3 sounds.py <AGLS root>"""
import glob, os, random, struct, sys, wave
import numpy as np
here = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [here, os.path.join(here, 'study')]
import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths
AUD = sys.argv[1] + '/Content/Audio/'
OUT = os.path.join(here, '../../game/art/third_party/agls/sounds/')
RATE = 44100
os.makedirs(OUT, exist_ok=True)
FILES = {os.path.basename(f)[:-7]: f for d in (AUD, sys.argv[1] + '/Content/Game/Sounds/Effects/') for f in glob.glob(d + '**/*.uasset', recursive=True)}
_w = {}


def load(name):
    if name in _w:
        return _w[name]
    if name.startswith('Concrete_') and '02_' in name:           # (that set is packed: the same recordings' other set)
        return load(name.replace('02_', '_'))
    d = open(FILES[name], 'rb').read(); i = d.find(b'RIFF')
    if i < 0 or d[i + 8:i + 12] != b'WAVE':
        raise ValueError(name + ' is not stored as WAV')
    w = d[i:i + int.from_bytes(d[i + 4:i + 8], 'little') + 8]; k = w.find(b'fmt '); fmt, ch, rate, _, _, bits = struct.unpack_from('<HHIIHH', w, k + 8); j = w.find(b'data', k)
    n = int.from_bytes(w[j + 4:j + 8], 'little')
    assert bits == 16 and ch in (1, 2), (name, bits, ch)
    x = np.frombuffer(w[j + 8:j + 8 + n], '<i2').astype(np.float32).reshape(-1, ch).mean(1) / 32768.0
    _w[name] = pitch(x, rate / RATE)
    return _w[name]


def pitch(x, r):
    return x if abs(r - 1) < 1e-4 else np.interp(np.arange(0, len(x) - 1, r), np.arange(len(x)), x).astype(np.float32)


def cue(name, kind, rng):
    p = Package(FILES[name]); C.SP.clear(); C.SP.extend(softpaths(p)); N = {}
    for i, e in enumerate(p.exports):
        cn = p.class_name(e)
        if cn == 'SoundCue' or cn in ('SoundNodeMixer', 'SoundNodeModulator', 'SoundNodeRandom', 'SoundNodeSwitch', 'SoundNodeWavePlayer'):
            o = {'class': cn}
            for t in read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size']):
                if t['name'] in ('FirstNode', 'ChildNodes', 'InputVolume', 'Weights', 'PitchMin', 'PitchMax', 'VolumeMin', 'VolumeMax', 'SoundWaveAssetPtr'):
                    o[t['name']] = C.V(p, t)
            N[p.path_of(i + 1).split('.')[-1]] = o

    def ev(k):
        n = N[k]; c = n['class']; ch = n.get('ChildNodes', [])
        if c == 'SoundNodeWavePlayer':
            return load(n['SoundWaveAssetPtr'])
        if c == 'SoundNodeSwitch':                 # by the cue's Type: 0 / 1 near, 2 / 3 far
            return ev(ch[kind])
        if c == 'SoundNodeRandom':
            return ev(rng.choices(ch, n.get('Weights') or [1] * len(ch))[0])
        if c == 'SoundNodeModulator':
            return pitch(ev(ch[0]), rng.uniform(n.get('PitchMin', 0.95), n.get('PitchMax', 1.05))) * rng.uniform(n.get('VolumeMin', 0.95), n.get('VolumeMax', 1.05))
        parts = [ev(x) * v for x, v in zip(ch, n['InputVolume'])]
        out = np.zeros(max(map(len, parts)), np.float32)
        for x in parts:
            out[:len(x)] += x
        return out
    return ev(next(v['FirstNode'] for v in N.values() if v['class'] == 'SoundCue').replace('obj:', ''))


def save(name, x, peak=0.97, fade=0.03):
    k = np.abs(x).max(); x = x * (peak / k) if k > peak or peak != 0.97 else x
    f = int(RATE * fade); x = x.copy(); x[-f:] *= np.linspace(1, 0, f)
    with wave.open(OUT + name + '.wav', 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE); w.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())
    print('  %-22s %.2f s, peak %.2f' % (name, len(x) / RATE, min(k, 9)))


def loop(parts, seconds, edge=0.25):
    """Waves looped and laid over each other into one loop: each is repeated with
    a short crossfade at its own seam, and the whole is crossfaded into its start."""
    n = int(seconds * RATE); e = int(edge * RATE); out = np.zeros(n + e, np.float32)
    for name, pit, vol in parts:
        x = pitch(load(name), pit); k = min(int(0.05 * RATE), len(x) // 4); at = 0; lane = np.zeros(n + e + len(x) + k, np.float32); w = np.ones(len(x), np.float32); w[:k] = np.linspace(0, 1, k); w[-k:] = np.linspace(1, 0, k)
        while at < n + e:
            lane[at:at + len(x)] += x * w; at += len(x) - k
        lane[:k] += x[-k:] * np.linspace(1, 0, k); out += lane[:n + e] * vol
    r = np.linspace(0, 1, e, dtype=np.float32); body = out[:n].copy(); body[:e] = out[:e] * r + out[n:n + e] * (1 - r)
    return body


rng = random.Random(7)
# Engine_Loop_Cue's three layers (cross-faded by RPM in the game, DrivenPickup), kept in proportion; the wheels' cue
EN = {'engine_a': loop([('Engine_Sound_6', 1.0, 4.0), ('Engine_Sound_1', 0.9, 0.7)], 7.2), 'engine_b': loop([('Engine_Sound_7', 1.0, 1.7), ('Engine_Sound_1', 1.0, 0.9)], 9.8),
      'engine_c': loop([('Engine_Sound_10', 1.0, 2.0), ('Engine_Sound_1', 1.1, 1.0), ('Engine_Speed_03_Loop', 0.9, 0.7)], 11.6)}
top = max(np.abs(x).max() for x in EN.values())
for k, x in EN.items():
    save(k, x / top * 0.97, fade=0.00005)
w = loop([('WAV_VehicleWheels_Ground_04', 1.0, 0.96), ('WAV_VehicleWheels_Ground_01', 1.0, 0.5)], 16.0); save('wheels', w / np.abs(w).max() * 0.9, fade=0.00005)
for out, c in {'ak47': 'AK-47-Shot_Sound', 'm9': 'M9-Shot_Sound', 'deagle': 'Desert_Deagle_Shot_Sound'}.items():
    for k in range(4):
        save('%s_shot_%d' % (out, k), cue(c, 0, rng))
    for k in range(2):
        save('%s_far_%d' % (out, k), cue(c, 2, rng))
ONE = {
    'reload_out': 'SW_ReloadingWeapon_04', 'reload_in': 'SW_ReloadingWeapon_03', 'reload_slide': 'SW_ReloadingWeapon_05', 'reload_full': 'SW_ReloadingWeapon_01',
    'dry': 'sfx_Weapon_Shotgun_DryClick_nl_01', 'swap_0': 'Lyra_WeaponSwap_01', 'swap_1': 'Lyra_WeaponSwap_02', 'swap_2': 'Lyra_WeaponSwap_03', 'aim_in': 'Lyra_ZoomIn_01', 'aim_out': 'Lyra_ZoomOut_01',
    'engine_start': 'Engine_Start_2',
    'handbrake': 'Handbrake1', 'key': 'Key1',
    'body_fall_0': 'Dead_Body_Fall_01', 'body_fall_1': 'Dead_Body_Fall_02', 'hit_heavy_0': 'HIT_Stab_High_Intensity_01', 'hit_heavy_1': 'HIT_Stab_High_Intensity_02', 'hit_light_0': 'HIT_Stab_Light_Intensity_01', 'hit_light_1': 'HIT_Stab_Light_Intensity_02'}
for k in range(1, 9):
    ONE['bullet_%d' % (k - 1)] = 'Bullet_Hit_%d' % k
for out, n in ONE.items():
    try:
        save(out, load(n), fade=0.0002 if 'loop' in out or 'engine' in out or 'wheels' in out else 0.02)
    except Exception as x:
        print('  --', out, repr(x))

# --- a house's sounds: steps, doors, chests, what is taken; the wind ---------------------------------------------------
# steps: CUE_Footstep_<ground>, by its FootstepType (0 a single step, 2 walking and running, 4 a landing): the step, his
# pack and his clothes. All at one scale; only sand, which AGLS has twenty decibels under concrete, is raised by twelve.
STEPS = {}
for ground in ('Sand', 'Concrete', 'Water', 'Wood'):
    for kind, n in (('step', 0), ('walk', 2), ('land', 4)):
        for k in range(8 if kind == 'walk' else 4):
            try:
                STEPS['%s_%s_%d' % (kind, ground.lower(), k)] = cue('CUE_Footstep_' + ground, n, rng)
            except Exception as x:
                print('  -- step', ground, kind, repr(x)[:90]); break
STEPS = {k: x * (4.0 if '_sand_' in k else 1.0) for k, x in STEPS.items()}
top = max(np.abs(x).max() for k, x in STEPS.items() if not k.startswith('land'))
for k, x in STEPS.items():
    save(k, x / top * 0.95)


def mix(*parts):
    """[wave, pitch, volume, at (s)] laid over each other."""
    xs = [(int(at * RATE), pitch(load(n), p) * v) for n, p, v, at in parts]
    out = np.zeros(max(a + len(x) for a, x in xs), np.float32)
    for a, x in xs:
        out[a:a + len(x)] += x
    return out


# (SC_OpeningDoor's own waves are packed; these four are AGLS's other doors)
for k in range(4):
    save('leaf_%d' % k, load('SW_Door_Open_0%d' % (k + 1)), peak=0.9)
for k, p in enumerate((1.0, 0.95)):                              # SC_Opening_Wardrobe: one of the two over the second
    save('wardrobe_%d' % k, mix((('SW_Open_Wardrobe_Full', 'SW_Open_Wardrobe_Full_02')[k], p, 1.0, 0.0), ('SW_Open_Wardrobe_Full_02', 1.0, 1.2, 0.0)), peak=0.9)
for k, n in enumerate(('SW_Inventory_04', 'SW_Inventory_05')):   # SC_OpeningChest (its delay is the game's)
    save('chest_%d' % k, load(n), peak=0.9)
for k, (a, b) in enumerate((('SW_Inventory_01', 'SW_Inventory_12'), ('SW_Inventory_01', 'SW_Inventory_06'), ('SW_Inventory_01', 'SW_Inventory_07'), ('SW_Inventory_09', 'SW_Inventory_06'))):
    save('loot_%d' % k, mix((a, 0.95 + 0.03 * k, 0.4, 0.0), (b, 1.0, 0.2, 0.0)), peak=0.8)
for k, p in enumerate((0.92, 1.0)):                              # SC_LootItem_Finish
    save('loot_end_%d' % k, mix(('SW_Inventory_09', p, 0.4, 0.0), ('SW_Inventory_01', 0.97, 0.12, 0.0)), peak=0.8)
# Atmo_Wind_Outside_Cue: 0.7 x 0.8 x the wind (0.96 of its pitch) and 0.8 x the starter wind; Atmo_Wind_Inside_Cue
save('wind_out', loop([('Atmo_Wind_Outside', 0.96, 0.56), ('SW_Starter_Wind06', 1.0, 0.8)], 30.0, 1.5), peak=0.9, fade=0.00005)
save('wind_in', loop([('Atmo_Wind_Inside', 1.0, 1.0)], 18.0, 0.4), peak=0.9, fade=0.00005)
