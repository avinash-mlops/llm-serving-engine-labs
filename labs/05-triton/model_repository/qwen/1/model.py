"""Triton Python backend model: Qwen2.5-0.5B-Instruct with Hugging Face Transformers on CPU.

Triton calls initialize() once when the model loads, and execute() for every batch of requests.
"""
import json

import numpy as np
import torch
import triton_python_backend_utils as pb_utils
from transformers import AutoModelForCausalLM, AutoTokenizer


class TritonPythonModel:
    def initialize(self, args):
        config = json.loads(args["model_config"])
        path = config["parameters"]["model_path"]["string_value"]
        self.tokenizer = AutoTokenizer.from_pretrained(path)
        self.model = AutoModelForCausalLM.from_pretrained(path, dtype=torch.float32)
        self.model.eval()

    def execute(self, requests):
        responses = []
        for request in requests:
            question = pb_utils.get_input_tensor_by_name(request, "text_input").as_numpy().flatten()[0]
            question = question.decode() if isinstance(question, bytes) else str(question)

            max_tokens = pb_utils.get_input_tensor_by_name(request, "max_tokens")
            max_tokens = int(max_tokens.as_numpy().flatten()[0]) if max_tokens is not None else 64

            # Same chat template as vLLM and llama.cpp use, read from tokenizer_config.json
            prompt = self.tokenizer.apply_chat_template(
                [{"role": "user", "content": question}], tokenize=False, add_generation_prompt=True
            )
            inputs = self.tokenizer(prompt, return_tensors="pt")
            with torch.no_grad():
                output = self.model.generate(**inputs, max_new_tokens=max_tokens, do_sample=False)
            new_tokens = output[0][inputs["input_ids"].shape[1]:]
            answer = self.tokenizer.decode(new_tokens, skip_special_tokens=True)

            responses.append(pb_utils.InferenceResponse(
                output_tensors=[pb_utils.Tensor("text_output", np.array([answer], dtype=object))]
            ))
        return responses
