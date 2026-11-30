#!/usr/bin/env python3
"""reapply-gpu-recorder: put the GPU recorder changes back into bin/rice-hotcorner after a shell update.

The shell's updates pull new files from GitHub, which replaces bin/rice-hotcorner with the plain
version (wf-recorder only, H.264, yuv420, no GPU toggle). This script patches the file again:

  CPU -> wf-recorder (libx264)                 GPU -> gpu-screen-recorder (HEVC, yuv444, explicit QP)

It works on any version of the file: the two functions are replaced as whole blocks, and the record()
body is patched by context. Running it twice is safe (it says "already patched" and does nothing).

  reapply-gpu-recorder            patch the repo copy and install it to ~/.local/bin
  reapply-gpu-recorder --check    only say whether the patch is there
"""
import os
import re
import shutil
import subprocess
import sys

HOME = os.path.expanduser("~")
REPO = os.environ.get("SHADOWS_SHELL", HOME + "/shadows-shell")
SRC = REPO + "/bin/rice-hotcorner"
DST = HOME + "/.local/bin/rice-hotcorner"

MARK = "def gsr_cmd(c, mode, geo, f):"

FUNCS = '''def wf_recorder_cmd(c, mode, geo, f):
    """build wf-recorder commands for CPU encoding, with fallbacks"""
    base = ["wf-recorder", "-f", f]
    if mode == "region":
        geo = geo or region()
        if not geo:
            return []
        base += ["-g", geo]
    vid = video_args(c, source_height(mode, geo))
    want = c["rec_sound"] or c["rec_mic"]
    auds = []
    if want:
        src = sound_source(mic=c["rec_mic"] and not c["rec_sound"])
        if src:
            auds.append((["--audio=" + src], ""))
        auds.append((["-a"], "Recording with the default sound input (the chosen sound did not work)"))
    else:
        auds.append(([], ""))
    out = []
    for a, note in auds:
        out.append((base + vid + a, note))
    # the quality settings are not taken (an older wf-recorder, no GPU encoder): wf-recorder's own defaults
    for a, note in auds:
        out.append((base + a, "Recording with default quality (wf-recorder did not take the Recorder settings, see ~/.cache/rice/record.log)"))
    if want:
        out.append((base, "Recording WITHOUT sound: wf-recorder could not record sound (see ~/.cache/rice/record.log)"))
    return out


def gsr_cmd(c, mode, geo, f):
    """build gpu-screen-recorder commands for GPU encoding"""
    cmd = ["gpu-screen-recorder"]
    if mode == "region":
        geo = geo or region()
        if not geo:
            return None
        # slurp returns "X,Y WxH"; gsr wants "-region WxH+X+Y"
        m = re.match(r"(-?\\d+),(-?\\d+) (\\d+)x(\\d+)", geo)
        if m:
            cmd += ["-w", "region", "-region", "%sx%s+%s+%s" % (m.group(3), m.group(4), m.group(1), m.group(2))]
        else:
            cmd += ["-w", "region", "-region", geo]
    else:
        cmd += ["-w", "screen"]
    src_h = source_height(mode, geo)
    scale = c["rec_res"] != "native" and src_h and int(c["rec_res"]) < src_h
    if scale:
        cmd += ["-s", "%sx%s" % (int(c["rec_res"]) * 16 // 9, c["rec_res"])]
    cmd += ["-f", c["rec_fps"]]
    qmap = {"best": "ultra", "high": "very_high", "balanced": "high", "small": "medium"}
    # explicit QP instead of gpu-screen-recorder's presets: the presets top out at ultra, which is still
    # soft on text. Lower QP = sharper and bigger. gsr's own preset stays as a fallback for old versions.
    qp_map = {"best": 14, "high": 17, "balanced": 21, "small": 26}
    qp = qp_map.get(c["rec_quality"], 17)
    # yuv444 keeps the full colour resolution, so coloured text and thin lines stay sharp (yuv420 blurs
    # them: the chrome changes colour every second pixel). gpu-screen-recorder falls back to yuv420 by
    # itself on a codec or GPU that cannot do it. No -tune here: NVENC on some cards refuses
    # -tune quality together with yuv444 and the encoder does not open at all.
    cmd += ["-k", "hevc", "-bm", "qp", "-q", qmap.get(c["rec_quality"], "high"), "-pixfmt", "yuv444",
            "-ffmpeg-video-opts", "qp=%d" % qp]
    want = c["rec_sound"] or c["rec_mic"]
    if c["rec_sound"] and c["rec_mic"]:
        cmd += ["-a", "default_output|default_input"]
    elif c["rec_sound"]:
        cmd += ["-a", "default_output"]
    elif c["rec_mic"]:
        cmd += ["-a", "default_input"]
    cmd += ["-o", f]
    return cmd


'''

