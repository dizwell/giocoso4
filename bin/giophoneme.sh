#!/usr/bin/env bash
####################################################################
#
# giophoneme: A tool for managing the global_phoneme table and 
# thus allowing the user to tweak the pronunciation of composers 
# and compositions for pre-play announcements. Also to give the 
# user the ability to add new speech items or remove old ones. 
#
####################################################################

# Called with "user", it manages user_phonemes on the connected server. Called with "global" (offered only where Giocoso
# is a git clone), it manages the master list: this machine's own global_phonemes, whichever server is connected.
# It then calls itself with "master" to do the editing, between fetching from the connected server and sending back.

function fetch_master {
# Adds everything in the connected server's user_phonemes to the master list. An entry with a voice or a phoneme replaces
# the master's; a bare title is added only if the master lacks it. Also notes the names in that server's catalogue.
  "${PROCONN[@]}" -N -B -e "select distinct composer from global_recordings where composer is not null" > "$PHONCOMPOSERS" 2>/dev/null || return 1
  "${PROCONN[@]}" -N -B -e "select distinct $BARETITLE from global_recordings where composition is not null" > "$PHONCOMPOSITIONS" 2>/dev/null || return 1
  : > "$PHONFETCHED"
  if [[ $CONNECTEDTO == "$THISHOST" ]]; then return 0; fi
  "${PROCONN[@]}" -N -B -e "select phrase, voice, phoneme from user_phonemes" > "$PHONFETCHED" 2>/dev/null || return 1
  "${MASTERCONN[@]}" -e "create temporary table fetched_phonemes like global_phonemes;
    load data local infile '$PHONFETCHED' into table fetched_phonemes $LOADCOLUMNS;
    start transaction;
    insert into global_phonemes (phrase, voice, phoneme)
      select f.phrase, f.voice, f.phoneme from fetched_phonemes f
      on duplicate key update
        voice   = if(f.voice is null and f.phoneme is null, global_phonemes.voice,   f.voice),
        phoneme = if(f.voice is null and f.phoneme is null, global_phonemes.phoneme, f.phoneme);
    commit;" >/dev/null 2>&1
}

function send_master {
# Replaces the connected server's global_phonemes with the master list, and removes from its user_phonemes the entries
# that were fetched (not any that have arrived or been changed since). All or nothing: a failure changes neither table.
  local masterfile="$CONFDIR/tmp/phonmaster.txt" sendrc
  if [[ $CONNECTEDTO == "$THISHOST" ]]; then return 0; fi
  "${MASTERCONN[@]}" -N -B -e "select phrase, voice, phoneme from global_phonemes" > "$masterfile" 2>/dev/null && [[ -s $masterfile ]] || { rm -f "$masterfile"; return 1; }
  "${PROCONN[@]}" --local-infile=1 -e "create temporary table fetched_phonemes like user_phonemes;
    load data local infile '$PHONFETCHED' into table fetched_phonemes $LOADCOLUMNS;
    create temporary table master_phonemes like global_phonemes;
    load data local infile '$masterfile' into table master_phonemes $LOADCOLUMNS;
    start transaction;
    delete from global_phonemes;
    insert into global_phonemes (phrase, voice, phoneme) select phrase, voice, phoneme from master_phonemes;
    delete u from user_phonemes u join fetched_phonemes f on u.phrase = f.phrase and u.voice <=> f.voice and u.phoneme <=> f.phoneme;
    commit;" >/dev/null 2>&1
  sendrc=$?
  rm -f "$masterfile"
  return $sendrc
}

BARETITLE="trim(left(composition, char_length(composition) - locate('(', reverse(composition))))"
PHONCOMPOSERS="$CONFDIR/tmp/phoncomposers.txt" PHONCOMPOSITIONS="$CONFDIR/tmp/phoncompositions.txt" PHONFETCHED="$CONFDIR/tmp/phonfetched.txt"
LOADCOLUMNS="(phrase, @voice, @phoneme) set voice=nullif(@voice,'NULL'), phoneme=nullif(@phoneme,'NULL')"

