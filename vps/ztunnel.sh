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
st_wg_edns(){ svc_on dns-wg.service && [ "$WG_MODE" = "edns0" ] && echo 1 || echo 0; }
st_hy2()    { svc_on hysteria-server.service && echo 1 || echo 0; }
st_zudp()   { svc_on zudp-server.service && echo 1 || echo 0; }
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
  elif [ "$(st_wg_edns)" = "1" ]; then echo -e "${M}:53 WG-EDNS0/Push${N}"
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
  echo -e "${BAR}  ${V}◈${N} ${W}Z-TUNNEL CORE${N}   ${S}·${N}   ${C}VPS Manager v3.3${N}"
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

aplicar_tuning_sistema() {
  modprobe nf_conntrack >/dev/null 2>&1 || true
  cat << 'SYS_EOF' > /etc/sysctl.d/99-dns-wg.conf
net.core.rmem_max=8388608
net.core.wmem_max=8388608
net.core.somaxconn=65535
net.netfilter.nf_conntrack_max=262144
net.core.default_qdisc=fq
net.ipv4.tcp_congestion_control=bbr
net.ipv4.tcp_slow_start_after_idle=0
net.ipv4.ip_forward=1
SYS_EOF
  sysctl -p /etc/sysctl.d/99-dns-wg.conf >/dev/null 2>&1 || true
  mkdir -p /etc/security/limits.d
  cat << 'LIM_EOF' > /etc/security/limits.d/99-ztunnel.conf
* soft nofile 65536
* hard nofile 65536
root soft nofile 65536
root hard nofile 65536
LIM_EOF
}

migrar_wg_a_16() {
  [ -f /etc/wireguard/wg0.conf ] || return 1
  if grep -qE "10\.8\.0\.1/24|10\.8\.0\.0/24" /etc/wireguard/wg0.conf; then
    sed -i 's|10\.8\.0\.1/24|10.8.0.1/16|g; s|10\.8\.0\.0/24|10.8.0.0/16|g' /etc/wireguard/wg0.conf
    wg-quick down wg0 2>/dev/null || true
    wg-quick up wg0 >/dev/null 2>&1 || true
    return 0
  fi
  return 2
}

preparar_wireguard() {
  local MTU_VAL="$1"
  command -v python3 >/dev/null 2>&1 || (apt-get update -qq && apt-get install -y -qq python3)
  [ -f /etc/wireguard/wg0.conf ] || regenerar_claves_wg "auto"
  migrar_wg_a_16 >/dev/null 2>&1 || true
  if grep -q "^MTU =" /etc/wireguard/wg0.conf; then
    sed -i "s/^MTU = .*/MTU = $MTU_VAL/" /etc/wireguard/wg0.conf
  else
    sed -i "/^\[Interface\]/a MTU = $MTU_VAL" /etc/wireguard/wg0.conf
  fi
  grep -q "dport 443 -j REJECT" /etc/wireguard/wg0.conf || sed -i "/PostUp =/ s#\$#; iptables -I FORWARD -i wg0 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable#" /etc/wireguard/wg0.conf
  aplicar_tuning_sistema
  wg-quick down wg0 2>/dev/null || true
  wg-quick up wg0 >/dev/null 2>&1
}

activar_svc_wg() {
  cat << 'WG_SVC_EOF' > /etc/systemd/system/dns-wg.service
[Unit]
Description=Z-Tunnel Puente DNS-WireGuard Multi-Usuario (epoll + EDNS0 + Push)
After=network-online.target wg-quick@wg0.service
Wants=network-online.target

[Service]
Type=simple
LimitNOFILE=65536
ExecStart=/usr/bin/python3 -u /root/dns_wg_server.py
Restart=always
RestartSec=1

[Install]
WantedBy=multi-user.target
WG_SVC_EOF
  systemctl daemon-reload
  systemctl enable --now dns-wg.service >/dev/null 2>&1
  systemctl restart dns-wg.service >/dev/null 2>&1
  sleep 1
}

escribir_puente_wg() {
  local MAX_BATCH_VAL="${1:-1280}"
  cat << 'PY_WG_EOF' > /root/dns_wg_server.py
from collections import deque
import base64, selectors, socket, struct, time

VPS_IP = "__VPS_IP__"
DOM_LABELS = [p.encode() for p in "__DOMAIN__".strip(".").split(".")]
N_DOM = len(DOM_LABELS)
MAX_BATCH = __MAX_BATCH__
IDLE_TIMEOUT = 180.0
MAX_SESSIONS = 10000

ext = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
ext.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 8388608)
ext.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 8388608)
ext.bind((VPS_IP, 53))
ext.setblocking(False)

sel = selectors.DefaultSelector()
sel.register(ext, selectors.EVENT_READ, None)

sessions = {}
stats = {"raw": 0, "bup": 0, "b32": 0, "normal": 0, "push": 0}
last_log = time.time()

class Session:
    __slots__ = ("addr", "wg", "last_seen", "last_tx", "push_active", "tx_queue", "down_queue", "reasm")
    def __init__(self, addr, now):
        self.addr = addr
        self.wg = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.wg.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 262144)
        self.wg.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 262144)
        self.wg.bind(("127.0.0.1", 0))
        self.wg.setblocking(False)
        self.last_seen = now
        self.last_tx = None
        self.push_active = False
        self.tx_queue = deque(maxlen=128)
        self.down_queue = deque(maxlen=128)
        self.reasm = {}

def close_session(addr):
    sess = sessions.pop(addr, None)
    if sess:
        try:
            sel.unregister(sess.wg)
        except Exception:
            pass
        try:
            sess.wg.close()
        except Exception:
            pass

def get_session(addr, now):
    sess = sessions.get(addr)
    if sess is not None:
        sess.last_seen = now
        return sess
    if len(sessions) >= MAX_SESSIONS:
        oldest = min(sessions.items(), key=lambda kv: kv[1].last_seen)[0]
        close_session(oldest)
    sess = Session(addr, now)
    sessions[addr] = sess
    sel.register(sess.wg, selectors.EVENT_READ, sess)
    return sess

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

def is_opt_record(data, pos):
    return (
        struct.unpack("!H", data[10:12])[0] > 0
        and pos + 11 <= len(data)
        and data[pos] == 0
        and data[pos+1:pos+3] == b"\x00\x29"
    )

def extract_opt(data, pos):
    if pos + 11 > len(data) or data[pos] != 0:
        return None
    rtype, _, _, rdlen = struct.unpack("!HH4sH", data[pos+1:pos+11])
    end = pos + 11 + rdlen
    if rtype != 41 or end > len(data):
        return None
    p = pos + 11
    while p + 4 <= end:
        code, olen = struct.unpack("!HH", data[p:p+4])
        p += 4
        if p + olen > end:
            return None
        if code == 65001:
            return data[p:p+olen]
        p += olen
    return None

