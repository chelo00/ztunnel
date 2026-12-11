#!/usr/bin/env bash
if [ ! -t 0 ] && [ -r /dev/tty ]; then exec < /dev/tty; fi

# ===== ESTILO Z-TUNNEL (SLATE + VIOLET + CYAN + MINT) =====
N='\033[0m'
V='\033[38;5;141m'   # Violeta
C='\033[38;5;81m'    # Cian cielo
M='\033[38;5;84m'    # Menta (ON)
E='\033[38;5;203m'   # Coral (OFF/Error)
A='\033[38;5;221m'   # Ambar (Datos)
S='\033[38;5;242m'   # Gris pizarra (Bordes)
W='\033[1;37m'       # Blanco nitido

CONF="/etc/ztunnel.conf"
TOP="${S}╭─────────────────────────────────────────────${N}"
MID="${S}├─────────────────────────────────────────────${N}"
BOT="${S}╰─────────────────────────────────────────────${N}"
BAR="${S}│${N}"

cargar_conf() {
  if [ ! -f "$CONF" ]; then
    cat << 'CFG_EOF' > "$CONF"
DOMAIN="dns2.matrix00.com"
SSH_USER="tigo"
SSH_PASS="tigo2026"
DNSTT_MTU="512"
WG_MODE="none"
REPO_URL=""
CFG_EOF
  fi
  source "$CONF"
  VPS_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}')
  [ -z "$VPS_IP" ] && VPS_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
  [ -z "$VPS_IP" ] && VPS_IP="167.148.33.22"
}

guardar_conf() {
  cat << CFG_EOF > "$CONF"
DOMAIN="$DOMAIN"
SSH_USER="$SSH_USER"
SSH_PASS="$SSH_PASS"
DNSTT_MTU="$DNSTT_MTU"
WG_MODE="$WG_MODE"
REPO_URL="$REPO_URL"
CFG_EOF
}

pausa() {
  echo ""
  echo -ne "  ${S}Pulsa [Enter] para volver...${N}"
  read -r _
}

svc_on() { systemctl is-active --quiet "$1" 2>/dev/null; }
dot()    { [ "$1" = "1" ] && printf "${M}● ON ${N}" || printf "${S}○ OFF${N}"; }

st_wg_b32() { svc_on dns-wg.service && [ "$WG_MODE" = "base32" ] && echo 1 || echo 0; }
st_wg_bin() { svc_on dns-wg.service && [ "$WG_MODE" = "binario" ] && echo 1 || echo 0; }
st_dnstt()  { svc_on dnstt-tigo.service && echo 1 || echo 0; }
st_stunnel(){ svc_on stunnel-tigo.service && echo 1 || echo 0; }
st_drop()   { svc_on dropbear-tigo.service && echo 1 || echo 0; }
st_ssh_dir(){ grep -qE '^Port (53|853)$' /etc/ssh/sshd_config 2>/dev/null && echo 1 || echo 0; }
st_bbr()    { [ "$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null)" = "bbr" ] && echo 1 || echo 0; }

barra_ram() {
  local pct="$1"
  local llenos=$(( (pct + 5) / 10 ))
  [ "$llenos" -gt 10 ] && llenos=10
  local vacios=$(( 10 - llenos ))
  local b="" i
  for ((i=0; i<llenos; i++)); do b+="█"; done
  for ((i=0; i<vacios; i++)); do b+="░"; done
  printf "${C}%s${N} ${W}%s%%${N}" "$b" "$pct"
}

lbl_udp53() {
  if [ "$(st_wg_b32)" = "1" ]; then echo -e "${M}:53 WG-Base32${N}"
  elif [ "$(st_wg_bin)" = "1" ]; then echo -e "${M}:53 WG-Binario${N}"
  elif [ "$(st_dnstt)" = "1" ]; then echo -e "${M}:53 DNSTT${N}"
  elif ss -ulnp 2>/dev/null | grep -v '127.0.0.53' | grep -q ':53 '; then echo -e "${A}:53 Ocupado${N}"
  else echo -e "${S}Libre${N}"; fi
}

lbl_tcp53() {
  if [ "$(st_stunnel)" = "1" ]; then echo -e "${M}:53 SSL${N}"
  elif grep -q '^Port 53$' /etc/ssh/sshd_config 2>/dev/null; then echo -e "${M}:53 SSH${N}"
  else echo -e "${S}OFF${N}"; fi
}

lbl_tcp853() {
  if [ "$(st_stunnel)" = "1" ]; then echo -e "${M}:853 SSL${N}"
  elif grep -q '^Port 853$' /etc/ssh/sshd_config 2>/dev/null; then echo -e "${M}:853 SSH${N}"
  else echo -e "${S}OFF${N}"; fi
}

