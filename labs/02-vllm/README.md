# 🚀 Lab 02: Serve an LLM with vLLM on Kubernetes

Deploy **vLLM** as a plain Kubernetes **Deployment + Service**, serving the Hugging Face model downloaded in [setup](../../setup/). Every moving part is a line of YAML you can read: no operator, no custom resources, no hidden steps.

| | |
|---|---|
| ⏱️ **Time** | 30 minutes (first run downloads a 1.8 GB image) |
| ✅ **Before you start** | [setup](../../setup/) done: cluster `llm-lab` running, model in the `model-store` volume |
| 💻 **Runs on** | Mac (Intel or Apple Silicon), Windows (Git Bash), Linux. CPU only, no GPU |

## 🎯 What you will learn

- ✅ What an inference engine is, and why vLLM is the most used one
- ✅ How a Hugging Face model folder becomes an HTTP API (`/v1/chat/completions`)
- ✅ Every Kubernetes setting an LLM server needs: image, args, volumes, memory, probes
- ✅ Three real errors everyone hits on the first vLLM deployment, and the one-line fix for each
- ✅ How to call the model with curl, streaming, and the OpenAI Python SDK

---

## ⚡ Quick run (copy and paste)

From the repository root:
```bash
cd labs/02-vllm
./scripts/01-deploy.sh     # deploy vLLM and the chat UI; wait until both are ready
./scripts/02-test.sh       # run API checks and open both port-forwards
```
While `02-test.sh` remains running, open `http://localhost:8080` in your browser. Press Ctrl-C to stop both tunnels, then run cleanup:
```bash
./scripts/03-cleanup.sh    # remove UI and vLLM (the downloaded model stays)
```
The rest of this page explains each step.

The chat UI is served by Nginx in the cluster and proxies `/api/` requests to the vLLM Service. `02-test.sh` starts both the vLLM API tunnel (default `localhost:8000`) and the UI tunnel (`localhost:8080`), runs the API checks, and keeps both tunnels open for browser testing. The browser uses only the UI tunnel, so no browser CORS configuration is needed. The model server must be ready and running while chatting. Override the local ports with `PORT` and `UI_PORT` if needed.


---

## 🧠 What vLLM is

vLLM is an **inference engine**: a program that loads model weights into memory and generates text, with an HTTP server in front. It started at UC Berkeley and is now the most widely used open-source LLM server.