def send_txt(txid, qsec, payload_bytes, addr):
    rdata = bytes([len(payload_bytes)]) + payload_bytes
    hdr = txid + b"\x81\x80\x00\x01\x00\x01\x00\x00\x00\x00" + qsec
    ans = b"\xc0\x0c\x00\x10\x00\x01\x00\x00\x00\x00" + len(rdata).to_bytes(2, "big") + rdata
    try:
        ext.sendto(hdr + ans, addr)
    except OSError:
        pass

def flush_down(sess, now):
    while sess.tx_queue and (now - sess.tx_queue[0][0] > 1.5):
        sess.tx_queue.popleft()
    while sess.down_queue:
        if sess.tx_queue:
            _, txid, qsec = sess.tx_queue.pop()
            stats["normal"] += 1
        elif sess.push_active and sess.last_tx and (now - sess.last_tx[0] <= 12.0):
            _, txid, qsec = sess.last_tx
            stats["push"] += 1
        else:
            break
        batch = bytearray()
        while sess.down_queue:
            nxt = sess.down_queue[0]
            if batch and len(batch) + 2 + len(nxt) > MAX_BATCH:
                break
            pkt = sess.down_queue.popleft()
            batch.extend(len(pkt).to_bytes(2, "big") + pkt)
        rdata = b"".join(bytes([len(batch[i:i+250])]) + batch[i:i+250] for i in range(0, len(batch), 250))
        hdr = txid + b"\x81\x80\x00\x01\x00\x01\x00\x00\x00\x00" + qsec
        ans = b"\xc0\x0c\x00\x10\x00\x01\x00\x00\x00\x00" + len(rdata).to_bytes(2, "big") + rdata
        try:
            ext.sendto(hdr + ans, sess.addr)
        except BlockingIOError:
            break
        except OSError:
            break

while True:
    events = sel.select(timeout=1.0)
    now = time.time()
    for key, _ in events:
        if key.data is None:
            for _ in range(256):
                try:
                    data, addr = ext.recvfrom(4096)
                except (BlockingIOError, OSError):
                    break
                labels, end_q = parse_qname(data)
                if end_q > 12 and end_q + 4 <= len(data) and labels[-N_DOM:] == DOM_LABELS:
                    txid = data[:2]
                    qsec = data[12:end_q+4]
                    extra = data[end_q+4:]
                    lbl = labels[0] if len(labels) == N_DOM + 1 else b""
                    if lbl == b"ping":
                        resp = f"PONG:{len(extra)}".encode() if (extra and not is_opt_record(data, end_q + 4)) else b"pong"
                        send_txt(txid, qsec, resp, addr)
                        continue
                    if lbl == b"bping":
                        pay = extract_opt(data, end_q + 4)
                        resp = f"ok:{len(pay)}".encode() if pay is not None else b"noopt"
                        send_txt(txid, qsec, resp, addr)
                        continue
                    sess = get_session(addr, now)
                    if lbl == b"b":
                        sess.push_active = True
                        sess.last_tx = (now, txid, qsec)
                        pay = extract_opt(data, end_q + 4)
                        if pay:
                            sess.wg.sendto(pay, ("127.0.0.1", 51820))
                            stats["bup"] += 1
                    elif lbl == b"bn":
                        sess.push_active = False
                        sess.tx_queue.append((now, txid, qsec))
                        sess.last_tx = (now, txid, qsec)
                        pay = extract_opt(data, end_q + 4)
                        if pay:
                            sess.wg.sendto(pay, ("127.0.0.1", 51820))
                            stats["bup"] += 1
                    elif lbl == b"keep":
                        sess.push_active = True
                        sess.last_tx = (now, txid, qsec)
                    elif extra and not is_opt_record(data, end_q + 4):
                        if lbl.startswith(b"poll"):
                            sess.push_active = False
                        sess.tx_queue.append((now, txid, qsec))
                        sess.last_tx = (now, txid, qsec)
                        sess.wg.sendto(extra, ("127.0.0.1", 51820))
                        stats["raw"] += 1
                    else:
                        if lbl.startswith(b"poll"):
                            sess.push_active = False
                        sess.tx_queue.append((now, txid, qsec))
                        sess.last_tx = (now, txid, qsec)
                        if lbl and not lbl.startswith(b"poll"):
                            b32 = lbl.decode("ascii", "ignore").upper()
                            b32 += "=" * ((-len(b32)) % 8)
                            try:
                                frame = base64.b32decode(b32)
                                if len(frame) >= 4:
                                    mid, idx, tot = struct.unpack("!HBB", frame[:4])
                                    pay = frame[4:]
                                    if tot == 1:
                                        sess.wg.sendto(pay, ("127.0.0.1", 51820))
                                        stats["b32"] += 1
                                    elif 1 < tot <= 200:
                                        entry = sess.reasm.setdefault(mid, [now, {}])
                                        entry[0] = now
                                        entry[1][idx] = pay
                                        if len(entry[1]) == tot:
                                            full = b"".join(entry[1][i] for i in range(tot))
                                            del sess.reasm[mid]
                                            sess.wg.sendto(full, ("127.0.0.1", 51820))
                                            stats["b32"] += 1
                            except Exception:
                                pass
                    if sess.down_queue:
                        flush_down(sess, now)
        else:
            sess = key.data
            for _ in range(64):
                try:
                    pkt, _ = sess.wg.recvfrom(4096)
                except (BlockingIOError, OSError):
                    break
                sess.down_queue.append(pkt)
            if sess.down_queue:
                flush_down(sess, now)
    if now - last_log >= 15.0:
        for a, s in list(sessions.items()):
            if now - s.last_seen > IDLE_TIMEOUT:
                close_session(a)
            else:
                for mk in [k for k, v in s.reasm.items() if now - v[0] > 4.0]:
                    del s.reasm[mk]
        if any(stats.values()):
            print(f"clients={len(sessions)} raw={stats['raw']} bup={stats['bup']} b32={stats['b32']} normal={stats['normal']} push={stats['push']}", flush=True)
            for k in stats:
                stats[k] = 0
        last_log = now
PY_WG_EOF
  sed -i "s|__VPS_IP__|$VPS_IP|g; s|__DOMAIN__|$DOMAIN|g; s|__MAX_BATCH__|$MAX_BATCH_VAL|g" /root/dns_wg_server.py
}

