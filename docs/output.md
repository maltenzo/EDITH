# Output (draft)

> **Status: draft for review (#6).** The file formats are defined in [`contracts.md`](contracts.md). So far the
> pipeline writes only `pipeline_info/input_manifest.json`, `pipeline_info/samplesheet.validated.csv`,
> `reference/reference_summary.tsv` and `bulk/<bulk_id>.overlap.tsv`.

Everything EDITH publishes goes under `--outdir`. Intermediate files stay in the Nextflow work directory and are
not published.

```
<outdir>/
├── fractions/
│   ├── fractions.tsv                 all estimates, long: bulk_id, sample, method, cell_type, fraction
│   ├── methods_status.tsv            every (bulk × method): ok, skipped or failed, and why
│   └── <bulk_id>/
│       ├── <bulk_id>.<method>.fractions.tsv   wide: cell_type × samples
│       └── <bulk_id>.<method>.info.json       method parameters, genes used, deconv version, run time
├── evaluation/                       only if some bulk has a benchmark, or simulations are on
│   ├── metrics.tsv                   long: benchmark, kind, method, sample, metric, value
│   ├── summary.tsv                   main metric of each benchmark, methods in rows
│   └── evaluate_status.tsv           methods whose metrics failed, and benchmarks not evaluated, and why
├── reference/
│   └── reference_summary.tsv         cell types: cells, samples, RNA fraction, kept or not
├── bulk/
│   └── <bulk_id>.overlap.tsv         genes found, mapped and shared with the reference
├── benchmarks/                       only if simulations are on
│   └── <name>/benchmark.json, truth.tsv
├── plots/                            only for Arabidopsis
│   └── <bulk_id>/<method>.pdf, .png
├── report/
│   └── edith_report.html             self-contained summary of all of the above
└── pipeline_info/
    ├── input_manifest.json           the atlas and every table used, with size and SHA-256 (see below)
    ├── params.json                   every parameter, as resolved
    ├── software_versions.yml         versions of deconv, Python and R per process
    ├── containers.tsv                image and digest per process
    ├── samplesheet.validated.csv     the samplesheet with absolute paths, without symbolic links
    └── report.html, timeline.html, trace.txt, dag.html   Nextflow's own run reports
```

## What is not published, and why

- **The built `Reference`** (`reference/` with parquet tables, possibly cells and metacells). For the thesis atlas
  it is several GB, and it can be rebuilt exactly from the inputs and `params.json`. A parameter to publish it can be
  added if reuse across runs becomes common (**D8** in [`contracts.md`](contracts.md)).
- **Prepared bulks** (`<bulk_id>.bulk.parquet`). They are a deterministic function of the input table and the gene
  map.
- **Metacell weights** (`<bulk_id>.<method>.weights.parquet`). They are an internal input to `EVALUATE`.

To repeat a run you need the files listed in `pipeline_info/input_manifest.json`, together with `params.json` and
the same EDITH tag. The tag pins the image digests. Two entries of the manifest, `samplesheet` and
`platform_annotations`, are copies that the task wrote in the work directory, which is not kept. Instead of them, use
`pipeline_info/samplesheet.validated.csv` as `--input`, and your own `platform_annotations` table. The manifest does not
list the `exclude_genes` table, so keep that one too if you used it.
