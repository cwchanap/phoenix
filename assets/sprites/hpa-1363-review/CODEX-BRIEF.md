# Brief: generate HPA-1363 town art with the OpenAI Image API

You are generating source images for Phoenix, a cozy isometric farming game.
Work only inside this folder. Do not touch anything outside it.

## What to build

Write `gen.py` (run it with `.venv/bin/python`, which has `requests`) that:

1. Reads `jobs.json`, a list of jobs `{id, images, size, prompt}`. `images` are
   paths relative to this folder, in order (the first image matters most).
2. Takes job ids on the command line and runs only those (`--all` runs every
   job). `--n` sets candidates per job (default 2).
3. For each job, POSTs one multipart request to
   `https://api.openai.com/v1/images/edits` with:
   - `model=gpt-image-2`, `quality=high`, `size=<job size>`, `n=<n>`,
     `output_format=png`
   - `prompt=<job prompt>` exactly as given, unchanged
   - every image in `images`, in order, as repeated `image[]` file fields
   - `input_fidelity=high`; if the API rejects that parameter, retry once
     without it and note that in the log
   - auth from the `OPENAI_API_KEY` environment variable. Never print, log or
     write the key anywhere.
4. Saves each returned image (b64_json) as `raw/<id>-<k>.png`, k from 1. Never
   overwrite an existing file: if `raw/<id>-1.png` exists, continue numbering
   after the highest existing k.
5. Writes `raw/<id>-<k>.json` beside each image with the model, size,
   quality, n, input_fidelity used, the image paths sent, the prompt, the
   response `usage` and `revised_prompt` if present, and a UTC timestamp.
6. Runs up to 6 jobs at once (threads). Retries a job up to 3 times with
   backoff on HTTP 429 or 5xx or a network error; a 4xx other than 429 fails
   the job at once. Timeout 600 s per request.
7. Prints one line per job: id, status, seconds, output files, or the API
   error message on failure. Exits non-zero if any job failed.

Do not resize, crop, recolour or otherwise edit the returned images, and do
not generate images any other way (no built-in image tool).

## Run

Run the job ids given in the task message and report the printed lines.
