#!/bin/bash
# Worker B startup script — runs as root on first boot
set -euo pipefail
exec > /var/log/worker-b-startup.log 2>&1

echo "=== Worker B startup $(date) ==="

# System deps
dnf update -y
dnf install -y git

# Node.js 20 via NodeSource
curl -fsSL https://rpm.nodesource.com/setup_20.x | bash -
dnf install -y nodejs

# Clone repo
git clone ${repo_url} /opt/quickstart-devops
cd /opt/quickstart-devops/workers/worker-b

# Install deps and build
npm ci
npm run build

# Install systemd unit
cat > /etc/systemd/system/worker-b.service << UNIT
[Unit]
Description=Quickstart Worker B (TypeScript middleware)
After=network.target

[Service]
User=ec2-user
WorkingDirectory=/opt/quickstart-devops/workers/worker-b
ExecStart=/usr/bin/node dist/worker_b.js
Restart=always
RestartSec=5
Environment=RPC_PORT=50052
Environment=WORKER_A_ADDR=${worker_a_addr}

[Install]
WantedBy=multi-user.target
UNIT

chown -R ec2-user:ec2-user /opt/quickstart-devops

systemctl daemon-reload
systemctl enable --now worker-b

echo "=== Worker B startup complete $(date) ==="
