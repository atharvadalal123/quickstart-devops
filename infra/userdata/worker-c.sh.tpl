#!/bin/bash
# Worker C startup script — runs as root on first boot
set -euo pipefail
exec > /var/log/worker-c-startup.log 2>&1

echo "=== Worker C startup $(date) ==="

# System deps
dnf update -y
dnf install -y git

# Node.js 20 via NodeSource
curl -fsSL https://rpm.nodesource.com/setup_20.x | bash -
dnf install -y nodejs

# Clone repo
git clone ${repo_url} /opt/quickstart-devops
cd /opt/quickstart-devops/workers/worker-c

# Install deps and build
npm ci
npm run build

# Install systemd unit
cat > /etc/systemd/system/worker-c.service << UNIT
[Unit]
Description=Quickstart Worker C (TypeScript orchestrator)
After=network.target

[Service]
User=ec2-user
WorkingDirectory=/opt/quickstart-devops/workers/worker-c
ExecStart=/usr/bin/node dist/worker_c.js
Restart=always
RestartSec=5
Environment=RPC_PORT=50053
Environment=WORKER_B_ADDR=${worker_b_addr}

[Install]
WantedBy=multi-user.target
UNIT

chown -R ec2-user:ec2-user /opt/quickstart-devops

systemctl daemon-reload
systemctl enable --now worker-c

echo "=== Worker C startup complete $(date) ==="
