# Applies to manual, idle and sleep-triggered betterlockscreen invocations.
"$HOME/.local/bin/wispr-lock" before || true

# All lock entry points use dimblur. Keep the desktop slideshow independent.
silver_lock="$HOME/.config/desktop-theme/current/lock.png"
if [[ -r "$silver_lock" ]]; then
    CUR_L_DIMBLUR="$silver_lock"
    CUR_L_RESIZE="$silver_lock"
fi
