# Dev module — the Rust dev-cycle basics: workspace build, global CLI
# install. Grow this module as routine dev tasks form (run, test aliases,
# release checks — one recipe each, logic stays in scripts/).
#
# Module recipes run with cwd = this module's directory (just/), not the repo
# root; each recipe `cd`s to the repo root (justfile_directory()) before
# repo-relative paths. See the root justfile header for the recipe-doc
# convention.

ROOT := justfile_directory()

# Cargo builds every workspace crate with the pinned rustup toolchain;
# artifacts land in target/debug.
#
# Build all workspace crates (debug profile).
build:
    @cd {{ ROOT }} && cargo build --workspace

# cargo's bin dir is on PATH via rustup, so `seeds` is available in shells
# without this repo's mise config (self-hosting cutover, seeds-3791).
# Inside the repo the mise shim for cargo:seeds shadows it — local dev
# builds run from target/debug. `--force` reinstalls over an existing
# same-version binary.
#
# Build and install the seeds CLI globally (--force reinstalls same version).
install: build
    @cd {{ ROOT }} && cargo install --path crates/seeds --locked --force

# Release discipline (d54c): tag == Cargo.toml version, strictly. Bumps
# Cargo.toml (version + next-release comment), Cargo.lock (seeds package
# entry), and .mise.toml (cargo:seeds pin); gates with fmt, clippy -D
# warnings, nextest --locked, and lint-nu; commits, creates an annotated
# v<version> tag, then asks before `git push --atomic` of main + tag
# (publish.yml and release.yml trigger on the tag). Requires a clean main.
#
# Cut a release: bump, verify, commit, tag, and push (prompts before push).
release version summary="":
    @cd {{ ROOT }} && nu scripts/release.nu "{{ version }}" "{{ summary }}"
