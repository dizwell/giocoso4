#!/usr/bin/env bash
# ==============================================================================================================
# giofunctions.sh: Pure Bash functions for use by all other scripts
# ==============================================================================================================

# Every play run starts clean: a Terminate (or Autostop, Skip, Repeat) pressed during the last piece of an earlier run
# would otherwise still be lying about, and stop the new run before it plays anything
function clear_play_flags {
rm -f "$CONFDIR/txt/terminate.txt" "$CONFDIR/txt/autostop.txt" "$CONFDIR/txt/skip.txt" "$CONFDIR/txt/repeat.txt" "$CONFDIR/txt/pause.txt" "$CONFDIR/txt/rgflip-request.txt" >/dev/null 2>&1
}

function pause_time_column {
# Databases created before pauses were timed lack the paused_at column: add it if missing (doing nothing if it's
# already there), so the remote control can resume the most recently paused recording
"${PROCONN[@]}" -e "alter table global_pauses add column if not exists paused_at datetime default null" >/dev/null 2>&1
}

function gbasename {
  # Uses Bash built-in, so no call to external basename utility needed
  local path="${1%/}"
  echo "${path##*/}"    
}

function gdirname {
  # Uses Bash built-in, so no call to external dirname utility needed
  local path="${1%/}"
  echo "${path%/*}"    
}

function round {
echo $(printf %.$2f $(echo "scale=$2;(((10^$2)*$1)+0.5)/(10^$2)" | bc 2>/dev/null) 2>/dev/null)   # bc errors (empty input, say) stay off screen: the result is then 0
}

function erase_logo {
local i                                              # Loop counter only: don't disturb a caller's own i
for i in {0..15}; do
  tput cup $((8 + i)) 52
  printf '%44s' ' '
done
}

function footer_line {
# Builds the control-menu footer line and leaves it in the global FOOTER, ready to be
# printed with:  tput cup 25 4; echo -e "$FOOTER"
#
# Any menu words passed as parameters are shown in reverse video (i.e., "active"), eg:
#    footer_line                    nothing active
#    footer_line Skip               Skip highlighted
#    footer_line Autostop Repeat    both highlighted
#
# The full player offers eight items, minig (DIRECT_PLAY=1) only five. This is the one
# and only place where the wording, the order and the spacing between items are defined.
local gap="     "
local item word sep=""
local -a items
if [[ $DIRECT_PLAY -eq 1 ]]; then
  items=(Autostop Terminate Pause Skip Repeat); gap="   "      # Narrower gaps: five items in minig's 52 columns
elif [[ $FOLDERPLAY -eq 1 ]]; then
  items=(Terminate Repeat Exit)                               # A direct (folder) play: one folder, nothing written to the database
else
  items=(Autostop Terminate Pause Skip Repeat Notes "Toggle Replaygain" Exit)
fi

FOOTER=""
for item in "${items[@]}"; do
  if [[ " $* " == *" $item "* ]]; then
    word="\033[7m${item}\033[0m"                              # Active: reverse video
  elif [[ $item == "Exit" ]]; then
    word="E\033[93mx\033[0mit"                                # Exit's hotkey is the 'x'
  elif [[ $item == "Toggle Replaygain" ]]; then
    word="Toggle Replay\033[93mg\033[0main"                   # Toggle Replaygain's hotkey is the 'g' of 'gain'
  else
    word="\033[93m${item:0:1}\033[0m${item:1}"                # Everything else: first letter is the hotkey
  fi
  FOOTER+="${sep}${word}"
  sep="$gap"
done
}

# fit_text TEXT WIDTH: prints TEXT unchanged if it fits in WIDTH characters. Otherwise it is cut at the last
# whole word that fits, trailing punctuation is tidied away and an ellipsis added. Used where badly-tagged
# files (performers in the ARTIST tag, say) would otherwise spill across the screen.
function fit_text {
local text="$1" width="$2" cut
if [[ ${#text} -le $width ]]; then printf '%s' "$text"; return; fi
cut="${text:0:$((width-1))}"
if [[ "$cut" == *" "* && ${#cut} -gt 10 ]]; then cut="${cut% *}"; fi       # Back up to the last whole word
cut="${cut%"${cut##*[![:space:][:punct:]]}"}"                               # Strip any trailing spaces or punctuation
printf '%s…' "$cut"
}
