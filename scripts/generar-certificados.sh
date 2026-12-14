#!/usr/bin/env bash
set -euo pipefail

# Los contenedores usan otros UID para leer los archivos versionados.
# En Debian-Docker la umask del usuario no concede acceso a esos UID.
for dir in db/init nginx/conf.d php web; do
    find "$dir" -type d -not -path '*/.*' -exec chmod a+rx {} +
done
git ls-files -z --cached -- db/init nginx/conf.d php web |
    xargs -0 -r chmod a+r

# Guarda el certificado y su clave fuera del historial de Git.
mkdir -p nginx/certs
umask 077

# Un certificado autofirmado para los dos sitios de NovaHarvest y localhost.
MSYS2_ARG_CONV_EXCL='*' openssl req -x509 -nodes -newkey rsa:2048 -sha256 -days 400 \
    -subj '/CN=novaharvest.test' \
    -addext 'subjectAltName=DNS:novaharvest.test,DNS:blog.novaharvest.test,DNS:localhost' \
    -keyout nginx/certs/novaharvest.key \
    -out nginx/certs/novaharvest.crt
