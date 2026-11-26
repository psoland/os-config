# System-level vLLM defaults. Model definitions live in
# ~/.config/vllm/models.json and are reconciled with `vllmctl update`.
{
  basePort = 8015;
  # CUDA 13 image; validate the host driver and each model before applying.
  image = "vllm/vllm-openai:v0.34.0";
  gpus = "all";
  # Retain the explicit shared-GPU budget rather than the new 1.0 default.
  gpuMemoryUtilization = 0.60;
  maxModelLen = 8192;
  restartPolicy = "on-failure:5";
  extraArgs = [ ];
}
