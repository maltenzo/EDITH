/*
 * VALIDATE_INPUTS: check every input before any heavy work (docs/contracts.md).
 *
 * `deconv validate` opens the files listed in the samplesheet by path. They are also declared as inputs (`files`),
 * which is what mounts them in the container and makes `-resume` notice when one of them changes.
 */

// A word of a bash command, quoted so that no character in it is special.
def shellQuote(value) {
    "'" + value.toString().replace("'", "'\\''") + "'"
}

// A bash command that writes `rows` (maps) as a CSV file with these columns. It is a single line, so that the
// values never affect how Nextflow strips the indentation of the script.
def writeCsv(rows, columns, name) {
    def lines = [columns.join(',')] + rows.collect { row ->
        columns.collect { column -> '"' + (row[column] ?: '').toString().replace('"', '""') + '"' }.join(',')
    }
    "printf '%s\\n' ${lines.collect { line -> shellQuote(line) }.join(' ')} > ${name}"
}

process VALIDATE_INPUTS {
    label 'process_single'
    publishDir "${params.outdir}/pipeline_info", mode: params.publish_dir_mode, pattern: '{samplesheet.validated.csv,input_manifest.json}'

    input:
    val samplesheet                          // list of maps with the samplesheet columns; absolute, symlink-free paths
    path files, stageAs: 'files/?/*'         // every file named in samplesheet and platform_annotations
    path reference, stageAs: 'atlas/*'       // single-cell atlas (.h5ad)
    val keys                                 // map: cell_type_key, sample_key, counts_layer (null: .X), latent_key, maturity_key, allow_non_integer
    path groups, stageAs: 'groups/*'         // table cell_type, group; [] if none
    val platform_annotations                 // list of maps: platform, annotation (absolute, symlink-free path); [] if none
    val min_cells

    output:
    path 'samplesheet.validated.csv', emit: samplesheet
    path 'input_manifest.json', emit: manifest
    path '.command.err', emit: log
    path 'versions.yml', emit: versions

    script:
    def columns = ['bulk_id', 'counts', 'platform', 'gene_id_type', 'benchmark_kind', 'truth']
    def keys_json = groovy.json.JsonOutput.toJson(keys.findAll { key, value -> key == 'counts_layer' || value != null })
    def write_annotations = platform_annotations ? writeCsv(platform_annotations, ['platform', 'annotation'], 'platform_annotations.csv') : ''
    def annotations_arg = platform_annotations ? '--platform-annotations platform_annotations.csv' : ''
    def groups_arg = groups ? "--groups ${groups}" : ''
    """
    ${writeCsv(samplesheet, columns, 'samplesheet.csv')}
    ${write_annotations}
    printf '%s\\n' ${shellQuote(keys_json)} > keys.json

    deconv validate \\
        --samplesheet samplesheet.csv \\
        --reference ${reference} \\
        --keys keys.json \\
        ${groups_arg} ${annotations_arg} \\
        --min-cells ${min_cells} \\
        --out samplesheet.validated.csv \\
        --manifest input_manifest.json

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        deconv: \$(deconv --version | sed 's/^deconv //')
        python: \$(python --version | sed 's/^Python //')
    END_VERSIONS
    """

    stub:
    def columns = ['bulk_id', 'counts', 'platform', 'gene_id_type', 'benchmark_kind', 'truth']
    def manifest = groovy.json.JsonOutput.toJson([bulks: samplesheet.collectEntries { row -> [row.bulk_id, [n_samples: 2]] }])
    """
    ${writeCsv(samplesheet, columns, 'samplesheet.validated.csv')}
    printf '%s\\n' ${shellQuote(manifest)} > input_manifest.json

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        deconv: stub
        python: stub
    END_VERSIONS
    """
}
