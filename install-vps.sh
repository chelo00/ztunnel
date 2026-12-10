#!/usr/bin/env bash
if [ ! -t 0 ] && [ -r /dev/tty ]; then exec < /dev/tty; fi
set -e
REPO_RAW="https://raw.githubusercontent.com/chelo00/ztunnel/main"
echo "Instalando Z-TUNNEL en VPS..."
curl -fsSL "$REPO_RAW/vps/ztunnel.sh" -o /usr/local/bin/ztunnel
chmod +x /usr/local/bin/ztunnel
echo "Listo. Ejecuta: ztunnel"
exec /usr/local/bin/ztunnel