mostrar_header() {
  clear
  cargar_conf
  local OS_NAME MEM_PCT MEM_USO MEM_TOT CPU_PCT ONLINES WG_LBL DB_LBL BBR_DOT
  OS_NAME=$(. /etc/os-release 2>/dev/null && echo "$NAME $VERSION_ID" | cut -c1-16)
  [ -z "$OS_NAME" ] && OS_NAME="Ubuntu Linux"
  read -r MEM_TOT MEM_USO MEM_PCT <<< "$(free -m | awk '/Mem:/ {printf "%sM %sM %.0f", $2, $3, ($3/$2)*100}')"
  CPU_PCT=$(LC_ALL=C top -bn1 2>/dev/null | awk '/Cpu\(s\)/ {printf "%.0f%%", 100-$8}')
  [ -z "$CPU_PCT" ] && CPU_PCT="N/A"
  ONLINES=$(ss -tn state established '( sport = :22 or sport = :2222 )' 2>/dev/null | tail -n +2 | wc -l)

  if ip link show wg0 >/dev/null 2>&1; then
    local MTU_W=$(ip link show wg0 | awk '{for(i=1;i<=NF;i++) if($i=="mtu") print $(i+1)}')
    WG_LBL="${M}:51820 (MTU ${MTU_W})${N}"
  else
    WG_LBL="${S}OFF${N}"
  fi
  [ "$(st_drop)" = "1" ] && DB_LBL="${M}:2222${N}" || DB_LBL="${S}OFF${N}"
  [ "$(st_bbr)" = "1" ] && BBR_DOT="${M}●${N}" || BBR_DOT="${S}○${N}"

  echo -e "$TOP"
  echo -e "${BAR}  ${V}◈${N} ${W}Z-TUNNEL CORE${N}   ${S}·${N}   ${C}VPS Manager v3.0${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}IP${N}   ${M}${VPS_IP}${N}      ${S}OS${N}   ${W}${OS_NAME}${N}"
  echo -e "${BAR}  ${S}NS${N}   ${A}${DOMAIN}${N}"
  echo -e "${BAR}  ${S}USR${N}  ${W}${SSH_USER}${N} ${S}(Activos: ${M}${ONLINES}${S})${N}    ${S}BBR${N} ${BBR_DOT}   ${S}CPU${N} ${A}${CPU_PCT}${N}"
  echo -e "${BAR}  ${S}RAM${N}  $(barra_ram "$MEM_PCT") ${S}(${MEM_USO}/${MEM_TOT})${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}SSH${N}   ${M}:22${N}         ${S}UDP53${N} $(lbl_udp53)"
  echo -e "${BAR}  ${S}T53${N}   $(lbl_tcp53)         ${S}T853${N}  $(lbl_tcp853)"
  echo -e "${BAR}  ${S}WG0${N}   ${WG_LBL}   ${S}DROP${N}  ${DB_LBL}"
  echo -e "$BOT"
}

asegurar_usuario_ssh() {
  id -u "$SSH_USER" >/dev/null 2>&1 || useradd -m -s /bin/sh "$SSH_USER"
  echo "$SSH_USER:$SSH_PASS" | chpasswd
  grep -q "^Port 22" /etc/ssh/sshd_config || echo "Port 22" >> /etc/ssh/sshd_config
  sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config
  sed -i 's/^#\?AllowTcpForwarding.*/AllowTcpForwarding yes/' /etc/ssh/sshd_config
  sed -i 's/^PasswordAuthentication no/PasswordAuthentication yes/' /etc/ssh/sshd_config.d/*.conf 2>/dev/null || true
}

liberar_udp_53() {
  echo -e "  ${A}⟳ Liberando puerto UDP 53...${N}"
  systemctl stop dns-wg.service dnstt-tigo.service slipstream.service iodined.service 2>/dev/null || true
  systemctl disable dns-wg.service dnstt-tigo.service slipstream.service iodined.service 2>/dev/null || true
  pkill -f "dns_wg_server.py|probe_server.py|dnstt-server|slipstream-server|iodined" 2>/dev/null || true
  local PIDS pid PNAME
  PIDS=$(ss -ulnp 2>/dev/null | awk '$5 ~ /:53$/ && $5 !~ /127\.0\.0\.53/ {print $0}' | grep -oE 'pid=[0-9]+' | cut -d= -f2 | sort -u)
  for pid in $PIDS; do
    PNAME=$(ps -p "$pid" -o comm= 2>/dev/null)
    if [ -n "$PNAME" ] && [ "$PNAME" != "systemd-resolve" ]; then
      echo -e "    ${S}→ Cerrando $PNAME (PID $pid)${N}"
      kill -9 "$pid" 2>/dev/null || true
    fi
  done
  WG_MODE="none"
  guardar_conf
  sleep 0.4
}

liberar_tcp_53_853() {
  echo -e "  ${A}⟳ Liberando puertos TCP 53 y 853 (puerto 22 protegido)...${N}"
  systemctl stop stunnel-tigo.service stunnel4.service 2>/dev/null || true
  systemctl disable stunnel-tigo.service 2>/dev/null || true
  pkill -f "stunnel4|probe_server.py" 2>/dev/null || true
  sed -i '/^Port 53$/d; /^Port 853$/d' /etc/ssh/sshd_config
  grep -q "^Port 22" /etc/ssh/sshd_config || echo "Port 22" >> /etc/ssh/sshd_config
  sshd -t && systemctl restart ssh
  local PORT PIDS pid PNAME
  for PORT in 53 853; do
    PIDS=$(ss -tlnp 2>/dev/null | awk -v p=":$PORT" '$5 ~ (p"$") && $5 !~ /127\.0\.0\.53/ {print $0}' | grep -oE 'pid=[0-9]+' | cut -d= -f2 | sort -u)
    for pid in $PIDS; do
      PNAME=$(ps -p "$pid" -o comm= 2>/dev/null)
      if [ -n "$PNAME" ] && [ "$PNAME" != "systemd-resolve" ] && [ "$PNAME" != "sshd" ]; then
        echo -e "    ${S}→ Cerrando $PNAME (PID $pid) en TCP $PORT${N}"
        kill -9 "$pid" 2>/dev/null || true
      fi
    done
  done
  sleep 0.4
}

preparar_wireguard() {
  local MTU_VAL="$1"
  [ -f /etc/wireguard/wg0.conf ] || regenerar_claves_wg "auto"
  if grep -q "^MTU =" /etc/wireguard/wg0.conf; then
    sed -i "s/^MTU = .*/MTU = $MTU_VAL/" /etc/wireguard/wg0.conf
  else
    sed -i "/^\[Interface\]/a MTU = $MTU_VAL" /etc/wireguard/wg0.conf
  fi
  grep -q "dport 443 -j REJECT" /etc/wireguard/wg0.conf || sed -i "/PostUp =/ s#\$#; iptables -I FORWARD -i wg0 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable#" /etc/wireguard/wg0.conf
  sysctl -w net.core.default_qdisc=fq >/dev/null 2>&1 || true
  sysctl -w net.ipv4.tcp_congestion_control=bbr >/dev/null 2>&1 || true
  sysctl -w net.ipv4.tcp_slow_start_after_idle=0 >/dev/null 2>&1 || true
  wg-quick down wg0 2>/dev/null || true
  wg-quick up wg0 >/dev/null 2>&1
}

