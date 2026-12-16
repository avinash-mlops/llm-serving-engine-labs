# 🧩 Lab 03: Serve the same model with KServe

In Lab 02 you wrote a Deployment, a Service, probes, volumes and resources by hand. **KServe** replaces all of that with **one object**, an `InferenceService`. You say *what* to serve and *where the model is*. KServe decides *how* to run it.

| | |
|---|---|
| ⏱️ **Time** | 40 minutes (first run downloads a 4 GB image, about 6 minutes) |
| ✅ **Before you start** | [setup](../../setup/) done. Lab 02 cleaned up (`../02-vllm/scripts/03-cleanup.sh`) to free memory |
| 💻 **Runs on** | Mac, Windows (Git Bash), Linux. CPU only |

## 🎯 What you will learn

- ✅ What a model serving **platform** adds on top of an engine
- ✅ CRDs and controllers: how one `InferenceService` becomes a Deployment, Service and HPA
- ✅ `storageUri`: one line to load a model from a PVC, S3, GCS, Hugging Face or an OCI image
- ✅ ServingRuntimes: how KServe picks the server image from the model format
- ✅ The two APIs KServe offers: the KServe protocol and the OpenAI protocol

## ⚡ Quick run (copy and paste)

From the repository root:
```bash
cd labs/03-kserve
./scripts/01-install-kserve.sh   # one time: cert-manager + KServe (about 2 minutes)
./scripts/02-deploy.sh           # create the InferenceService and wait until Ready
./scripts/03-test.sh             # send real requests
./scripts/04-cleanup.sh          # delete it (KServe stays installed)
```

---

## 🧠 What KServe is

KServe is a model serving platform for Kubernetes, a CNCF project used by Bloomberg, IBM, NVIDIA, Red Hat OpenShift AI and Kubeflow. It adds new object types (CRDs) to Kubernetes, plus a controller that turns them into normal Kubernetes objects.

| Object | Meaning |
|---|---|
| **InferenceService** | "Serve this model from this location." The object you write |
| **ServingRuntime / ClusterServingRuntime** | A ready-made server template for a model format: which image, which args, which ports. KServe ships runtimes for huggingface, vLLM, sklearn, xgboost, tensorflow, pytorch, triton and more |
| **Storage initializer** | An init container that copies the model from `s3://`, `gs://`, `hf://` and so on into the pod before the server starts |
| **LLMInferenceService** | A newer object for large distributed LLM deployments on GPUs (llm-d). Not used here |

**Deployment modes:**
- **Standard** (used here): the controller creates a plain Deployment, Service and HPA. Simple and light.
- **Knative**: serverless, with scale-to-zero and revisions. Needs Knative and Istio, which is too heavy for a laptop.

### 🔁 How one object becomes a running server

![how one object becomes a running server](images/01-how-one-object-becomes-a-running-server.png)

This is the **operator pattern**: a CRD adds a new object type, and a controller keeps turning that object into standard Kubernetes objects. Delete the InferenceService and the controller deletes everything it created.

---

## 1️⃣ Install KServe (one time)

From the repository root:
```bash
cd labs/03-kserve
./scripts/01-install-kserve.sh
```
The script installs four Helm charts. Read [`scripts/01-install-kserve.sh`](./scripts/01-install-kserve.sh):

| # | Chart | Why it is needed |
|---|---|---|
| 1 | `jetstack/cert-manager` v1.17.0 | KServe checks every InferenceService with an admission webhook. The Kubernetes API calls webhooks only over HTTPS, and cert-manager creates and renews that certificate |
| 2 | `kserve-crd` v0.21.0 | Registers the new object types (`InferenceService`, `ServingRuntime`, ...) |
| 3 | `kserve-resources` v0.21.0 with `deploymentMode=Standard` | The controller that watches InferenceServices |
| 4 | `kserve-runtime-configs` v0.21.0 | The ready-made ClusterServingRuntimes |

![1 install kserve one time](images/02-1-install-kserve-one-time.png)

