# source.py <version> <build> <ipa> : trägt die neue App-Datei in die AltStore-Quelle ios/apps.json ein. Aufgerufen von .github/workflows/ios.yml
import datetime, json, os, subprocess, sys
V, B, IPA = sys.argv[1:4]
REPO = os.environ.get('GITHUB_REPOSITORY', 'frontless-beta/frontless-beta.github.io')
SITE, FILE, KEEP = 'https://frontless-beta.github.io/', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'apps.json'), 5
show = lambda f: json.loads(subprocess.run(['git', 'show', 'HEAD:' + f], capture_output=True, check=True).stdout)
N = show('patchnotes.json').get(V, {})
text = '\n'.join('• ' + x['en'][0] for k in ('new', 'better', 'fixed', 'removed') for x in N.get(k, []))[:1500] or 'FRONTLESS v' + V
old = json.load(open(FILE, encoding='utf-8'))['apps'][0]['versions'] if os.path.exists(FILE) else []
new = {'version': V, 'buildVersion': B, 'marketingVersion': V, 'date': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'), 'localizedDescription': text,
       'downloadURL': f'https://github.com/{REPO}/releases/download/ios-v{V}/FRONTLESS.ipa', 'size': os.path.getsize(IPA), 'minOSVersion': '15.0'}
L = [new] + [v for v in old if v['version'] != V]
app = {'name': 'FRONTLESS', 'bundleIdentifier': 'io.github.frontlessbeta.frontless', 'developerName': 'FRONTLESS', 'subtitle': 'Wheelies, stunts and way too much throttle.',
       'localizedDescription': 'FRONTLESS is a stunt game about one thing: keeping the front wheel up.\n\n• Motorbikes, e-bikes and e-scooters, or build your own\n• Tricks like Hand Drag, Seat Stand and Stem Foot\n• Jobs, police chases and up to four friends in one room\n\nThe whole game is inside the app and works without internet. New versions load by themselves.',
       'iconURL': SITE + 'assets/icon-512.png', 'tintColor': '#F0B51F', 'category': 'games',
       'screenshots': [{'imageURL': f'{SITE}ios/shot{i}.jpg', 'width': 1688, 'height': 780} for i in (1, 2, 3)],
       'versions': L[:KEEP], 'appPermissions': {'entitlements': [], 'privacy': {}}}
src = {'name': 'FRONTLESS', 'subtitle': 'The wheelie game', 'description': 'The official source for FRONTLESS on iPhone and iPad. New versions show up here by themselves.', 'iconURL': SITE + 'assets/icon-512.png',
       'headerURL': SITE + 'assets/share3.jpg', 'website': SITE, 'tintColor': '#F0B51F', 'nsfw': False, 'featuredApps': [app['bundleIdentifier']], 'apps': [app], 'news': []}
open(FILE, 'w', encoding='utf-8').write(json.dumps(src, ensure_ascii=False, indent=1) + '\n')
# Was nicht mehr in der Liste steht, kann der Workflow löschen
print(' '.join('ios-v' + v['version'] for v in L[KEEP:]))