activar_svc_wg() {
  cat << 'WG_SVC_EOF' > /etc/systemd/system/dns-wg.service
[Unit]
Description=Z-Tunnel Puente DNS-WireGuard
After=network.target wg-quick@wg0.service

[Service]
ExecStart=/usr/bin/python3 -u /root/dns_wg_server.py
Restart=always
RestartSec=1

[Install]
WantedBy=multi-user.target
WG_SVC_EOF
  systemctl daemon-reload
  systemctl enable --now dns-wg.service >/dev/null 2>&1
  sleep 1
}

instalar_wg_base32() {
  liberar_udp_53
  preparar_wireguard 850
  cat << 'PY_B32_EOF' > /root/dns_wg_server.py
from collections import deque
import base64, select, socket, struct, time

VPS_IP = "__VPS_IP__"
DOM_LABELS = [p.encode() for p in "__DOMAIN__".strip(".").split(".")]
N_DOM = len(DOM_LABELS)

ext = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
ext.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4194304)
ext.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 4194304)
ext.bind((VPS_IP, 53))

wg = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
wg.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4194304)
wg.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 4194304)

client_addr = None
tx_queue = deque(maxlen=128)
down_queue = deque(maxlen=64)
reasm = {}

def parse_qname(data):
    idx = 12
    labels = []
    while idx < len(data):
        ln = data[idx]
        if ln == 0:
            return labels, idx + 1
        if ln > 63 or idx + 1 + ln > len(data):
            return [], -1
        labels.append(data[idx+1:idx+1+ln])
        idx += 1 + ln
    return [], -1

def flush_down():
    now = time.time()
    while tx_queue and (now - tx_queue[0][0] > 1.1):
        tx_queue.popleft()
    while client_addr and tx_queue and down_queue:
        _, txid, qsec = tx_queue.pop()
        batch = bytearray()
        while down_queue:
            nxt = down_queue[0]
            if batch and len(batch) + 2 + len(nxt) > 1340:
                break
            pkt = down_queue.popleft()
            batch.extend(len(pkt).to_bytes(2, "big") + pkt)
        rdata = b"".join(bytes([len(batch[i:i+250])]) + batch[i:i+250] for i in range(0, len(batch), 250))
        hdr = txid + b"\x81\x80\x00\x01\x00\x01\x00\x00\x00\x00" + qsec
        ans = b"\xc0\x0c\x00\x10\x00\x01\x00\x00\x00\x00" + len(rdata).to_bytes(2, "big") + rdata
        try:
            ext.sendto(hdr + ans, client_addr)
        except OSError:
            pass

while True:
    r, _, _ = select.select([ext, wg], [], [], 2.0)
    now = time.time()
    for k in [k for k, v in reasm.items() if now - v[0] > 4.0]:
        del reasm[k]
    if ext in r:
        try:
            data, addr = ext.recvfrom(2048)
        except OSError:
            continue
        labels, end_q = parse_qname(data)
        if end_q > 12 and end_q + 4 <= len(data) and labels[-N_DOM:] == DOM_LABELS:
            client_addr = addr
            txid = data[:2]
            qsec = data[12:end_q+4]
            if len(labels) == N_DOM + 1 and labels[0] == b"ping":
                hdr = txid + b"\x81\x80\x00\x01\x00\x01\x00\x00\x00\x00" + qsec
                ans = b"\xc0\x0c\x00\x10\x00\x01\x00\x00\x00\x00\x00\x05\x04pong"
                ext.sendto(hdr + ans, addr)
            else:
                tx_queue.append((now, txid, qsec))
                if len(labels) == N_DOM + 1 and not labels[0].startswith(b"poll"):
                    b32 = labels[0].decode("ascii", "ignore").upper()
                    b32 += "=" * ((-len(b32)) % 8)
                    try:
                        frame = base64.b32decode(b32)
                        if len(frame) >= 4:
                            mid, idx, tot = struct.unpack("!HBB", frame[:4])
                            pay = frame[4:]
                            if tot == 1:
                                wg.sendto(pay, ("127.0.0.1", 51820))
                            elif 1 < tot <= 200:
                                entry = reasm.setdefault((addr, mid), [now, {}])
                                entry[0] = now
                                entry[1][idx] = pay
                                if len(entry[1]) == tot:
                                    full = b"".join(entry[1][i] for i in range(tot))
                                    del reasm[(addr, mid)]
                                    wg.sendto(full, ("127.0.0.1", 51820))
                    except Exception:
                        pass
                flush_down()
    if wg in r:
        try:
            pkt, _ = wg.recvfrom(2048)
        except OSError:
            continue
        down_queue.append(pkt)
        flush_down()
PY_B32_EOF
  sed -i "s/__VPS_IP__/$VPS_IP/g; s/__DOMAIN__/$DOMAIN/g" /root/dns_wg_server.py
  WG_MODE="base32"
  guardar_conf
  activar_svc_wg
  echo -e "\n$TOP"
  echo -e "${BAR}  ${M}✔ WireGuard + DNS Base32 Turbo activo${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}Puerto${N}    ${M}UDP 53 → WG 51820 (MTU 850)${N}"
  echo -e "${BAR}  ${S}Dominio${N}   ${A}$DOMAIN${N}"
  echo -e "${BAR}  ${S}Termux${N}    Ejecuta ${C}ztunnel${N} → Opcion ${W}1${N}"
  echo -e "${BAR}  ${S}WireGuard${N} Endpoint ${W}127.0.0.1:51820${N} | MTU ${W}850${N}"
  echo -e "$BOT"
}

instalar_wg_binario() {
  liberar_udp_53
  preparar_wireguard 1280
  cat << 'PY_BIN_EOF' > /root/dns_wg_server.py
from collections import deque
import select, socket, time

VPS_IP = "__VPS_IP__"
DOM_LABELS = [p.encode() for p in "__DOMAIN__".strip(".").split(".")]
N_DOM = len(DOM_LABELS)

ext = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
ext.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4194304)
ext.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 4194304)
ext.bind((VPS_IP, 53))

wg = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
wg.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4194304)
wg.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 4194304)

tx_queue = deque(maxlen=128)
down_queue = deque(maxlen=64)

def parse_qname(data):
    i = 12
    labels = []
    while i < len(data):
        ln = data[i]
        if ln == 0:
            return labels, i + 1
        if ln > 63 or i + 1 + ln > len(data):
            return [], -1
        labels.append(data[i+1:i+1+ln])
        i += 1 + ln
    return [], -1

