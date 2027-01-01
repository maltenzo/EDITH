# Process contracts (draft)

> **Status: draft for review (#6).** Decisions are marked **D1, D2, …** and listed at the end.
> Implemented so far: `VALIDATE_INPUTS`, `BUILD_REFERENCE` and `PREPARE_BULK`. The `deconv` subcommands are the ones of maltenzo/deconv v0.2.0 (EDITH #7–#10).

Every process does one thing: it calls one `deconv` subcommand, reads files and writes files. `WRITE_MANIFESTS`,
which is bookkeeping, is the one exception. This document fixes what each process receives and produces, so modules
can be built, stubbed and tested on their own (roadmap, principle 3).

## Conventions

### Files

| What | Format | Why |
|---|---|---|
| Inputs written by people (samplesheet, ground truth, gene maps) | CSV or TSV (`.csv` comma-separated; `.tsv` and `.txt` tab-separated; optionally `.gz`), UTF-8, header row | Easy to write and check by hand. |
| Large matrices passed between processes (bulk counts, reference tables) | Parquet | Smaller and faster, keeps dtypes and gene IDs exactly (**D1**). |
| Results people read (fractions, metrics, overlap reports) | TSV, header row, `.` decimal, no index column | Opens anywhere (R, Python, a spreadsheet). |
| Metadata (method parameters, manifests) | JSON | Nested, machine-readable. |

Every table is **long or explicitly oriented**. When a matrix is stored wide, the first column holds row IDs and is named for them
(`gene`, `cell_type`), and the remaining columns are samples.

### Identifiers

- `bulk_id`: one row of the samplesheet; a bulk dataset with one or more samples. It matches `^[A-Za-z0-9._-]+$`.
- `sample`: a column of a bulk counts table.
- `cell_type`: a cell type label taken unchanged from the atlas (`cell_type_key`).
- `method`: a name from `deconv methods --json`, for example `nnls_markers` or `metacells_l1` (#9).
- `benchmark`: the name of a benchmark. For a user benchmark it is the `bulk_id`; for a simulated one it is
  `simulated_profiles` or `simulated_cells`. Those two names are reserved: `VALIDATE_INPUTS` rejects them as
  `bulk_id`.

### The `meta` map

Every channel element that refers to a bulk is a tuple `[meta, file(s)]`. `meta` holds:

| Key | Type | From |
|---|---|---|
| `id` | String | `bulk_id` |
| `platform` | String or null | samplesheet |
| `gene_id_type` | String or null | samplesheet |
| `benchmark_kind` | `truth`, `expected`, `pairs`, `order` or null | samplesheet, or the simulation |
| `simulated` | Boolean | `true` only for benchmarks made by `SIMULATE_BENCHMARKS` |

`DECONVOLVE` and later processes add `method` (String).

### Fractions

Every method returns, for each sample, the **fraction of the sample's RNA** that comes from each cell type. The
fractions are non-negative and sum to 1 per sample (`deconv` API, `Method.estimate`). EDITH v1 reports only these
RNA fractions, and the report says so (**D2**). Cell fractions differ because cell types carry different amounts of
RNA per cell, and converting between them assumes the bulk's RNA per cell matches the atlas.

### Exit codes of `deconv` subcommands

| Code | Meaning | What the process does |
|---|---|---|
| 0 | done | continues |
| 1 | environment or unexpected error: a missing optional dependency, or a bug (the traceback is printed, "please report it") | the run stops |
| 2 | bad input (missing column, no shared genes, wrong format, unreadable file; the message names the file) | the run stops: the input must be fixed |
| 3 | method not applicable to this input (needs cells, needs ≥ 2 reference samples…) | records `skipped` and continues |
| 4 | the method failed while running | records `failed` and continues |

Only `DECONVOLVE` records codes 3 and 4 and goes on: it writes its status file and exits 0. `EVALUATE` scores all
methods of one benchmark in one task, so it always exits 0 and lists the methods whose metrics failed in its status
file. Every other process stops the run on any non-zero code. A method that fails on one bulk does not stop the
others, and **the run still ends successfully** (**D3**). Every subcommand creates the parent folders of its output
files.

A task can also die before `deconv` gets to write a status, for example when it runs out of memory. For that case,
`DECONVOLVE` and `EVALUATE` use their own error strategy: they retry once on the resource exit codes (130–145 and
104, as in `conf/base.config`), and after that the task is ignored instead of stopping the run. `MERGE_FRACTIONS`
records every planned pair without a status file as `failed`, with the reason "task killed before writing a status;
see pipeline_info/trace.txt".

Failures stay visible in three places:
- `fractions/methods_status.tsv` and `evaluation/evaluate_status.tsv`, which list every pair that was skipped or
  failed, and every benchmark that could not be evaluated, with the reason;
- the report;
- a warning that Nextflow prints when the run ends, with the number of skipped and failed pairs and the paths of
  those two files.

Combinations known to be impossible are not even attempted. Before `DECONVOLVE`, the pipeline compares each
method's requirements (`deconv methods --json`, #9) with the reference that pair will actually use, as recorded in
that reference's `metadata.json` (`has_cells`, `has_metacells`, `n_samples`, and the number of `cell_types` for
`requires.min_cell_types`, which is 2 for methods that pick marker genes), and with the bulk's number of samples
(`input_manifest.json` from `VALIDATE_INPUTS` for user bulks, `samples` in `benchmark.json` for simulated ones).
Methods with a non-empty `requires.external` (BayesPrism needs R) are only offered with the container profiles; a
missing program is an environment error (exit 4), not "not applicable". Before `EVALUATE`, it checks what each
benchmark kind needs (see `EVALUATE`). Each dropped pair is recorded as `skipped`, with the reason. `deconv run`
applies the same check (`methods.unmet`) and records `skipped` too, so a pair the filter let through by mistake
ends the same way.

## The DAG

```
samplesheet ─────▶ VALIDATE_INPUTS ──────────────────────────────────────────┐ validated samplesheet
reference.h5ad ──┘        │                                                  │
                          ▼                                                  ▼
                   BUILD_REFERENCE ──┬──▶ PREPARE_BULK (per bulk, needs the reference's genes) ───────┐
                                     │                                                                │
                                     ├──▶ BUILD_METACELLS (opt, main reference) ──────────────────────┤
                                     │                                                                │
                                     └──▶ SIMULATE_BENCHMARKS (opt) ──▶ BUILD_METACELLS (opt, own     │
                                                                          reference of `cells`) ──────┤
                                                                                                      ▼
                                                                  DECONVOLVE (method × bulk or benchmark)
                                                                       │ per-pair fractions + status
                                            ┌──────────────────────────┴──────────────┐
                                            ▼                                         ▼
                            EVALUATE (opt, per benchmark)                     MERGE_FRACTIONS ──▶ PLOT (opt)
                                            ▼                                         │              │
                                     MERGE_METRICS                                    │              │
                                            └──────────────────┬──────────────────────┴──────────────┘
                                                               ▼
                                 WRITE_MANIFESTS + versions ──▶ REPORT
```

## Contracts

Each contract gives the inputs, the outputs (with their `emit:` names) and the command. **Stubs:** unless a contract
says otherwise, the `stub:` block writes every declared output with its declared name: tables with only their
header row, JSON files as `{}` and parquet files as an empty table with the declared columns. The JSON files the
pair filter reads get the fields it needs, so that every method passes it:
- a reference directory's `metadata.json`: `{"format_version": 1, "has_cells": false, "has_metacells": false,
  "n_samples": 2, "samples": ["stub_1", "stub_2"], "cell_types": ["stub_a", "stub_b"]}` (`has_metacells: true` in
  `BUILD_METACELLS`);
- `input_manifest.json`: `{"bulks": {"<bulk_id>": {"n_samples": 2}}}` with one entry per samplesheet row;
- `benchmark.json`: `{"format_version": 1, "samples": ["stub_1", "stub_2"]}`.

That is enough for the whole DAG to run with `-stub-run`.

**Collected inputs.** A process that gathers the outputs of many tasks (`MERGE_FRACTIONS`, `MERGE_METRICS`, `REPORT`,
`WRITE_MANIFESTS`) receives them with `toList()` (or `collect().ifEmpty([])`), never a bare `collect()`: on an empty
channel `collect()` emits nothing and the process is never created, so a run where every pair failed would lose
`methods_status.tsv` and the `NOT_EVALUATED` rows (**D3**). `deconv merge` accepts empty lists.

**Reference inputs.** Nextflow stages a directory under the name its producer gave it (`reference/`,
`reference_mc/`, or `<name>/reference/` for a benchmark), so every process that consumes a reference declares it as
`path(reference, stageAs: 'reference')`. The commands below can then always say `--reference reference/`.

### VALIDATE_INPUTS (#12)

Checks everything that can be checked before any heavy work. The samplesheet columns are already validated by
nf-schema in `main.nf`. This process checks what nf-schema can't.

**Inputs**
- `val samplesheet`: the rows nf-schema read from the samplesheet, with absolute paths. The task writes them to
  `samplesheet.csv` and validates that file (see "Paths" below).
- `path files`: every `counts`, `truth` and `annotation` file named in the samplesheet and in `platform_annotations`.
- `path reference`: the `.h5ad` atlas. Only `obs`, `var`, the names of the layers and `obsm` entries, and a sample
  of the counts matrix are read (with h5py, not `read_h5ad(backed='r')`, which still loads the layers). The sample is
  the first 100,000 stored values of a sparse layer (CSR or CSC) or the first 1,000 rows of a dense one: one h5py
  slice, the matrix is never loaded.
- `val keys` → `keys.json`: `cell_type_key`, `sample_key`, `counts_layer` (required; `null` means `.X`), and
  optionally `latent_key` (if metacells are needed), `maturity_key` and `allow_non_integer` (a boolean, default
  `false`; the pipeline writes `params.allow_non_integer` here). `params.counts_layer` is `counts` by default, and
  `X` (or `null` in a params file) means `.X`, as `--layer X` in `BUILD_REFERENCE`.
- `path groups` (optional): the `groups` table of `BUILD_REFERENCE`, needed to check `expected` ground truths.
  Without it, an `expected` benchmark only warns.
- `val platform_annotations` (optional): its rows, read by nf-schema like the samplesheet; see `PREPARE_BULK`.
- `val min_cells`: only used to warn about ground-truth cell types the reference will drop.

**Checks**
- Every `counts` table can be read: its first column holds the gene or probe IDs, whatever its name, and the rest
  are numeric sample columns. Missing and negative values are refused, and so is a sample whose values are all 0.
  Values that look log-transformed (all ≤ 30 with some non-integers) only warn: methods need linear values.
- Sample names are unique and non-empty within each bulk, and no sample is called `gene` or `cell_type`.
- For each `benchmark_kind`, the `truth` file has the columns that kind needs (see "Ground-truth files" below).
- The ground truth matches the bulk: every sample of the bulk appears in its `truth` or `expected` file, and every
  sample named in a `pairs` or `order` file is a column of the bulk. Otherwise `EVALUATE` would fail for every
  method, or an `order` metric would silently be NaN.
- The ground-truth labels exist: every `cell_type` of a `truth` file is a cell type of the atlas, and every `group`
  of an `expected` file is a group defined in `groups`. A typo would otherwise be dropped silently and give a wrong
  metric. `EVALUATE` repeats the check against the built reference (`Benchmark.check_against`), which also warns
  about cell types dropped by `min_cells`.
- The annotation file of every platform listed in `platform_annotations` has the columns `probe` and `gene`. A
  bulk whose `gene_id_type` is `probe` and whose `platform` is not listed (or that has no table to look in) warns,
  because it is probably a typo; this check is in the workflow.
- No `bulk_id` is `simulated_profiles` or `simulated_cells`.
- The atlas has the counts layer, the `obs` columns `cell_type_key` and `sample_key`, and, if needed,
  `obsm[latent_key]`. A key column that doesn't look like labels (numeric, with NaN, or with more than 1,000
  values) warns.
- The counts layer looks like counts, on that sample (the same check as `BUILD_REFERENCE`, see "Atlas counts"
  there).

**Paths.** `deconv validate` opens the listed files by path, and a container only sees the files declared as inputs.
So nf-schema resolves every path once, in `main.nf` (relative ones against the launch directory, as on the command
line), the workflow replaces symbolic links by their targets, and the process gets both the tables with those paths
and the files themselves as `files`. Declaring them mounts them, and makes `-resume` notice when one changes. Since
every path is already absolute, `--base-dir` is not used. The listed files must be local. Because links are replaced,
the extension that sets a table's separator is that of the link's target: `a.csv` linking to a file without extension
is refused.

**Outputs**
- `samplesheet` → `samplesheet.validated.csv`: the samplesheet with absolute paths and always the six columns
  (missing optional ones are added empty). Columns that are not in the samplesheet schema are dropped.
- `manifest` → `input_manifest.json`: `{format_version, deconv_version, files: [{role, path, size, sha256}],
  bulks: {<bulk_id>: {n_genes, n_rows, n_samples, samples, platform, gene_map}}, provenance}`; `provenance.keys`
  includes `allow_non_integer` when given. The entries `samplesheet` and `platform_annotations` in `files` are the
  tables the task wrote, not the user's files. A bulk's `gene_map` is the annotation of its platform even when its
  `gene_id_type` keeps `PREPARE_BULK` from using it.
- `log` → `.command.err`: the workflow prints the warnings in it with `log.warn`, since Nextflow does not show the
  output of a task that succeeds.

**Command** `deconv validate --samplesheet … --reference <atlas.h5ad> --keys keys.json [--groups …] [--platform-annotations …] --min-cells … --out samplesheet.validated.csv --manifest input_manifest.json`

**Stub** writes the samplesheet and the minimal manifest above (`bulks.<bulk_id>.n_samples` for each row).

**Downstream.** The workflow takes the bulks from the validated samplesheet and passes the atlas on only once the
manifest exists, so no later process starts before the checks pass.

### BUILD_REFERENCE (#13)

**Inputs**
- `path atlas`: the `.h5ad` atlas, staged as a link, never copied.
- `val options`: a map with `cell_type_key`, `sample_key`, `counts_layer` (`null` for `.X`), `min_cells` (default 200),
  `cells_per_type` (cells kept per type for methods that need cells; 0 = none, the default), `cpm_over` (`common`, the
  default, or `all`), `seed` (default 0) and `allow_non_integer` (default `false`).
- `path groups` and `path exclude_genes` (both optional): each is staged in its own directory, so the two files can
  have the same name.

**Outputs**
- `reference` → `reference/`, a directory written by `Reference.save` (#7):
  - `by_sample.parquet`: summed counts, one row per (`sample`, `cell_type`), with columns `sample`, `cell_type`,
    `n_cells` and then one column per gene (`n_cells` and the genes are float64);
  - `umis.parquet` (`cell_type`, `umis`): total UMIs per cell type over all genes, kept because a reference restricted
    to fewer genes cannot recompute it (it matters for `cpm_over='all'` and the composition);
  - `cells/` (optional): `X.npz` (sparse cells × genes), `cells.parquet` (`cell_type`, `sample`, one row per cell)
    and `genes.parquet` (`gene`, the column order of `X.npz`, which can hold more genes than `by_sample`);
  - `metadata.json`, written last: `format_version`, `deconv_version`, `min_cells`, `cpm_over`, `exclude` (sorted
    list), `groups` (map, or `null`), `cell_types` (those with at least `min_cells` cells), `samples` (list),
    `n_samples`, `has_cells`, `has_metacells` and `provenance` (the parameters used). The `has_*` and `n_samples`
    fields are what the pipeline reads to drop impossible pairs before `DECONVOLVE`.

  Every label must be a string: genes (in `by_sample`, `cells/` and `metacells/`), samples, cell types, `exclude`,
  `groups` and the column names of `metacells/meta.parquet`. Reserved names: a gene in `by_sample` can't be called
  `sample`, `cell_type` or `n_cells`, and neither a metacell gene nor a `meta.parquet` column can be called
  `metacell`. `Reference.save` refuses anything else before writing. Caches and index names are not saved.
- `summary` → `reference_summary.tsv`: one row per cell type, with `cell_type`, `n_cells`, `n_samples`,
  `rna_fraction` and `kept` (`true` if it has at least `min_cells` cells).

`VALIDATE_INPUTS` does not read `exclude_genes`, so `input_manifest.json` does not list it; a bad table stops this
process, which reads it before the atlas.

`exclude_genes` is a table with a `gene` column; `groups` is a table with columns `cell_type` and `group`. In the
summary, `rna_fraction` is each cell type's share of all the atlas's UMIs.

**Atlas counts.** The chosen layer is checked on a sample (as in `VALIDATE_INPUTS`) before anything is built, and a
refusal exits 2. Negative or non-finite values are always refused. Non-integer values with a sampled maximum ≤ 30
look log-normalised and are refused, with a message to give the raw-counts layer, unless `--allow-non-integer` is
passed; then they only warn. Other non-integer values (ambient-corrected counts, e.g. SoupX with
`roundToInt=FALSE` or DecontX) only warn. A log-normalised reference would silently make every estimate wrong, so
this is an error and not a warning as for bulks. `provenance.allow_non_integer` (boolean) is always recorded in
`metadata.json`.

**Command** `deconv build-reference --atlas … --cell-type-key … --sample-key … --layer <counts_layer, or X> [--allow-non-integer] --min-cells … --cells-per-type … [--exclude-genes …] [--groups …] --cpm-over common|all --seed … --out reference/ --summary reference_summary.tsv`

`--out` must be a new or empty directory (as for `metacells` and `simulate`).

**Stub** writes the minimal `reference/metadata.json` above and a summary with only the header.

**Label** `process_high_memory`: 1 CPU and 16 GB (32 GB on retry), because the command has one thread. On an atlas of
127,000 cells × 22,800 genes (9.4 GB file, CSR counts) it takes 3.5 GB, or 5.2 GB with `cells_per_type` 5000. Counts
stored as CSC or dense are converted to CSR and need about twice the matrix.

**Downstream.** The workflow emits the validated atlas as `atlas` and this reference as `reference`. Both are value
channels, so any number of later tasks can use them. Only the summary is published (**D8**).

`cpm_over` belongs here, because it is an attribute of the `Reference`, not of a bulk (**D4**).

### BUILD_METACELLS (#19, optional)

It runs only when a requested method needs metacells (`requires.metacells` in `deconv methods --json`). It runs
once on the main reference, and once more on the own reference of the `simulated_cells` benchmark (**D10**).
Metacells are always built from the cells of the samples in the reference it receives (`samples` in its
`metadata.json`). For the `simulated_cells` reference this leaves out the held-out samples, so the benchmark stays
free of circularity.

**Inputs**
- `tuple val(meta), path(reference)`: `meta.id` is `main` or the benchmark name.
- `path atlas`.
- `val params`: `latent_key`, `cells_per_metacell` (default 100), `maturity_key` (an `obs` column, optional), `seed`,
  `allow_non_integer` (optional; the pipeline uses the same `params.allow_non_integer` for all three processes).

**Outputs**
- `reference` → `tuple val(meta), path("reference_mc/")`: a copy of the input reference with `metacells/` added,
  which holds `meta.parquet` (one row per metacell: `metacell`, `cell_type`, `n_cells`, `z0…zk` and optionally
  `maturity`) and `cpm.parquet` (a `metacell` column, then one column per gene); `has_metacells` becomes `true`
  in `metadata.json`.

The output is a **new directory**, never the input one: the staged `reference/` is a link to its producer's work
directory (`BUILD_REFERENCE` or `SIMULATE_BENCHMARKS`), and Nextflow does not stop a task from writing through it.
Doing so would silently change another task's output and break `-resume`. `Reference.save` refuses to overwrite a
path that is a symbolic link, and `deconv metacells` refuses an `--out` that is the input or inside it, comparing
resolved paths so a staged link is checked against its target. The `provenance` of the input reference is carried
over (read with `read_metadata`), with the metacell parameters added under `provenance.metacells`.

Only the cells of the reference's samples and kept cell types are used. The atlas keys and layer default to those
recorded in the reference's provenance; an atlas whose cell counts per (sample, cell type) differ from the
reference's is refused. With `maturity_key`, each metacell's `maturity` is the mean over its cells. The layer is
checked as in `BUILD_REFERENCE`; without `--allow-non-integer`, the escape defaults to the reference's
`provenance.allow_non_integer` when the layer is the same one (this also covers the `simulated_cells` reference,
whose provenance is carried over). It is recorded as `provenance.metacells.allow_non_integer`.

**Command** `deconv metacells --atlas … --reference reference/ --latent-key … --cells-per-metacell … [--maturity-key …] [--allow-non-integer] --seed … --out reference_mc/`

### PREPARE_BULK (#14)

Runs once per bulk.

**Inputs**
- `tuple val(meta), path(counts), path(gene_map)`.
  - `counts`: one bulk table, with an ID column (genes or probes) then sample columns, with **linear** values: raw
    counts, TPM or non-log intensities. Log-transformed values (for example RMA log2) must be converted back first.
  - `gene_map` (`[]` if none): for microarrays, a table with columns `probe` and `gene`. It comes from the param
    `platform_annotations`, a table with columns `platform` and `annotation` (path) that is written once per platform
    and joined on `meta.platform` (**D9**). A bulk gets the map if its platform is in that table and its `gene_id_type`
    is `probe` or empty. Any other bulk gets none and must already use the reference's gene IDs: with
    `gene_id_type` `agi`, for example, an array already mapped to genes can keep its `platform`.
    The map has one gene per row; `deconv` takes a cell such as `A///B` (common in GEO) as the name of one gene.

  Each is staged in its own directory, so the two files can have the same name.
- `path reference`: used only for its gene list.
- `val min_overlap`: minimum fraction of reference genes found in the bulk (default 0.5).

**What it does**
1. Maps IDs to the reference's gene IDs: probes to genes through `gene_map`, then sums duplicated genes.
2. Keeps the values as they are. Every method converts to CPM over the shared genes itself.
3. Fails with code 2 when no gene is shared, below `min_overlap`, on negative values, or when a sample is all 0
   over the shared genes. Values that look log-transformed only warn. The overlap report is still written whenever
   the overlap can be computed, but it is not published when the task fails; the message gives the same numbers.

A probe mapped to several genes counts for each of them. Every mapped gene is kept, not only the shared ones.

**Outputs**
- `bulk` → `tuple val(meta), path("${meta.id}.bulk.parquet")`: a `gene` column, then one column per sample (as
  `bulk.parquet` in a benchmark).
- `overlap` → `${meta.id}.overlap.tsv`: one row, with `bulk_id`, `n_genes_input`, `n_genes_mapped`,
  `n_genes_shared`, `fraction_of_reference` and `n_samples`.
- `log` → `tuple val(meta), path(".command.err")`: the workflow prints its warnings. The values are checked again here,
  only over the shared genes, so this can warn about a bulk that `VALIDATE_INPUTS` did not (a row outside the
  reference, such as a spike-in, had hidden it). A bulk whose table `VALIDATE_INPUTS` already warned about is not
  warned about twice.

**Command** `deconv prepare-bulk --counts … --reference reference/ [--gene-map …] --min-overlap … --out <id>.bulk.parquet --report <id>.overlap.tsv`

The `bulk_id` of the report comes from `--out`, which must end in `.bulk.parquet`.

**Stub** writes a report with only the header and a valid parquet file with no rows and the columns `gene`, `stub_1`
and `stub_2`. A stub has no Python, so the module holds that file in base64.

**Label** `process_single`.

**Downstream.** The workflow emits the prepared bulks as `bulks` (`[meta, parquet]`) and the ground-truth files as
`truths` (`[meta, truth]`, only the bulks that have one), which `EVALUATE` joins on `meta`. Only the overlap report is
published.

### SIMULATE_BENCHMARKS (#17, optional)

**Inputs**
- `path reference`.
- `val params`: `simulate` (a list: `profiles`, `cells`), `n_mixtures` (default 20), `noise` (for profiles),
  `held_out_samples` (for cells), `cells_per_mixture`, `seed`.

**Outputs** (one element per simulated benchmark)
- `benchmark` → `tuple val(meta), path("<name>/")`. `meta.simulated` is `true` and `meta.benchmark_kind` is `truth`.
  `<name>/` is a directory written by `Benchmark.save` (#10):
  - `bulk.parquet` (genes × mixtures);
  - `truth.tsv` (columns `sample`, `cell_type`, `fraction`);
  - `benchmark.json`, written last: `format_version`, `deconv_version`, `name`, `kind`, `notes`, `ground_truth`
    (the file name), `samples`, `n_genes`, `has_reference`, `has_true_maturity`, `extra` and `provenance` (the seed
    and simulation parameters);
  - `reference/` (only for `cells`): the reference **without** the held-out samples. Every method must use this
    one, not the main reference, or the benchmark is circular. `Reference.with_samples` drops the metacells, so
    `BUILD_METACELLS` rebuilds them for this reference when a requested method needs them (**D10**).

**Command** `deconv simulate --reference reference/ --kind profiles|cells --n <n_mixtures> --seed … [--concentration …] [--noise …] [--held-out-samples a,b] [--cells-per-mixture …] [--name …] --out <name>/`

`--held-out-samples` is comma-separated and defaults to the last sample; `cells` needs cells in the reference
(exit 2 otherwise). The embedded reference's provenance is the main one plus `simulate.held_out_samples`. The
default name is `simulated_profiles` or `simulated_cells`, and `--out` must be a new or empty directory.

Simulated bulks already use the reference's gene IDs, so they skip `PREPARE_BULK` and go straight to `DECONVOLVE`.

### DECONVOLVE (#15)

One task per (method × bulk). Before tasks are created, impossible pairs are dropped by comparing the method's
requirements with the reference the pair will use, and recorded as `skipped`, with the reason. A pair that fails is
recorded as `failed`, and the run goes on (**D3**).

**Inputs**
- `tuple val(meta), path(bulk), path(reference), val(method), val(method_params)`. `reference` is the benchmark's
  own reference when it has one, and the main one otherwise.

**Outputs**
- `fractions` → `tuple val(meta), path("${meta.id}.${meta.method}.fractions.tsv")`, wide: a `cell_type` column, then
  one column per sample; each sample column sums to 1.
- `info` → `${meta.id}.${meta.method}.info.json`: `bulk_id`, `method`, `class`, `params`, `n_genes`,
  `n_genes_shared`, `samples`, `deconv_version`, `run_time_s`, `weights_file`, `info` (everything in `info_` that
  is JSON-serialisable; tables of up to 10,000 values as nested objects) and `info_left_out`. Larger tables (for
  example metacell `weights`) go in `${meta.id}.${meta.method}.weights.parquet` (**D5**).
- `status` → `${meta.id}.${meta.method}.status.json`: `{bulk_id, method, status: ok|skipped|failed, message,
  exit_code}`, plus `traceback` on `failed`; `message` is one line. It is always written, last. On `skipped` or
  `failed` there is no fractions file and no info file, so `fractions`, `info` and the weights file are declared
  `optional: true`. An estimate that is not finite, non-negative and summing to 1 (± 1e-6) per sample is `failed`.

**Command** `deconv run --method <name> [--params params.json|'<json>'] --reference reference/ --bulk <bulk.parquet or benchmark dir> [--seed …] --out ${meta.id}.${meta.method}`

`--out` must be exactly `<bulk_id>.<method>`: `merge` and `evaluate` take both from the file names. `--seed`
overrides the seed of methods that have one; a different seed in `--params` is bad input. Exit 2, with no status
file, for an unknown method or parameter, bad JSON, a bulk sharing no genes with the reference, or a bad `--out`.

**Labels** `process_medium` by default; BayesPrism gets `process_high`.

### MERGE_FRACTIONS (#16)

**Inputs**
- `path fractions` (collected with `toList()`), `path status` (collected with `toList()`).
- `val planned`: every (bulk, method) pair that was sent to `DECONVOLVE`. A planned pair without a status file was
  killed before writing one, and is recorded as `failed`.
- `val skipped`: the pairs dropped before `DECONVOLVE`, with the reason.

**Outputs**
- `fractions` → `fractions.tsv`, long, one row per (bulk, sample, method, cell type): `bulk_id`, `sample`,
  `method`, `cell_type`, `fraction`.
- `status` → `methods_status.tsv`: `bulk_id`, `method`, `status` (`ok`, `skipped` or `failed`), `reason`.

`planned.json` is a list of `{bulk_id, method}` and `skipped.json` a list of `{bulk_id, method, reason}`. Status
files are keyed by their name (`<bulk_id>.<method>.status.json`), which must match their content. Pairs not in
`planned.json` are kept, with a warning. Rows are sorted by (`bulk_id`, `method`), and `reason` is empty for `ok`.
Exit 2 for an `ok` status without its fractions file, a fractions file whose status is not `ok`, or a duplicated
pair.

**Command** `deconv merge --fractions … --status … --planned planned.json --skipped skipped.json --out fractions.tsv --status-out methods_status.tsv`

### EVALUATE (#18, optional)

Runs once per benchmark, with all methods' fractions for it. This matches `evaluation.compare`, which scores each
estimate against one benchmark.

**Inputs**
- `tuple val(meta), path(benchmark), path(fractions)`. For a simulated benchmark, `benchmark` is the directory from
  `Benchmark.save`. For a user benchmark it is the prepared `<id>.bulk.parquet` and the samplesheet's `truth` file,
  and `deconv evaluate` builds the `Benchmark` from them and `meta.benchmark_kind`. `fractions` is every
  `<id>.<method>.fractions.tsv` of that bulk, taken from `DECONVOLVE`, not from `MERGE_FRACTIONS`.
- `path reference`: needed for `groups` and, for `order`, metacell maturity. It is always the reference this
  benchmark's pairs were deconvolved with: the benchmark's own reference (with metacells from `BUILD_METACELLS`
  when needed) if it has one, and the main reference otherwise. `deconv evaluate` loads the benchmark with
  `load_reference=False` and uses this input, never the copy embedded in the benchmark directory, which has no
  metacells.
- `path info` (that bulk's `info.json` and weights files): needed for `order` when the method has metacell weights.

**Outputs**
- `metrics` → `${meta.id}.metrics.tsv`, long, one row per (method, sample or pair or series, metric): `benchmark`,
  `kind`, `method`, `sample`, `metric`, `value` (**D6**).
- `status` → `${meta.id}.evaluate_status.json`: `{benchmark, kind, scored: [methods], failed: [{method,
  message}]}`. The task exits 0 either way. This is the same behaviour as `evaluation.compare`, and the run goes on
  (**D3**). A fractions file that can't be read or lacks a benchmark sample is a metric failure of that method, not
  bad input. In `value`, booleans become 1 and 0, and the text fields of `order` are left out.

The bulk part of every `--fractions` and `--info` file name must be the benchmark's name (exit 2 otherwise), and at
least one fractions file is needed. A benchmark with no `ok` pair gets no `EVALUATE` task at all (Nextflow creates
none for an empty group); `MERGE_METRICS` records it instead (see below). Ground-truth labels missing from the
reference are bad input (`Benchmark.check_against`).

Benchmarks that can't be scored are dropped beforehand:
- `expected`, `pairs` and `order` need `groups` in the reference;
- `order` reads maturity from the metacells when the method returns metacell weights and the metacells have a
  `maturity` column; otherwise it uses minus the fraction of a group named exactly `meristem`, which `groups` must
  then define.

**Command** `deconv evaluate --benchmark <dir> --reference reference/ --fractions … [--info …] --out <id>.metrics.tsv`
for a simulated benchmark, and `deconv evaluate --benchmark <id>.bulk.parquet --truth <file> --kind <benchmark_kind>
--reference reference/ --fractions … [--info …] --out <id>.metrics.tsv` for a user one (its name is the bulk file
name without `.bulk.parquet`). `--status-out` defaults to `<id>.evaluate_status.json` next to `--out`.

Then `MERGE_METRICS` concatenates the per-benchmark files into `metrics.tsv` and writes `summary.tsv`, the main
metric of each kind with `method` first and one column per `"<benchmark> (<metric>)"`, as `Results.summary()` does;
methods whose metrics all failed are only in the status. It also gathers the `evaluate_status.json` files into
`evaluate_status.tsv` (`benchmark`, `method`, `message`). With `--planned planned_benchmarks.json` (a list of
benchmark names), a planned benchmark without a status file gets one row with an empty `method` and the message
"not evaluated: no method produced fractions for this benchmark, or its evaluate task was killed before writing a
status", and a warning
(`deconv merge --metrics … --evaluate-status … --planned planned_benchmarks.json --out metrics.tsv --summary summary.tsv --status-out evaluate_status.tsv`).

### PLOT (#21, optional, Arabidopsis only)

**Inputs**
- `path fractions` (`fractions.tsv`). The plot is keyed on the atlas's own cell-type labels, so it needs nothing
  else.

**Outputs**
- `plots` → `plots/<bulk_id>/<method>.pdf` (and `.png`): one root cross-section panel per sample.

**Command** `deconv plot --fractions fractions.tsv --out plots/ [--formats pdf png]`

### REPORT (#21)

**Inputs**
- `fractions.tsv`, `methods_status.tsv`, and if there are benchmarks `metrics.tsv`, `summary.tsv` and
  `evaluate_status.tsv`; every `*.overlap.tsv`, `reference_summary.tsv`, `plots/` (if any), and from
  `WRITE_MANIFESTS` `params.json` and `software_versions.yml`.

**Outputs**
- `report` → `edith_report.html`: self-contained, with images embedded and no external links needed.

### WRITE_MANIFESTS and versions (#22)

- Every process writes `versions.yml` (`"<PROCESS>": {deconv: x.y.z, python: x.y.z}`), as in nf-core. They are
  collected into `pipeline_info/software_versions.yml`.
- `WRITE_MANIFESTS` writes `pipeline_info/params.json` (every param as resolved) and
  `pipeline_info/containers.tsv` (process, image, digest). `input_manifest.json` comes from `VALIDATE_INPUTS`.
  This is bookkeeping, not analysis, so it is written in Nextflow itself and needs no `deconv` subcommand.
- Nextflow's own `report.html`, `timeline.html`, `trace.txt` and `dag.html` go to `pipeline_info/`.

## Ground-truth files (the samplesheet's `truth` column)

One file per bulk with a benchmark; its columns depend on `benchmark_kind` (#10). Inside a saved benchmark directory
the file is named after the kind (`truth.tsv`, `expected.tsv`, `pairs.tsv`, `order.tsv`), and a benchmark with known
maturity (`maturity_sections`) also has `true_maturity.tsv` (`sample`, `maturity`). Labels are kept exactly as
written (no trimming); extra columns are ignored. In `truth`, a missing (`sample`, `cell_type`) counts as 0, and a
sample whose fractions are all 0 is refused.

| `benchmark_kind` | Columns | Meaning |
|---|---|---|
| `truth` | `sample`, `cell_type`, `fraction` | known RNA fraction of each cell type in each sample |
| `expected` | `sample`, `group` | tissue group(s) that should dominate the sample; one row per group |
| `pairs` | `pair`, `condition` (`A` or `B`), `sample` | samples of the same material under two conditions that should not change it |
| `order` | `series`, `position`, `sample` | samples of one series in a known order (lower = younger; any distinct numbers) |

`expected`, `pairs` and `order` need tissue `groups` in the reference (`BUILD_REFERENCE`). For `order`, methods
without metacell weights also need a group named `meristem` (see `EVALUATE`).

## Naming conventions

- **Params:** snake_case (`cell_type_key`, `n_mixtures`). Booleans read as a statement (`skip_plots`, not `plots`).
  Paths end in `_file` or `_dir` only when the name would be unclear otherwise.
- **Processes:** UPPER_SNAKE verbs (`BUILD_REFERENCE`), one per directory `modules/local/<process_name_lower>/`
  with `main.nf` and `tests/main.nf.test`.
- **Channels:** `ch_` prefix and the plural of what they carry (`ch_bulks`, `ch_fractions`). `emit:` names drop
  the prefix (`bulk`, `fractions`, `status`, `versions`).
- **Files:** `<bulk_id>.<method>.<what>.<ext>` for per-task files; plain names (`fractions.tsv`) for merged ones.

## Decisions

Decided (2026-12-30):

- **D1. Parquet for matrices passed between processes.** TSV everywhere was rejected: a 27 000-gene bulk is ~10×
  larger, and type inference can mangle gene IDs or sample names.
- **D2. RNA fractions only in v1.** Methods estimate RNA fractions. Converting to cell fractions with the atlas's mean
  UMIs per cell assumes the bulk's RNA per cell matches the atlas, so v1 doesn't do it and the report says so.
- **D3. A failing method is recorded and the run goes on, ending successfully.** This is what #15 asks for and
  what `evaluation.compare` does. Failures stay visible in `methods_status.tsv`, in the report, and in a warning
  printed when the run ends. Tasks killed for resources are retried once and then ignored, so they follow the
  same rule. Also considered: stopping at once (loses the tasks still running), stopping after the running tasks
  finish, and going on but ending the run with an error. Refined in #8: a benchmark that no method could be scored
  on is listed in `evaluate_status.tsv` as not evaluated, so it doesn't vanish from the results.
- **D4. `cpm_over` is a reference parameter**, set in `BUILD_REFERENCE`, because that's where `deconv` keeps it.
  #14 listed it under `PREPARE_BULK`.
- **D5. Large `info_` tables go in separate parquet files** (`<bulk_id>.<method>.weights.parquet`), and `info.json`
  keeps the rest. Only metacell `weights` are large today; `EVALUATE` needs them to read maturity in `order`
  benchmarks.
- **D6. Metrics in long format** (`metric`, `value`). Different kinds have different metrics, and some have one
  column per group (`frac_<group>`, `diff_<group>`), so a wide table would be mostly empty. `summary.tsv` is the wide
  view.
- **D7. `deconv validate` and `deconv merge` join the subcommands planned in #8.** Otherwise that logic would live
  in `bin/` scripts, which principle 1 rules out.
- **D8. The built `Reference` is not published.** It can take several GB and can be rebuilt exactly from the inputs
  and `params.json`. A parameter to publish it can be added if reuse across runs becomes common.
- **D9. Microarray annotations come from a per-platform param**, `platform_annotations` (`platform`, `annotation`),
  joined on the samplesheet's `platform`. It is written once per platform instead of once per bulk, and the
  samplesheet schema stays as merged. Refined in #14: a bulk whose `gene_id_type` is neither `probe` nor empty is not
  mapped.
- **D10. Graph methods are benchmarked on `simulated_cells` too.** `BUILD_METACELLS` rebuilds the metacells for that
  benchmark's own reference from the cells of its remaining samples. It costs one more metacell build, but every
  method is scored on the same benchmarks.
