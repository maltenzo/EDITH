# Decision log

This file records the decisions that shape EDITH, in the style of Architecture Decision Records (ADRs).

## Format

One entry per decision, newest at the bottom. Each entry has:

- **ID** — `ADR-NNNN`, sequential, never reused.
- **Date** — when the decision was taken (YYYY-MM-DD).
- **Status** — `proposed`, `accepted`, `superseded by ADR-NNNN` or `deprecated`.
- **Context** — the situation and the forces at play.
- **Decision** — what we decided, stated plainly.
- **Consequences** — what follows from it, good and bad, and anything left open.

Entries are not rewritten once accepted. To change a decision, add a new entry and mark the old one as
`superseded by ADR-NNNN`. To add an entry, copy this template:

```markdown
## ADR-NNNN: Title

- **Date:** YYYY-MM-DD
- **Status:** proposed
- **Issue:** #N

### Context

### Decision

### Consequences
```

---

## ADR-0001: Reusing code from scPolASeq

- **Date:** 2026-12-30
- **Status:** accepted
- **Issue:** #1

### Context

[scPolASeq](https://github.com/martings/scPolASeq), a Nextflow pipeline by Martín E. García Solá (@martings),
already has infrastructure EDITH needs: input validation with nf-schema, provenance manifests, profiles for
deepthought and Apptainer, container build scripts and CI (see the table in [ROADMAP.md](ROADMAP.md)).

On 2026-12-30 its author invited maltenzo as a collaborator to the scPolASeq repository and gave permission to
copy whatever code EDITH needs from it. scPolASeq has no license file, so without a written record the terms of
reuse would not be visible to anyone reading EDITH. EDITH is released under the MIT License.

### Decision

- EDITH copies and adapts code from scPolASeq with its author's permission. The reference commit is `8766bd5`
  (`8766bd53bfba69bfc7ca34d59f2f9e9aa8ae4a2b`); copying from a later commit means recording that commit in the
  header of the affected files.
- The `NOTICE` file at the repository root credits scPolASeq and its author, records the permission and its
  date, and states that scPolASeq had no license at that time.
- Every copied or adapted file carries a provenance header with the source repository, source path, source
  commit and a one-line summary of changes. Files that cannot hold comments (e.g. JSON) are listed in a table
  instead. The exact format and the rules for keeping it up to date are in [attribution.md](attribution.md).
- Copied code is distributed as part of EDITH under the MIT License.

### Consequences

- Anyone reading a file can tell where it came from and how far it has drifted from the original.
- Headers must be maintained: substantial edits update the "changes" line, and a file rewritten from scratch
  loses its header. Reviewers check this in PRs that touch copied files.
- The permission is informal (given directly by the author, not through a license). **Open suggestion:** ask
  the scPolASeq author to add a license (e.g. MIT) to scPolASeq so the terms are explicit for everyone. If that
  happens, update `NOTICE` and this entry's context with the license and the date.