def send_dns(txid, qsec, payload, addr):
    rdata = b"".join(bytes([len(payload[i:i+250])]) + payload[i:i+250] for i in range(0, len(payload), 250))
    hdr = txid + b"\x81\x80\x00\x01\x00\x01\x00\x00\x00\x00" + qsec
    ans = b"\xc0\x0c\x00\x10\x00\x01\x00\x00\x00\x00" + len(rdata).to_bytes(2, "big") + rdata
    try:
        ext.sendto(hdr + ans, addr)
    except OSError:
        pass

def flush_down():
    now = time.time()
    while tx_queue and (now - tx_queue[0][0] > 1.1):
        tx_queue.popleft()
    while tx_queue and down_queue:
        _, addr, txid, qsec = tx_queue.pop()
        batch = bytearray()
        while down_queue:
            nxt = down_queue[0]
            if batch and len(batch) + 2 + len(nxt) > 1340:
                break
            pkt = down_queue.popleft()
            batch.extend(len(pkt).to_bytes(2, "big") + pkt)
        send_dns(txid, qsec, bytes(batch), addr)

while True:
    r, _, _ = select.select([ext, wg], [], [], 1.0)
    now = time.time()
    if ext in r:
        try:
            data, addr = ext.recvfrom(4096)
        except OSError:
            continue
        labels, end_q = parse_qname(data)
        if end_q > 12 and end_q + 4 <= len(data) and labels[-N_DOM:] == DOM_LABELS:
            txid = data[:2]
            qsec = data[12:end_q+4]
            extra = data[end_q+4:]
            if labels and labels[0] == b"ping":
                send_dns(txid, qsec, f"PONG:{len(extra)}".encode(), addr)
            else:
                if extra:
                    try:
                        wg.sendto(extra, ("127.0.0.1", 51820))
                    except OSError:
                        pass
                tx_queue.append((now, addr, txid, qsec))
                flush_down()
    if wg in r:
        try:
            pkt, _ = wg.recvfrom(4096)
        except OSError:
            continue
        down_queue.append(pkt)
        flush_down()
PY_BIN_EOF
  sed -i "s/__VPS_IP__/$VPS_IP/g; s/__DOMAIN__/$DOMAIN/g" /root/dns_wg_server.py
  WG_MODE="binario"
  guardar_conf
  activar_svc_wg
  echo -e "\n$TOP"
  echo -e "${BAR}  ${M}✔ WireGuard + DNS Binario 1-a-1 activo${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}Puerto${N}    ${M}UDP 53 → WG 51820 (MTU 1280)${N}"
  echo -e "${BAR}  ${S}Termux${N}    Ejecuta ${C}ztunnel${N} → Opcion ${W}2${N}"
  echo -e "${BAR}  ${S}WireGuard${N} Endpoint ${W}127.0.0.1:51820${N} | MTU ${W}1280${N}"
  echo -e "$BOT"
}

instalar_dropbear() {
  asegurar_usuario_ssh
  command -v dropbear >/dev/null 2>&1 || (apt-get update -qq && apt-get install -y -qq dropbear-bin)
  mkdir -p /etc/dropbear
  [ -f /etc/dropbear/dropbear_rsa_host_key ] || dropbearkey -t rsa -f /etc/dropbear/dropbear_rsa_host_key >/dev/null 2>&1
  cat << 'DROP_EOF' > /etc/systemd/system/dropbear-tigo.service
[Unit]
Description=Z-Tunnel Dropbear interno 2222
After=network.target

[Service]
ExecStart=/usr/sbin/dropbear -F -E -p 127.0.0.1:2222 -r /etc/dropbear/dropbear_rsa_host_key
Restart=always
RestartSec=1

[Install]
WantedBy=multi-user.target
DROP_EOF
  systemctl daemon-reload
  systemctl enable --now dropbear-tigo.service >/dev/null 2>&1
  sleep 0.5
}

instalar_dnstt() {
  liberar_udp_53
  asegurar_usuario_ssh
  sshd -t && systemctl restart ssh
  echo -ne "  ${W}MTU para DNSTT ${S}[actual $DNSTT_MTU, Enter mantiene]${W}: ${N}"
  read -r NEW_MTU
  [ -n "$NEW_MTU" ] && DNSTT_MTU="$NEW_MTU" && guardar_conf

  local DNSTT_BIN
  DNSTT_BIN=$(command -v dnstt-server || find /root /usr/local/bin /opt -name "dnstt-server" -type f 2>/dev/null | head -n 1)
  if [ -z "$DNSTT_BIN" ]; then
    echo -e "  ${A}⟳ Compilando dnstt-server (~1 min)...${N}"
    apt-get update -qq && apt-get install -y -qq curl git
    curl -sL https://go.dev/dl/go1.22.5.linux-amd64.tar.gz | tar -C /usr/local -xz
    export PATH=$PATH:/usr/local/go/bin
    rm -rf /tmp/dnstt
    git clone --depth 1 https://www.bamsoftware.com/git/dnstt.git /tmp/dnstt >/dev/null 2>&1
    (cd /tmp/dnstt/dnstt-server && go build -o /usr/local/bin/dnstt-server)
    DNSTT_BIN="/usr/local/bin/dnstt-server"
  fi

  mkdir -p /etc/dnstt
  [ -f /etc/dnstt/server.key ] || "$DNSTT_BIN" -gen-key -privkey-file /etc/dnstt/server.key -pubkey-file /etc/dnstt/server.pub >/dev/null 2>&1

  cat << DNSTT_EOF > /etc/systemd/system/dnstt-tigo.service
[Unit]
Description=Z-Tunnel DNSTT Server
After=network.target ssh.service

[Service]
ExecStart=$DNSTT_BIN -udp $VPS_IP:53 -privkey-file /etc/dnstt/server.key -mtu $DNSTT_MTU $DOMAIN 127.0.0.1:22
Restart=always
RestartSec=1

[Install]
WantedBy=multi-user.target
DNSTT_EOF

  systemctl daemon-reload
  systemctl enable --now dnstt-tigo.service >/dev/null 2>&1
  sleep 1
  local PUBKEY=$(cat /etc/dnstt/server.pub 2>/dev/null)
  echo -e "\n$TOP"
  echo -e "${BAR}  ${M}✔ DNSTT / SlowDNS activo (Sin Termux)${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}Resolver${N}   ${M}$VPS_IP${N} (UDP 53 | MTU $DNSTT_MTU)"
  echo -e "${BAR}  ${S}NS${N}         ${A}$DOMAIN${N}"
  echo -e "${BAR}  ${S}SSH${N}        ${W}$SSH_USER${N} / ${W}$SSH_PASS${N} (127.0.0.1:22)"
  echo -e "${BAR}  ${S}PubKey${N}     ${C}$PUBKEY${N}"
  echo -e "$BOT"
}

