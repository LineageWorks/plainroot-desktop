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