instalar_wg_base32() {
  liberar_udp_53
  preparar_wireguard 850
  escribir_puente_wg 950
  WG_MODE="base32"
  guardar_conf
  activar_svc_wg
  echo -e "\n$TOP"
  echo -e "${BAR}  ${M}✔ WG + DNS Base32 Multi-Usuario activo${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}Puerto${N}    ${M}UDP 53 → WG 51820 (MTU 850 | /16)${N}"
  echo -e "${BAR}  ${S}Dominio${N}   ${A}$DOMAIN${N}"
  echo -e "${BAR}  ${S}Compat.${N}   Base32, Binario 1-a-1 y EDNS0/Push"
  echo -e "$BOT"
}

instalar_wg_binario() {
  liberar_udp_53
  preparar_wireguard 880
  escribir_puente_wg 1050
  WG_MODE="binario"
  guardar_conf
  activar_svc_wg
  echo -e "\n$TOP"
  echo -e "${BAR}  ${M}✔ WG + DNS Binario 1-a-1 Multi-Usuario activo${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}Puerto${N}    ${M}UDP 53 → WG 51820 (MTU 880 | /16)${N}"
  echo -e "${BAR}  ${S}Dominio${N}   ${A}$DOMAIN${N}"
  echo -e "${BAR}  ${S}Compat.${N}   Binario 1-a-1, EDNS0/Push y Base32"
  echo -e "$BOT"
}

