import * as grpc from "@grpc/grpc-js";
import * as protoLoader from "@grpc/proto-loader";
import * as path from "path";

/**
 * Worker B — TypeScript middleware
 *
 * Sits between Worker C (orchestrator) and Worker A (model host).
 * Receives a RunRequest from Worker C, pre-processes the prompt,
 * forwards to Worker A, post-processes the response, and returns.
 *
 * Environment variables:
 *   WORKER_A_ADDR  — internal IP:port of Worker A  (default: localhost:50051)
 *   RPC_PORT       — port this worker listens on    (default: 50052)
 */

const WORKER_A_ADDR = process.env.WORKER_A_ADDR ?? "localhost:50051";
const PORT = process.env.RPC_PORT ?? "50052";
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
// Client stub → Worker A
// ---------------------------------------------------------------------------
const workerAClient = new proto.worker.Worker(
  WORKER_A_ADDR,
  grpc.credentials.createInsecure()
);

function callWorkerA(prompt: string, maxTokens: number, temperature: number): Promise<any> {
  return new Promise((resolve, reject) => {
    workerAClient.Run({ prompt, max_tokens: maxTokens, temperature }, (err: any, res: any) => {
      if (err) reject(err);
      else resolve(res);
    });
  });
}

// ---------------------------------------------------------------------------
// Pre/post processing hooks — customise these
// ---------------------------------------------------------------------------
function preProcess(prompt: string): string {
  // Example: trim whitespace, add a system prefix, sanitise input
  return prompt.trim();
}

function postProcess(text: string): string {
  // Example: strip trailing whitespace, format output
  return text.trim();
}

// ---------------------------------------------------------------------------
// gRPC server — Worker B
// ---------------------------------------------------------------------------
const server = new grpc.Server();

server.addService(proto.worker.Worker.service, {
  Run: async (call: any, callback: any) => {
    const { prompt, max_tokens, temperature } = call.request;
    console.log(`[worker-b] Run request: prompt=${prompt.slice(0, 60)}`);
    try {
      const processedPrompt = preProcess(prompt);
      const response = await callWorkerA(processedPrompt, max_tokens || 128, temperature || 0.7);
      response.text = postProcess(response.text);
      callback(null, response);
    } catch (err: any) {
      console.error(`[worker-b] Error: ${err.message}`);
      callback({ code: grpc.status.INTERNAL, message: err.message });
    }
  },

  Health: (_call: any, callback: any) => {
    callback(null, { status: "ok" });
  },
});

server.bindAsync(`0.0.0.0:${PORT}`, grpc.ServerCredentials.createInsecure(), (err, port) => {
  if (err) { console.error(err); process.exit(1); }
  console.log(`[worker-b] Listening on port ${port}`);
  server.start();
});
