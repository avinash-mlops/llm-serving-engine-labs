# ☀️ Lab 06: Serve the model with Ray Serve on KubeRay

**Ray** is a framework for running Python across many machines. **Ray Serve** is its model serving library, and **KubeRay** is the Kubernetes operator that runs Ray clusters. Here you deploy the Qwen model as a Ray Serve application inside a Ray cluster (one head + one worker), described by a single `RayService` object.

| | |
|---|---|
| ⏱️ **Time** | 40 minutes (first run: 1 GB image + PyTorch install, about 9 minutes) |
| ✅ **Before you start** | [setup](../../setup/) done. Previous lab cleaned up to free memory |
| 💻 **Runs on** | Mac, Windows (Git Bash), Linux. CPU only |

## 🎯 What you will learn

- ✅ Ray's building blocks: cluster, head, workers, actors, Serve deployments and replicas
- ✅ The KubeRay operator and its three objects: `RayCluster`, `RayJob`, `RayService`
- ✅ Writing a Ray Serve application in Python (FastAPI + Transformers)
- ✅ How Ray places model replicas on workers, and how to scale them
- ✅ The Ray Dashboard

## ⚡ Quick run (copy and paste)

From the repository root:
```bash
cd labs/06-ray-serve
./scripts/01-install-kuberay.sh   # one time: KubeRay operator (about 1 minute)
./scripts/02-deploy.sh            # app ConfigMap + RayService, wait until Ready
./scripts/03-test.sh              # app status + chat request
./scripts/04-dashboard.sh         # Ray Dashboard at http://localhost:8265 (Ctrl+C to stop)
./scripts/05-cleanup.sh           # delete the RayService
```

---

## 🧠 Ray in five words

| Word | Meaning |
|---|---|
| 🏢 **Ray cluster** | A group of processes on one or many machines that act as one Python runtime |
| 👑 **Head node** | Coordinates the cluster: global state (GCS), dashboard, Serve controller, HTTP proxy |
| 👷 **Worker node** | Runs the actual work |
| 🎭 **Actor** | A Python object that lives in a process on some node and keeps its state (here: the loaded model) |
| 📦 **Serve deployment / replica** | A class you mark with `@serve.deployment`. Ray runs it as one or more replicas (actors) and load-balances requests across them |

KubeRay adds three Kubernetes objects:

| Object | Use |
|---|---|
| `RayCluster` | A long-running Ray cluster |
| `RayJob` | A cluster that runs one job (for example fine-tuning) and is then deleted |
| **`RayService`** (this lab) | A cluster + a Serve application, with zero-downtime upgrades |

### 🏗️ What we deploy

![what we deploy](images/01-what-we-deploy.png)

---

## 1️⃣ The application code

File: [`app/qwen_app.py`](./app/qwen_app.py)
```python
@serve.deployment(
    num_replicas=1,                      # copies of the model
    ray_actor_options={"num_cpus": 2},   # CPUs reserved per replica
    max_ongoing_requests=4,              # requests one replica handles at once
)
@serve.ingress(api)                      # api = FastAPI(): normal HTTP routes
class QwenChat:
    def __init__(self):                  # runs once per replica: load the model
        ...
    @api.post("/v1/chat/completions")    # runs for every request
    def chat(self, body: dict):
        ...

app = QwenChat.bind()                    # the object Ray Serve starts
```
- Each replica is a Ray **actor**. `__init__` loads the model once, and the actor keeps it in memory.
- `ray_actor_options={"num_cpus": 2}` is how Ray decides **where** a replica can run. Our worker offers 2 CPUs, so one replica fits on it.
- `import torch` is inside `__init__` on purpose: only the worker that runs the replica needs PyTorch, not the head.

## 2️⃣ The RayService manifest

File: [`manifests/rayservice.yaml`](./manifests/rayservice.yaml). It has two parts.

**Part 1: the Serve application** (the same format as a Ray Serve config file)
```yaml
serveConfigV2: |
  applications:
    - name: qwen
      import_path: qwen_app:app     # file qwen_app.py, variable app
      route_prefix: /
      deployments:
        - name: QwenChat
          num_replicas: 1
```

**Part 2: the Ray cluster**

| Setting | Why |
|---|---|
| `rayVersion: "2.61.0"` + `image: rayproject/ray:2.61.0-py312-cpu` | The Ray version must match in the image and the spec. `-cpu` images have no CUDA (smaller) |
| Head `num-cpus: "0"` | Ray schedules no replicas on the head. It only coordinates, which is the recommended setup |
| Worker `num-cpus: "2"` | The worker offers 2 CPUs, matching the replica's `num_cpus: 2` |
| `PYTHONPATH=/home/ray/app` + ConfigMap mount | Makes `qwen_app.py` importable on every node without building an image |
| Worker `initContainers: install-deps` | Installs PyTorch + Transformers into `/deps` before Ray starts. 🏭 In production, build your own image `FROM rayproject/ray` instead |
| Worker memory limit 4Gi | Ray worker processes + float32 model (~2 GB) |

## 3️⃣ How a deploy happens

![3 how a deploy happens](images/02-3-how-a-deploy-happens.png)

---

## ▶️ Run the lab step by step

### Step 1: Install the KubeRay operator (one time)
```bash
cd labs/06-ray-serve
./scripts/01-install-kuberay.sh
```
✅ Expected:
```
NAME                                READY   STATUS    RESTARTS   AGE
kuberay-operator-67bb7bdc56-4hb75   1/1     Running   0          36s
rayclusters.ray.io                           2026-12-16T14:20:43Z
raycronjobs.ray.io                           2026-12-16T14:20:43Z
rayjobs.ray.io                               2026-12-16T14:20:45Z
rayservices.ray.io                           2026-12-16T14:20:46Z
```

