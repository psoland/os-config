# vLLM defaults and managed models, reconciled alongside ~/.config/vllm/models.json.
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
  managedModels = [
    {
      name = "clef-flash";
      model = "Cloudflare/clef-flash";
      image = "vllm/vllm-openai@sha256:e40eb98263fa13418dda684147d73e8ec4a2b0e056a37e955dc189cd1b11dd16";
      gpuMemoryUtilization = 0.45;
      maxModelLen = 4096;
      extraArgs = [
        "--revision"
        "22b75507981345858dd152fbd9a6f8c0c4068b0a"
        "--served-model-name"
        "clef-flash"
        "--dtype"
        "bfloat16"
        "--max-num-seqs"
        "1"
        "--enforce-eager"
      ];
    }
  ];
}