instalar_stunnel() {
  liberar_tcp_53_853
  asegurar_usuario_ssh
  sshd -t && systemctl restart ssh
  command -v stunnel4 >/dev/null 2>&1 || (apt-get update -qq && apt-get install -y -qq stunnel4 openssl)
  mkdir -p /etc/stunnel
  if [ ! -f /etc/stunnel/stunnel.pem ]; then
    openssl req -new -x509 -days 3650 -nodes -out /etc/stunnel/stunnel.pem -keyout /etc/stunnel/stunnel.pem -subj "/CN=$DOMAIN" 2>/dev/null
    chmod 600 /etc/stunnel/stunnel.pem
  fi
  cat << STUN_CONF > /etc/stunnel/stunnel-tigo.conf
foreground = yes
pid =

[ssh-53]
accept = $VPS_IP:53
connect = 127.0.0.1:22
cert = /etc/stunnel/stunnel.pem

[ssh-853]
accept = $VPS_IP:853
connect = 127.0.0.1:22
cert = /etc/stunnel/stunnel.pem
STUN_CONF
  cat << 'STUN_SVC' > /etc/systemd/system/stunnel-tigo.service
[Unit]
Description=Z-Tunnel Stunnel SSL TCP 53/853
After=network.target ssh.service

[Service]
ExecStart=/usr/bin/stunnel4 /etc/stunnel/stunnel-tigo.conf
Restart=always
RestartSec=1

[Install]
WantedBy=multi-user.target
STUN_SVC
  systemctl daemon-reload
  systemctl enable --now stunnel-tigo.service >/dev/null 2>&1
  sleep 1
  echo -e "\n$TOP"
  echo -e "${BAR}  ${M}✔ Stunnel SSL/TLS activo (TCP 53 y 853)${N}"
  echo -e "${BAR}  ${S}Host${N} ${W}$VPS_IP${N} | ${S}User${N} ${W}$SSH_USER${N} / ${W}$SSH_PASS${N}"
  echo -e "$BOT"
}

instalar_ssh_directo() {
  liberar_tcp_53_853
  asegurar_usuario_ssh
  echo "Port 53" >> /etc/ssh/sshd_config
  echo "Port 853" >> /etc/ssh/sshd_config
  sshd -t && systemctl restart ssh
  echo -e "\n$TOP"
  echo -e "${BAR}  ${M}✔ SSH Directo activo en TCP 22, 53 y 853${N}"
  echo -e "${BAR}  ${S}Host${N} ${W}$VPS_IP${N} | ${S}User${N} ${W}$SSH_USER${N} / ${W}$SSH_PASS${N}"
  echo -e "$BOT"
}

regenerar_claves_dnstt() {
  local BIN=$(command -v dnstt-server || find /root /usr/local/bin /opt -name "dnstt-server" -type f 2>/dev/null | head -n 1)
  if [ -z "$BIN" ]; then
    echo -e "  ${E}✖ Instala primero DNSTT (Protocolo 3).${N}"
    return
  fi
  mkdir -p /etc/dnstt
  rm -f /etc/dnstt/server.key /etc/dnstt/server.pub
  "$BIN" -gen-key -privkey-file /etc/dnstt/server.key -pubkey-file /etc/dnstt/server.pub >/dev/null 2>&1
  chmod 600 /etc/dnstt/server.key
  svc_on dnstt-tigo.service && systemctl restart dnstt-tigo.service
  echo -e "\n  ${M}✔ Nuevas claves DNSTT generadas:${N}"
  echo -e "  ${C}$(cat /etc/dnstt/server.pub)${N}"
}

regenerar_claves_wg() {
  local MODO="${1:-manual}"
  command -v wg >/dev/null 2>&1 || (apt-get update -qq && apt-get install -y -qq wireguard)
  mkdir -p /etc/wireguard
  local S_PRIV S_PUB C_PRIV C_PUB WAN_IF MTU_CUR
  S_PRIV=$(wg genkey); S_PUB=$(echo "$S_PRIV" | wg pubkey)
  C_PRIV=$(wg genkey); C_PUB=$(echo "$C_PRIV" | wg pubkey)
  WAN_IF=$(ip -4 route show default 2>/dev/null | awk '{print $5; exit}')
  [ -z "$WAN_IF" ] && WAN_IF="eth0"
  MTU_CUR=$(awk -F'= ' '/^MTU/{print $2}' /etc/wireguard/wg0.conf 2>/dev/null)
  [ -z "$MTU_CUR" ] && MTU_CUR="850"

  wg-quick down wg0 2>/dev/null || true
  cat << WG_CONF > /etc/wireguard/wg0.conf
[Interface]
Address = 10.8.0.1/24
ListenPort = 51820
PrivateKey = $S_PRIV
MTU = $MTU_CUR
PostUp = sysctl -w net.ipv4.ip_forward=1; iptables -I FORWARD 1 -i wg0 -j ACCEPT; iptables -I FORWARD 1 -o wg0 -j ACCEPT; iptables -t nat -C POSTROUTING -s 10.8.0.0/24 -o $WAN_IF -j MASQUERADE 2>/dev/null || iptables -t nat -A POSTROUTING -s 10.8.0.0/24 -o $WAN_IF -j MASQUERADE; iptables -t mangle -A FORWARD -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu; iptables -I FORWARD -i wg0 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable
PostDown = iptables -D FORWARD -i wg0 -j ACCEPT; iptables -D FORWARD -o wg0 -j ACCEPT; iptables -D FORWARD -i wg0 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable

[Peer]
PublicKey = $C_PUB
AllowedIPs = 10.8.0.2/32
WG_CONF
  chmod 600 /etc/wireguard/wg0.conf

  cat << CLI_CONF > /etc/wireguard/cliente-ztunnel.conf
[Interface]
PrivateKey = $C_PRIV
Address = 10.8.0.2/24
DNS = 1.1.1.1, 8.8.8.8
MTU = $MTU_CUR

[Peer]
PublicKey = $S_PUB
AllowedIPs = 0.0.0.0/0
Endpoint = 127.0.0.1:51820
PersistentKeepalive = 15
CLI_CONF
  chmod 600 /etc/wireguard/cliente-ztunnel.conf
  wg-quick up wg0 >/dev/null 2>&1

  if [ "$MODO" != "auto" ]; then
    echo -e "\n  ${M}✔ Claves WireGuard regeneradas. Perfil cliente:${N}\n"
    cat /etc/wireguard/cliente-ztunnel.conf
  fi
}

