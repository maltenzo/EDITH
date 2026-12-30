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
