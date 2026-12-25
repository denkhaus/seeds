#!/usr/bin/env nu
# Cut a release: bump the version pins, run the quality gates, commit,
# create an annotated tag, and push branch + tag after confirmation.
#
# Invoked through `just dev release <version> [summary]`; the just recipe
# is only a thin wrapper (project scripting rule). The direct script call
# additionally accepts `--dry-run` (validate preconditions, change nothing)
# and `--yes` (skip the push confirmation prompt).
#
# Release discipline (d54c): tag == workspace Cargo.toml version, strictly.
# The three bumped files are Cargo.toml (version + next-release comment),
# Cargo.lock (the seeds package entry), and .mise.toml (cargo:seeds pin).

const BUMP_FILES = ["Cargo.toml" "Cargo.lock" ".mise.toml"]

def fail [msg: string] {
    print -e $"(ansi red)release ✗(ansi reset) ($msg)"
    exit 1
}

def git-out [...args: string] {
    let res = (^git ...$args | complete)
    if $res.exit_code != 0 {
        fail $"git ($args | str join ' ') failed: ($res.stderr | str trim)"
    }
    $res.stdout | str trim
}

def restore-worktree [] {
    let _ = (^git reset --quiet -- ...$BUMP_FILES | complete)
    let _ = (^git checkout -- ...$BUMP_FILES | complete)
}

def rollback-release [orig_head: string, tag: string] {
    let _ = (^git tag -d $tag | complete)
    let _ = (^git reset --hard $orig_head | complete)
}

def semver-tuple [version: string] {
    let parts = ($version | split row '.' | each {|p| $p | into int })
    {
        major: ($parts | get 0)
        minor: ($parts | get 1)
        patch: ($parts | get 2)
    }
}

def run-gate [label: string, action: closure] {
    print $"(ansi blue)→(ansi reset) ($label)"
    let res = (do $action | complete)
    if $res.exit_code != 0 {
        if ($res.stdout | is-not-empty) { print ($res.stdout | str trim) }
        if ($res.stderr | is-not-empty) { print -e ($res.stderr | str trim) }
        restore-worktree
        fail $"gate failed: ($label) — bumped files restored"
    }
    print $"  (ansi green)✓(ansi reset) ($label)"
}

