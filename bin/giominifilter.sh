#!/usr/bin/env bash
####################################################################
#
# giominifilter: routine for displaying a small form into which
# various music filters are prompted for, permitting minig to do
# non-default plays
#
####################################################################
function prompt_filter {
if ! [[ -d $CONFDIR/tmp ]]; then mkdir -p "$CONFDIR/tmp" 2>/dev/null; fi
FILENAME="$CONFDIR/tmp/musicfilter.txt"

if ! [[ -f $FILENAME ]]; then
  touch "$FILENAME"
fi

# G57: the form opens holding the last filter used since minig was started (MINILASTFILTER, a shell variable, so it
# is forgotten when minig is left): F then Enter repeats it. The Clear button empties every field
while true; do
  dialog --extra-button --extra-label "Clear" --backtitle "Music Selection by Filter" --title " Selection criteria: " --form " " 11 45 0 \
  "Composer" 1 1  "${MINILASTFILTER[0]}" 1 16 20 0 \
  "Composition" 2 1  "${MINILASTFILTER[1]}" 2 16 20 0 \
  "Genre" 3 1 "${MINILASTFILTER[2]}" 3 16 20 0 \
  "Unplayed (Y/N)" 4 1 "${MINILASTFILTER[3]}" 4 16 2 1 \
  2>"$CONFDIR/tmp/musicfilter.txt"
  DIALOGSTATUS=$?
  if [[ $DIALOGSTATUS -eq 3 ]]; then unset MINILASTFILTER; continue; fi    # Clear: empty every field and show the form again
  break
done

if [[ $DIALOGSTATUS -eq 0 ]]; then
  CANCELLED=0
  readarray -t musicfilter < "$CONFDIR/tmp/musicfilter.txt" 2>/dev/null
  MINILASTFILTER=("${musicfilter[@]}")
else
  CANCELLED=1
fi

if [[ $CANCELLED -eq 0 ]]; then
  ARTLIST="${musicfilter[0]}"
  ALBLIST="${musicfilter[1]}"
  GENRELIST="${musicfilter[2]}"
  UNPLAYEDWRKS="${musicfilter[3]}"

  # If a specific composer was requested, handle it
  # -----------------------------------------------------------------------------
  if [[ ! -z $ARTLIST ]]; then
    ARTLIST=$(echo "$ARTLIST" | $SEDPROG "s/'/\'\'/g" 2>/dev/null | $SEDPROG "s/;//g" 2>/dev/null)
    ARTSQL="lower(COMPOSER) like '%${ARTLIST,,}%'"
  else
    ARTSQL="1=1"
  fi

  # If a specific composition was requested, handle it. As in the full player, the artist and year in the last brackets aren't searched
  # -----------------------------------------------------------------------------
  if [[ ! -z $ALBLIST ]]; then
    ALBLIST=$(echo "$ALBLIST" | $SEDPROG "s/'/\'\'/g" 2>/dev/null | $SEDPROG "s/;//g" 2>/dev/null)
    ALBSQL="lower(left(COMPOSITION, char_length(COMPOSITION) - locate('(', reverse(COMPOSITION)))) like '%${ALBLIST,,}%'"
  else
    ALBSQL="1=1"
  fi

  # If a specific genre was requested, handle it
  # -----------------------------------------------------------------------------
  if [[ ! -z $GENRELIST ]]; then
    GENRELIST=$(echo "$GENRELIST" | $SEDPROG "s/'/\'\'/g" 2>/dev/null | $SEDPROG "s/;//g" 2>/dev/null)
    DISPLAYGENRELIST="$GENRELIST"
    GENRESQL="lower(GENRE) like '%${GENRELIST,,}%'"
  else
    GENRESQL="1=1"
  fi

  if [[ ${UNPLAYEDWRKS,,} == y ]]; then
    UNPLAYEDWORKSQL="rechashvalue not in (select rechashvalue from global_plays)"
  else
    UNPLAYEDWORKSQL="1=1"
  fi

  SQLSTMT="select concat('"$FILEPREFIX"',filesuffix) as DIRNAME from global_recordings where 1=1"
  ORDERSTMT="order by rand()"

  if [[ ! $ARTSQL == 1=1 ]]; then SQLSTMT="$SQLSTMT and $ARTSQL"; fi
  if [[ ! $ALBSQL == 1=1 ]]; then SQLSTMT="$SQLSTMT and $ALBSQL"; fi
  if [[ ! $GENRESQL == 1=1 ]]; then SQLSTMT="$SQLSTMT and $GENRESQL"; fi
  if [[ ! $UNPLAYEDWORKSQL == 1=1 ]]; then SQLSTMT="$SQLSTMT and $UNPLAYEDWORKSQL"; fi

  # G72: nothing added to the "where", so the form didn't ask for anything: do a default play instead, just as P does
  if [[ $SQLSTMT == *" where 1=1" ]]; then FILTEREMPTY=1; rm -f "$CONFDIR/tmp/musicfilter.txt" 2>/dev/null; return; fi

  SQLSTMT="$SQLSTMT $ORDERSTMT"
  SQLSTMT="${SQLSTMT/where and/where}"        # Needed to deal with syntactical difficulties when partial combinations of filters are supplied
  SQLSTMT="${SQLSTMT/where  and/where}"       # Needed to deal with syntactical difficulties when partial combinations of filters are supplied

  DIRBASE=$("${PROCONN[@]}" -N -e "$SQLSTMT" 2>/dev/null)

  # The results of the query might contain many candidate folders. We should check all of them exist and contain FLACs before
  # creating a results set that can be played. If folders are non-existent or don't contain FLACs, don't add them to VALIDDIRS.
  # Otherwise, VALIDDIRS becomes our candidate playlist
  unset VALIDDIRS; FOLDERCOUNT=1; MAXFOLDER=$(echo "$DIRBASE" | wc -l)
  while IFS= read -r FOLDER; do
    tput civis; tput cup 25 2; echo -e "Checking candidate folders... $FOLDERCOUNT / $MAXFOLDER"
    if [[ -z $FOLDER ]]; then
      :
    elif [[ ! -d $FOLDER ]]; then
      :
    else
      # There is a result, it exists on disk... does it contain flacs?
      if ! compgen -G "$FOLDER/*.flac" >/dev/null; then
        :
      else
        VALIDDIRS="$VALIDDIRS"$'\n'"$FOLDER"
      fi
    fi
  ((FOLDERCOUNT++))
  done <<< "$DIRBASE"

  rm -f "$CONFDIR/tmp/musicfilter.txt" 2>/dev/null
  echo "$VALIDDIRS" > "$CONFDIR/txt/searchfilter.txt"

  $SEDPROG -i '/^[[:space:]]*$/d' "$CONFDIR/txt/searchfilter.txt" 2>/dev/null      # Remove blank line from top of file list, should there be one
  $SEDPROG -i '/concat(/d' "$CONFDIR/txt/searchfilter.txt" 2>/dev/null             # Remove query from top of file list, should it get into there

  sleep .4
fi
}

