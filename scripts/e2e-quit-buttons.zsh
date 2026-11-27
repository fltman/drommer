# The buttons quitapp (e2e-common.zsh) may press in the test app's own dialogs at Quit (sourced, not run). Every
# test's talks are invented and thrown away; "Delete Copy" (an unsaved duplicate) and "Delete and Quit" (macOS's
# dialog when several talks are unsaved, which e2e-material met on 2026-11-27) only in the guest copy
# (build/guest/Drommer.app with the guest's bundle id): its container holds only what the test made, and is cleaned
# after. Checked by scripts/check-quit-buttons.zsh.
quit_buttons() {  # quit_buttons <app path>: one button title a line
  local buttons=("Discard Changes" "Delete" "Don't Save" "Delete All" "Radera" "Spara inte")
  if [[ "$1" == */build/guest/Drommer.app ]] &&
     [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null)" == com.brattoo.drommer.debug.guest ]]; then
    buttons+=("Delete Copy" "Radera kopia" "Delete and Quit" "Radera och avsluta")
  fi
  printf '%s\n' "${buttons[@]}"
}
