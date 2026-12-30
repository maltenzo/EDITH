/*
 * EDITH main workflow.
 *
 * Empty for now: processes are added as their modules land (see docs/ROADMAP.md, M2).
 * Target DAG: VALIDATE_INPUTS -> BUILD_REFERENCE -> PREPARE_BULK -> DECONVOLVE -> EVALUATE -> REPORT.
 */

workflow EDITH {
    take:
    ch_samplesheet // channel: [ meta, counts, truth ] per samplesheet row (assets/schema_input.json)
    reference      // path: single-cell reference atlas (.h5ad)

    main:
    ch_samplesheet
        .map { meta, _counts, _truth -> meta.id }
        .collect()
        .subscribe { ids -> log.info("EDITH: ${ids.size()} bulk dataset(s) in the samplesheet (${ids.join(', ')}); reference ${reference.name}. No processes yet.") }

    ch_versions = channel.empty()

    emit:
    versions = ch_versions
}
