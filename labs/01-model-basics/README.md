# 📚 Lab 01: Model basics: registries, files, formats, loading

What happens to an LLM after training: **where** it is stored, **which files** it is made of, and **how Kubernetes gets those files** into a running pod. Then you open the real model files in the cluster and read them.

| | |
|---|---|
| ⏱️ **Time** | 40 minutes (mostly concepts, one script) |
| ✅ **Before you start** | [setup](../../setup/) done |

## 🎯 What you will learn

- ✅ The path of a model from training to a running API
- ✅ Model registries companies use: Hugging Face Hub, S3, MLflow, cloud registries, OCI registries
- ✅ Every file in a Hugging Face model folder and what it is for
- ✅ Model file formats: safetensors, `.bin`, GGUF, ONNX, TensorRT engine, `.mar` and more
- ✅ Five ways Kubernetes loads a model into a pod

## ⚡ Quick run
```bash
cd labs/01-model-basics
./scripts/01-inspect-model.sh   # open the real model files in the cluster
```

---

## 🗺️ Part 1: The big picture

![part 1 the big picture](images/01-part-1-the-big-picture.png)

Training produces a **folder of files**, not a program. A serving engine reads that folder, loads the weights into memory (RAM on CPU, VRAM on GPU), and answers requests over HTTP.

---

## 🏛️ Part 2: Where trained models are stored

| Where | What it is | When companies use it |
|---|---|---|
| **Hugging Face Hub** (huggingface.co) | Git-based model hosting. Public, private, or Enterprise Hub | Open models (Llama, Qwen, Mistral) and team sharing |
| **Object storage**: Amazon S3, Google Cloud Storage, Azure Blob, MinIO | A bucket with the model folder copied into it | The most common production source. Cheap, close to the cluster, access controlled by IAM |
| **MLflow Model Registry** | Versions with stages like Staging and Production, with files kept in S3/GCS | Teams that track experiments and promote models |
| **Cloud ML registries**: SageMaker Model Registry, Vertex AI Model Registry, Azure ML Registry | Managed versions, approvals and lineage | Teams that stay inside one cloud |
| **OCI container registries**: Amazon ECR, GHCR, Docker Hub, Harbor | The model packed as an image (KServe Modelcar, KitOps ModelKit) | Version models exactly like code, reuse existing image pipelines |
| **Artifact proxies**: JFrog Artifactory, Sonatype Nexus | A company mirror of the Hugging Face Hub | Companies that block direct internet access |
| **Vendor catalogs**: NVIDIA NGC, Ollama library | Pre-built and pre-optimized models | Ready-made TensorRT engines or GGUF files |

A common setup in companies:

![part 2 where trained models are stored](images/02-part-2-where-trained-models-are-stored.png)

---

## 📁 Part 3: What files a model has

This is the exact model used in all labs: `Qwen/Qwen2.5-0.5B-Instruct` (0.5 billion parameters).

```
Qwen2.5-0.5B-Instruct/
├── model.safetensors        942 MB   the weights (all the learned numbers)
├── config.json              659 B    the architecture: layers, heads, hidden size, vocab size
├── generation_config.json   242 B    default sampling: temperature, top_p, stop tokens
├── tokenizer.json           6.7 MB   how text is split into token ids
├── tokenizer_config.json    7.1 KB   tokenizer settings and the chat template
├── vocab.json               2.6 MB   token text -> token id (used by older tokenizer code)
├── merges.txt               1.6 MB   BPE merge rules (used by older tokenizer code)
├── README.md, LICENSE                the model card and license
```

Why the size makes sense: about 494 million parameters x 2 bytes each (bfloat16) = about 1 GB.

What each file is for:
- **Weights** are useless without **config.json**. The engine reads the config first to build an empty network of the right shape, then fills it with the weights.
- **The tokenizer** turns your text into numbers before the model runs, and turns numbers back into text after.
- **The chat template** (inside `tokenizer_config.json`) turns a list of messages into the exact text format the model was trained on. Without it, `/v1/chat/completions` cannot work.
- Bigger models split weights into **shards**: `model-00001-of-00004.safetensors` and so on, plus `model.safetensors.index.json`, which says which tensor is in which shard.

---

## 🧾 Part 4: Model file formats you will meet

| Format | File names | What it is | Read by |
|---|---|---|---|
| **Safetensors** | `model.safetensors` | The standard today. A small JSON header, then raw tensors. Cannot run code when loaded | vLLM, SGLang, TGI, KServe, Transformers |
| **PyTorch pickle** | `pytorch_model.bin`, `.pt`, `.pth` | The older format. Uses Python pickle, which **can run code on load**, so only load files you trust | Transformers, TorchServe |
| **GGUF** | `qwen2.5-0.5b-instruct-q4_k_m.gguf` | One file holding weights, tokenizer and config, usually **quantized** (4-bit or 8-bit). Made for CPUs and laptops | llama.cpp, Ollama, LM Studio |
| **ONNX** | `model.onnx` | A portable graph of operations, independent of the framework | Triton, ONNX Runtime |
| **TensorRT engine** | `rank0.engine`, `model.plan` | Compiled for **one GPU model and one TensorRT version**. Fastest, least portable | TensorRT-LLM, Triton |
| **TorchServe archive** | `model.mar` | A zip with the weights, a handler script and dependencies | TorchServe, KServe (PyTorch) |
| **Quantized safetensors** | AWQ, GPTQ, FP8 variants | Safetensors with smaller numbers (4 or 8 bits) | vLLM, SGLang, TGI |
| **Others** | OpenVINO (`.xml` + `.bin`), TF SavedModel (`saved_model.pb`), NeMo (`.nemo`), MLX | Framework or hardware specific | OpenVINO, TF Serving, NeMo, Apple MLX |

