#!/usr/bin/env bash
# ==============================================================================================================
# giofunctions.sh: Pure Bash functions for use by all other scripts
# ==============================================================================================================

# Every play run starts clean: a Terminate (or Autostop, Skip, Repeat) pressed during the last piece of an earlier run
# would otherwise still be lying about, and stop the new run before it plays anything
function clear_play_flags {
rm -f "$CONFDIR/txt/terminate.txt" "$CONFDIR/txt/autostop.txt" "$CONFDIR/txt/skip.txt" "$CONFDIR/txt/repeat.txt" "$CONFDIR/txt/pause.txt" "$CONFDIR/txt/rgflip-request.txt" "$CONFDIR/txt/scrub-request.txt" >/dev/null 2>&1
}

function pause_time_column {
# Databases created before pauses were timed lack the paused_at column: add it if missing (doing nothing if it's
# already there), so the remote control can resume the most recently paused recording. Likewise the jumped column: 1
# means that tracks had been jumped before the pause, so the play still mustn't be recorded when it is resumed
"${PROCONN[@]}" -e "alter table global_pauses add column if not exists paused_at datetime default null, add column if not exists jumped tinyint not null default 0" >/dev/null 2>&1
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

# load_track_titles FOLDER: loads the start time (in seconds) and title of each track in FOLDER into CUE_STARTS and CUE_TITLES (and
# the exact start time, fractions of a second included, into CUE_POINTS, for J to jump to). If
# there is one FLAC, they come from its embedded cuesheet or, if it has none, its TITLE tag, unless that only repeats the recording's
# name. If there are several, each is a track: its title is its TITLE tag, and it starts when those before it (in the order they are
# played) have finished. Otherwise, or if any of several doesn't say how long it is, both are left empty, which means "no track
# titles to show". The remote control (minig) has no room for one, so never loads any.
function load_track_titles {
local -a flacs=("$1"/*.flac)
local f start point title album name samples rate elapsed=0
CUE_STARTS=(); CUE_POINTS=(); CUE_TITLES=(); CUE_SHOWING=-1
if [[ $DIRECT_PLAY -eq 1 || ! -f ${flacs[0]} ]]; then return; fi
if [[ ${#flacs[@]} -gt 1 ]]; then
  for f in "${flacs[@]}"; do
    samples=""; rate=""; title=""
    { read -r samples; read -r rate; IFS= read -r title; } < <($METAFLAC $UTFCHARS --show-total-samples --show-sample-rate --show-tag=TITLE "$f" 2>/dev/null)
    if ! [[ $samples =~ ^[1-9][0-9]*$ && $rate =~ ^[1-9][0-9]*$ ]]; then CUE_STARTS=(); CUE_POINTS=(); CUE_TITLES=(); return; fi
    title="${title#*=}"; title="${title//[$'\t\r']/}"
    printf -v point '%d.%06d' $(( elapsed / 1000000 )) $(( elapsed % 1000000 ))
    CUE_STARTS+=("${point%.*}"); CUE_POINTS+=("$point"); CUE_TITLES+=("$title")
    elapsed=$(( elapsed + samples * 1000000 / rate ))        # In millionths of a second, so that rounding can't build up
  done
  return
fi
while IFS=$'\t' read -r point title; do
  CUE_STARTS+=("${point%.*}"); CUE_POINTS+=("$point"); CUE_TITLES+=("$title")
done < <($METAFLAC $UTFCHARS --show-tag=CUESHEET "${flacs[0]}" 2>/dev/null | LC_ALL=C awk '
  { gsub(/[\r\t]/, "") }
  $1 == "TRACK" { intrack = 1; title = ""; next }                                  # Anything before the first TRACK describes the whole recording
  intrack && $1 == "TITLE" { title = $0; sub(/^ *TITLE +/, "", title); sub(/^"/, "", title); sub(/" *$/, "", title); next }
  intrack && $1 == "INDEX" && $2 == "01" { split($3, t, ":"); printf "%d.%06d\t%s\n", t[1] * 60 + t[2], t[3] * 1000000 / 75, title }')
if [[ ${#CUE_STARTS[@]} -gt 0 ]]; then return; fi
IFS= read -r title < <($METAFLAC $UTFCHARS --show-tag=TITLE "${flacs[0]}" 2>/dev/null); title="${title#*=}"; title="${title//[$'\t\r']/}"
IFS= read -r album < <($METAFLAC $UTFCHARS --show-tag=ALBUM "${flacs[0]}" 2>/dev/null); album="${album#*=}"; name="${album%(*}"
name="${name%"${name##*[! ]}"}"                                              # The recording's name: ALBUM without its final bracketed part
if [[ -z $title || ${title,,} == "${album,,}" || ${title,,} == "${name,,}" ]]; then return; fi
CUE_STARTS=(0); CUE_POINTS=(0); CUE_TITLES=("$title")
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

# pick_track: J was pressed. Lists the recording's tracks, with the one after the track being played already chosen (or the last, if
# that is playing), and puts the position in the list of the one the user picks into JUMPTO: empty if they cancel. The music plays on
# meanwhile. --keep-tite puts the list on the terminal's alternate screen, where the notes editor goes too, so that the playing screen,
# album art included, is still there afterwards.
function pick_track {
local i title next=$(( CUE_SHOWING + 1 )) rows=${#CUE_STARTS[@]} chosen backtitle="Giocoso Track Selection"
local -a tracks=()
JUMPTO=""
if [[ $next -ge ${#CUE_STARTS[@]} ]]; then next=$(( ${#CUE_STARTS[@]} - 1 )); fi
for i in "${!CUE_STARTS[@]}"; do
  title="${CUE_TITLES[$i]}"; if [[ -z $title ]]; then title="Track $(( i + 1 ))"; fi
  title=$(fit_text "$title" 74)
  while [[ ${#title} -lt 74 ]]; do title+=" "; done                      # All the same length, or dialog would centre the list on the longest
  if [[ $i -eq $next ]]; then tracks+=("$i" "$title" ON); else tracks+=("$i" "$title" OFF); fi
done
if [[ $rows -gt 13 ]]; then rows=13; fi
if [[ -n $THISALBUM ]]; then backtitle+=" : $(fit_text "$THISALBUM" 75)"; fi     # The list hides the playing screen, so say which recording it is for
tput sgr0
chosen=$(dialog --keep-tite --no-tags --no-hot-list --default-item "$next" --backtitle "$backtitle" --title " Jump to Track " \
  --radiolist " " $(( rows + 7 )) 90 "$rows" "${tracks[@]}" 3>&1 1>&2 2>&3)
if [[ $? -eq 0 && $chosen =~ ^[0-9]+$ ]]; then JUMPTO=$chosen; fi
tput sgr0; tput civis
}

# jump_to_track: stops the music and starts it again, in the same play, from the start of the track in JUMPTO. The play cycle, Repeat
# and Autostop carry on as if nothing had happened, but JUMPED means that the play won't be recorded: not all of it will be heard.
function jump_to_track {
local start="${CUE_POINTS[$JUMPTO]}" f i path samples rate quote="'" escaped="'\\''"
local -a sink env=()
JUMPED=1
PID=$(pgrep -f "$FFNAME -stats_period 1"); if [[ -n $PID ]]; then kill -9 $PID 2>/dev/null; wait $PID 2>/dev/null; fi     # Looked up afresh: the music may have ended while the list was open
: > "$CONFDIR/txt/giocoso-tracklist.txt"                                  # The same list, but with each FLAC's length, so that ffmpeg can go straight to the track
for f in *.flac; do
  path="$PWD/$f"
  printf "file '%s'\n" "${path//$quote/$escaped}" >> "$CONFDIR/txt/giocoso-tracklist.txt"
  samples=""; rate=""; { read -r samples; read -r rate; } < <($METAFLAC --show-total-samples --show-sample-rate "$f" 2>/dev/null)
  if [[ $samples =~ ^[1-9][0-9]*$ && $rate =~ ^[1-9][0-9]*$ ]]; then
    LC_ALL=C awk -v s="$samples" -v r="$rate" 'BEGIN { printf "duration %.6f\n", s/r }' >> "$CONFDIR/txt/giocoso-tracklist.txt"
  fi
done
AF_FILTER="${AF_FILTER#adelay=2000:all=1}"; AF_FILTER="${AF_FILTER#,}"; if [[ -z $AF_FILTER ]]; then AF_FILTER="anull"; fi     # No silent lead-in this time
LEADIN=0

# The same sound outputs as every other play uses
if [[ $(uname -a) == *"Darwin"* ]]; then
  if [[ $FORCE_PULSE -eq 1 ]]; then env=("${PULSEENV[@]}"); sink=(pulse "default?async=1"); else sink=(audiotoolbox -); fi
elif [[ $(uname -a) == *"microsoft"* || $FORCE_PULSE -eq 1 ]]; then
  if [[ $FORCE_PULSE -eq 1 ]]; then env=("${PULSEENV[@]}"); fi
  sink=(pulse -)
else
  sink=(alsa "$AUDIODEVICE")
fi
"${env[@]}" $FFMPEG -stats_period 1 -f concat -safe 0 -ss "$start" -i "$CONFDIR/txt/giocoso-tracklist.txt" -af "$AF_FILTER" -max_muxing_queue_size 4096 -f "${sink[@]}" |& gawk -v RS="\r" -v FS='[= ]' 'NR > 1 && /time=/ {print $4; fflush("/dev/stdout")}' > "$CONFDIR/txt/playcounter.txt" &
PID=""
for i in {1..30}; do                                                      # Until it is running, the play would seem to have ended
  PID=$(pgrep -f "$FFNAME -stats_period 1"); if [[ -n $PID ]]; then break; fi
  sleep 0.1
done

DURATION=$(( DURATION + ${PLAY_OFFSET:-0} - ${CUE_STARTS[$JUMPTO]} ))     # As for a resumed play, what is left from here to the end
PLAY_OFFSET=${CUE_STARTS[$JUMPTO]}
DURATION_IN_HOURS=$(convert_from_secs $DURATION)
CUE_SHOWING=-1; POSITION_IN_STREAM_IN_SECS=0; unset ENDING_TIME
}

# read_arrow SECONDS [KEY]: waits that long, at most, for a key, unless KEY, its first character, has been read already. ARROW is then
# back or forward, or empty if it was some other key. Fails if none was pressed.
function read_arrow {
local key="$2" ch
ARROW=""
if [[ -z $key ]]; then read -t "$1" -rsN 1 key; fi
if [[ -z $key ]]; then return 1; fi
if [[ $key != $'\e' ]]; then return 0; fi
read -t 0.05 -rsN 1 ch; if [[ $ch != "[" && $ch != "O" ]]; then return 0; fi
while read -t 0.05 -rsN 1 ch; do if [[ $ch == [A-Za-z~] ]]; then break; fi; done      # The key itself is the last letter of the sequence
case $ch in C) ARROW=forward;; D) ARROW=back;; esac
return 0
}

# arrow_held DIRECTION: an arrow key was pressed. Is it being held down, and not just tapped, perhaps by accident? A key held down
# repeats quickly after its initial wait.
function arrow_held {
local repeats=0 now before=${EPOCHREALTIME/[.,]/}                  # In millionths of a second
while [[ $repeats -lt 2 ]]; do
  if ! read_arrow 0.7 || [[ $ARROW != "$1" ]]; then return 1; fi
  now=${EPOCHREALTIME/[.,]/}
  if [[ $(( now - before )) -le 250000 ]]; then repeats=$(( repeats + 1 )); else repeats=0; fi
  before=$now
done
return 0
}

# scrub_while_held DIRECTION: moves the caller's position (in seconds, from 0 to its limit) back or forward until the arrow key is let
# go. It moves in steps of 10 seconds, about ten or so a second, then of 30 seconds once it has been going for 2 seconds and of 60 once
# it has been going for 5. The position is shown, out of the caller's total, at the caller's at_played; if the caller gives an at_ending
# too, then the time at which the recording would end is shown there.
function scrub_while_held {
local direction="$1" step now last=0 held=0 shown ending finished main info
main=$(tput setaf "$MAINTEXT"); info=$(tput setaf "$INFOTEXT")     # Looked up once: this has to be quick
printf -v finished '%02d:%02d:%02d' $(( total / 3600 )) $(( total % 3600 / 60 )) $(( total % 60 ))
while true; do
  now=${EPOCHREALTIME/[.,]/}
  if [[ $(( now - last )) -ge 75000 ]]; then
    if [[ $(( now - last )) -gt 250000 ]]; then held=$now; fi      # Too long a gap for a key being held down: this is a new press, a tap to adjust the position
    step=10
    if [[ $(( now - held )) -ge 5000000 ]]; then step=60; elif [[ $(( now - held )) -ge 2000000 ]]; then step=30; fi
    if [[ $direction == forward ]]; then position=$(( position + step )); else position=$(( position - step )); fi
    if [[ $position -gt $limit ]]; then position=$limit; fi
    if [[ $position -lt 0 ]]; then position=0; fi
    last=$now
    printf -v shown '%02d:%02d:%02d' $(( position / 3600 )) $(( position % 3600 / 60 )) $(( position % 60 ))
    printf '%s' "$at_played$info$shown$main of $info$finished"
    if [[ -n $at_ending ]]; then printf -v ending '%(%T)T' $(( now / 1000000 + total - position )); printf '%s' "$at_ending$info$ending"; fi
    show_track_title "$position"
  fi
  if ! read_arrow 0.7; then break; fi                              # Longer than the wait before a held key starts to repeat, so this means it was let go
  if [[ -z $ARROW ]]; then break; fi                               # Some other key: carry on from here straight away
  if [[ $ARROW != "$direction" ]]; then direction=$ARROW; last=0; fi
done
}

# scrub DIRECTION (back or forward): the left or right arrow key was pressed in the session that is playing the music. If it is held
# down, the music stops and the time played moves back or forward, the track titles changing to suit; when it is let go, the music
# carries on from there. As with J, the play won't be recorded.
function scrub {
local total=$(( DURATION + ${PLAY_OFFSET:-0} )) position limit at_played at_ending="" REPLY
convert_to_secs "$(tail -n 20 "$CONFDIR/txt/playcounter.txt" 2>/dev/null | $GREPPROG -oE '[0-9]+:[0-9]+:[0-9]+' | tail -n 1)"     # The last time ffmpeg gave
position=$(( ${PLAY_OFFSET:-0} + REPLY - LEADIN )); if [[ $position -lt 0 ]]; then position=0; fi
limit=$(( total - 10 ))                                            # Always leave the last 10 seconds to play, so that the recording ends as usual
if [[ $1 == forward && $position -ge $limit ]]; then return; fi
if ! arrow_held "$1"; then return; fi                              # Until now, the music has been left alone
if [[ $DIRECT_PLAY -eq 0 ]]; then at_played=$(tput cup 2 73); at_ending=$(tput cup 3 73); else at_played=$(tput cup 17 12); fi
PID=$(pgrep -f "$FFNAME -stats_period 1"); if [[ -n $PID ]]; then kill -9 $PID 2>/dev/null; wait $PID 2>/dev/null; fi
scrub_while_held "$1"
play_from "$position"
}

# play_from SECONDS: carries on with the current play from that point in the recording. This is J's own code: as far as that is
# concerned, there is a track starting at exactly this point.
function play_from {
local -a CUE_STARTS=("$1") CUE_POINTS=("$1")
JUMPTO=0
if [[ $DIRECT_PLAY -eq 1 ]]; then trap '' SIGHUP; fi               # As in start_playback: a dropped connection mustn't stop the remote control's music
jump_to_track
if [[ $DIRECT_PLAY -eq 1 ]]; then trap minig_hangup SIGHUP; fi
SCRUBBED=1                                                         # From here on, giocount.sh shows the time played from the start of the recording...
ENDING_CHANGED=1                                                   # ...and tells the remote control straight away when it will now end
printf '%s %s\n' "$1" $(( PLAY_OFFSET + DURATION )) > "$CONFDIR/txt/playposition.txt"
}

# scrub_remotely DIRECTION: an arrow key was pressed in a remote control that is only watching another session play. That session says
# where it has got to in playposition.txt. The music plays on while the key is held down; when it is let go, that session is asked, in
# scrub-request.txt, to carry on from the new position. The recording's length goes with it, in case another has started meanwhile.
function scrub_remotely {
local position total limit at_played at_ending=""
local -a CUE_STARTS=()                                             # The remote control has no track titles to show
read -r position total 2>/dev/null < "$CONFDIR/txt/playposition.txt"
if ! [[ $position =~ ^[0-9]+$ && $total =~ ^[0-9]+$ ]]; then return; fi
limit=$(( total - 10 )); if [[ $1 == forward && $position -ge $limit ]]; then return; fi
if ! arrow_held "$1"; then return; fi
tput cup 21 4; tput setaf "$MAINTEXT"; echo -n "Moving to:"; at_played=$(tput cup 21 16)
scrub_while_held "$1"
tput cup 21 4; printf '%41s' ''
if [[ -f $CONFDIR/txt/playposition.txt ]]; then printf '%s %s\n' "$position" "$total" > "$CONFDIR/txt/scrub-request.txt"; fi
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
