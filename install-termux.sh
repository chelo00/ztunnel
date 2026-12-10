#!/data/data/com.termux/files/usr/bin/bash
set -e
REPO_RAW="https://raw.githubusercontent.com/chelo00/ztunnel/main"
pkg update -y >/dev/null 2>&1 || true
pkg install -y python curl >/dev/null 2>&1 || true
echo "Instalando Z-TUNNEL en Termux..."
curl -fsSL "$REPO_RAW/termux/ztunnel-termux.sh" -o "$PREFIX/bin/ztunnel"
chmod +x "$PREFIX/bin/ztunnel"
echo "Listo. Abriendo Z-TUNNEL..."
exec "$PREFIX/bin/ztunnel" < /dev/tty