if [[ $1 == "global" ]]; then
  # The same connection as Giocoso's own, but always to this machine's database
  MASTERCONN=("${PROCONN[@]}" --local-infile=1 -h 127.0.0.1 -P 3306)
  dialog --backtitle "Giocoso Announcement Management" --infobox "\nFetching new announcements from ${CONNECTEDTO:-the database server}..." 5 70
  # The server is brought up to date before editing starts, as well as afterwards, so that an old entry left behind there
  # by an interrupted session can never be fetched a second time and replace a newer one in the master list
  if ! fetch_master || ! send_master; then
    dialog --backtitle "Giocoso Announcement Management" --title " Connection Error " --msgbox "\nThe announcements on ${CONNECTEDTO:-the database server} and the master list on $THISHOST could not be brought together, so there is nothing to edit.\n\nCheck that both databases are running, then try again." 11 70
    return
  fi
  : > "$PHONFETCHED"
  source "$CONFDIR/bin/giophoneme.sh" master
  if ! send_master; then
    dialog --backtitle "Giocoso Announcement Management" --title " Connection Error " --msgbox "\nYour changes are safe in the master list on $THISHOST, but they could not be sent to $CONNECTEDTO.\n\nThey will be sent the next time you use this option." 11 70
  fi
  rm -f "$PHONFETCHED" "$PHONCOMPOSERS" "$PHONCOMPOSITIONS"
  return
elif [[ $1 == "master" ]]; then
  # Entries are edited here, but the names offered are those in the connected server's catalogue, noted by fetch_master
  PHONCONN=("${MASTERCONN[@]}")
  PHONEME_TABLE="global_phonemes"
  PHONBACK="Giocoso Announcement Management (master list on $THISHOST)"
  LOADNAMES="create temporary table server_composers like global_phonemes; load data local infile '$PHONCOMPOSERS' ignore into table server_composers (phrase); create temporary table server_compositions like global_phonemes; load data local infile '$PHONCOMPOSITIONS' ignore into table server_compositions (phrase);"
  COMPOSERNAMES="select phrase from server_composers"
  COMPOSITIONNAMES="select phrase from server_compositions"
else
  PHONCONN=("${PROCONN[@]}")
  PHONEME_TABLE="user_phonemes"
  PHONBACK="Giocoso Announcement Management"
  LOADNAMES=""
  COMPOSERNAMES="select distinct composer from global_recordings"
  COMPOSITIONNAMES="select distinct $BARETITLE from global_recordings"
fi

function speak_item {
# Says $2 in voice $1, exactly as an announcement would: the Mac's "say" with the stored voice, or on Linux
# espeak-ng with that voice's language (voice_to_lang, the same mapping announcements use)
if [[ $(uname -a) == *"Darwin"* ]]; then
  say -v "$1" -r $VSPEED "$2"
else
  voice_to_lang "$1"
  espeak-ng -m -v "$VOICELANG" -s "$VSPEED" "$2" 2>/dev/null
fi
}
	
