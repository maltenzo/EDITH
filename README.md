# EDITH

**EDITH** (*Expression Deconvolution Into Tissue Heterogeneity*) is a Nextflow pipeline that estimates which
fraction of a bulk transcriptome comes from each cell type, using a single-cell atlas as reference.

It orchestrates the [`deconv`](https://github.com/maltenzo/deconv) Python package: it builds the reference from an
AnnData atlas, runs every deconvolution method on every bulk dataset in parallel, evaluates the methods on
benchmarks with known answers, and writes a report with full provenance.

> **Status:** skeleton. The pipeline validates its inputs and runs an empty workflow; no deconvolution yet.
> See the [roadmap](docs/ROADMAP.md) and the [milestones](https://github.com/maltenzo/EDITH/milestones).

## Quick check

Requires Nextflow 26.10.9 or later (and Java 17+).

```bash
nextflow run . -profile test -stub-run   # empty workflow on the tiny inputs in tests/data/
nextflow run . --help                    # list the parameters
```

## Layout

```
main.nf                 entry point: help, parameter and samplesheet validation (nf-schema)
workflows/edith.nf      the EDITH workflow (empty for now)
subworkflows/local/     subworkflows (none yet)
modules/local/          processes (none yet)
conf/                   base.config (resource labels), test, apptainer and deepthought profiles
nextflow_schema.json    pipeline parameters
assets/schema_input.json  samplesheet columns
tests/data/             tiny synthetic test inputs
docs/                   roadmap, decisions, attribution
```

The samplesheet has one row per bulk dataset: `bulk_id`, `counts` (genes × samples table) and, optionally,
`platform`, `gene_id_type`, `benchmark_kind` (`truth`, `expected`, `pairs` or `order`) and `truth` (the file
that benchmark needs). The columns are provisional until the input checks land (#12).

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
