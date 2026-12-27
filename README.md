# Marked for Death

Marked for Death is a PvP tracking addon for WoW: Forever. Keep track of who you've killed, who's killed you, and how you stack up against your friends and guildies in both world PvP and battlegrounds.

Got ganked while leveling? The addon remembers who killed you and lets you know when they're nearby again. You can also add players to your kill list manually if you've got a score to settle.

## Features

- **PvP Tracking:** Track kills, deaths, K/D, kill streaks, revenge kills, and more across world PvP and battlegrounds.
- **Kill Lists:** Keep a record of your enemies and get visual and audio alerts when marked players are nearby.
- **Leaderboards:** Compete with friends and guildies who use the addon. World PvP and battlegrounds have separate leaderboards.
- **Guild Sightings:** When a guildie spots a player you're after, you hear where: "Grim Halloway seen by Xeph at Tarren Mill".
- **Call for Help:** Ganked? One click tells your guild and group where you are and who is on you. Those who answer get a waypoint, and your attackers count as marked for them.
- **Bounties and Kill on Sight:** Put a bounty (with a reward if you like) or a kill-on-sight order on a player. Friends and guildies who use the addon get an alert when that player is near. Whoever kills them first claims the bounty, and your guild hears about it.
- **Matchups:** See how you fare against different classes, races, levels, and group sizes.
- **PvP History:** Look back through your fights, see who you've fought alongside, and keep track of your rivalries.
- **Kill Announcements:** Revenge kills, double kills, killing sprees, rampages, and more.
- **Battleground Recaps:** Review your killing blows, assists, deaths, and streaks after each BG.
- **Compact Tracker:** Your session and daily PvP stats on screen. Add a leaderboard meter to compare kills with friends and guildies.
- **The Purge:** Challenge your party, raid or guild to a timed world PvP event. Whoever gets the most killing blows wins.
- **Pest Control:** The same, against one race: Pest Control: Gnomes, Pest Control: Orcs and so on. Most killing blows in the time, or first to N.
- **Guild War:** The same, against one enemy guild: only killing blows on its members count.
- **Turf War:** The same, in one place: only killing blows in Tarren Mill (say) count.
- **Last One Standing:** Die to an enemy player and you're out. The last one standing wins.
- **Put it anywhere:** Every part of the addon on screen can be dragged where you want it, even the alert banner and the countdown, and every popup can be told "Don't show again".

Some of your lifetime PvP stats are pulled directly from the game, so you're not necessarily starting from zero when you install the addon.

Type `/mfd` to get started.

Happy hunting!

## Screenshots

Drawn from demo data (the players and numbers are made up).

**Kill announcement**: comes up on your screen when you get a kill in world PvP.

![Kill announcement](docs/images/kill-announcement.svg)

**Alert**: when someone on your list is nearby.

![Alert](docs/images/alert.svg)

**Leaderboard**: friends and guild, world PvP and battlegrounds apart.

![Leaderboard](docs/images/leaderboard.svg)