regenerar_ssl() {
  mkdir -p /etc/stunnel
  openssl req -new -x509 -days 3650 -nodes -out /etc/stunnel/stunnel.pem -keyout /etc/stunnel/stunnel.pem -subj "/CN=$DOMAIN" 2>/dev/null
  chmod 600 /etc/stunnel/stunnel.pem
  svc_on stunnel-tigo.service && systemctl restart stunnel-tigo.service
  echo -e "  ${M}✔ Certificado SSL renovado para CN=$DOMAIN.${N}"
}

ver_credenciales() {
  echo -e "\n$TOP"
  echo -e "${BAR}  ${V}◈${N} ${W}CREDENCIALES Y LLAVES${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}IP VPS${N}      ${M}$VPS_IP${N}"
  echo -e "${BAR}  ${S}Dominio NS${N}  ${A}$DOMAIN${N}"
  echo -e "${BAR}  ${S}Usuario SSH${N} ${W}$SSH_USER${N}   ${S}Clave${N} ${W}$SSH_PASS${N}"
  [ -f /etc/dnstt/server.pub ] && echo -e "${BAR}  ${S}DNSTT Pub${N}   ${C}$(cat /etc/dnstt/server.pub)${N}"
  ip link show wg0 >/dev/null 2>&1 && echo -e "${BAR}  ${S}WG Server${N}   ${C}$(wg show wg0 public-key 2>/dev/null)${N}"
  echo -e "$BOT"
  if [ -f /etc/wireguard/cliente-ztunnel.conf ]; then
    echo -e "\n  ${A}Perfil cliente WireGuard:${N}"
    cat /etc/wireguard/cliente-ztunnel.conf
  fi
}


st_ws_proxy() { systemctl is-active --quiet ws-proxy.service && echo "1" || echo "0"; }
st_badvpn() { systemctl is-active --quiet badvpn-udpgw.service && echo "1" || echo "0"; }

instalar_ws_proxy() {
  systemctl disable --now ws80.service stunnel-443.service 2>/dev/null || true
  cat << 'WSEOF' > /usr/local/bin/ws_proxy.py
import os, socket, threading

TARGET_HOST = "127.0.0.1"
TARGET_PORT = 22
PORTS = [int(x.strip()) for x in os.environ.get("WS_PORTS", "80,443").split(",") if x.strip()]
RESPONSE = b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n"

def pipe(src, dst):
    try:
        while True:
            data = src.recv(8192)
            if not data:
                break
            dst.sendall(data)
    except Exception:
        pass
    finally:
        for sock in (src, dst):
            try:
                sock.close()
            except Exception:
                pass

def handle_client(client):
    try:
        client.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        client.settimeout(5)
        req = client.recv(4096)
        if not req:
            client.close()
            return
        client.sendall(RESPONSE)
        client.settimeout(None)
        upstream = socket.create_connection((TARGET_HOST, TARGET_PORT), timeout=5)
        upstream.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        upstream.settimeout(None)
        threading.Thread(target=pipe, args=(client, upstream), daemon=True).start()
        threading.Thread(target=pipe, args=(upstream, client), daemon=True).start()
    except Exception:
        try:
            client.close()
        except Exception:
            pass

def serve_port(port):
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("0.0.0.0", port))
    srv.listen(256)
    while True:
        conn, _ = srv.accept()
        threading.Thread(target=handle_client, args=(conn,), daemon=True).start()

if __name__ == "__main__":
    threads = [threading.Thread(target=serve_port, args=(x,), daemon=True) for x in PORTS]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
WSEOF
  cat << 'SVCEOF' > /etc/systemd/system/ws-proxy.service
[Unit]
Description=Z-Tunnel Proxy HTTP/WS (TCP 80/443) a SSH
After=network.target ssh.service

[Service]
Environment="WS_PORTS=80,443"
ExecStart=/usr/bin/python3 -u /usr/local/bin/ws_proxy.py
Restart=always
RestartSec=1
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
SVCEOF
  systemctl daemon-reload
  systemctl enable --now ws-proxy.service
  systemctl restart ws-proxy.service
  echo -e "  ${M}✓ Proxy HTTP/WS activo en TCP 80 y 443${N}"
  echo -e "  ${S}Payload Tigo:${N} ${W}PUT /HTTP/1.1[crlf]Host:[host][crlf]${N}"
}

