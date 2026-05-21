#!/bin/bash
# Gateway startup script — runs as root on first boot
set -euo pipefail
exec > /var/log/gateway-startup.log 2>&1

echo "=== Gateway startup $(date) ==="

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
  --python_out=/opt/quickstart-devops/gateway \
  --grpc_python_out=/opt/quickstart-devops/gateway \
  /opt/quickstart-devops/proto/worker.proto

# Install Python deps
cd /opt/quickstart-devops/gateway
python3.11 -m venv .venv
.venv/bin/pip install --upgrade pip
.venv/bin/pip install -r requirements.txt

# Install systemd unit
cat > /etc/systemd/system/gateway.service << UNIT
[Unit]
Description=Quickstart API Gateway (FastAPI)
After=network.target

[Service]
User=ec2-user
WorkingDirectory=/opt/quickstart-devops/gateway
ExecStart=/opt/quickstart-devops/gateway/.venv/bin/uvicorn gateway:app --host 0.0.0.0 --port 80
Restart=always
RestartSec=5
Environment=WORKER_C_ADDR=${worker_c_addr}

[Install]
WantedBy=multi-user.target
UNIT

chown -R ec2-user:ec2-user /opt/quickstart-devops

systemctl daemon-reload
systemctl enable --now gateway

echo "=== Gateway startup complete $(date) ==="
