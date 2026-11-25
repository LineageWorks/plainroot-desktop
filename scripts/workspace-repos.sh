#!/usr/bin/env bash
set -Eeuo pipefail

workspace_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd -- "$workspace_root"

show_status() {
  printf '==> Workspace\n'
  git status --short --branch --ignore-submodules=none
  printf '\n==> Submodule pins\n'
  git submodule status
  printf '\n==> Initialized submodule worktrees\n'
  git submodule foreach 'git status --short --branch'
}

push_workspace() {
  local entry metadata path repository branch
  local -a components=() repositories=() refspecs=()
  local invalid=0
  local -a transport=(-c 'url.https://github.com/.insteadOf=git@github.com:')

  while IFS= read -r -d '' entry; do
    metadata=${entry%%$'\t'*}
    path=${entry#*$'\t'}
    [[ "$metadata" == '160000 '* && "$path" == plainroot-* ]] || continue
    components+=("$path")
  done < <(git ls-files --stage -z)

  for repository in "${components[@]}" .; do
    if [[ "$repository" != . && ! -e "$repository/.git" ]]; then
      printf 'error: %s is uninitialized; initialize it before publishing pins\n' "$repository" >&2
      invalid=1
      continue
    fi
    if [[ -n "$(git -C "$repository" status --porcelain --ignore-submodules=none)" ]]; then
      printf 'error: %s has local changes; commit or stash them before pushing\n' "$repository" >&2
      invalid=1
    fi
    if ! branch="$(git -C "$repository" symbolic-ref --quiet HEAD)"; then
      printf 'error: %s has a detached HEAD; switch to a branch before pushing\n' "$repository" >&2
      invalid=1
      continue
    fi
    if ! git -C "$repository" remote get-url --push origin >/dev/null 2>&1; then
      printf 'error: %s has no origin push URL\n' "$repository" >&2
      invalid=1
    fi
    repositories+=("$repository")
    refspecs+=("$branch:$branch")
  done
  ((invalid == 0)) || return 1

  local index
  for index in "${!repositories[@]}"; do
    repository=${repositories[index]}
    printf '==> Checking push for %s\n' "${repository/#./plainroot-desktop}"
    if ! git -C "$repository" "${transport[@]}" push --dry-run --porcelain origin "${refspecs[index]}"; then
      printf 'error: push preflight failed for %s; no branches were pushed\n' "${repository/#./plainroot-desktop}" >&2
      return 1
    fi
  done

  for index in "${!repositories[@]}"; do
    repository=${repositories[index]}
    printf '==> Pushing %s\n' "${repository/#./plainroot-desktop}"
    if ! git -C "$repository" "${transport[@]}" push --set-upstream origin "${refspecs[index]}"; then
      printf 'error: push failed for %s; earlier pushes may have succeeded\n' "${repository/#./plainroot-desktop}" >&2
      if [[ "$repository" != . ]]; then
        printf 'Workspace pins were not pushed.\n' >&2
      fi
      return 1
    fi
  done
}

case "${1:-}" in
  status) show_status ;;
  push) push_workspace ;;
  *) printf 'Usage: %s {status|push}\n' "${0##*/}" >&2; exit 2 ;;
esac
