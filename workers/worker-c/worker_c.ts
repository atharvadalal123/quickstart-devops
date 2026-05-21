import * as grpc from "@grpc/grpc-js";
import * as protoLoader from "@grpc/proto-loader";
import * as path from "path";

/**
 * Worker C — TypeScript orchestrator
 *
 * This is the first worker in the RPC chain. The API gateway calls this one.
 * Worker C orchestrates the request: it calls Worker B (middleware),
 * which in turn calls Worker A (model host).
 *
 * You can add retries, fallbacks, prompt routing, or A/B logic here.
 *
 * Environment variables:
 *   WORKER_B_ADDR  — internal IP:port of Worker B  (default: localhost:50052)
 *   RPC_PORT       — port this worker listens on    (default: 50053)
 */

const WORKER_B_ADDR = process.env.WORKER_B_ADDR ?? "localhost:50052";
const PORT = process.env.RPC_PORT ?? "50053";
const PROTO_PATH = path.join(__dirname, "../../proto/worker.proto");

// ---------------------------------------------------------------------------
// Load proto
// ---------------------------------------------------------------------------
const packageDef = protoLoader.loadSync(PROTO_PATH, {
  keepCase: true,
  longs: String,
  enums: String,
  defaults: true,
  oneofs: true,
});
const proto = grpc.loadPackageDefinition(packageDef) as any;

// ---------------------------------------------------------------------------
// Client stub → Worker B
// ---------------------------------------------------------------------------
const workerBClient = new proto.worker.Worker(
  WORKER_B_ADDR,
  grpc.credentials.createInsecure()
);

function callWorkerB(prompt: string, maxTokens: number, temperature: number): Promise<any> {
  return new Promise((resolve, reject) => {
    workerBClient.Run({ prompt, max_tokens: maxTokens, temperature }, (err: any, res: any) => {
      if (err) reject(err);
      else resolve(res);
    });
  });
}

// ---------------------------------------------------------------------------
// Orchestration logic — add retries, routing, or prompt augmentation here
// ---------------------------------------------------------------------------
async function orchestrate(prompt: string, maxTokens: number, temperature: number) {
  console.log(`[worker-c] Orchestrating: prompt=${prompt.slice(0, 60)}`);

  // Example: you could route different prompts to different models here
  // For now, forward everything straight to Worker B
  const result = await callWorkerB(prompt, maxTokens, temperature);
  return result;
}

// ---------------------------------------------------------------------------
// gRPC server — Worker C
// ---------------------------------------------------------------------------
const server = new grpc.Server();

server.addService(proto.worker.Worker.service, {
  Run: async (call: any, callback: any) => {
    const { prompt, max_tokens, temperature } = call.request;
    try {
      const response = await orchestrate(prompt, max_tokens || 128, temperature || 0.7);
      callback(null, response);
    } catch (err: any) {
      console.error(`[worker-c] Error: ${err.message}`);
      callback({ code: grpc.status.INTERNAL, message: err.message });
    }
  },

  Health: (_call: any, callback: any) => {
    callback(null, { status: "ok" });
  },
});

server.bindAsync(`0.0.0.0:${PORT}`, grpc.ServerCredentials.createInsecure(), (err, port) => {
  if (err) { console.error(err); process.exit(1); }
  console.log(`[worker-c] Listening on port ${port}`);
  server.start();
});