def main [
    raw_version: string
    summary: string = ""
    --dry-run
    --yes
] {
    # --- preconditions --------------------------------------------------
    let inside = (^git rev-parse --is-inside-work-tree | complete)
    if $inside.exit_code != 0 or ($inside.stdout | str trim) != "true" {
        fail "not inside a git work tree"
    }

    let status = (git-out "status" "--porcelain")
    if ($status | is-not-empty) {
        fail $"working tree is not clean — commit or stash changes before releasing:\n($status)"
    }

    let branch = (git-out "rev-parse" "--abbrev-ref" "HEAD")
    if $branch == "HEAD" {
        fail "detached HEAD — check out main before releasing"
    }
    if $branch != "main" {
        fail ("releases must be cut from main; current branch: " + $branch)
    }

    let remotes = (git-out remote | lines)
    if "origin" not-in $remotes {
        fail "git remote 'origin' is not configured"
    }

    let cargo_text = (open --raw Cargo.toml)
    let cargo_versions = ($cargo_text
        | lines
        | parse --regex '^version = "(?<version>[^"]+)"$'
        | get version)
    if ($cargo_versions | length) != 1 {
        fail "expected exactly one top-level `version = \"...\"` line in Cargo.toml"
    }
    let current = ($cargo_versions | first)

    let trimmed = ($raw_version | str trim)
    let version = if ($trimmed | str starts-with 'v') {
        $trimmed | str substring 1..
    } else {
        $trimmed
    }
    if not ($version =~ '^\d+\.\d+\.\d+$') {
        fail $"invalid target version '($raw_version)' — expected X.Y.Z without pre-release suffix"
    }

    let from = (semver-tuple $current)
    let to = (semver-tuple $version)
    let newer = (
        ($to.major > $from.major)
        or (($to.major == $from.major) and ($to.minor > $from.minor))
        or (($to.major == $from.major) and ($to.minor == $from.minor) and ($to.patch > $from.patch))
    )
    if not $newer {
        fail $"target version ($version) must be greater than current workspace version ($current)"
    }

    let tag = "v" + $version
    let existing_tag = (^git rev-parse --verify --quiet $"refs/tags/($tag)" | complete)
    if $existing_tag.exit_code == 0 {
        fail $"tag ($tag) already exists locally"
    }

    if ($summary | str contains "\n") {
        fail "release summary must be a single line"
    }
    let clean_summary = ($summary | str trim)
    let message = if ($clean_summary | is-empty) {
        "release " + $version
    } else {
        "release " + $version + ": " + $clean_summary
    }

    # Validate every edit target before touching the work tree.
    let old_cargo_version = 'version = "' + $current + '"'
    let new_cargo_version = 'version = "' + $version + '"'
    let old_comment = '# Tag == crate version, strictly (d54c discipline; next release tag v' + $current + ').'
    let new_comment = '# Tag == crate version, strictly (d54c discipline; next release tag v' + $version + ').'
    for needle in [$old_cargo_version $old_comment] {
        if not ($cargo_text | str contains $needle) {
            fail $"Cargo.toml is missing expected line: ($needle)"
        }
    }

    let mise_text = (open --raw .mise.toml)
    let old_pin = '"cargo:seeds" = "' + $current + '"'
    let new_pin = '"cargo:seeds" = "' + $version + '"'
    if not ($mise_text | str contains $old_pin) {
        fail $".mise.toml is missing expected pin: ($old_pin)"
    }

    if $dry_run {
        print $"release dry-run: ($current) -> ($version)"
        print $"  tag:    ($tag) [annotated]"
        print $"  commit: ($message)"
        print $"  files:  ($BUMP_FILES | str join ', ')"
        print "  gates:  fmt, clippy, nextest --locked, lint-nu"
        print ("  push:   git push --atomic origin main refs/tags/" + $tag)
        return
    }

    # --- bump + verify --------------------------------------------------
    let orig_head = (git-out rev-parse HEAD)

    let new_cargo = ($cargo_text
        | str replace $old_cargo_version $new_cargo_version
        | str replace $old_comment $new_comment)
    $new_cargo | save --force --raw Cargo.toml

    let new_mise = ($mise_text | str replace $old_pin $new_pin)
    $new_mise | save --force --raw .mise.toml

    print $"(ansi blue)→(ansi reset) refresh Cargo.lock package version"
    let lock_res = (^cargo update -p seeds --offline | complete)
    if $lock_res.exit_code != 0 {
        if ($lock_res.stderr | is-not-empty) { print -e ($lock_res.stderr | str trim) }
        restore-worktree
        fail "cargo update -p seeds --offline failed — bumped files restored"
    }
    let lock_text = (open --raw Cargo.lock)
    let expected_lock = 'name = "seeds"' + "\n" + 'version = "' + $version + '"'
    if not ($lock_text | str contains $expected_lock) {
        restore-worktree
        fail "Cargo.lock did not pick up the new seeds version — bumped files restored"
    }

    run-gate "cargo fmt --check --all" { ^cargo +nightly-2026-09-22 fmt --check --all }
    run-gate "cargo clippy --workspace --all-targets -D warnings" {
        ^cargo +nightly-2026-09-22 clippy --workspace --all-targets -- -D warnings
    }
    run-gate "cargo nextest run --workspace --locked" {
        ^cargo nextest run --workspace --locked
    }
    run-gate "lint-nu" { ^nu scripts/lint-nu.nu }
    run-gate "git diff --check" { ^git diff --check }

    # --- commit + tag ---------------------------------------------------
    let add_res = (^git add -- ...$BUMP_FILES | complete)
    if $add_res.exit_code != 0 {
        if ($add_res.stderr | is-not-empty) { print -e ($add_res.stderr | str trim) }
        restore-worktree
        fail "git add failed — bumped files restored"
    }
    # The bump sets .mise.toml's cargo:seeds pin to the not-yet-published
    # version (crates.io only gets it after the tag push). The pre-commit
    # hooks run through `mise exec`, which would otherwise auto-install that
    # missing pin and fail before the release exists. Disable the self-pin
    # for this commit only — betterleaks and lint-nu still run normally.
    let commit_res = (with-env {
        MISE_DISABLE_TOOLS: "cargo:seeds"
        MISE_AUTO_INSTALL: "false"
        MISE_EXEC_AUTO_INSTALL: "false"
    } { ^git commit -m $message | complete })
    if $commit_res.exit_code != 0 {
        if ($commit_res.stdout | is-not-empty) { print ($commit_res.stdout | str trim) }
        if ($commit_res.stderr | is-not-empty) { print -e ($commit_res.stderr | str trim) }
        restore-worktree
        fail "git commit failed — bumped files restored"
    }
    let commit_sha = (git-out "rev-parse" "--short" "HEAD")

    let tag_res = (^git tag -a $tag -m $message | complete)
    if $tag_res.exit_code != 0 {
        if ($tag_res.stderr | is-not-empty) { print -e ($tag_res.stderr | str trim) }
        rollback-release $orig_head $tag
        fail "git tag failed — local release commit rolled back"
    }

    print $"(ansi green)✓(ansi reset) commit ($commit_sha): ($message)"
    print $"(ansi green)✓(ansi reset) annotated tag ($tag)"

    # --- confirm + push -------------------------------------------------
    if not $yes {
        let reply = (try { input $"Push ($branch) and ($tag) to origin? [y/N] " } catch { "" })
        if ($reply | str trim | str lowercase) != "y" {
            rollback-release $orig_head $tag
            print "release aborted — local commit and tag rolled back; nothing pushed."
            exit 1
        }
    }

    print $"(ansi blue)→(ansi reset) git push --atomic origin ($branch) refs/tags/($tag)"
    let push_res = (^git push --atomic origin $branch $"refs/tags/($tag)" | complete)
    if $push_res.exit_code != 0 {
        if ($push_res.stdout | is-not-empty) { print ($push_res.stdout | str trim) }
        if ($push_res.stderr | is-not-empty) { print -e ($push_res.stderr | str trim) }
        print -e $"(ansi red)release ✗(ansi reset) push failed — local commit ($commit_sha) and tag ($tag) remain; retry with:"
        print -e $"  git push --atomic origin ($branch) refs/tags/($tag)"
        exit 1
    }

    print $"(ansi green)release ✓(ansi reset) ($tag) pushed — publish.yml [crates.io] and release.yml [GitHub release] triggered."
}
