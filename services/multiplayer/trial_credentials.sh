#!/usr/bin/env bash
# Run only inside the private fixture directory. Issue four short-lived
# pilot certificates. No CA key or relay key goes in an invitation.
set -euo pipefail
umask 077
request=(-sha256 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -pkeyopt ec_param_enc:named_curve -nodes)
openssl req -x509 "${request[@]}" -days 1 -subj '/CN=OpenRC Club trial' \
    -addext 'basicConstraints=critical,CA:true' -keyout ca.key -out ca.pem
for name in server pilot pilot2 pilot3 pilot4; do
    if [[ $name == server ]]; then
        purpose=serverAuth
        cn=relay.openrc.test
    else
        purpose=clientAuth
        cn=$name.openrc.test
    fi
    openssl req -new "${request[@]}" -subj "/CN=$cn" -keyout "$name.key" -out "$name.csr"
    printf 'subjectAltName=DNS:%s\nextendedKeyUsage=%s\nbasicConstraints=CA:false\n' "$cn" "$purpose" >leaf.cnf
    openssl x509 -req -sha256 -in "$name.csr" -CA ca.pem -CAkey ca.key -CAcreateserial -days 1 \
        -extfile leaf.cnf -out "$name.pem"
    openssl x509 -in "$name.pem" -outform DER -out "$name.der"
done
for id in 1 2 3 4; do
    key=pilot$id
    if [[ $id == 1 ]]; then key=pilot; fi
    mkdir "pilot$id"
    cp ca.pem server.der "pilot$id/"
    cp "$key.key" "pilot$id/pilot.key"
    cp "$key.pem" "pilot$id/pilot.pem"
done

# The isolated echo also tests a wrong CA, a wrong purpose and an expired leaf.
if [[ ${1:-} != --negative-tests ]]; then exit 0; fi
openssl req -x509 -sha256 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -pkeyopt ec_param_enc:named_curve \
    -nodes -days 1 -subj '/CN=Untrusted test CA' -addext 'basicConstraints=critical,CA:true' \
    -keyout other.key -out other.pem
printf 'subjectAltName=DNS:relay.openrc.test\nextendedKeyUsage=clientAuth\nbasicConstraints=CA:false\n' >leaf.cnf
openssl x509 -req -sha256 -in server.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 1 \
    -extfile leaf.cnf -out client-only.pem
# Fixed past dates also work with LibreSSL, which disallows negative days.
touch ca-index
echo 01 > ca-serial
cat > expired.cnf <<'CONFIG'
[ca]
default_ca = test
[test]
database = ca-index
new_certs_dir = .
serial = ca-serial
certificate = ca.pem
private_key = ca.key
default_md = sha256
policy = subject
x509_extensions = leaf
[subject]
commonName = supplied
[leaf]
subjectAltName = DNS:relay.openrc.test
extendedKeyUsage = serverAuth
basicConstraints = CA:false
CONFIG
openssl ca -config expired.cnf -batch -notext -in server.csr -out expired.pem \
    -startdate 200101000000Z -enddate 200102000000Z

# The echo repeats the handshake before, during and after a CA change.
# Use a different root and a new relay key with the same expected name.
openssl req -x509 "${request[@]}" -days 1 -subj '/CN=OpenRC Club successor' \
    -addext 'basicConstraints=critical,CA:true' -keyout next-ca.key -out next-ca.pem
openssl req -new "${request[@]}" -subj '/CN=relay.openrc.test' -keyout next.key -out next.csr
printf 'subjectAltName=DNS:relay.openrc.test\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:false\n' >leaf.cnf
openssl x509 -req -sha256 -in next.csr -CA next-ca.pem -CAkey next-ca.key -CAcreateserial -days 1 \
    -extfile leaf.cnf -out next.pem
cat ca.pem next-ca.pem >overlap.pem
