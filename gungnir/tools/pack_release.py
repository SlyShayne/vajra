"""Zips a pack for release with none of the game's assets in it.

    python gungnir/tools/pack_release.py [pack folder] [out.zip]

Defaults: gungnir/packs/slyshayne.p3p, and <id>-<version>.zip beside this repo's gungnir/ folder in dist/.
Only the pack's files that git tracks go in, so the art each pack's .gitignore keeps out (built from the
player's own dump: assets/game/, the title's texture) can't. As a second guard, any file under assets/game/
or any untracked file in the folder is named and refused. The player builds the game art from their own copy
with the tools in this folder.
"""
import json, os, re, subprocess, sys, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
pack = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(REPO, "gungnir", "packs", "slyshayne.p3p"))
name = os.path.basename(pack)


def git(*args):
    return subprocess.run(["git", "-C", REPO, *args], check=True, capture_output=True, text=True).stdout


tracked = [p for p in git("ls-files", "-z", "--", pack).split("\0") if p]
rel = [os.path.relpath(os.path.join(REPO, p), pack).replace(os.sep, "/") for p in tracked]
files = sorted(r for r in rel if r != ".gitignore" and os.path.isfile(os.path.join(pack, r)))
bad = [r for r in files if r.startswith("assets/game/")]
if bad:
    sys.exit("refusing: game assets are tracked: " + ", ".join(bad))
if not files or "manifest.json" not in files:
    sys.exit("no tracked manifest.json in " + pack)

# The version for the file name, from package.json (which allows comments and trailing commas).
text = open(os.path.join(pack, "package.json"), encoding="utf-8").read()
text = re.sub(r",(\s*[\]}])", r"\1", re.sub(r"^\s*//.*$", "", text, flags=re.M))
info = json.loads(text)
out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(REPO, "gungnir", "dist", "%s-%s.zip" % (info["id"], info["version"]))
os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)

with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for r in files:
        z.write(os.path.join(pack, r), name + "/" + r)
left = git("ls-files", "--others", "--exclude-standard", "--", pack).split()
print("%s: %d files, %d KiB; left out %d untracked or ignored files (game assets)" %
      (out, len(files), os.path.getsize(out) // 1024, len(git("ls-files", "--others", "--ignored", "--exclude-standard", "--", pack).split())))
if left:
    print("note: untracked files not ignored either, also left out:", ", ".join(left))
