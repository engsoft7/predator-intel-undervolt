#!/bin/bash

set -euo pipefail

CONF=/etc/intel-undervolt.conf

if ! grep -q GenuineIntel /proc/cpuinfo; then
    echo "Este computador não tem processador Intel. Nada foi alterado." >&2
    exit 1
fi

echo "=== Instalando dependências ==="

sudo apt update
sudo apt install -y build-essential pkg-config git

echo "=== Baixando intel-undervolt ==="

TRABALHO="$(mktemp -d)"
trap 'rm -rf "${TRABALHO:?}"' EXIT

git clone --depth 1 https://github.com/kitsunyan/intel-undervolt.git "$TRABALHO/intel-undervolt"
cd "$TRABALHO/intel-undervolt"

echo "=== Compilando ==="

./configure
make

# Guarda a configuração que já existia antes de instalar por cima
if [ -f "$CONF" ]; then
    COPIA="$CONF.antes-$(date +%Y%m%d-%H%M%S)"
    sudo cp "$CONF" "$COPIA"
    echo "Configuração anterior guardada em $COPIA"
fi

sudo make install

echo "=== Configurando undervolt ==="

sudo tee "$CONF" > /dev/null <<EOF
undervolt 0 'CPU' -120
undervolt 1 'GPU' -50
undervolt 2 'CPU Cache' -120
undervolt 3 'System Agent' 0
undervolt 4 'Analog I/O' 0
EOF


echo "=== Criando serviço systemd ==="

# O processador esquece os valores ao suspender. Por isso o serviço roda
# no boot e também na volta da suspensão, e não usa RemainAfterExit, que
# faria o systemd considerar o serviço já ativo e não rodar de novo.
sudo tee /etc/systemd/system/intel-undervolt.service > /dev/null <<EOF
[Unit]
Description=Intel Undervolt
After=suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target

[Service]
Type=oneshot
ExecStart=/usr/bin/intel-undervolt apply

[Install]
WantedBy=multi-user.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target
EOF


echo "=== Ativando serviço ==="

sudo systemctl daemon-reload
sudo systemctl reenable intel-undervolt
sudo systemctl restart intel-undervolt


echo "=== Verificando ==="

sudo intel-undervolt read

echo "=== Finalizado ==="
echo "Teste a estabilidade antes de confiar no PC para trabalho (veja o README)."
