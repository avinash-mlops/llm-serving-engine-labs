# 🦙 Lab 04: Quantized model on CPU with llama.cpp and GGUF

The same Qwen model, but as **one 4-bit GGUF file** served by **llama.cpp**. This lab shows how the file format and quantization change memory use and speed, and why GGUF is the standard format for CPUs, laptops and edge devices.

| | |
|---|---|
| ⏱️ **Time** | 20 minutes (small image, about 300 MB) |
| ✅ **Before you start** | [setup](../../setup/) done. Previous lab cleaned up to free memory |
| 💻 **Runs on** | Mac, Windows (Git Bash), Linux. CPU only |

## 🎯 What you will learn

- ✅ What quantization is and what it costs in quality
- ✅ The GGUF format: one file with weights, tokenizer and chat template
- ✅ How to download one specific file from a Hugging Face repository
- ✅ How to measure memory and tokens per second, and compare with vLLM

## ⚡ Quick run (copy and paste)

From the repository root:
```bash
cd labs/04-llamacpp
./scripts/01-download-gguf.sh   # one 469 MB file into the model-store volume
./scripts/02-deploy.sh          # deploy llama-server
./scripts/03-test.sh            # requests + speed + memory
./scripts/04-cleanup.sh         # remove it
```

---

## 🧠 What llama.cpp and GGUF are

- **llama.cpp** is an inference engine written in C/C++ with no Python and no PyTorch. It is highly optimized for CPUs (AVX2, AVX-512, ARM NEON, Apple Metal). Ollama, LM Studio and many desktop apps are built on it. It includes `llama-server`, an HTTP server with an OpenAI-compatible API.
- **GGUF** is llama.cpp's file format. One file holds the weights, the tokenizer, the chat template and the model settings. You saw it in the formats table in Lab 01.
- **Quantization** stores each weight with fewer bits. The original model uses 16 bits per weight. `Q4_K_M` uses about 4.8 bits on average: 4 bits for most weights, more for sensitive layers.

| File in `Qwen/Qwen2.5-0.5B-Instruct-GGUF` | Bits per weight | Size | Quality |
|---|---|---|---|
| `...-fp16.gguf` | 16 | 1,207 MB | Same as the original |
| `...-q8_0.gguf` | 8 | 644 MB | Almost the same |
| `...-q6_k.gguf` | ~6.6 | 620 MB | Very close |
| **`...-q4_k_m.gguf`** (this lab) | ~4.8 | **468 MB** | Small loss. The usual default |
| `...-q2_k.gguf` | ~2.6 | 395 MB | Clearly worse |

💡 For this tiny model the sizes shrink less than the bits suggest. The vocabulary table (151,936 words x 896 numbers) is a big part of a 0.5B model and stays at higher precision. For a 7B model the effect is clear: about 15 GB in fp16 and about 4.7 GB in Q4_K_M.

![what llama cpp and gguf are](images/01-what-llama-cpp-and-gguf-are.png)

Most model publishers release a separate `-GGUF` repository next to the safetensors one. You can also convert a model yourself with llama.cpp's `convert_hf_to_gguf.py` and `llama-quantize` tools.

### 🏗️ What we deploy

![what we deploy](images/02-what-we-deploy.png)

---

## 1️⃣ Download the GGUF file
From the repository root:
```bash
cd labs/04-llamacpp
./scripts/01-download-gguf.sh
```
The Job in [`manifests/download-gguf-job.yaml`](./manifests/download-gguf-job.yaml) downloads a single file from the repository:
```bash
hf download Qwen/Qwen2.5-0.5B-Instruct-GGUF qwen2.5-0.5b-instruct-q4_k_m.gguf --local-dir /models/gguf
```
Expected:
```
-rw-r--r-- 1 root root 469M qwen2.5-0.5b-instruct-q4_k_m.gguf
job.batch/download-gguf condition met
```
Compare it with the 942 MB `model.safetensors` from setup: about half the size.

## 2️⃣ The manifest

File: [`manifests/llamacpp.yaml`](./manifests/llamacpp.yaml). The structure is the same as Lab 02 (Deployment + Service + probes + read-only volume). The differences:

```yaml
image: ghcr.io/ggml-org/llama.cpp:server-b13360   # official image, pinned build number, amd64 + arm64
args:
  - --model
  - /models/gguf/qwen2.5-0.5b-instruct-q4_k_m.gguf  # one file, no tokenizer or config files needed
  - --alias
  - qwen2.5-0.5b-instruct-q4                        # name clients send in "model"
  - --ctx-size
  - "2048"                                          # context length in tokens
  - --parallel
  - "2"                                             # requests processed at the same time (they share ctx-size)
  - --host
  - 0.0.0.0                                         # listen on all interfaces, not only localhost
  - --port
  - "8080"
  - --metrics                                       # Prometheus metrics on /metrics
resources:
  requests: {cpu: "2", memory: 512Mi}
  limits:   {memory: 1Gi}                           # vLLM needed 6Gi for the same model
```
- Each flag and its value are **separate list items**. llama.cpp converts `_` to `-` inside a `--flag=value` token, so `--model=/models/gguf/...q4_k_m.gguf` fails with `invalid argument: ...q4-k-m.gguf`.
- `--host 0.0.0.0` matters in containers: the default `127.0.0.1` would accept connections only from inside the pod, so the Service and probes could not reach it.
- No `/dev/shm` volume and no `enableServiceLinks` change are needed: llama.cpp is one process and reads no `LLAMACPP_*` variables.

