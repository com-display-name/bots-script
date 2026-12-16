# Bots Script — host commands bots over HTTP/WebSocket

Variant of the Roblox Bot Relay (see the backup of the original project) with
the host UI built from the Roblox loader client (`main.lua` from the Roblox
project) and the relay wired into it over websockets, plus a new `Bots` script
type reserved for bots-only commands added later.

Service base URL: set after deploying your own Render service (see Deploy).

## Loadstrings

Bots (run this in every bot account):

```lua
loadstring(game:HttpGet("https://YOUR-SERVICE.onrender.com/bot"))()
```

Host (run this in your own account):

```lua
loadstring(game:HttpGet("https://YOUR-SERVICE.onrender.com/host"))()
```

`GET /bots` and `GET /script?role=bots` serve the Bots
type script (`luau/bots.luau`), which currently does nothing — it is a
placeholder for bots-only commands to come.

## Host UI

The host is the Roblox loader client (`main.lua` from the Roblox project)
with the relay glued in: `luau/host.luau` keeps every loader command
(noclip, fly, esp, freecam, lighting, ...) and pulls its Centurion terminal
from GitHub at runtime. Press **F2** to toggle the terminal.

The relay adds these terminal commands on top of the loader:

- `bots [bots...]` (`.bots` works too) — asks every connected bot, or only
  the named ones, to identify itself. Each bot answers with its own `{Bot}`
  record (username, display name, user id, executor, place, job, uptime) and
  the host writes the replies into the terminal history via
  `CenturionUI.Notify`.
- `disablereconnect` — disables auto-reconnect/restart for the host.

The relay connection itself is websocket-first (`/ws`, heartbeat every 3s)
with an HTTP fallback (`/sync`, `/command`) when the executor has no
websocket library. Bot results and relay notices also land in the terminal
history. Bots stay headless: `luau/bot.luau` only supports the `bots` command
and otherwise just keeps its relay connection alive.

Custom commands from other scripts in the host client:

```lua
local Centurion = getgenv().BotHostCenturion

Centurion.register_command("dance", {
    description = "Relay a custom verb to bots: dance <bots...>",
    arguments = function()
        return Centurion.optional(Centurion.rest(Centurion.args.string("args", "Bots")))
    end,
    callback = function(Ctx, Args)
        getgenv().BotHostSendCommand(Ctx.input)
        return "sent to relay"
    end,
})
```

## The Bots type

`bots` is a third client role next to `bot` and `host`. The relay accepts,
registers, rosters, and routes results/notices for it exactly like `bot`,
and `GET /bots` serves `luau/bots.luau`. That script currently does nothing;
bots-only commands will be added to it (and matched host-side verbs) later.

## Deploy on Render

1. Push this repo to GitHub.
2. Render dashboard → New → Web Service, using this repo. Set:
   - **Root Directory:** `server`
   - **Build Command:** `npm install`
   - **Start Command:** `npm start`
3. Environment: no variables needed (`PORT` is set by Render itself — do not
   set it). The relay is open: anyone who finds the service URL can command
   the bots, so keep the URL private.
4. Deploy, then use the loadstrings above.

## Run locally

```powershell
cd server
npm install
npm test
npm start   # http://127.0.0.1:3000
```