instalar_wg_edns0() {
  liberar_udp_53
  preparar_wireguard 1220
  escribir_puente_wg 1280
  WG_MODE="edns0"
  guardar_conf
  activar_svc_wg
  echo -e "\n$TOP"
  echo -e "${BAR}  ${M}✔ WG + DNS EDNS0/Push Multi-Usuario activo${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}Puerto${N}    ${M}UDP 53 → WG 51820 (MTU 1220 | /16)${N}"
  echo -e "${BAR}  ${S}Dominio${N}   ${A}$DOMAIN${N}"
  echo -e "${BAR}  ${S}Z-Tunnel${N}  Binario EDNS0 + Push ON | MTU ${W}1220${N}"
  echo -e "${BAR}  ${S}Compat.${N}   EDNS0/Push, Binario 1-a-1 y Base32"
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

recargar_wg_en_vivo() {
  if ip link show wg0 >/dev/null 2>&1; then
    wg syncconf wg0 <(wg-quick strip wg0) 2>/dev/null || { wg-quick down wg0 2>/dev/null || true; wg-quick up wg0 >/dev/null 2>&1; }
  else
    wg-quick up wg0 >/dev/null 2>&1 || true
  fi
}

siguiente_ip_wg() {
  python3 - << 'IP_EOF'
import re
used = {"10.8.0.1"}
try:
    with open("/etc/wireguard/wg0.conf", "r") as f:
        for m in re.findall(r"10\.8\.\d+\.\d+", f.read()):
            used.add(m)
except FileNotFoundError:
    pass
for o3 in range(0, 256):
    for o4 in range(1, 255):
        ip = f"10.8.{o3}.{o4}"
        if ip not in used:
            print(ip)
            raise SystemExit(0)
raise SystemExit(1)
IP_EOF
}

wg_pubkey_servidor() {
  awk -F'= ' '/^PrivateKey/{print $2; exit}' /etc/wireguard/wg0.conf 2>/dev/null | wg pubkey 2>/dev/null
}

regenerar_claves_wg() {
  local MODO="${1:-manual}"
  command -v wg >/dev/null 2>&1 || (apt-get update -qq && apt-get install -y -qq wireguard iptables)
  mkdir -p /etc/wireguard/clients
  local S_PRIV S_PUB C_PRIV C_PUB WAN_IF MTU_CUR
  S_PRIV=$(wg genkey); S_PUB=$(echo "$S_PRIV" | wg pubkey)
  C_PRIV=$(wg genkey); C_PUB=$(echo "$C_PRIV" | wg pubkey)
  WAN_IF=$(ip -4 route show default 2>/dev/null | awk '{print $5; exit}')
  [ -z "$WAN_IF" ] && WAN_IF="eth0"
  MTU_CUR=$(awk -F'= ' '/^MTU/{print $2}' /etc/wireguard/wg0.conf 2>/dev/null)
  [ -z "$MTU_CUR" ] && MTU_CUR="1220"

  wg-quick down wg0 2>/dev/null || true
  rm -f /etc/wireguard/clients/*.conf 2>/dev/null || true
  cat << WG_CONF > /etc/wireguard/wg0.conf
[Interface]
Address = 10.8.0.1/16
ListenPort = 51820
PrivateKey = $S_PRIV
MTU = $MTU_CUR
PostUp = sysctl -w net.ipv4.ip_forward=1; iptables -I FORWARD 1 -i wg0 -j ACCEPT; iptables -I FORWARD 1 -o wg0 -j ACCEPT; iptables -t nat -C POSTROUTING -s 10.8.0.0/16 -o $WAN_IF -j MASQUERADE 2>/dev/null || iptables -t nat -A POSTROUTING -s 10.8.0.0/16 -o $WAN_IF -j MASQUERADE; iptables -t mangle -A FORWARD -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu; iptables -I FORWARD -i wg0 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable
PostDown = iptables -D FORWARD -i wg0 -j ACCEPT; iptables -D FORWARD -o wg0 -j ACCEPT; iptables -D FORWARD -i wg0 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable

# BEGIN_CLIENT principal
[Peer]
PublicKey = $C_PUB
AllowedIPs = 10.8.0.2/32
# END_CLIENT principal
WG_CONF
  chmod 600 /etc/wireguard/wg0.conf

  cat << CLI_CONF > /etc/wireguard/clients/principal.conf
[Interface]
PrivateKey = $C_PRIV
Address = 10.8.0.2/32
DNS = 1.1.1.1, 8.8.8.8
MTU = $MTU_CUR

[Peer]
PublicKey = $S_PUB
AllowedIPs = 0.0.0.0/0
Endpoint = 127.0.0.1:51820
CLI_CONF
  cp /etc/wireguard/clients/principal.conf /etc/wireguard/cliente-ztunnel.conf
  chmod 600 /etc/wireguard/clients/principal.conf /etc/wireguard/cliente-ztunnel.conf
  aplicar_tuning_sistema
  wg-quick up wg0 >/dev/null 2>&1

  if [ "$MODO" != "auto" ]; then
    echo -e "\n  ${M}✔ Claves WireGuard regeneradas en subred /16. Cliente 'principal':${N}\n"
    cat /etc/wireguard/clients/principal.conf
  fi
}

crear_cliente_wg() {
  command -v wg >/dev/null 2>&1 || (apt-get update -qq && apt-get install -y -qq wireguard iptables)
  [ -f /etc/wireguard/wg0.conf ] || regenerar_claves_wg "auto"
  migrar_wg_a_16 >/dev/null 2>&1 || true
  mkdir -p /etc/wireguard/clients

  echo -ne "  ${W}Nombre del cliente (sin espacios): ${N}"
  read -r RAW_NAME
  local CLI_NAME
  CLI_NAME=$(echo "$RAW_NAME" | tr -cd 'A-Za-z0-9_-')
  if [ -z "$CLI_NAME" ]; then
    echo -e "  ${E}✖ Nombre invalido.${N}"
    return
  fi
  if [ -f "/etc/wireguard/clients/${CLI_NAME}.conf" ] || grep -q "^# BEGIN_CLIENT ${CLI_NAME}$" /etc/wireguard/wg0.conf; then
    echo -e "  ${E}✖ Ya existe un cliente llamado '$CLI_NAME'.${N}"
    return
  fi

  local IP_CLI C_PRIV C_PUB S_PUB MTU_CUR
  IP_CLI=$(siguiente_ip_wg)
  if [ -z "$IP_CLI" ]; then
    echo -e "  ${E}✖ No hay IPs disponibles en 10.8.0.0/16.${N}"
    return
  fi
  C_PRIV=$(wg genkey)
  C_PUB=$(echo "$C_PRIV" | wg pubkey)
  S_PUB=$(wg_pubkey_servidor)
  MTU_CUR=$(awk -F'= ' '/^MTU/{print $2}' /etc/wireguard/wg0.conf 2>/dev/null)
  [ -z "$MTU_CUR" ] && MTU_CUR="1220"

  cat << PEER_EOF >> /etc/wireguard/wg0.conf

# BEGIN_CLIENT $CLI_NAME
[Peer]
PublicKey = $C_PUB
AllowedIPs = ${IP_CLI}/32
# END_CLIENT $CLI_NAME
PEER_EOF

  cat << CLI_EOF > "/etc/wireguard/clients/${CLI_NAME}.conf"
[Interface]
PrivateKey = $C_PRIV
Address = ${IP_CLI}/32
DNS = 1.1.1.1, 8.8.8.8
MTU = $MTU_CUR

[Peer]
PublicKey = $S_PUB
AllowedIPs = 0.0.0.0/0
Endpoint = 127.0.0.1:51820
CLI_EOF
  chmod 600 "/etc/wireguard/clients/${CLI_NAME}.conf"
  recargar_wg_en_vivo

  echo -e "\n$TOP"
  echo -e "${BAR}  ${M}✔ Cliente '$CLI_NAME' creado en vivo (sin cortes)${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}IP VPS${N}      ${M}$VPS_IP${N}  |  ${S}NS${N} ${A}$DOMAIN${N}"
  echo -e "${BAR}  ${S}IP Cliente${N}  ${W}${IP_CLI}/32${N}  |  ${S}MTU${N} ${W}$MTU_CUR${N}"
  echo -e "${BAR}  ${S}Privada Cli${N} ${C}$C_PRIV${N}"
  echo -e "${BAR}  ${S}Publica VPS${N} ${C}$S_PUB${N}"
  echo -e "$BOT\n"
  cat "/etc/wireguard/clients/${CLI_NAME}.conf"
}

listar_clientes_wg() {
  local TOTAL_PEERS
  TOTAL_PEERS=$(grep -c '^\[Peer\]' /etc/wireguard/wg0.conf 2>/dev/null || echo 0)
  echo -e "\n  ${C}Subred activa:${N} $(awk -F'= ' '/^Address/{print $2; exit}' /etc/wireguard/wg0.conf 2>/dev/null)  ${S}(Peers totales: ${M}${TOTAL_PEERS}${S})${N}"
  echo -e "  ${C}Clientes guardados en /etc/wireguard/clients:${N}"
  local f name ip_c found=0
  for f in /etc/wireguard/clients/*.conf; do
    [ -f "$f" ] || continue
    found=1
    name=$(basename "$f" .conf)
    ip_c=$(awk -F'= ' '/^Address/{print $2; exit}' "$f")
    printf "   • %-18s %s\n" "$name" "$ip_c"
  done
  [ "$found" = "0" ] && echo -e "   ${S}(Sin archivos en /etc/wireguard/clients; los peers previos siguen en wg0.conf)${N}"
  echo -e "\n  ${C}Conexiones activas (wg show):${N}"
  wg show wg0 latest-handshakes 2>/dev/null | awk '$2>0 {print "   • Peer " substr($1,1,12) "... (activo)"}' || echo -e "   ${S}WireGuard apagado.${N}"
}

ver_cliente_wg() {
  mkdir -p /etc/wireguard/clients
  local f found=0
  for f in /etc/wireguard/clients/*.conf; do
    [ -f "$f" ] || continue
    found=1
    echo "   • $(basename "$f" .conf)"
  done
  if [ "$found" = "0" ]; then
    echo -e "  ${S}No hay clientes guardados aun. Crea uno con la opcion 1.${N}"
    return
  fi
  echo -ne "  ${W}Nombre del cliente a ver: ${N}"
  read -r CLI_VER
  if [ -f "/etc/wireguard/clients/${CLI_VER}.conf" ]; then
    echo -e "\n  ${M}Configuracion de '$CLI_VER' (IP VPS: $VPS_IP | NS: $DOMAIN):${N}\n"
    cat "/etc/wireguard/clients/${CLI_VER}.conf"
  else
    echo -e "  ${E}✖ No existe el cliente '$CLI_VER'.${N}"
  fi
}

eliminar_cliente_wg() {
  mkdir -p /etc/wireguard/clients
  local f found=0
  for f in /etc/wireguard/clients/*.conf; do
    [ -f "$f" ] || continue
    found=1
    echo "   • $(basename "$f" .conf)"
  done
  if [ "$found" = "0" ]; then
    echo -e "  ${S}No hay clientes gestionados para eliminar.${N}"
    return
  fi
  echo -ne "  ${W}Nombre del cliente a eliminar: ${N}"
  read -r CLI_DEL
  if [ -z "$CLI_DEL" ] || [ ! -f "/etc/wireguard/clients/${CLI_DEL}.conf" ]; then
    echo -e "  ${E}✖ No existe el cliente '$CLI_DEL'.${N}"
    return
  fi
  python3 - "$CLI_DEL" << 'DEL_EOF'
import re, sys
name = sys.argv[1]
p = "/etc/wireguard/wg0.conf"
with open(p, "r") as f:
    txt = f.read()
pat = rf"\n?# BEGIN_CLIENT {re.escape(name)}\n.*?# END_CLIENT {re.escape(name)}\n?"
new_txt, _ = re.subn(pat, "\n", txt, flags=re.S)
with open(p, "w") as f:
    f.write(new_txt.rstrip() + "\n")
DEL_EOF
  rm -f "/etc/wireguard/clients/${CLI_DEL}.conf"
  recargar_wg_en_vivo
  echo -e "  ${M}✔ Cliente '$CLI_DEL' eliminado en vivo (demas clientes intactos).${N}"
}

menu_clientes_wg() {
  while true; do
    mostrar_header
    local SUBNET_WG TOTAL_WG
    SUBNET_WG=$(awk -F'= ' '/^Address/{print $2; exit}' /etc/wireguard/wg0.conf 2>/dev/null)
    [ -z "$SUBNET_WG" ] && SUBNET_WG="Sin crear"
    TOTAL_WG=$(grep -c '^\[Peer\]' /etc/wireguard/wg0.conf 2>/dev/null || echo 0)
    echo -e "  ${V}CLIENTES WIREGUARD MULTI-USUARIO${N} ${S}(${C}${SUBNET_WG}${S} | Peers: ${M}${TOTAL_WG}${S})${N}\n"
    echo -e "  ${C}1${N} ${S}›${N} Crear nuevo cliente WireGuard ${S}(en vivo, sin cortes)${N}"
    echo -e "  ${C}2${N} ${S}›${N} Listar clientes y handshakes activos"
    echo -e "  ${C}3${N} ${S}›${N} Ver configuracion (.conf) de un cliente"
    echo -e "  ${C}4${N} ${S}›${N} Eliminar cliente WireGuard ${S}(en vivo)${N}"
    echo -e "  ${C}5${N} ${S}›${N} Migrar subred actual /24 → /16 ${S}(conserva llaves)${N}"
    echo -e "  ${S}0 › Volver${N}\n"
    echo -ne "  ${V}❯${N} "
    read -r OP
    case "$OP" in
      1) crear_cliente_wg; pausa ;;
      2) listar_clientes_wg; pausa ;;
      3) ver_cliente_wg; pausa ;;
      4) eliminar_cliente_wg; pausa ;;
      5)
        if migrar_wg_a_16; then
          echo -e "  ${M}✔ wg0 migrado de /24 a 10.8.0.1/16 sin cambiar tus llaves.${N}"
        else
          echo -e "  ${A}ℹ wg0 ya esta en /16 o aun no ha sido creado.${N}"
        fi
        pausa ;;
      0) return ;;
    esac
  done
}

UDP_DIR="/etc/ztunnel-udp"
UDP_CONF="$UDP_DIR/udp.conf"
UDP_USERS="$UDP_DIR/users.json"

cargar_conf_udp() {
  mkdir -p "$UDP_DIR"
  if [ ! -f "$UDP_CONF" ]; then
    cat << 'UCONF_EOF' > "$UDP_CONF"
HY2_PORT="36712"
HY2_RANGE="20000:40000"
HY2_OBFS="ztunnel-obfs-2026"
HY2_SNI="bing.com"
ZUDP_PORT="36713"
ZUDP_RANGE="40001:55000"
ZUDP_OBFS="ztunnel-zudp-2026"
ZUDP_REPO="https://github.com/ErraCloud/-z-tunnel-versi-n-dns.git"
UCONF_EOF
  fi
  # shellcheck disable=SC1090
  source "$UDP_CONF"
  if [ ! -f "$UDP_USERS" ]; then
    printf '{\n  "tigo": "clave123"\n}\n' > "$UDP_USERS"
    chmod 600 "$UDP_USERS"
  fi
}

guardar_conf_udp() {
  mkdir -p "$UDP_DIR"
  cat << UCONF_W > "$UDP_CONF"
HY2_PORT="$HY2_PORT"
HY2_RANGE="$HY2_RANGE"
HY2_OBFS="$HY2_OBFS"
HY2_SNI="$HY2_SNI"
ZUDP_PORT="$ZUDP_PORT"
ZUDP_RANGE="$ZUDP_RANGE"
ZUDP_OBFS="$ZUDP_OBFS"
ZUDP_REPO="$ZUDP_REPO"
UCONF_W
}

escribir_helper_udp_nat() {
  cat << 'NAT_EOF' > /usr/local/bin/ztunnel-udp-nat.sh
#!/usr/bin/env bash
ACTION="$1"
RANGE="$2"
TARGET="$3"
[ -z "$ACTION" ] || [ -z "$RANGE" ] || [ -z "$TARGET" ] && exit 0
WAN_IF=$(ip -4 route show default 2>/dev/null | awk '{print $5; exit}')
[ -z "$WAN_IF" ] && WAN_IF="eth0"

if [ "$ACTION" = "add" ]; then
  iptables -t nat -C PREROUTING -i "$WAN_IF" -p udp --dport "$RANGE" -j DNAT --to-destination ":$TARGET" 2>/dev/null || \
    iptables -t nat -A PREROUTING -i "$WAN_IF" -p udp --dport "$RANGE" -j DNAT --to-destination ":$TARGET"
  iptables -C INPUT -p udp --dport "$TARGET" -j ACCEPT 2>/dev/null || \
    iptables -I INPUT -p udp --dport "$TARGET" -j ACCEPT
elif [ "$ACTION" = "del" ]; then
  while iptables -t nat -D PREROUTING -i "$WAN_IF" -p udp --dport "$RANGE" -j DNAT --to-destination ":$TARGET" 2>/dev/null; do :; done
fi
exit 0
NAT_EOF
  chmod +x /usr/local/bin/ztunnel-udp-nat.sh
}

sincronizar_hysteria_yaml() {
  cargar_conf_udp
  [ -d /etc/hysteria ] || return 0
  python3 - "$UDP_USERS" "$HY2_PORT" "$HY2_OBFS" << 'PY_HY2'
import json, os, sys
users_path, port, obfs = sys.argv[1], sys.argv[2], sys.argv[3]
with open(users_path, "r", encoding="utf-8") as f:
    users = json.load(f)
if not users:
    users = {"tigo": "clave123"}
lines = [
    f"listen: :{port}",
    "tls:",
    "  cert: /etc/hysteria/server.crt",
    "  key: /etc/hysteria/server.key",
]
if obfs:
    lines += [
        "obfs:",
        "  type: salamander",
        "  salamander:",
        f"    password: {json.dumps(obfs)}",
    ]
lines += [
    "auth:",
    "  type: userpass",
    "  userpass:",
]
for u, p in sorted(users.items()):
    lines.append(f"    {json.dumps(str(u))}: {json.dumps(str(p))}")
with open("/etc/hysteria/config.yaml", "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")
PY_HY2
  chown -R hysteria:hysteria /etc/hysteria 2>/dev/null || true
}

instalar_go_123() {
  export PATH="/usr/local/go/bin:$PATH"
  local CUR_MINOR=0
  if command -v go >/dev/null 2>&1; then
    CUR_MINOR=$(go version 2>/dev/null | sed -nE 's/.*go1\.([0-9]+).*/\1/p')
    [ -z "$CUR_MINOR" ] && CUR_MINOR=0
  fi
  if [ "$CUR_MINOR" -ge 22 ]; then
    return 0
  fi
  echo -e "  ${C}Instalando Go 1.23 para compilar zudp-server...${N}"
  local ARCH GO_ARCH
  ARCH=$(uname -m)
  case "$ARCH" in
    x86_64|amd64) GO_ARCH="amd64" ;;
    aarch64|arm64) GO_ARCH="arm64" ;;
    *) echo -e "  ${E}✖ Arquitectura no soportada: $ARCH${N}"; return 1 ;;
  esac
  command -v curl >/dev/null 2>&1 || (apt-get update -qq && apt-get install -y -qq curl tar git)
  curl -fsSL "https://go.dev/dl/go1.23.6.linux-${GO_ARCH}.tar.gz" -o /tmp/go123.tar.gz || return 1
  rm -rf /usr/local/go
  tar -C /usr/local -xzf /tmp/go123.tar.gz && rm -f /tmp/go123.tar.gz
  ln -sf /usr/local/go/bin/go /usr/local/bin/go
  ln -sf /usr/local/go/bin/gofmt /usr/local/bin/gofmt
  export PATH="/usr/local/go/bin:$PATH"
}

