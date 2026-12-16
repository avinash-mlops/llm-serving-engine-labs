# ⚡ Lab 07: GPU engines: vLLM on GPU, SGLang, TensorRT-LLM

Labs 02 to 06 ran on CPU. Real LLM serving runs on GPUs. This lab explains what changes on a GPU node and introduces the two engines that only make sense on GPUs, **SGLang** and **TensorRT-LLM**. The manifests are ready to apply on a cluster with an NVIDIA GPU (for example EKS with a `g5` or `g6` node group).

📖 **Status:** reference lab. The manifests passed `kubectl apply --dry-run=server` on the kind cluster, but they were **not run**, because a laptop has no NVIDIA GPU.

---

## 🏎️ Why GPUs

Generating each token means reading **all** model weights from memory once. Speed is limited by memory bandwidth:

| Hardware | Memory bandwidth | Upper limit for one request, 7B model (bfloat16, 14 GB) = bandwidth / 14 GB |
|---|---|---|
| Laptop CPU (DDR5) | ~60 GB/s | ~4 tokens/s |
| NVIDIA L4 (24 GB) | 300 GB/s | ~20 tokens/s per request |
| NVIDIA A100 (80 GB) | 2,000 GB/s | ~140 tokens/s per request |
| NVIDIA H100 (80 GB) | 3,350 GB/s | ~230 tokens/s per request |

With batching, one GPU also serves dozens of requests at once, so total throughput is much higher than these single-request numbers.

## 🔧 What changes in the manifest on a GPU

Compare [`manifests/vllm-gpu.yaml`](./manifests/vllm-gpu.yaml) with [`../02-vllm/manifests/vllm.yaml`](../02-vllm/manifests/vllm.yaml):

| CPU (Lab 02) | GPU |
|---|---|
| `image: vllm/vllm-openai-cpu:v0.35.0` | `image: vllm/vllm-openai:v0.35.0` (CUDA build) |
| `--dtype=float32` | `--dtype=bfloat16` (half the memory, native on GPUs) |
| `--kv-cache-memory-bytes=...` | `--gpu-memory-utilization=0.90` (share of GPU memory for weights + KV cache) |
| `--enforce-eager` | Removed: CUDA graphs make decoding faster |
| `resources: {cpu, memory}` | `resources.limits: nvidia.com/gpu: 1` |
| No tolerations | `tolerations` for the `nvidia.com/gpu` taint |

`nvidia.com/gpu: 1` is an **extended resource**. Kubernetes only knows about it when the NVIDIA device plugin runs on the node. GPUs cannot be shared by default: one pod gets one whole GPU (sharing is possible with MIG or time-slicing).

## 🖥️ GPU node prerequisites

![gpu node prerequisites](images/01-gpu-node-prerequisites.png)

A GPU node needs four things:
1. **NVIDIA driver** on the host.
2. **NVIDIA Container Toolkit**, so containers can see the GPU.
3. **NVIDIA device plugin**, which advertises `nvidia.com/gpu` to Kubernetes.
4. A **taint** (`nvidia.com/gpu=present:NoSchedule`), so only pods that ask for a GPU land on these expensive nodes.

| Platform | How you get them |
|---|---|
| **EKS** | Managed node group with the EKS-optimized accelerated AMI (driver and toolkit included) + the device plugin, or the NVIDIA GPU Operator. Karpenter can add GPU nodes on demand |
| **GKE** | GPU node pool. Google installs the driver and device plugin |
| **AKS** | GPU node pool + the NVIDIA device plugin or GPU Operator |
| **On-premises** | NVIDIA GPU Operator (one Helm chart installs everything) |

```bash
# NVIDIA GPU Operator (on any cluster with GPU nodes)
helm repo add nvidia https://helm.ngc.nvidia.com/nvidia
helm install gpu-operator nvidia/gpu-operator -n gpu-operator --create-namespace
kubectl get nodes -o json | jq '.items[].status.allocatable["nvidia.com/gpu"]'
```

---

## 🌲 SGLang

[`manifests/sglang.yaml`](./manifests/sglang.yaml)

SGLang is an open-source engine from the LMSYS team, the same group behind Chatbot Arena. Its API and deployment look like vLLM: it reads the same Hugging Face folder and serves an OpenAI-compatible API (port 30000 by default).

| Feature | What it means |
|---|---|
| **RadixAttention** | Keeps the KV cache of shared prompt prefixes (system prompts, chat history, few-shot examples) in a tree and reuses it across requests. Big wins for chat and agents |
| **Fast structured output** | JSON-schema and regex-constrained generation with little slowdown |
| **Strong multi-GPU support** | Tensor, pipeline, expert (MoE) and data parallelism. Popular for DeepSeek and other large MoE models |

