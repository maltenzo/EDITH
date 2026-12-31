# Changelog

All notable changes to EDITH are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [SemVer](https://semver.org).

## [Unreleased]

### Added

- Repository skeleton (#4): `main.nf`, `workflows/edith.nf` (empty workflow), `subworkflows/local/`,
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
- nf-test pipeline tests (`tests/main.nf.test`): the stub run succeeds with no tasks, and an invalid
  samplesheet is rejected with the expected messages.
