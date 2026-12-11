#!/usr/bin/env bash
set -euo pipefail

PORTS="${1:-80,443}"

systemctl disable --now ws80.service stunnel-443.service 2>/dev/null || true

cat << 'EOF' > /usr/local/bin/ws_proxy.py
import os
import socket
import threading

TARGET_HOST = "127.0.0.1"
TARGET_PORT = 22
PORTS = [int(p.strip()) for p in os.environ.get("WS_PORTS", "80,443").split(",") if p.strip()]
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
    print(f"[ws_proxy] Escuchando en 0.0.0.0:{port} -> {TARGET_HOST}:{TARGET_PORT}", flush=True)
    while True:
        conn, _ = srv.accept()
        threading.Thread(target=handle_client, args=(conn,), daemon=True).start()

if __name__ == "__main__":
    threads = []
    for p in PORTS:
        t = threading.Thread(target=serve_port, args=(p,), daemon=True)
        t.start()
        threads.append(t)
    for t in threads:
        t.join()
EOF

cat << EOF > /etc/systemd/system/ws-proxy.service
[Unit]
Description=Z-Tunnel Proxy HTTP/WS Multipuerto (80/443) a SSH
After=network.target ssh.service

[Service]
Environment="WS_PORTS=${PORTS}"
ExecStart=/usr/bin/python3 -u /usr/local/bin/ws_proxy.py
Restart=always
RestartSec=1
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF

if [ ! -x /usr/local/bin/badvpn-udpgw ]; then
  apt-get update -qq
  apt-get install -y -qq cmake build-essential git
  rm -rf /tmp/badvpn
  git clone --depth 1 https://github.com/ambrop72/badvpn.git /tmp/badvpn
  mkdir -p /tmp/badvpn/build
  cmake -S /tmp/badvpn -B /tmp/badvpn/build -DBUILD_NOTHING_BY_DEFAULT=1 -DBUILD_UDPGW=1
  cmake --build /tmp/badvpn/build -j"$(nproc)"
  cp /tmp/badvpn/build/udpgw/badvpn-udpgw /usr/local/bin/badvpn-udpgw
  chmod +x /usr/local/bin/badvpn-udpgw
  rm -rf /tmp/badvpn
fi

cat << 'EOF' > /etc/systemd/system/badvpn-udpgw.service
[Unit]
Description=BadVPN UDPGW (puerto 7300)
After=network.target

[Service]
ExecStart=/usr/local/bin/badvpn-udpgw --listen-addr 127.0.0.1:7300 --max-clients 512 --max-connections-for-client 32
Restart=always
RestartSec=1

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now ws-proxy.service badvpn-udpgw.service
ss -tlnp | grep -E ':(80|443|7300) '
