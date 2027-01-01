# EDITH

[![CI](https://github.com/maltenzo/EDITH/actions/workflows/ci.yml/badge.svg)](https://github.com/maltenzo/EDITH/actions/workflows/ci.yml)

**EDITH** (*Expression Deconvolution Into Tissue Heterogeneity*) is a Nextflow pipeline that estimates which
fraction of a bulk transcriptome comes from each cell type, using a single-cell atlas as reference.

It orchestrates the [`deconv`](https://github.com/maltenzo/deconv) Python package: it builds the reference from an
AnnData atlas, runs every deconvolution method on every bulk dataset in parallel, evaluates the methods on
benchmarks with known answers, and writes a report with full provenance.

> **Status:** in development. The pipeline checks its inputs (`VALIDATE_INPUTS`), builds the reference from the
> atlas (`BUILD_REFERENCE`) and brings each bulk to its gene IDs (`PREPARE_BULK`); no deconvolution yet.
> See the [roadmap](docs/ROADMAP.md) and the [milestones](https://github.com/maltenzo/EDITH/milestones).

## Quick check

Requires Nextflow 26.10.9 or later (and Java 17+). On deepthought, follow [`docs/deepthought.md`](docs/deepthought.md)
(install, resource caps, work directory, image cache, cleanup).

```bash
nextflow run . -profile test -stub-run     # every process as a stub, on the tiny inputs in tests/data/
nextflow run . --help                      # list the parameters
nf-test test --tag stub                    # tests that need no container (needs nf-test 0.9.5)
EDITH_TEST_ENGINE=apptainer nf-test test   # all tests, running deconv for real (or docker)
```

## Usage

```bash
nextflow run . -profile apptainer --input samplesheet.csv --reference atlas.h5ad \
    --cell_type_key cell_type --sample_key sample --outdir results
```

`--cell_type_key` and `--sample_key` are columns of the atlas's `obs`. The raw counts are read from the layer
`counts`; give another with `--counts_layer`, or `--counts_layer X` if they are in `.X`. Use `-profile docker` on a
machine with Docker.

Building the reference asks for 16 GB of memory, and 32 GB if it is retried, and Nextflow refuses a task that asks for
more than the machine has. On a smaller machine, cap the requests in a file passed with `-c`, for example
`process.resourceLimits = [memory: 14.GB]`; the atlas must still fit (see
[`docs/contracts.md`](docs/contracts.md#build_reference-13)).

The samplesheet (`.csv` or `.tsv`) has one row per bulk dataset: `bulk_id`, `counts` (genes × samples table) and,
optionally, `platform`, `gene_id_type`, `benchmark_kind` (`truth`, `expected`, `pairs` or `order`) and `truth` (the
file that benchmark needs; see [`docs/contracts.md`](docs/contracts.md#ground-truth-files-the-samplesheets-truth-column)).
Relative paths are resolved against the directory the pipeline is launched from. Listed files must be local.

For microarrays, `--platform_annotations` names a table with one row per platform: `platform`, as written in the
samplesheet, and `annotation`, a table with columns `probe` and `gene`. It needs one gene per row: a probe with several
genes takes several rows, and a cell such as `AT1G01010///AT1G01020`, common in GEO annotations, must be split first or
those genes are lost without a warning. Probes of the same gene are summed. A bulk is mapped if its platform is listed
and its `gene_id_type` is `probe` or empty; any other bulk must already use the gene IDs of the atlas. The run stops if a bulk has
fewer than half of the reference's genes, which usually means that its IDs are others; change the limit with
`--min_overlap` (0 to 1).

Every input is checked before any heavy work, and a problem stops the run with a message that says what to
fix; see [`docs/output.md`](docs/output.md) for what is written.

CI (`.github/workflows/ci.yml`) runs `nextflow lint`, the stub runs and nf-test on every pull request and on `main`,
with Nextflow and nf-test pinned and checksum-verified (`.github/actions/setup-nextflow`).

## Layout

```
main.nf                 entry point: help, parameter and samplesheet validation (nf-schema)
workflows/edith.nf      the EDITH workflow, and its nf-test in workflows/tests/
subworkflows/local/     subworkflows (none yet)
modules/local/          one directory per process, with its nf-test; functions.nf has the functions they share
conf/                   base.config (resource labels), test, apptainer, docker and deepthought profiles
nextflow_schema.json    pipeline parameters
assets/                 columns of the samplesheet and of the platform annotations
tests/main.nf.test      nf-test pipeline tests
tests/modules/          helpers for the tests: a synthetic atlas made with deconv, checks in Python
tests/data/             tiny synthetic test inputs
.github/                CI workflow, Nextflow setup action, issue and PR templates
docs/                   roadmap, decisions, attribution
```

## Planned v1

- Input: a single-cell atlas (`.h5ad` with raw counts) and bulk count tables (RNA-seq or microarrays).
- Ten methods with a common interface: NNLS, DWLS, MuSiC, Bisque, DeMixSC, GeneFactor, MetacellGraph,
  ConfusablePairs, NeighborSamples and BayesPrism.
- Benchmarks: simulated mixtures with known composition and real bulks with ground truth.
- Runs on a single server (local executor) with Apptainer; every step pinned to a container image digest.

Raw FASTQ input (single-cell and bulk) is planned for v2.

## Acknowledgements

Pipeline infrastructure is adapted from [scPolASeq](https://github.com/martings/scPolASeq) by Martín E. García Solá,
with permission. See [`NOTICE`](NOTICE), the [attribution policy](docs/attribution.md) for copied files, and
the [decision log](docs/decisions.md) (ADR-0001).

## License

MIT. See `LICENSE`.