Expected end of output (about 2 minutes):
```
NAME                                         READY   STATUS    RESTARTS   AGE
kserve-controller-manager-845d8767f6-bpq9h   2/2     Running   0          49s

NAME                                 DISABLED   MODELTYPE     CONTAINERS         AGE
kserve-huggingfaceserver             false      huggingface   kserve-container   0s
kserve-sklearnserver                 false      sklearn       kserve-container   0s
kserve-tritonserver                  false      tensorrt      kserve-container   0s
kserve-vllmserver                    false      vLLM          kserve-container   0s
kserve-xgbserver                     false      xgboost       kserve-container   0s
...
```
To see what the Hugging Face runtime contains (image, default args, default resources):
```bash
kubectl get clusterservingruntime kserve-huggingfaceserver -o yaml
```

## 2️⃣ The InferenceService, line by line

File: [`manifests/qwen-isvc.yaml`](./manifests/qwen-isvc.yaml)
```yaml
apiVersion: serving.kserve.io/v1beta1
kind: InferenceService
metadata:
  name: qwen                       # becomes the model name in the API
  namespace: llm-lab
  annotations:
    serving.kserve.io/deploymentMode: Standard
spec:
  predictor:
    model:
      modelFormat:
        name: huggingface          # KServe picks the runtime that supports this format
      storageUri: pvc://model-store/Qwen2.5-0.5B-Instruct
      args:
        - --backend=huggingface    # Transformers on CPU (on GPUs the default backend is vLLM)
        - --dtype=float32
        - --max_length=2048
      resources:
        requests: {cpu: "2", memory: 3Gi}
        limits:   {cpu: "4", memory: 5Gi}
```

**`modelFormat`** is how KServe chooses the server. `huggingface` matches the `kserve-huggingfaceserver` runtime, so the image is `kserve/huggingfaceserver:v0.21.0`. Change the format to `sklearn` and the same object serves a scikit-learn model.

**`storageUri`** says where the model is. The server always reads it from `/mnt/models`:

| storageUri | What KServe does |
|---|---|
| `pvc://model-store/Qwen2.5-0.5B-Instruct` (this lab) | Mounts the PVC read-only at `/mnt/models` (a `subPath` of the folder). No copy |
| `s3://my-bucket/models/qwen/v3` | Storage initializer downloads from S3 (credentials from a ServiceAccount or Secret) |
| `gs://...`, `azure://...`, `https://...` | Same, for GCS, Azure Blob, a plain URL |
| `hf://Qwen/Qwen2.5-0.5B-Instruct` | Storage initializer downloads from the Hugging Face Hub |
| `oci://registry/qwen-model:v3` | Modelcar: the model ships as a container image |

**`resources`** are merged with the runtime's defaults (cpu 1, memory 2Gi, as both request and limit). Always set both requests and limits. If you set only `requests.cpu: 2`, the runtime's `limits.cpu: 1` stays, and Kubernetes rejects the pod: `must be less than or equal to cpu limit of 1`.

## 3️⃣ Deploy
```bash
./scripts/02-deploy.sh
```
Expected (5 to 10 minutes the first time, mostly the image download):
```
=== The InferenceService ===
NAME   URL                               READY   AGE
qwen   http://qwen-llm-lab.example.com   True    6m

=== What KServe created from it ===
NAME                             READY   UP-TO-DATE   AVAILABLE
deployment.apps/qwen-predictor   1/1     1            1

NAME                     TYPE        CLUSTER-IP      PORT(S)
service/qwen-predictor   ClusterIP   10.96.255.121   80/TCP

NAME                                                 REFERENCE                   TARGETS              MINPODS   MAXPODS
horizontalpodautoscaler.autoscaling/qwen-predictor   Deployment/qwen-predictor   cpu: <unknown>/80%   1         1

NAME                                  READY   STATUS    RESTARTS
pod/qwen-predictor-64cdb5db49-pl4w5   1/1     Running   0
```
The `example.com` URL is the default domain. It only matters when an ingress gateway is installed. `cpu: <unknown>` appears because kind has no metrics-server.

Look at the server log:
```bash
kubectl -n llm-lab logs deploy/qwen-predictor
```
```
Loading generative model for task 'text_generation' in torch.float32
Successfully loaded huggingface model from path /mnt/models
OpenAI endpoints registered
Uvicorn running on http://0.0.0.0:8080
```
See how KServe mounted the model:
```bash
kubectl -n llm-lab get deploy qwen-predictor -o yaml | grep -B2 -A3 mnt/models
```

