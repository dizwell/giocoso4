#!/usr/bin/env bash
####################################################################
#
# gioparse: routine for parsing the persistent configuration
# file and deriving sensible values from whatever is supplied there.
#
####################################################################

if [[ -z $EDITOR ]]; then EDITOR=nano; fi;
if [[ -z $HOTKEY ]]; then HOTKEY=11; fi
if [[ -z $DRAWLINES ]]; then DRAWLINES=2; fi
if [[ -z $MAINTEXT ]]; then MAINTEXT=15; fi
if [[ -z $LOGO ]]; then LOGO=6; fi
if [[ -z $INFOTEXT ]]; then INFOTEXT=11; fi
if [[ -z $SPINNER ]]; then SPINNER=12; fi
if [[ -z $ALERT ]]; then ALERT=1; fi
if [[ -z $VSPEED ]]; then VSPEED=160; fi

if [[ -f "$CONFDIR/txt/giocoso.conf" ]]; then
  source "$CONFDIR/txt/giocoso.conf"

  # Whole numbers typed with a leading zero (08, 09) would be read by Bash as (invalid) octal, so read
  # every numeric setting as base 10 first: 08 becomes 8. Anything that isn't a whole number is left
  # for the checks below to replace with its default. LOGOPOS alone may be negative.
  for numname in SELECTIONS TIMEBAR COUNTDOWN VSPEED MYSQLPRT ARTSIZE LOGOSIZE WEZFNTSZ; do
    numvalue=${!numname}
    if [[ $numvalue =~ ^[0-9]+$ ]]; then printf -v "$numname" '%d' "$((10#$numvalue))"; fi
  done
  if [[ $LOGOPOS =~ ^-?[0-9]+$ ]]; then
    if [[ $LOGOPOS == -* ]]; then LOGOPOS=$(( -10#${LOGOPOS#-} )); else LOGOPOS=$(( 10#$LOGOPOS )); fi
  fi
  unset numname numvalue

  if ! [[ -z $SELECTIONS ]]; then 							# Selections, if set, must be a number. If not numeric, or out of bounds, the default is 10.
     if ! [[ $SELECTIONS =~ ^[0-9]+$ ]] ; then
       SELECTIONS=10
	 fi
  else
    SELECTIONS=10
  fi

  if ! [[ -z $ACCENTS ]]; then 								# Accents, if set, should be set to 'Yes' by default unless explicitly set to no.
    if [[ ${ACCENTS^^} == "NO" ]]; then
	  UTFCHARS=""
	else
	  UTFCHARS="--no-utf8-convert"
	fi
  else
    UTFCHARS="--no-utf8-convert"
  fi

  if ! [[ -z $DEVICE ]]; then 								# Device can be set to anything (if it's wrong, no audio will be heard!), but if it's not set then 'default' is applied as a specific setting.
    AUDIODEVICE="$DEVICE"
  else
    AUDIODEVICE="default"
  fi

  if [[ -z $FORCE_PULSE ]]; then								# Force Pulse defaults to no, unless explicitly set to yes.
    FORCE_PULSE=0
  elif  [[ ${FORCE_PULSE^^} == "YES" ]]; then
    FORCE_PULSE=1
  else
    FORCE_PULSE=0
  fi

  if ! [[ -z $TIMEBAR ]]; then 								# Timebar, if set, must be a positive number. If not numeric, or out of bounds, the default timebar is 24 hours.
    if ! [[ $TIMEBAR =~ ^[0-9]+$ ]]; then
      TIMEBAR=24
    elif [[ $TIMEBAR -lt 0 ]]; then
      TIMEBAR=24
	else
	  TIMEBAR=$TIMEBAR
    fi
  else
    TIMEBAR=24
  fi
  TIMEBAR=$(( TIMEBAR * -1))  								# Time logic in SQL means the parameter value has to be turned into a negative number to work properly. "18" becomes "-18", etc

  # Art and logo sizes are stored as single numbers but used as "AxA". Only a whole number at or above the minimum
  # (300 for album art, 100 for the logo) is accepted: anything else, including a left-over "340x340" from an
  # earlier read when the line is missing from the file, becomes the default (340 and 110).
  if [[ $ARTSIZE =~ ^[0-9]+$ ]] && [[ $ARTSIZE -ge 300 ]]; then ARTSIZE="${ARTSIZE}x${ARTSIZE}"; else ARTSIZE="340x340"; fi
  if [[ $LOGOSIZE =~ ^[0-9]{1,4}$ ]] && (( 10#$LOGOSIZE >= 100 && 10#$LOGOSIZE <= 400 )); then LOGOSIZE="$((10#$LOGOSIZE))x$((10#$LOGOSIZE))"; else LOGOSIZE="110x110"; fi   # 100 to 400: default 110
  
  if [[ -z $DURATIONS ]]; then 							# Durations for reporting in either hours or minutes. If not set, or not explicitly set to 'hours', minutes is the default.
    DURATIONS="MINUTES"
  elif [[ ${DURATIONS^^} != "HOURS" ]]; then
    DURATIONS="MINUTES"
  else
    DURATIONS="HOURS"
  fi

  # The Countdown parameter governs delays between successive plays. It needs to be numeric. Defaults to 120
  if ! [[ -z $COUNTDOWN ]]; then
    if ! [[ $COUNTDOWN =~ ^[0-9]+$ ]] ; then
      COUNTDOWN=120
    elif [[ $COUNTDOWN -lt 0 ]]; then
      COUNTDOWN=120
    else
	  COUNTDOWN=$COUNTDOWN
    fi
  else
    COUNTDOWN=120
  fi
  
  # The Vspeed parameter controls the speed or rate with which the artifical voice makes announcements. Needs to be numeric. Defaults to 160
  if ! [[ -z $VSPEED ]]; then
	if ! [[ $VSPEED =~ ^[0-9]+$ ]]; then
	  VSPEED=160
	elif [[ $VSPEED -lt 0 ]]; then
	  VSPEED=160   
	else
	  VSPEED=$VSPEED
    fi
  else
	VSPEED=160
  fi

  # The MySQL IP parameter, if set, needs to be a proper IP address
  if ! [[ -z $MYSQLIP ]]; then
    if ! [[ $MYSQLIP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] ; then
      MYSQLIP="127.0.0.1"
    else
	  MYSQLIP=$MYSQLIP
    fi
  else
    MYSQLIP="127.0.0.1"
  fi
  
  # The PULSESERVER IP parameter, if set, needs to be a proper IP address
  if ! [[ -z $PULSESERVER ]]; then
    if ! [[ $PULSESERVER =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] ; then
      PULSESERVER=""
    else
	  PULSESERVER=$PULSESERVER
    fi
  else
    PULSESERVER=""
  fi
  # PULSEENV goes in front of every PulseAudio ffmpeg command. It names a server only when one on another machine has
  # been configured: setting PULSE_SERVER at all, even to "" or 127.0.0.1, sends PulseAudio over the network rather
  # than the local socket, and a desktop's sound system (PipeWire) doesn't normally listen there, so nothing plays
  if [[ -n $PULSESERVER && $PULSESERVER != "127.0.0.1" ]]; then PULSEENV=(env "PULSE_SERVER=$PULSESERVER"); else PULSEENV=(); fi

  # The MySQL Port parameter, if set, needs to be numeric and defaults to 3306
  if ! [[ -z $MYSQLPRT ]]; then
    if ! [[ $MYSQLPRT =~ ^[0-9]+$ ]] ; then
      MYSQLPRT=3306
    elif [[ $MYSQLPRT -lt 0 ]]; then
      MYSQLPRT=3306
    else
	  MYSQLPRT=$MYSQLPRT
    fi
  else
    MYSQLPRT=3306
  fi

  # The File Prefix parameter, if set, should NOT end in a final slash. Remove it if it does.
  if ! [[ -z $FILEPREFIX ]]; then
    if [[ ${FILEPREFIX: -1} == "/" ]]; then
      FILEPREFIX="${FILEPREFIX%?}"
    else
	  FILEPREFIX="$FILEPREFIX"
    fi
  fi

  # Now to determine how to connect to the Giocoso database. It should be Mariadb, but some distros
  # may still use the 'mysql' alias.
  MARIAPRESENT=$(mysql --version 2> /dev/null | $GREPPROG MariaDB | wc -l)
  if [[ $MARIAPRESENT -eq 1 ]]; then
    if mariadb --help 2>/dev/null | $GREPPROG -q -- '--ssl-mode'; then
      SSL_OPTS="--ssl-mode=DISABLED"
    elif mariadb --help 2>/dev/null | $GREPPROG -q -- '--skip-ssl'; then
      SSL_OPTS="--skip-ssl"
    else
      SSL_OPTS=""
    fi
  fi

  if [[ $MARIAPRESENT -eq 1 ]]; then
    PROCONN=()
    if [[ $(uname -a) == *"Darwin"* ]]; then 
      PROCONN+=(mariadb --default-character-set=utf8mb4 --connect-timeout=1 -u giocoso4 -h "$MYSQLIP" -pgiocoso4 -P "$MYSQLPRT" -D giocoso4)
    else
      PROCONN+=(/usr/bin/mariadb --default-character-set=utf8mb4 --connect-timeout=1 -u giocoso4 -h "$MYSQLIP" -pgiocoso4 -P "$MYSQLPRT" -D giocoso4)
    fi
    if [[ -n $SSL_OPTS ]]; then
      PROCONN+=($SSL_OPTS)
    fi
	CONNECTEDTO=$("${PROCONN[@]}" -N -B -e "SELECT @@hostname" 2>/dev/null); CONNECTEDTO="${CONNECTEDTO%%.*}"   # Empty if no server answers
	THISHOST=$(hostname); THISHOST="${THISHOST%%.*}"
  else
    PROCONN=()
    if [[ $(uname -a) == *"Darwin"* ]]; then
      PROCONN+=(mysql --default-character-set=utf8mb4 --connect-timeout=1 -u giocoso4 -h "$MYSQLIP" -pgiocoso4 -P "$MYSQLPRT" -D giocoso4)
    else
      PROCONN+=(/usr/bin/mysql --default-character-set=utf8mb4 --connect-timeout=1 -u giocoso4 -h "$MYSQLIP" -pgiocoso4 -P "$MYSQLPRT" -D giocoso4)
    fi
	CONNECTEDTO=$("${PROCONN[@]}" -N -B -e "SELECT @@hostname" 2>/dev/null); CONNECTEDTO="${CONNECTEDTO%%.*}"   # Empty if no server answers
	THISHOST=$(hostname); THISHOST="${THISHOST%%.*}"
  fi
  
  # The MariaDB dump program: whichever the search path finds (MariaDB ships it as mariadb-dump, and also under its
  # older name, mysqldump). On a Mac, if the search path is bare (as for a scheduled backup), also try the folders
  # where MacPorts (after 'port select') and Homebrew put it. No MariaDB version number is assumed anywhere.
  MARIADBDUMP=$(command -v mariadb-dump || command -v mysqldump)
  if [[ -z $MARIADBDUMP && $(uname -s) == Darwin ]]; then
    for d in /opt/local/bin /opt/homebrew/bin /usr/local/bin; do
      if [[ -x $d/mariadb-dump ]]; then MARIADBDUMP=$d/mariadb-dump; break; fi
      if [[ -x $d/mysqldump ]]; then MARIADBDUMP=$d/mysqldump; break; fi
    done
  fi
  
  if ! [[ -z $ANNOUNCEPLAY ]]; then 								# Announcements, if set, should be set to 'No' by default unless explicitly set to yes.
    if [[ ${ANNOUNCEPLAY^^} == "YES" ]]; then
	  ANNOUNCEPLAY="YES"
	else
	  ANNOUNCEPLAY="NO"
	fi
  else
    ANNOUNCEPLAY="NO"
  fi
  
else
  # If no existing configuration file exists, create one using all-default values and then re-parse it.
  # Text values are double-quoted because the file gets sourced, and values may contain spaces.
  cat > "$CONFDIR/txt/giocoso.conf" <<CONFEOF
# New Giocoso Configuration File, created $($DATEPROG),
# with all parameters set to their default values.
# ====================================================================

# Colour Constants (alter at your peril!)
# ====================================================================
HOTKEY=11
DRAWLINES=2
MAINTEXT=15
LOGO=6
INFOTEXT=11
SPINNER=12
ALERT=1

# Parameters requiring text entries (double-quoted, since values may contain spaces)
# ====================================================================
DEVICE="default"
DURATIONS="minutes"
BACKUP_DIR="$HOME"
MYSQLIP="127.0.0.1"
MYSQLPRT="3306"
FILEPREFIX=""
BROWSER=""
PULSESERVER=""
WEZTHEME="Banana Blueberry"
DIATHEME="standard"

# Parameters requiring numeric entries
# ====================================================================
SELECTIONS=10
TIMEBAR=24
ARTSIZE=340
COUNTDOWN=120
LOGOSIZE=110
LOGOPOS=0
WEZFNTSZ=13

# Parameters requiring yes/no entries
# ====================================================================
ACCENTS=yes
FORCE_PULSE=no
USERPG=yes
ANNOUNCEPLAY=no
VSPEED=160
CONFEOF
  chmod 775 "$CONFDIR/txt/giocoso.conf"
  parse_config
fi

# Display colours: any colour that is blank, or not a whole number from 0 to 255, gets its default.
# Runs after the configuration file has been read (or written), so blanks in the file are caught too.
for colourpair in HOTKEY:11 DRAWLINES:2 MAINTEXT:15 LOGO:6 INFOTEXT:11 SPINNER:12 ALERT:1; do
  colourname=${colourpair%%:*}; colourvalue=${!colourname}
  if [[ $colourvalue =~ ^[0-9]{1,3}$ ]] && (( 10#$colourvalue <= 255 )); then
    printf -v "$colourname" '%d' "$((10#$colourvalue))"
  else
    printf -v "$colourname" '%s' "${colourpair#*:}"
  fi
done
unset colourpair colourname colourvalue

# Dialog colour theme: must be one of the supplied themes (anything else, including blank, gets 'standard').
# Exported here, so a theme chosen in the configuration editor takes effect as soon as it is saved.
if [[ ${DIATHEME,,} =~ ^(standard|red|green|yellow|magenta)$ ]]; then DIATHEME=${DIATHEME,,}; else DIATHEME=standard; fi
export DIALOGRC="$CONFDIR/txt/$DIATHEME.conf"

# The small menu logos are made on each computer from the full-size icons, at the configured size (they aren't
# shipped). Make any that are missing, here, once that size is known (as Semplice and Niente do); the configuration
# editor remakes them when saved.
for smalllogo in giocosoico giocosoicobeta; do
  if [[ ! -f "$CONFDIR/art/${smalllogo/ico/icosmall}.png" ]]; then
    "$MAGICK" "$CONFDIR/art/$smalllogo.png" -resize "${LOGOSIZE:-110x110}" "$CONFDIR/art/${smalllogo/ico/icosmall}.png" 2>/dev/null
  fi
done
unset smalllogo
