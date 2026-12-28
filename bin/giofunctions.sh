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
  items=(Autostop Terminate Pause Skip Repeat Notes ReplayGain Exit)
fi

FOOTER=""
for item in "${items[@]}"; do
  if [[ " $* " == *" $item "* ]]; then
    word="\033[7m${item}\033[0m"                              # Active: reverse video
  elif [[ $item == "Exit" ]]; then
    word="E\033[93mx\033[0mit"                                # Exit's hotkey is the 'x'
  elif [[ $item == "ReplayGain" ]]; then
    word="Replay\033[93mG\033[0main"                   # ReplayGain's hotkey is the 'G' of 'Gain'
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

# load_cuesheet FOLDER: if FOLDER holds one FLAC and that has an embedded cuesheet, loads each of its tracks' start time (in
# seconds) and TITLE into CUE_STARTS and CUE_TITLES. Otherwise, both are left empty, which means "no track titles to show".
# The remote control (minig) has no room for a track title, so never loads any.
function load_cuesheet {
local -a flacs=("$1"/*.flac)
local start title
CUE_STARTS=(); CUE_TITLES=(); CUE_SHOWING=-1
if [[ $DIRECT_PLAY -eq 1 || ${#flacs[@]} -ne 1 || ! -f ${flacs[0]} ]]; then return; fi
while IFS=$'\t' read -r start title; do
  CUE_STARTS+=("$start"); CUE_TITLES+=("$title")
done < <($METAFLAC $UTFCHARS --show-tag=CUESHEET "${flacs[0]}" 2>/dev/null | LC_ALL=C awk '
  { gsub(/[\r\t]/, "") }
  $1 == "TRACK" { intrack = 1; title = ""; next }                                  # Anything before the first TRACK describes the whole recording
  intrack && $1 == "TITLE" { title = $0; sub(/^ *TITLE +/, "", title); sub(/^"/, "", title); sub(/" *$/, "", title); next }
  intrack && $1 == "INDEX" && $2 == "01" { split($3, t, ":"); print t[1] * 60 + t[2] "\t" title }')
}

# draw_details_divider: the line above the details of what is playing. It is drawn one row higher when there are track titles to
# show, so that the title of the track being played (see show_track_title) can go beneath it.
function draw_details_divider {
tput setaf "$DRAWLINES"
if [[ ${#CUE_STARTS[@]} -gt 0 ]]; then
  tput cup 16 0; echo -en "├─────────────────────────────────────────────────┤"
  tput cup 17 0; echo -en "│                                                 │"
else
  tput cup 17 0; echo -en "├─────────────────────────────────────────────────┤"
fi
}

# fit_performers FIRSTROW: with track titles to show, there is one row fewer for the performers. If they need more rows than
# there are, starting at FIRSTROW, the performers array is cut short and an ellipsis added.
function fit_performers {
local rows=$(( 16 - $1 ))
if [[ ${#CUE_STARTS[@]} -eq 0 || $rows -lt 1 || ${#performers[@]} -le $rows ]]; then return; fi
performers=("${performers[@]:0:$rows}")
performers[rows-1]="${performers[rows-1]:0:44}…"
}

# show_track_title SECONDS: shows the TITLE of the track being played that many seconds into the recording. Called about once a
# second during a play, so it only touches the screen when the track changes.
function show_track_title {
local i track=0
if [[ ${#CUE_STARTS[@]} -eq 0 ]]; then return; fi
for i in "${!CUE_STARTS[@]}"; do
  if [[ ${CUE_STARTS[$i]} -gt $1 ]]; then break; fi
  track=$i
done
if [[ $track -eq $CUE_SHOWING ]]; then return; fi
CUE_SHOWING=$track
tput cup 17 4; printf '%45s' ''
tput cup 17 4; tput setaf "$INFOTEXT"; fit_text "${CUE_TITLES[$track]}" 45
}
