#!/usr/bin/env python3
"""Generate an update feed with a signed archive. Private signing material stays in Keychain."""
import argparse
import datetime
import email.utils
import pathlib
import plistlib
import re
import subprocess
import xml.etree.ElementTree as ET
import zipfile
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
SPARKLE = 'http://www.andymatuschak.org/xml-namespaces/sparkle'
ET.register_namespace('sparkle', SPARKLE)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('version')
    parser.add_argument('archive', type=pathlib.Path)
    parser.add_argument('sign_update', nargs='?', type=pathlib.Path)
    parser.add_argument('--signature-file', type=pathlib.Path)
    args = parser.parse_args()
    if not re.fullmatch(r'\d+\.\d+\.\d+', args.version):
        parser.error('Expected a semantic version such as 0.11.0')
    archive = args.archive.resolve()
    signer = args.sign_update.resolve() if args.sign_update else None
    with zipfile.ZipFile(archive) as package:
        info = plistlib.loads(package.read('Termich.app/Contents/Info.plist'))
    if info.get('CFBundleIdentifier') != 'cz.itcontrol.termich' or info.get('CFBundleShortVersionString') != args.version:
        parser.error('Archive bundle identifier/version does not match Termich and the requested version')
    build = info['CFBundleVersion']
    if not build.isdigit():
        parser.error('CFBundleVersion must be numeric')
    def run(*arguments):
        return subprocess.check_output([str(signer), '--account', 'cz.itcontrol.termich.updates', *map(str, arguments)], text=True).strip()
    if args.signature_file:
        signature = args.signature_file.read_text().strip()
    elif signer:
        signature = run('-p', archive)
    else:
        parser.error('Provide --signature-file or a local Sparkle signing tool')
    # Verify using only the public key; avoid a second Keychain prompt.
    with tempfile.TemporaryDirectory(prefix='termich-verify.') as cache:
        subprocess.run(['swift', '-module-cache-path', cache, str(ROOT / 'scripts/verify-update.swift'), info['SUPublicEDKey'], signature, str(archive)], check=True)
    feed = ROOT / 'appcast.xml'
    if feed.exists():
        tree = ET.parse(feed)
        channel = tree.getroot().find('channel')
        if channel is None:
            parser.error('Existing feed has no channel')
        for item in list(channel.findall('item')):
            old = item.findtext('{' + SPARKLE + '}version')
            if old == build:
                channel.remove(item)
            elif old and old.isdigit() and int(old) > int(build):
                parser.error('Refusing to publish an older build over a newer feed')
    else:
        tree = ET.ElementTree(ET.Element('rss', version='2.0'))
        channel = ET.SubElement(tree.getroot(), 'channel')
        ET.SubElement(channel, 'title').text = 'Termich Updates'
        ET.SubElement(channel, 'link').text = 'https://github.com/itcontrolcz/termich'
        ET.SubElement(channel, 'description').text = 'Termich for macOS'
        ET.SubElement(channel, 'language').text = 'en'
    item = ET.Element('item')
    ET.SubElement(item, 'title').text = 'Termich ' + args.version
    ET.SubElement(item, 'pubDate').text = email.utils.format_datetime(datetime.datetime.now(datetime.timezone.utc))
    ET.SubElement(item, '{' + SPARKLE + '}version').text = build
    ET.SubElement(item, '{' + SPARKLE + '}shortVersionString').text = args.version
    ET.SubElement(item, '{' + SPARKLE + '}minimumSystemVersion').text = '13.0.0'
    ET.SubElement(item, '{' + SPARKLE + '}hardwareRequirements').text = 'arm64'
    ET.SubElement(item, 'description', {'{' + SPARKLE + '}format': 'markdown'}).text = (ROOT / 'Resources/ReleaseNotes/en.md').read_text()
    ET.SubElement(item, 'enclosure', {
        'url': 'https://github.com/itcontrolcz/termich/releases/download/v' + args.version + '/Termich-' + args.version + '-macOS-arm64.zip',
        '{' + SPARKLE + '}edSignature': signature,
        '{' + SPARKLE + '}os': 'macos',
        'length': str(archive.stat().st_size),
        'type': 'application/octet-stream',
    })
    channel.insert(list(channel).index(channel.find('item')) if channel.find('item') is not None else len(channel), item)
    ET.indent(tree, space='  ')
    pending = ROOT / '.appcast-pending.xml'
    try:
        tree.write(pending, encoding='utf-8', xml_declaration=True)
        pending.replace(feed)
    finally:
        pending.unlink(missing_ok=True)
    print('Appcast with signed archive ready: ' + str(feed))

if __name__ == '__main__':
    main()