instalar_badvpn() {
  if [ ! -x /usr/local/bin/badvpn-udpgw ]; then
    echo -e "  ${A}Compilando badvpn-udpgw...${N}"
    apt-get update -qq && apt-get install -y -qq cmake build-essential git
    rm -rf /tmp/badvpn
    git clone --depth 1 https://github.com/ambrop72/badvpn.git /tmp/badvpn
    mkdir -p /tmp/badvpn/build
    cmake -S /tmp/badvpn -B /tmp/badvpn/build -DBUILD_NOTHING_BY_DEFAULT=1 -DBUILD_UDPGW=1
    cmake --build /tmp/badvpn/build -j"$(nproc)"
    cp /tmp/badvpn/build/udpgw/badvpn-udpgw /usr/local/bin/badvpn-udpgw
    chmod +x /usr/local/bin/badvpn-udpgw
    rm -rf /tmp/badvpn
  fi
  cat << 'SVCEOF' > /etc/systemd/system/badvpn-udpgw.service
[Unit]
Description=BadVPN UDPGW (puerto 7300)
After=network.target

[Service]
ExecStart=/usr/local/bin/badvpn-udpgw --listen-addr 127.0.0.1:7300 --max-clients 512 --max-connections-for-client 32
Restart=always
RestartSec=1

[Install]
WantedBy=multi-user.target
SVCEOF
  systemctl daemon-reload
  systemctl enable --now badvpn-udpgw.service
  systemctl restart badvpn-udpgw.service
  echo -e "  ${M}✓ BadVPN UDPGW activo en 127.0.0.1:7300${N}"
}

menu_protocolos() {
  while true; do
    mostrar_header
    echo -e "  ${V}PROTOCOLOS${N} ${S}(liberan puertos al activar)${N}\n"
    printf "  ${C}1${N} ${S}›${N} %-26s %b\n" "WG + DNS Base32 (UDP 53)" "$(dot "$(st_wg_b32)")"
    printf "  ${C}2${N} ${S}›${N} %-26s %b\n" "WG + DNS Binario (UDP 53)" "$(dot "$(st_wg_bin)")"
    printf "  ${C}3${N} ${S}›${N} %-26s %b\n" "DNSTT / SlowDNS (UDP 53)" "$(dot "$(st_dnstt)")"
    printf "  ${C}4${N} ${S}›${N} %-26s %b\n" "Stunnel SSL (TCP 53/853)" "$(dot "$(st_stunnel)")"
    printf "  ${C}5${N} ${S}›${N} %-26s %b\n" "SSH Directo (TCP 53/853)" "$(dot "$(st_ssh_dir)")"
    printf "  ${C}6${N} ${S}›${N} %-26s %b\n" "Dropbear (TCP 2222)" "$(dot "$(st_drop)")"
    printf "  ${C}7${N} ${S}›${N} %-26s %b\n" "Proxy HTTP/WS (TCP 80/443)" "$(dot "$(st_ws_proxy)")"
    printf "  ${C}8${N} ${S}›${N} %-26s %b\n" "BadVPN UDPGW (UDP 7300)" "$(dot "$(st_badvpn)")"
    echo -e "  ${E}9${N} ${S}›${N} Detener todos y liberar puertos"
    echo -e "  ${S}0 › Volver${N}\n"
    echo -ne "  ${V}❯${N} "
    read -r OP
    case "$OP" in
      1) instalar_wg_base32; pausa ;;
      2) instalar_wg_binario; pausa ;;
      3) instalar_dnstt; pausa ;;
      4) instalar_stunnel; pausa ;;
      5) instalar_ssh_directo; pausa ;;
      6) instalar_dropbear; echo -e "  ${M}✔ Dropbear activo en 127.0.0.1:2222${N}"; pausa ;;
      7) instalar_ws_proxy; pausa ;;
      8) instalar_badvpn; pausa ;;
      9) liberar_udp_53; liberar_tcp_53_853; systemctl stop dropbear-tigo.service ws-proxy.service badvpn-udpgw.service 2>/dev/null || true; echo -e "  ${M}✓ Puertos liberados.${N}"; pausa ;;
      0) return ;;
    esac
  done
}

menu_usuarios() {
  while true; do
    mostrar_header
    echo -e "  ${V}USUARIOS Y CONTRASENAS${N}\n"
    echo -e "  ${C}1${N} ${S}›${N} Cambiar usuario/clave principal ${S}(${M}$SSH_USER${S})${N}"
    echo -e "  ${C}2${N} ${S}›${N} Crear nuevo usuario SSH"
    echo -e "  ${C}3${N} ${S}›${N} Cambiar contrasena de un usuario"
    echo -e "  ${C}4${N} ${S}›${N} Eliminar usuario"
    echo -e "  ${C}5${N} ${S}›${N} Cambiar contrasena de ${A}root${N}"
    echo -e "  ${C}6${N} ${S}›${N} Listar usuarios y sesiones activas"
    echo -e "  ${S}0 › Volver${N}\n"
    echo -ne "  ${V}❯${N} "
    read -r OP
    case "$OP" in
      1)
        echo -ne "  ${W}Nuevo usuario ${S}[$SSH_USER]${W}: ${N}"; read -r NU
        [ -n "$NU" ] && SSH_USER="$NU"
        echo -ne "  ${W}Nueva contrasena: ${N}"; read -r NP
        if [ -n "$NP" ]; then
          SSH_PASS="$NP"; asegurar_usuario_ssh; guardar_conf
          echo -e "  ${M}✔ Actualizado: $SSH_USER / $SSH_PASS${N}"
        fi; pausa ;;
      2)
        echo -ne "  ${W}Usuario nuevo: ${N}"; read -r NU
        echo -ne "  ${W}Contrasena: ${N}"; read -r NP
        if [ -n "$NU" ] && [ -n "$NP" ]; then
          id -u "$NU" >/dev/null 2>&1 || useradd -m -s /bin/sh "$NU"
          echo "$NU:$NP" | chpasswd
          echo -e "  ${M}✔ Usuario '$NU' creado.${N}"
        fi; pausa ;;
      3)
        awk -F: '$3 >= 1000 && $1 != "nobody" {print "   • " $1}' /etc/passwd
        echo -ne "  ${W}Usuario: ${N}"; read -r TU
        if id -u "$TU" >/dev/null 2>&1; then
          echo -ne "  ${W}Nueva contrasena: ${N}"; read -r NP
          [ -n "$NP" ] && echo "$TU:$NP" | chpasswd && { [ "$TU" = "$SSH_USER" ] && SSH_PASS="$NP" && guardar_conf; echo -e "  ${M}✔ Contrasena actualizada.${N}"; }
        else
          echo -e "  ${E}✖ No existe el usuario.${N}"
        fi; pausa ;;
      4)
        awk -F: '$3 >= 1000 && $1 != "nobody" {print "   • " $1}' /etc/passwd
        echo -ne "  ${W}Usuario a borrar: ${N}"; read -r DU
        if [ -n "$DU" ] && [ "$DU" != "root" ] && id -u "$DU" >/dev/null 2>&1; then
          pkill -u "$DU" 2>/dev/null || true
          userdel -r "$DU" 2>/dev/null || userdel "$DU"
          echo -e "  ${M}✔ Usuario '$DU' eliminado.${N}"
        fi; pausa ;;
      5)
        echo -ne "  ${W}Nueva clave root: ${N}"; read -r RP
        [ -n "$RP" ] && echo "root:$RP" | chpasswd && echo -e "  ${M}✔ Clave de root actualizada.${N}"
        pausa ;;
      6)
        echo -e "\n  ${C}Usuarios:${N}"
        awk -F: '$3 >= 1000 && $1 != "nobody" {print "   • " $1}' /etc/passwd
        echo -e "\n  ${C}Sesiones activas:${N}"
        who || true
        pausa ;;
      0) return ;;
    esac
  done
}

