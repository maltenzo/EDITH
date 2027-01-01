#!/usr/bin/env nextflow
// Adapted from scPolASeq (https://github.com/martings/scPolASeq), used with permission; see NOTICE.
// Source:  https://github.com/martings/scPolASeq
// Path:    main.nf
// Commit:  8766bd5
// Changes: only the entry workflow and completion summary kept; nf-schema help, parameter and samplesheet validation added

/*
 * EDITH: Expression Deconvolution Into Tissue Heterogeneity
 * https://github.com/maltenzo/EDITH
 */

include { paramsHelp ; validateParameters ; paramsSummaryLog ; samplesheetToList } from 'plugin/nf-schema'
include { EDITH              } from './workflows/edith'

workflow {

    main:
    if (params.help || params.help_full) {
        log.info(
            paramsHelp(
                parameter: params.help.toString() in ['true', 'false'] ? null : params.help,
                fullHelp: params.help_full as Boolean,
                showHidden: params.show_hidden as Boolean,
                beforeText: "EDITH ${workflow.manifest.version}\n",
            )
        )
        exit(0)
    }

    if (params.validate_params) {
        validateParameters()
    }
    log.info(paramsSummaryLog())

    ch_samplesheet = channel.fromList(samplesheetToList(params.input, "${projectDir}/assets/schema_input.json"))
    platform_annotations = params.platform_annotations
        ? samplesheetToList(params.platform_annotations, "${projectDir}/assets/schema_platform_annotations.json")
        : []
    keys = [
        cell_type_key: params.cell_type_key,
        sample_key: params.sample_key,
        counts_layer: params.counts_layer == 'X' ? null : params.counts_layer,
        latent_key: params.latent_key,
        maturity_key: params.maturity_key,
        allow_non_integer: params.allow_non_integer,
    ]
    reference_options = [
        min_cells: params.min_cells,
        cells_per_type: params.cells_per_type,
        cpm_over: params.cpm_over,
        seed: params.seed,
    ]

    EDITH(
        ch_samplesheet,
        file(params.reference, checkIfExists: true),
        keys,
        reference_options,
        params.groups ? file(params.groups, checkIfExists: true) : [],
        params.exclude_genes ? file(params.exclude_genes, checkIfExists: true) : [],
        platform_annotations,
        params.min_overlap,
    )

    onComplete:
    log.info(
        """
    ========================================
     EDITH ${workflow.manifest.version} complete
    ========================================
     Status   : ${workflow.success ? 'OK' : 'FAILED'}
     Duration : ${workflow.duration}
     Results  : ${params.outdir}
     Work dir : ${workflow.workDir}
    ========================================
    """.stripIndent()
    )

    onError:
    log.error("Pipeline failed; see the error above. Work dir: ${workflow.workDir}")
}