instalar_hysteria2() {
  aplicar_tuning_sistema
  cargar_conf_udp
  escribir_helper_udp_nat
  command -v curl >/dev/null 2>&1 || (apt-get update -qq && apt-get install -y -qq curl openssl iptables)
  if ! command -v hysteria >/dev/null 2>&1; then
    echo -e "  ${C}Descargando e instalando Hysteria v2...${N}"
    bash <(curl -fsSL https://get.hy2.sh/) >/dev/null 2>&1 || {
      echo -e "  ${E}✖ Error descargando Hysteria v2.${N}"
      return 1
    }
  fi
  mkdir -p /etc/hysteria /etc/systemd/system/hysteria-server.service.d
  if [ ! -f /etc/hysteria/server.crt ] || [ ! -f /etc/hysteria/server.key ]; then
    openssl req -x509 -nodes -newkey ec:<(openssl ecparam -name prime256v1) \
      -keyout /etc/hysteria/server.key -out /etc/hysteria/server.crt \
      -subj "/CN=${HY2_SNI}" -days 3650 >/dev/null 2>&1
  fi
  sincronizar_hysteria_yaml
  cat << HY2_DROP > /etc/systemd/system/hysteria-server.service.d/ztunnel.conf
[Service]
LimitNOFILE=65536
ExecStartPost=+/usr/local/bin/ztunnel-udp-nat.sh add ${HY2_RANGE} ${HY2_PORT}
ExecStopPost=+/usr/local/bin/ztunnel-udp-nat.sh del ${HY2_RANGE} ${HY2_PORT}
HY2_DROP
  systemctl daemon-reload
  systemctl enable --now hysteria-server.service >/dev/null 2>&1
  systemctl restart hysteria-server.service >/dev/null 2>&1
  sleep 1
  local RANGE_APP="${HY2_RANGE/:/-}"
  echo -e "\n$TOP"
  echo -e "${BAR}  ${M}✔ Hysteria v2 Multi-Usuario activo${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}Host / IP${N}   ${M}$VPS_IP${N}"
  echo -e "${BAR}  ${S}Rango UDP${N}   ${W}${RANGE_APP}${N} ${S}(base :${HY2_PORT} | no toca :53)${N}"
  echo -e "${BAR}  ${S}Ofuscacion${N}  ${C}$HY2_OBFS${N} ${S}(Salamander)${N}"
  echo -e "${BAR}  ${S}SNI${N}         ${A}$HY2_SNI${N} ${S}(Permitir inseguro: ON)${N}"
  echo -e "$BOT"
}

