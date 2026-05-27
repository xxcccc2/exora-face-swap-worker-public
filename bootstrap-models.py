#!/usr/bin/env python3
from __future__ import annotations

import os
import sys
import tempfile
import time
from pathlib import Path
from typing import Final

import boto3
from botocore.exceptions import BotoCoreError, ClientError


MODEL_SPECS: Final[tuple[tuple[str, tuple[str, ...]], ...]] = (
    (
        "/comfyui/models/diffusion_models/flux-2-klein-9b.safetensors",
        (
            "runpod-slim/ComfyUI/models/diffusion_models/flux-2-klein-9b.safetensors",
            "runpod-slim/ComfyUI/models/unet/flux-2-klein-9b.safetensors",
            "ComfyUI/models/diffusion_models/flux-2-klein-9b.safetensors",
            "ComfyUI/models/unet/flux-2-klein-9b.safetensors",
        ),
    ),
    (
        "/comfyui/models/vae/flux2-vae.safetensors",
        (
            "runpod-slim/ComfyUI/models/vae/flux2-vae.safetensors",
            "ComfyUI/models/vae/flux2-vae.safetensors",
        ),
    ),
    (
        "/comfyui/models/clip/qwen_3_8b.safetensors",
        (
            "runpod-slim/ComfyUI/models/clip/qwen_3_8b.safetensors",
            "runpod-slim/ComfyUI/models/text_encoders/qwen_3_8b.safetensors",
            "ComfyUI/models/clip/qwen_3_8b.safetensors",
            "ComfyUI/models/text_encoders/qwen_3_8b.safetensors",
        ),
    ),
)


def log(message: str) -> None:
    print(f"[bootstrap-models] {message}", flush=True)


def require_env(name: str) -> str:
    value = os.getenv(name)
    if not value:
        raise RuntimeError(f"Missing required env var: {name}")
    return value


def build_client():
    endpoint_url = require_env("RUNPOD_VOLUME_S3_ENDPOINT_URL")
    region_name = require_env("RUNPOD_VOLUME_S3_REGION")
    access_key = require_env("RUNPOD_VOLUME_S3_ACCESS_KEY_ID")
    secret_key = require_env("RUNPOD_VOLUME_S3_SECRET_ACCESS_KEY")
    session = boto3.session.Session()
    return session.client(
        "s3",
        endpoint_url=endpoint_url,
        region_name=region_name,
        aws_access_key_id=access_key,
        aws_secret_access_key=secret_key,
    )


def download_model(client, *, bucket: str, target_path: Path, candidate_keys: tuple[str, ...]) -> None:
    if target_path.exists():
        log(f"Already present: {target_path}")
        return

    target_path.parent.mkdir(parents=True, exist_ok=True)

    for key in candidate_keys:
        try:
            client.head_object(Bucket=bucket, Key=key)
        except ClientError as exc:
            error_code = exc.response.get("Error", {}).get("Code", "unknown")
            log(f"Candidate missing: s3://{bucket}/{key} ({error_code})")
            continue

        log(f"Downloading s3://{bucket}/{key} -> {target_path}")
        tmp_fd, tmp_name = tempfile.mkstemp(
            prefix=f"{target_path.name}.",
            suffix=".part",
            dir=str(target_path.parent),
        )
        os.close(tmp_fd)
        try:
            with open(tmp_name, "wb") as handle:
                client.download_fileobj(bucket, key, handle)
            os.replace(tmp_name, target_path)
            log(f"Downloaded {target_path.name}")
            return
        except (ClientError, BotoCoreError, OSError) as exc:
            try:
                os.remove(tmp_name)
            except FileNotFoundError:
                pass
            log(f"Download failed for s3://{bucket}/{key}: {exc}")
            time.sleep(2)

    raise RuntimeError(f"Unable to locate/download required model for {target_path}")


def main() -> int:
    try:
        bucket = require_env("RUNPOD_VOLUME_S3_BUCKET")
        client = build_client()
        for target, keys in MODEL_SPECS:
            download_model(client, bucket=bucket, target_path=Path(target), candidate_keys=keys)
    except Exception as exc:  # pragma: no cover - bootstrap path
        log(str(exc))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
