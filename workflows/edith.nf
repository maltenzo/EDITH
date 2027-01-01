/*
 * EDITH main workflow.
 *
 * Processes are added as their modules land (see docs/ROADMAP.md, M2).
 * Target DAG: VALIDATE_INPUTS -> BUILD_REFERENCE -> PREPARE_BULK -> DECONVOLVE -> EVALUATE -> REPORT.
 */

include { VALIDATE_INPUTS } from '../modules/local/validate_inputs/main'
include { BUILD_REFERENCE } from '../modules/local/build_reference/main'

// The path of a file named inside a table, without symlinks: the one that exists in the container too, where only
// the declared inputs are mounted.
def realPath(path) {
    if (path.toUri().scheme != 'file') {
        error("${path.toUriString()}: the files listed in a table must be local; download it first")
    }
    path.toRealPath()
}

workflow EDITH {
    take:
    ch_samplesheet       // channel: [ meta, counts, truth ] per samplesheet row (assets/schema_input.json)
    atlas_file           // path: single-cell reference atlas (.h5ad); not `atlas`, which the emit of that name would overwrite
    keys                 // map: cell_type_key, sample_key, counts_layer (null: .X), latent_key, maturity_key, allow_non_integer
    reference_options    // map: min_cells, cells_per_type, cpm_over, seed
    groups               // path: table cell_type, group; [] if none
    exclude_genes        // path: table with a gene column; [] if none
    platform_annotations // list: [ platform, annotation ] per row (assets/schema_platform_annotations.json); [] if none

    main:
    annotated_platforms = platform_annotations.collect { platform, _annotation -> platform }

    // One element with every row: the files are checked in one task
    ch_rows = ch_samplesheet
        .map { meta, counts, truth ->
            // Probably a mistyped platform. Only a warning: the atlas could use probe IDs too
            if (meta.gene_id_type == 'probe' && !(meta.platform in annotated_platforms)) {
                log.warn("bulk '${meta.id}' has probe IDs, but its platform (${meta.platform ?: 'none'}) is not in --platform_annotations: its probes will not be mapped to genes")
            }
            [
                bulk_id: meta.id,
                counts: realPath(counts),
                platform: meta.platform,
                gene_id_type: meta.gene_id_type,
                benchmark_kind: meta.benchmark_kind,
                truth: truth ? realPath(truth) : null,
            ]
        }
        .toList()
    annotations = platform_annotations.collect { platform, annotation -> [platform: platform, annotation: realPath(annotation)] }

    VALIDATE_INPUTS(
        ch_rows,
        ch_rows.map { rows -> (rows.collectMany { row -> [row.counts, row.truth] } + annotations*.annotation).findAll().unique() },
        atlas_file,
        keys,
        groups,
        annotations,
        reference_options.min_cells,
    )

    // deconv's warnings (e.g. a bulk that looks log-transformed) would otherwise stay in the work directory
    VALIDATE_INPUTS.out.log.subscribe { err ->
        err.readLines()
            .findAll { line -> line.contains('UserWarning: ') }
            .each { line -> log.warn(line.replaceFirst(/^.*?UserWarning: /, '')) }
    }

    // Later processes take the bulks and the atlas from these two channels, so none starts before the checks pass
    ch_bulks = VALIDATE_INPUTS.out.samplesheet
        .splitCsv(header: true, quote: '"')
        .map { row ->
            def meta = [
                id: row.bulk_id,
                platform: row.platform ?: null,
                gene_id_type: row.gene_id_type ?: null,
                benchmark_kind: row.benchmark_kind ?: null,
                simulated: false,
            ]
            [meta, file(row.counts), row.truth ? file(row.truth) : []]
        }
    ch_atlas = VALIDATE_INPUTS.out.manifest.map { _manifest -> atlas_file }

    // Only the keys it uses: a change in the others must not rebuild the reference on -resume
    BUILD_REFERENCE(
        ch_atlas,
        keys.subMap(['cell_type_key', 'sample_key', 'counts_layer', 'allow_non_integer']) + reference_options,
        groups,
        exclude_genes,
    )

    emit:
    bulks     = ch_bulks // channel: [ meta, counts, truth ] per bulk; truth is [] if none
    atlas     = ch_atlas // value channel: the atlas, once the checks passed
    reference = BUILD_REFERENCE.out.reference // value channel: the built reference (directory)
    versions  = VALIDATE_INPUTS.out.versions.mix(BUILD_REFERENCE.out.versions)
}