instalar_zudp() {
  aplicar_tuning_sistema
  cargar_conf_udp
  escribir_helper_udp_nat
  command -v git >/dev/null 2>&1 || (apt-get update -qq && apt-get install -y -qq git curl iptables)

  local ZUDP_SRC=""
  for d in /root/ztunnel-repo/zudp /root/z-tunnel-app/zudp /root/zudp; do
    if [ -d "$d/cmd/zudp-server" ]; then
      ZUDP_SRC="$d"
      break
    fi
  done

  if [ -z "$ZUDP_SRC" ]; then
    echo -e "  ${C}Buscando codigo fuente zudp/ en GitHub...${N}"
    echo -ne "  ${W}Repo GitHub [${ZUDP_REPO}]: ${N}"
    read -r INPUT_REPO
    [ -n "$INPUT_REPO" ] && ZUDP_REPO="$INPUT_REPO" && guardar_conf_udp
    if [ -d /root/z-tunnel-app/.git ]; then
      git -C /root/z-tunnel-app pull --ff-only >/dev/null 2>&1 || true
    else
      rm -rf /root/z-tunnel-app
      git clone --depth 1 "$ZUDP_REPO" /root/z-tunnel-app || {
        echo -e "  ${E}✖ No se pudo clonar el repo (si es privado, subelo o copialo en /root/zudp).${N}"
        return 1
      }
    fi
    if [ -d /root/z-tunnel-app/zudp/cmd/zudp-server ]; then
      ZUDP_SRC="/root/z-tunnel-app/zudp"
    else
      echo -e "  ${E}✖ Aun no existe la carpeta zudp/cmd/zudp-server en el repositorio.${N}"
      echo -e "  ${S}Ejecuta primero el prompt de Z-UDP en Google AI Studio, sube a GitHub y vuelve a pulsar esta opcion.${N}"
      return 1
    fi
  fi

  instalar_go_123 || return 1
  echo -e "  ${C}Compilando zudp-server desde ${ZUDP_SRC}...${N}"
  (cd "$ZUDP_SRC" && CGO_ENABLED=0 /usr/local/go/bin/go build -o /usr/local/bin/zudp-server ./cmd/zudp-server) || {
    echo -e "  ${E}✖ Fallo al compilar zudp-server.${N}"
    return 1
  }
  chmod +x /usr/local/bin/zudp-server

  cat << ZUDP_SVC > /etc/systemd/system/zudp-server.service
[Unit]
Description=Z-Tunnel Z-UDP Propio Multi-Usuario (Go)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
LimitNOFILE=65536
ExecStart=/usr/local/bin/zudp-server -listen :${ZUDP_PORT} -obfs ${ZUDP_OBFS} -users ${UDP_USERS}
ExecStartPost=/usr/local/bin/ztunnel-udp-nat.sh add ${ZUDP_RANGE} ${ZUDP_PORT}
ExecStopPost=/usr/local/bin/ztunnel-udp-nat.sh del ${ZUDP_RANGE} ${ZUDP_PORT}
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
ZUDP_SVC

  systemctl daemon-reload
  systemctl enable --now zudp-server.service >/dev/null 2>&1
  systemctl restart zudp-server.service >/dev/null 2>&1
  sleep 1
  local RANGE_APP="${ZUDP_RANGE/:/-}"
  echo -e "\n$TOP"
  echo -e "${BAR}  ${M}✔ Z-UDP Propio (Go) Multi-Usuario activo${N}"
  echo -e "$MID"
  echo -e "${BAR}  ${S}Host / IP${N}   ${M}$VPS_IP${N}"
  echo -e "${BAR}  ${S}Rango UDP${N}   ${W}${RANGE_APP}${N} ${S}(base :${ZUDP_PORT} | no toca :53)${N}"
  echo -e "${BAR}  ${S}Ofuscacion${N}  ${C}$ZUDP_OBFS${N}"
  echo -e "${BAR}  ${S}Usuarios${N}    ${A}$UDP_USERS${N}"
  echo -e "$BOT"
}

