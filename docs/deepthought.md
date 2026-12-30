# Running EDITH on deepthought

deepthought is a single shared server. It has no scheduler, so EDITH uses Nextflow's `local` executor there.
The profile is `conf/deepthought.config`.

| | |
|---|---|
| OS | Ubuntu 24.04 |
| CPU / RAM | AMD Ryzen 7 7800X3D, 16 threads / 124 GB |
| Containers | Apptainer 1.4.5 |
| Java | OpenJDK 21 (system) |
| Disk | `/scratch`, 1.1 TB, shared |

## 1. Install Nextflow (once per user)

Nextflow is not installed system-wide. Install the pinned version in your own `~/.local/bin`, which is already on
`PATH`, and check its checksum:

```bash
VERSION=26.10.9
SHA256=cc24eb05d78e9b52c5f786bc679e5d786c78fc2ef27b3cececf64032c5404a1d
curl -fsSL -o /tmp/nextflow "https://github.com/nextflow-io/nextflow/releases/download/v${VERSION}/nextflow-${VERSION}-dist"
echo "${SHA256}  /tmp/nextflow" | sha256sum -c -
install -m 755 /tmp/nextflow ~/.local/bin/nextflow && rm /tmp/nextflow
nextflow -version          # version 26.10.9
```

This is the same version and checksum that CI uses (`.github/actions/setup-nextflow/action.yml`). The two must
match `manifest.nextflowVersion` in `nextflow.config`. Update all three together.

## 2. Environment (in `~/.bashrc`)

You need to be in the `bioinfo` group (check with `id`) and have your own folder `/scratch/users/$USER`. Only an
admin can create that folder, because `/scratch/users` is not writable by the group. Without it, set `NXF_WORK` to
a directory you can write to, or pass `-work-dir`. Otherwise the run stops at once with `Cannot create work-dir`.

```bash
export NXF_WORK=/scratch/users/$USER/nf_work         # optional: this is already the profile's default
export NXF_OPTS="-Xms512m -Xmx4g"                    # memory for Nextflow itself, not for the tasks
```

## 3. Run

```bash
nextflow run maltenzo/EDITH -r <tag> -profile deepthought,apptainer -params-file my_run.yaml
```

Data paths (`input`, `reference`, `outdir`) go in `my_run.yaml`, **outside this repository**. They are private to
each project and must never be committed.

To check the setup without data:

```bash
nextflow run . -profile test,deepthought,apptainer -stub-run
```

## What the profile sets, and why

**Resource caps: 12 CPUs and 96 GB.** Other users share the server, so EDITH leaves them 4 threads and about
28 GB.

- `executor.cpus` and `executor.memory` cap everything EDITH runs at once.
- `process.resourceLimits` caps any single task. This includes retries, which double the request
  (`conf/base.config`).

To use more for one run, pass your own config with `-c`, for example
`executor { cpus = 16; memory = '120 GB' }`. Do this only when the machine is free (check with `htop`).

**Work directory: `/scratch/users/$USER/nf_work`.** Each user's intermediate files stay separate, so you can
clean yours without touching anyone else's.

- If `NXF_WORK` is set, it is used instead.
- `-work-dir` on the command line overrides both.

**Images: `/scratch/cache/apptainer`.** This is the shared cache of the `bioinfo` group, the same one scPolASeq
uses.

- Sharing is safe because every image is pinned by digest. An image in the cache is exactly the one the
  pipeline asks for.
- Sharing also saves space, because an image downloaded once serves everyone.

## Cleaning up

`/scratch` is shared and was 82 % full on 2026-12-30. The work directory grows with every run, so:

- **Check what you have:** `nextflow log` lists your runs, and `du -sh /scratch/users/$USER/nf_work` shows the
  size.
- **Keep only the run you may still `-resume`.** When a run has finished and its results in `outdir` are
  checked, remove older runs with `nextflow clean -f -before <run_name>`, or a specific one with
  `nextflow clean -f <run_name>`. Run these commands from the directory you launched from.
- **Never delete from the shared SIF cache by hand.** Other users' runs may depend on those images. Remove only
  an EDITH image that no release uses any more, and tell the group first.
