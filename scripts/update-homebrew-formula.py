#!/usr/bin/env python3
"""Pin the Homebrew source build to an immutable release archive."""
import argparse
import hashlib
import pathlib
import re
import urllib.request

root = pathlib.Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('version')
args = parser.parse_args()
if not re.fullmatch(r'\d+\.\d+\.\d+', args.version):
    parser.error('Expected a semantic version')
url = 'https://github.com/itcontrolcz/termich/archive/refs/tags/v' + args.version + '.tar.gz'
with urllib.request.urlopen(url, timeout=60) as response:
    digest = hashlib.sha256()
    while True:
        chunk = response.read(1024 * 1024)
        if not chunk:
            break
        digest.update(chunk)
formula = (root / 'packaging/termich.rb.in').read_text().replace('@VERSION@', args.version).replace('@SHA256@', digest.hexdigest())
(root / 'Formula').mkdir(exist_ok=True)
(root / 'Formula/termich.rb').write_text(formula)
print('Pinned Homebrew source archive:', args.version, digest.hexdigest())
