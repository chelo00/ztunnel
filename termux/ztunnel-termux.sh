#!/data/data/com.termux/files/usr/bin/bash
if [ ! -t 0 ] && [ -r /dev/tty ]; then exec < /dev/tty; fi

N='\033[0m'
V='\033[38;5;141m'
C='\033[38;5;81m'
M='\033[38;5;84m'
E='\033[38;5;203m'
A='\033[38;5;221m'
S='\033[38;5;242m'
W='\033[1;37m'

REPO_RAW="https://raw.githubusercontent.com/chelo00/ztunnel/main"
CONF="$HOME/.ztunnel.conf"
STATE="$HOME/.ztunnel.state"
TOP="${S}╭─────────────────────────────────────────────${N}"
MID="${S}├─────────────────────────────────────────────${N}"
BOT="${S}╰─────────────────────────────────────────────${N}"
BAR="${S}│${N}"

cargar_conf() {
  if [ ! -f "$CONF" ]; then
    cat << 'TCFG_EOF' > "$CONF"
VPS_IP="167.148.33.22"
DOMAIN="dns2.matrix00.com"
LOCAL_PORT="51820"
TCFG_EOF
  fi
  source "$CONF"
}

guardar_conf() {
  cat << TCFG_EOF > "$CONF"
VPS_IP="$VPS_IP"
DOMAIN="$DOMAIN"
LOCAL_PORT="$LOCAL_PORT"
TCFG_EOF
}

limpiar_local() {
  if [ -f "$STATE" ]; then
    OLD_PID=$(cut -d: -f1 "$STATE" 2>/dev/null)
    [ -n "$OLD_PID" ] && kill -9 "$OLD_PID" 2>/dev/null || true
    rm -f "$STATE"
  fi
  pkill -f "zt_b32.py|zt_bin.py|dns_wg_client.py|dns_wg_b32.py|dns_wg_bin.py" 2>/dev/null || true
  sleep 0.2
}

estado_puente() {
  if [ -f "$STATE" ]; then
    local PID MODE
    IFS=: read -r PID MODE < "$STATE"
    if [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null; then
      echo -e "${M}● ${MODE} (:${LOCAL_PORT})${N}"
      return
    fi
    rm -f "$STATE"
  fi
  echo -e "${S}○ Detenido${N}"
}

generar_clientes() {
  cargar_conf
  cat << 'PY_T_B32' > "$HOME/.zt_b32.py"
import base64, os, select, socket, struct, sys, time

VPS_IP = sys.argv[1]
DOMAIN_STR = sys.argv[2]
LOCAL_PORT = int(sys.argv[3])
SERVER = (VPS_IP, 53)
DOMAIN = b"".join(bytes([len(p)]) + p.encode() for p in DOMAIN_STR.strip(".").split(".")) + b"\x00"

loc = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
loc.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4194304)
loc.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 4194304)
loc.bind(("127.0.0.1", LOCAL_PORT))

ext = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
ext.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4194304)
ext.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 4194304)

t0 = time.time()
ping_pkt = os.urandom(2) + b"\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00\x04ping" + DOMAIN + b"\x00\x10\x00\x01"
ext.sendto(ping_pkt, SERVER)
ext.settimeout(3.0)
try:
    pong, _ = ext.recvfrom(512)
    if b"pong" in pong:
        print(f"✔ VPS {VPS_IP} ({DOMAIN_STR}) OK en {int((time.time()-t0)*1000)} ms. Enciende WireGuard (MTU 850).")
    else:
        print("! Respuesta inesperada (verifica Opcion 1 en tu VPS).")
except socket.timeout:
    print("✖ Sin respuesta en UDP 53 (apaga Wi-Fi y activa Opcion 1 en la VPS).")
ext.settimeout(None)

wg_app = None
msg_id = 0
last_rx = 0.0
rx_ok = False
inflight = {}

def send_label(label_bytes, is_poll=False):
    txid = os.urandom(2)
    qname = bytes([len(label_bytes)]) + label_bytes + DOMAIN
    pkt = txid + b"\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00" + qname + b"\x00\x10\x00\x01"
    ext.sendto(pkt, SERVER)
    if is_poll:
        inflight[txid] = time.time()

def send_poll():
    send_label(b"poll" + os.urandom(2).hex().encode(), is_poll=True)

def send_dns_frame(frame):
    b32 = base64.b32encode(frame).decode("ascii").rstrip("=").lower().encode()
    send_label(b32, is_poll=False)

