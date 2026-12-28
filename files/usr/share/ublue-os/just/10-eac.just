# Check everything EAC needs for Fortnite (Easy Anti-Cheat Linux v2). Add --set-kargs to set missing kernel options, or --unset-kargs to remove them.
[group("gaming")]
[positional-arguments]
check-anticheat ACTION="":
    #!/usr/bin/bash
    # shellcheck source=/dev/null
    . /usr/libexec/alyss/ui.sh
    exec /usr/bin/pkexec /usr/bin/env ALYSS_COLOR="$A_COLOR" ALYSS_ACCENT="$A_RGB" \
        /usr/libexec/eac/check-anticheat.sh "$@"
