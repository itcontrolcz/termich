#!/usr/bin/env python3
"""Verify a Sparkle archive using only its public key (never reads Keychain)."""
import base64
import pathlib
import subprocess
import sys
import tempfile

if len(sys.argv) != 4:
    raise SystemExit('Usage: verify-update.py PUBLIC_KEY SIGNATURE ARCHIVE')
public, signature, archive = sys.argv[1:]
with tempfile.TemporaryDirectory(prefix='termich-verify.') as temporary:
    root = pathlib.Path(temporary)
    if sys.platform == 'darwin':
        subprocess.run(['swift', '-module-cache-path', temporary, str(pathlib.Path(__file__).with_suffix('.swift')), public, signature, archive], check=True)
    else:
        key = base64.b64decode(public, validate=True)
        sig = base64.b64decode(signature, validate=True)
        if len(key) != 32 or len(sig) != 64:
            raise SystemExit('Invalid Ed25519 public key or signature')
        # RFC 8410 SubjectPublicKeyInfo prefix for Ed25519.
        (root / 'public.der').write_bytes(bytes.fromhex('302a300506032b6570032100') + key)
        (root / 'signature').write_bytes(sig)
        subprocess.run(['openssl', 'pkeyutl', '-verify', '-pubin', '-keyform', 'DER', '-inkey', str(root / 'public.der'), '-rawin', '-in', archive, '-sigfile', str(root / 'signature')], check=True)
