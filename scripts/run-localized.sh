#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 3 ]]; then
  echo "usage: run-localized.sh LOCALE LOCALE_DIR PROGRAM [ARG ...]" >&2
  exit 2
fi

selected_locale="$1"
locale_directory="$2"
program="$3"
shift 3

# Workspace executables carry a RUNPATH to their local libraries, but an
# inherited LD_LIBRARY_PATH takes precedence over RUNPATH and can select stale
# installed copies. Prefer every configured sibling project build directory
# when launching an executable from a Meson workspace build tree.
if [[ "$program" == /* ]]; then
  program_path="$program"
else
  program_path="$PWD/$program"
fi
program_directory="$(cd -- "$(dirname -- "$program_path")" && pwd -P)"
project_build_directory="$program_directory"
while [[ "$project_build_directory" != "/" &&
        ! -f "$project_build_directory/meson-private/coredata.dat" ]]; do
  project_build_directory="$(dirname -- "$project_build_directory")"
done
if [[ -f "$project_build_directory/meson-private/coredata.dat" ]]; then
  workspace_build_root="$(dirname -- "$project_build_directory")"
  workspace_library_path=""
  for library_directory in "$workspace_build_root"/*; do
    [[ -f "$library_directory/meson-private/coredata.dat" ]] || continue
    workspace_library_path+="${workspace_library_path:+:}$library_directory"
  done
  if [[ -n "$workspace_library_path" ]]; then
    export LD_LIBRARY_PATH="$workspace_library_path${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  fi
fi

case "$selected_locale" in
  system)
    if [[ -n "$locale_directory" ]]; then
      exec env PLAINROOT_I18N_LOCALE_DIR="$locale_directory" \
        "$program" "$@"
    fi
    exec "$program" "$@"
    ;;
  en) message_locale="en_US.utf8" ;;
  de) message_locale="de_DE.utf8" ;;
  ru) message_locale="ru_RU.utf8" ;;
  ar) message_locale="ar_EG.utf8" ;;
  he) message_locale="he_IL.utf8" ;;
  *)
    echo "unsupported locale '$selected_locale' (choose system, en, de, ru, ar, or he)" >&2
    exit 2
    ;;
esac

if [[ -n "$locale_directory" ]]; then
  exec env -u LC_ALL -u LANGUAGE LC_MESSAGES="$message_locale" \
    PLAINROOT_I18N_LOCALE_DIR="$locale_directory" "$program" "$@"
fi
exec env -u LC_ALL -u LANGUAGE LC_MESSAGES="$message_locale" \
  "$program" "$@"
