# Dependency security

Add a dependency when active code, tests, build tooling, or a documented contract uses it, and neither the platform nor existing project code covers the need. A maintained library that replaces custom code meets this test. Assess cadence, license, advisories, compatibility, and transitives first. Place it in the manifest of the project that imports it, in the section that matches its role, such as `dependencies` for runtime code and `devDependencies` for tests and build tooling.

Resolve a vulnerability that a dependency scanner reports by upgrading the dependency. For a transitive dependency, pin the fixed version with the package manager's own override mechanism, and update the lockfile in the same change. When no fix exists, record the accepted risk in the scanner's central ignore file, with an owner and a reason.