**Leaderboard meter**: the tracker shows where you stand (#3 of 10). Click it for bars, like a damage meter. During a Purge, it shows killing blows instead.

![Leaderboard meter](docs/images/compact-meter.svg) ![The Purge](docs/images/compact-purge.svg)

**The Purge**: pick a group and a duration, see who signs up, then start the countdown.

![Propose a Purge](docs/images/purge.svg)

![Sign-up check](docs/images/purge-check.svg) ![Signed up: Withdraw](docs/images/purge-check-signed.svg) ![Leader's sign-up check](docs/images/purge-check-driver.svg)

![Invitation to a Purge in progress](docs/images/purge-invite.svg)

![Countdown](docs/images/purge-countdown.svg)

![Sign-up on the Purge tab](docs/images/purge-signup.svg)

![The Purge in progress](docs/images/purge-running.svg)

![Final standings](docs/images/purge-results.svg)

**Pest Control**: a Purge against one race. It is named for the race: Pest Control: Gnomes, Pest Control: Orcs. Win with the most killing blows in the time, or be first to 5, 10, 15 or 25. Only the other faction's races are offered.

![Call in Pest Control](docs/images/hunt.svg)

![Pest Control sign-up check](docs/images/hunt-check.svg)

![Pest Control: Orcs in progress](docs/images/hunt-running.svg)

**Pest Control target button**: during Pest Control, each click targets the next player of that race, and no one else.

![Pest Control target button](docs/images/hunt-target.svg)

**Guild War**: a Purge against one enemy guild. Type its name (the list of guilds you have fought narrows as you type), or start one from Enemies > Guilds.

![Call a Guild War](docs/images/war.svg)

![Picking the guild](docs/images/war-pick.svg)

![Guild War in progress](docs/images/war-running.svg)

**Turf War**: a Purge over one place. Only killing blows there count.

![Call a Turf War](docs/images/turf.svg)

![Picking the place](docs/images/turf-pick.svg)

![Turf War in progress](docs/images/turf-running.svg)

**Last One Standing**: die to an enemy player and you're out. The last one standing wins.

![Call a Last One Standing](docs/images/last.svg)

![Last One Standing in progress](docs/images/last-running.svg)

**Call for help**: after an enemy player kills you, or with `/mfd sos` or its key at any time. Guild and group members get a line in chat, and those in your zone the popup too.

![Call for help?](docs/images/help-prompt.svg) ![A guild member needs help](docs/images/help-call.svg)

**Bounties**: the bounties and kill-on-sight orders you, your guild and your friends have put up.

![Bounties](docs/images/bounties.svg)

**Bounty alert**: when someone with a bounty on them is nearby.

![Bounty alert](docs/images/bounty-alert.svg)

**Watching**: players you want to be alerted about, just for you.

![Watching](docs/images/watching.svg)

**Guilds**: the enemy guilds you have fought, with Kill on sight and Guild War on each row.

![Guilds](docs/images/guilds.svg)

**Kill list**: who killed you, alone or as a group, and who gets an alert.

![Killed me](docs/images/killed-me.svg)

**History**

![History](docs/images/history.svg)

**History, 12 weeks** (one column per calendar week, Monday to Sunday; **< Earlier** pages back)

![History, 12 weeks](docs/images/history-weeks.svg)

![History, the 12 weeks before](docs/images/history-earlier.svg)

**Matchups**

![Matchups](docs/images/matchups.svg)

**Stats**

![Stats](docs/images/stats.svg)

**Settings**

![Settings](docs/images/settings.svg)

## How it works, in detail

- **Alert**: banner, sound, red flash and a target button when a marked player is seen
  (nameplate, target, focus or mouseover). Turn enemy nameplates on.
- **Target button**: click it, or bind a key under Key Bindings > AddOns > Marked for
  Death. Shift-drag to move it. It is only visible while a marked player is in sight (during combat it sits there transparent, because it cannot be shown mid-fight). With several marked players nearby, each press targets the next one. Addon code
  cannot change the button in combat, so its macros are built beforehand and stepped
  through by a secure handler; they cover the players in sight plus as many others as fit.
- **Enemies** (`/mfd`): Killed me / My kills / Watching / Guilds. Click a column to sort (click again to reverse, again to clear); shift-click adds further columns as tie breakers. The Alert checkbox decides per player
  whether they set off the alert; `x` removes a player.
- **Kill announcements**: a world PvP kill gets a banner and a chat line with a headline
  (First Blood, Revenge, Score Settled, Hat Trick, Rampage ...), a line about the victim
  and the score against them. The score ends with your kill number: your Kills on the world
  PvP leaderboard (crimes count as kills), saying whether this one was honorable or a crime, as in
  "lifetime kill #226 (honorable #225)" or "(crime #2)". `/mfd brag`
  turns it off; `/mfd test kill` previews it.
  Kills within 12 seconds of each other are a Double / Triple / Quad / Penta Kill, and
  kill streaks without dying are a Killing Spree, Rampage and so on. An announcer says
  them: three voices come with the addon (Arena, Sauerbraten, Warlord) and the settings
  choose which. None has every line; a line a voice lacks plays the game's fanfare. The voices are
  their authors' work under Creative Commons licences: see `Sounds/CREDITS.txt`. You can add
  a voice of your own: see [Your own announcer voice](#your-own-announcer-voice).
- **Scanning**: every enemy player with a nameplate is checked against the list about
  three times a second, so the range is the nameplate range (and line of sight); your
  target, focus, mouseover and your group's targets are checked too. With nobody in sight, the target key becomes a long range scan
  (the RareScanner trick): each press tries `/targetexact` on the next few players of your
  list, which reaches further than nameplates and needs no line of sight. `/mfd macro`
  makes an action bar macro for it. `/mfd scan` says
  what the addon can see right now.
- **Chat posts** (set in the settings):
  - *Guild chat*: a world PvP multi kill of 5 or more, posted once, when the kills stop chaining
    (12 seconds after the last one), with the number it ended at: "Xeph got a PENTA KILL",
    "Xeph got a MASSACRE: 7 kills".
  - *Party or raid chat*: a line for each of your world PvP kills (not in battlegrounds or
    dungeons), to the raid when you are in one: "Xeph killed Evermere Goldrune: DOUBLE KILL, 3 in
    a row". Only the player who landed the killing blow posts it, so two of you in one fight do
    not both say it. Auto (the default) posts only while someone else in the group runs the addon
    too; the settings can make it Always or Never.
    `/mfd scan` lists who in your group runs the addon and where your kills are posted.
  - `/mfd test posts` shows the lines in your own chat window without sending them.
- **Groups**: addons in the same group tell each other about kills. A groupmate's kill of an
  enemy player you were near counts as yours too, also when the game gives no honor for it
  (a low-level player), and so does the game's own record of a groupmate's killing blow.
- **Kill on Sight** (`/mfd kos`, the box in the settings, the Kill on Sight switch on the compact tracker, or a key under Key Bindings >
  AddOns > Marked for Death; off by default): in world PvP, every living enemy player you
  can attack counts as marked while in sight. Each one gets the alert, under the title
  KILL ON SIGHT, and the target button, so one press of the target key targets them and
  further presses go through the others. Nobody is added to your list. The target key
  also ends on the nearest enemy player, so it finds someone who turned up mid-fight.
  The game does not let an addon target for you: it always takes that one key press or
  click. Several enemies arriving together make one sound, not one each. It does nothing
  in battlegrounds.
- **Target badge**: while your target is someone on the list, a small tag shows MARKED
  (or "On your list") with the score. Click it for your history with them; shift-drag
  to move it (`/mfd test` shows it for a few seconds so it can be placed).
- **The window** (`/mfd`) has five tabs: **Enemies** (Killed me, My kills, Watching, Guilds), **History** (History,
  Matchups), **Friends & Guild** (Leaderboard, Bounties), **Events** (world PvP events: The Purge, Pest Control, Guild War, Turf War, Last One Standing) and **Stats**. The buttons under a tab
  switch between its views, and each tab comes back to the view you last had open. Settings and
  the compact tracker are the buttons in the title bar.
- **Groups**: the Killed me and My kills tabs are one flat list of who did it: a
  "Group of N" row for players who killed you together (or whom you killed in one
  fight: the same combat, or within 30 seconds of the kill before) next to a row for each player who did
  it alone. Click a group to open it and see its players, each with their own numbers
  and Alert box; right-click it for the group's history. A player's tooltip lists the
  groups they were part of.
- **Groups in History and Matchups**: in the History list a death by several players,
  or a fight with several kills, is one "Group of N" row; click to open it, right-click
  to see only that group. Looking at one player, their group kills and deaths are shown
  as the whole group with that player named first. Matchups counts the size-of-fight record in fights: a fight
  with several kills is one win, a group death one loss, and the number of players who killed you together
  counts as the least number of enemies in that fight.
- **Battle buddies**: every kill notes the players on your side who were attacking the one you
  killed, whether they are in your group or not. The Stats tab ranks the top five by world PvP kills
  made together, kill announcements say "with Ann, Bob", and a History entry's tooltip lists them. The
  game does not tell addons who dealt damage, so "attacking" means: in combat with that enemy as their
  target, in the 15 seconds before the kill. Players outside your group are only seen when they have a
  nameplate (turn friendly nameplates on), or are your target, focus or mouseover.
- **Fight size**: every kill and death notes the fight as "1v3": your side (you and the
  group members close by) against the enemy players who had you targeted, were your
  target in combat, or were killed by you in the last 15 seconds. It shows in History,
  in kill and death messages, and as outnumbered / even / with the numbers in Matchups.
- **Search**: one box at the right of the tab row, in the same place on every view with a list. On
  Killed me and My kills it narrows the list to matching names (a group matches when any of its players
  does); on History it searches players and zones; on the Leaderboard players and classes. Escape or
  the x clears it.
- **Leaderboard** tab (`/mfd board`): you against the friends and guild members who also run the addon.
  World PvP and battlegrounds are separate boards (buttons switch), so a battleground grinder
  does not bury the world PvP ranking; a third, Total, adds the two together. Each shows kills, deaths, kills per death, killing blows, best
  streak (kills in a row without dying), fights won outnumbered and crimes; click a
  column to rank by it. Buttons narrow it to friends or to the guild; a search keeps everyone's rank as it is on the whole board.
  **Post to chat** sends the top five of the board as it is ranked now, each with their crimes (so
  nobody shows off kills of players far below them), to wherever your chat box is set
  to talk (say, party, guild, a whisper ...); shift-click a player to put just their line into the chat
  box. The numbers start from the game's own
  all-time counts (Achievements, Statistics tab), so what happened before the addon counts:
  world kills from "World Honorable Kills", plus the crimes the addon recorded (the game leaves those out); battleground kills are killing blows only
  ("Battleground Killing Blows": honorable kills there are mostly somebody else's); battleground deaths
  are the "Deaths in ..." count of each battleground added up; world deaths are "Total deaths from other
  players" less those. `/mfd gamestats` shows what was found. Your row is the character you are
  logged in on: each character sends its own numbers, even where several share a name. The kills and
  deaths the addon recorded before it told characters apart go to the first character to log in at
  least as high a level as they were made at; `/mfd claim` gives them to the one you are on instead.
  Players stay on the board while
  offline, with their last numbers. Guild numbers are also passed along: when a guild member logs in, the
  members who are on send what they hold of the rest of the guild, so the guild's board fills in even
  for members who are never on at the same time. Your own numbers are sent to those players only: on the guild's
  addon channel, and as addon whispers to friends and Battle.net friends who are on.
- **Turf War** (Events > Turf War, or `/mfd turf`): a Purge where only killing blows in one place count, named for
  it: "Turf War: Tarren Mill". **Most in the time** or **First to** a number, as for Pest Control.
  - **Place.** Typed in a box: the list under it starts with where you are now (marked "here") and its zone, then
    the places where you have fought most in world PvP, then their zones, and narrows as you type. Click one, or
    use the arrow keys and Enter; Enter on a place not on the list takes it as typed. A place is a sub zone
    (Tarren Mill) or a whole zone (Hillsbrad Foothills: anywhere in it counts).
  - A kill counts by where you were when you made it.
  - Chat commands: `/mfd turf propose [here | <place>] [first <n>] [party | raid | guild] [minutes]`, for example
    `/mfd turf propose tarren first 10` (part of a name finds a place you have fought in), and the same `signup`,
    `leave` and so on as the Purge. `/mfd test turf` tries one where you are.
- **Last One Standing** (Events > Last Standing, or `/mfd last`): an elimination. It is proposed, signed up for and
  started like the Purge, but once an enemy player kills you in world PvP you're out: your killing blows stop
  counting, everyone in it is told ("Wren is out. 2 players standing"), and you drop below those still
  standing. It ends as soon as one is left, who wins. If the time runs out first, the most killing blows of
  those still standing wins.
  - Nobody can join once it has started (the countdown included), and leaving counts as going out.
  - Only deaths to enemy players count, not to guards or monsters, nor in battlegrounds and instances.
  - Chat commands: `/mfd last propose [party | raid | guild] [minutes]`, and the same `signup`, `leave` and so
    on as the Purge. `/mfd test last` tries one alone.
- **Guild sightings**: when you see a player you have marked, or one with a bounty or kill on sight on them,
  in world PvP, the addon tells your guild and group where (at most once a minute per player). Whoever there is
  after that player too gets a line in chat: "Grim Halloway (bounty) seen by Xeph at Tarren Mill, Hillsbrad
  Foothills" (at most once in 5 minutes per player, and not while you can see them yourself). The Bounties view
  says where an open one was last seen ("Seen 5m ago, Tarren Mill"), Watching shows the guild's sighting when it
  is newer than yours ("Tarren Mill (Xeph)"), and a player's tooltip on the list says who saw them. Settings >
  Guild sightings turns the chat line off; your own sightings are still shared.
- **Call for help** (`/mfd sos`, or a key under Key Bindings > AddOns > Marked for Death): tells your guild,
  and your party or raid, where you are and who is on you, to everyone there who runs the addon.
  - **After a death.** When enemy players kill you in world PvP, a prompt offers to call for help on them
    ("Killed by Grim Halloway (60 Warrior) + 2"). When the same player has killed you 3 times in 5 minutes, it
    says you're being camped. Call for help, or Not now (it goes by itself after a minute). **Don't show again**
    on it (or Settings > Call for help prompt) stops the prompt; `/mfd sos` still calls, and being camped is
    still said in chat. It also comes up after a death nobody can be blamed for, when enemy players were near.
  - **At any time.** `/mfd sos` calls on whoever has had you targeted in the last 30 seconds, or your enemy
    target, or with nobody on you, just says where you are. Not in battlegrounds or instances, and not twice in
    20 seconds.
  - **Getting a call.** In the same zone, a popup with where (and the map coordinates, when the game gives
    them) and who: **On my way** or **Can't**. Everyone gets a line in chat. `/mfd sos answer` is On my way to
    the last call, `/mfd sos show` brings it back. Settings > Calls for help, or **Don't show again** on the popup,
    turns the popups off (the line in chat stays).
  - **On my way** tells the caller ("Wren is on the way (2 coming)"), puts a waypoint on the map (with TomTom,
    or the game's own map pin where it has one), and for 10 minutes their attackers count as marked for you:
    the alert, under HELP, and the target button find them.
- **Bounties** tab (`/mfd bounties`): bounties and kill on sight, shared with the friends and guild
  members who also run the addon. Type a player's name (or target them) at the bottom and choose
  **Put up a bounty**, with an optional reward, or **Kill on sight**. `/mfd bounty <name> [reward]` and
  `/mfd kos <name>` do the same from chat. Each lasts 7 days unless you change it with the buttons at
  the top (1 to 30 days). You have one per player: putting up another, of either kind, replaces it.
  - Everyone who has it gets the alert when that player is in sight in world PvP, under BOUNTY or
    KILL ON SIGHT, with who put it up and the reward. The player is also on the target button, and
    a tag on your target says so. The Bounties box in the settings turns these alerts off.
  - A bounty is claimed by the first killing blow, or a kill made alone, outside battlegrounds and
    dungeons. The claim goes to the guild chat (with "Post to guild chat" on), and the player who put
    it up is told who to pay. The reward is only words: the addon does not hand out gold. A claimed
    bounty stays on the tab for a day.
  - Kill on sight is not claimed by a kill. It stays up until it runs out or you take it down.
  - Only the one who put it up can take it down (the x on its row). It comes down for everyone.
  - Who sees what: what you put up goes to your guild and to friends and Battle.net friends who are on.
    A guild member's goes to the guild, and guild members who are on pass the guild's list to anyone
    who logs in. A friend's is shown to you only, never passed on to your guild.
- **Guilds** (Enemies > Guilds, or `/mfd guilds`): the enemy guilds of the players who killed you or
  whom you killed, from the guild each player was in at the time, with how many of their members you
  have met, how often they killed you and you them, and when you last fought. A row's tooltip names
  the members. **Kill on sight** on a row, or a guild's name typed at the bottom (nothing typed takes
  your target's guild), puts the whole guild on kill on sight; `/mfd kosguild <guild>` does the same
  from chat. It is shared like kill on sight on a player and lasts as long, and you, and friends and
  guild members who run the addon, are alerted when any member of that guild is in sight in world
  PvP. It is listed on the Bounties tab too. The one who put it up takes it down with **Take down** on
  its row, or the x on the Bounties tab. Your own guild can't be put on kill on sight.
- **Matchups** tab: kills and deaths against each class (best first), each race, and
  players above, at or below your level, with your best and worst class called out.
  World PvP by default; buttons switch to battlegrounds or the total.
- **Compact tracker** (`/mfd compact`, or the Compact button in the window): a small
  movable box with kills and deaths this session and today, your kill streak and the
  latest kill or death. Click opens the list, right-click hides it. A session carries
  on through a `/reload` or a relog within five minutes.
  - **Leaderboard meter**: a line under the tracker says where you stand among the friends and
    guild members on the Leaderboard, such as "#3 of 10", ranked by kills. During a Purge it shows your
    place in the Purge instead. Click the line (or `/mfd meter`, or Settings > Tracker) to open bars, as
    in a damage meter: the top five, and if you're lower, the fifth bar with your rank. Right-click it
    to switch between world PvP kills, battleground killing blows and both (during a Purge, it opens
    the Purge tab).
- **The Purge** (Events > The Purge, or `/mfd purge`): challenge your party, raid or guild
  to a timed world PvP event. Whoever gets the most killing blows on enemy players wins.
  1. **Propose.** Choose party, raid or guild and a duration. The tab offers 15 minutes to 3 hours;
     the chat command takes 5 minutes to 12 hours. You're signed up automatically. Party and raid
     members don't have to be guildies.
  2. **Sign up.** Everyone with the addon gets a sign-up check, like a ready check, with a check mark
     or an X for each answer. Click **Sign up** or **Decline**. Declining closes the check; you can
     still sign up from the Purge tab until the countdown starts. Once signed up, **Withdraw** (on the
     check or the Purge tab, or `/mfd purge withdraw`) takes you back out, and you can sign up again
     until it starts. After the start, **Leave** does the same. The Purge tab also lists who is in
     and out. If you close the check (or press Escape), `/mfd purge` or the Purge tab brings it back.
  3. **Start.** The leader's **Start** lights up once two players have signed up, and they have 1
     minute to press it. If nobody else signs up in that minute, the Purge is cancelled. After a
     10-second countdown, the Purge begins. The countdown sounds like the game's own, or, if you use
     DBM or BigWigs, counts down the last five in the voice you picked there. You can join late or leave at any time. If you join
     late, only killing blows after you join count; if you leave and come back, your earlier ones
     still count.
  - **Several at once.** Different players in the same guild or group can run their own Purges side
    by side, say a quick 15-minute one and a 2-hour one. You can be in only one event at a time: to
    join another, leave the one you're in. Invitations to the others then come as one line in chat.
    The Purge tab has a button for each one that is on.
  - **Trying it alone.** `/mfd test purge` has a made-up player propose a Purge, so you can see
    the sign-up check, the countdown and the standings without a guild. `/mfd test purge two` adds
    one in sign-up and one running alongside, `kills` gives the made-up players killing blows, `end`
    ends theirs for the results, and `off` clears them. Nothing about them is sent to anyone, and they
    are gone at your next login.
  - **Taking over.** If the leader leaves, goes AFK or disconnects, any participant can take over. If
    two players take over at the same time, the first name alphabetically wins.
  - Only world PvP killing blows count. Assists and BGs don't.
  - **Event invites** (Settings > Alert, for every event): **Always**, **World only**
    (no popups in dungeons, raids, BGs or arenas; it shows after you leave) or **Never** (join from
    the Events tab). Without a popup you get one line in chat instead. **Don't show again** on an invite or
    someone else's sign-up check sets it to Never.
  - The Purge tab and the leaderboard meter show the standings while it runs and for an hour after
    (the meter shows the one you're in). Players who log in or join the group during a Purge are
    told about it.
  - **Results.** Everyone who took part gets a popup with the final standings and a fanfare. The
    leader posts the winner, runners-up and totals back where the Purge came from: guild chat for a
    guild Purge, that group's chat for a party or raid one (raid chat if the party became a raid). If
    the leader is gone or can't post there (in another group, or in a battleground), the next
    participant alphabetically posts instead. Posts follow your Post to guild chat and Post to group
    chat settings. **Show results** on the Purge tab brings the standings back.
  - Chat commands: `/mfd purge propose [party | raid | guild] [minutes]`, `signup`, `decline`,
    `join`, `leave`, `start`, `cancel`, `end`, `takeover`, `status`. `/mfd purge help` lists them.
- **Pest Control** (Events > Pest Control, or `/mfd pest`): a Purge where only killing blows on one race
  count. It works like the Purge (sign-up check, countdown, results, taking over, one event at a
  time), with two more choices:
  - **Race.** The other faction's races, plus any other race you have met among enemies in world PvP
    (never your own faction's). It is named for the race: "Pest Control: Gnomes", "Pest Control:
    Night Elves" (the tracker shows just "Gnomes").
  - **Win.** **Most in the time**, like a Purge (then pick its duration), or **First to** 5, 10, 15 or
    25 killing blows (then pick how many): it ends as soon as someone gets there. If nobody
    has after 3 hours, it ends there and the most wins. (`/mfd pest propose` takes another limit in
    minutes.)
  - **Target button.** Once a Pest Control you're in has started, a button comes up with the race on it
    (shift-drag to move it). Each click targets the next player of that race in sight, and only
    that race. With none in sight, it scans further out for the players of that race you have met,
    the way the marked-player button does. Bind a key under Key Bindings > AddOns > Marked for
    Death ("Pest Control: target that race"), or put `/mfd pest macro` on an action bar.
  - Chat commands: `/mfd pest propose <race> [first <n>] [party | raid | guild] [minutes]`, for
    example `/mfd pest propose gnome first 10 guild 60`, and the same `signup`, `leave` and so on as
    the Purge (each acts on Pest Control only, as `/mfd purge` acts on Purges only; `/mfd hunt`, its first
    name, still works). `/mfd pest macro` makes the target macro. `/mfd test pest` tries one alone.
- **Guild War** (Events > Guild War, `/mfd war`, or the Guild War button on a row of Enemies > Guilds): a Purge
  where only killing blows on the members of one enemy guild count, named for it: "Guild War: <Bloodfang
  Raiders>". It works like Pest Control: the same sign-up check, countdown and results, **Most in the time** or
  **First to** a number, and the same target button, which then targets that guild's members only (the
  key is "Pest Control / Guild War: target them"; `/mfd war macro` makes the action bar macro).
  - **Guild.** Typed in a box: the list under it starts with your target's guild (when it is an enemy player in
    one), then the enemy guilds of the players you have fought, most fights first, and narrows as you type
    (Raid finds Bloodfang Raiders). Enter on a guild not on the list takes it as typed.
  - A kill counts when the game showed the player in that guild when you killed them, so players you
    have only seen out of their guild, or never seen at all, do not count.
  - Chat commands: `/mfd war propose [<guild> | target] [first <n>] [party | raid | guild] [minutes]`, for
    example `/mfd war propose bloodfang first 10` (part of a guild's name finds one you have fought), and the
    same `signup`, `leave` and so on as the Purge. `/mfd test war` tries one alone.
- **Stats** tab (`/mfd stats [world | bg]` prints the same numbers in chat): buttons switch between World PvP,
  Battlegrounds and Total, as on Matchups (World / BGs / Total on the Leaderboard). The tiles lead with the game's own all-time counts
  (Achievements, Statistics tab), read per character and added up over the account, so what happened
  before the addon counts: honorable kills (world, battleground or total), killing blows, deaths to players and kills per
  death. Best streak, fights won outnumbered, players killed, killed by, revenge kills and the names
  under them (nemesis, favorite prey, zones, battle buddies) come from the addon's own records.
- **Crimes** (dishonorable kills): kills of players so far below your level that they gave no honor (gray to
  you). On the Stats tab and as a Leaderboard column. The game sends no honor message for such a kill,
  so only the ones where the killing blow was yours, or a groupmate's in a fight you were in, are recorded,
  from the time the addon was installed.
- **Battlegrounds** are quieter: only your own killing blows count for streaks and multi
  kills, and only those moments show, as a small toast. Honor kills without the blow are
  logged as assists. A marked player is announced once per match with a toast. A death
  is pinned on a player only when the death recap names them or exactly one enemy had
  you targeted. A recap (killing blows, assists, deaths, best streak, most killed,
  killed you most) is shown when the match ends or you leave.
- **History** tab (`/mfd history [name]`): every kill and death is kept. A chart shows
  kills and deaths over time (7 days to all time), with type and search filters; click
  a chart column to list just that span, click a player anywhere to see only them.
  Point at a column for its day's (or week's) kills, deaths and kills per death. Above the chart are
  the totals for what it shows ("Past 30 days: 117 kills  53 deaths  2.21 per death"; the column's own
  once one is clicked) and the most kills and deaths in one of its days, weeks or months.
  12 weeks has one column per calendar week (Monday to Sunday). **< Earlier** and **Later >** under the chart
  page back and forth one range at a time (the 12 weeks before, the 30 days before, and so
  on), the list with it, so you can see how any week went. All time, once it covers more
  than two months, is drawn in whole weeks too. Crimes (dishonorable kills) count in it like any other kill.
  The `x` on an entry deletes it and takes it out of the counts and lifetime stats.
- **Watching** (Enemies > Watching): Killed me and My kills only hold real kills and deaths. To be
  alerted about any other enemy, type their name in the box at the bottom and press **Watch** or
  Enter (or `/mfd add <name>`; nothing typed takes your target). Players known to be of your own
  faction can't be watched, as they can't be given a bounty or kill on sight. Watched players are alerted on like a
  player who killed you, for you alone: a watch is never sent to friends or guild and does not
  run out. The view lists each one with what the game last showed of them (level, race and
  class, when and where last seen); the x stops watching; `/mfd remove <name>` also takes them off Killed me and My kills. A player can be
  watched and on Killed me or My kills at the same time. Players added by hand to the list in
  older versions move to the watch list. Clicking the box lists the enemy players seen in the
  last half hour, newest first, and typing narrows it: click one to fill in their name, spelt
  as the game spells it. Enemy players cannot be looked up with `/who`, so check the spelling
  of a name typed by hand.
- **Player details**: level, race, class, sex, guild, faction and max health are captured
  whenever a player is seen and shown in the list and its row tooltips.
- **Settings** (the Settings button at the top of the window, or `/mfd settings`): turn off the
  alert sound, the kill sounds (announcer voice, fanfare, chime), the screen flash, the chat
  line, the kill announcements, the guild and party chat posts or the compact tracker, each on its own, and choose the
  announcer voice (clicking one plays a line of it). Two buttons there
  preview the alert and a kill. `/mfd sound` turns every sound on or off at once.
- **Moving things.** Every part of the addon on screen stays where you leave it:
  - The window, the tracker and the popups (call for help, calls for help, event invite, sign-up check,
    results): drag them. The target buttons and the tag on your target: shift-drag (a plain click targets).
  - The alert banner, the battleground streak and the event countdown let your clicks through to the game, but
    for a shift-drag: with shift held they take the mouse, and they stay up while you drag them.
  - The target buttons can't move in a fight (the game doesn't allow it).
  - Settings > Reset positions, or `/mfd move reset`, puts everything back where it starts.
- `/mfd add <name>` (watch for them), `/mfd remove <name>`, `/mfd kosguild <guild>` (a whole guild on
  kill on sight), `/mfd guilds`, `/mfd stats`, `/mfd test`, `/mfd sound|flash|chat`, `/mfd debug`.

## Your own announcer voice

A voice of your own is a small addon of its own, beside Marked for Death, so an update of
Marked for Death never deletes it. Once it is there and filled in properly, its name appears
as one more button under **Announcer voice** in the settings. Without one, only the three
voices that come with the addon are offered.

1. Make a folder in the game's `Interface/AddOns`, next to `MarkedForDeath`. Any name works;
   this example uses `MarkedForDeath_MyVoice`.
2. Put your sound files in it, as `.mp3` or `.ogg`, named after the lines they are for:

   | File name | Said when |
   | --- | --- |
   | `first_blood` | your first kill of a player |
   | `double_kill`, `triple_kill`, `quad_kill`, `penta_kill`, `massacre` | 2, 3, 4, 5, 6 or more kills within 12 seconds of each other |
   | `killing_spree`, `rampage`, `unstoppable`, `legendary` | 3, 5, 7, 10 kills in a row without dying |
   | `revenge` | your first kill of someone who had killed you |
   | `score_settled` | your kills of them draw level with theirs of you |
   | `tables_turned` | your kills of them pass theirs of you |
   | `purge_over` | The Purge ends (without it, the game's boss-kill fanfare plays) |

   You do not need all of them: a line with no file plays the game's fanfare. A line can have
   more than one take, as `double_kill_2.mp3`, `double_kill_3.mp3`, `double_kill_4.mp3`; one
   is picked at random each time.
3. Add a file `MarkedForDeath_MyVoice.toc` (the same name as the folder):

   ```
   ## Interface: 16001
   ## Title: Marked for Death - My voice
   voice.lua
   ```
4. Add a file `voice.lua` that says where the files are and which ones there are:

   ```lua
   MarkedForDeath_Voices = MarkedForDeath_Voices or {}
   table.insert(MarkedForDeath_Voices, {
       name = "My voice",                                    -- on its button: 16 letters at most
       folder = "Interface\\AddOns\\MarkedForDeath_MyVoice\\", -- the folder from step 1
       files = {                                             -- every sound file in it
           "first_blood.mp3",
           "double_kill.mp3", "double_kill_2.mp3",
           "triple_kill.mp3",
       },
   })
   ```
5. Restart the game (a `/reload` does not find new files or addons), open `/mfd settings` and
   click your voice. `/mfd test kill 2`, `/mfd test streak 5` and `/mfd test first` play its lines.

If the button does not appear, something in `voice.lua` is not right: the name is missing or
longer than 16 letters, the folder does not start with `Interface\\AddOns\\`, or none of the
listed files is named after a line above. `/mfd debug` followed by `/reload` and opening the
settings says which. You can have several voices of your own, each in a folder of its own like this one (or all
listed in one `voice.lua`); up to seven are shown.

On a Mac, `tools/make_sounds.sh` makes a complete example (`dist/MarkedForDeath_MyVoice`, from
macOS speech) to copy into `Interface/AddOns`.

## How kills and deaths are detected

Forever gives addons no combat log.

- My kills: the honor kill message, "You have slain X!" (for players seen nearby), and
  `PARTY_KILL` when I am the attacker and the victim is a player.
- My deaths: the death recap when the client provides one; otherwise the enemy players
  who had me targeted in the 8 seconds before I died; otherwise the enemy player I had
  targeted while in combat. This is a best guess, and several players can share a death.

## Development

`luajit tests/run.lua` from the repo root runs the headless checks. The game folder
`Interface/AddOns/MarkedForDeath` is a symlink to `MarkedForDeath/` here.

[docs/flows.md](docs/flows.md) charts how the parts work together: startup and the timers, a kill or a death
being recorded, the scan for enemies, calls for help, the leaderboard and the send queue, and an event's life,
its messages and its driver.

### Pictures without the game

`tools/render.sh` draws every window of the addon with demo data, without the game: `tools/render/wow.lua`
stands in for the game's UI (frames, anchors, textures, text) and writes SVG, and `tools/render/demo.lua`
fills the addon with a few made-up months of PvP and opens each view. It needs `luajit`; PNGs also need
`rsvg-convert` (`brew install librsvg`).

- `tools/render.sh` writes PNGs and SVGs to `dist/renders` (for CurseForge, or just to look).
- `tools/render.sh docs/images` refreshes the pictures in this README. The pre-commit hook does this for
  every commit (turn it on once per clone: `git config core.hooksPath .githooks`), drawing from what is
  staged rather than the working tree, so the pictures always match the code; it also runs the tests on
  what is staged and refuses the commit if they fail. A release fails when the pictures do not match.
- `tools/render_compare.sh main` draws this checkout and `main` and lists the views that differ.
- `tools/flows.sh` draws the charts in [docs/flows.md](docs/flows.md) to `dist/flows` (Mermaid source and PNG;
  the PNGs need Node, for `npx @mermaid-js/mermaid-cli`).
- `tools/pr_artifacts.sh main` draws the windows and the charts here and at `main` and puts each that changed
  side by side in `dist/pr`: `renders/diff` has Before | After | Changes (the pixels that differ, in red),
  `flows/diff` has Before | After with the changed parts of the chart in red, and the chart's source diff.
  The difference pictures need Python with Pillow (`pip install pillow`).
- `OVERFLOW=1 TZ=UTC luajit tools/render/demo.lua /tmp/r MarkedForDeath >/dev/null` lists the text that would
  not fit in the game, whose font runs wider than the pictures' (by about 1.12; `OVERFLOW=1.25` to be
  stricter): text running out of its button or frame, and text the game cuts short.

Every pull request gets these drawn by GitHub Actions (`pr-artifacts.yml`, running `tools/pr_artifacts.sh`
against the pull request's base, which in a stack is the pull request below it). The difference pictures go
to the pull request's Artifacts tab (written to `report/` by the script, published with `gh pr-artifact`), with a
new version for each push: "Windows compared" and "Control-flow charts compared" are pages to compare each one
on, side by side, as a swipe, as an onion skin and in redline (`tools/compare_html.py`), and "Windows" and
"Control-flow charts" have the same as plain pictures. The run also commits the pictures before and after to
the branch `pictures/pr-<number>`, so that commit's page shows each one in GitHub's own image diff (2-up,
swipe, onion skin, difference); the comment and the artifacts link there, and the branch is deleted when the
pull request is closed. A comment says which windows and charts changed, with each changed chart's source diff, and the run's `pr-pictures` download
holds them all, before, after and the difference.

The pictures are close, not exact: the game's own art (class icons, the skull, fonts) is not available
outside the game, so simple stand-ins are drawn in its place.

## Releasing

There is nothing to do but push. Every push to `main` that changes a file under `MarkedForDeath/` is
released by GitHub Actions: it runs the tests, picks the version, zips the addon, tags the commit
`v<version>` with a draft GitHub release holding the zip, uploads the same zip to
[CurseForge](https://www.curseforge.com/wow/addons) (project 1878531), then publishes the GitHub release.

- **Version:** [Semantic Versioning](https://semver.org), worked out from the commit messages since the
  last tag, which follow [Conventional Commits](https://www.conventionalcommits.org):

  | Commit message | Meaning | Bump |
  | --- | --- | --- |
  | `fix: ...`, `perf: ...`, `refactor: ...`, or no prefix | a fix, nothing new for the player | patch: 0.1.0 to 0.1.1 |
  | `feat: ...` | something new, old behaviour and saved data still work | minor: 0.1.1 to 0.2.0 |
  | `feat!: ...` (any type with `!`), or a `BREAKING CHANGE:` line in the body | a command, setting or saved data stops working as before | major: 1.4.2 to 2.0.0 |

  The biggest bump among the commits wins. Before 1.0.0 a breaking change raises the minor number instead;
  going to 1.0.0 is a decision: write it in `## Version:` in the `.toc`, which wins whenever it is newer than
  the computed version. The version is stamped into the packaged `.toc`.
- **Changelog:** the commits since the last tag, sorted into Breaking changes, New, Fixed and Changed.
  `docs:`, `test:`, `ci:`, `chore:`, `build:` and `style:` commits are left out. CurseForge gets only the
  commits that changed a file under `MarkedForDeath/`; the GitHub release lists everything. The version
  bump also goes by the addon's commits alone.
- **Game version:** from `## Interface:` in the `.toc`.
- **No release:** pushes that only touch the README, tests or tools release nothing. Put `[skip ci]` in the
  merge commit's message (the last commit pushed to `main`) to merge an addon change without releasing it;
  GitHub reads it only there, and it skips the tests too.

It needs one repository secret, `CF_API_TOKEN` (a CurseForge API token). `tools/package.sh` builds the same
zip locally into `dist/`.

## Licence and credits

The addon's code is under the MIT licence (`LICENSE`). The announcer voices in `MarkedForDeath/Sounds` are
their authors' work and stay under their own Creative Commons licences, not the MIT licence:

- **Arena:** ["Old-school arena FPS announcer voice lines"](https://freesound.org/people/jkerman/sounds/718360/)
  by jkerman, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- **Sauerbraten:** ["Classic Killstreak Announcer Voices"](https://opengameart.org/content/classic-killstreak-announcer-voices-double-kill-triple-kill)
  by Salatiel: announcements adapted for SauerWebUI, based on the original work by blindabuser for Cube 2
  Sauerbraten (sauerbraten.org), [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- **Warlord:** ["WARLORD - Video Game Announcer"](https://opengameart.org/content/warlord-video-game-announcer)
  by VoiceBosch, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).

What was changed in each is listed in `MarkedForDeath/Sounds/CREDITS.txt`, which ships with the addon.
