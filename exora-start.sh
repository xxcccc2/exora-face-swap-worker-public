#!/usr/bin/env bash
set -euo pipefail

log() {
  printf '[exora-start] %s\n' "$1"
}

ensure_link() {
  local target_path="$1"
  local source_path="$2"

  mkdir -p "$(dirname "$target_path")"

  if [ -L "$target_path" ]; then
    local current_target
    current_target="$(readlink "$target_path")"
    if [ "$current_target" = "$source_path" ]; then
      return
    fi
    rm -f "$target_path"
  elif [ -e "$target_path" ]; then
    log "Keeping existing file at $target_path"
    return
  fi

  ln -s "$source_path" "$target_path"
  log "Linked $target_path -> $source_path"
}

link_first_existing() {
  local target_path="$1"
  shift
  local source_path

  for source_path in "$@"; do
    if [ -f "$source_path" ]; then
      ensure_link "$target_path" "$source_path"
      return 0
    fi
  done

  log "Missing source for $target_path"
  return 1
}

prepare_volume_model_links() {
  local comfy_root="/comfyui/models"
  local source_roots=(
    "/workspace/runpod-slim/ComfyUI/models"
    "/workspace/ComfyUI/models"
    "/runpod-volume/runpod-slim/ComfyUI/models"
    "/runpod-volume/ComfyUI/models"
  )

  local -a diffusion_candidates=()
  local -a vae_candidates=()
  local -a clip_candidates=()
  local source_root

  for source_root in "${source_roots[@]}"; do
    diffusion_candidates+=("$source_root/diffusion_models/flux-2-klein-9b.safetensors")
    diffusion_candidates+=("$source_root/unet/flux-2-klein-9b.safetensors")
    vae_candidates+=("$source_root/vae/flux2-vae.safetensors")
    clip_candidates+=("$source_root/clip/qwen_3_8b.safetensors")
    clip_candidates+=("$source_root/text_encoders/qwen_3_8b.safetensors")
  done

  link_first_existing \
    "$comfy_root/diffusion_models/flux-2-klein-9b.safetensors" \
    "${diffusion_candidates[@]}" || true
  link_first_existing \
    "$comfy_root/vae/flux2-vae.safetensors" \
    "${vae_candidates[@]}" || true
  link_first_existing \
    "$comfy_root/clip/qwen_3_8b.safetensors" \
    "${clip_candidates[@]}" || true
}

bootstrap_models_from_s3() {
  if [ -z "${RUNPOD_VOLUME_S3_BUCKET:-}" ]; then
    log "RUNPOD_VOLUME_S3_BUCKET is not set; skipping S3 bootstrap"
    return 0
  fi

  log "Bootstrapping models from S3-compatible storage"
  python3 /usr/local/bin/bootstrap-models.py
}

prepare_volume_model_links
bootstrap_models_from_s3

exec /start.sh "$@"
