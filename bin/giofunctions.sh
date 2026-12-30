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
# Wipes the logo from the right-hand panel, without touching the dividing line or the right-hand border
local i                                              # Loop counter only: don't disturb a caller's own i
for i in {0..15}; do
  tput cup $((8 + i)) 59
  printf '%41s' ' '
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

# load_track_titles FOLDER: loads the start time (in seconds) and title of each track in FOLDER into CUE_STARTS and CUE_TITLES. If
# there is one FLAC, they come from its embedded cuesheet or, if it has none, its TITLE tag, unless that only repeats the recording's
# name. If there are several, each is a track: its title is its TITLE tag, and it starts when those before it (in the order they are
# played) have finished. Otherwise, or if any of several doesn't say how long it is, both are left empty, which means "no track
# titles to show". The remote control (minig) has no room for one, so never loads any.
function load_track_titles {
local -a flacs=("$1"/*.flac)
local f start title album name samples rate elapsed=0
CUE_STARTS=(); CUE_TITLES=(); CUE_SHOWING=-1
if [[ $DIRECT_PLAY -eq 1 || ! -f ${flacs[0]} ]]; then return; fi
if [[ ${#flacs[@]} -gt 1 ]]; then
  for f in "${flacs[@]}"; do
    samples=""; rate=""; title=""
    { read -r samples; read -r rate; IFS= read -r title; } < <($METAFLAC $UTFCHARS --show-total-samples --show-sample-rate --show-tag=TITLE "$f" 2>/dev/null)
    if ! [[ $samples =~ ^[1-9][0-9]*$ && $rate =~ ^[1-9][0-9]*$ ]]; then CUE_STARTS=(); CUE_TITLES=(); return; fi
    title="${title#*=}"; title="${title//[$'\t\r']/}"
    CUE_STARTS+=("$(( elapsed / 1000000 ))"); CUE_TITLES+=("$title")
    elapsed=$(( elapsed + samples * 1000000 / rate ))        # In millionths of a second, so that rounding can't build up
  done
  return
fi
while IFS=$'\t' read -r start title; do
  CUE_STARTS+=("$start"); CUE_TITLES+=("$title")
done < <($METAFLAC $UTFCHARS --show-tag=CUESHEET "${flacs[0]}" 2>/dev/null | LC_ALL=C awk '
  { gsub(/[\r\t]/, "") }
  $1 == "TRACK" { intrack = 1; title = ""; next }                                  # Anything before the first TRACK describes the whole recording
  intrack && $1 == "TITLE" { title = $0; sub(/^ *TITLE +/, "", title); sub(/^"/, "", title); sub(/" *$/, "", title); next }
  intrack && $1 == "INDEX" && $2 == "01" { split($3, t, ":"); print t[1] * 60 + t[2] "\t" title }')
if [[ ${#CUE_STARTS[@]} -gt 0 ]]; then return; fi
IFS= read -r title < <($METAFLAC $UTFCHARS --show-tag=TITLE "${flacs[0]}" 2>/dev/null); title="${title#*=}"; title="${title//[$'\t\r']/}"
IFS= read -r album < <($METAFLAC $UTFCHARS --show-tag=ALBUM "${flacs[0]}" 2>/dev/null); album="${album#*=}"; name="${album%(*}"
name="${name%"${name##*[! ]}"}"                                              # The recording's name: ALBUM without its final bracketed part
if [[ -z $title || ${title,,} == "${album,,}" || ${title,,} == "${name,,}" ]]; then return; fi
CUE_STARTS=(0); CUE_TITLES=("$title")
}

# wrap_title TEXT WIDTH LINES: wraps a track's title, at whole words, into no more than LINES lines of up to WIDTH characters, in the
# caller's title_lines array. Anything that still doesn't fit is cut from the last line, which then ends with an ellipsis.
function wrap_title {
local text="$1" width="$2" most="$3" line
title_lines=()
while [[ ${#text} -gt $width && ${#title_lines[@]} -lt $((most-1)) ]]; do
  line="${text:0:$((width+1))}"
  if [[ "$line" == *" "* ]]; then line="${line% *}"; else line="${text:0:$width}"; fi     # A single word wider than the line has to be split
  text="${text:${#line}}"; text="${text#"${text%%[! ]*}"}"
  title_lines+=("$line")
done
title_lines+=("$(fit_text "$text" "$width")")
}

# reserve_title_lines ROWS: sets CUE_LINES, the number of lines kept for track titles (3 at most). The performers come first: once they
# have been wrapped (in the caller's performers array), only what they leave of the ROWS lines they could have used is available. Room
# is kept for the longest title in the recording, whenever it is due, so that the performers needn't move as the titles change.
function reserve_title_lines {
local most=$(( $1 - ${#performers[@]} + 1 )) title
local -a title_lines
CUE_LINES=1
if [[ $most -gt 3 ]]; then most=3; fi
for title in "${CUE_TITLES[@]}"; do
  if [[ $CUE_LINES -ge $most ]]; then return; fi
  wrap_title "$title" 49 "$most"
  if [[ ${#title_lines[@]} -gt $CUE_LINES ]]; then CUE_LINES=${#title_lines[@]}; fi
done
}

# show_track_title SECONDS: shows the TITLE of the track being played that many seconds into the recording, on what is otherwise
# the blank line between the recording's name and its performers (CUE_ROW, set when those are displayed), and any further lines
# kept for it (CUE_LINES). Called about once a second during a play, so it only touches the screen when the track changes.
function show_track_title {
local i track=0
local -a title_lines
if [[ ${#CUE_STARTS[@]} -eq 0 ]]; then return; fi
for i in "${!CUE_STARTS[@]}"; do
  if [[ ${CUE_STARTS[$i]} -gt $1 ]]; then break; fi
  track=$i
done
if [[ $track -eq $CUE_SHOWING ]]; then return; fi
CUE_SHOWING=$track
tput sgr0; for ((i=0; i<CUE_LINES; i++)); do tput cup $((CUE_ROW + i)) 4; printf '%51s' ''; done
if [[ -z ${CUE_TITLES[$track]} ]]; then return; fi
wrap_title "${CUE_TITLES[$track]}" 49 "$CUE_LINES"
tput setaf "$INFOTEXT"; echo -en "\033[1m"                                                 # In bold, as the recording's name is: the note tells them apart
tput cup "$CUE_ROW" 4; printf '♪'
for i in "${!title_lines[@]}"; do tput cup $((CUE_ROW + i)) 6; printf '%s' "${title_lines[$i]}"; done     # Every line starts under the words, not the note
tput sgr0
}

# wrap_performers TEXT WIDTH ROWS: wraps TEXT into lines of up to WIDTH characters, in the caller's performers array. If that takes
# more than ROWS lines, the text is cut after the last whole performer that fits, and an ellipsis added: that is, at the last comma,
# not counting any in brackets. If the last two lines have no such comma, it is cut after the last whole word instead.
function wrap_performers {
local text line rows=$3 i depth=0 cut=-1 pos=0
performers=()
if [[ $rows -lt 1 ]]; then return; fi
readarray -t performers < <(echo "$1" | LC_ALL="$UTF8LOCALE" fmt -w "$2")
if [[ ${#performers[@]} -le $rows ]]; then return; fi
performers=("${performers[@]:0:$rows}")
printf -v text '%s ' "${performers[@]}"
for ((i=0; i<${#text}; i++)); do
  case ${text:$i:1} in
    "(" ) depth=$((depth+1));;
    ")" ) if [[ $depth -gt 0 ]]; then depth=$((depth-1)); fi;;
    "," ) if [[ $depth -eq 0 ]]; then cut=$i; fi;;
  esac
done
for i in "${!performers[@]}"; do                                             # Which line is the cut on? Lines after it go, and that one is shortened
  line="${performers[$i]}"
  if [[ $i -ge $((rows-2)) && $cut -ge $pos && $cut -lt $((pos + ${#line})) ]]; then
    performers=("${performers[@]:0:$i}" "${line:0:$((cut-pos))}…")
    return
  fi
  pos=$((pos + ${#line} + 1))
done
line="${performers[rows-1]}"
if [[ ${#line} -ge $2 && $line == *" "* ]]; then line="${line% *}"; fi          # No room for an ellipsis: drop a word
performers[rows-1]="${line%[,;:.]}…"
}