## 4️⃣ Test
```bash
./scripts/03-test.sh
```
Expected:
```
=== KServe protocol: GET /v1/models ===
{"models":["qwen"]}

=== KServe protocol: is the model ready? GET /v1/models/qwen ===
{"name":"qwen","ready":true}

=== OpenAI protocol: POST /openai/v1/chat/completions (same question as Lab 02) ===
{
  "answer": "Kubernetes is an open-source platform for managing and deploying containerized applications on a cluster of servers. ...",
  "usage": {
    "prompt_tokens": 37,
    "completion_tokens": 46
  }
}
```
![4 test](images/03-4-test.png)

The Hugging Face server speaks two protocols:
- **KServe protocol** (`/v1/models/...`, `/v2/models/...`), the same for every runtime. Load balancers and tooling can check any model the same way.
- **OpenAI protocol** under the `/openai` prefix. Any OpenAI SDK works with `base_url="http://<host>/openai/v1"`.

## 5️⃣ Cleanup 🧹
```bash
./scripts/04-cleanup.sh
```
Deleting the InferenceService makes KServe delete the Deployment, Service and HPA it created. KServe stays installed. To remove KServe and cert-manager too:
```bash
./scripts/05-uninstall-kserve.sh
```

---

## ⚖️ Lab 02 versus Lab 03

| | Lab 02: vLLM by hand | Lab 03: KServe |
|---|---|---|
| YAML you write | about 100 lines (Deployment + Service) | about 30 lines (InferenceService) |
| Server image | You choose | Chosen from `modelFormat` |
| Model location | Volume and mount written by hand | One `storageUri` line, many backends |
| Probes, Service, autoscaler | Written by hand | Generated |
| Engine | vLLM | Transformers here; vLLM on GPUs |
| Extra pieces in the cluster | None | cert-manager + KServe controller (about 400 MB) |

## 🏭 What changes in production

- Runtime on GPUs: the same InferenceService without `--backend=huggingface` uses vLLM, plus `resources.limits: nvidia.com/gpu: 1`.
- `storageUri: s3://...` with IAM (EKS Pod Identity or IRSA) instead of a PVC.
- Install a Gateway (Envoy Gateway or Istio) for external traffic, and set `minReplicas`/`maxReplicas` for autoscaling (KEDA for queue-based scaling).
- Canary rollouts: `canaryTrafficPercent: 10` sends 10% of traffic to a new model version.
- Large models across many GPUs: `LLMInferenceService` with llm-d.

## 🆘 Troubleshooting

| Symptom | Fix |
|---|---|
| `kubectl get isvc` shows READY `False` | `kubectl -n llm-lab describe isvc qwen` and read the `Message` of the failing condition |
| `must be less than or equal to cpu limit of 1` | Set both `requests` and `limits` in the InferenceService (see step 2) |
| Pod `Pending`, `Insufficient cpu` or `memory` | Another lab is still running. Run its cleanup script |
| Helm error `failed calling webhook ... cert-manager` | cert-manager was not ready yet. Run `./scripts/01-install-kserve.sh` again |
| `kubectl wait --for=condition=Ready isvc/qwen` never returns after you edit the file | KServe does not update `status.observedGeneration` in Standard mode. `02-deploy.sh` polls the condition instead |
| Apple Silicon Mac: the pod starts very slowly | `kserve/huggingfaceserver` is published for amd64 only. Docker Desktop runs it through emulation. Enable Docker Desktop > Settings > General > "Use Rosetta for x86_64/amd64 emulation" |

## 📚 References

- KServe documentation: https://kserve.github.io/website/
- InferenceService API: https://kserve.github.io/website/docs/reference/crd-api
- Hugging Face runtime: https://kserve.github.io/website/docs/model-serving/generative-inference/overview
- Storage options (`storageUri`): https://kserve.github.io/website/docs/model-serving/storage/overview
- Standard (raw) deployment mode: https://kserve.github.io/website/docs/admin-guide/kubernetes-deployment
- KServe Helm install scripts (source of the commands in `01-install-kserve.sh`): https://github.com/kserve/kserve/tree/v0.21.0/hack/setup/quick-install
- KServe releases: https://github.com/kserve/kserve/releases
- cert-manager: https://cert-manager.io/docs/
- Kubernetes admission webhooks: https://kubernetes.io/docs/reference/access-authn-authz/extensible-admission-controllers/
