#!/data/data/com.termux/files/usr/bin/bash
set -e
REPO_RAW="https://raw.githubusercontent.com/chelo00/ztunnel/main"
echo "Instalando Z-TUNNEL en Termux..."
command -v curl >/dev/null 2>&1 || pkg install -y curl
command -v python3 >/dev/null 2>&1 || pkg install -y python
curl -fsSL "$REPO_RAW/termux/ztunnel-termux.sh" -o "$PREFIX/bin/ztunnel"
chmod +x "$PREFIX/bin/ztunnel"
echo "Listo. Abriendo Z-TUNNEL..."
if [ -r /dev/tty ]; then
  exec "$PREFIX/bin/ztunnel" < /dev/tty
else
  exec "$PREFIX/bin/ztunnel"
fi