function play_filter {
clear_play_flags                                           # A fresh run: no Terminate, Autostop, Skip or Repeat left over from the last one
MAXLOOPS=0; PLAYS=1
MAXLOOPS=$(cat "$CONFDIR/txt/searchfilter.txt" | wc -l)

if [[ $MAXLOOPS -eq 0 ]]; then
  clear	
  tput cup 13 4; tput setaf "$ALERT"; echo -en "Nothing selected to play!"
  tput cup 14 4; tput setaf "$ALERT"; read -p "Press a key to continue."
fi
INVALIDFLAC=0                                              # A fresh run: no invalid FLAC found yet
MINIGPLAYING=1                                             # A run is under way: a dropped connection now lets it carry on (see minig_hangup)
while [[ $PLAYS -le $MAXLOOPS ]]; do 
  TOTALDUR=0; duration=0
  PLAYDIR=$($SEDPROG "${PLAYS}q;d" "$CONFDIR/txt/searchfilter.txt" 2>/dev/null); DIRBASE="$PLAYDIR"
  compute_duration
  clearscreen
  if [[ -f  $CONFDIR/txt/autostop.txt ]]; then
    PLAYS=$((MAXLOOPS+1))
    rm -f "$CONFDIR/txt/autostop.txt" >/dev/null 2>&1
    rm -rf "$CONFDIR/txt/searchfilter.txt" 2>/dev/null
    break
  fi

  if [[ -f  $CONFDIR/txt/terminate.txt ]]; then
    PLAYS=$((MAXLOOPS+1))
    rm -f "$CONFDIR/txt/terminate.txt" >/dev/null 2>&1
    rm -rf "$CONFDIR/txt/searchfilter.txt" 2>/dev/null
    break
  fi

  if [[ -f  $CONFDIR/txt/skip.txt ]]; then
    rm -f "$CONFDIR/txt/skip.txt" >/dev/null 2>&1
  fi
    
  if [[ $(uname -a) == *"Darwin"* ]]; then 
    echo -ne "\033]0; $TERMTITLE \007"
  else
    echo -en "\033]0; $TERMTITLE \007\c"
  fi
    
  play_music
  if [[ $INVALIDFLAC -eq 1 ]]; then break; fi                # An invalid FLAC was found: stop the whole run, as the message says
  ((PLAYS++))

  if [[ -f  $CONFDIR/txt/repeat.txt ]]; then
    rm -f "$CONFDIR/txt/repeat.txt"; PLAYS=$((PLAYS-1))
  fi
done
rm -rf "$CONFDIR/txt/searchfilter.txt" 2>/dev/null
MINIGPLAYING=0
if [[ $LOSTTERMINAL -eq 1 ]]; then exit_program; fi       # The connection went during the run, which is now over: with no screen to return to, quit
}

# Executable code starts here
# ================================================================================
unset SQLSTMT; FILTEREMPTY=0
prompt_filter
if [[ $FILTEREMPTY -eq 1 ]]; then
  source "$CONFDIR/bin/giomplay.sh"
elif [[ $CANCELLED -eq  0 ]]; then
  play_filter
fi

# Reset terminal titlebar
if [[ $(uname -a) == *"Darwin"* ]]; then 
  echo -ne "\033]0; Giocoso \007"
else
  echo -en "\033]0; Giocoso \007\c"
fi