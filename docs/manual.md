# Using kleulir

kleulir plays music from an eos server, or from any OpenSubsonic server
(Navidrome, for one). This guide covers everything the window can do. A few
pages and menu entries need eos; those places say so.

![The album grid](screenshots/albums.png)

## Signing in

The first time kleulir starts, it asks for:

- **Server address**: for example `http://host:4540`.
- **Username** and **Password**: your account on that server.

kleulir trades the password for a key that belongs to this device. Only the
key is kept, in the Windows Credential Manager; the password itself is never
stored. On a plain OpenSubsonic server, the token used in place of the
password is kept the same way.

On later starts kleulir signs in by itself and opens straight to your library.
If the server can't be reached, the sign-in page shows the saved server with
**Retry**. **Use a different server** forgets the saved one.

**Settings → Account** shows the server, your user name and the server type:
**eos** (the extended pages are there) or **OpenSubsonic** (the standard ones
only). **Name** gives the server a name of your own (say, "Home"), which
kleulir uses in place of its address where it mentions the server.
**Change password** (eos) sets a new password for your account; type it
twice. This device stays signed in.
**Log out** returns you to the sign-in page. Click it twice; the first click
only asks you to confirm. The queue stays: on eos it is your account's, shared
by your devices.

## The window

- **Sidebar** (left): Back and Forward, Search, and the pages. **Library** has
  Overview, Albums, Artists and Genres, plus Folders, Works and Compositions on an eos
  server.
  Under your user name are Starred and Playlists. Settings is at the bottom.
- **Page** (middle): whatever you opened.
- **Queue** (right): what plays next. Hide or show it with the button at the
  right end of the player bar.
- **Player bar** (bottom): the track that's playing, the playback controls,
  and the volume.

Pages keep a history, like a web browser does. Go back and forward with the
arrows at the top of the sidebar, **Alt+Left** / **Alt+Right**, or the
mouse's back and forward buttons.

Most names are links. Click an artist to open their page, or an album to open
the album.

## Browsing

**Play**, **Play next** and **Add to queue** buttons, wherever they are, play or add in order
when clicked, and in a random order when held down: the button fills from the
left while you hold it, and its icon turns to shuffle.

### Overview

The whole library by chance, on one screen:

- At the top, albums picked at random, one at a time, moving on by themselves
  (not while the pointer is on them). **Play**, **Add to queue** and **Open**
  act on the one shown; the marks at the bottom right pick another.
- **Tracks to try**: tracks from anywhere, a new set every few seconds (not
  while the pointer is on them or a menu is open). The shuffle button picks
  again.
- **Albums to explore**: a row of random albums that moves on by itself.
- **Random album** opens one; **Random mix** plays 100 random tracks.

### Albums

Every album, as a grid of covers. At the top you can:

- Sort by **Name**, **Artist**, **Year** or **Recently added**.
- On an eos server, show **All**, **Physical** or **Virtual** albums.

An album marked **Virtual** is one that eos puts together from tracks spread
across other albums, such as the soundtrack of a single game.

To act on an album:

- Click its cover to open it.
- Click the round button that appears when you hover over the cover to play
  it.
- Right-click it for more: **Play**, **Play next**, **Add to queue**,
  **Add shuffled to queue**, **Add to Starred**, **Open album** and
  **Copy title**.

### An album

![An album](screenshots/album.png)

At the top are **Play**, **Play next**, **Add to queue** and the star, which stars the
album. Below them are the tracks, in the album's order:

- An album with several discs is split by disc.
- A virtual album is split by the work (game, film, show) each run of tracks
  comes from.

### Artists

![Artists](screenshots/artists.png)

Every artist, in columns, with a **Filter** box. On an eos server the list
also has composers and guests who are credited on tracks but have no album of
their own. **With albums** narrows the list to album artists.

### An artist

![An artist](screenshots/artist.png)

An artist's page has three parts:

- **Albums**: one row. The arrows scroll it when there are more albums than
  fit.
- **Picks**: eight of their tracks, chosen at random. **Play** plays them, and
  the shuffle button next to it picks eight others. Picks appear only when the
  artist has more than eight tracks.
- **Tracks**: every track that credits them, grouped by role (Artist,
  Composer, ...). **Play all** plays them; **Play next** and
  **Add to queue** add them, after the current track or at the end.

On servers other than eos, the page has the albums only.

### Genres

