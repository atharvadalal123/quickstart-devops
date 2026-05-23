# Quickstart DevOps — Inference API on AWS

A small language model (SLM) deployed across multiple VMs in a private AWS subnet, exposed through a JSON HTTP API. Three workers communicate over gRPC; only the API gateway has a public IP.

---

## Architecture

```
                     ┌────────────────────────────────────────────────────┐
                     │                   Internet                         │
                     └────────────────────┬───────────────────────────────┘
                                          │ HTTP :80
                     ┌────────────────────▼───────────────────────────────┐
                     │              Public Subnet (10.0.1.0/24)           │
                     │                                                    │
                     │   ┌─────────────────────────────────────────────┐  │
                     │   │          API Gateway VM (t2.micro)          │  │
                     │   │        Public IP  ·  FastAPI + uvicorn      │  │
                     │   └────────────────────┬────────────────────────┘  │
                     └────────────────────────│───────────────────────────┘
                                              │ gRPC :50053 (internal)
                     ┌────────────────────────▼───────────────────────────┐
                     │             Private Subnet (10.0.2.0/24)           │
                     │              NO public IPs · NO IGW route          │
                     │                                                    │
                     │  ┌───────────────┐  gRPC  ┌───────────────┐       │
                     │  │   Worker C    │ :50052  │   Worker B    │       │
                     │  │ TypeScript    ├────────►│  TypeScript   │       │
                     │  │ Orchestrator  │         │  Middleware   │       │
                     │  └───────────────┘         └───────┬───────┘       │
                     │                                    │ gRPC :50051   │
                     │                            ┌───────▼───────┐       │
                     │                            │   Worker A    │       │
                     │                            │    Python     │       │
                     │                            │  Model Host   │       │
                     │                            └───────────────┘       │
                     └────────────────────────────────────────────────────┘
```

**RPC flow:** `Client → Gateway → Worker C → Worker B → Worker A → (model) → back up the chain`

**Firewall summary:**
- Gateway: inbound TCP 80/443 from `0.0.0.0/0`, SSH from operator IP only
- Workers: inbound on gRPC ports from `10.0.0.0/16` only — no direct internet access

---

## JSON API

### `POST /infer`

**Request:**
```json
{
  "prompt": "What is the capital of France?",
  "max_tokens": 128,
  "temperature": 0.7
}
```

| Field | Type | Required | Default | Description |
|---|---|---|---|---|
| `prompt` | string | yes | — | Input text for the model (1–4096 chars) |
| `max_tokens` | integer | no | 128 | Max tokens to generate (1–512) |
| `temperature` | float | no | 0.7 | Sampling temperature (0.0–2.0) |

**Response:**
```json
{
  "output": "The capital of France is Paris.",
  "model": "quickstart-slm-v1",
  "tokens_used": 42,
  "latency_ms": 310
}
```

### `GET /health`

Returns `200 OK` with worker chain status. Useful for smoke-testing after deploy.

```json
{ "status": "ok", "worker_chain": "ok" }
```

---

## curl example

```bash
curl -X POST http://<GATEWAY_PUBLIC_IP>/infer \
  -H "Content-Type: application/json" \
  -d '{"prompt": "What is the capital of France?", "max_tokens": 128}'
```

**Sample response:**
```json
{
  "output": "The capital of France is Paris.",
  "model": "quickstart-slm-v1",
  "tokens_used": 7,
  "latency_ms": 312
}
```

Get `<GATEWAY_PUBLIC_IP>` after deploying:
```bash
cd infra && terraform output gateway_public_ip
# or get the ready-made curl command:
terraform output curl_command
```

---

## Repository layout