## 3️⃣ Deploy
```bash
./scripts/02-deploy.sh
```
Expected (under a minute; the image is about 300 MB):
```
deployment "llamacpp" successfully rolled out
NAME                        READY   STATUS    RESTARTS   AGE
llamacpp-5498f5d998-nljgz   1/1     Running   0          6s
```
The log shows the model loading in under one second:
```bash
kubectl -n llm-lab logs deploy/llamacpp | grep -E "load_model|listening|print_timing"
```
```
0.00.039.005 I srv    load_model: loading model '/models/gguf/qwen2.5-0.5b-instruct-q4_k_m.gguf'
0.00.714.499 I srv    load_model: initializing, n_slots = 2, n_ctx_slot = 1024, kv_unified = 'false'
0.00.717.502 I srv  server_on_li: listening on http://0.0.0.0:8080
```
`n_ctx_slot = 1024`: the 2,048-token context is **split** between the 2 parallel slots. Each request gets at most 1,024 tokens. For 2,048 tokens per request with 2 slots, set `--ctx-size 4096`.

Two warnings at the top are normal: `LLAMA_ARG_HOST environment variable is set, but will be overwritten` (the image sets defaults that our args replace) and `no API key is set` (add `--api-key` for anything outside a lab).

## 4️⃣ Test
```bash
./scripts/03-test.sh
```
Expected (numbers depend on the laptop):
```
=== GET /v1/models ===
{
  "id": "qwen2.5-0.5b-instruct-q4",
  "meta": {
    "n_params": 630167424,
    "size_bytes": 485452288,
    "n_ctx_train": 32768
  }
}

=== POST /v1/chat/completions (same question as Lab 02) ===
{
  "answer": "Kubernetes is an open-source platform for managing and deploying containerized applications. ...",
  "usage": {
    "completion_tokens": 34,
    "prompt_tokens": 37,
    "total_tokens": 71
  },
  "speed": {
    "prompt_tokens_per_second": 214.5,
    "generated_tokens_per_second": 37.1
  }
}

=== Memory used by the pod ===
592 MiB
```
- `prompt_tokens: 37` is the same as in Lab 02: the chat template inside the GGUF file is the same one.
- `n_params: 630167424` is larger than 494 million because the GGUF file stores the input embedding and the output layer separately. The original model shares one matrix for both.
- `generated_tokens_per_second` is the speed users feel. `prompt_tokens_per_second` is how fast the question is read.

Try it yourself:
```bash
kubectl -n llm-lab port-forward svc/llamacpp 8080:8080
```
Then open **http://localhost:8080** in a browser. llama-server includes a small chat web page.

## 5️⃣ Cleanup 🧹
```bash
./scripts/04-cleanup.sh
```
The GGUF file stays in the volume.

---

## ⚖️ vLLM versus llama.cpp on the same laptop

| | Lab 02: vLLM (safetensors, float32) | Lab 04: llama.cpp (GGUF, Q4_K_M) |
|---|---|---|
| Model file | 942 MB (bfloat16), expanded to 2 GB in RAM | 468 MB, loaded as is |
| Pod memory limit | 6 GiB | 1 GiB (uses about 600 MiB) |
| Image size | ~1.8 GB | ~300 MB |
| Model load time | about 30 seconds | under 1 second |
| Answer quality | Original | Slightly lower (4-bit) |
| Many users at once | Strong: continuous batching, PagedAttention | Limited: `--parallel` slots |
| Best for | GPU servers with many users | CPU, laptops, edge, few users |

## 🏭 What changes in production

- llama.cpp in production usually means CPU-only servers or edge devices, often behind Ollama.
- For GPU servers, quantized models are usually served by vLLM or SGLang in AWQ, GPTQ or FP8 formats, not GGUF.
- To serve a different quantization, change only the file name. Larger files (Q8_0) give better quality, smaller ones (Q3_K_M) less memory.

## 🆘 Troubleshooting

| Symptom | Fix |
|---|---|
| `invalid argument: --model=...q4-k-m.gguf` | Write flag and value as separate list items (see step 2) |
| `failed to open GGUF file` / `No such file` | Run step 1 first. Check with `kubectl -n llm-lab logs job/download-gguf` |
| `Unable to listen on port 8080` in the test | Another port-forward is using 8080. Close it, or run `PORT=8090 ./scripts/03-test.sh` |
| Very slow answers | Another lab is still running and using the CPU. Run its cleanup script |

## 📚 References

- llama.cpp: https://github.com/ggml-org/llama.cpp
- llama-server options and API: https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md
- Docker images: https://github.com/ggml-org/llama.cpp/blob/master/docs/docker.md
- GGUF on Hugging Face: https://huggingface.co/docs/hub/gguf
- The GGUF model repository: https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF
- Quantization types explained: https://github.com/ggml-org/llama.cpp/blob/master/tools/quantize/README.md
- Converting a Hugging Face model to GGUF: https://github.com/ggml-org/llama.cpp/blob/master/convert_hf_to_gguf.py
- Ollama (built on llama.cpp): https://ollama.com/
