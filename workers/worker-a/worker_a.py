"""
Worker A — Python model host
Runs the SLM (small language model) and exposes it over gRPC.
Other workers call this one; it never calls out to another worker.
"""

import os
import time
import logging
import grpc
from concurrent import futures

import worker_pb2
import worker_pb2_grpc

logging.basicConfig(level=logging.INFO, format="%(asctime)s [worker-a] %(message)s")
log = logging.getLogger(__name__)

PORT = int(os.environ.get("RPC_PORT", "50051"))

# ---------------------------------------------------------------------------
# Tiny stub model — replace with your actual SLM loader
# e.g. from transformers import pipeline; pipe = pipeline("text-generation", ...)
# ---------------------------------------------------------------------------
def load_model():
    log.info("Loading model...")
    time.sleep(1)  # simulate load time
    log.info("Model ready.")
    return None  # replace with actual model object


def run_inference(model, prompt: str, max_tokens: int, temperature: float) -> tuple[str, int]:
    """
    Replace the body of this function with your actual model call.
    Example with HuggingFace transformers:

        outputs = model(prompt, max_new_tokens=max_tokens, temperature=temperature)
        text = outputs[0]["generated_text"][len(prompt):]
        tokens_used = len(text.split())
        return text, tokens_used
    """
    # Stub response for scaffolding purposes
    stub_text = f"[Worker A] Inference result for: '{prompt[:40]}...'" if len(prompt) > 40 else f"[Worker A] Inference result for: '{prompt}'"
    tokens_used = len(stub_text.split())
    return stub_text, tokens_used


# ---------------------------------------------------------------------------
# gRPC servicer
# ---------------------------------------------------------------------------
class WorkerServicer(worker_pb2_grpc.WorkerServicer):
    def __init__(self, model):
        self.model = model

    def Run(self, request, context):
        log.info(f"Run request: prompt={request.prompt[:60]!r}, max_tokens={request.max_tokens}")
        try:
            text, tokens_used = run_inference(
                self.model,
                request.prompt,
                request.max_tokens or 128,
                request.temperature or 0.7,
            )
            return worker_pb2.RunResponse(
                text=text,
                tokens_used=tokens_used,
                model="quickstart-slm-v1",
            )
        except Exception as e:
            log.error(f"Inference error: {e}")
            context.set_code(grpc.StatusCode.INTERNAL)
            context.set_details(str(e))
            return worker_pb2.RunResponse()

    def Health(self, request, context):
        return worker_pb2.HealthResponse(status="ok")


def serve():
    model = load_model()
    server = grpc.server(futures.ThreadPoolExecutor(max_workers=4))
    worker_pb2_grpc.add_WorkerServicer_to_server(WorkerServicer(model), server)
    server.add_insecure_port(f"0.0.0.0:{PORT}")
    server.start()
    log.info(f"Worker A listening on port {PORT}")
    server.wait_for_termination()


if __name__ == "__main__":
    serve()