Rule of thumb: **safetensors** for GPU servers, **GGUF** for CPU and edge, **TensorRT engines** for maximum NVIDIA speed.

---

## 🚚 Part 5: How Kubernetes gets the model into a pod

A container image holds the serving engine (vLLM, Triton). The model is usually kept **outside** the image, because models are large and change more often than the engine.

| # | Pattern | How it works | Good for | Watch out for |
|---|---|---|---|---|
| 1 | **Download at startup** | The engine gets a Hub name (`--model Qwen/...`) and downloads it when the pod starts | Demos | Every new pod downloads again. Slow start, depends on the internet |
| 2 | **Init container from S3/GCS** | An init container copies the model from a bucket into an `emptyDir`, then the server starts. KServe calls this the *storage initializer* | Most production setups | Download time on every pod start |
| 3 | **Pre-loaded volume (PVC)** | A Job copies the model into a PersistentVolume once. Every pod mounts it read-only | Fast restarts, many models | Shared access needs a ReadWriteMany volume (EFS, NFS) |
| 4 | **Model as an OCI image** | The model is packed into an image and mounted next to the server (KServe Modelcar) | Strict versioning, air-gapped clusters | Very large images |
| 5 | **Bucket mounted as a folder** | A CSI driver mounts S3 directly (Mountpoint for Amazon S3) | Large models on EKS | Read speed depends on the driver |

![part 5 how kubernetes gets the model int](images/03-part-5-how-kubernetes-gets-the-model-int.png)

**These labs use pattern 3.** A Kubernetes Job downloads the model into a PVC named `model-store`, and every lab mounts that PVC. You download once, and every server starts from local disk.

---

## 🔍 Part 6: Look inside the real model

```bash
cd labs/01-model-basics
./scripts/01-inspect-model.sh
```
It starts a small `model-browser` pod (busybox) that mounts the same `model-store` volume read-only, and prints:
1. the file list and sizes,
2. `config.json` (look at `num_hidden_layers: 24`, `hidden_size: 896`, `torch_dtype: bfloat16`),
3. `generation_config.json` (`temperature: 0.7`, `top_p: 0.8`),
4. the first bytes of `model.safetensors`, which is plain JSON: tensor names, dtype `BF16` and shapes such as `[151936, 896]` (vocabulary size x hidden size),
5. the start of the chat template (`<|im_start|>system ...`).

Expected (start):
```
=== 1. Files and sizes ===
-rw-r--r--    1 root     root         659 config.json
-rw-r--r--    1 root     root         242 generation_config.json
-rw-r--r--    1 root     root        1.6M merges.txt
-rw-r--r--    1 root     root      942.3M model.safetensors
-rw-r--r--    1 root     root        6.7M tokenizer.json
-rw-r--r--    1 root     root        7.1K tokenizer_config.json
-rw-r--r--    1 root     root        2.6M vocab.json

=== 4. First bytes of model.safetensors: a JSON header listing every tensor ===
{"__metadata__":{"format":"pt"},"model.embed_tokens.weight":{"dtype":"BF16","shape":[151936,896],"data_offsets":[0,272269312]}, ...
```

To explore on your own:
```bash
kubectl -n llm-lab exec -it model-browser -- sh
ls -lh /models/Qwen2.5-0.5B-Instruct
cat /models/Qwen2.5-0.5B-Instruct/config.json
exit
```
Git Bash on Windows: if you pass a path like `/models/...` directly to `kubectl exec`, put `MSYS_NO_PATHCONV=1` in front of the command, or Git Bash rewrites it to `C:/Program Files/Git/models/...`.

## 🧹 Cleanup
```bash
kubectl -n llm-lab delete pod model-browser
```

## 📚 References

- kind quick start: https://kind.sigs.k8s.io/docs/user/quick-start/
- Hugging Face CLI (`hf download`): https://huggingface.co/docs/huggingface_hub/guides/cli
- The model card: https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct
- Safetensors format: https://huggingface.co/docs/safetensors/index
- GGUF format: https://huggingface.co/docs/hub/gguf
- Chat templates: https://huggingface.co/docs/transformers/chat_templating
- Kubernetes Persistent Volumes: https://kubernetes.io/docs/concepts/storage/persistent-volumes/
- Kubernetes Jobs: https://kubernetes.io/docs/concepts/workloads/controllers/job/
- KServe storage options (S3, GCS, PVC, hf://, OCI): https://kserve.github.io/website/docs/model-serving/storage/storage-containers
- KServe Modelcar (model as OCI image): https://kserve.github.io/website/docs/model-serving/storage/providers/oci
- MLflow Model Registry: https://mlflow.org/docs/latest/ml/model-registry/
- Mountpoint for Amazon S3 CSI driver: https://github.com/awslabs/mountpoint-s3-csi-driver
- KitOps ModelKits: https://kitops.org/docs/overview/
- TorchServe model archiver (`.mar`): https://github.com/pytorch/serve/blob/master/model-archiver/README.md
