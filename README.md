# 🤖 LLM Serving Engine Labs

**Authored by [Rajinikanth Vadla](https://github.com/rajinikanthvadla-ai)**

Take one real Hugging Face model and serve it on Kubernetes with every major LLM serving engine and platform: **vLLM, KServe, llama.cpp, NVIDIA Triton, Ray Serve**, plus how **SGLang** and **TensorRT-LLM** work on GPUs.

Everything runs on **your laptop** in a local **kind** cluster, on **CPU**. No cloud account, no GPU.

| | |
|---|---|
| 🧠 **Model** | [`Qwen/Qwen2.5-0.5B-Instruct`](https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct): small, fast on CPU, real chat model |
| ☸️ **Cluster** | One kind cluster named `llm-lab`, created once and reused by every lab |
| 💻 **Runs on** | Mac (Intel or Apple Silicon), Windows 10/11 (Git Bash), Linux |
| 🐳 **Needs** | Docker Desktop with **4 CPUs and 8 GB memory**, plus kind, kubectl, helm, jq |

---

## 🗺️ Course map

![course map](images/01-course-map.png)

| # | Lab | What you learn | Time | Status |
|---|---|---|---|---|
| 🛠️ | [setup](./setup/) | Create the kind cluster, download the model once into a shared volume | 10 min | ✅ Tested |
| 📚 | [01-model-basics](./labs/01-model-basics/) | Where trained models are stored (registries), what files a model has, file formats (safetensors, GGUF, ONNX, TensorRT engine, `.mar`), how pods get model files | 40 min | ✅ Tested |
| 🚀 | [02-vllm](./labs/02-vllm/) | Serve an LLM with a plain Deployment + Service. OpenAI API, probes, memory, three real deployment traps | 30 min | ✅ Tested |
| 🧩 | [03-kserve](./labs/03-kserve/) | The same model as one `InferenceService`. CRDs, controllers, `storageUri`, serving runtimes | 40 min | ✅ Tested |
| 🦙 | [04-llamacpp](./labs/04-llamacpp/) | Quantization and GGUF. Same model in 600 MB of RAM instead of 6 GB | 20 min | ✅ Tested |
| 🟩 | [05-triton](./labs/05-triton/) | NVIDIA Triton: model repository, `config.pbtxt`, Python backend | 40 min | ✅ Tested |
| ☀️ | [06-ray-serve](./labs/06-ray-serve/) | Ray Serve on KubeRay: `RayService`, head and workers, Ray Dashboard | 40 min | ✅ Tested |
| ⚡ | [07-gpu-engines](./labs/07-gpu-engines/) | What changes on GPUs. SGLang and TensorRT-LLM, with ready manifests | 30 min | 📖 Reference (needs a GPU) |

---

## ⚡ Start here

```bash
git clone https://github.com/rajinikanthvadla-ai/llm-serving-engine-labs.git
cd llm-serving-engine-labs
chmod +x setup/scripts/*.sh labs/*/scripts/*.sh

./setup/scripts/00-check-prerequisites.sh
./setup/scripts/01-create-cluster.sh
./setup/scripts/02-download-model.sh

cd labs/02-vllm
./scripts/01-deploy.sh
./scripts/02-test.sh
```
Full instructions, including how to install the tools on Mac and Windows: **[setup/README.md](./setup/)**.

🪟 **Windows:** run every command in **Git Bash**, not PowerShell.

---

## 🧭 How every lab is organized

```
labs/02-vllm/
├── README.md        👈 explanation, step-by-step commands, expected output, references
├── manifests/       📄 the Kubernetes YAML, commented line by line
├── images/          🖼️ the diagrams (PNG) and their editable source (.mmd). Open a .mmd in draw.io with Arrange > Insert > Advanced > Mermaid
└── scripts/         ▶️ numbered scripts: 01-deploy.sh, 02-test.sh, 03-cleanup.sh
```

**Rules for a smooth run:**
1. 🛠️ Run [setup](./setup/) once. Every lab uses the same cluster and the same model.
2. 1️⃣ Run **one model server at a time**. Each lab ends with a cleanup script that frees the memory.
3. 🔢 Run the scripts in number order. Each one prints what to expect.
4. ⏬ Large images download on first use. To avoid waiting, run `./setup/scripts/03-prepull-images.sh` before class.

## ⚖️ All engines, same question

Each lab sends the same request (`Explain Kubernetes in two short sentences.`), so the results can be compared:

| Lab | Engine | Model format | Pod memory limit | API |
|---|---|---|---|---|
| 02 | vLLM | safetensors (float32 in RAM) | 6 GiB | OpenAI `/v1/...` |
| 03 | KServe Hugging Face server (Transformers) | safetensors | 5 GiB | KServe `/v1/models` + OpenAI `/openai/v1/...` |
| 04 | llama.cpp | GGUF Q4_K_M | 1 GiB (uses ~600 MiB) | OpenAI `/v1/...` |
| 05 | Triton + Python backend (Transformers) | safetensors | 5 GiB | KServe v2 `/v2/models/...` |
| 06 | Ray Serve (Transformers) | safetensors | 4 GiB worker | Custom FastAPI `/v1/chat/completions` |

## 🧹 Remove everything
```bash
./setup/scripts/99-delete-cluster.sh
```

## 📚 Main references
- vLLM: https://docs.vllm.ai/
- KServe: https://kserve.github.io/website/
- llama.cpp: https://github.com/ggml-org/llama.cpp
- NVIDIA Triton Inference Server: https://docs.nvidia.com/deeplearning/triton-inference-server/user-guide/docs/
- Ray Serve: https://docs.ray.io/en/latest/serve/index.html
- KubeRay: https://docs.ray.io/en/latest/cluster/kubernetes/index.html
- SGLang: https://docs.sglang.io/
- TensorRT-LLM: https://nvidia.github.io/TensorRT-LLM/
- kind: https://kind.sigs.k8s.io/

---

© 2026 Rajinikanth Vadla. Authored and maintained by [Rajinikanth Vadla](https://github.com/rajinikanthvadla-ai).