| Idea | Meaning |
|---|---|
| 🔌 **OpenAI-compatible API** | Same endpoints as OpenAI: `/v1/models`, `/v1/chat/completions`, `/v1/completions`. Any OpenAI SDK or tool works by changing the base URL |
| 📄 **PagedAttention** | Stores the KV cache (the model's memory of the text so far) in small pages, like an operating system manages RAM. Less waste, more requests at once |
| 🔄 **Continuous batching** | New requests join the running batch at every step instead of waiting for the batch to finish. Much higher throughput |
| 💻 **CPU build** | Same engine, same API, slower. Good for learning; production uses GPUs |

### Inside vLLM: from a request to tokens

![inside vllm from a request to tokens](images/01-inside-vllm-from-a-request-to-tokens.png)

The model produces **one token per step**. The loop from Scheduler to Sampling runs once for every token of the answer. That is why long answers take longer, and why memory speed matters so much.

---

## 🏗️ What we deploy

![what we deploy](images/02-what-we-deploy.png)

| Object | Name | Purpose |
|---|---|---|
| Deployment | `vllm` | Runs one vLLM pod and recreates it if it dies |
| Service | `vllm` | A stable address inside the cluster: `http://vllm.llm-lab:8000` |
| PersistentVolumeClaim | `model-store` | Holds the model files (created in setup) |

---

## 📄 The manifest, block by block

File: [`manifests/vllm.yaml`](./manifests/vllm.yaml). Open it next to this page.

### 1️⃣ The image
```yaml
image: vllm/vllm-openai-cpu:v0.35.0
```
- The official **CPU** build. One tag covers Intel/AMD (amd64) and Apple Silicon (arm64).
- On GPUs the image is `vllm/vllm-openai`.
- 📌 Always pin a version. `latest` changes without warning, and a lab that worked yesterday breaks today.

### 2️⃣ The engine arguments
The image runs `vllm serve`. Everything in `args` is added after it:
```yaml
args:
  - /models/Qwen2.5-0.5B-Instruct              # the model: a local folder, so nothing is downloaded
  - --served-model-name=qwen2.5-0.5b-instruct  # the name clients put in "model"
  - --dtype=float32                            # CPU-safe number format
  - --max-model-len=2048                       # max prompt + answer length in tokens
  - --max-num-seqs=4                           # max requests processed together
  - --enforce-eager                            # skip graph compilation: less RAM, faster start
  - --kv-cache-memory-bytes=536870912          # 512 MiB for the KV cache
  - --port=8000
```

| Argument | Why |
|---|---|
| model path | Can be a Hub name (`Qwen/Qwen2.5-0.5B-Instruct`, downloaded on every new pod) or a folder (files already there). We use the folder |
| `--dtype=float32` | The file stores weights in bfloat16 (2 bytes each). Not every laptop CPU handles bfloat16, so they become float32 (4 bytes): about 2 GB of RAM instead of 1 GB. GPUs keep `bfloat16` |
| `--max-model-len` | The model supports 32,768 tokens, but each token in flight needs KV cache memory. A smaller limit means less memory |
| `--max-num-seqs` | How many requests are generated together in one batch |
| `--enforce-eager` | By default vLLM compiles the model at startup. That costs memory and time. On a small CPU pod, running it directly ("eager") is safer. GPUs keep compilation on |
| `--kv-cache-memory-bytes` | One token of KV cache for this model = 24 layers x 2 (key + value) x 2 heads x 64 numbers x 4 bytes ≈ **24 KB**. So 512 MiB holds about **21,000 tokens**, more than 4 requests x 2,048 tokens |

### 3️⃣ Environment variables
```yaml
HF_HUB_OFFLINE: "1"              # never download: proves the model is read from the volume
VLLM_CPU_OMP_THREADS_BIND: auto  # vLLM decides which CPU cores to use
```
🔐 For gated models (Llama, Gemma) you would add `HF_TOKEN` from a Kubernetes Secret. Not needed here, because nothing is downloaded.

### 4️⃣ Volumes
```yaml
volumeMounts:
  - name: models
    mountPath: /models
    readOnly: true      # a server should never change its model files
  - name: shm
    mountPath: /dev/shm # shared memory for PyTorch worker processes
```
Containers get only 64 MB of `/dev/shm` by default. vLLM's processes talk through shared memory and need more, so a memory-backed `emptyDir` is mounted there.

### 5️⃣ Resources
```yaml
requests: {cpu: "2", memory: 3Gi}   # the scheduler reserves this much
limits:   {memory: 6Gi}             # the pod is killed (OOMKilled) above this
```
🧮 Memory budget:

| Part | Size |
|---|---|
| Weights in float32 | ~2 GB |
| KV cache | 0.5 GB |
| 3 Python processes (API server, engine, worker) | ~2 GB |
| File cache from reading `model.safetensors` | ~1 GB |
| **Total** | **~5.5 GB, so the limit is 6 GiB** |

There is no CPU limit on purpose: a CPU limit throttles token generation.

### 6️⃣ Probes: the most important part for LLMs
```yaml
startupProbe:   {httpGet: {path: /health}, periodSeconds: 10, failureThreshold: 60}  # up to 10 min to start
readinessProbe: {httpGet: {path: /health}, periodSeconds: 10}                        # traffic only when ready
livenessProbe:  {httpGet: {path: /health}, periodSeconds: 30, failureThreshold: 3}   # restart if it hangs
```

![6 probes the most important part for llm](images/03-6-probes-the-most-important-part-for-llm.png)

An LLM server needs minutes to start. Without a **startupProbe**, the livenessProbe would kill the pod while it is still loading, and it would restart forever. The **readinessProbe** keeps the Service from sending requests before the model can answer.

### 7️⃣ The Service
A ClusterIP Service named `vllm` on port 8000. Other pods call `http://vllm.llm-lab:8000`. From your laptop you use `kubectl port-forward`.

---

## 🪤 Three traps this manifest avoids

These errors happened while building this lab. Everyone hits them on the first vLLM deployment.

### 🪤 Trap 1: `ValueError: VLLM_PORT 'tcp://10.96.x.x:8000' appears to be a URI`
Kubernetes injects environment variables for every Service into pods in the same namespace. A Service named `vllm` creates `VLLM_PORT=tcp://10.96.x.x:8000`. vLLM reads every `VLLM_*` variable as its own setting, tries to use that URL as a port number, and crashes.
```yaml
enableServiceLinks: false   # ✅ fix: do not inject Service env vars into this pod
```
Renaming the Service (for example `vllm-server`) also works.

### 🪤 Trap 2: after a change, the new pod stays `Pending` with `Insufficient cpu`
A Deployment's default update is **rolling**: start the new pod first, then stop the old one. That needs room for two model servers at once. A laptop, or a node with one GPU, has room for one.
```yaml
strategy:
  type: Recreate   # ✅ fix: stop the old pod first, then start the new one
```
The cost is a short downtime during updates. With several replicas on big nodes you keep rolling updates.

### 🪤 Trap 3: `OOMKilled`, or `Available memory ... is less than requested memory for kv`
Before reserving the KV cache, vLLM checks how much of the pod's memory limit is still free. Weights, three Python processes and the file cache all count. With a 5 GiB limit and a 1 GiB KV cache, it did not fit.
✅ Fixes: raise the limit to 6 GiB, size the KV cache to what you need (512 MiB), and turn off graph compilation (`--enforce-eager`).

---

## ▶️ Run the lab step by step

### Step 1: Go to the lab folder
From the repository root:
```bash
cd labs/02-vllm
```

### Step 2: Deploy
```bash
./scripts/01-deploy.sh
```
👀 To watch the model load live, open a **second terminal** and run:
```bash
kubectl -n llm-lab logs -f deploy/vllm
```

✅ Expected:
```
deployment.apps/vllm created
service/vllm created
First run pulls a ~2 GB image, then loads the model. This can take 5 to 10 minutes.
Waiting for deployment "vllm" rollout to finish: 0 of 1 updated replicas are available...
deployment "vllm" successfully rolled out
NAME                    READY   STATUS    RESTARTS   AGE
vllm-74ff5f64c8-rmj9z   1/1     Running   0          2m
```
In the log you see the model loading from the volume, then the server starting:
```
Loading safetensors checkpoint shards: 100% Completed | 1/1
Model loading took 2.28 GiB memory and 4.09 seconds
INFO:     Application startup complete.
INFO:     10.244.0.1:57514 - "GET /health HTTP/1.1" 200 OK
```
💡 About 2 GiB = the 0.92 GiB bfloat16 file converted to float32 (2 bytes become 4), plus a little runtime memory. Your number can differ slightly. The `/health` lines are the Kubernetes probes calling the server.

### Step 3: Send requests
```bash
./scripts/02-test.sh
```
The script opens tunnels to the vLLM API (`localhost:8000`) and chat UI (`localhost:8080`), sends the API checks, and stays running so you can try the UI in a browser. Press Ctrl-C to close both tunnels.

![step 3 send requests](images/04-step-3-send-requests.png)

✅ Expected (the wording of the answers changes on every run):
```
=== GET /v1/models: which model is this server serving? ===
{
  "id": "qwen2.5-0.5b-instruct",
  "root": "/models/Qwen2.5-0.5B-Instruct",
  "max_model_len": 2048
}

=== POST /v1/chat/completions ===
{
  "answer": "Kubernetes is an open-source platform for managing and deploying containerized applications on a cluster of servers. ...",
  "usage": {
    "prompt_tokens": 37,
    "total_tokens": 80,
    "completion_tokens": 43
  }
}

=== Same request, streamed token by token ===
Three of the most notable planets in our solar system are:
1. Mercury - ...

=== GET /metrics: a few of the Prometheus metrics vLLM exposes ===
vllm:num_requests_running{engine="0",model_name="qwen2.5-0.5b-instruct"} 0.0
vllm:prompt_tokens_total{engine="0",model_name="qwen2.5-0.5b-instruct"} 70.0
vllm:generation_tokens_total{engine="0",model_name="qwen2.5-0.5b-instruct"} 83.0
```
🔍 What to notice:
- `prompt_tokens: 37` for a 7-word question. The **chat template** added a system message ("You are Qwen, created by Alibaba Cloud...") and role markers before tokenizing.
- **Streaming** sends each token as soon as it is generated (Server-Sent Events, lines starting with `data:`). Chat apps use it so the answer appears word by word.
- A 0.5B model is small and makes factual mistakes. Bigger models answer better but need more memory, which is why production runs on GPUs.

### Step 4: Try it yourself 🧪
Terminal 1, open the tunnel and leave it running:
```bash
kubectl -n llm-lab port-forward svc/vllm 8000:8000
```
Terminal 2:
```bash
curl -s localhost:8000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model": "qwen2.5-0.5b-instruct",
       "messages": [{"role": "system", "content": "You are a pirate."},
                    {"role": "user", "content": "What is a Kubernetes pod?"}],
       "max_tokens": 100}' | jq -r '.choices[0].message.content'
```
💡 Ideas to try:
- `"temperature": 0` gives the same answer every time; `1` is more random.
- `"max_tokens": 5` and look at `"finish_reason": "length"`.
- A system message changes the personality.

🐍 Python, with the official OpenAI SDK (`pip install openai`):
```python
from openai import OpenAI

client = OpenAI(base_url="http://localhost:8000/v1", api_key="not-needed")
r = client.chat.completions.create(
    model="qwen2.5-0.5b-instruct",
    messages=[{"role": "user", "content": "Hello!"}],
)
print(r.choices[0].message.content)
```

### Step 5: Cleanup 🧹
```bash
./scripts/03-cleanup.sh
```
Removes the Deployment and Service. The cluster and the model stay for the next lab.

---

## 🏭 What changes in production

| This lab | Production |
|---|---|
| `vllm/vllm-openai-cpu`, `float32` | `vllm/vllm-openai` on GPUs, `bfloat16` or FP8, `nvidia.com/gpu: 1` |
| Model in a PVC filled by a Job | Model in S3/GCS pulled by an init container, or a shared EFS/NFS volume |
| One replica | Several replicas behind a gateway (Envoy AI Gateway, LiteLLM, llm-d) |
| `kubectl port-forward` | Ingress or Gateway with TLS and API keys |
| Fixed replica count | Autoscaling on queue length (`vllm:num_requests_waiting`) with KEDA or HPA |
| `/metrics` read by hand | Prometheus scraping `/metrics`, Grafana dashboards |

## 🆘 Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Pod in `ContainerCreating` for minutes | The 1.8 GB image is downloading. `kubectl -n llm-lab describe pod -l app=vllm` shows `Pulling image` |
| Pod `Pending`, `Insufficient memory` or `Insufficient cpu` | Docker has too little memory or CPU (needs 4 CPUs, 8 GB), or another lab is still running. `kubectl -n llm-lab get pods` and clean up |
| `OOMKilled` | Docker has less than 8 GB. Raise it, or lower `--max-model-len` to 1024 |
| `No such file or directory: /models/Qwen2.5-0.5B-Instruct` | Setup step 5 did not run. Run `../../setup/scripts/02-download-model.sh` |
| `Unable to listen on a local port` | Another program uses port 8000 or 8080. Change the API port with `PORT=8001 ./scripts/02-test.sh` or the UI port with `UI_PORT=8081 ./scripts/02-test.sh` |
| `404 The model ... does not exist` | The `model` field must match `--served-model-name`: `qwen2.5-0.5b-instruct` |
| `CrashLoopBackOff` | Read the reason: `kubectl -n llm-lab logs deploy/vllm --previous`, then check the three traps above |

## 📚 References

- vLLM documentation: https://docs.vllm.ai/
- vLLM on Kubernetes (includes the `VLLM_PORT` trap): https://docs.vllm.ai/en/stable/deployment/k8s.html
- vLLM CPU installation and settings: https://docs.vllm.ai/en/stable/getting_started/installation/cpu.html
- vLLM engine arguments: https://docs.vllm.ai/en/stable/configuration/engine_args.html
- vLLM OpenAI-compatible server: https://docs.vllm.ai/en/stable/serving/openai_compatible_server.html
- vLLM metrics: https://docs.vllm.ai/en/stable/design/metrics.html
- PagedAttention paper: https://arxiv.org/abs/2309.06180
- CPU image tags: https://hub.docker.com/r/vllm/vllm-openai-cpu/tags
- Kubernetes probes: https://kubernetes.io/docs/concepts/configuration/liveness-readiness-startup-probes/
- Kubernetes requests and limits: https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/
- OpenAI Chat Completions API: https://platform.openai.com/docs/api-reference/chat
