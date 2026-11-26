"""Etats de surface NeL conserves lors de la conversion en glTF.

Les noms et bits viennent de nel/include/nel/3d/material.h (Ryzom Core).
Le canal alpha d'une texture n'implique pas que son materiau soit transparent.
"""


def appliquer_surface_nel(materiau):
    source = materiau['extras']['nel_materiau']
    flags = int(source['_Flags'])
    materiau['doubleSided'] = bool(flags & 0x100)
    if source.get('_ShaderType') == 'Specular':
        # NeL : RGB0 + alpha0 * texture1. L'alpha0 module le reflet,
        # ce n'est pas une opacite glTF. Le shader a deux passes et sa
        # cubemap ne sont pas portes ici : afficher la diffuse opaque.
        materiau['alphaMode'] = 'OPAQUE'
        materiau.pop('alphaCutoff', None)
        materiau['extras']['nel_rendu'] = {
            'mode': 'diffuse opaque provisoire',
            'alpha_source': 'intensite du reflet, pas opacite',
            'reste_a_porter': 'shader Specular NeL et texture de reflet du slot 1',
        }
    elif flags & 0x200:  # IDRV_MAT_ALPHA_TEST
        materiau['alphaMode'] = 'MASK'
        materiau['alphaCutoff'] = float(source.get('_AlphaTestThreshold', 0.5))
    else:
        materiau['alphaMode'] = 'BLEND' if flags & 0x80 else 'OPAQUE'
        materiau.pop('alphaCutoff', None)
