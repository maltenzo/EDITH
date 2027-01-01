/*
 * Test helpers for PREPARE_BULK, in the pipeline's image: a reference small enough to check the results by hand, and
 * the prepared bulks as text, which nf-test can read.
 */

include { PREPARE_BULK } from '../../modules/local/prepare_bulk/main'

process TINY_REFERENCE {
    label 'process_single'

    output:
    path 'reference', emit: reference // genes G1 to G4

    script:
    """
    #!/usr/bin/env python
    import numpy as np
    from deconv.reference import Reference

    Reference.from_counts(np.ones((2, 4)), ['G1', 'G2', 'G3', 'G4'], ['a', 'b'], ['m1', 'm1'], min_cells=1).save('reference')
    """

    stub:
    """
    mkdir reference
    """
}

process BULK_TO_TSV {
    tag "${meta.id}"
    label 'process_single'

    input:
    tuple val(meta), path(bulk, stageAs: 'input/*')

    output:
    path "${meta.id}.tsv", emit: table

    script:
    """
    #!/usr/bin/env python
    import pandas as pd

    pd.read_parquet('${bulk}').to_csv('${meta.id}.tsv', sep=chr(9), index=False)
    """
}

workflow PREPARE_AND_READ {
    take:
    ch_bulks // channel: [ meta, counts, gene_map ]
    min_overlap

    main:
    TINY_REFERENCE()
    PREPARE_BULK(ch_bulks, TINY_REFERENCE.out.reference, min_overlap)
    BULK_TO_TSV(PREPARE_BULK.out.bulk)

    emit:
    tables   = BULK_TO_TSV.out.table
    overlap  = PREPARE_BULK.out.overlap
    versions = PREPARE_BULK.out.versions
}
