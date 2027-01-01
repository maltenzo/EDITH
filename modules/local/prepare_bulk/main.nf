/*
 * PREPARE_BULK: bring a bulk table to the reference's gene IDs (docs/contracts.md).
 */

process PREPARE_BULK {
    tag "${meta.id}"
    label 'process_single'
    publishDir "${params.outdir}/bulk", mode: params.publish_dir_mode, pattern: '*.overlap.tsv'

    input:
    // counts: genes or probes x samples, linear values; gene_map: table probe, gene of the bulk's platform, [] if none
    tuple val(meta), path(counts, stageAs: 'counts/*'), path(gene_map, stageAs: 'gene_map/*')
    path reference, stageAs: 'reference' // from BUILD_REFERENCE; only its genes are read
    val min_overlap                      // fraction of the reference's genes that must be in the bulk

    output:
    tuple val(meta), path("${meta.id}.bulk.parquet"), emit: bulk
    path "${meta.id}.overlap.tsv", emit: overlap
    tuple val(meta), path('.command.err'), emit: log
    path 'versions.yml', emit: versions

    script:
    def gene_map_arg = gene_map ? "--gene-map ${gene_map}" : ''
    // `--option=value`, since a bulk_id can start with a dash
    """
    deconv prepare-bulk \\
        --counts ${counts} \\
        --reference reference/ \\
        ${gene_map_arg} \\
        --min-overlap ${min_overlap} \\
        --out=${meta.id}.bulk.parquet \\
        --report=${meta.id}.overlap.tsv

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        deconv: \$(deconv --version | sed 's/^deconv //')
        python: \$(python --version | sed 's/^Python //')
    END_VERSIONS
    """

    stub:
    // A parquet file with no rows and the columns gene (string), stub_1 and stub_2 (float64), since a stub has no
    // Python: pyarrow.parquet.write_table(table, file, store_schema=False, compression='none'), in base64
    def empty_bulk = [
        'UEFSMRUEFQAVAEwVABUAEgAAFQQVABUATBUAFQASAAAVBBUAFQBMFQAVABIAABUEGUw1ABgGc2NoZW1hFQYAFQwlAhgEZ2VuZSUA',
        'TBwAAAAVCiUCGAZzdHViXzEAFQolAhgGc3R1Yl8yABYAGRwZPCYAHBUMGSUABhkYBGdlbmUVABYAFhwWHCYAJggpHBUEFQAVAgAA',
        'ACYAHBUKGSUABhkYBnN0dWJfMRUAFgAWHBYcJgAmJCkcFQQVABUCAAAAJgAcFQoZJQAGGRgGc3R1Yl8yFQAWABYcFhwmACZAKRwV',
        'BBUAFQIAAAAWVBYAJggWVAAoIHBhcnF1ZXQtY3BwLWFycm93IHZlcnNpb24gMjYuMC4wGTwcAAAcAAAcAAAA8gAAAFBBUjE=',
    ].join('')
    """
    printf '%s' '${empty_bulk}' | base64 -d > ${meta.id}.bulk.parquet
    printf 'bulk_id\\tn_genes_input\\tn_genes_mapped\\tn_genes_shared\\tfraction_of_reference\\tn_samples\\n' > ${meta.id}.overlap.tsv

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        deconv: stub
        python: stub
    END_VERSIONS
    """
}
