"""
API Gateway
Accepts HTTP POST /infer, calls Worker C over gRPC, returns JSON.
Runs on the public-facing VM — the only VM with a public IP.

Environment variables:
  WORKER_C_ADDR   — internal IP:port of Worker C (default: localhost:50053)
  PORT            — HTTP port to listen on        (default: 80)
"""

import os
import time
import logging
from contextlib import asynccontextmanager

import grpc
import worker_pb2
import worker_pb2_grpc
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

logging.basicConfig(level=logging.INFO, format="%(asctime)s [gateway] %(message)s")
log = logging.getLogger(__name__)

WORKER_C_ADDR = os.environ.get("WORKER_C_ADDR", "localhost:50053")

# ---------------------------------------------------------------------------
# gRPC channel — created once at startup, reused across requests
# ---------------------------------------------------------------------------
channel: grpc.Channel
stub: worker_pb2_grpc.WorkerStub

@asynccontextmanager
async def lifespan(app: FastAPI):
    global channel, stub
    log.info(f"Connecting to Worker C at {WORKER_C_ADDR}")
    channel = grpc.insecure_channel(WORKER_C_ADDR)
    stub = worker_pb2_grpc.WorkerStub(channel)
    yield
    channel.close()

app = FastAPI(title="Quickstart Inference API", lifespan=lifespan)

# ---------------------------------------------------------------------------
# Request / response schemas
# ---------------------------------------------------------------------------
class InferRequest(BaseModel):
    prompt: str = Field(..., description="The input prompt for the model", min_length=1, max_length=4096)
    max_tokens: int = Field(128, description="Maximum tokens to generate", ge=1, le=512)
    temperature: float = Field(0.7, description="Sampling temperature", ge=0.0, le=2.0)

class InferResponse(BaseModel):
    output: str
    model: str
    tokens_used: int
    latency_ms: int

# ---------------------------------------------------------------------------
# Routes
# ---------------------------------------------------------------------------
@app.get("/health")
def health():
    try:
        resp = stub.Health(worker_pb2.HealthRequest(), timeout=5)
        return {"status": "ok", "worker_chain": resp.status}
    except grpc.RpcError as e:
        return JSONResponse(status_code=503, content={"status": "degraded", "detail": str(e)})

@app.post("/infer", response_model=InferResponse)
def infer(body: InferRequest):
    log.info(f"POST /infer prompt={body.prompt[:60]!r}")
    t0 = time.time()
    try:
        response = stub.Run(
            worker_pb2.RunRequest(
                prompt=body.prompt,
                max_tokens=body.max_tokens,
                temperature=body.temperature,
            ),
            timeout=60,
        )
        latency_ms = round((time.time() - t0) * 1000)
        log.info(f"Inference complete in {latency_ms}ms, tokens={response.tokens_used}")
        return InferResponse(
            output=response.text,
            model=response.model or "quickstart-slm-v1",
            tokens_used=response.tokens_used,
            latency_ms=latency_ms,
        )
    except grpc.RpcError as e:
        log.error(f"gRPC error: {e.code()} — {e.details()}")
        raise HTTPException(status_code=502, detail=f"Worker error: {e.details()}")

@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    log.error(f"Unhandled error: {exc}")
    return JSONResponse(status_code=500, content={"detail": "Internal server error"})
