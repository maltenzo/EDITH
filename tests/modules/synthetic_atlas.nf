/*
 * Test helper: a synthetic single-cell atlas made with deconv's own generator, in the pipeline's image.
 *
 *     nextflow run tests/modules/synthetic_atlas.nf -c nextflow.config -profile <docker|apptainer> --outdir <dir>
 *
 * writes <dir>/atlas.h5ad: 12 root cell types x 300 cells, samples m1-m3, 600 genes, counts in layers['counts'] and .X.
 */

process SYNTHETIC_ATLAS {
    label 'process_single'
    publishDir params.outdir, mode: 'copy'

    output:
    path 'atlas.h5ad', emit: atlas

    script:
    """
    python -c "from deconv import synthetic; synthetic.atlas().write_h5ad('atlas.h5ad')"
    """

    stub:
    """
    touch atlas.h5ad
    """
}

workflow {
    SYNTHETIC_ATLAS()
}
