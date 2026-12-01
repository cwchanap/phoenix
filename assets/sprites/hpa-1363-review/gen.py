#!/usr/bin/env python3
"""Generate image-edit candidates for the jobs defined in jobs.json."""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import requests


ROOT = Path(__file__).resolve().parent
JOBS_PATH = ROOT / "jobs.json"
RAW_DIR = ROOT / "raw"
API_URL = "https://api.openai.com/v1/images/edits"
MODEL = "gpt-image-2"
QUALITY = "high"
MAX_RETRIES = 3
TIMEOUT_SECONDS = 600


@dataclass
class JobResult:
    job_id: str
    status: str
    seconds: float
    outputs: list[str]
    error: str | None = None
    note: str | None = None


class JobError(Exception):
    pass


def load_jobs() -> list[dict[str, Any]]:
    with JOBS_PATH.open("r", encoding="utf-8") as handle:
        jobs = json.load(handle)
    if not isinstance(jobs, list):
        raise ValueError("jobs.json must contain a list")

    seen: set[str] = set()
    for job in jobs:
        if not isinstance(job, dict):
            raise ValueError("each job must be an object")
        job_id = job.get("id")
        if not isinstance(job_id, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]*", job_id):
            raise ValueError(f"invalid job id: {job_id!r}")
        if job_id in seen:
            raise ValueError(f"duplicate job id: {job_id}")
        seen.add(job_id)
        if not isinstance(job.get("images"), list) or not job["images"]:
            raise ValueError(f"job {job_id} must have at least one input image")
        if not isinstance(job.get("size"), str) or not isinstance(job.get("prompt"), str):
            raise ValueError(f"job {job_id} must have string size and prompt fields")
    return jobs


def error_message(response: requests.Response) -> str:
    try:
        payload = response.json()
    except ValueError:
        return response.text.strip() or f"HTTP {response.status_code}"

    error = payload.get("error") if isinstance(payload, dict) else None
    if isinstance(error, dict):
        message = error.get("message")
        if isinstance(message, str) and message:
            return message
        return json.dumps(error, ensure_ascii=False, separators=(",", ":"))
    if isinstance(error, str) and error:
        return error
    return f"HTTP {response.status_code}: {json.dumps(payload, ensure_ascii=False, separators=(',', ':'))}"


def rejects_input_fidelity(response: requests.Response) -> bool:
    try:
        payload = response.json()
    except ValueError:
        return False
    error = payload.get("error") if isinstance(payload, dict) else None
    if not isinstance(error, dict):
        return False
    if error.get("param") == "input_fidelity":
        return True
    message = str(error.get("message", "")).lower()
    code = str(error.get("code", "")).lower()
    return "input_fidelity" in (message + " " + code) and any(
        marker in (message + " " + code)
        for marker in ("unknown", "unsupported", "unrecognized", "invalid", "not allowed")
    )


def post_edit(job: dict[str, Any], n: int, api_key: str, use_fidelity: bool) -> requests.Response:
    data = [
        ("model", MODEL),
        ("quality", QUALITY),
        ("size", job["size"]),
        ("n", str(n)),
        ("output_format", "png"),
        ("prompt", job["prompt"]),
    ]
    if use_fidelity:
        data.append(("input_fidelity", "high"))

    handles = []
    files = []
    try:
        for image_path in job["images"]:
            path = ROOT / image_path
            if not path.is_file():
                raise JobError(f"input image not found: {image_path}")
            handle = path.open("rb")
            handles.append(handle)
            files.append(("image[]", (path.name, handle, "image/png")))

        return requests.post(
            API_URL,
            headers={"Authorization": f"Bearer {api_key}"},
            data=data,
            files=files,
            timeout=TIMEOUT_SECONDS,
        )
    finally:
        for handle in handles:
            handle.close()


def next_output_index(job_id: str) -> int:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    pattern = re.compile(rf"^{re.escape(job_id)}-(\d+)\.(?:png|json)$")
    highest = 0
    for path in RAW_DIR.iterdir():
        match = pattern.match(path.name)
        if match:
            highest = max(highest, int(match.group(1)))
    return highest + 1


