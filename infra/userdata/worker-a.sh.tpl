#!/bin/bash
# Worker A startup script — runs as root on first boot
set -euo pipefail
exec > /var/log/worker-a-startup.log 2>&1

echo "=== Worker A startup $(date) ==="

# System deps
dnf update -y
dnf install -y python3.11 python3.11-pip python3.11-devel git gcc

# Clone repo
git clone ${repo_url} /opt/quickstart-devops
cd /opt/quickstart-devops

# Generate gRPC stubs from proto
cd /tmp
pip3.11 install grpcio-tools==1.64.1
python3.11 -m grpc_tools.protoc \
  -I/opt/quickstart-devops/proto \
  --python_out=/opt/quickstart-devops/workers/worker-a \
  --grpc_python_out=/opt/quickstart-devops/workers/worker-a \
  /opt/quickstart-devops/proto/worker.proto

# Install Python deps
cd /opt/quickstart-devops/workers/worker-a
python3.11 -m venv .venv
.venv/bin/pip install --upgrade pip
.venv/bin/pip install -r requirements.txt

# Install systemd unit
cat > /etc/systemd/system/worker-a.service << 'UNIT'
[Unit]
Description=Quickstart Worker A (Python model host)
After=network.target

[Service]
User=ec2-user
WorkingDirectory=/opt/quickstart-devops/workers/worker-a
ExecStart=/opt/quickstart-devops/workers/worker-a/.venv/bin/python worker_a.py
Restart=always
RestartSec=5
Environment=RPC_PORT=50051

[Install]
WantedBy=multi-user.target
UNIT

chown -R ec2-user:ec2-user /opt/quickstart-devops

systemctl daemon-reload
systemctl enable --now worker-a

echo "=== Worker A startup complete $(date) ==="