while True:
    r, _, _ = select.select([loc, ext], [], [], 0.015)
    now = time.time()
    for k in [k for k, ts in inflight.items() if now - ts > 0.55]:
        del inflight[k]
    if loc in r:
        data, addr = loc.recvfrom(2048)
        wg_app = addr
        chunks = [data[i:i+35] for i in range(0, len(data), 35)] or [b""]
        msg_id = (msg_id + 1) & 0xFFFF
        for idx, ch in enumerate(chunks):
            send_dns_frame(struct.pack("!HBB", msg_id, idx, len(chunks)) + ch)
    if ext in r:
        resp, _ = ext.recvfrom(2048)
        inflight.pop(resp[:2], None)
        if wg_app and len(resp) > 24:
            i = 12
            while i < len(resp) and resp[i] != 0:
                i += 1 + resp[i]
            i += 15
            if i + 2 <= len(resp):
                rdlen = int.from_bytes(resp[i:i+2], "big")
                i += 2
                end = min(i + rdlen, len(resp))
                out = bytearray()
                while i < end:
                    ln = resp[i]
                    out.extend(resp[i+1:i+1+ln])
                    i += 1 + ln
                if out and out != b"pong":
                    last_rx = now
                    if not rx_ok:
                        print("● Tunel WireGuard Base32 conectado!")
                        rx_ok = True
                    pos = 0
                    while pos + 2 <= len(out):
                        plen = int.from_bytes(out[pos:pos+2], "big")
                        pos += 2
                        if pos + plen <= len(out):
                            loc.sendto(bytes(out[pos:pos+plen]), wg_app)
                        pos += plen
    if wg_app and loc not in r:
        target = 8 if (now - last_rx < 3.5) else 2
        sent = 0
        while len(inflight) < target and sent < 3:
            send_poll()
            sent += 1
PY_T_B32

  cat << 'PY_T_BIN' > "$HOME/.zt_bin.py"
import os, select, socket, sys, time

VPS_IP = sys.argv[1]
DOMAIN_STR = sys.argv[2]
LOCAL_PORT = int(sys.argv[3])
SERVER = (VPS_IP, 53)
DOM = b"".join(bytes([len(p)]) + p.encode() for p in DOMAIN_STR.strip(".").split(".")) + b"\x00"

loc = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
loc.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4194304)
loc.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 4194304)
loc.bind(("127.0.0.1", LOCAL_PORT))

ext = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
ext.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4194304)
ext.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 4194304)

def build_q(label, payload=b""):
    txid = os.urandom(2)
    qname = bytes([len(label)]) + label + DOM
    pkt = txid + b"\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00" + qname + b"\x00\x10\x00\x01" + payload
    return txid, pkt

def unwrap_down(resp):
    i = 12
    while i < len(resp) and resp[i] != 0:
        i += 1 + resp[i]
    i += 15
    if i + 2 > len(resp):
        return b""
    rdlen = int.from_bytes(resp[i:i+2], "big")
    i += 2
    end = min(i + rdlen, len(resp))
    out = bytearray()
    while i < end:
        ln = resp[i]
        out.extend(resp[i+1:i+1+ln])
        i += 1 + ln
    return bytes(out)

ext.settimeout(2.5)
t0 = time.time()
try:
    _, ping_pkt = build_q(b"ping", b"A" * 400)
    ext.sendto(ping_pkt, SERVER)
    r, _ = ext.recvfrom(4096)
    if unwrap_down(r).startswith(b"PONG:"):
        print(f"✔ VPS Binario {VPS_IP} ({DOMAIN_STR}) OK en {int((time.time()-t0)*1000)} ms. Enciende WireGuard (MTU 880).")
    else:
        print("! Respuesta inesperada (verifica Opcion 2 en tu VPS).")
except Exception:
    print("✖ Sin respuesta en UDP 53 (apaga Wi-Fi y activa Opcion 2 en la VPS).")
ext.settimeout(None)

wg_app = None
inflight = {}
last_rx = 0.0
last_tx = 0.0
last_poll = 0.0
rx_ok = False

def send_poll():
    global last_poll
    txid, pkt = build_q(b"p" + os.urandom(2).hex().encode())
    try:
        ext.sendto(pkt, SERVER)
        now = time.time()
        inflight[txid] = now
        last_poll = now
    except OSError:
        pass

while True:
    r, _, _ = select.select([loc, ext], [], [], 0.02)
    now = time.time()
    for k in [k for k, ts in inflight.items() if now - ts > 1.0]:
        del inflight[k]
    if loc in r:
        try:
            data, addr = loc.recvfrom(4096)
            wg_app = addr
            last_tx = now
            _, pkt = build_q(b"d" + os.urandom(2).hex().encode(), data)
            ext.sendto(pkt, SERVER)
        except OSError:
            pass
    if ext in r:
        try:
            resp, _ = ext.recvfrom(4096)
        except OSError:
            resp = b""
        if len(resp) > 24:
            inflight.pop(resp[:2], None)
            out = unwrap_down(resp)
            if wg_app and out and not out.startswith(b"PONG:"):
                last_rx = now
                if not rx_ok:
                    print("● Tunel WireGuard Binario conectado!")
                    rx_ok = True
                pos = 0
                while pos + 2 <= len(out):
                    plen = int.from_bytes(out[pos:pos+2], "big")
                    pos += 2
                    if plen > 0 and pos + plen <= len(out):
                        try:
                            loc.sendto(bytes(out[pos:pos+plen]), wg_app)
                        except OSError:
                            pass
                    pos += plen
    if wg_app:
        active = (now - last_rx < 2.5) or (now - last_tx < 2.5)
        target = 8 if active else 1
        gap = 0.012 if active else 0.45
        if len(inflight) < target and (now - last_poll >= gap):
            send_poll()
