# Exora Runpod Face-Swap Worker

This Docker context packages the custom ComfyUI node surface required by Exora's canonical face-swap workflow.

## Base Image

- `runpod/worker-comfyui:5.8.5-base`

The official `worker-comfyui` image already provides the Runpod Serverless handler contract and optional S3 upload support. This Dockerfile adds only the custom nodes that the Exora workflow needs.

It writes `extra_model_paths.yaml` into the ComfyUI install and also wraps the upstream `/start.sh` with an Exora bootstrap that:

- first tries to symlink models from any mounted Runpod volume layout
- then falls back to downloading the required models through the Runpod volume S3 API into the local worker filesystem

The wrapper checks these live volume layouts:

- `/workspace/runpod-slim/ComfyUI/models/...`
- `/workspace/ComfyUI/models/...`
- `/runpod-volume/runpod-slim/ComfyUI/models/...`
- `/runpod-volume/ComfyUI/models/...`

This makes the worker resilient even if `extra_model_paths.yaml` is ignored or if the serverless mount lands on a different one of the supported volume roots.

When no network volume is attached, the wrapper uses these worker env vars:

- `RUNPOD_VOLUME_S3_ENDPOINT_URL`
- `RUNPOD_VOLUME_S3_REGION`
- `RUNPOD_VOLUME_S3_BUCKET`
- `RUNPOD_VOLUME_S3_ACCESS_KEY_ID`
- `RUNPOD_VOLUME_S3_SECRET_ACCESS_KEY`

That lets the endpoint fetch the same models without being pinned to a single volume-bound data center.

## Installed Custom Nodes

- `ClownsharkBatwing/RES4LYF`
- `rgthree/rgthree-comfy`
- `pythongosssss/ComfyUI-Custom-Scripts`

## Canonical Workflow

The canonical deployed workflow artifact is copied into the image at:

- `/opt/exora/workflows/exora-face-swap-runpod-api.json`

The source of truth in the repository is:

- `runpod workflows/exora-face-swap-runpod-api.json`

## Publish Notes

The supported publish path is GitHub Container Registry via:

- `.github/workflows/publish-runpod-face-swap-worker.yml`

That workflow builds `linux/amd64` and pushes:

- `ghcr.io/xxcccc2/exora-face-swap-worker:<short-sha>`
- `ghcr.io/xxcccc2/exora-face-swap-worker:main`

Runpod should use the published GHCR image instead of the temporary `registry.runpod.net/...` GitHub-build image, so worker startup no longer depends on fragile Hub registry auth.

After the image is pushed to GHCR, create a Runpod serverless template from that image and then create the endpoint using the rollout settings documented in:

- `docs/superpowers/guides/runpod-face-swap-endpoint-setup.md`

If you need a local fallback build:

```powershell
docker build --platform linux/amd64 -f runpod/face-swap-worker/Dockerfile -t ghcr.io/xxcccc2/exora-face-swap-worker:local .
```

## Model And Volume Notes

The current network volume keeps the manual ComfyUI workspace under:

```text
/workspace/runpod-slim/ComfyUI/models/
```

Required files for the current canonical workflow:

```text
/workspace/runpod-slim/ComfyUI/models/diffusion_models/flux-2-klein-9b.safetensors
/workspace/runpod-slim/ComfyUI/models/vae/flux2-vae.safetensors
/workspace/runpod-slim/ComfyUI/models/clip/qwen_3_8b.safetensors
```

Notes:

- `black-forest-labs/FLUX.2-klein-9B` on Hugging Face is gated and requires accepted terms before download.
- The live volume currently stores the Flux2 text encoder as `qwen_3_8b.safetensors`, and the canonical workflow is aligned to that name.

This Docker context is intentionally focused on custom nodes and workflow reproducibility. It does not bake large models into the image.

The recommended stage/prod setup is now:

- no `--network-volume-id` on the serverless endpoint
- larger local container disk
- model bootstrap from S3-compatible Runpod volume storage

## B2 Upload Contract

For the official `worker-comfyui` S3 upload mode, `BUCKET_ENDPOINT_URL` must use the bucket-hosted format, not only the regional endpoint.

Example:

```text
https://<bucket-name>.s3.us-east-005.backblazeb2.com
```

Using only `https://s3.us-east-005.backblazeb2.com` will let inference complete but will fail during the final upload step.

## GHCR Visibility

For stage simplicity, the GHCR package should be public so Runpod can pull it without separate registry auth. GitHub's container registry allows anonymous pulls for public container packages.
