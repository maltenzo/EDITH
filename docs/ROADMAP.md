# EDITH — roadmap

**EDITH** (*Expression Deconvolution Into Tissue Heterogeneity*): bulk deconvolution with single-cell references, in Nextflow.

EDITH is a Nextflow (DSL2) pipeline that estimates cell-type fractions in bulk transcriptomes using a single-cell reference,
built on the `deconv` Python package. v1 starts from matrices (an AnnData atlas + bulk count tables); raw FASTQ
input is planned for v2.

## Design principles

1. **The pipeline orchestrates, the package computes.** Every process calls the `deconv` CLI; no analysis logic
   lives in `bin/` scripts. Anything a process needs that the package can't do yet is fixed in the package first.
2. **Everything pinned.** `deconv` installed from a git tag inside a container image published to a registry and
   referenced by digest; Nextflow version pinned (`manifest.nextflowVersion` + `NXF_VER` in CI); plugin versions
   pinned; seeds exposed as parameters.
3. **Contracts before code.** Each process has a documented input/output contract (`docs/contracts.md`) and a
   `stub:` block, so the whole DAG runs with `-stub-run` before any real implementation exists.
4. **Tested at three levels.** Package unit tests (pytest, in `deconv`); module/workflow tests with nf-test on a
   synthetic atlas (`deconv.synthetic`, seconds, runs in CI); an acceptance run on deepthought that reproduces the
   thesis numbers (the validation script of the private thesis repo, tolerance ≤ 0.0005).
5. **No private data in the repo.** Paths to the atlas and thesis data go in a params file kept outside git
   (or in `conf/` with placeholders); the public repo only ships synthetic test data.

## Pipeline v1 (target DAG)

```
samplesheet.csv (bulk)  +  reference.h5ad  +  params
   └─ VALIDATE_INPUTS            schema check (nf-schema) + per-file checks → validated samplesheet, input manifest
   └─ BUILD_REFERENCE            h5ad → Reference on disk (per (sample, type) counts, optional cell subsample)
   └─ BUILD_METACELLS   (opt)    h5ad + latent (obsm key) → metacells, for graph methods
   └─ PREPARE_BULK               per bulk: gene ID harmonisation (e.g. ATH1 probe → AGI), checks
   └─ DECONVOLVE                 scatter: one task per (method × bulk) → fractions (types × samples)
   └─ SIMULATE_BENCHMARKS (opt)  profile mixtures / held-out cell pseudobulk with known truth
   └─ EVALUATE           (opt)   for bulks with ground truth (truth / expected / pairs / order) → metrics
   └─ PLOT               (opt)   root cross-section per sample (Arabidopsis-specific)
   └─ REPORT                     HTML summary of fractions + metrics
   └─ WRITE_MANIFESTS / versions provenance: inputs, params, software versions, image digests
```

## What we take from scPolASeq

