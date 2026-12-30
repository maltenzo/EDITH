# Test data

Tiny synthetic inputs for `-profile test`. No real data.

| File | What it is |
|---|---|
| `samplesheet.csv` | Valid samplesheet with two bulk datasets; paths use `${params.test_data_dir}`, set by `conf/test.config`. |
| `samplesheet_invalid.csv` | Samplesheet that must fail validation (bad ID, missing file, unknown `benchmark_kind`, missing `truth`, duplicate ID). |
| `bulk_a.tsv`, `bulk_b.tsv` | Genes × samples count tables (3 genes, 2 samples). |
| `truth_b.tsv` | Known fractions for `bulk_b` (`benchmark_kind = truth`). |
| `stub_reference.h5ad` | **Empty placeholder**, only so `--reference` passes the existence check in stub runs. It is not a valid AnnData file; it will be replaced by a synthetic atlas from `deconv.synthetic`. |

Check that a bad samplesheet fails:

```bash
nextflow run . -profile test -stub-run --input tests/data/samplesheet_invalid.csv
```
