# 🛠️ Setup: one local cluster for every lab

Run this **once**. It creates a local Kubernetes cluster with **kind** and downloads the Hugging Face model that every lab serves. All labs then run in this same cluster, one after another.

| | |
|---|---|
| ⏱️ **Time** | 10 minutes |
| 🌐 **Needs** | Internet, Docker Desktop with **4 CPUs and 8 GB memory** |
| 💻 **Runs on** | Mac (Intel or Apple Silicon), Windows 10/11 (Git Bash), Linux |

## ⚡ Quick run (copy and paste)

From the repository root:
```bash
chmod +x setup/scripts/*.sh labs/*/scripts/*.sh
./setup/scripts/00-check-prerequisites.sh   # tools and Docker resources
./setup/scripts/01-create-cluster.sh        # kind cluster "llm-lab"
./setup/scripts/02-download-model.sh        # model into the cluster
```

## 🗺️ What setup builds

![what setup builds](images/01-what-setup-builds.png)

**Why this design:** the model is downloaded **once** into a volume, and every lab mounts that volume. Servers start from local disk, and nothing is downloaded again when a pod restarts. This is the "pre-loaded volume" pattern used in real clusters too.

---

## 1️⃣ Install the tools (one time)

### 🍎 Mac (Terminal)
```bash
brew install kind kubectl helm jq
```
Then install Docker Desktop: https://www.docker.com/products/docker-desktop/

### 🪟 Windows (PowerShell)
```powershell
winget install Docker.DockerDesktop Kubernetes.kind Kubernetes.kubectl Helm.Helm jqlang.jq Git.Git
```
Close and reopen the terminal afterwards.
⚠️ **Run every lab command in Git Bash** (Start menu > Git Bash), not in PowerShell. The scripts are bash scripts.

### 🐧 Linux
Install Docker Engine, then kind, kubectl, helm and jq (links in References).

### 🐳 All systems: give Docker enough resources
Docker Desktop > ⚙️ Settings > Resources: **CPUs 4, Memory 8 GB**, then **Apply & restart**.

## 2️⃣ Get the repository
```bash
git clone https://github.com/rajinikanthvadla-ai/llm-serving-engine-labs.git
cd llm-serving-engine-labs
chmod +x setup/scripts/*.sh labs/*/scripts/*.sh
```

## 3️⃣ Check prerequisites
```bash
./setup/scripts/00-check-prerequisites.sh
```
✅ Expected:
```
[ok]      docker
[ok]      kind
[ok]      kubectl
[ok]      helm
[ok]      curl
[ok]      jq
Docker has 4 CPUs and 7 GB memory.
All good.
```
(Docker reports a little less than the 8 GB you set. 7 GB is fine.)

## 4️⃣ Create the cluster
```bash
./setup/scripts/01-create-cluster.sh
```
This runs `kind create cluster --config setup/kind-cluster.yaml`. kind starts **one Docker container that works as a complete Kubernetes node** (control plane + worker).

The kind cluster is named `llm-lab`; kind names its node `llm-lab-control-plane`, and kubectl uses context `kind-llm-lab`. The setup script selects and verifies that context before continuing.

✅ Expected last line:
```
llm-lab-control-plane   Ready    control-plane   19s   v1.30.0 ...
```
🔍 See it from Docker's side:
```bash
docker ps --filter name=llm-lab
```

## 5️⃣ Download the model into the cluster
```bash
./setup/scripts/02-download-model.sh
```
What happens:
1. [`manifests/model-store.yaml`](./manifests/model-store.yaml) creates the namespace `llm-lab` and a 10 GB **PersistentVolumeClaim** named `model-store`.
2. [`manifests/download-model-job.yaml`](./manifests/download-model-job.yaml) runs a **Job**: a `python:3.12-slim` container installs the Hugging Face CLI and runs
   ```
   hf download Qwen/Qwen2.5-0.5B-Instruct --local-dir /models/Qwen2.5-0.5B-Instruct
   ```

✅ Expected end of output:
```
✓ Downloaded
  path: /models/Qwen2.5-0.5B-Instruct
--- files in /models/Qwen2.5-0.5B-Instruct ---
-rw-r--r-- 1 root root  659 config.json
-rw-r--r-- 1 root root  242 generation_config.json
-rw-r--r-- 1 root root 1.6M merges.txt
-rw-r--r-- 1 root root 943M model.safetensors
-rw-r--r-- 1 root root 6.8M tokenizer.json
-rw-r--r-- 1 root root 7.2K tokenizer_config.json
-rw-r--r-- 1 root root 2.7M vocab.json
job.batch/download-model condition met
Model is in the model-store volume.
```
💡 `You are sending unauthenticated requests to the HF Hub` is a normal warning. Public models download without a token.

## 6️⃣ Optional but recommended before class: pre-pull the images
```bash
./setup/scripts/03-prepull-images.sh          # labs 02, 03, 04 (about 6 GB)
./setup/scripts/03-prepull-images.sh --all    # also labs 05 and 06 (about 16 GB more)
```
Then no lab waits on an image download. ⚠️ Run it while no lab is running: unpacking large images keeps the laptop busy.

🎉 **Setup is done.** Continue with any lab, for example [Lab 02: vLLM](../labs/02-vllm/).

---

## 🧰 Useful commands
```bash
kubectl config current-context          # must say kind-llm-lab
kubectl -n llm-lab get pods,pvc,jobs    # what is running
kubectl -n llm-lab logs job/download-model
```

## 🔁 Coming back another day
Start Docker Desktop. The cluster starts with Docker, and the model is still in the volume:
```bash
kubectl config use-context kind-llm-lab
kubectl get nodes
```

## 🧹 Delete everything
```bash
./setup/scripts/99-delete-cluster.sh
```
Deletes only the `llm-lab` cluster and the downloaded model. Other kind clusters on the machine are not touched.

## 🆘 Troubleshooting

| Problem | Fix |
|---|---|
| `Docker is installed but not running` | Start Docker Desktop and wait for "Engine running" |
| `[low] Give Docker at least 4 CPUs and 8 GB memory` | Docker Desktop > Settings > Resources. On Windows with WSL 2, put `memory=8GB` and `processors=4` under `[wsl2]` in `%UserProfile%\.wslconfig`, then run `wsl --shutdown` in PowerShell |
| `Permission denied` when running a script | Run the `chmod +x ...` line from step 2 |
| `$'\r': command not found` | The scripts got Windows line endings. Run `git config --global core.autocrlf input`, delete the folder and clone again |
| Download Job stays `Pending` | `kubectl -n llm-lab describe pod -l job-name=download-model`. Usually Docker is out of disk: Docker Desktop > Troubleshoot > Clean / Purge data |
| Download fails halfway | Run step 5 again. `hf download` continues where it stopped |
| `kubectl` says `Forbidden` or `connection refused` for a minute | The API server is restarting under heavy load (often a large image unpacking). Wait 1 to 2 minutes and try again |

## 📚 References
- Docker Desktop: https://docs.docker.com/desktop/
- kind quick start: https://kind.sigs.k8s.io/docs/user/quick-start/
- kubectl install: https://kubernetes.io/docs/tasks/tools/
- Helm install: https://helm.sh/docs/intro/install/
- Hugging Face CLI: https://huggingface.co/docs/huggingface_hub/guides/cli
- Kubernetes Persistent Volumes: https://kubernetes.io/docs/concepts/storage/persistent-volumes/
- Kubernetes Jobs: https://kubernetes.io/docs/concepts/workloads/controllers/job/
- WSL 2 settings (`.wslconfig`): https://learn.microsoft.com/windows/wsl/wsl-config
