# Lint module — static checks every project artifact must pass. lint-nu gates
# every .nu script under scripts/ (parse errors, regex groups and prose parens
# inside interpolated strings, NUL bytes, deprecated commands); pre-commit runs
# the same script on every commit. Grow this module as new linters arrive.
#
# Module recipes run with cwd = this module's directory (just/), not the repo
# root; each recipe `cd`s to the repo root (justfile_directory()) before
# repo-relative paths. See the root justfile header for the recipe-doc
# convention.

ROOT := justfile_directory()

# Five layers, every finding names its fix. The script lints itself, so green
# proves both that the scripts parse and that the gate works.
#
# Lint every .nu script under scripts/ (parse errors, interpolated-string traps, NUL bytes, deprecated commands).
default:
    @cd {{ ROOT }} && nu scripts/lint-nu.nu
