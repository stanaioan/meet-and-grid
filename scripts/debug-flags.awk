# Prints every line of Swift that names a debug-only launch argument outside `#if DEBUG`, and exits 1 if there is one.
# Needed because the binary search in check-release.sh cannot see string literals of 15 bytes or fewer.
FNR == 1 { depth = 0; split("", debug) }
/^[[:space:]]*#if[[:space:]]/ { depth++; debug[depth] = ($0 ~ /^[[:space:]]*#if[[:space:]]+DEBUG[[:space:]]*$/); next }
/^[[:space:]]*#(else|elseif)/ { debug[depth] = 0; next }
/^[[:space:]]*#endif/ { debug[depth] = 0; depth--; next }
/^[[:space:]]*\/\// { next }
/"(-UITest[A-Za-z]*|-ResetWelcome|--probe-login-item[a-z-]*)"/ {
    inside = 0
    for (i = 1; i <= depth; i++) if (debug[i]) inside = 1
    if (!inside) { print FILENAME ":" FNR ": " $0; found = 1 }
}
END { exit found }
