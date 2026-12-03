# BPMN-PDF-INVOICE

[invoice.bpmn](invoice.bpmn) is the common model. The checked-in deployments adapt it for CIB seven, Operaton and Flowable. The Kogito project contains the corresponding build-time model and work-item handler. The RevoDB binding registers the example business operations and publishes the common model. The runner stages XML from validated PDF/A invoices and verifies the booking, journal balance, tax breakdown and process completion.

## Get the validated corpus

Download the archive and `SHA256SUMS` from the [invoice fixture release](https://github.com/RevoAutomation/BPMN-complexBenchmark/releases/tag/invoice-fixtures-v2). The release contains two synthetic corpora. The 3,100-invoice set has 100 warm-up and 3,000 measurement invoices. The 31,000-invoice set has 1,000 warm-up and 30,000 measurement invoices. Both archives include `corpus/manifest.json` and `fixture-validation.json`. Version 2 uses neutral archive metadata and preserves the original PDF, manifest, and validation-report bytes. Use the checksum file from the same release as the archive.

~~~sh
mkdir -p fixtures/invoices
release=https://github.com/RevoAutomation/BPMN-complexBenchmark/releases/download/invoice-fixtures-v2
(
  cd fixtures/invoices &&
  curl -fsSLO "$release/SHA256SUMS" &&
  curl -fsSLO "$release/pdf-invoice-corpus-31000.tar.gz" &&
  sha256sum --ignore-missing -c SHA256SUMS &&
  tar -xzf pdf-invoice-corpus-31000.tar.gz
)
~~~

`BPMN-PDF-INVOICE-10M` uses 60 seconds of warm-up and 600 seconds of measurement and follows the phase assignment in the manifest. `BPMN-PDF-INVOICE-1M` uses 15 seconds of warm-up and 60 seconds of measurement. Its warm-up takes the first fifth of the invoices in each tax case, rounded up. Both reserves preserve manifest order and balance the four cases. Reuse an identical validated corpus across engines. If the fastest engine exhausts either phase before the deadline, generate and validate a larger corpus using [generate_fixtures.py](generate_fixtures.py) and [validate_fixtures.py](validate_fixtures.py). Include spare invoices above expected throughput multiplied by phase duration. For example, a `-10M` run at 600 invoices/s calls for more than 36,000 warm-up and 360,000 measurement invoices. Use `--help` on both scripts for inputs. Validation uses [Mustang CLI 2.26.0](https://central.sonatype.com/artifact/org.mustangproject/Mustang-CLI/2.26.0) and finishes before warm-up. Generated PDF timestamps may differ between runs, so share the exact archives when comparing machines.

## Prepare and run

Use Linux or WSL2, a reachable Docker engine, and Python in a virtual environment. From the repository root:

~~~sh
python -m pip install -r requirements.txt -r benchmarks/portable/pdf-invoice/requirements.txt
python run_invoice.py --prepare --engines cibseven operaton flowable kogito
~~~

For RevoDB, install the [RevoDB 19 invoice demo](https://github.com/RevoAutomation/RevoDB-Demo/releases/tag/v0.1.0-demo.3) and build it with the tag `revodb:invoice-demo`. The earlier `.rapidoris` distribution is for Simple-A, Simple-B, Warehouse and Broker.

~~~sh
python run_invoice.py --check --corpus fixtures/invoices
python run_invoice.py --smoke --corpus fixtures/invoices --output out/invoice-smoke
python run_invoice.py --short --corpus fixtures/invoices --output out/invoice-short
python run_invoice.py --corpus fixtures/invoices --output out/invoice-full
~~~

Use `--engines` to select a subset. `--smoke` is unscored. `--short` selects the scored `-1M` profile and collects engine-stack resource counters for RevoDB and CIB seven. The historical reference results use fixed invoice counts and are documented separately. For LVM and other layered storage, follow the [resource measurement rules](../../../docs/bpmn-resource-measurement.md) and use only one device accounting layer.