### Step 2: Deploy
```bash
./scripts/02-deploy.sh
```
👀 Watch it in a second terminal: `kubectl -n llm-lab get pods -w`. The worker shows `Init:0/2` (KubeRay's "wait for head" + our dependency install), then `Running`.

✅ Expected (about 9 minutes the first time):
```
NAME   SERVICE STATUS   NUM SERVE ENDPOINTS
qwen   Running          2

NAME                                      READY   STATUS    RESTARTS   AGE
pod/qwen-4hnmc-cpu-workers-worker-4wgc2   1/1     Running   0          8m50s
pod/qwen-4hnmc-head-lwpd8                 1/1     Running   0          8m50s
```
💡 `qwen-4hnmc` is the RayCluster that KubeRay created for this RayService. On an upgrade, KubeRay starts a new cluster with a new suffix, moves traffic, then deletes the old one: zero downtime.

### Step 3: Test
```bash
./scripts/03-test.sh
```
✅ Expected:
```
=== Ray Serve application status (from the RayService object) ===
{
  "qwen": {
    "status": "RUNNING",
    "deployments": {
      "QwenChat": "HEALTHY"
    }
  }
}

=== GET /v1/models ===
{"object":"list","data":[{"id":"qwen","object":"model"}]}

=== POST /v1/chat/completions (same question as Lab 02) ===
{
  "answer": "Kubernetes is an open-source platform for managing and deploying containerized applications on a cluster of servers. ...",
  "usage": {
    "prompt_tokens": 37,
    "completion_tokens": 43
  }
}
```

### Step 4: Ray Dashboard 📊
```bash
./scripts/04-dashboard.sh
```
Open **http://localhost:8265**. Look at:
- **Cluster**: the head and the worker node, CPU and memory use.
- **Serve**: application `qwen`, deployment `QwenChat`, its replica and which node it runs on.
- **Actors**: the Serve controller, the HTTP proxy, and the replica.

Press Ctrl+C to stop.

### Step 5: Try scaling (optional) 📈
In `manifests/rayservice.yaml`, set `num_replicas: 2` and worker `replicas: 2`, `minReplicas: 2`, `maxReplicas: 2`, then `kubectl apply -f manifests/rayservice.yaml`. ⚠️ A second worker needs about 3 more GB of memory, so this only fits if Docker has 12 GB or more.

### Step 6: Cleanup 🧹
```bash
./scripts/05-cleanup.sh
```
To remove KubeRay too: `helm uninstall kuberay-operator -n kuberay`.

---

## ⚖️ When to choose Ray Serve

| | KServe (Lab 03) | Ray Serve (this lab) |
|---|---|---|
| You write | YAML only | Python code + YAML |
| Unit of scaling | Pods | Replicas (actors) placed by Ray on worker pods |
| Strength | Standard, declarative, many runtimes | Custom Python logic, pipelines of several models, fine-grained resources (for example 0.5 GPU per replica) |
| LLM path in production | vLLM runtime | `ray.serve.llm` (vLLM inside Ray Serve) |

## 🏭 What changes in production

- **Ray Serve LLM** (`from ray.serve.llm import LLMConfig, build_openai_app`) runs vLLM inside Ray Serve on GPUs and gives a full OpenAI-compatible API, with autoscaling and multi-node models.
- Your own image with code and dependencies baked in, instead of a ConfigMap and pip at start.
- Autoscaling: `autoscaling_config` on the deployment (replicas) + `enableInTreeAutoscaling: true` on the cluster (worker pods).
- GPU workers: `ray_actor_options={"num_gpus": 1}` and `nvidia.com/gpu: 1` on the worker group.

## 🆘 Troubleshooting

| Symptom | Fix |
|---|---|
| Worker stuck in `Init:1/2` for a long time | The dependency install is running (about 3 minutes). `kubectl -n llm-lab logs <worker-pod> -c install-deps` |
| Worker `Pending`, `Insufficient cpu` | Another lab is still running. Run its cleanup script |
| App status `DEPLOY_FAILED` | `kubectl -n llm-lab describe rayservice qwen`, then check the replica log in the Ray Dashboard (Serve tab) |
| `ModuleNotFoundError: qwen_app` | The ConfigMap `qwen-app` is missing. Run `./scripts/02-deploy.sh` again |
| `Unable to listen on port 8000` | Another port-forward is open. Close it, or `PORT=8001 ./scripts/03-test.sh` |

## 📚 References

- Ray Serve: https://docs.ray.io/en/latest/serve/index.html
- Ray Serve key concepts: https://docs.ray.io/en/latest/serve/key-concepts.html
- KubeRay overview: https://docs.ray.io/en/latest/cluster/kubernetes/index.html
- RayService guide: https://docs.ray.io/en/latest/cluster/kubernetes/getting-started/rayservice-quick-start.html
- Ray Serve config files (`serveConfigV2` format): https://docs.ray.io/en/latest/serve/production-guide/config.html
- Ray Serve LLM: https://docs.ray.io/en/latest/serve/llm/index.html
- KubeRay Helm charts: https://github.com/ray-project/kuberay-helm
- Ray images: https://hub.docker.com/r/rayproject/ray/tags
- Ray Dashboard: https://docs.ray.io/en/latest/ray-observability/getting-started.html
