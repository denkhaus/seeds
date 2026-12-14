# AGENTS.md — seeds

Native Rust implementation of the seeds git-native issue-tracker format.
The format-compatibility contract lives in `README.md`.

## Build and test

- `cargo build --workspace` — build
- `cargo nextest run --workspace` — all tests
- `cargo nextest run -p seeds -- <test_name>` — single test
- `cargo +nightly-2026-09-22 fmt --check --all` — format check (pinned
  nightly; install with `rustup toolchain install nightly-2026-09-22
  --profile minimal --component clippy,rustfmt`)
- `cargo +nightly-2026-09-22 clippy --workspace --all-targets -- -D warnings`
- `just lint` — lint every `.nu` script (also a pre-commit gate)
- `just bootstrap` — enforce the toolchain on a fresh checkout

The Rust toolchain is owned by rustup (pinned `nightly-2026-09-22`);
mise owns everything else (`.mise.toml`): just, bun, nushell, ripgrep,
the released `seeds`/`mulch` binaries (`cargo:seeds`/`cargo:mulch`),
lefthook, betterleaks. The tracker is this repo's own `seeds` binary
(self-hosting cutover, seeds-3791): `just dev install` puts it on PATH
via rustup's cargo bin — inside this repo the mise shim for the released
pin shadows it, so local dev builds run from `target/debug`.

## Issue tracking (Seeds)

Work is tracked in Seeds (the `seeds` binary, built from `crates/seeds`,
git-native in `.seeds/`), not GitHub Issues. Seed ids carry the prefix
`seeds-`.

- **Session start:** run `seeds prime`.
- **Filers file UNASSIGNED.** Never pass `--assignee` on create — new
  seeds land unassigned in the backlog. Assignment is the user's
  ownership switch (veto: reassign or unassign).
- **Claim:** `seeds update <id> --status in_progress --assignee <you>`.
- **Close:** operator-surface sessions close with a mandatory `--reason`;
  closing remarks that belong in the narrative ride `--comment`.
- Supported read path: `seeds show <id> --format json`. Never parse
  `.seeds/issues.jsonl` by hand.
- **Never parse raw tracker files; never invent seeds flags.**
- Full conventions: `docs/agents/issue-tracker.md`.

## Expertise (Mulch)

- **Session start:** run `mulch prime`.
- Before finishing a task, record durable insights (`mulch record <domain>
  --type <convention|pattern|failure|decision|reference|guide>
  --description "..."`); skip when nothing surfaced. Upserts by `--name`
  merge outcomes — amend the existing record instead of filing a second
  one for the same lesson.

## Scripting

Nushell is the scripting language: every script is a `.nu` file under
`scripts/`; a justfile recipe is a thin wrapper that calls such a script
and holds no logic itself. No bash anywhere. Every `.nu` script passes
`scripts/lint-nu.nu` (enforced in pre-commit and `just lint`).

## Git hooks (pre-commit, lefthook)

`lefthook.yml` wires two pre-commit gates resolved through mise:
betterleaks over the staged files (secrets) and lint-nu over
`scripts/**/*.nu`. Hooks activate once per checkout with
`lefthook install` (or `just bootstrap`); `git commit --no-verify` is
the documented human escape.

## Agent skills

### Rust style

`.agents/skills/rust-style-guide/SKILL.md` is the binding coding policy
for every Rust diff — read it before writing or reviewing Rust. The
workspace lints in `Cargo.toml` mirror it mechanically.

### Issue tracker

See `docs/agents/issue-tracker.md`.

### Triage labels

The five canonical triage labels are used as-is (`needs-triage`,
`needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See
`docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root; read
before exploring, create lazily via `/domain-modeling`. See
`docs/agents/domain.md`.
