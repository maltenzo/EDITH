# EDITH

**EDITH** (*Expression Deconvolution Into Tissue Heterogeneity*) is a Nextflow pipeline that estimates which
fraction of a bulk transcriptome comes from each cell type, using a single-cell atlas as reference.

It orchestrates the [`deconv`](https://github.com/maltenzo/deconv) Python package: it builds the reference from an
AnnData atlas, runs every deconvolution method on every bulk dataset in parallel, evaluates the methods on
benchmarks with known answers, and writes a report with full provenance.

> **Status:** planning. Nothing runs yet. See the [roadmap](docs/ROADMAP.md) and the
> [milestones](https://github.com/maltenzo/EDITH/milestones).

## Planned v1

- Input: a single-cell atlas (`.h5ad` with raw counts) and bulk count tables (RNA-seq or microarrays).
- Ten methods with a common interface: NNLS, DWLS, MuSiC, Bisque, DeMixSC, FactorGen, MetaceldasGrafo,
  ParesConfundibles, MuestrasVecinas and BayesPrism.
- Benchmarks: simulated mixtures with known composition and real bulks with ground truth.
- Runs on a single server (local executor) with Apptainer; every step pinned to a container image digest.

Raw FASTQ input (single-cell and bulk) is planned for v2.

## Acknowledgements

Pipeline infrastructure is adapted from [scPolASeq](https://github.com/martings/scPolASeq) by Martín E. García Solá,
with permission. See [`NOTICE`](NOTICE), the [attribution policy](docs/attribution.md) for copied files, and
the [decision log](docs/decisions.md) (ADR-0001).

## License

MIT. See `LICENSE`.