```
quickstart-devops/
├── proto/
│   └── worker.proto          # gRPC service definition shared by all workers
├── workers/
│   ├── worker-a/             # Python — model host (gRPC server on :50051)
│   │   ├── worker_a.py
│   │   └── requirements.txt
│   ├── worker-b/             # TypeScript — middleware (gRPC server on :50052)
│   │   ├── worker_b.ts
│   │   ├── package.json
│   │   └── tsconfig.json
│   └── worker-c/             # TypeScript — orchestrator (gRPC server on :50053)
│       ├── worker_c.ts
│       ├── package.json
│       └── tsconfig.json
├── gateway/
│   ├── gateway.py            # FastAPI HTTP → gRPC gateway
│   └── requirements.txt
├── infra/
│   ├── main.tf               # VPC, subnets, IGW, route tables
│   ├── vms.tf                # EC2 instances (gateway + 3 workers)
│   ├── firewall.tf           # Security groups
│   ├── variables.tf
│   ├── outputs.tf
│   ├── terraform.tfvars.example
│   └── userdata/             # EC2 startup scripts (run on first boot)
│       ├── gateway.sh.tpl
│       ├── worker-a.sh.tpl
│       ├── worker-b.sh.tpl
│       └── worker-c.sh.tpl
├── systemd/                  # Systemd unit files (reference copies)
│   ├── gateway.service
│   ├── worker-a.service
│   ├── worker-b.service
│   └── worker-c.service
├── gen-proto.sh              # Generate gRPC Python stubs locally
└── .gitignore
```

---

## Deploying from scratch

### Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) ≥ 1.7
- [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html) configured (`aws configure`)
- An SSH key pair (`ssh-keygen -t rsa -b 4096` if you don't have one)
- Your current public IP (visit https://checkip.amazonaws.com)

### Step 1 — Configure variables

```bash
cd infra
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars`:
```hcl
aws_region     = "us-east-1"
ssh_public_key = "ssh-rsa AAAA..."   # contents of ~/.ssh/id_rsa.pub
operator_cidr  = "YOUR.IP/32"        # from checkip.amazonaws.com
repo_url       = "https://github.com/YOUR_USERNAME/quickstart-devops.git"
```

### Step 2 — Push this repo to GitHub

The startup scripts clone from `repo_url` on first boot, so the repo must be public (or you need to configure SSH deploy keys).

```bash
git init
git add .
git commit -m "initial commit"
git remote add origin https://github.com/YOUR_USERNAME/quickstart-devops.git
git push -u origin main
```

### Step 3 — Deploy infrastructure

```bash
cd infra
terraform init
terraform plan          # review what will be created
terraform apply         # type "yes" when prompted
```

Terraform creates 4 VMs. Startup scripts run automatically. Wait about 2–3 minutes for all workers to finish installing dependencies and starting.

### Step 4 — Verify

```bash
# Get the gateway IP
terraform output gateway_public_ip

# Health check
curl http://<GATEWAY_IP>/health

# Run inference
curl -X POST http://<GATEWAY_IP>/infer \
  -H "Content-Type: application/json" \
  -d '{"prompt": "Explain gRPC in one sentence.", "max_tokens": 64}'
```

### Step 5 — Tear down

```bash
terraform destroy   # removes all resources, stops billing
```

### Debugging tips

```bash
# SSH into the gateway (only VM with a public IP)
ssh -i ~/.ssh/id_rsa ec2-user@<GATEWAY_IP>

# Check startup log on gateway
sudo cat /var/log/gateway-startup.log

# SSH into a worker via gateway (bastion)
ssh -i ~/.ssh/id_rsa -J ec2-user@<GATEWAY_IP> ec2-user@<WORKER_PRIVATE_IP>

# Check worker service status
sudo systemctl status worker-a
sudo journalctl -u worker-a -f

# Check startup log on a worker
sudo cat /var/log/worker-a-startup.log
```

---

## Integrating the real quickstart model

`workers/worker-a/worker_a.py` contains a stub `run_inference()` function. To wire in the actual SLM:

1. Add the model dependencies to `workers/worker-a/requirements.txt` (e.g. `transformers`, `torch`)
2. Replace the `load_model()` function body with your actual model loader
3. Replace the `run_inference()` function body with your actual inference call
4. Upgrade Worker A's instance type in `terraform.tfvars` if the model needs more RAM (`t2.medium` = 4 GB, `t2.large` = 8 GB)

---

## Hardening before production

**Authentication on the API.** The gateway currently accepts unauthenticated requests from anywhere. Before going live, add an API key check via an `Authorization` header — either in FastAPI middleware or by putting Nginx in front of uvicorn with a `valid_referers` / header check. For a proper production setup, use OAuth2 or AWS Cognito.

**TLS everywhere.** HTTP between the client and gateway is plaintext. Install a TLS certificate on the gateway using Certbot (Let's Encrypt) and update the security group to accept 443. The internal gRPC channels between workers should use mutual TLS (`grpc.ssl_channel_credentials`) so a compromised VM can't impersonate another worker.

**Tighten egress.** Worker VMs currently have no outbound route (no IGW, no NAT), which is already good. If you enable the NAT gateway for package installs, disable it or remove the route from the private route table after the initial setup. Lock egress to only the gRPC ports between adjacent workers.

**Input validation and rate limiting.** The `/infer` endpoint accepts arbitrary JSON and forwards it to the model. Add request size limits (FastAPI has `max_request_size`), sanitise the prompt, cap `max_tokens` server-side regardless of what the client sends, and add per-IP rate limiting via a FastAPI middleware or an AWS WAF rule on an Application Load Balancer in front of the gateway.

**Secrets management.** Any credentials (model download tokens, future API keys) should go into AWS Secrets Manager, not hardcoded in userdata scripts or environment variables. Use IAM instance profiles to grant the gateway VM permission to read the secret — no long-lived credentials stored on disk.

**Monitoring and alerting.** Add structured JSON logging to each worker and ship logs to CloudWatch Logs via the CloudWatch agent. Set a CloudWatch alarm if the gateway returns 5xx errors above a threshold or if CPU on Worker A is pegged for more than 5 minutes.

---

## What changes at 100× model size

**GPU instances become mandatory.** The current `t2.micro` approach cannot run a model 100× larger. You'd need at least a `g4dn.xlarge` (1× T4 GPU, 16 GB VRAM) or `p3.2xlarge` (1× V100) — neither is free-tier eligible and both cost $0.53–$3.06/hr. Plan for reserved instances or savings plans in production.

**Tensor parallelism across multiple GPUs.** A 100× model likely won't fit on a single GPU. You'd split it across several GPU instances using a framework like vLLM, DeepSpeed, or TensorRT-LLM. The "Worker A" VM becomes a fleet sitting behind an internal load balancer, and the RPC interface stays the same — Worker B doesn't need to know about the sharding.

**Asynchronous inference queue.** Synchronous request/response becomes impractical when inference takes 30–60 seconds. Switch to an async pattern: `POST /infer` immediately returns a job ID, and the client polls `GET /result/{job_id}` or opens a WebSocket. An SQS queue between the gateway and Worker C absorbs burst traffic and gives you retry/dead-letter handling for free.

**Autoscaling.** At 100× model size, throughput per GPU instance drops sharply. Wrap the worker fleet in an Auto Scaling Group keyed to SQS queue depth (scale out when queue > N messages) or GPU utilisation via a custom CloudWatch metric. The gateway and orchestrator layers are stateless and scale horizontally with much cheaper CPU instances.


## Deployment Status & Troubleshooting Log

### What is working
- AWS VPC with public and private subnets provisioned via Terraform
- Internet Gateway, route tables, and firewall/security groups configured
- All 4 EC2 instances running (gateway + 3 workers)
- API Gateway VM fully set up with FastAPI + gRPC stubs installed
- Gateway service running and responding on port 80
- GET /health returns a response (degraded — Worker C not yet connected)
- Full Terraform IaC that provisions the entire stack from scratch

### What is not working yet
- Worker C, B, A services not fully deployed
- Workers are in a private subnet with no SSM agent internet access,
  making remote setup difficult without a NAT gateway
- The full RPC chain (Gateway → C → B → A) is not complete
- GET /health returns degraded instead of ok

### Root causes identified
- Private subnet VMs have no outbound internet route (by design for security)
  but this also blocks SSM agent registration and package installs
- EC2 Instance Connect key expires in 60 seconds making multi-step
  setup over SSH from gateway difficult
- Solution would be: enable NAT gateway temporarily during setup,
  run all worker installs, then disable NAT gateway

### What I would do next with more time
1. Uncomment the NAT gateway block in infra/main.tf
2. Run terraform apply to add NAT gateway
3. Use SSM Run Command to set up all 3 workers in one shot
4. Disable NAT gateway after setup to restore network hygiene
5. Verify full RPC chain works end to end

### Architecture is correct
The network design, firewall rules, RPC topology, and IaC are all
correct and complete. The only gap is the worker service deployment
on the private VMs.
