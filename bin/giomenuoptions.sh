#!/usr/bin/env bash
####################################################################
#
# A function to write various menu options onto the screen
#
####################################################################
SPACER="      "
escape_char=$(printf "\u1b")

# Check to see if ffmpeg is already running
####################################################################
FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" 2>/dev/null | $GREPPROG -v $GREPPROG 2>/dev/null | wc -l)     
####################################################################
  if [[ $1 == play && $FFMPEGCOUNT -eq 0 ]]; then	  
    # Check to see if any global pauses exist and flash a message about them if so
	# ======================================================================================================
	RESUMPTION=$("${PROCONN[@]}" -N -B -e "select count(*) from global_pauses")
	if [[ $RESUMPTION -ne 0 ]]; then 
	  tput cup 19 7; tput setaf 10; echo -en '\e[5mThere are paused plays\e[0m\n'
	  tput cup 20 7; tput setaf 10; echo -en '\e[5mPress [Spacebar] to resume\e[0m\n'
	fi	
	
    # ======================================================================================================
    tput cup  5 4
    tput setaf $HOTKEY; echo -en "\e[7mPlay\e[0m"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "D"; tput setaf $DRAWLINES; echo -en "atabase"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "R"; tput setaf $DRAWLINES; echo -en "eports"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "A"; tput setaf $DRAWLINES; echo -en "dministration"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "Q"; tput setaf $DRAWLINES; echo -en "uit"
    # ======================================================================================================
    tput cup  8 4; tput setaf $MAINTEXT; echo -e "1) Play music with defaults"
    tput cup  9 4;                       echo -e "2) Play music from selection filters"
    tput cup 10 4;                       echo -e "3) Play music in specified folder"
    tput cup 11 4;                       echo -e "4) Play music by advanced SQL selection"
    tput cup 12 4;                       echo -e "5) Play music from a playlist"
    tput cup 13 4;                       echo -e "6) Resume a paused play"
	tput cup 14 4;                       echo -e "7) Delete stored queries"
    tput cup 22 4; tput setaf $ALERT;    echo -e "X) Exit the program"
  
    until [[ $option == q ]]; do
      tput cup 25 4; tput setaf $MAINTEXT; echo -n "Type a menu item: "; tput setaf $SPINNER;
      tput cup 25 24; tput cvvis; 
	  IFS= read -n 1 -s -r option
      if [[ $option == $'\e' ]]; then
        seq="$option"
        while read -rsn1 -t 0.001 ch; do
          seq+="$ch"
        done
        option="$seq"
      fi
      case $option in
		" ") FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l); if [[ $FFMPEGCOUNT -eq 0 ]]; then source "$CONFDIR/bin/gioglobresume.sh"; { MENUNEXT=play; break; }; fi;;
        "" ) FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l); if [[ $FFMPEGCOUNT -eq 0 ]]; then source "$CONFDIR/bin/gioplay.sh" default; { MENUNEXT=play; break; }; fi;;
        1 ) FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l); if [[ $FFMPEGCOUNT -eq 0 ]]; then source "$CONFDIR/bin/gioplay.sh" default; { MENUNEXT=play; break; }; fi;;
        2 ) FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l); if [[ $FFMPEGCOUNT -eq 0 ]]; then source "$CONFDIR/bin/gioplay.sh" filter; { MENUNEXT=play; break; }; fi;;
        3 ) FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l); if [[ $FFMPEGCOUNT -eq 0 ]]; then source "$CONFDIR/bin/gioplay.sh" direct; { MENUNEXT=play; break; }; fi;;
        4 ) FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l); if [[ $FFMPEGCOUNT -eq 0 ]]; then source "$CONFDIR/bin/gioplay.sh" sql; { MENUNEXT=play; break; }; fi;;
        5 ) FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l); if [[ $FFMPEGCOUNT -eq 0 ]]; then source "$CONFDIR/bin/gioplay.sh" playlist; { MENUNEXT=play; break; }; fi;;
        6 ) FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l); if [[ $FFMPEGCOUNT -eq 0 ]]; then source "$CONFDIR/bin/gioglobresume.sh"; { MENUNEXT=play; break; }; fi;;
		7 ) source "$CONFDIR/bin/gioqrydel.sh"; { MENUNEXT=play; break; };;
        P|p ) clear; { MENUNEXT=play; break; };;
        D|d ) clear; { MENUNEXT=database; break; };;
        R|r ) clear; { MENUNEXT=reports; break; };;
        A|a ) clear; { MENUNEXT="admin"; break; };;
        Q|q|X|x ) option=q; clear; tput cvvis; reset;;
        $'\e[D') { MENUNEXT=quit; break; };;
        $'\e[C') { MENUNEXT=database; break; };;
      esac
    done
  elif [[ $1 == play && $FFMPEGCOUNT -ne 0 ]]; then
    # ======================================================================================================
    tput cup  5 4
    tput setaf $HOTKEY; echo -en "\e[7mPlay\e[0m"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "D"; tput setaf $DRAWLINES; echo -en "atabase"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "R"; tput setaf $DRAWLINES; echo -en "eports"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "A"; tput setaf $DRAWLINES; echo -en "dministration"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "Q"; tput setaf $DRAWLINES; echo -en "uit"
    # ======================================================================================================
    tput cup  8 4; tput setaf $INFOTEXT;  echo "Music already playing in another session..."
    tput cup 22 4; tput setaf $ALERT;    echo -e "X) Exit the program"
    
  until [[ $option == q ]]; do
    tput cup 25 4; tput setaf $MAINTEXT; echo -n "Type a menu item: "; tput setaf $SPINNER;
    tput cup 25 24; tput cvvis; read -n 1 -s -r option
    if [[ $option == $'\e' ]]; then
      seq="$option"
      while read -rsn1 -t 0.001 ch; do
        seq+="$ch"
      done
      option="$seq"
    fi
    case $option in
      P|p ) clear; { MENUNEXT=play; break; };;
      D|d ) clear; { MENUNEXT=database; break; };;
      R|r ) clear; { MENUNEXT=reports; break; };;
      A|a ) clear; { MENUNEXT="admin"; break; };;
      Q|q|X|x ) option=q; clear; tput cvvis; reset;;
      $'\e[D') { MENUNEXT=quit; break; };;
      $'\e[C') { MENUNEXT=database; break; };;
    esac
  done 
  elif [[ $1 == database ]]; then
    # ======================================================================================================
    tput cup  5 4
    tput setaf $HOTKEY; echo -en "P"; tput setaf $DRAWLINES; echo -en "lay"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "\e[7mDatabase\e[0m"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "R"; tput setaf $DRAWLINES; echo -en "eports"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "A"; tput setaf $DRAWLINES; echo -en "dministration"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "Q"; tput setaf $DRAWLINES; echo -en "uit"
    # ======================================================================================================
    tput cup  8 4; tput setaf $MAINTEXT; echo "1) Fast Scan for new recordings"
    tput cup  9 4;                       echo "2) Full Scan all recordings"
    tput cup 10 4;                       echo "3) Copy core tables between databases"
	tput cup 11 4;                       echo "4) Backup the database"
	tput cup 12 4;                       echo "5) Restore the database"
    tput cup 13 4;                       echo "6) View all recording notes"
	tput cup 14 4;                       echo "7) Clear all recording pauses"
	tput cup 15 4; 						 echo "8) Manage the announcements engine"
	if [[ -d "$CONFDIR/.git" ]]; then tput cup 16 4;                       echo "9) Administer global_phonemes (master list)"; fi
    tput cup 22 4; tput setaf $ALERT;    echo -e "X) Exit the program"
  
    until [[ $option == q ]]; do
      tput cup 25 4; tput setaf $MAINTEXT; echo -n "Type a menu item: "; tput setaf $SPINNER;
      tput cup 25 24; tput cvvis; read -n 1 -s -r option
      if [[ $option == $'\e' ]]; then
        seq="$option"
        while read -rsn1 -t 0.001 ch; do
          seq+="$ch"
        done
        option="$seq"
      fi
      case $option in
      "" ) source "$CONFDIR/bin/giorefreshdb.sh" NODIR fast; { MENUNEXT=database; break; };;      # Enter does what item 1 does, as on the other menus
      1 ) source "$CONFDIR/bin/giorefreshdb.sh" NODIR fast; { MENUNEXT=database; break; };;
      2 ) source "$CONFDIR/bin/giorefreshdb.sh" NODIR full; { MENUNEXT=database; break; };;
      3 ) source "$CONFDIR/bin/giobkpdb.sh" move; { MENUNEXT=database; break; };;
      4 ) source "$CONFDIR/bin/giobkpdb.sh" backup; { MENUNEXT=database; break; };;
      5 ) source "$CONFDIR/bin/giobkpdb.sh" restore; { MENUNEXT=database; break; };;
      6 ) source "$CONFDIR/bin/gioretnote.sh" view_any; { MENUNEXT=database; break; };;
	  7 ) dialog --backtitle "Giocoso Pauses" --yesno "Clear ALL paused recordings?\n\nThis cannot be undone." 9 60
          if [[ $? -eq 0 ]]; then
            "${PROCONN[@]}" -e "delete from global_pauses"
            dialog --stdout --backtitle "Giocoso Pauses" --msgbox "All recording pauses have now been cleared." 8 80
          fi
          { MENUNEXT=database; break; };;
	  8 ) source "$CONFDIR/bin/giophoneme.sh" user; { MENUNEXT=database; break; };;
  	  9 ) if [[ -d "$CONFDIR/.git" ]]; then source "$CONFDIR/bin/giophoneme.sh" global; { MENUNEXT=database; break; }; fi;;
      P|p ) clear; { MENUNEXT=play; break; };;
      D|d ) clear; { MENUNEXT=database; break; };;
      R|r ) clear; { MENUNEXT=reports; break; };;
      A|a ) clear; { MENUNEXT="admin"; break; };;
      Q|q|X|x ) option=q; clear; tput cvvis; reset;;
      $'\e[D') { MENUNEXT=play; break; };;
      $'\e[C') { MENUNEXT=reports; break; };;
      esac
    done
    
  elif [[ $1 == reports ]]; then
    # ======================================================================================================
    tput cup  5 4
    tput setaf $HOTKEY; echo -en "P"; tput setaf $DRAWLINES; echo -en "lay"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "D"; tput setaf $DRAWLINES; echo -en "atabase"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "\e[7mReports\e[0m"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "A"; tput setaf $DRAWLINES; echo -en "dministration"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "Q"; tput setaf $DRAWLINES; echo -en "uit"
    # ======================================================================================================
    tput cup  8 4; tput setaf $MAINTEXT; echo -e "1) Aggregate Statistics"
	tput cup  9 4;                       echo -e "2) Advanced Reporting by SQL"
	tput cup 10 4;                       echo -e "3) Days since composer last played"
	tput cup 11 4;                       echo -e "4) Days since recording last played"
    tput cup 12 4;                       echo "5) Top composers and genre reports"
	tput cup 13 4;                       echo "6) Plays by device and operating system"
	tput cup 14 4;                       echo "7) Play History (Recent & Complete)"
	tput cup 15 4;                       echo "8) All Recordings listing"
	tput cup 16 4;                       echo "9) Export plays & recordings to CSV"    
    tput cup 22 4; tput setaf $ALERT;    echo -e "X) Exit the program"
  
    until [[ $option == q ]]; do
      tput cup 25 4; tput setaf $MAINTEXT; echo -n "Type a menu item: "; tput setaf $SPINNER;
      tput cup 25 24; tput cvvis; read -n 1 -s -r option
      if [[ $option == $'\e' ]]; then
        seq="$option"
        while read -rsn1 -t 0.001 ch; do
          seq+="$ch"
        done
        option="$seq"
      fi
    case $option in
     "" ) source "$CONFDIR/bin/giorptaggstats.sh"; { MENUNEXT=reports; break; };;
      1 ) source "$CONFDIR/bin/giorptaggstats.sh"; { MENUNEXT=reports; break; };;
	  2 ) source "$CONFDIR/bin/giorptadvsql.sh"; { MENUNEXT=reports; break; };;
	  3 ) source "$CONFDIR/bin/giorptlastplayed.sh" composer; { MENUNEXT=reports; break; };;
	  4 ) source "$CONFDIR/bin/giorptlastplayed.sh" composition; { MENUNEXT=reports; break; };;
      5 ) source "$CONFDIR/bin/giorpttopcomp.sh"; { MENUNEXT=reports; break; };;
      6 ) source "$CONFDIR/bin/giorptdevos.sh"; { MENUNEXT=reports; break; };;
	  7 ) source "$CONFDIR/bin/giorptplayhist.sh"; { MENUNEXT=reports; break; };;
	  8 ) source "$CONFDIR/bin/giorptallrecs.sh"; { MENUNEXT=reports; break; };;
	  9 ) "${PROCONN[@]}" -e "select * from global_plays order by composer" 2>/dev/null | $SEDPROG 's/\t/|/g' > "$CONFDIR/txt/export_plays.csv"
	            PLAYSTAT=("${PIPESTATUS[@]}")
	            "${PROCONN[@]}" -e "select * from global_recordings order by composer" 2>/dev/null | $SEDPROG 's/\t/|/g' > "$CONFDIR/txt/export_recordings.csv"
	            RECSTAT=("${PIPESTATUS[@]}")
	            if [[ ${PLAYSTAT[0]} -eq 0 && ${PLAYSTAT[1]} -eq 0 && ${RECSTAT[0]} -eq 0 && ${RECSTAT[1]} -eq 0 ]]; then
	              dialog --backtitle "Report Plays & Recordings to CSV" --title " Export to CSV Complete " --msgbox "\nYour plays and recordings data can now be found in: \n\n    $CONFDIR/txt/ \n\n...as files: \n\nexport_plays.csv; and \nexport_recordings.csv\n\nDespite the file extensions, these are **pipe delimited** files!" 17 80
	            else
	              rm -f "$CONFDIR/txt/export_plays.csv" "$CONFDIR/txt/export_recordings.csv"
	              dialog --backtitle "Report Plays & Recordings to CSV" --title " Export to CSV Failed " --msgbox "\nThe export did not complete.\n\nPlease check that the database is running and that you can write to: \n\n    $CONFDIR/txt/" 14 80
	            fi
	            { MENUNEXT=reports; break; };;
    P|p ) clear; { MENUNEXT=play; break; };;
    D|d ) clear; { MENUNEXT=database; break; };;
    R|r ) clear; { MENUNEXT=reports; break; };;
    A|a ) clear; { MENUNEXT="admin"; break; };;
    Q|q|X|x ) option=q; clear; tput cvvis; reset;;
    $'\e[D') { MENUNEXT=database; break; };;
    $'\e[C') { MENUNEXT="admin"; break; };;
    esac
  done
  
  elif [[ $1 == admin ]]; then
    # ======================================================================================================
    tput cup  5 4
    tput setaf $HOTKEY; echo -en "P"; tput setaf $DRAWLINES; echo -en "lay"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "D"; tput setaf $DRAWLINES; echo -en "atabase"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "R"; tput setaf $DRAWLINES; echo -en "eports"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "\e[7mAdministration\e[0m"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "Q"; tput setaf $DRAWLINES; echo -en "uit"
    # ======================================================================================================
    tput cup  8 4; tput setaf $MAINTEXT; echo "1) Create or Edit the Configuration file"
    tput cup  9 4;                       echo "2) Manage Exclusions"
    tput cup 10 4;                       echo "3) Manage Timebar Exemptions"
	tput cup 11 4;                       echo "4) List all Exclusions and Exemptions"
    tput cup 12 4;                       echo "5) Display software licence"
    tput cup 13 4;                       echo "6) Test Audio Device configuration"
    tput cup 14 4;                       echo "7) Reset PulseAudio Server (requires sudo)"
    tput cup 15 4;                       echo "8) Change the program colour scheme"
    tput cup 16 4;                       echo "9) Check for a newer version"
    tput cup 22 4; tput setaf $ALERT; echo -e "X) Exit the program"
  
    until [[ $option == q ]]; do
      tput cup 25 4; tput setaf $MAINTEXT; echo -n "Type a menu item: "; tput setaf $SPINNER;
      tput cup 25 24; tput cvvis; read -n 1 -s -r option
    if [[ $option == $'\e' ]]; then
      seq="$option"
      while read -rsn1 -t 0.001 ch; do
        seq+="$ch"
      done
      option="$seq"
    fi
    case $option in
      1 ) source "$CONFDIR/bin/gioconfconstruct.sh"; sleep .5; parse_config; db_connection_check; { MENUNEXT="admin"; break; };;
      2 ) source "$CONFDIR/bin/gioexcludes.sh"; { MENUNEXT="admin"; break; };;
      3 ) source "$CONFDIR/bin/gioexempts.sh"; { MENUNEXT="admin"; break; };;
	  4 ) source "$CONFDIR/bin/giorptexcludes.sh"; { MENUNEXT="admin"; break; };;
      5 ) if [[ ! -d "$CONFDIR/tmp" ]]; then mkdir -p "$CONFDIR/tmp"; fi
          if [[ ! -s "$CONFDIR/tmp/license.txt" ]]; then
            for attempt in {1..5}; do
              if wget -q --tries=1 "https://raw.githubusercontent.com/dizwell/giocoso4/main/LICENSE" -O "$CONFDIR/tmp/license.txt" && [[ -s "$CONFDIR/tmp/license.txt" ]]; then
                break
              fi
              sleep 1
            done
          fi
          if [[ -s "$CONFDIR/tmp/license.txt" ]]; then
            fmt -w 90 < "$CONFDIR/tmp/license.txt" > "$CONFDIR/tmp/licensewrapped.txt"
            $SEDPROG -i 's/\\n/\n/g' "$CONFDIR/tmp/licensewrapped.txt"  # Sorts out spurious extra blank lines, replacing them with singles
            $SEDPROG -i '1s/^/\n/' "$CONFDIR/tmp/licensewrapped.txt"    # Add a blank line to the start of the file for appearance's sake
            dialog --backtitle "Giocoso GPL v2 Software Licence" --title " Text of the GPLv2 Licence " --ok-label "OK" --extra-button --extra-label "Cancel" --textbox "$CONFDIR/tmp/licensewrapped.txt" 20 95
          else
            rm -f "$CONFDIR/tmp/license.txt"
            dialog --backtitle "Giocoso GPL v2 Software Licence" --msgbox "\nThe licence text could not be downloaded. Please check your internet connection and try again." 9 70
          fi
          { MENUNEXT="admin"; break; } ;;
		  6 ) source "$CONFDIR/bin/gioaudtst.sh"; { MENUNEXT="admin"; break; };;
      7 ) if [[ $(uname -a) == *"Darwin"* ]]; then
	        PULSEPID=$(pgrep pulseaudio)
		  else
	        PULSEPID=$(pidof pulseaudio)
		  fi
		  if [[ -n $PULSEPID ]]; then
			sudo kill -9 $PULSEPID
			sleep 5
		  fi
		  { MENUNEXT="admin"; break; };; 
      8 ) source "$CONFDIR/bin/giocolour.sh"; { MENUNEXT="admin"; break; };;
      9 ) check_new_version; { MENUNEXT="admin"; break; };;
      P|p ) clear; { MENUNEXT=play; break; };;
      D|d ) clear; { MENUNEXT=database; break; };;
      R|r ) clear; { MENUNEXT=reports; break; };;
      A|a ) clear; { MENUNEXT="admin"; break; };;
  Q|q|X|x ) option=q; clear; tput cvvis; reset;;
   $'\e[D') { MENUNEXT=reports; break; };;
   $'\e[C') { MENUNEXT=quit; break; };;
    esac
  done

  elif [[ $1 == quit ]]; then
    # ======================================================================================================
    tput cup  5 4
    tput setaf $HOTKEY; echo -en "P"; tput setaf $DRAWLINES; echo -en "lay"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "D"; tput setaf $DRAWLINES; echo -en "atabase"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "R"; tput setaf $DRAWLINES; echo -en "eports"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "A"; tput setaf $DRAWLINES; echo -en "dministration"; echo -en "$SPACER"
    tput setaf $HOTKEY; echo -en "\e[7mQuit\e[0m"
    # ======================================================================================================
    until [[ $option == q ]]; do
      tput cup 25 4; tput setaf $MAINTEXT; echo -n "Type a menu item: "; tput setaf $SPINNER;
      tput cup 25 24; tput cvvis; read -n 1 -s -r option
      if [[ $option == $'\e' ]]; then
        seq="$option"
        while read -rsn1 -t 0.001 ch; do
          seq+="$ch"
        done
        option="$seq"
      fi
    case $option in
      ""  ) exit_program ;;
      P|p ) clear; { MENUNEXT=play; break; };;
      D|d ) clear; { MENUNEXT=database; break; };;
      R|r ) clear; { MENUNEXT=reports; break; };;
      A|a ) clear; { MENUNEXT="admin"; break; };;
      Q|q|X|x ) option=q; clear; tput cvvis; reset;;
      $'\e[D') { MENUNEXT="admin"; break; };;
      $'\e[C') { MENUNEXT=play; break; };;
      esac
    done
    
  elif [[ $1 == minig ]]; then
    MGDETAILS=0                                       # Set to 1 once the playing details (with their "Ending at" time) are on screen
    if [[ $FFMPEGCOUNT -eq 0 && ! -f $CONFDIR/txt/searchfilter.txt ]]; then 
      tput cup 5 4; tput setaf $MAINTEXT; echo "P) Play Music"
      tput cup 6 4; tput setaf $MAINTEXT; echo "F) Filter Selection"
      tput cup 7 4; echo "R) Resume a paused play"
      tput cup 8 4; echo "1) Select a PulseAudio Server"
      tput cup 9 4; echo "2) Set up PulseAudio Server details"
      tput cup 10 4; echo "3) Refresh screen"
      tput cup 11 4; echo "X) Exit"
      tput cup 25 4; tput setaf $MAINTEXT; echo -n "Type a menu item: "; tput setaf $SPINNER
    else 
      if [[ $FFMPEGCOUNT -eq 0 ]]; then                  # Between recordings: the session is running, but nothing is playing yet
        tput cup 5 4; tput setaf $MAINTEXT; echo "The next play will begin shortly..."
        footer_line; tput cup 25 4; echo -e "$FOOTER"
      else
        tput cup 5 4; tput setaf $MAINTEXT; echo "Music already being played:"; 
        trim() {
        local var="$*"
        var="${var#"${var%%[![:space:]]*}"}"
        var="${var%"${var##*[![:space:]]}"}"
        printf '%s' "$var"
        }
        if [[ -f "$CONFDIR/txt/mgioplay.txt" ]]; then
          mapfile -t PLAYLINES < "$CONFDIR/txt/mgioplay.txt"
          if [[ ${#PLAYLINES[@]} -ge 4 ]]; then
            # mgioplay.txt holds one Key@Value per line. Read it once and split each line at its FIRST @ (so an @ inside
            # a title survives), matching the key exactly (so a performer called "Recording..." can't be mistaken for the
            # Recording line). No cat, grep or awk is started at all.
            plgline="" plgkey="" plgvalue=""
            COMPOSER="" RECORDING="" DISTART="" PERFORMERS="" PREVIOUS_PLAYS="" ENDINGAT="" RPGAIN="" LASTPLAY="" RECORDING_YEAR=""
            for plgline in "${PLAYLINES[@]}"; do
              plgkey=${plgline%%@*}; plgvalue=${plgline#*@}
              case $plgkey in
                "Composer"           ) COMPOSER=$plgvalue;;
                "Recording"          ) RECORDING=${plgvalue%(*}; RECORDING_YEAR=${plgvalue: -5:4};;
                "Distinguishing"     ) DISTART=$plgvalue;;
                "Performers"         ) PERFORMERS=$plgvalue;;
                "Previous plays"     ) PREVIOUS_PLAYS=$plgvalue;;
                "Ending at"          ) ENDINGAT=$plgvalue;;
                "ReplayGain Applied" ) RPGAIN=$plgvalue;;
                "LastPlay"           ) LASTPLAY=$plgvalue;;
              esac
            done
            unset plgline plgkey plgvalue

            # Strip the instrument/role brackets from the distinguishing artist, and use the FULL name
            # to remove it from the performers list. Only then truncate for display.
            DISTART=$(echo "$DISTART" | awk -F '(' '{print $1}')

            PERFORMERS=$($SEDPROG -e 's/([^()]*)//g' <<< "$PERFORMERS" 2>/dev/null)
            PERFORMERS=${PERFORMERS//"$DISTART"/}
            PERFORMERS=${PERFORMERS//,  , /, }
            PERFORMERS=$(trim "$PERFORMERS")
            [[ "${PERFORMERS: -1}" == "," ]] && PERFORMERS="${PERFORMERS:: -1}"
            [[ "${PERFORMERS:0:2}" == ", " ]] && PERFORMERS="${PERFORMERS:2:99}"

            # Truncate if needed
            [[ ${#COMPOSER} -ge 44 ]] && COMPOSER="${COMPOSER:0:43}…"
            [[ ${#RECORDING} -ge 44 ]] && RECORDING="${RECORDING:0:43}…"
            [[ ${#DISTART} -ge 44 ]] && DISTART="${DISTART:0:43}…"
            [[ ${#PERFORMERS} -ge 44 ]] && PERFORMERS=$(printf '%s' "$PERFORMERS" | awk '{print substr($0,1,43)}') && PERFORMERS="$PERFORMERS"$'\u2026'

            NUM='^[0-9]+$'
            if [[ -z $RECORDING_YEAR ]] || [[ ! $RECORDING_YEAR =~ $NUM ]]; then
              RECORDING_YEAR="?"
            fi

            # Output cleared lines and info
            for row in {13..23}; do tput cup $row 4; echo -en "                                             "; done
            tput cup 6 4; tput setaf $INFOTEXT; echo -en "$COMPOSER"
            tput cup 7 4; echo -en "$RECORDING"
            tput cup 8 4; echo -en "$DISTART"
            tput cup 9 4; echo -en "$PERFORMERS"
        
            tput cup 14 0; tput setaf $DRAWLINES; echo -en "├─────────────────────────────────────────────────┤"
            tput cup 16 4; tput setaf $MAINTEXT; echo -en "Days since last play (r:c): "; tput setaf $INFOTEXT; echo -en "$LASTPLAY"
            tput cup 17 4; tput setaf $MAINTEXT; echo -en "Recording Year: "; tput setaf $INFOTEXT; echo -en "$RECORDING_YEAR"
            tput cup 18 4; tput setaf $MAINTEXT; echo -en "Previous plays: "; tput setaf $INFOTEXT; echo -en "$PREVIOUS_PLAYS"
            tput cup 19 4; tput setaf $MAINTEXT; echo -en "ReplayGain Applied: "; tput setaf $INFOTEXT; echo -en "$RPGAIN"
            tput cup 20 4; tput setaf $MAINTEXT; echo -en "Ending at:"; tput cup 20 16; tput setaf $INFOTEXT; echo -en "$ENDINGAT"
            footer_line; tput cup 25 4; echo -e "$FOOTER"
            MGDETAILS=1
          fi
        fi
      fi
    fi
	
    # Snapshot of "what is playing", so that the loop below can notice a change and redraw by itself
    # The "Ending at" line is left out of the snapshot: the play loop revises it every so often, and a full redraw for that
    # would blank the screen for a moment. Instead, a changed ending time is rewritten in place (see the loop below).
    mgsig() { local np=0 sf=0 mg="" mgline; MGEND=""
      [[ -f $CONFDIR/txt/nowplaying.txt ]] && np=1; [[ -f $CONFDIR/txt/searchfilter.txt ]] && sf=1
      if [[ -f $CONFDIR/txt/mgioplay.txt ]]; then
        while IFS= read -r mgline; do
          if [[ $mgline == "Ending at@"* ]]; then MGEND=${mgline#*@}; else mg+="$mgline"$'\n'; fi
        done < "$CONFDIR/txt/mgioplay.txt"
      fi
      REPLY="$np|$sf|$mg"; }
    mgsig; MGSIG_THEN=$REPLY; MGEND_SHOWN=$MGEND; [[ $MGDETAILS -eq 1 ]] && MGEND_SHOWN=$ENDINGAT   # Compare against what was actually drawn
	
    until [[ $option == q ]]; do
      option=""
      tput cup 25 25; tput civis
      if ! read -t 2 -n 1 -s -r option; then          # No key within 2 seconds: has what's playing changed?
        mgsig
        [[ $REPLY != "$MGSIG_THEN" ]] && { MENUNEXT=minig; break; }
        if [[ $MGDETAILS -eq 1 && -n $MGEND && $MGEND != "$MGEND_SHOWN" ]]; then   # Only the ending time has changed: rewrite just that
          tput cup 20 16; tput setaf $INFOTEXT; printf '%-12s' "$MGEND"; MGEND_SHOWN=$MGEND
        fi
        continue
      fi
      if [[ $option == $'\e' ]]; then                   # The left and right arrow keys, held down: rewind and fast forward
        MGSTTY=$(stty -g); stty -echo -icanon time 0 min 0
        read_arrow 0 "$option"; if [[ -n $ARROW && $MGDETAILS -eq 1 ]]; then scrub_remotely "$ARROW"; fi
        stty "$MGSTTY" 2>/dev/null
        continue
      fi
      case $option in
         p|P ) FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l)
               if [[ $FFMPEGCOUNT -eq 0 && ! -f $CONFDIR/txt/searchfilter.txt ]]; then source "$CONFDIR/bin/giomplay.sh"; { MENUNEXT=minig; break; }
               elif [[ $FFMPEGCOUNT -gt 0 ]]; then source "$CONFDIR/bin/giocontrol.sh" pauserequest; { MENUNEXT=minig; break; }; fi;;   # Playing: ask the playing session to pause
         f|F ) FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l); if [[ $FFMPEGCOUNT -eq 0 && ! -f $CONFDIR/txt/searchfilter.txt ]]; then source "$CONFDIR/bin/giominifilter.sh"; { MENUNEXT=minig; break; }; fi;;
         1 ) source "$CONFDIR/bin/giominip.sh"; { MENUNEXT=minig; break; };;
         2 ) source "$CONFDIR/bin/giopsink.sh"; { MENUNEXT=minig; break; };;
         3 ) { MENUNEXT=minig; break; };;
       a|A ) source "$CONFDIR/bin/giocontrol.sh" autostop; { MENUNEXT=minig; break; };;
       g|G ) FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l)
             if [[ $FFMPEGCOUNT -gt 0 ]]; then source "$CONFDIR/bin/giocontrol.sh" rgfliprequest; fi; { MENUNEXT=minig; break; };;   # Hidden: flip ReplayGain
       t|T ) source "$CONFDIR/bin/giocontrol.sh" terminate; { MENUNEXT=minig; break; };;
       s|S ) source "$CONFDIR/bin/giocontrol.sh" skip; { MENUNEXT=minig; break; };;
       r|R ) FFMPEGCOUNT=$(ps -ef | $GREPPROG "$FFNAME -stats_period 1" | $GREPPROG -v $GREPPROG | wc -l)
             if [[ $FFMPEGCOUNT -eq 0 && ! -f $CONFDIR/txt/searchfilter.txt ]]; then source "$CONFDIR/bin/gioglobresume.sh"   # Nothing playing: Resume
             else source "$CONFDIR/bin/giocontrol.sh" repeat; fi; { MENUNEXT=minig; break; };;                                  # Playing: Repeat
   Q|q|X|x ) clear; tput cvvis; exit 0;;
      esac
    done
  fi
