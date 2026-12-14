# OnePlus Ace 3: LineageOS 24 / SukiSU-Nova / SUSFS Kernel

This repository is being prepared for a reproducible OnePlus Ace 3 (PJE110,
`astonc`) kernel build based on the LineageOS 24.0 SM8550 sources.

The project is not yet build-ready. Do not flash artifacts from this repository
until the pinned SUSFS patch, compiler revision, kernel build, and device
validation have been recorded.

- [Source audit and verified upstream revisions](docs/SOURCE_AUDIT.md)
- [SUSFS and Clang dependency investigation](docs/DEPENDENCY_INVESTIGATION.md)
- [SukiSU-Nova upstream tracking and promotion](docs/UPSTREAM_TRACKING.md)
- [Formal build workflow design](docs/BUILD_DESIGN.md)

The scheduled [SukiSU-Nova upstream watcher](.github/workflows/sukisu-upstream-watch.yml)
records official `builtin` updates and opens isolated candidate branches. It
does not promote a candidate or change the production pin.
