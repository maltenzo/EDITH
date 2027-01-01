/*
 * Test helpers for BUILD_REFERENCE, in the pipeline's image: an atlas where every option changes the result, and the
 * comparison of a built reference with Reference.from_anndata.
 */

process UNUSUAL_ATLAS {
    label 'process_single'

    input:
    path atlas, stageAs: 'input.h5ad' // from SYNTHETIC_ATLAS

    output:
    path 'atlas.h5ad', emit: atlas
    path 'groups/table.tsv', emit: groups
    path 'exclude/table.tsv', emit: exclude_genes // the same file name as groups

    script:
    """
    #!/usr/bin/env python
    from pathlib import Path

    import anndata
    import numpy as np

    adata = anndata.read_h5ad('input.h5ad')

    # Cortex has fewer cells than any min_cells used; Endodermis has more than the test's, fewer than the default
    cell_type = adata.obs['cell_type'].astype(str).to_numpy()
    rank = adata.obs.groupby('cell_type', observed=True).cumcount().to_numpy()
    adata = adata[~((cell_type == 'Cortex') & (rank >= 100) | (cell_type == 'Endodermis') & (rank >= 180))].copy()
    adata.obs = adata.obs.rename(columns={'cell_type': '''the "cell" type's \$HOME''', 'sample': '-sample id'})

    # Counts that look log-normalised, in a layer that is neither the default one nor .X
    ambient = adata.layers['counts'].copy()
    ambient.data = np.minimum(ambient.data, 29) + np.float32(0.5)
    adata.layers['ambient "corrected" counts'] = ambient
    adata.X = adata.X * 2
    adata.write_h5ad('atlas.h5ad')

    def table(path, rows):
        Path(path).parent.mkdir()
        with open(path, 'w') as f:
            for row in rows:
                print(*row, sep=chr(9), file=f)

    table('groups/table.tsv', [('cell_type', 'group'), ('Cortex', 'ground tissue'), ('Endodermis', 'ground tissue')])
    table('exclude/table.tsv', [('gene',), (adata.var_names[3],), (adata.var_names[7],)])
    """

    stub:
    """
    mkdir groups exclude
    touch atlas.h5ad groups/table.tsv exclude/table.tsv
    """
}

// Fails, naming what differs, unless `reference` is exactly what Reference.from_anndata gives with the same options
process COMPARE_REFERENCE {
    label 'process_single'

    input:
    path reference, stageAs: 'reference'
    path atlas, stageAs: 'atlas.h5ad'
    val options // as in BUILD_REFERENCE
    path groups, stageAs: 'groups/*'
    path exclude_genes, stageAs: 'exclude_genes/*'

    output:
    path 'compared.txt', emit: compared // what was compared, one name per line

    script:
    """
    #!/usr/bin/env python
    import json
    import sys

    import anndata
    import numpy as np
    import pandas as pd
    from deconv.reference import Reference

    options = json.loads(r'''${groovy.json.JsonOutput.toJson(options)}''')
    groups, exclude_genes = '${groups}', '${exclude_genes}'
    n_cells = options['cells_per_type']
    expected = Reference.from_anndata(
        anndata.read_h5ad('atlas.h5ad'),
        options['cell_type_key'],
        options['sample_key'],
        layer=options['counts_layer'],
        keep_cells=n_cells > 0,
        min_cells=options['min_cells'],
        cpm_over=options['cpm_over'],
        groups=pd.read_csv(groups, sep=chr(9)).set_index('cell_type')['group'].to_dict() if groups else None,
        exclude=set(pd.read_csv(exclude_genes, sep=chr(9))['gene']) if exclude_genes else set(),
    )
    if n_cells:
        expected = expected.replace(cells=expected.cells.subsample(n_cells, options['seed']))

    def contents(ref):
        out = {
            'by_sample labels': list(ref.by_sample.index),
            'by_sample genes': list(ref.by_sample.columns),
            'by_sample values': ref.by_sample.to_numpy(),
            'n_cells': ref.n_cells.to_numpy(),
            'umis labels': list(ref._umis.index),
            'umis values': ref._umis.to_numpy(),
            'samples': list(ref.samples),
            'cell_types': list(ref.cell_types),
            'min_cells': ref.min_cells,
            'exclude': ref.exclude,
            'groups': ref.groups,
            'cpm_over': ref.cpm_over,
            'has cells': ref.cells is not None,
        }
        if ref.cells is not None:
            out |= {
                'cells genes': list(ref.cells.genes),
                'cells cell_type': list(ref.cells.cell_type),
                'cells sample': list(ref.cells.sample),
                'cells X': ref.cells.X.toarray(),
            }
        return out

    def same(a, b):
        return np.array_equal(a, b) if isinstance(a, np.ndarray) else a == b

    found, expected = contents(Reference.load('reference')), contents(expected)
    different = [k for k in expected.keys() | found.keys() if k not in found or k not in expected or not same(found[k], expected[k])]
    if different:
        sys.exit(f"the reference differs from Reference.from_anndata in: {', '.join(sorted(different))}")
    with open('compared.txt', 'w') as f:
        print(*expected, sep=chr(10), file=f)
    """
}
