# Attribution of copied code

EDITH reuses code from [scPolASeq](https://github.com/martings/scPolASeq) (Martín E. García Solá, @martings),
with its author's permission. The decision is recorded in [decisions.md](decisions.md) (ADR-0001) and the credit
in [`NOTICE`](../NOTICE). This page defines how each copied file records its provenance.

## Header fields

Every file copied or adapted from scPolASeq starts with a header that has these fields:

| Field | Content |
|---|---|
| `Source` | Repository URL: `https://github.com/martings/scPolASeq` |
| `Path` | Path of the original file in scPolASeq |
| `Commit` | Short hash of the scPolASeq commit it was copied from (currently `8766bd5`) |
| `Changes` | One line summarising what was changed, or `unchanged` |

The header goes at the very top of the file, after a shebang line (`#!...`) if there is one. It uses the file's
own comment syntax.

## Templates

**Nextflow / Groovy** (`.nf`, `.config`, `.groovy`):

```groovy
// Adapted from scPolASeq (https://github.com/martings/scPolASeq), used with permission; see NOTICE.
// Source:  https://github.com/martings/scPolASeq
// Path:    <path/in/scPolASeq>
// Commit:  8766bd5
// Changes: <one-line summary, or "unchanged">
```

**Python** (`.py`), **shell** (`.sh`) and **R** (`.R`) — all use `#`:

```python
# Adapted from scPolASeq (https://github.com/martings/scPolASeq), used with permission; see NOTICE.
# Source:  https://github.com/martings/scPolASeq
# Path:    <path/in/scPolASeq>
# Commit:  8766bd5
# Changes: <one-line summary, or "unchanged">
```

For shell scripts, keep `#!/usr/bin/env bash` (or the original shebang) as the first line and put the header
right after it. The same applies to Python or R scripts with a shebang.

YAML files (e.g. `.github/workflows/*.yml`) also use `#` and follow the same template.

## Files that cannot hold comments

JSON files (e.g. `nextflow_schema.json`, `assets/schema_input.json`) cannot hold comments. Record them in this
table instead, with the same fields:

| File in EDITH | Path in scPolASeq | Commit | Changes |
|---|---|---|---|
| `nextflow_schema.json` | `nextflow_schema.json` | `8766bd5` | kept the `input_output_options` group layout; rewritten for EDITH params (`input`, `reference`, `outdir`, help/validation options) and moved to JSON Schema draft 2020-12 (`$defs`) as nf-schema 2+ requires |

## Example

Illustrative: `conf/base.config` copied from scPolASeq with its resource limits changed:

```groovy
// Adapted from scPolASeq (https://github.com/martings/scPolASeq), used with permission; see NOTICE.
// Source:  https://github.com/martings/scPolASeq
// Path:    conf/base.config
// Commit:  8766bd5
// Changes: lowered process_high memory/cpus to fit deepthought; dropped APA-specific labels

process {
    ...
}
```

## Rules

1. **Copying a file:** add the header (or a table row for files without comments) in the same commit that adds
   the file. Use `Changes: unchanged` if it is copied verbatim.
2. **Changing a copied file substantially** (new behaviour, not just formatting or renames): update its
   `Changes` line so it still summarises how the file differs from the original.
3. **Rewriting a file from scratch** (no scPolASeq code left): remove the header (or the table row).
4. **Copying from a newer scPolASeq commit:** update `Commit` in that file's header.
5. Reviewers check headers in every PR that adds or touches copied files.
