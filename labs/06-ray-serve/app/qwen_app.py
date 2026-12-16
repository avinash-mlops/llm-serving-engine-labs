"""Ray Serve application: Qwen2.5-0.5B-Instruct with Hugging Face Transformers on CPU.

It exposes a small OpenAI-style endpoint, POST /v1/chat/completions, so it can be tested
with the same request as the other labs.
"""
import time

from fastapi import FastAPI
from ray import serve

api = FastAPI()
MODEL_PATH = "/models/Qwen2.5-0.5B-Instruct"


@serve.deployment(
    num_replicas=1,                            # copies of the model; Ray places each on a worker
    ray_actor_options={"num_cpus": 2},         # CPUs reserved per replica
    max_ongoing_requests=4,                    # requests one replica handles at the same time
)
@serve.ingress(api)
class QwenChat:
    def __init__(self):
        # Imported here, not at the top: only the worker that runs this replica needs PyTorch.
        import torch
        from transformers import AutoModelForCausalLM, AutoTokenizer

        self.torch = torch
        self.tokenizer = AutoTokenizer.from_pretrained(MODEL_PATH)
        self.model = AutoModelForCausalLM.from_pretrained(MODEL_PATH, dtype=torch.float32)
        self.model.eval()

    @api.get("/v1/models")
    def models(self):
        return {"object": "list", "data": [{"id": "qwen", "object": "model"}]}

    @api.post("/v1/chat/completions")
    def chat(self, body: dict):
        prompt = self.tokenizer.apply_chat_template(
            body["messages"], tokenize=False, add_generation_prompt=True
        )
        inputs = self.tokenizer(prompt, return_tensors="pt")
        with self.torch.no_grad():
            output = self.model.generate(
                **inputs, max_new_tokens=body.get("max_tokens", 64), do_sample=False
            )
        new_tokens = output[0][inputs["input_ids"].shape[1]:]
        answer = self.tokenizer.decode(new_tokens, skip_special_tokens=True)
        return {
            "object": "chat.completion",
            "created": int(time.time()),
            "model": "qwen",
            "choices": [{"index": 0, "message": {"role": "assistant", "content": answer}}],
            "usage": {
                "prompt_tokens": inputs["input_ids"].shape[1],
                "completion_tokens": len(new_tokens),
            },
        }


# Ray Serve looks for this name: import_path "qwen_app:app" in the RayService
app = QwenChat.bind()
