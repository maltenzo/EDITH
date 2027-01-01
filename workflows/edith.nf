/*
 * EDITH main workflow.
 *
 * Processes are added as their modules land (see docs/ROADMAP.md, M2).
 * Target DAG: VALIDATE_INPUTS -> BUILD_REFERENCE -> PREPARE_BULK -> DECONVOLVE -> EVALUATE -> REPORT.
 */

include { VALIDATE_INPUTS } from '../modules/local/validate_inputs/main'
include { BUILD_REFERENCE } from '../modules/local/build_reference/main'
include { PREPARE_BULK } from '../modules/local/prepare_bulk/main'

// The path of a file named inside a table, without symlinks: the one that exists in the container too, where only
// the declared inputs are mounted.
def realPath(path) {
    if (path.toUri().scheme != 'file') {
        error("${path.toUriString()}: the files listed in a table must be local; download it first")
    }
    path.toRealPath()
}

// The warnings of deconv in a task's stderr. Nextflow does not show the output of a task that succeeds.
def deconvWarnings(err) {
    err.readLines()
        .findAll { line -> line.contains('UserWarning: ') }
        .collect { line -> line.replaceFirst(/^.*?UserWarning: /, '') }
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
    min_overlap          // number: fraction of the reference's genes that each bulk must have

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

    // For example, a bulk that looks log-transformed
    ch_warnings = VALIDATE_INPUTS.out.log.map { err -> deconvWarnings(err) }
    ch_warnings.subscribe { warnings -> warnings.each { warning -> log.warn(warning) } }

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

    gene_maps = annotations.collectEntries { row -> [row.platform, row.annotation] }
    PREPARE_BULK(
        // A bulk that declares other IDs than probes was mapped already
        ch_bulks.map { meta, counts, _truth ->
            [meta, counts, meta.gene_id_type in [null, 'probe'] ? gene_maps[meta.platform] ?: [] : []]
        },
        BUILD_REFERENCE.out.reference,
        min_overlap,
    )

    // prepare-bulk checks the values again, only over the genes shared with the reference. It can find what the first
    // check could not (a row outside the reference hid it), but usually repeats it: then it is not shown twice.
    PREPARE_BULK.out.log
        .join(ch_bulks)
        .combine(ch_warnings.map { warnings -> [warnings] })
        .subscribe { meta, err, counts, _truth, shown ->
            if (!shown.any { warning -> warning.startsWith("${counts}: ") }) {
                deconvWarnings(err).each { warning -> log.warn("bulk '${meta.id}', in the genes it shares with the reference: ${warning}") }
            }
        }

    emit:
    bulks     = PREPARE_BULK.out.bulk // channel: [ meta, parquet ] per bulk, with the reference's gene IDs
    truths    = ch_bulks.filter { _meta, _counts, truth -> truth }.map { meta, _counts, truth -> [meta, truth] } // channel: [ meta, truth ] per bulk with a benchmark
    atlas     = ch_atlas // value channel: the atlas, once the checks passed
    reference = BUILD_REFERENCE.out.reference // value channel: the built reference (directory)
    versions  = VALIDATE_INPUTS.out.versions.mix(BUILD_REFERENCE.out.versions, PREPARE_BULK.out.versions.first())
}
