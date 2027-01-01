# Test data

Tiny synthetic inputs for `-profile test`. No real data.

| File | What it is |
|---|---|
| `samplesheet.csv` | Valid samplesheet with two bulk datasets; paths use `${params.test_data_dir}`, set by `conf/test.config`. |
| `samplesheet_invalid.csv` | Samplesheet that must fail validation (bad ID, missing file, unknown `benchmark_kind`, missing `truth`, duplicate ID). |
| `annotations_invalid.csv` | Platform annotations table that lists a missing file. |
| `bulk_a.tsv`, `bulk_b.tsv` | Count tables with the 600 genes of the synthetic atlas and 2 samples. Poisson counts, 100,000 per sample on average, of mixtures of the profiles of `deconv.synthetic.reference()`: `bulk_b` in the proportions of `truth_b.tsv`; `bulk_a` with the 12 cell types in equal parts (S1) and half Trichoblast, half Phloem (S2). |
| `truth_b.tsv` | Known fractions for `bulk_b` (`benchmark_kind = truth`), with cell types of the synthetic atlas. |
| `truth_typo.tsv` | The same with a misspelt cell type, which must fail. |
| `prepare_bulk/` | An RNA-seq table, a microarray table and its probe-to-gene table, small enough to work out the results by hand. |
| `stub_reference.h5ad` | **Empty placeholder**, only so `--reference` passes the existence check in stub runs. It is not a valid AnnData file. |

Check that a bad samplesheet fails:

```bash
nextflow run . -profile test -stub-run --input tests/data/samplesheet_invalid.csv
```

Real runs need a real atlas. The tests make a synthetic one; to make it by hand (or with `docker`):

```bash
nextflow run tests/modules/synthetic_atlas.nf -c nextflow.config -profile apptainer --outdir synthetic
nextflow run . -profile test,apptainer --reference synthetic/atlas.h5ad
```
