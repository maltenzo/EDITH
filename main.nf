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
    reference = file(params.reference, checkIfExists: true)

    EDITH(ch_samplesheet, reference)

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