PY_T_BIN
}

mostrar_header() {
  clear
  cargar_conf
  echo -e "$TOP"
  echo -e "${BAR}  ${V}◈${N} ${W}Z-TUNNEL MOBILE${N}  ${S}·${N}  ${C}Termux Bridge${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}VPS IP${N}  ${M}${VPS_IP}${N}   ${S}Local${N} ${W}:${LOCAL_PORT}${N}"
  echo -e "${BAR}  ${S}DNS NS${N}  ${A}${DOMAIN}${N}"
  echo -e "${BAR}  ${S}Estado${N}  $(estado_puente)"
  echo -e "$BOT"
}

ejecutar_puente() {
  local MODO="$1" SCRIPT="$2"
  generar_clientes
  termux-wake-lock 2>/dev/null || true
  limpiar_local
  echo -e "\n  ${C}Iniciando ${MODO}... (Ctrl+C para detener)${N}\n"
  python3 -u "$SCRIPT" "$VPS_IP" "$DOMAIN" "$LOCAL_PORT" &
  local ZPID=$!
  echo "${ZPID}:${MODO}" > "$STATE"
  trap 'kill -9 $ZPID 2>/dev/null || true; rm -f "$STATE"; trap - INT TERM' INT TERM
  wait "$ZPID" 2>/dev/null || true
  rm -f "$STATE"
  trap - INT TERM
}

while true; do
  mostrar_header
  echo -e "  ${C}1${N} ${S}›${N} ${W}Iniciar WG Base32 Turbo${N}   ${S}(VPS #1 · MTU 850)${N}"
  echo -e "  ${C}2${N} ${S}›${N} ${W}Iniciar WG Binario 1-a-1${N}  ${S}(VPS #2 · MTU 880)${N}"
  echo -e "  ${C}3${N} ${S}›${N} ${W}Cambiar IP VPS y Dominio${N}  ${S}(Guardado)${N}"
  echo -e "  ${C}4${N} ${S}›${N} ${W}Actualizar desde GitHub${N}   ${S}(chelo00)${N}"
  echo -e "  ${E}5${N} ${S}›${N} Detener puente y liberar puerto ${LOCAL_PORT}"
  echo -e "  ${S}0 › Salir${N}\n"
  echo -ne "  ${V}❯${N} "
  read -r OP || exit 0
  case "$OP" in
    1) ejecutar_puente "Base32" "$HOME/.zt_b32.py" ;;
    2) ejecutar_puente "Binario" "$HOME/.zt_bin.py" ;;
    3)
      echo -ne "\n  ${W}Nueva IP VPS ${S}[$VPS_IP]${W}: ${N}"; read -r NIP || exit 0
      [ -n "$NIP" ] && VPS_IP="$NIP"
      echo -ne "  ${W}Nuevo Dominio NS ${S}[$DOMAIN]${W}: ${N}"; read -r NDOM || exit 0
      [ -n "$NDOM" ] && DOMAIN="$NDOM"
      guardar_conf
      echo -e "  ${M}✔ Guardado: $VPS_IP / $DOMAIN${N}"
      sleep 1
      ;;
    4)
      echo -e "\n  ${C}Descargando ultima version desde GitHub...${N}"
      if curl -fsSL "$REPO_RAW/termux/ztunnel-termux.sh" -o "$PREFIX/bin/ztunnel.tmp"; then
        mv "$PREFIX/bin/ztunnel.tmp" "$PREFIX/bin/ztunnel"
        chmod +x "$PREFIX/bin/ztunnel"
        echo -e "  ${M}✔ Actualizado. Reiniciando...${N}"
        sleep 1
        exec "$PREFIX/bin/ztunnel"
      else
        rm -f "$PREFIX/bin/ztunnel.tmp"
        echo -e "  ${E}✖ Sin conexion a GitHub.${N}"
        sleep 1
      fi
      ;;
    5)
      limpiar_local
      echo -e "\n  ${M}✔ Puente detenido y puerto $LOCAL_PORT libre.${N}"
      sleep 1
      ;;
    0) clear; exit 0 ;;
  esac
done
