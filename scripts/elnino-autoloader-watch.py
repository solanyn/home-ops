import json, urllib.request, hashlib, os, sys

API = 'https://api.github.com/repos/eymenhuda/elnino-autoloader/releases/latest'
CAT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'ps5', 'payloads', 'elnino-autoloader.json')

def main():
    req = urllib.request.Request(API, headers={'Accept': 'application/vnd.github+json', 'User-Agent': 'hermes-elnino-release-watch'})
    with urllib.request.urlopen(req, timeout=30) as r:
        release = json.load(r)
    tag = release.get('tag_name', '')
    version = tag.removeprefix('elnino-')
    asset = next((a for a in release.get('assets', []) if a.get('name') == 'eymenhuda-elninoautoloader.elf'), None)
    if not asset:
        raise RuntimeError(f'{tag}: expected ELF asset missing')
    with urllib.request.urlopen(asset['browser_download_url'], timeout=120) as r:
        data = r.read()
    digest = hashlib.sha256(data).hexdigest()
    with open(CAT) as f:
        catalog = json.load(f)
    p = next(x for x in catalog['payloads'] if x['id'] == 'elnino-autoloader')
    changed = p.get('version') != version or p.get('checksum') != digest or p.get('url') != asset['browser_download_url']
    if not changed:
        return
    p.update({'version': version, 'url': asset['browser_download_url'], 'checksum': digest,
              'last_update': release.get('published_at', '')[:10],
              'description': (release.get('body') or 'Offline ElNino autoloader installer').splitlines()[0][:300]})
    tmp = CAT + '.tmp'
    with open(tmp, 'w') as f:
        json.dump(catalog, f, indent=2)
        f.write('\n')
    os.replace(tmp, CAT)
    print(f'ElNino installer update: {version} (sha256 {digest[:16]}). Payload Manager catalogue updated; refresh repositories and install the new repo/elnino-autoloader payload on the PS5.')

try:
    main()
except Exception as e:
    print(f'ElNino release check failed: {type(e).__name__}: {e}')
    sys.exit(1)
