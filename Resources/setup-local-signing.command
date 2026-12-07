#!/bin/zsh
# Opt-in setup: a private local identity, not a Developer ID or a trusted CA.
set -eu
umask 077
configuration_directory="$HOME/Library/Application Support/Termich"
configuration="$configuration_directory/local-signing.plist"
if [[ $# != 0 ]]; then
  print -u2 'Usage: ./scripts/setup-local-signing.command'
  exit 2
fi
if [[ -f "$configuration" ]]; then
  print 'Termich already has a local signing identity. Reusing the existing identity preserves app permissions.'
  exit 0
fi
bootstrap_directory=$(mktemp -d "${TMPDIR:-/private/tmp}/termich-local-signing.XXXXXX")
trap 'rm -rf -- "$bootstrap_directory"' EXIT INT TERM
certificate_name="Termich Local Build $(/usr/bin/uuidgen)"
bootstrap_password=$(/usr/bin/uuidgen)
cat > "$bootstrap_directory/certificate.cnf" <<EOF
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=$certificate_name
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
EOF
/usr/bin/openssl req -new -newkey rsa:3072 -x509 -days 3650 -sha256 -passout "pass:$bootstrap_password" \
  -config "$bootstrap_directory/certificate.cnf" \
  -keyout "$bootstrap_directory/key.pem" -out "$bootstrap_directory/cert.pem" >/dev/null 2>&1
/usr/bin/openssl pkcs12 -export -inkey "$bootstrap_directory/key.pem" -passin "pass:$bootstrap_password" \
  -in "$bootstrap_directory/cert.pem" -out "$bootstrap_directory/identity.p12" \
  -passout "pass:$bootstrap_password"
keychain=$(/usr/bin/security default-keychain -d user | /usr/bin/sed -E 's/^[[:space:]]*"//;s/"[[:space:]]*$//')
/usr/bin/security import "$bootstrap_directory/identity.p12" -k "$keychain" \
  -P "$bootstrap_password" -T /usr/bin/codesign
fingerprint=$(/usr/bin/openssl x509 -in "$bootstrap_directory/cert.pem" -noout -fingerprint -sha1 | /usr/bin/sed 's/.*=//;s/://g')
case "$fingerprint" in *[!0-9A-Fa-f]*|'') exit 2;; esac
[[ ${#fingerprint} -eq 40 ]] || exit 2
mkdir -p "$configuration_directory"
temporary_configuration="$configuration_directory/.local-signing.$(/usr/bin/uuidgen).plist"
/usr/libexec/PlistBuddy -c "Add :IdentitySHA1 string $fingerprint" "$temporary_configuration"
/usr/libexec/PlistBuddy -c "Add :CertificateName string $certificate_name" "$temporary_configuration"
chmod 600 "$temporary_configuration"
mv "$temporary_configuration" "$configuration"
print 'Local signing is configured. The private key remains in your Keychain.'
print 'The next Homebrew build will use this identity. The running app was not modified.'
print 'macOS can ask once more for folder access when switching from ad-hoc signing.'
