#!/data/data/com.termux/files/usr/bin/bash
set -e
REPO_RAW="https://raw.githubusercontent.com/chelo00/ztunnel/main"
DPKG_OPTS='-o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold'

echo "[1/3] Actualizando lista de paquetes en Termux..."
pkg update -y $DPKG_OPTS >/dev/null 2>&1 || true

echo "[2/3] Instalando Python y dependencias necesarias..."
pkg install -y $DPKG_OPTS python curl procps termux-api >/dev/null 2>&1 || {
  command -v python3 >/dev/null 2>&1 || pkg install -y python
  command -v curl >/dev/null 2>&1 || pkg install -y curl
}

echo "[3/3] Descargando Z-TUNNEL MOBILE..."
curl -fsSL "$REPO_RAW/termux/ztunnel-termux.sh" -o "$PREFIX/bin/ztunnel"
chmod +x "$PREFIX/bin/ztunnel"

echo "✔ Instalacion completa. Iniciando Z-TUNNEL..."
if [ -r /dev/tty ]; then
  exec "$PREFIX/bin/ztunnel" < /dev/tty
else
  exec "$PREFIX/bin/ztunnel"
fi