recargar_servicios_udp() {
  sincronizar_hysteria_yaml
  svc_on hysteria-server.service && systemctl restart hysteria-server.service >/dev/null 2>&1 || true
  if svc_on zudp-server.service; then
    systemctl kill -s HUP zudp-server.service 2>/dev/null || systemctl restart zudp-server.service >/dev/null 2>&1 || true
  fi
}

crear_usuario_udp() {
  cargar_conf_udp
  echo -ne "  ${W}Usuario UDP (sin espacios): ${N}"
  read -r RAW_U
  local U_NAME
  U_NAME=$(echo "$RAW_U" | tr -cd 'A-Za-z0-9_.-')
  [ -z "$U_NAME" ] && echo -e "  ${E}✖ Usuario invalido.${N}" && return
  echo -ne "  ${W}Contrasena: ${N}"
  read -r U_PASS
  [ -z "$U_PASS" ] && echo -e "  ${E}✖ Contrasena vacia.${N}" && return

  python3 - "$UDP_USERS" "$U_NAME" "$U_PASS" << 'PY_ADD'
import json, sys
p, u, pw = sys.argv[1], sys.argv[2], sys.argv[3]
with open(p, "r", encoding="utf-8") as f:
    d = json.load(f)
d[u] = pw
with open(p, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2, sort_keys=True)
PY_ADD
  recargar_servicios_udp
  echo -e "  ${M}✔ Usuario '$U_NAME' activo en Hysteria v2 y Z-UDP Propio.${N}"
}

listar_usuarios_udp() {
  cargar_conf_udp
  echo -e "\n  ${C}Credenciales UDP para Z-Tunnel Custom (IP: ${M}$VPS_IP${C}):${N}"
  echo -e "   • Hysteria v2 : Rango ${W}${HY2_RANGE/:/-}${N} | Obfs: ${C}${HY2_OBFS}${N} | SNI: ${A}${HY2_SNI}${N}"
  echo -e "   • Z-UDP Propio: Rango ${W}${ZUDP_RANGE/:/-}${N} | Obfs: ${C}${ZUDP_OBFS}${N}\n"
  echo -e "  ${C}Usuarios registrados:${N}"
  python3 - "$UDP_USERS" << 'PY_LS'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    d = json.load(f)
for u, pw in sorted(d.items()):
    print(f"   • {u:<18} clave: {pw}")
PY_LS
}

eliminar_usuario_udp() {
  cargar_conf_udp
  listar_usuarios_udp
  echo -ne "\n  ${W}Usuario a eliminar: ${N}"
  read -r U_DEL
  [ -z "$U_DEL" ] && return
  python3 - "$UDP_USERS" "$U_DEL" << 'PY_RM'
import json, sys
p, u = sys.argv[1], sys.argv[2]
with open(p, "r", encoding="utf-8") as f:
    d = json.load(f)
if u in d:
    del d[u]
    with open(p, "w", encoding="utf-8") as f:
        json.dump(d, f, indent=2, sort_keys=True)
    print("OK")
else:
    print("NO")
PY_RM
  recargar_servicios_udp
  echo -e "  ${M}✔ Lista de usuarios UDP actualizada.${N}"
}

editar_claves_udp() {
  cargar_conf_udp
  echo -ne "  ${W}Clave Salamander Hysteria v2 [${HY2_OBFS}]: ${N}"; read -r V1; [ -n "$V1" ] && HY2_OBFS="$V1"
  echo -ne "  ${W}SNI certificado Hysteria v2 [${HY2_SNI}]: ${N}"; read -r V2; [ -n "$V2" ] && HY2_SNI="$V2"
  echo -ne "  ${W}Clave ofuscacion Z-UDP Propio [${ZUDP_OBFS}]: ${N}"; read -r V3; [ -n "$V3" ] && ZUDP_OBFS="$V3"
  guardar_conf_udp
  sincronizar_hysteria_yaml
  if [ -f /etc/systemd/system/zudp-server.service ]; then
    sed -i "s|-obfs [^ ]*|-obfs ${ZUDP_OBFS}|" /etc/systemd/system/zudp-server.service
    systemctl daemon-reload
  fi
  svc_on hysteria-server.service && systemctl restart hysteria-server.service >/dev/null 2>&1 || true
  svc_on zudp-server.service && systemctl restart zudp-server.service >/dev/null 2>&1 || true
  echo -e "  ${M}✔ Claves UDP actualizadas y servicios recargados.${N}"
}