scPolASeq's author (Martín E. García Solá, @martings) gave permission to copy and adapt its code. scPolASeq has no
license file yet, so the permission and the provenance of every copied file are recorded (issue #1).

| scPolASeq piece | Use | When |
|---|---|---|
| `modules/local/input/validate_inputs` + `nextflow_schema.json` + nf-schema plugin | adapt: samplesheet validation | v1 |
| `modules/local/provenance/write_manifests` | adapt: provenance manifests | v1 |
| `conf/base.config` (resource labels, retry on 130–145), `deepthought.config`, `apptainer.config`, `test.config` | adapt: profiles (deepthought: local executor) | v1 |
| `containers/build.sh`, `validate.sh` | adapt: image build + smoke test | v1 |
| `.github/workflows/ci.yml` (stub-run of every scenario), `nf-test.config` | adapt: CI | v1 |
| `modules/local/report/render_apa_report` | pattern only for the HTML report | v1 |
| `metadata/harmonize_cell_metadata` | maybe: joining external labels to the atlas | v1.x |
| `alignment/starsolo_align_sc`, `bam/import_validate_sc`, `clustering/scanpy_cluster_sc` | build the atlas from raw FASTQs | v2 |
| APA, Sierra, SCAPTURE, coverage, ML, grouping modules | not relevant | — |

Bulk RNA-seq quantification from FASTQs (v2) is not in scPolASeq: use nf-core modules (salmon or STAR + featureCounts).

## Milestones and issues

Labels: `decision`, `deconv-package` (work in the `deconv` repo), `infra`, `module`, `workflow`, `testing`,
`docs`, `v2`.

### M0 — Decisions and foundations

1. **[decision] Attribution of scPolASeq code.** The author allowed copying. This repo is MIT; add `NOTICE`
   crediting scPolASeq, and keep a header in each copied file with the source path and commit (`8766bd5`).
   Optionally ask the author to add a license to scPolASeq so the terms are explicit.
   *Done when:* `NOTICE` in this repo; policy in `docs/decisions.md`.
2. **[decision] How the pipeline gets `deconv`.** Decided in ADR-0002: `maltenzo/deconv` (MIT, English API) is the
   only copy of the package; the private thesis repo depends on it by tag. `v0.1.0` released 2026-12-30.
   *Done when:* the thesis repo installs `deconv` from the tag and no longer carries its own copy.
3. **[decision] Target machine: deepthought.** A single shared server (16 threads, 124 GB, Apptainer 1.4.5, Java
   21, internet; no SLURM, local executor), the same one scPolASeq uses. Decided: Nextflow 26.10.9 in
   `~/.local/bin` (checksum-verified), caps of 12 CPUs / 96 GB, a per-user `workDir` on `/scratch`, the shared
   `bioinfo` SIF cache, and a cleanup policy (see [`docs/deepthought.md`](deepthought.md)).
   *Done when:* `conf/deepthought.config` + `docs/deepthought.md`; stub-run works there.
4. **[infra] Repository skeleton.** `main.nf`, `workflows/edith.nf`, `subworkflows/local/`, `modules/local/`,
   `conf/{base,test,apptainer,deepthought}.config`, `nextflow.config` with `manifest`, `nextflow_schema.json`,
   `assets/schema_input.json`, `docs/`, `CHANGELOG.md`, `.gitignore`, `.editorconfig`, issue/PR templates.
   *Done when:* `nextflow run . -profile test -stub-run` succeeds with an empty workflow.
5. **[infra] CI.** GitHub Actions: pinned `NXF_VER`, stub-run of every scenario, nf-test, `nextflow lint`
   (or nf-core lint subset). *Done when:* green on main; required for PR merge.
6. **[docs] Contracts.** `docs/contracts.md`: for every process, inputs, outputs, file formats (parquet/TSV
   schemas), and which `deconv` command it calls. *Done when:* reviewed; every v1 process listed.

### M1 — `deconv` ready to be orchestrated (`deconv-package`)

7. **Serialisable `Reference`.** `Reference.save(dir)` / `Reference.load(dir)` (parquet + JSON metadata,
   including `cells`, `metacells`, `exclude`, `groups`). Round-trip test.
8. **Command-line interface.** `deconv build-reference`, `deconv metacells`, `deconv prepare-bulk`,
   `deconv run --method NAME --params JSON`, `deconv simulate`, `deconv evaluate`, `deconv plot`,
   `deconv --version`. Each reads/writes files only; exit codes documented. Tests with `synthetic`.
9. **Method registry by name.** `methods.by_name("NNLS", **params)` and a machine-readable list of methods with
   their requirements (needs cells, metacells, ≥ 2 reference samples…), so the pipeline can skip impossible
   combinations up front instead of failing.
10. **Benchmarks as files.** A `Benchmark` can be written/read from disk (bulk + ground-truth table + kind), so
    `EVALUATE` can run per benchmark.
11. **Release and image.** Tag `deconv v0.2.0`; build the image from `container/deconv.def` (or a Dockerfile)
    in CI; publish to ghcr.io; record the digest. *Done when:* `apptainer exec docker://ghcr.io/...@sha256:...
    deconv --version` works on deepthought.

### M2 — Pipeline core

12. **[module] VALIDATE_INPUTS** — samplesheet schema (`bulk_id, counts, platform, gene_id_type, benchmark_kind,
    truth`), file existence, gene ID type, duplicate IDs. Stub + nf-test.
13. **[module] BUILD_REFERENCE** — `deconv build-reference`; params: `cell_type_key`, `sample_key`,
    `counts_layer`, `exclude_genes`, `groups`, `cells_per_type`, `seed`. High-memory label (9.4 GB atlas).
14. **[module] PREPARE_BULK** — gene ID harmonisation (probe → gene via a platform annotation), CPM convention
    (`cpm_over`), checks for overlap with the reference.
15. **[module] DECONVOLVE** — one task per (method × bulk) from a `methods` param (list or YAML file with per-method
    parameters); output `fractions/<bulk>/<method>.tsv` + `info.json`. Failures of one method do not stop the
    rest (`errorStrategy 'ignore'` + recorded in report), matching `compare`.
16. **[workflow] Wire M2 together** + `MERGE_FRACTIONS` (long table: bulk, sample, method, cell type, fraction).
    *Done when:* full run on the synthetic atlas in CI, outputs match the Python API run within 1e-9.

### M3 — Evaluation, optional methods, outputs

17. **[module] SIMULATE_BENCHMARKS** — profile mixtures and held-out-sample pseudobulk (`profile_mixtures`,
    `cell_mixtures`), with `seed`.
18. **[module] EVALUATE** — per benchmark, metrics by kind; summary table.
19. **[module] BUILD_METACELLS** — needs latent embedding key (`obsm`), `cells_per_metacell`, `seed`; enables
    `MetacellGraph` / `NeighborSamples(level='metacells')`.
20. **[module] BayesPrism** — R in the same image (already in `deconv.def`); check runtime/memory on deepthought;
    `process_high` label.
21. **[module] PLOT + REPORT** — root cross-section per sample (only when `params.organism == 'arabidopsis'`);
    HTML report with fractions, metrics and failed methods.
22. **[infra] Provenance** — `versions.yml` per process, params dump, image digest, input checksums
    (`WRITE_MANIFESTS`), Nextflow `report`, `timeline`, `trace`, `dag`.

### M4 — Validation and v1.0.0

23. **[testing] deepthought profile and first real run** — `conf/deepthought.config`, the thesis atlas (Shahan et al. 2022, own annotation), the
    thesis benchmarks (GSE7641, GSE7636, Denyer, Brady, pseudobulk).
24. **[testing] Acceptance: reproduce the thesis** — same numbers as the thesis validation script (private repo)
    (≤ 0.0005; Bisque ≈ 0.02 by cell subsampling). Recorded in `docs/validation.md`.
25. **[testing] Determinism** — two runs with `-resume` off give byte-identical fraction tables.
26. **[docs] Usage docs + release v1.0.0** — `README`, `docs/usage.md`, `docs/output.md`, example params,
    Zenodo DOI (optional).

### M5 — v2: from raw reads (`v2`)

27. **Atlas from FASTQs** — STARsolo alignment (copied from scPolASeq), QC, labels via
    `harmonize_cell_metadata` or label transfer.
28. **Bulk RNA-seq from FASTQs** — nf-core salmon or STAR + featureCounts modules.
29. **Microarrays from GEO** — fetch series matrix + platform annotation by accession.

## Order of work

M0 (1–3 decisions in parallel, then 4–6) → M1 (7 → 8/9/10 → 11) → M2 → M3 → M4. M5 only after v1.0.0.
Each issue = one branch + one PR with tests; nothing merges with red CI.