PICK_OLD = '''    # the key (SUPER + SHIFT + R): the shell's record menu, which comes back here with "record geo ..."
    if mode == "region" and not os.environ.get("RICE_SNIP_OFF") and shutil.which("wf-recorder") and snip("region", "rec"):
        return'''

PICK_NEW = '''    # the key (SUPER + SHIFT + R): the shell's record menu, which comes back here with "record geo ..."
    if c["rec_encoder"] == "gpu":
        if mode == "region" and not os.environ.get("RICE_SNIP_OFF") and shutil.which("gpu-screen-recorder") and snip("region", "rec"):
            return
    else:
        if mode == "region" and not os.environ.get("RICE_SNIP_OFF") and shutil.which("wf-recorder") and snip("region", "rec"):
            return'''

AUDIO_FB = '''def audio_fallback(cmd):
    """the same gpu-screen-recorder command with the microphone taken out (the desktop sound stays, or no
    -a when the microphone was the only source); None when there is nothing to take out"""
    if "-a" not in cmd:
        return None
    i = cmd.index("-a") + 1
    if i >= len(cmd):
        return None
    src = cmd[i]
    if "default_input" not in src:
        return None
    rest = [x for x in src.split("|") if x and "default_input" not in x]
    new = list(cmd)
    if rest:
        new[i] = "|".join(rest)
    else:
        del new[i - 1:i + 1]
    return new


'''

AUDIO_FB = '''def audio_fallback(cmd):
    """the same gpu-screen-recorder command with the microphone taken out (the desktop sound stays, or no
    -a when the microphone was the only source); None when there is nothing to take out"""
    if "-a" not in cmd:
        return None
    i = cmd.index("-a") + 1
    if i >= len(cmd):
        return None
    src = cmd[i]
    if "default_input" not in src:
        return None
    rest = [x for x in src.split("|") if x and "default_input" not in x]
    new = list(cmd)
    if rest:
        new[i] = "|".join(rest)
    else:
        del new[i - 1:i + 1]
    return new


'''

# the whole block that builds `tries`, from the first encoder check to just before the log is opened
BODY_RE = re.compile(
    r"(    tries = \[\]\n)"
    r".*?"
    r"(    # a recorder that stops right away)", re.S)

BODY_NEW = '''    tries = []
    if c["rec_encoder"] == "gpu" and shutil.which("gpu-screen-recorder"):
        cmd = gsr_cmd(c, mode, geo, f)
        if cmd is None:
            return
        # the same recording in yuv420, for a card whose encoder refuses yuv444
        plain = [x for x in cmd if x not in ("-pixfmt", "yuv444")]
        tries = [(cmd, ""), (plain, "")]
        # the microphone can be gone (unplugged, another headset): try again with the sound that is
        # left instead of failing the whole recording (the recorder stops within a second, so the
        # next try runs before anything was lost)
        no_mic = audio_fallback(cmd)
        if no_mic:
            tries.append((no_mic, "Recording WITHOUT the microphone: it could not be opened (see ~/.cache/rice/record.log)"))
            tries.append(([x for x in no_mic if x not in ("-pixfmt", "yuv444")], ""))
    elif c["rec_encoder"] == "gpu":
        notify("GPU recorder missing", "Install gpu-screen-recorder to use GPU encoding", "dialog-warning")
        return
    elif shutil.which("wf-recorder"):
        tries = wf_recorder_cmd(c, mode, geo, f)
    elif shutil.which("gpu-screen-recorder"):
        cmd = gsr_cmd(c, mode, geo, f)
        if cmd is None:
            return
        tries = [(cmd, "")]
    else:
        notify("Screen recorder missing", "Install wf-recorder (and slurp for regions)", "dialog-warning")
        return
    if not tries:
        return
'''


def patched(src):
    return MARK in src


PAGE = REPO + "/quickshell/rice-settings/RecorderPage.qml"
DISTRO = REPO + "/install/lib/distro.sh"
NIXMOD = REPO + "/nix/module.nix"

PAGE_OLD_DESC = 'I18n.t("CPU: sharpest picture. GPU (VAAPI): much lighter while you play")'
PAGE_NEW_DESC = 'I18n.t("CPU: wf-recorder, sharpest picture. GPU: gpu-screen-recorder, lighter while you play")'


