# pack.py <build> <ziel.ipa> : neueste Spielversion in die fertige App-Hülle (ios/shell.zip) legen. Läuft auf jedem Linux, einen Mac braucht nur die Hülle selbst.
# Gibt die Versionsnummer aus. Aufgerufen von .github/workflows/ios.yml
import hashlib, json, os, plistlib, re, shutil, subprocess, sys, tempfile
B, OUT = sys.argv[1], os.path.abspath(sys.argv[2])
HERE = os.path.dirname(os.path.abspath(__file__))
show = lambda f: subprocess.run(['git', 'show', 'HEAD:' + f], capture_output=True, check=True).stdout
v = [x for x in json.loads(show('versions.json')) if x.get('file')][-1]['v']
l = show(f'games/v{v}.html').decode()
n, size, h = int(re.search(r'const N=(\d+)', l)[1]), int(re.search(r'S=(\d+)', l)[1]), re.search(r"\.txt\?([0-9a-f]{8})'", l)[1]
b = b''.join(show(f'games/v{v}.{i}.txt') for i in range(1, n + 1))
assert len(b) == size and hashlib.sha256(b).hexdigest().startswith(h), 'parts do not match'
d = tempfile.mkdtemp()
subprocess.run(['unzip', '-q', os.path.join(HERE, 'shell.zip'), '-d', d], check=True)
app = os.path.join(d, 'Payload/FRONTLESS.app')
open(os.path.join(app, 'game.html'), 'wb').write(b)
p = os.path.join(app, 'Info.plist')
with open(p, 'rb') as f: info = plistlib.load(f)
info.update(CFBundleShortVersionString=v, CFBundleVersion=B)
with open(p, 'wb') as f: plistlib.dump(info, f, fmt=plistlib.FMT_BINARY)
os.chmod(os.path.join(app, 'FRONTLESS'), 0o755)
if os.path.exists(OUT): os.remove(OUT)
subprocess.run(['zip', '-qry', OUT, 'Payload'], cwd=d, check=True)
shutil.rmtree(d)
print(v)
