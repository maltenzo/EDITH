/*
 * BUILD_REFERENCE: turn the single-cell atlas into a deconv Reference on disk (docs/contracts.md).
 *
 * The atlas can take many GB: it is staged as a link, and only the summary is published.
 */

include { shellQuote } from '../functions'

process BUILD_REFERENCE {
    label 'process_high_memory'
    publishDir "${params.outdir}/reference", mode: params.publish_dir_mode, pattern: 'reference_summary.tsv'

    input:
    path atlas, stageAs: 'atlas/*'                 // single-cell atlas (.h5ad)
    val options                                    // map: cell_type_key, sample_key, counts_layer (null: .X), allow_non_integer, min_cells, cells_per_type, cpm_over, seed
    path groups, stageAs: 'groups/*'               // table cell_type, group; [] if none
    path exclude_genes, stageAs: 'exclude_genes/*' // table with a gene column; [] if none

    output:
    path 'reference', emit: reference
    path 'reference_summary.tsv', emit: summary
    path 'versions.yml', emit: versions

    script:
    def allow_arg = options.allow_non_integer ? '--allow-non-integer' : ''
    def groups_arg = groups ? "--groups ${groups}" : ''
    def exclude_arg = exclude_genes ? "--exclude-genes ${exclude_genes}" : ''
    // `--option=value`, so that a name starting with a dash is not taken for an option
    """
    deconv build-reference \\
        --atlas ${atlas} \\
        --cell-type-key=${shellQuote(options.cell_type_key)} \\
        --sample-key=${shellQuote(options.sample_key)} \\
        --layer=${shellQuote(options.counts_layer ?: 'X')} \\
        --min-cells ${options.min_cells} \\
        --cells-per-type ${options.cells_per_type} \\
        --cpm-over ${options.cpm_over} \\
        --seed ${options.seed} \\
        ${allow_arg} ${groups_arg} ${exclude_arg} \\
        --out reference/ \\
        --summary reference_summary.tsv

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        deconv: \$(deconv --version | sed 's/^deconv //')
        python: \$(python --version | sed 's/^Python //')
    END_VERSIONS
    """

    stub:
    def metadata = groovy.json.JsonOutput.toJson([
        format_version: 1,
        has_cells: false,
        has_metacells: false,
        n_samples: 2,
        samples: ['stub_1', 'stub_2'],
        cell_types: ['stub_a', 'stub_b'],
    ])
    """
    mkdir reference
    printf '%s\\n' ${shellQuote(metadata)} > reference/metadata.json
    printf 'cell_type\\tn_cells\\tn_samples\\trna_fraction\\tkept\\n' > reference_summary.tsv

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        deconv: stub
        python: stub
    END_VERSIONS
    """
}
