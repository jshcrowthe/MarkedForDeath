# Marked for Death: control flow

How the addon's parts work together, traced from the code in `MarkedForDeath/*.lua`. GitHub draws the
charts. Keep them up to date when a flow changes: the names, numbers and message codes here are the code's.

- [1. Startup and the timers](#1-startup-and-the-timers)
- [2. A kill or a death is recorded](#2-a-kill-or-a-death-is-recorded)
- [3. An enemy is sighted (the scan tick)](#3-an-enemy-is-sighted-the-scan-tick)
- [4. Call for help](#4-call-for-help-helplua)
- [5. Leaderboard sync and the send queue](#5-leaderboard-sync-and-the-send-queue-sociallua)
- [6. An event's life](#6-an-events-life)
- [7. The messages between players](#7-the-messages-between-players)
- [8. The driver, and taking over](#8-the-driver-and-taking-over)
- [9. The event ticker](#9-the-event-ticker)

 All addon messages share the prefix `MFD`. Every module tells its own messages apart by the code at the start (`S1`, `R1`, `G1`, `H1`, `V1`, `W1`, `P1`/`P2`).

## 1. Startup and the timers

```mermaid
flowchart TD
    A["ADDON_LOADED (MarkedForDeath)"] --> B["Data:Init<br/>saved vars, defaults, session start"]
    B --> C[PLAYER_LOGIN]
    C --> D["Alert:Init<br/>banner, target button, badge"]
    C --> E["HuntTarget:Init / Compact:Init<br/>Data:Backfill, Data:Claim (my UnitGUID;<br/>old history to the first high enough)"]
    C --> F["register(ev) for the game events<br/>(pcall: unknown events skipped)"]
    C --> G["Social:Init<br/>RegisterAddonMessagePrefix MFD"]
    G --> H["Bounty:Init<br/>hand-added players become watches"]
    H --> I["Announce:RosterChanged<br/>Life:Read (again after 10s)"]
    C --> J["C_Timer.After 8s"]
    J --> J1["Social:Hello (S1 with q=1)<br/>Bounty:Hello (W1 a=q)<br/>Purge:Hello (P1 a=ask)"]
    C --> T1["Ticker 0.3s: Track:Tick"]
    T1 --> T1a["Alert:Refresh<br/>HuntTarget:Refresh"]
    C --> T2["Ticker 0.25s: Social:Pump<br/>sends one queued message"]
    C --> T3["Ticker 0.5s: Announce:Pump<br/>Bounty:Pump, Purge:Pump, Help:Pump"]
    C --> T4["Ticker 30s: Social:Tick<br/>rebroadcast if my S1 changed"]
    E -.->|"only once the tracker is built"| T5["Ticker 30s: Compact:Refresh"]
```

`ADDON_LOADED` only loads the saved data. Everything else waits for `PLAYER_LOGIN`, and that handler is where the other events get registered (each through a `pcall` so an event this client lacks is skipped). The 8-second wait lets the friends list and guild load before the hellos go out. The main window (`UI`) is built the first time it is opened. The compact tracker's 30s ticker starts only when the tracker is first shown (`Compact:Show` → `build`), so if the tracker is off, that ticker never runs. All outgoing addon messages go through one send queue that `Social:Pump` drains.

## 2. A kill or a death is recorded

```mermaid
flowchart TD
    H["CHAT_MSG_COMBAT_HONOR_GAIN<br/>Track:OnHonor"] -->|honor| K
    S["CHAT_MSG_COMBAT_HOSTILE_DEATH<br/>Track:OnHostileDeath (seen or known only)"] -->|blow| K
    P["PARTY_KILL<br/>Track:OnPartyKill"] -->|"my GUID: blow"| K
    P -->|"groupmate's GUID"| SK["Track:SharedKill (seen in last 15s, not BG)"]
    G1["G1 k=Name from groupmate<br/>Announce:OnMessage"] -->|"late: none of them in the last 60s"| SK
    SK -->|group| K["Track:Kill<br/>dedupe 5s, honor upgraded to blow via Data:MarkBlow"]
    K --> RK["Data:RecordKill<br/>player entry, stats, log() to history, Data.rev++"]
    RK -->|battleground| BG["Match:Blow or Match:Assist<br/>Alert:BgKill toast"]
    RK -->|"world (not instance)"| AN["Announce:Kill<br/>G1 k=, party line once the blow is mine (2-7s, else dropped), guild multi-kill"]
    RK -->|"world (not instance)"| BK["Bounty:Kill<br/>claim after 2s, in a group once the blow is mine (up to 7s)"]
    RK -->|"brag on, world"| AK["Alert:Kill<br/>banner, voice, streak or multi"]
    RK --> UI["UI:Refresh<br/>Compact:Refresh, Alert:TargetChanged"]
    D["PLAYER_DEAD<br/>Track:OnPlayerDead<br/>notes my enemy target"] --> D2["C_Timer.After 0.5s<br/>Track:RecapSources (C_DeathRecap)"]
    D2 -->|"no one blamed"| D3["nothing recorded"]
    D3 -->|"enemies seen in last 15s"| D6["chat hint"]
    D6 -->|world| HD
    D2 -->|"BG crowd or unseen"| D4["Data:RecordUnknownDeath<br/>Match:Death"]
    D2 -->|"killers found"| D5["Data:CountDeath<br/>Data:RecordDeath each, Alert:Suppress"]
    D5 -->|world| HD["Help:Died (prompt)"]
    D5 --> UI
    RK -.->|"polled every 0.5s"| PC["Purge.Count reads history<br/>(k, v=blow, w=world, this character)"]
    RK -.->|"30s Social:Tick"| SC["Data:Score(scope, mine) to S1 broadcast<br/>(this character's entries only)"]
```

`CHAT_MSG_SYSTEM` (`Track:OnSystemMessage`) stores the `|Hdeath:<id>` recap id that `RecapSources` uses later, only when it came no more than 2s before the death (one that comes after the 0.5s wait is not used), and then forgets it (a client that links recaps is never asked for its latest one instead, which could be an older death's). A death recap that names players replaces the guess (enemies that targeted me in the last 8s, or else my enemy target at the moment of death). In a battleground, unless exactly one killer is known, the death is recorded as `(unknown)`. Nothing pushes data to Purge or Social: Purge re-reads history on every `Purge:Pump` and only counts `v="blow"`, and Social rebroadcasts on its 30s tick. Kills seen via `"group"` don't send `G1` or a party line, but they still add to the streak and multi-kill count and to the guild "PENTA KILL" burst.

## 3. An enemy is sighted (the scan tick)

```mermaid
flowchart TD
    T["Track:Tick (0.3s)"] --> SC["Track:Scan of nameplate1-40, followed plates,<br/>target/focus/mouseover/soft units,<br/>party/raid targets every other tick"]
    EV["NAME_PLATE_UNIT_ADDED, PLAYER_TARGET_CHANGED,<br/>UNIT_TARGET, UPDATE_MOUSEOVER_UNIT ..."] --> SC
    SC --> EN{"Track:IsEnemyPlayer?"}
    EN -->|no| HL["Track:Helper (who is fighting whom)"]
    EN -->|yes| REC["seen/recent record, Data:Seen,<br/>Verify:OnFirstSight"]
    REC --> W["want = Bounty:Wanted or Help.Wanted<br/>(BG: watch k=w only)"]
    W --> SG{"alive, world, marked<br/>or Sightings.Told(want)?"}
    SG -->|yes| SS["Sightings:Saw<br/>V1 to GUILD and group, 60s per player"]
    W --> DEC{"which alert"}
    DEC -->|"Data:IsMarked (deaths>0 or alert=true)"| AS
    DEC -->|"want, in BG"| AS
    DEC -->|"want: bounty, KoS, guild KoS, HELP"| AS
    DEC -->|"Track.KoS() and UnitCanAttack"| AS["Alert:Sighted"]
    AS --> FR{"fresh? out of sight > realert (30s)"}
    FR -->|"BG"| TO["quiet toast once per match"]
    FR -->|world| FI["Alert:Fire<br/>banner, PlaySound 8959, chat line<br/>(KoS sound at most every 3s)"]
    T --> RF["Alert:Refresh<br/>U.BuildCycle macros on MarkedForDeathTargetButton"]
    RF -->|InCombatLockdown| CB["text and alpha only<br/>macro and Show/Hide wait"]
    RF --> HT["HuntTarget:Refresh<br/>Pest Control / Guild War button"]
```

The secure button's macros and its shown or hidden state can only change out of combat. `PLAYER_REGEN_DISABLED` → `Alert:OnCombatStart` rebuilds the macros one last time (adding the extra combat press) and shows the button at alpha 0. During combat only the text and alpha change. A player who first shows up mid-fight is labeled "(target by hand)", and `PLAYER_REGEN_ENABLED` → `Alert:Refresh` catches up. Kill on Sight and friends' or guild's wants are world PvP only. Your own watch list (`k="w"`) still alerts in battlegrounds, as a toast. Sightings are shared only for marked players and bounty/KoS-by-name (`b`/`k`). Guild KoS, watches and HELP targets are never shared.

## 4. Call for help (Help.lua)

```mermaid
sequenceDiagram
    participant V as Victim
    participant Q as Social send queue
    participant G as Guildmate
    V->>V: Track:OnPlayerDead → Help:Died (world, in guild or group, enemies about)
    alt helpPrompt == false ("Don't show again")
        V->>V: chat line only if camped (3 deaths to one player in 5 min)
    else
        V->>V: prompt "CALL FOR HELP?" / "YOU'RE BEING CAMPED" (60s)
    end
    V->>V: Call for help or /mfd sos → Help:Call (not BG/instance, CALL_GAP 20s)
    V->>Q: H1 a=sos (id, zone, map, x, y, k, names) to GUILD + PARTY/RAID, prio URGENT
    Q->>G: CHAT_MSG_ADDON → Help:OnMessage → Help.Decode
    G->>G: drop if id already heard, or same sender within HEARD_GAP 20s
    G->>G: chat line always, popup if same main zone and helpCalls on (90s)
    G->>G: "On my way" or /mfd sos answer → Help:Answer
    G->>Q: H1 a=omw id=..
    G->>G: attackers in hunting{} for HUNT_FOR 600s (alert titled HELP)
    G->>G: waypoint: TomTom, else CanSetUserWaypointOnMap → SetUserWaypoint → C_SuperTrack
    Q->>V: H1 a=omw → "X is on the way (n coming)", whisper sound
```

The prompt shows after a world death that blamed someone, and after one nobody is blamed for when enemy players were seen in the last 15s. It saves where you died (`prompt.at`), so calling as a ghost still sends the corpse location. The call is cut down to fit 255 characters by removing names. Calls go before every other queued message (`queue(..., true)`). Nothing detects arrival: the popup is hidden by `Help:Pump` after 90s, and the HELP marks run out on their own when `Help.Wanted` or `Help.Names` sees they are older than 10 minutes. Messages sent through INSTANCE_CHAT are ignored.

## 5. Leaderboard sync and the send queue (Social.lua)

```mermaid
flowchart TD
    HE["Social:Hello (login + 8s)"] --> BC["Social:Broadcast(ask)<br/>S1 ... q=1 i=MARK"]
    TK["Social:Tick (30s, not in combat)"] -->|"Encode(Mine) ≠ lastSent"| BC
    BC --> Q["queue(how, to, text, prio)<br/>GUILD, WHISPER x50 friends, BN"]
    IN["CHAT_MSG_ADDON / BN_CHAT_MSG_ADDON<br/>Social:OnMessage, Social.Decode"] --> MINE{"i = my MARK?"}
    MINE -->|yes| MN["db.myNames[UnitGUID] = sender<br/>(how others see my name)"]
    MINE -->|"R1 on GUILD"| OR["Social:OnRelay<br/>newer than held, not older than RELAY_AGE 30d"]
    MINE -->|"S1 GUILD, friend WHISPER or BN"| KP["keep → db.board[key]<br/>Board:Refresh, Compact:Refresh"]
    KP -->|"q=1"| ANS{"answered there in the last<br/>30s (GUILD) / 10s (one)?"}
    ANS -->|no| Q
    ANS -->|yes| DUE["due[key]: answered by Social:Pump<br/>when the wait is over"]
    DUE --> Q
    KP -->|"q=1 on GUILD"| PR["Social:PlanRelay<br/>wait 2-10s (own hello 12-18s), max 60 rows"]
    OR -->|"someone relayed it first"| PR
    PR --> RL["Social:Relay<br/>R1 ... t= i=MARK"]
    RL --> Q
    Q --> PU["Social:Pump (0.25s)<br/>budget 8, +1 per second"]
    PU --> SEND["C_ChatInfo.SendAddonMessage / BNSendGameData"]
    SEND -->|"result 3 or 8 (throttled)"| RT["back to front, up to 5 tries<br/>budget 0, wait 1s"]
    RT --> PU
```

Queue priority: Help `H1` = 2 (URGENT); 1 (SOON) for what is about a fight going on now: Purge `P1`, a groupmate kill `G1`, a sighting `V1`, and my own bounty changes and claims `W1`; everything else = 0 (`S1` numbers, `R1` relays, bounty relays and answers). It is FIFO within each priority, except that my own `S1` replaces one of mine still queued for the same place. `Pump` sends at most one message per 0.25s tick, so a full budget of 8 takes about 2s to drain. A hello that comes too soon after my last answer there is not dropped: one answer goes out once the wait is over (`due`), covering every hello in between. A friend whisper is only saved if the sender is on your friends list. A relayed `R1` is only accepted on GUILD and never about you. The session `MARK` exists because the game reports your own sender name differently from `UnitName`, so your echoed guild message, or your echoed group `G1` (a character in no guild learns it in a group), is how the addon learns which board row is you. Rows that arrive before the guild name is known are tagged later in `tagGuild` (`Social:Tick`, `ListsChanged`, relays).

## 6. An event's life

Every event (The Purge, Pest Control, Guild War, Turf War, Last One Standing) is one record in
`db.purges`, and `Purge.Phase(p, now)` works out where it stands from its times alone: `at` or `dt`
(proposed, or taken over), `s` and `e` (start and end), and `stop`/`off`. No step stores the phase,
so every client that has the same times shows the same phase.

```mermaid
stateDiagram-v2
    [*] --> proposed: Purge:Propose (form or /mfd ... propose)
    proposed --> countdown: driver clicks Start (Purge:Go), 2+ signed up, s = now + 10s
    proposed --> off: driver cancels (Purge:Stop)
    proposed --> off: not started within 60s (drive): "few" or "time"
    countdown --> running: now reaches s
    countdown --> off: stopped before s
    running --> over: now reaches e (time's up)
    running --> over: driver ends it early
    running --> over: first to the goal (reached, stop r=goal)
    running --> over: one left standing (lastOne, stop r=last)
    over --> tallied: 10s for the last counts (RESULTS_WAIT)
    tallied --> [*]: results window, wrap-up post, dropped an hour after the end
    off --> [*]: dropped 2 min later (KEEP_OFF)
```

- Last One Standing is closed: nobody can join once it has left sign-up.
- Others give a proposal 15s more than its driver does (GRACE), so the driver's "stop" arrives
  before their own clocks close it.

## 7. The messages between players

Every event message is `P1;` (or `P2;` for the start of a Guild War, Turf War or Last One Standing,
which older versions don't know and must not take for a Purge). They go to GUILD, or to
PARTY/RAID for a group's event, through the shared send queue (`Social.Queue`, priority 1).

```mermaid
sequenceDiagram
    participant D as Driver (proposer)
    participant O as Others in the guild/group
    D->>O: start (id, by, sc, len, at, kind fields) - a proposal
    O-->>O: heardStart: the sign-up check, or a chat line
    O->>D: in kb=0 (Sign up) / no (Decline)
    loop every 10s in sign-up, 30s once on (BEAT)
        D->>O: in (my count), "still here"
    end
    D->>O: start with s and e (Purge:Go)
    Note over D,O: 10s countdown (ShowCountdown), then running
    loop every 5s while running (SEND_EVERY)
        D->>O: in kb=N (and x=time out, Last One Standing)
        O->>D: in kb=N
    end
    alt first to the goal / one left
        O->>D: in kb=goal
        D->>O: stop r=goal (or r=last)
    else time's up or ended early
        D->>O: stop (ended early) - or nothing, e has passed
    end
    Note over D,O: 10s for the last counts, then results
    D->>O: post (the first poster's wrap-up in chat, the rest stand down)
```

- Someone who logs in late sends `ask`. Everyone in an event answers after a random 1-8s with its
  `start` and their count. The first answer cancels the rest.
- A wrap-up post is made by one player only. `Purge.Posters` orders the players, each waits their turn
  (`POST_GAP` apart), and a `post` from someone earlier cancels it.

## 8. The driver, and taking over

The driver starts it, keeps it alive and calls it off. That is the proposer, unless someone has taken over.

```mermaid
flowchart TD
    A["Driver's client (tick to drive)"] --> B{"AFK?"}
    B -- yes --> C["stepDown: drop - 'You can take over'"]
    B -- no --> D{"Not started 60s after proposal?"}
    D -- yes --> E["stop: few (under 2) or time"]
    D -- no --> F["in: still here (10s / 30s)"]
    G["Others: Purge.DriverGone"] --> H{"drop heard, or silent 25s in sign-up / 75s on?"}
    H -- no --> I["Take over refused: still leading"]
    H -- yes --> J["Signed-up player: Purge:TakeOver"]
    J --> K["lead (dt=now) to all"]
    K --> L{"Two leads within 10s? (TIE)"}
    L -- yes --> M["The name first in the alphabet drives, the same on every client"]
    L -- no --> N["Sender drives: p.dr, p.dt"]
    O["start heard with dr/dt"] --> P{"dr is the proposer or signed up, dt newer and not from the future?"}
    P -- yes --> N
    P -- no --> Q["ignored"]
```

- Only the driver's `stop` counts. A player not signed up can't name themselves driver.

## 9. The event ticker

`Purge:Pump` runs every half second (Core.lua), and returns at once when no event is on.

```mermaid
flowchart TD
    A["Purge:Pump (0.5s)"] --> B{"any events?"}
    B -- no --> Z["return"]
    B -- yes --> C["tick each event"]
    C --> C1["mine and on: drive"]
    C --> C2["an ask to answer? start + my count"]
    C --> C3["can't pop up (busy, instance, invites off)? one chat line"]
    C --> C4["running and in it: send my count (5s); goal reached? end it"]
    C --> C5["Last One Standing: one or none left? end it"]
    C --> C6["over: wait 10s, then results, then my turn to post"]
    C --> D["prune: off 2 min, over 1 h"]
    D --> E["the sign-up check, an invite to one on (if I'm in none), the countdown"]
    E --> F["once a second: redraw (time left)"]
```

- Kills are counted from Data's history (`Purge.Count`): world-PvP killing blows since it started
  or since I joined. They only count if the event's filter matches: the race, the guild, or the place.
