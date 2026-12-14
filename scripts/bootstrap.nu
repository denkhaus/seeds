#!/usr/bin/env nu
# Enforce the project toolchain — the `just bootstrap` gate.
#
# Red (exit 1) on the first unmet requirement; green only when the whole
# mise configuration is live: git repo, declared tools, resolved binaries,
# installed hooks. Idempotent — safe to rerun anytime.

# The [tools] keys .mise.toml must declare, mapped to the binary each
# resolves and the flag that prints its version.
const required = {
    "cargo:seeds": {bin: "seeds", version-flag: "--version"}
    "cargo:mulch": {bin: "mulch", version-flag: "--version"}
    "aqua:nushell/nushell": {bin: "nu", version-flag: "--version"}
    "just": {bin: "just", version-flag: "--version"}
    "lefthook": {bin: "lefthook", version-flag: "version"}
    "betterleaks": {bin: "betterleaks", version-flag: "--version"}
}

def fail [msg: string] {
    print -e $"(ansi red)bootstrap ✗(ansi reset) ($msg)"
    exit 1
}

def main [] {
    if ((git rev-parse --git-dir | complete).exit_code != 0) {
        fail "not a git repo — run `git init` first"
    }

    if not ('.mise.toml' | path exists) {
        fail ".mise.toml missing — this project declares no enforced toolchain"
    }

    let declared = (open .mise.toml | get tools? | default {})
    let missing = ($required | columns | where {|tool| $tool not-in ($declared | columns) })
    if ($missing | is-not-empty) {
        fail $".mise.toml [tools] missing: ($missing | str join ', ')"
    }

    mise install

    for tool in ($required | columns) {
        let spec = ($required | get $tool)
        let bin = ($spec | get bin)
        let resolved = (mise which $bin | complete)
        if ($resolved.exit_code != 0) or ($resolved.stdout | is-empty) {
            fail $"($tool) declared but '($bin)' does not resolve — run `mise install` and check the backend name"
        }
        let version = (mise exec -- $bin $spec.version-flag | complete)
        let ok = ($version.exit_code == 0) and ($version.stdout | is-not-empty)
        let ver = if $ok {
            $version.stdout | str trim | lines | first
        } else {
            "unknown"
        }
        print $"(ansi green)✓(ansi reset) ($tool) → ($resolved.stdout | str trim) \(($ver)\)"
    }

    lefthook install
    print $"(ansi green)bootstrap ✓(ansi reset) toolchain enforced, git hooks installed."
}