menu_usuarios_udp() {
  cargar_conf_udp
  while true; do
    mostrar_header
    local CNT_U
    CNT_U=$(python3 -c "import json; print(len(json.load(open('$UDP_USERS'))))" 2>/dev/null || echo 0)
    echo -e "  ${V}USUARIOS UDP (HYSTERIA v2 + Z-UDP)${N} ${S}(Usuarios: ${M}${CNT_U}${S})${N}\n"
    echo -e "  ${C}1${N} ${S}›${N} Crear o actualizar usuario UDP"
    echo -e "  ${C}2${N} ${S}›${N} Listar usuarios y datos para Z-Tunnel Custom"
    echo -e "  ${C}3${N} ${S}›${N} Eliminar usuario UDP"
    echo -e "  ${C}4${N} ${S}›${N} Cambiar claves de ofuscacion y SNI"
    echo -e "  ${C}5${N} ${S}›${N} Ver logs de Hysteria v2 y Z-UDP"
    echo -e "  ${S}0 › Volver${N}\n"
    echo -ne "  ${V}❯${N} "
    read -r OP
    case "$OP" in
      1) crear_usuario_udp; pausa ;;
      2) listar_usuarios_udp; pausa ;;
      3) eliminar_usuario_udp; pausa ;;
      4) editar_claves_udp; pausa ;;
      5)
        echo -e "\n  ${C}--- Hysteria v2 ---${N}"
        journalctl -u hysteria-server.service -n 8 --no-pager 2>/dev/null || echo "  Sin logs"
        echo -e "\n  ${C}--- Z-UDP Propio ---${N}"
        journalctl -u zudp-server.service -n 8 --no-pager 2>/dev/null || echo "  Sin logs"
        pausa ;;
      0) return ;;
    esac
  done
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
    printf "  ${C} 1${N} ${S}›${N} %-29s %b\n" "WG + DNS Base32 (UDP 53)" "$(dot "$(st_wg_b32)")"
    printf "  ${C} 2${N} ${S}›${N} %-29s %b\n" "WG + DNS Binario 1-a-1 (UDP53)" "$(dot "$(st_wg_bin)")"
    printf "  ${C} 3${N} ${S}›${N} %-29s %b\n" "WG + DNS EDNS0/Push (UDP 53)" "$(dot "$(st_wg_edns)")"
    printf "  ${C} 4${N} ${S}›${N} %-29s %b\n" "DNSTT / SlowDNS (UDP 53)" "$(dot "$(st_dnstt)")"
    printf "  ${C} 5${N} ${S}›${N} %-29s %b\n" "Stunnel SSL (TCP 53/853)" "$(dot "$(st_stunnel)")"
    printf "  ${C} 6${N} ${S}›${N} %-29s %b\n" "SSH Directo (TCP 53/853)" "$(dot "$(st_ssh_dir)")"
    printf "  ${C} 7${N} ${S}›${N} %-29s %b\n" "Dropbear (TCP 2222)" "$(dot "$(st_drop)")"
    printf "  ${C} 8${N} ${S}›${N} %-29s %b\n" "Proxy HTTP/WS (TCP 80/443)" "$(dot "$(st_ws_proxy)")"
    printf "  ${C} 9${N} ${S}›${N} %-29s %b\n" "BadVPN UDPGW (UDP 7300)" "$(dot "$(st_badvpn)")"
    printf "  ${C}10${N} ${S}›${N} %-29s %b\n" "Hysteria v2 (UDP 36712)" "$(dot "$(st_hy2)")"
    printf "  ${C}11${N} ${S}›${N} %-29s %b\n" "Z-UDP Propio (UDP 36713)" "$(dot "$(st_zudp)")"
    echo -e "  ${E}12${N} ${S}›${N} Detener todos y liberar puertos"
    echo -e "  ${S} 0 › Volver${N}\n"
    echo -ne "  ${V}❯${N} "
    read -r OP
    case "$OP" in
      1) instalar_wg_base32; pausa ;;
      2) instalar_wg_binario; pausa ;;
      3) instalar_wg_edns0; pausa ;;
      4) instalar_dnstt; pausa ;;
      5) instalar_stunnel; pausa ;;
      6) instalar_ssh_directo; pausa ;;
      7) instalar_dropbear; echo -e "  ${M}✔ Dropbear activo en 127.0.0.1:2222${N}"; pausa ;;
      8) instalar_ws_proxy; pausa ;;
      9) instalar_badvpn; pausa ;;
      10) instalar_hysteria2; pausa ;;
      11) instalar_zudp; pausa ;;
      12) liberar_udp_53; liberar_tcp_53_853; systemctl stop dropbear-tigo.service ws-proxy.service badvpn-udpgw.service hysteria-server.service zudp-server.service 2>/dev/null || true; echo -e "  ${M}✓ Puertos liberados.${N}"; pausa ;;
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
    printf "  ${C}1${N} ${S}›${N} %-26s %b\n" "Tuning Linux (BBR+8MB+65K)" "$(dot "$(st_bbr)")"
    echo -e "  ${C}2${N} ${S}›${N} Ver puertos y procesos activos (ss)"
    echo -e "  ${C}3${N} ${S}›${N} Reiniciar servicios encendidos"
    echo -e "  ${C}4${N} ${S}›${N} Limpiar cache RAM"
    echo -e "  ${C}5${N} ${S}›${N} Ver estado WireGuard (wg show)"
    echo -e "  ${C}6${N} ${S}›${N} Ver logs WG+DNS (clientes/Push)"
    echo -e "  ${S}0 › Volver${N}\n"
    echo -ne "  ${V}❯${N} "
    read -r OP
    case "$OP" in
      1)
        aplicar_tuning_sistema
        echo -e "  ${M}✔ Tuning Linux permanente (BBR, 8MB UDP, 65K sockets, conntrack) aplicado.${N}"; pausa ;;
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
      6)
        echo ""; journalctl -u dns-wg.service -n 15 --no-pager 2>/dev/null || echo -e "  ${S}Sin logs de dns-wg.${N}"; pausa ;;
      0) return ;;
    esac
  done
}

[ -f /etc/sysctl.d/99-dns-wg.conf ] || aplicar_tuning_sistema
while true; do
  mostrar_header
  echo -e "  ${C}1${N} ${S}›${N} ${W}Protocolos y Puertos${N}      ${S}(Auto-libera)${N}"
  echo -e "  ${C}2${N} ${S}›${N} ${W}Usuarios y Contrasenas${N}    ${S}(SSH / Root)${N}"
  echo -e "  ${C}3${N} ${S}›${N} ${W}Claves Privadas y DNS${N}     ${S}(DNSTT/WG/SSL)${N}"
  echo -e "  ${C}4${N} ${S}›${N} ${W}Red, Puertos y Sistema${N}    ${S}(BBR / ss / RAM)${N}"
  echo -e "  ${C}5${N} ${S}›${N} ${W}Ver Credenciales${N}          ${S}(Datos y llaves)${N}"
  echo -e "  ${C}6${N} ${S}›${N} ${W}Clientes WireGuard (/16)${N}  ${S}(Multi-usuario)${N}"
  echo -e "  ${C}7${N} ${S}›${N} ${W}Usuarios UDP (Hy2/ZUDP)${N}   ${S}(Hysteria y Z-UDP)${N}"
  echo -e "  ${S}0 › Salir${N}\n"
  echo -ne "  ${V}❯${N} "
  read -r OPT
  case "$OPT" in
    1) menu_protocolos ;;
    2) menu_usuarios ;;
    3) menu_claves ;;
    4) menu_herramientas ;;
    5) ver_credenciales; pausa ;;
    6) menu_clientes_wg ;;
    7) menu_usuarios_udp ;;
    0) clear; exit 0 ;;
  esac
done