```bash
kubectl apply -f manifests/sglang.yaml
kubectl -n llm-lab port-forward svc/sglang 30000:30000
curl -s localhost:30000/v1/chat/completions -H "Content-Type: application/json" \
  -d '{"model": "qwen2.5-0.5b-instruct", "messages": [{"role": "user", "content": "Hello"}]}'
```

## 🟢 TensorRT-LLM

[`manifests/tensorrt-llm.yaml`](./manifests/tensorrt-llm.yaml)

TensorRT-LLM is NVIDIA's engine. It uses kernels hand-tuned for each NVIDIA GPU generation and supports FP8 and FP4 on Hopper and Blackwell GPUs. It usually gives the highest throughput on NVIDIA hardware, but it runs **only** on NVIDIA GPUs.

### Two ways to run TensorRT-LLM

**1. `trtllm-serve` directly on the Hugging Face folder (current default, used in the manifest)**
```bash
trtllm-serve /models/Qwen2.5-0.5B-Instruct --host 0.0.0.0 --port 8000
```
Since version 1.0, the default backend is PyTorch with TensorRT-LLM kernels. There is no separate build step.

**2. Compile an engine first (classic flow, still used with Triton)**
![Hugging Face folder to TensorRT-LLM checkpoint to engine, loaded by Triton](images/02-compile-an-engine.png)

```bash
python3 convert_checkpoint.py --model_dir /models/Qwen2.5-0.5B-Instruct --output_dir /ckpt --dtype bfloat16
trtllm-build --checkpoint_dir /ckpt --output_dir /engines/qwen --max_batch_size 16 --max_seq_len 8192
```
The `.engine` file is compiled for **one GPU model, one TensorRT-LLM version and one tensor-parallel size**. An engine built on an A100 does not run on an L4. Teams build engines in CI, store them in S3 or a registry, and load them with **Triton's TensorRT-LLM backend** (image `nvcr.io/nvidia/tritonserver:<version>-trtllm-python-py3`). This is the `.engine` / `.plan` format from the table in Lab 01.

---

## 🧭 Which engine to choose

| | vLLM | SGLang | TensorRT-LLM | llama.cpp |
|---|---|---|---|---|
| Hardware | NVIDIA, AMD, Intel, TPU, CPU | NVIDIA, AMD, some CPU | NVIDIA only | CPU, Apple, any GPU |
| Model format | Safetensors (+ AWQ, GPTQ, FP8) | Safetensors (+ quantized) | Safetensors or compiled engine | GGUF |
| New models supported | Fastest, very wide | Fast | Slower | Fast for popular models |
| Throughput on NVIDIA | High | High, best with shared prefixes | Highest | Low |
| Setup | Easy | Easy | Medium (engines, versions) | Easiest |
| Typical use | Default choice | Chat and agents, large MoE models | Maximum performance on NVIDIA | Laptops, edge, CPU-only |

Serving platforms sit on top of these engines: **KServe** (Lab 03) uses vLLM by default for Hugging Face models on GPUs, **Triton** (Lab 05) has vLLM and TensorRT-LLM backends, and **Ray Serve LLM** (Lab 06) runs vLLM.

## 📚 References

- vLLM GPU installation: https://docs.vllm.ai/en/stable/getting_started/installation/gpu.html
- vLLM Docker images: https://hub.docker.com/r/vllm/vllm-openai/tags
- SGLang documentation: https://docs.sglang.io/
- SGLang server arguments: https://docs.sglang.io/docs/advanced_features/server_arguments
- SGLang RadixAttention paper: https://arxiv.org/abs/2312.07104
- SGLang Docker images: https://hub.docker.com/r/lmsysorg/sglang/tags
- TensorRT-LLM documentation: https://nvidia.github.io/TensorRT-LLM/
- trtllm-serve: https://nvidia.github.io/TensorRT-LLM/commands/trtllm-serve/index.html
- TensorRT-LLM container (NGC): https://catalog.ngc.nvidia.com/orgs/nvidia/teams/tensorrt-llm/containers/release
- Triton TensorRT-LLM backend: https://github.com/triton-inference-server/tensorrtllm_backend
- NVIDIA GPU Operator: https://docs.nvidia.com/datacenter/cloud-native/gpu-operator/latest/getting-started.html
- NVIDIA device plugin for Kubernetes: https://github.com/NVIDIA/k8s-device-plugin
- Kubernetes: schedule GPUs: https://kubernetes.io/docs/tasks/manage-gpus/scheduling-gpus/
- EKS GPU nodes: https://docs.aws.amazon.com/eks/latest/userguide/ml-eks-optimized-ami.html
