# Contributing

Submit model, adapter, rulebook, and documentation changes as pull requests. Follow the [repository license](LICENSE.md), preserve third-party notices, and identify any upstream source and version in the pull request. By signing off each commit (`git commit -s`), you certify the [Developer Certificate of Origin 1.1](https://developercertificate.org/), including that you have the right to submit the contribution. Use an address suitable for a public commit record.

## Submitting benchmark results

Provide the workload and rulebook version, exact code and fixture revisions, engine edition and version, hardware and OS, storage and durability settings, process history settings, clients and load-generator processes, timing, raw result JSON, and correctness evidence. State deviations and unsuccessful attempts. Use the same profile when comparing engines. Follow the [resource measurement requirements](docs/bpmn-resource-measurement.md) when reporting resource costs.

Confirm that you can publish the results under the applicable engine terms and have the right to share the attached files. Provide synthetic inputs and sanitized logs. Keep credentials, private URLs, customer information, and logs with personal data out of public issues and pull requests. Maintainers review evidence before adding a score to a comparison.

Public releases accept approved synthetic fixtures and sanitized results. Review archive filenames and headers, embedded documents, images and metadata, and machine-readable reports before uploading. Use neutral file ownership and timestamps for archive members.

Use issues for reproducible problems or corrections. For an issue involving private data or a security vulnerability, contact a maintainer privately through the repository owner’s GitHub profile.