menu_claves() {
  while true; do
    mostrar_header
    echo -e "  ${V}CLAVES PRIVADAS Y DOMINIO DNS${N}\n"
    echo -e "  ${C}1${N} ${S}›${N} Regenerar llaves ${A}DNSTT${N} (Privada + Publica)"
    echo -e "  ${C}2${N} ${S}›${N} Regenerar llaves ${A}WireGuard${N} (VPS + Cliente)"
    echo -e "  ${C}3${N} ${S}›${N} Renovar certificado ${A}SSL/TLS${N}"
    echo -e "  ${C}4${N} ${S}›${N} Cambiar dominio NS ${S}(${A}$DOMAIN${S})${N}"
    echo -e "  ${C}5${N} ${S}›${N} Ver todas las credenciales y perfiles"
    echo -e "  ${S}0 › Volver${N}\n"
    echo -ne "  ${V}❯${N} "
    read -r OP
    case "$OP" in
      1) regenerar_claves_dnstt; pausa ;;
      2) regenerar_claves_wg; pausa ;;
      3) regenerar_ssl; pausa ;;
      4)
        echo -ne "  ${W}Nuevo dominio NS: ${N}"; read -r ND
        if [ -n "$ND" ]; then
          DOMAIN="$ND"; guardar_conf
          echo -e "  ${M}✔ Dominio guardado: $DOMAIN${N}"
          echo -e "  ${S}Reactiva tu protocolo en [1] para aplicar el cambio.${N}"
        fi; pausa ;;
      5) ver_credenciales; pausa ;;
      0) return ;;
    esac
  done
}

menu_herramientas() {
  while true; do
    mostrar_header
    echo -e "  ${V}RED, PUERTOS Y SISTEMA${N}\n"
    printf "  ${C}1${N} ${S}›${N} %-26s %b\n" "Activar TCP BBR" "$(dot "$(st_bbr)")"
    echo -e "  ${C}2${N} ${S}›${N} Ver puertos y procesos activos (ss)"
    echo -e "  ${C}3${N} ${S}›${N} Reiniciar servicios encendidos"
    echo -e "  ${C}4${N} ${S}›${N} Limpiar cache RAM"
    echo -e "  ${C}5${N} ${S}›${N} Ver estado WireGuard (wg show)"
    echo -e "  ${S}0 › Volver${N}\n"
    echo -ne "  ${V}❯${N} "
    read -r OP
    case "$OP" in
      1)
        sysctl -w net.core.default_qdisc=fq >/dev/null
        sysctl -w net.ipv4.tcp_congestion_control=bbr >/dev/null
        sysctl -w net.ipv4.tcp_slow_start_after_idle=0 >/dev/null
        grep -q "tcp_congestion_control=bbr" /etc/sysctl.conf || {
          echo "net.core.default_qdisc=fq" >> /etc/sysctl.conf
          echo "net.ipv4.tcp_congestion_control=bbr" >> /etc/sysctl.conf
          echo "net.ipv4.tcp_slow_start_after_idle=0" >> /etc/sysctl.conf
        }
        echo -e "  ${M}✔ BBR activado.${N}"; pausa ;;
      2)
        echo ""
        ss -tulnp | grep -v '127.0.0.53' | awk 'NR==1 || /LISTEN|UNCONN/ {printf "  %-5s %-22s %s\n", $1, $5, $7}'
        pausa ;;
      3)
        for s in ssh dns-wg.service dnstt-tigo.service stunnel-tigo.service dropbear-tigo.service; do
          svc_on "$s" && systemctl restart "$s" && echo -e "  ${M}✔ Reiniciado: $s${N}"
        done; pausa ;;
      4)
        sync && echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true
        echo -e "  ${M}✔ Cache RAM liberada.${N}"; pausa ;;
      5)
        echo ""; wg show 2>/dev/null || echo -e "  ${S}WireGuard apagado.${N}"; pausa ;;
      0) return ;;
    esac
  done
}

while true; do
  mostrar_header
  echo -e "  ${C}1${N} ${S}›${N} ${W}Protocolos y Puertos${N}      ${S}(Auto-libera)${N}"
  echo -e "  ${C}2${N} ${S}›${N} ${W}Usuarios y Contrasenas${N}    ${S}(SSH / Root)${N}"
  echo -e "  ${C}3${N} ${S}›${N} ${W}Claves Privadas y DNS${N}     ${S}(DNSTT/WG/SSL)${N}"
  echo -e "  ${C}4${N} ${S}›${N} ${W}Red, Puertos y Sistema${N}    ${S}(BBR / ss / RAM)${N}"
  echo -e "  ${C}5${N} ${S}›${N} ${W}Ver Credenciales${N}          ${S}(Datos y llaves)${N}"
  echo -e "  ${S}0 › Salir${N}\n"
  echo -ne "  ${V}❯${N} "
  read -r OPT
  case "$OPT" in
    1) menu_protocolos ;;
    2) menu_usuarios ;;
    3) menu_claves ;;
    4) menu_herramientas ;;
    5) ver_credenciales; pausa ;;
    0) clear; exit 0 ;;
  esac
done
