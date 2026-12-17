# Descriptive naming

A path or identifier names what it holds. A reader knows what a file, directory, module, or route contains without opening it.

- **Name the responsibility.** Each file and directory name states the feature, domain concept, or role it holds.
- **Neutral names.** Keep organization, brand, customer, and tenant names out of paths and identifiers. User-visible text that names the organization reads it from one configured source, not from a literal.
- **Distinguishable siblings.** Qualify a generic word such as `settings`, `config`, `utils`, `helpers`, `common`, or `detail` with its domain noun. Files that sit together each name the role they play.
- **This rule over sibling style.** A sibling name that breaks this rule is no precedent. Give new code a descriptive name and report the existing name to the user.

Folder names and file suffixes that the framework or toolchain requires follow that tool's convention.

_Completion criterion_: Every path and identifier the diff adds names its responsibility, contains no organization name, and is distinguishable from its siblings.
