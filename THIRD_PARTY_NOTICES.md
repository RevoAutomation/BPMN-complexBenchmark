# Third-party notices

## Adapted files in this repository

These adaptations use the [camunda7-alternatives-benchmark revision `656f8f2524d6abff7459546313198d5385c4a267`](https://github.com/Marcin-Pankowski/camunda7-alternatives-benchmark/tree/656f8f2524d6abff7459546313198d5385c4a267) by Marcin Pankowski and its contributors. The source material is under [Apache License 2.0](LICENSES/Apache-2.0.txt). [LICENSE.md](LICENSE.md) describes the terms for this project's contributions.

| File in this repository | Upstream file at the pinned revision | Adaptation |
|---|---|---|
| [`benchmarks/scenario-a.bpmn`](benchmarks/scenario-a.bpmn) | [`apps/cibseven/src/main/resources/scenario-a.bpmn`](https://github.com/Marcin-Pankowski/camunda7-alternatives-benchmark/blob/656f8f2524d6abff7459546313198d5385c4a267/apps/cibseven/src/main/resources/scenario-a.bpmn) | Ports the three-step counter workflow to RevoDB service-task bindings and supplies a new diagram layout. |
| [`benchmarks/compare-cibseven.js`](benchmarks/compare-cibseven.js) | [`load/scenario-a.js`](https://github.com/Marcin-Pankowski/camunda7-alternatives-benchmark/blob/656f8f2524d6abff7459546313198d5385c4a267/load/scenario-a.js) and [`load/scenario-b.js`](https://github.com/Marcin-Pankowski/camunda7-alternatives-benchmark/blob/656f8f2524d6abff7459546313198d5385c4a267/load/scenario-b.js) | Combines the two k6 workloads, adapts the request handling and expected-result checks, and adds a shared measurement window and strict correctness thresholds. |

## Embedded material in the invoice releases

The following components are embedded in PDFs in both `pdf-invoice-corpus-3100.tar.gz` and `pdf-invoice-corpus-31000.tar.gz` from the [invoice fixture release](https://github.com/RevoAutomation/BPMN-complexBenchmark/releases/tag/invoice-fixtures-v2).

| Embedded component | Source and version | Terms |
|---|---|---|
| DejaVu Sans TrueType font subset | [`DejaVuSans.ttf`, DejaVu Fonts 2.37](https://dejavu-fonts.github.io/Download.html), Ubuntu package `fonts-dejavu-core` `2.37-8build1`. Both manifests match the source-font SHA-256 `b4c632e3cdf9acc7f28758fb5a323c8524d7fc6660d46904d9b6cbe2809c419c`. | [DejaVu and Bitstream Vera notices](LICENSES/DejaVu-fonts-notice.txt) |
| Factur-X XMP metadata and PDF/A extension-schema description | `generate_xmp_object` and `generate_xmp_bytes` in `facturx/facturx.py` from [Factur-X 7.10](https://pypi.org/project/factur-x/7.10/) by Alexis de Lattre. | [BSD-3-Clause notice from the package](LICENSES/Factur-X-BSD-3-Clause.txt) |
| `sRGB built-in` ICC output profile | [Little CMS 2.19](https://github.com/mm2/Little-CMS/releases), built-in `cmsCreate_sRGBProfile` in `src/cmsvirt.c`, generated via Pillow 13.0.0. | The embedded profile carries the notice “No copyright, use freely”. [Profile generator source](https://github.com/mm2/Little-CMS/blob/master/src/cmsvirt.c) |

## License texts reproduced here

| Repository file | Source and edition |
|---|---|
| [`LICENSES/Apache-2.0.txt`](LICENSES/Apache-2.0.txt) | `LICENSE` from the pinned Marcin Pankowski upstream revision listed above, Apache License 2.0 (January 2004). |
| [`LICENSES/DejaVu-fonts-notice.txt`](LICENSES/DejaVu-fonts-notice.txt) | `/usr/share/doc/fonts-dejavu-core/copyright`, Ubuntu package `2.37-8build1`, including the DejaVu and Bitstream Vera notices. |
| [`LICENSES/Factur-X-BSD-3-Clause.txt`](LICENSES/Factur-X-BSD-3-Clause.txt) | `factur_x-7.10.dist-info/licenses/LICENSE.txt` from the Factur-X 7.10 distribution. |
| [`LICENSE`](LICENSE) and [`LICENSES/GPL-3.0-only.txt`](LICENSES/GPL-3.0-only.txt) | Free Software Foundation, [GNU General Public License, version 3](https://www.gnu.org/licenses/gpl-3.0.html), 29 June 2007. The license text is distributed verbatim. |

## Files fetched by setup and build commands

At the same Apache-2.0 upstream revision, [`run.py`](run.py) fetches `k8s/camunda8/scenario-b.bpmn`, `k8s/camunda8/pricing.dmn`, and `load/scenario-b-rules.json` into a local cache. The [Camunda local evaluation guide](docs/camunda8-local-evaluation.md) also fetches `k8s/camunda8/scenario-a.bpmn`. The [Flowable](docker/flowable.Dockerfile) and [invoice Spring Boot](docker/invoice-spring.Dockerfile) build recipes fetch the upstream `apps/flowable`, `apps/cibseven`, and `apps/operaton` projects at build time.

Base images, external tools and engine binaries are downloaded under their publishers' terms. The [RevoDB Demo](https://github.com/RevoAutomation/RevoDB-Demo/releases) is distributed separately with its evaluation agreement and third-party notices.
