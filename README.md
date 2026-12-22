![Giocoso](media/giocoso.png)

# Giocoso – The Classical Music Player

Giocoso is a gapless, trackless, optionally-randomising FLAC player for classical music, for macOS, Linux, Windows (via WSL2) and Raspberry Pi OS. It is licensed under the GPLv2.

It lets you:

- **Play** whole recordings, start to finish, chosen at random from your collection: a different composer each time, honouring a 'time bar' that prevents the over-playing of particular composers, with composers you can explicitly exclude or exempt
- **Select** what to play with filters, stored queries or advanced SQL, or simply play the contents of a folder
- **Pause** a recording on one computer and resume it, later, on another
- **Hear** each recording announced, in a computer-generated voice, before it begins
- **Level** the volume of your collection with ReplayGain, switching it on and off as you listen to compare the difference
- **Note** your thoughts about the recording you're listening to
- **Report** on what you've played, when and how often
- **Control** playback from a phone or tablet, with a cut-down 'remote control' display that works over SSH

Giocoso talks of composers, compositions and performers, not albums, tracks and artists. It plays only FLACs, because classical music deserves to be heard in lossless quality.

Giocoso uses a MariaDB database to record what *can* be played and what *has* been played. One computer acts as the server holding that database, and any number of other computers on your home network can act as its clients, all sharing the same music collection details and play history.

Giocoso is written in Bash, so is transparent about what it does and how it does it.

## Installation

On macOS, you need to install either the Homebrew or MacPorts package manager first, together with bash and wget. On Linux (and Linux running under Windows), your distro's package manager is already available for use. On all platforms, installation is achieved by opening a terminal and typing:

```
cd
wget software.bbritten.com/gioinst
bash gioinst
```

The installer will check your system for suitability, ask whether this computer is to be a server or a client, install any necessary prerequisite software, copy down its own scripts and compiled executables and create a program launcher for you. Running it is then a matter of simply clicking on the program launcher (on the Linux Desktop; from your distro's standard Start menu, under the Multimedia or Sound & Vision sub-menus; or, on macOS, in the Finder's Applications folder).

Giocoso is tested on Void, Arch, Debian, Ubuntu, Fedora and Red Hat Enterprise Linux 9 and 10 (with AlmaLinux and Rocky Linux), on macOS and on Raspberry Pi OS, as well as under Windows' WSL2.

## Quick Start

On first running the program, you should expect to:

1.  Check the persistent configuration file (Administration menu, Option 1), especially the location of your music collection

2.  Scan your music collection into the database (Database menu, Option 2)

3.  Play some music (Play menu, Option 1)

Item 1 takes hardly any time; item 2 can take a while for a collection of many thousands of recordings.

## Full Documentation

Full documentation is available at
https://bbritten.com/giocoso4/manual.