# Composers and Compositions are only offered if this table has entries that match a composer, or a composition
# (without its trailing bracketed part), in the music database. Otherwise their lists would be empty, and choosing
# one would just drop back to the menu. Entries matching neither ("Fruit Salad") are still valid speech items.
PHON_COMPOSERS=$("${PHONCONN[@]}" -N -B -e "$LOADNAMES select count(*) from $PHONEME_TABLE where phrase in ($COMPOSERNAMES)" 2>/dev/null)
PHON_COMPOSITIONS=$("${PHONCONN[@]}" -N -B -e "$LOADNAMES select count(*) from $PHONEME_TABLE where phrase in ($COMPOSITIONNAMES)" 2>/dev/null)
MGMTOPTIONS=()
if [[ ${PHON_COMPOSERS:-0} -gt 0 ]]; then MGMTOPTIONS+=("composers" "Composers"); fi
if [[ ${PHON_COMPOSITIONS:-0} -gt 0 ]]; then MGMTOPTIONS+=("compositions" "Compositions"); fi
MGMTOPTIONS+=("new" "New speech item" "old" "Delete speech item")
RADIOITEMS=(); FIRSTITEM="ON"
for ((i=0; i<${#MGMTOPTIONS[@]}; i+=2)); do RADIOITEMS+=("${MGMTOPTIONS[i]}" "${MGMTOPTIONS[i+1]}" "$FIRSTITEM"); FIRSTITEM="OFF"; done

CHOICE=$(dialog --no-tags --backtitle "$PHONBACK" \
  --title " Select Management Option " \
  --radiolist "\nWhat do you want to manage?" 16 80 4 \
  "${RADIOITEMS[@]}" \
  3>&1 1>&2 2>&3)

DIALOGSTATUS=$?

if [[ $DIALOGSTATUS -ne 0 ]]; then
  return
fi

if [[ $CHOICE == "old" ]]; then

  LETTER=$(dialog --no-tags --backtitle "$PHONBACK" \
    --title " Select Initial Letter " \
    --radiolist "Select the initial letter of the speech item:" 22 50 16 \
    "A" "A" ON \
    "B" "B" OFF \
    "C" "C" OFF \
    "D" "D" OFF \
    "E" "E" OFF \
    "F" "F" OFF \
    "G" "G" OFF \
    "H" "H" OFF \
    "I" "I" OFF \
    "J" "J" OFF \
    "K" "K" OFF \
    "L" "L" OFF \
    "M" "M" OFF \
    "N" "N" OFF \
    "O" "O" OFF \
    "P" "P" OFF \
    "Q" "Q" OFF \
    "R" "R" OFF \
    "S" "S" OFF \
    "T" "T" OFF \
    "U" "U" OFF \
    "V" "V" OFF \
    "W" "W" OFF \
    "X" "X" OFF \
    "Y" "Y" OFF \
    "Z" "Z" OFF \
    "Other" "Other" OFF \
    3>&1 1>&2 2>&3)

  DIALOGSTATUS=$?

  if [[ $DIALOGSTATUS -ne 0 ]]; then
    return
  fi

  DIALOGFILE="$CONFDIR/tmp/phonemedelete.txt"

  if [[ $LETTER == "Other" ]]; then
    DELETEQUERY="select phrase
                 from $PHONEME_TABLE
                 where phrase regexp '^[^A-Za-z]'
                 order by phrase"
  else
    DELETEQUERY="select phrase
                 from $PHONEME_TABLE
                 where phrase like '$LETTER%'
                 order by phrase"
  fi

  "${PHONCONN[@]}" -N -B -e "$DELETEQUERY" |
  awk '{
    phrase=$0
    gsub(/\\/, "\\\\", phrase)
    gsub(/"/, "\\\"", phrase)
    print "\"" phrase "\""
    print "\"" phrase "\""
    print "OFF"
  }' > "$DIALOGFILE"

  DELETEITEMS=$(dialog --no-tags \
    --no-hot-list \
	--separate-output \
    --backtitle "$PHONBACK" \
    --title " Delete Speech Items " \
    --checklist "Select the speech items to delete:" \
    22 90 18 \
    --file "$DIALOGFILE" \
    3>&1 1>&2 2>&3)

  DIALOGSTATUS=$?

  if [[ $DIALOGSTATUS -ne 0 ]]; then
    return
  fi

  while IFS= read -r PHRASE; do
    [[ -z $PHRASE ]] && continue

    SQLPHRASE="${PHRASE//\'/\'\'}"

    "${PHONCONN[@]}" -N -B -e \
      "delete from $PHONEME_TABLE where phrase='$SQLPHRASE'" 2>/dev/null

  done <<< "$DELETEITEMS"

  return

fi

if [[ $CHOICE == "new" ]]; then

  PHRASE=""
  VOICE=""
  PHONEME=""

  while true; do

    NEWITEM=$(dialog --backtitle "$PHONBACK" \
      --title " New Speech Item " \
      --extra-button \
      --extra-label "Say" \
      --form "Enter the new speech item details:" 14 70 0 \
      "Phrase:"  1 1 "$PHRASE"  1 12 50 128 \
      "Voice:"   2 1 "$VOICE"   2 12 30 64 \
      "Phoneme:" 3 1 "$PHONEME" 3 12 50 256 \
      3>&1 1>&2 2>&3)

    DIALOGSTATUS=$?

    PHRASE=$(printf '%s\n' "$NEWITEM" | $SEDPROG -n '1p')
    VOICE=$(printf '%s\n' "$NEWITEM" | $SEDPROG -n '2p')
    PHONEME=$(printf '%s\n' "$NEWITEM" | $SEDPROG -n '3p')

    if [[ $DIALOGSTATUS -eq 3 ]]; then

      if [[ -n $PHONEME ]]; then
        SPEAKTEXT="$PHONEME"
      else
        SPEAKTEXT="$PHRASE"
      fi

      if [[ -n $VOICE ]]; then
        SPEAKVOICE="$VOICE"
      else
        SPEAKVOICE="Daniel"
      fi

      speak_item "$SPEAKVOICE" "$SPEAKTEXT"
      continue

    elif [[ $DIALOGSTATUS -eq 0 ]]; then

      SQLPHRASE="${PHRASE//\'/\'\'}"
      SQLVOICE="${VOICE//\'/\'\'}"
      SQLPHONEME="${PHONEME//\'/\'\'}"

      "${PHONCONN[@]}" -N -B -e "insert into $PHONEME_TABLE (phrase, voice, phoneme) values ('$SQLPHRASE', nullif('$SQLVOICE',''), nullif('$SQLPHONEME',''))" 2>/dev/null
      return

    else
      return
    fi

  done

fi

function pick_composition_letter {
# The A to Z selector for compositions. Returns non-zero if the user cancels.
  LETTER=$(dialog --no-tags --backtitle "$PHONBACK" \
    --title " Select Initial Letter " \
    --radiolist "\nSelect the first letter of the composition name:" 18 80 16 \
    "A" "A" ON \
    "B" "B" OFF \
    "C" "C" OFF \
    "D" "D" OFF \
    "E" "E" OFF \
    "F" "F" OFF \
    "G" "G" OFF \
    "H" "H" OFF \
    "I" "I" OFF \
    "J" "J" OFF \
    "K" "K" OFF \
    "L" "L" OFF \
    "M" "M" OFF \
    "N" "N" OFF \
    "O" "O" OFF \
    "P" "P" OFF \
    "Q" "Q" OFF \
    "R" "R" OFF \
    "S" "S" OFF \
    "T" "T" OFF \
    "U" "U" OFF \
    "V" "V" OFF \
    "W" "W" OFF \
    "X" "X" OFF \
    "Y" "Y" OFF \
    "Z" "Z" OFF \
    "Other" "Other" OFF \
    3>&1 1>&2 2>&3)

  return $?
}

if [[ $CHOICE == "compositions" ]]; then
  pick_composition_letter || return
fi

DIALOGFILE="$CONFDIR/tmp/phonemelist.txt"
LASTPHRASE=""
PROCESSFILTER=""

while true; do

  if [[ $CHOICE == "composers" ]]; then
	ITEMTEXT="Composer"  

    "${PHONCONN[@]}" -N -B -e "$LOADNAMES
    select gp.phrase, if(nullif(gp.phoneme,'') is not null or gp.voice is not null,1,0)
    from $PHONEME_TABLE gp
    where gp.phrase in (
      $COMPOSERNAMES
    )
    order by gp.phrase
    " |
    awk -F '\t' '{
      phrase=$1
      display=$1
      gsub(/\\/, "\\\\", phrase)
      gsub(/"/, "\\\"", phrase)
      if ($2 == 1) display=display " †"
      gsub(/\\/, "\\\\", display)
      gsub(/"/, "\\\"", display)
      print "\"" phrase "\""
      print "\"" display "\""
      print "OFF"
    }' > "$DIALOGFILE"

  elif [[ $LETTER == "Other" ]]; then

    "${PHONCONN[@]}" -N -B -e "$LOADNAMES
    select gp.phrase, if(nullif(gp.phoneme,'') is not null or gp.voice is not null,1,0)
    from $PHONEME_TABLE gp
    where gp.phrase regexp '^[^A-Za-z]'
    $PROCESSFILTER
    and gp.phrase in (
      $COMPOSITIONNAMES
    )
    order by gp.phrase
    " |
    awk -F '\t' '{
      phrase=$1
      if ($2 == 1)
        display=sprintf("%-72s", "† " substr($1,1,70))
      else
        display=sprintf("%-72s", "  " substr($1,1,70))
      gsub(/\\/, "\\\\", phrase)
      gsub(/"/, "\\\"", phrase)
      gsub(/\\/, "\\\\", display)
      gsub(/"/, "\\\"", display)
      print "\"" phrase "\""
      print "\"" display "\""
      print "OFF"
    }' > "$DIALOGFILE"

  else

    "${PHONCONN[@]}" -N -B -e "$LOADNAMES
    select gp.phrase, if(nullif(gp.phoneme,'') is not null or gp.voice is not null,1,0)
    from $PHONEME_TABLE gp
    where gp.phrase like '$LETTER%'
    $PROCESSFILTER
    and gp.phrase in (
      $COMPOSITIONNAMES
    )
    order by gp.phrase
    " |
    awk -F '\t' '{
      phrase=$1
      if ($2 == 1)
        display=sprintf("%-72s", "† " substr($1,1,70))
      else
        display=sprintf("%-72s", "  " substr($1,1,70))
      gsub(/\\/, "\\\\", phrase)
      gsub(/"/, "\\\"", phrase)
      gsub(/\\/, "\\\\", display)
      gsub(/"/, "\\\"", display)
      print "\"" phrase "\""
      print "\"" display "\""
      print "OFF"
    }' > "$DIALOGFILE"

  fi

  if [[ $CHOICE == "compositions" && ! -s $DIALOGFILE && -n $PROCESSFILTER ]]; then
    dialog --backtitle "$PHONBACK" --title " Nothing to show " --msgbox "\nEvery composition beginning with $LETTER has already been processed.\n\nPress OK to see them all." 10 70
    PROCESSFILTER=""; LASTPHRASE=""
    continue
  fi

  if [[ $CHOICE == "compositions" && ! -s $DIALOGFILE ]]; then
    if [[ $LETTER == "Other" ]]; then STARTWORD="anything other than a letter"; else STARTWORD="$LETTER"; fi
    dialog --backtitle "$PHONBACK" --title " Nothing to show " --msgbox "\nThere are no compositions beginning with $STARTWORD in your pronunciation list.\n\nPress OK to choose another letter." 10 70
    PROCESSFILTER=""; LASTPHRASE=""
    pick_composition_letter || return
    continue
  fi

  if [[ $CHOICE == "compositions" ]]; then
	  ITEMTEXT="Composition"

    if [[ -z $PROCESSFILTER ]]; then
      FILTERBUTTON="Only Non-Processed"
    else
      FILTERBUTTON="Show All"
    fi

    if [[ -n $LASTPHRASE ]]; then
      CHOSENPHRASE=$(dialog --no-tags \
        --no-hot-list \
        --backtitle "$PHONBACK - Press ESC to return to the main menu" \
        --title " Select $ITEMTEXT " \
        --default-item "$LASTPHRASE" \
        --extra-button \
        --extra-label "$FILTERBUTTON" \
        --radiolist "\nSelect the $ITEMTEXT name whose pronunciation you want to check:" \
        22 90 18 \
        --file "$DIALOGFILE" \
        3>&1 1>&2 2>&3)
    else
      CHOSENPHRASE=$(dialog --no-tags \
        --no-hot-list \
        --backtitle "$PHONBACK - Press ESC to return to the main menu" \
        --title " Select $ITEMTEXT " \
        --extra-button \
        --extra-label "$FILTERBUTTON" \
        --radiolist "\nSelect the $ITEMTEXT name whose pronunciation you want to check:" \
        22 90 18 \
        --file "$DIALOGFILE" \
        3>&1 1>&2 2>&3)
    fi

  else

    if [[ -n $LASTPHRASE ]]; then
      CHOSENPHRASE=$(dialog --no-tags \
        --backtitle "$PHONBACK - Press ESC to return to the main menu" \
        --title " Select $ITEMTEXT " \
        --default-item "$LASTPHRASE" \
        --radiolist "\nSelect the $ITEMTEXT name whose pronunciation you want to check:" \
        22 90 18 \
        --file "$DIALOGFILE" \
        3>&1 1>&2 2>&3)
    else
      CHOSENPHRASE=$(dialog --no-tags \
        --backtitle "$PHONBACK - Press ESC to return to the main menu" \
        --title " Select $ITEMTEXT " \
        --radiolist "\nSelect the $ITEMTEXT name whose pronunciation you want to check:" \
        22 90 18 \
        --file "$DIALOGFILE" \
        3>&1 1>&2 2>&3)
    fi

  fi

  DIALOGSTATUS=$?

  if [[ $CHOICE == "compositions" && $DIALOGSTATUS -eq 3 ]]; then
    if [[ -z $PROCESSFILTER ]]; then
      PROCESSFILTER="and nullif(gp.phoneme,'') is null and gp.voice is null"
      LASTPHRASE=""
    else
      PROCESSFILTER=""
    fi
    continue
  fi

  if [[ $DIALOGSTATUS -ne 0 ]]; then
    return
  fi

  if [[ -z $CHOSENPHRASE ]]; then
    continue
  fi

  LASTPHRASE="$CHOSENPHRASE"
  COMPOSER="$CHOSENPHRASE"

  SQLCOMPOSER="${COMPOSER//\'/\'\'}"

  SPOKENTEXT=$("${PHONCONN[@]}" -N -B -e \
    "select ifnull(nullif(phoneme,''),phrase) from $PHONEME_TABLE where phrase='$SQLCOMPOSER'" 2>/dev/null)

  SOUNDVOICE=$("${PHONCONN[@]}" -N -B -e \
    "select ifnull(voice,'Daniel') from $PHONEME_TABLE where phrase='$SQLCOMPOSER'" 2>/dev/null)

  while true; do
    speak_item "$SOUNDVOICE" "$SPOKENTEXT" &

    dialog --backtitle "$PHONBACK - Press ESC to return to the main menu" \
      --title " Composer Pronunciation " \
      --yes-label "Good" \
      --no-label "Bad" \
      --extra-button \
      --extra-label "Select Voice" \
      --yesno "\nWas this an acceptable pronunciation of:\n\n$COMPOSER" 10 60

    DIALOGSTATUS=$?

    if [[ $DIALOGSTATUS -eq 0 ]]; then

      SQLSPOKENTEXT="${SPOKENTEXT//\'/\'\'}"

      if [[ $SOUNDVOICE == "Daniel" ]]; then
        "${PHONCONN[@]}" -N -B -e "update $PHONEME_TABLE set phoneme='$SQLSPOKENTEXT', voice=null where phrase='$SQLCOMPOSER'" 2>/dev/null

      elif [[ $SPOKENTEXT == "$COMPOSER" ]]; then
        "${PHONCONN[@]}" -N -B -e "update $PHONEME_TABLE set phoneme=null, voice='$SOUNDVOICE' where phrase='$SQLCOMPOSER'" 2>/dev/null

      else
        "${PHONCONN[@]}" -N -B -e "update $PHONEME_TABLE set phoneme='$SQLSPOKENTEXT', voice='$SOUNDVOICE' where phrase='$SQLCOMPOSER'" 2>/dev/null
      fi

      break

    elif [[ $DIALOGSTATUS -eq 1 ]]; then

      ALTERNATIVE="$SPOKENTEXT"

      while true; do
        ALTERNATIVE=$(dialog --backtitle "$PHONBACK - Press ESC to return to the main menu" \
          --title " Alternative Pronunciation " \
          --extra-button \
          --extra-label "Say" \
          --no-cancel \
          --inputbox "\nType an alternative pronunciation for:\n\n$COMPOSER" 12 60 "$ALTERNATIVE" \
          3>&1 1>&2 2>&3)

        ALTSTATUS=$?

        if [[ $ALTSTATUS -eq 3 ]]; then
          speak_item "$SOUNDVOICE" "$ALTERNATIVE"
          continue

        elif [[ $ALTSTATUS -eq 0 ]]; then
          SPOKENTEXT="$ALTERNATIVE"
          break

        elif [[ $ALTSTATUS -eq 255 ]]; then
          return
        fi
      done

      continue

    elif [[ $DIALOGSTATUS -eq 3 ]]; then

        SELECTEDVOICE=$(dialog --no-tags \
          --backtitle "$PHONBACK - Press ESC to return to the pronunciation form" \
          --title " Select Voice " \
          --radiolist "Select the voice to use:" 18 60 10 \
          "Daniel" "Daniel - English" ON \
          "Anna" "Anna - German" OFF \
		  "Thomas" "Thomas - French" OFF \
		  "Alice" "Alice - Italian" OFF \
		  "Mónica" "Mónica - Spanish" OFF \
		  "Milena" "Milena - Russian" OFF \
		  "Ellen" "Ellen - Belgian" OFF \
          "Zosia" "Zosia - Polish" OFF \
          "Zuzana" "Zuzana - Czech" OFF \
          "Alva" "Alva - Danish/Swedish" OFF \
          "Satu" "Satu - Finnish" OFF \
	      "Joana" "Joana - Portuguese" OFF \
          "Melina" "Melina - Greek" OFF \
          "Tünde" "Tünde - Hungarian" OFF \
		  "Kyoko" "Kyoko - Japanese" OFF \
          "Tingting" "Tingting - Chinese" OFF \
          "Yelda" "Yelda - Turkish" OFF \
          3>&1 1>&2 2>&3)

      VOICESTATUS=$?

      if [[ $VOICESTATUS -eq 0 && -n $SELECTEDVOICE ]]; then
        SOUNDVOICE="$SELECTEDVOICE"

        if [[ $SPOKENTEXT == "$COMPOSER" ]]; then
          SPOKENTEXT="$COMPOSER"
        fi

        continue
      fi

    elif [[ $DIALOGSTATUS -eq 255 ]]; then
      return
    fi

  done

done