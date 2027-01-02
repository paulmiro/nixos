# Build on CI with fake private data

Gradient builds every branch and serves the results from a public cache, so nothing it builds may contain `private.toml`. The `gradientJobs` flake output therefore always evaluates the machines with `fake_private.toml`, even in a decrypted checkout. All other outputs still refuse to evaluate without the decrypted data, so a fresh clone cannot be deployed or installed. As a second safeguard, systems from `gradientJobs` contain a pre-switch check that always fails.

## Considered Options

- **A branch without private data**: only that branch would be built, not every push.
- **Private data as a private flake input**: the real values would end up in the public cache.
- **`allow_fake = true`**: a fresh clone could be deployed with fake data by accident.

## Consequences

- Store paths that depend on private data are not in the cache and get built on deployment.
- New keys in `private.toml` also have to be added to `fake_private.toml`, otherwise `gradientJobs` fails.
- `nixos-install` runs the pre-switch check only after the disks are formatted. The refusal to evaluate is what protects an installation.