def save_candidates(
    job: dict[str, Any], n: int, payload: dict[str, Any], use_fidelity: bool, outputs: list[str]
) -> list[str]:
    data = payload.get("data")
    if not isinstance(data, list) or not data:
        raise JobError("API response did not contain image data")

    start_index = next_output_index(job["id"])
    usage = payload.get("usage")
    timestamp = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")

    for offset, item in enumerate(data):
        if not isinstance(item, dict) or not isinstance(item.get("b64_json"), str):
            raise JobError(f"API response image {offset + 1} did not contain b64_json")
        try:
            image_bytes = base64.b64decode(item["b64_json"], validate=True)
        except (ValueError, base64.binascii.Error) as error:
            raise JobError(f"API response image {offset + 1} contained invalid base64: {error}") from error

        candidate_index = start_index + offset
        image_path = RAW_DIR / f"{job['id']}-{candidate_index}.png"
        metadata_path = RAW_DIR / f"{job['id']}-{candidate_index}.json"
        metadata: dict[str, Any] = {
            "model": MODEL,
            "size": job["size"],
            "quality": QUALITY,
            "n": n,
            "input_fidelity": "high" if use_fidelity else None,
            "image_paths": job["images"],
            "prompt": job["prompt"],
            "usage": usage,
            "timestamp_utc": timestamp,
        }
        if "revised_prompt" in item:
            metadata["revised_prompt"] = item["revised_prompt"]

        with image_path.open("xb") as handle:
            handle.write(image_bytes)
        with metadata_path.open("x", encoding="utf-8") as handle:
            json.dump(metadata, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
        outputs.extend((str(image_path.relative_to(ROOT)), str(metadata_path.relative_to(ROOT))))

    return outputs


def run_job(job: dict[str, Any], n: int, api_key: str) -> JobResult:
    started = time.monotonic()
    outputs: list[str] = []
    use_fidelity = True
    fidelity_fallback = False
    retries = 0

    try:
        while True:
            try:
                response = post_edit(job, n, api_key, use_fidelity)
            except requests.RequestException as error:
                if retries >= MAX_RETRIES:
                    raise JobError(str(error)) from error
                time.sleep(2**retries)
                retries += 1
                continue

            if 200 <= response.status_code < 300:
                try:
                    payload = response.json()
                except ValueError as error:
                    raise JobError(f"API returned invalid JSON: {error}") from error
                save_candidates(job, n, payload, use_fidelity, outputs)
                note = "input_fidelity_rejected_retried_without_it" if fidelity_fallback else None
                return JobResult(job["id"], "ok", time.monotonic() - started, outputs, note=note)

            message = error_message(response)
            if use_fidelity and rejects_input_fidelity(response):
                use_fidelity = False
                fidelity_fallback = True
                continue

            if response.status_code == 429 or response.status_code >= 500:
                if retries >= MAX_RETRIES:
                    raise JobError(f"API {response.status_code}: {message}")
                time.sleep(2**retries)
                retries += 1
                continue

            raise JobError(f"API {response.status_code}: {message}")
    except Exception as error:
        api_key_redacted = str(error).replace(api_key, "[redacted]") if api_key else str(error)
        return JobResult(
            job["id"],
            "error",
            time.monotonic() - started,
            outputs,
            error=" ".join(api_key_redacted.split()),
            note="input_fidelity_rejected_retried_without_it" if fidelity_fallback else None,
        )


def print_result(result: JobResult, api_key: str) -> None:
    fields = [
        f"id={result.job_id}",
        f"status={result.status}",
        f"seconds={result.seconds:.2f}",
        f"output_files={','.join(result.outputs) if result.outputs else '-'}",
    ]
    if result.error:
        message = result.error.replace(api_key, "[redacted]") if api_key else result.error
        fields.append(f"error={' '.join(message.split())}")
    if result.note:
        fields.append(f"note={result.note}")
    print(" ".join(fields), flush=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ids", nargs="*", help="job ids to run")
    parser.add_argument("--all", action="store_true", help="run every job in jobs.json")
    parser.add_argument("--n", type=int, default=2, help="candidates per job (default: 2)")
    args = parser.parse_args()

    if args.n < 1:
        parser.error("--n must be at least 1")
    if args.all == bool(args.ids):
        parser.error("provide job ids or --all")
    if len(set(args.ids)) != len(args.ids):
        parser.error("repeated job ids; use --n for more candidates")

    try:
        jobs = load_jobs()
    except (OSError, ValueError, json.JSONDecodeError) as error:
        print(f"error={error}", file=sys.stderr)
        return 1

    jobs_by_id = {job["id"]: job for job in jobs}
    requested_ids = [job["id"] for job in jobs] if args.all else args.ids
    api_key = os.environ.get("OPENAI_API_KEY", "")
    results: dict[str, JobResult] = {}
    runnable: list[dict[str, Any]] = []
    for job_id in requested_ids:
        if job_id not in jobs_by_id:
            results[job_id] = JobResult(job_id, "error", 0.0, [], error="unknown job id")
        elif not api_key:
            results[job_id] = JobResult(job_id, "error", 0.0, [], error="OPENAI_API_KEY is not set")
        else:
            runnable.append(jobs_by_id[job_id])

    if runnable:
        with ThreadPoolExecutor(max_workers=min(6, len(runnable))) as executor:
            futures = {executor.submit(run_job, job, args.n, api_key): job["id"] for job in runnable}
            for future in as_completed(futures):
                results[futures[future]] = future.result()

    for job_id in requested_ids:
        print_result(results[job_id], api_key)
    return 1 if any(result.status != "ok" for result in results.values()) else 0


if __name__ == "__main__":
    raise SystemExit(main())
