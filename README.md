# Bots Script — host commands bots over HTTP/WebSocket

Variant of the Roblox Bot Relay (see the backup of the original project) with
the host UI swapped from Konsole to the Centurion client library, plus a new
`Bots` script type reserved for bots-only commands added later.

Service base URL: set after deploying your own Render service (see Deploy).

## Loadstrings

Set a `BOT_TOKEN` secret on the Render service first (see Deploy), then:

Bots (run this in every bot account):

```lua
loadstring(game:HttpGet("https://YOUR-SERVICE.onrender.com/bot?token=YOUR_TOKEN"))()
```

Host (run this in your own account):

```lua
loadstring(game:HttpGet("https://YOUR-SERVICE.onrender.com/host?token=YOUR_TOKEN"))()
```

`GET /bots?token=...` and `GET /script?role=bots&token=...` serve the Bots
type script (`luau/bots.luau`), which currently does nothing — it is a
placeholder for bots-only commands to come.

## Host UI

The host UI is Centurion (the client-only command library from the Roblox
project), bundled straight into `luau/host.luau` — the host script is fully
self-contained. Press **F2** to toggle the terminal. Relay commands are
registered as normal Centurion commands (`bring`, `tp`, `fling`, `follow`,
`unfollow`, `ping`, `jump`, `noclip`, `respawn`, `leave`, `list`, plus
`help`/`cmds` and `disconnect`); each forwards the exact typed line to the
relay, and bot results/notices land in the terminal history via
`CenturionUI.Notify`. Bots stay headless (no UI in `luau/bot.luau`).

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
3. Environment: set `BOT_TOKEN` to a long random secret you invent. `PORT` is
   set by Render itself — do not set it.
4. Deploy, then use the loadstrings above with that token.

## Run locally

```powershell
cd server
npm install
npm test
npm start   # http://127.0.0.1:3000
```
