#!/bin/bash
# gen-proto.sh — generate gRPC stubs from proto/worker.proto
# Run this locally before committing, or let the startup scripts handle it on VMs.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROTO="$SCRIPT_DIR/proto/worker.proto"

echo "Generating Python stubs..."
pip install grpcio-tools==1.64.1 --quiet
python -m grpc_tools.protoc \
  -I"$SCRIPT_DIR/proto" \
  --python_out="$SCRIPT_DIR/workers/worker-a" \
  --grpc_python_out="$SCRIPT_DIR/workers/worker-a" \
  "$PROTO"

python -m grpc_tools.protoc \
  -I"$SCRIPT_DIR/proto" \
  --python_out="$SCRIPT_DIR/gateway" \
  --grpc_python_out="$SCRIPT_DIR/gateway" \
  "$PROTO"

echo "Stubs generated."
echo ""
echo "Note: TypeScript workers use @grpc/proto-loader at runtime"
echo "and do not need pre-generated stubs."