def page_patched():
    try:
        return "mbpsGpu" in open(PAGE).read()
    except OSError:
        return False


def patch_page():
    """the size estimate uses the GPU numbers, and the Encoder row names the two tools"""
    try:
        s = open(PAGE).read()
    except OSError:
        return False, "not found (skipped)"
    before = s
    if "mbpsGpu" not in s:
        old = ('    readonly property var mbps: ({ best: 35, high: 18, balanced: 9, small: 4.5 })\n'
               '    // rough: the bitrate of that quality at 1080p / 60 fps, scaled to the size and frame rate\n'
               '    readonly property real perMin: {\n'
               '        const w = outH * 16 / 9\n'
               '        const m = (mbps[quality] || 18) * (w * outH) / (1920 * 1080) * (0.55 + 0.45 * fps / 60) + 0.15\n'
               '        return m * 60 / 8\n'
               '    }')
        new = ('    readonly property var mbps: ({ best: 35, high: 18, balanced: 9, small: 4.5 })\n'
               '    // GPU records HEVC in yuv444 (sharp text): the bitrate is above the H.264 numbers above\n'
               '    readonly property var mbpsGpu: ({ best: 28, high: 18, balanced: 10, small: 5 })\n'
               '    // rough: the bitrate of that quality at 1080p / 60 fps, scaled to the size and frame rate\n'
               '    readonly property real perMin: {\n'
               '        const w = outH * 16 / 9\n'
               '        const table = v("rec_encoder", "cpu") === "gpu" ? mbpsGpu : mbps\n'
               '        const m = (table[quality] || 18) * (w * outH) / (1920 * 1080) * (0.55 + 0.45 * fps / 60) + 0.15\n'
               '        return m * 60 / 8\n'
               '    }')
        if old in s:
            s = s.replace(old, new, 1)
    s = s.replace(PAGE_OLD_DESC, PAGE_NEW_DESC)
    if s != before:
        open(PAGE, "w").write(s)
        return True, "patched"
    return True, "already patched"


def pkgs_patched():
    try:
        return all("gpu-screen-recorder" in open(p).read() for p in (DISTRO, NIXMOD))
    except OSError:
        return False


def patch_pkgs():
    """the installer and the NixOS module know the GPU recorder"""
    changed = []
    try:
        s = open(DISTRO).read()
        b = s
        s = s.replace('PKG_TOOLS=(wf-recorder grim slurp', 'PKG_TOOLS=(wf-recorder gpu-screen-recorder grim slurp', 1)
        s = s.replace('FPKG_TOOLS=(wf-recorder grim slurp', 'FPKG_TOOLS=(wf-recorder gpu-screen-recorder grim slurp', 1)
        s = s.replace('wl-copy wf-recorder notify-send)', 'wl-copy wf-recorder gpu-screen-recorder notify-send)', 1)
        if s != b:
            open(DISTRO, "w").write(s)
            changed.append("distro.sh")
    except OSError:
        pass
    try:
        s = open(NIXMOD).read()
        b = s
        s = s.replace('"wf-recorder" "grim" "slurp"', '"wf-recorder" "gpu-screen-recorder" "grim" "slurp"', 1)
        if s != b:
            open(NIXMOD, "w").write(s)
            changed.append("module.nix")
    except OSError:
        pass
    return bool(changed) or pkgs_patched(), ("patched " + ", ".join(changed)) if changed else "already patched"


UPDATE = REPO + "/bin/rice-update"
UPDATE_DST = HOME + "/.local/bin/rice-update"

# the update runs the installer, and the installer writes the plain bin/* over ~/.local/bin. Without this hook the
# changes only come back with the timer (up to 30 minutes of the plain recorder); with it, right after the update.
HOOK = '''    # the update puts the plain recorder back: apply the GPU recorder changes again (they are ours:
    # ~/.config/rice/gpu-recorder/reapply.py). Never fails the update.
    try:
        subprocess.call([sys.executable, os.path.expanduser("~/.config/rice/gpu-recorder/reapply.py")],
                        stdout=log, stderr=subprocess.STDOUT, timeout=120)
    except Exception:
        pass
'''
HOOK_ANCHOR = '''    try:
        check(offline=True)
    except Exception:
        pass
'''


def update_patched(path=None):
    try:
        return "gpu-recorder/reapply.py" in open(path or UPDATE).read()
    except OSError:
        return False


