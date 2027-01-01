# Changelog

All notable changes to EDITH are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [SemVer](https://semver.org).

## [Unreleased]

### Added

- Repository skeleton (#4): `main.nf`, `workflows/edith.nf`, `subworkflows/local/`,
  `modules/local/`.
- `nextflow.config` with `manifest` (requires Nextflow `>=26.10.9`) and the `nf-schema@3.1.0` plugin.
- Parameters `input`, `reference`, `outdir`, `publish_dir_mode`, `help`, `help_full`, `show_hidden`,
  `validate_params`, described in `nextflow_schema.json`; `--help` prints them.
- Samplesheet schema `assets/schema_input.json` (`bulk_id`, `counts`, `platform`, `gene_id_type`,
  `benchmark_kind`, `truth`), validated when the samplesheet is read.
- Profiles `test` (tiny inputs in `tests/data/`), `apptainer` and `deepthought` (local executor); default
  resource labels with retry on exit codes 130–145 in `conf/base.config`.
- `CHANGELOG.md`, `.editorconfig`, issue and pull request templates.
- CI on GitHub Actions (#5): `nextflow lint`, configuration of every profile, stub runs (`test`,
  `test,deepthought`), `--help` and nf-test, with Nextflow 26.10.9 and nf-test 0.9.5 pinned by checksum.
- deepthought profile (#3): caps of 12 CPUs / 96 GB (`executor` and `process.resourceLimits`), per-user
  `workDir` on `/scratch` (`NXF_WORK` overrides it), the shared `bioinfo` SIF cache; setup and cleanup in
  `docs/deepthought.md`.
- The `deconv` 0.2.0 image (#11), `ghcr.io/maltenzo/deconv`, pinned by digest in `conf/base.config` as the default
  container of every process.
- nf-test pipeline tests (`tests/main.nf.test`): the stub run succeeds, and an invalid samplesheet
  is rejected with the expected messages.
- `VALIDATE_INPUTS` (#12): runs `deconv validate` on the samplesheet, the files it lists and the atlas, and publishes
  `samplesheet.validated.csv` and `input_manifest.json` to `pipeline_info/`. Nothing else starts before it passes,
  and its warnings are printed in the run's log.
- Parameters `cell_type_key` and `sample_key` (required), `counts_layer`, `latent_key`, `maturity_key`,
  `allow_non_integer`, `min_cells`, `groups` and `platform_annotations` (table checked against
  `assets/schema_platform_annotations.json`).
- Profile `docker`.
- nf-test for the module, the workflow and a real pipeline run on a synthetic atlas made by the tests;
  `EDITH_TEST_ENGINE` names the container engine, and CI runs them with Docker.
- `BUILD_REFERENCE` (#13): runs `deconv build-reference` on the atlas once the input checks pass, and publishes
  `reference/reference_summary.tsv`. The built reference is not published.
- Parameters `exclude_genes`, `cells_per_type`, `cpm_over` and `seed`.
- Resource label `process_high_memory` (1 CPU, 16 GB) for steps that load the whole atlas.
- `PREPARE_BULK` (#14): runs `deconv prepare-bulk` on each bulk, with the probe-to-gene table of its platform if there is
  one and its `gene_id_type` is `probe` or empty, and publishes `bulk/<bulk_id>.overlap.tsv`. Its warnings are printed unless the input checks already gave them.
- Parameter `min_overlap`: the run stops if a bulk has a smaller fraction of the reference's genes.