Every genre the files' tags name, in columns, with a **Filter** box and the
number of albums and tracks in each. Click a genre to see its albums. The
genres on a track's details open the same page.

### Starred

![Starred](screenshots/starred.png)

The albums and tracks you've starred. To star something, click the star on a
track, on an album's page, or in the player bar.

### Playlists

The **Playlists** page lists your playlists. To make one, type a name and
click **Create**.

You can also make one from tracks: right-click them and choose
**Add to playlist → New playlist**. The new playlist is named after the first
track; rename it on its page.

While you are on the Playlists page or on a playlist, your playlists are also
listed in the sidebar, under **Playlists**. Click one to open it.

To add a track from the queue, drag it onto a playlist: the sidebar lists your
playlists while you drag, and the page of an open playlist takes it too, as do
the rows of the Playlists page. Drop it on **Playlists** itself to start a new
one.

A short message at the bottom of the window says when tracks have been added.

A playlist's page has:

- **Play**, **Play next** (after the current track) and **Add to queue**.
- **Rename**.
- **Delete**. Click it twice; the first click only asks you to confirm.

To take a track out of a playlist, right-click it on the playlist's page and
choose **Remove from this playlist**.

### Share links

When the server has share links on (its administrator's choice; see
*Settings → Server*), you can make a link to tracks, an album or a playlist.
Whoever has the link can play them in a browser, without an account.

- Right-click tracks or an album and choose **Create share link**, or click
  **Share** on an album's or a playlist's page.
- The link is copied to the clipboard, ready to paste.
- The link keeps the tracks it was made with: a playlist changed later does
  not change it.

**Share links** in the sidebar lists yours. For each one you can:

- type a description,
- **Copy link**,
- set its **Expiry**: a day, a week or a month from now, or never,
- **Delete** it. Click twice; the first click only asks you to confirm.

It also shows how often the link was opened, and marks one that has expired.

### Search

![Search](screenshots/search.png)

Type in the search box at the top of the sidebar (**Ctrl+K** or **Ctrl+F**).
Results appear as you type: albums in a row, then tracks. **Esc** clears the
search.

### Folders, Works and Compositions (eos)

- **Folders**: the shelves the server sorts albums into. Open a folder to see
  the folders and albums inside it.
- **Works**: the games, films and shows the music belongs to. A work's page
  has the albums it appears on and every track from it.
- **Compositions**: each piece of music once, however many recordings of it
  exist. A composition's page has every recording, grouped by arrangement.

All three lists have a **Filter** box.

## Track lists

Track lists work the same on every page:

| To | Do |
| --- | --- |
| Select a track | Click it. Ctrl+click adds a track to the selection; Shift+click selects a range. **Ctrl+A** selects all. |
| Play from a track | Double-click it, or select it and press **Enter**. With several tracks selected, Enter plays only those. |
| See more actions | Right-click the selection, or click **⋯** at the end of a row. |
| Clear the selection | **Esc** |

The right-click menu has:

- **Play**, **Play next** (after the current track), **Add to queue** and
  **Add shuffled to queue**.
- **Add to playlist**, and **Add to Starred** / **Remove from Starred**.
- **Rating**: one to five stars, or **No rating**. A tick marks the rating the
  selected tracks have.
- **Show all variations** and **Show related graph**. These two need eos and
  apply to a single track; the graph also needs the server to offer it.
- **Go to album**, **Copy title**, **Copy album title**, and **Show details**.

A **VAR** mark after a title means the server knows other recordings of the
same music (arrangements, other performances). Click it to see them.

![All variations of a track](screenshots/variations.png)

## A track's details