def patch_update():
    """put the hook back into bin/rice-update, so the next update repairs the shell itself"""
    changed = []
    for p in (UPDATE, UPDATE_DST):
        if not os.path.isfile(p) or update_patched(p):
            continue
        try:
            s = open(p).read()
        except OSError:
            continue
        if HOOK_ANCHOR in s:
            s = s.replace(HOOK_ANCHOR, HOOK + HOOK_ANCHOR, 1)
        elif "    put_live(state=\"done\" if code == 0" in s:
            # a new version moved the check() call: the hook goes right before the state is written
            s = s.replace('    put_live(state="done" if code == 0', HOOK + '    put_live(state="done" if code == 0', 1)
        else:
            return update_patched(UPDATE), ("WARNING: no place found in " + p + " (a new version changed it)")
        r = subprocess.run([sys.executable, "-c", "import ast,sys; ast.parse(open(sys.argv[1]).read())", p],
                           capture_output=True, text=True)
        if r.returncode != 0:
            return False, ("WARNING: the hook would break " + p + ", not written:\n" + r.stderr)
        open(p, "w").write(s)
        os.chmod(p, os.stat(p).st_mode | 0o111)
        changed.append(os.path.basename(p) if p == UPDATE else p.replace(HOME, "~"))
    return True, ("patched " + ", ".join(changed)) if changed else "already patched"


def patch(src):
    """return (new text, notes)"""
    notes = []
    if not patched(src):
        # the two functions go right before record()
        anchor = "\ndef record(mode, geo=None):"
        if anchor not in src:
            return None, ["record() not found: this is not the recorder file"]
        src = src.replace(anchor, "\n" + FUNCS + "def record(mode, geo=None):", 1)
        notes.append("added wf_recorder_cmd + gsr_cmd")
    if PICK_OLD in src:
        src = src.replace(PICK_OLD, PICK_NEW, 1)
        notes.append("the record menu picks the encoder")
    if "def audio_fallback(cmd)" not in src:
        src = src.replace("\ndef record(mode, geo=None):", "\n" + AUDIO_FB + "def record(mode, geo=None):", 1)
        notes.append("added the audio fallback")
    if "no_mic = audio_fallback(cmd)" not in src:
        new, n = BODY_RE.subn(lambda m: BODY_NEW + m.group(2), src, count=1)
        if n:
            src = new
            notes.append("record() picks the encoder")
        elif "tries = wf_recorder_cmd(c, mode, geo, f)" not in src:
            notes.append("WARNING: the tries block was not found (a new version changed it)")
    # the default quality: best, so a fresh config records sharp
    src = src.replace('"rec_quality": "high", "rec_res": "native"', '"rec_quality": "best", "rec_res": "native"', 1)
    return src, notes


def main():
    check = "--check" in sys.argv
    if not os.path.isfile(SRC):
        sys.exit("not found: " + SRC + " (set SHADOWS_SHELL to the folder)")
    src = open(SRC).read()
    if check:
        print("rice-hotcorner: " + ("patched" if patched(src) and "-pixfmt" in src else "NOT patched"))
        print("RecorderPage.qml: " + ("patched" if page_patched() else "NOT patched"))
        print("package lists: " + ("patched" if pkgs_patched() else "NOT patched"))
        upd = update_patched() and (not os.path.isfile(UPDATE_DST) or update_patched(UPDATE_DST))
        print("rice-update hook: " + ("patched" if upd else "NOT patched"))
        return
    new, notes = patch(src)
    if new is None:
        sys.exit("; ".join(notes))
    if new != src:
        open(SRC, "w").write(new)
        print("patched " + SRC)
        for n in notes:
            print("  - " + n)
    else:
        print("already patched")
    # syntax, then install it where the shell runs it from
    r = subprocess.run([sys.executable, "-c", "import ast,sys; ast.parse(open(sys.argv[1]).read())", SRC],
                       capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit("the patch produced broken Python, the file was NOT installed:\n" + r.stderr)
    if os.path.isdir(os.path.dirname(DST)):
        try:
            same = open(DST, "rb").read() == open(SRC, "rb").read()
        except OSError:
            same = False
        if same:
            print("installed copy is up to date")
        else:
            shutil.copy2(SRC, DST)
            os.chmod(DST, 0o755)
            print("installed " + DST)
    else:
        print("(no " + os.path.dirname(DST) + ": run ./install.sh once)")
    for label, fn in (("RecorderPage.qml", patch_page), ("package lists", patch_pkgs), ("rice-update hook", patch_update)):
        ok, note = fn()
        print(label + ": " + note)


if __name__ == "__main__":
    main()
