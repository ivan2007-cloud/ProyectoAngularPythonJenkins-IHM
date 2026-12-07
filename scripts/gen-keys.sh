#!/bin/bash
# Genera el par de claves SSH que Jenkins usará para desplegar.
set -e
cd "$(dirname "$0")/.."
mkdir -p keys
if [ ! -f keys/id_ed25519 ]; then
  ssh-keygen -t ed25519 -N "" -C "jenkins-deploy" -f keys/id_ed25519
fi
echo "Clave publica (se monta en los servidores): keys/id_ed25519.pub"
echo "Clave privada (hay que pegarla en Jenkins como credencial): keys/id_ed25519"