![A track's details](screenshots/song.png)

**Show details** opens everything known about a track:

- Who made it.
- What it's a recording of.
- How often it was played.
- The file.
- On an eos server, the tags exactly as they are in the file.

Links on the page open the artist, album, work or web page they name.
Right-click a link to copy it. Plain values can be selected and copied.

At the top are **Play**, **Play next**, **Add to queue** and **Star**, and on
an eos server **All variations** and **Related graph**. The five stars after
them are your rating: click one to rate the track, and click the same star
again to take the rating away.

On an eos server, **Main album** chooses the album the track is shown with in
the queue, the player bar, Picks and the album column of track lists, on every
device. **Automatic** picks its first virtual album.

## The related graph (eos)

![The related graph](screenshots/graph.png)

**Show related graph** draws what a track is linked to. Choose what counts as
linked at the top:

- **Related**: the track's composition and work, and their other tracks.
- **Sure links**: the same, keeping only the links that MusicBrainz, a tag or
  a credited person backs up.
- **Sounds alike**: the tracks whose audio is closest. This option appears
  only when the server can compare how tracks sound.

To move around the graph:

- Scroll the mouse wheel to zoom.
- Drag the background to pan.
- Click a node to see its details and actions: **Play**, **Play next**,
  **Expand**, **Centre here** and **Open**.
- Double-click a track to play it. Double-click anything else to expand it.

**Expand** adds a node's neighbours to the graph that's already on screen.
**Centre here** starts a new graph around that node.

## Playing

### The player bar

- **Title**: click it to open the track's details. Click the artist or album
  under it to open their page.
- **Star**: stars the playing track.
- **Previous**: goes back to the previous track. After the first three
  seconds of a track, it restarts the current track instead.
- **Repeat**: each click moves to the next setting: off, the whole queue, the
  current track. On an eos server it's shared like the queue: set it on any of
  your devices, and it stays when playback moves to another one.
- **Seek bar**: drag it, or click it, to move within the track.
- **Volume**: the slider sets the volume. The speaker icon mutes and unmutes.
  While another device plays, they set that device's volume.
- **Devices** (eos, beside the queue button): which of your devices plays.
  See *Your other devices*.

**Space** plays and pauses. Tracks follow each other without a gap.

### The queue

- Double-click an entry to play it.
- Drag an entry to move it. The others make room where it will land.
- Drag an entry onto a playlist (in the sidebar, or the playlist's open page)
  to add it to that playlist. It stays in the queue.
- Click **×** to remove it.
- **Clear** empties the queue.
- Tracks that have played stay in the queue, out of sight. Beside the number
  of tracks, **+N played** brings them back and **hide played** tucks them
  away again.

Right-click an entry for **Play**, **Play next** (moves it up to follow the
current track), **Remove from queue**, **Add to Starred**,
**Go to album**, **Copy title**, **Copy album title** and **Show details**.

kleulir remembers the queue and your place in it. The next time it starts, it
shows the same queue but stays silent until you press Play. Play then resumes
where you left off.

On a server other than eos, kleulir also saves the queue on the server, so
another player signed in with your account can pick it up. When kleulir starts
and finds a newer queue there (saved by another player), it takes that one.

If the server can't be reached, or a track fails to load, the track waits at
its place instead of being skipped. It goes on by itself once playback is
possible again, or when you press Play. If a track can't be played even though
the server is there, kleulir moves on to the next one. After a few such tracks
in a row, it stops.

### Your other devices (eos)

On an eos server, the queue and what's playing are shared by every device
signed in with your account: other copies of kleulir, and other eos players.
One device makes the sound; the others show the same queue and work as its
remote control. Play, pause, the seek bar, Next and Previous, repeat, the queue
and the volume all act on the device that plays.

- Click **Devices** in the player bar for **Play on**: this computer, the
  device playing (with its volume slider), and the others. Click one to move
  playback there; it goes on from the same place. Devices that are offline
  can't be picked; point at one and click **×** to forget it, if you no longer
  use it. It comes back if it connects again.
- While another device plays, a strip over the player bar says **Playing on**
  that device, with **Play here** to bring the sound back to this computer.
- If the device playing loses its connection, the strip turns yellow. It
  stays the playing device, and its place is kept, until it's back or you
  press **Play here**.
- If this computer can't reach the server, it keeps playing what it has and
  tries again by itself; the strip says so. The queue can't be changed until
  it's back.
- Pressing Play when no device is playing makes this computer the one.

When the server can't be reached, the bottom of **Play on** says why. On a
plain OpenSubsonic server nothing is shared, and the Devices button isn't
there.

### Media keys and Windows

The keyboard's media keys work, even while kleulir is hidden in the tray.
Windows' volume pop-up and lock screen show the playing track with its cover.

## The system tray

Under **Settings → System tray**:

- **Closing the window hides kleulir in the tray**: kleulir keeps running,
  and the music keeps playing, after you close the window.
  - Click the tray icon to bring the window back.
  - Right-click it for **Play/Pause**, **Next**, **Previous** and **Quit**.
- **Start kleulir with Windows**: kleulir starts when you sign in to Windows,
  hidden in the tray when the option above is on. If you move kleulir's
  folder, turn this option off and on again.

Only one kleulir runs at a time. Starting it again brings the existing window
to the front.

## Settings

### Display

| Setting | What it does |
| --- | --- |
| Size | Scales everything in the window, from 80% to 175%, on top of Windows' own scaling. |
| Artist column | Width of the artist column in track lists. |
| Track covers | Which album a track is shown with in the queue, the player bar, Picks and the album column of track lists. **Album played from**: the album you played it from. **Main album**: see *A track's details*. **File's album**: the album its file is in. In the queue, applies to tracks queued after you change it. |
| Font | The font for the whole window. |
| Mouse wheel | Lines a list moves for each notch of the wheel. **Windows** uses the system setting. |

A new size or font needs a restart. Settings shows **Restart now** when one is
pending.

### Playback

| Setting | What it does |
| --- | --- |
| Volume levelling | Plays tracks at a similar loudness, using the ReplayGain values stored in the files: **Per track**, **Per album** or **Off**. |
| Pre-amp | Raises or lowers the levelled volume, from −12 to +12 dB. |
| Without values | The volume, from −12 to +12 dB, for tracks that have no ReplayGain values while levelling is on. |
| Streaming | **Original** sends the files as they are. **Opus** or **MP3** has the server convert each track at the bit rate chosen next to it, for a slow connection. Applies from the next track that loads. |
| Output device | Where the sound goes. **System default** follows Windows' default device. |

A converted track has no ReplayGain tags, so kleulir levels it with the values
the server tells it. Per album and the output device need mpv; see *Without
mpv* below.

### Accent colour

The colour of the current selection and the playing track. Pick a swatch, or
type a hex colour such as `#38b48b` and click **Apply**.

### Library

kleulir reads albums, artists and playlists from the server when it starts.
After something changes on the server, click **Refresh** to read them again.

On an eos server, **Show links the server only estimated** shows or hides the
arrangements, compositions and works that a rule or a language model suggested
and nobody has confirmed yet. Changing it reads the library again.

### Users (eos, administrators)

Shown when you are signed in to an eos server as an administrator.

- The list has everyone who may sign in. **Administrator** makes a user one,
  or takes that away.
- **Set password** gives a user a new password.
- **Delete** removes a user. Click twice. Their playlists, stars, devices and
  share links go with them, and none of it comes back.
- To add a user, type a name and a password and click **Add user**. A name
  may have letters, digits, `.`, `_` and `-`.

You can't change your own role or delete yourself here: another administrator
does that. The server always keeps one administrator.

### Server (eos, administrators)

**Share links** turns share links on or off for everyone on the server. Off,
existing links stop working but are not deleted.

If the server has no public address set (`share.public_url` in its config
file), links start with the address kleulir reaches it at, which may open only
inside your network. Settings says so.

### Screenshots

**F12** saves the window as a picture, by default in `Pictures\kleulir`.
**Choose…** sets another folder, and **Default** goes back to Pictures.

Windows' controlled folder access can stop kleulir from writing to the folder.
When that happens, the picture is saved somewhere else, and a message says
where.

### About

kleulir's version, whether it plays through mpv or the Windows media player,
and the version of Qt it runs on. kleulir is free software under the GNU
General Public License, version 3 or later, and comes with no warranty.

- **Licence** opens the licence text.
- **Third-party licences** opens the folder with the licences of the software
  that comes with kleulir (mpv, Qt and others).
- **Source code** opens kleulir's page on GitHub.

## Without mpv

kleulir plays through mpv, which comes in the same folder. If mpv is missing,
kleulir uses the Windows media player instead, and:

- seeking is less exact.
- the output device can't be chosen.
- volume levelling is per track only.

**Settings → About → Playback** shows which one is in use.

## Keyboard shortcuts

| Key | Does |
| --- | --- |
| Space | Play / pause |
| Ctrl+K, Ctrl+F | Search |
| Esc | Clear the search (in the search box) or the selection (in a list) |
| Alt+Left, Alt+Right | Back, forward |
| Ctrl+A | Select all tracks in a list |
| Enter | Play the selected tracks |
| F12 | Save the window as a picture |

## Where kleulir keeps things

- Settings: the registry, under `HKEY_CURRENT_USER\Software\kleulir\kleulir`.
- Cover cache and the saved queue: `%LOCALAPPDATA%\kleulir\kleulir`.
- Sign-in key: Windows Credential Manager.
