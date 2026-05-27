FROM runpod/worker-comfyui:5.8.5-base

ENV COMFY_LOG_LEVEL=INFO
ENV NETWORK_VOLUME_DEBUG=false

# Ensure ComfyUI can discover models from the actual Runpod network-volume
# layout used by Exora plus the direct ComfyUI fallbacks.
RUN set -eux; \
    config_dir="/comfyui"; \
    test -f "$config_dir/extra_model_paths.yaml.example"; \
    cat > "$config_dir/extra_model_paths.yaml" <<'EOF'
runpod_workspace_slim:
  base_path: /workspace/runpod-slim/ComfyUI
  diffusion_models: models/diffusion_models
  unet: models/unet
  vae: models/vae
  text_encoders: models/text_encoders
  clip: models/clip
  loras: models/loras
  checkpoints: models/checkpoints
runpod_workspace_comfyui:
  base_path: /workspace/ComfyUI
  diffusion_models: models/diffusion_models
  unet: models/unet
  vae: models/vae
  text_encoders: models/text_encoders
  clip: models/clip
  loras: models/loras
  checkpoints: models/checkpoints
runpod_volume:
runpod_volume_slim:
  base_path: /runpod-volume/runpod-slim/ComfyUI
  diffusion_models: models/diffusion_models
  unet: models/unet
  vae: models/vae
  text_encoders: models/text_encoders
  clip: models/clip
  loras: models/loras
  checkpoints: models/checkpoints
runpod_volume_comfyui:
  base_path: /runpod-volume/ComfyUI
  diffusion_models: models/diffusion_models
  unet: models/unet
  vae: models/vae
  text_encoders: models/text_encoders
  clip: models/clip
  loras: models/loras
  checkpoints: models/checkpoints
EOF

# Install the custom nodes required by the canonical Exora face-swap workflow.
RUN comfy-node-install \
    https://github.com/ClownsharkBatwing/RES4LYF \
    https://github.com/rgthree/rgthree-comfy \
    https://github.com/pythongosssss/ComfyUI-Custom-Scripts

# Explicitly install the S3 client used by the Exora bootstrap to fetch
# private model weights without requiring a mounted Runpod network volume.
RUN pip install --no-cache-dir boto3==1.40.76

# Normalize the live network-volume model layout before the upstream worker starts.
COPY ["exora-start.sh", "/usr/local/bin/exora-start.sh"]
COPY ["bootstrap-models.py", "/usr/local/bin/bootstrap-models.py"]
RUN chmod +x /usr/local/bin/exora-start.sh
RUN chmod +x /usr/local/bin/bootstrap-models.py

# Keep the deployed workflow artifact inside the image for debugging and drift checks.
COPY ["exora-face-swap-runpod-api.json", "/opt/exora/workflows/exora-face-swap-runpod-api.json"]

CMD ["/usr/local/bin/exora-start.sh"]
