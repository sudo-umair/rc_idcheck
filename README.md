# rc_idcheck

Proximity ID check for **ESX & QBCore**. Press **Z** to show the server ID and name of every nearby
player above their head as a 3D NUI tag. The presser plays a tablet "checking"
animation and their own tag renders in **yellow**; everyone else's is white.

## Features

- **Rebindable keybind** — registered via `RegisterKeyMapping`, so each player can
  change it under *Settings → Key Bindings → FiveM* (default `Z`)
- **Two render styles** — styled NUI glass bubbles (same look as `rc_me`, with
  ID-card icon and pop-in animation) or lightweight native GTA 3D text;
  switchable from the admin menu
- **Presser animation** — admin-selectable preset (tablet, clipboard, phone,
  binoculars, salute) with networked props other players can see; extendable
  in `config.lua`
- **Server-authoritative** — the server decides who receives which tags and which
  names; clients never receive data they aren't allowed to see (anti-metagaming)
- **Admin settings menu** — `/idcheckadmin`, a compact ox_lib context menu showing
  every setting's current value; each change saves instantly and persists across
  restarts via server KVP
- **Admin stealth** — optionally hide admin IDs/names from non-admin checks

## Admin settings (`/idcheckadmin`)

| Setting | Options | Default |
|---|---|---|
| Script enabled | on / off | on |
| Visibility mode | Only the presser / Everyone nearby / Presser sees all, tagged see their own | Only the presser |
| Name source | Character (RP) name / Account (FiveM) name / Both | Character |
| Render style | NUI bubbles (styled) / Native 3D text (lightweight) | NUI bubbles |
| Display duration | 1–60 s | 7 s |
| Check range | 1–100 m | 10 m |
| Cooldown | 0–300 s | 5 s |
| Play animation | on / off | on |
| Animation style | Tablet check / Clipboard / Phone check / Binoculars / Salute | Tablet check |
| Hide admins from non-admin ID checks | on / off | on |

Settings are grouped into short sub-menus (Display, Timing & Range,
Animation) so no menu ever needs scrolling — toggles flip on click, dropdowns
open a sub-menu, numbers open a small prompt (cancel keeps the current value).
Animation presets are defined in `Config.Animations` — add your own entries
(id, label, dict, anim, optional prop) and they automatically appear in the
menu.

Access is restricted to the framework groups in `Config.AdminGroups`
(ESX default: `admin`, `superadmin`; QBCore default: `admin`, `god`), plus
anyone with the `rcidcheck.admin` ace permission. The save event re-validates
the group server-side.

### Admin stealth behaviour

When **Hide admins** is on:

- A non-admin pressing Z will **not** see tags for players in an admin group
  (the data is never sent to their client).
- An admin pressing Z still sees everyone, including other admins.
- In *Everyone nearby* mode the filtering is applied per viewer — non-admin
  viewers never receive admin tags, admin viewers do.
- In *presser + tagged* mode, a hidden admin is not notified that they were
  "checked" by a non-admin (since the presser couldn't see them anyway).

## Visibility modes

| Mode | Presser sees | Nearby players see |
|---|---|---|
| Only the presser | All nearby tags | Nothing (just the animation) |
| Everyone nearby | All nearby tags | All nearby tags |
| Presser + tagged | All nearby tags | Only their own tag |

In every mode the presser's own tag is included and rendered yellow.

## Installation

1. Drop `rc_idcheck` into your resources folder.
2. Add to `server.cfg` **after** your framework and `ox_lib`:

   ```cfg
   ensure rc_idcheck
   ```

3. (Optional) Adjust defaults, admin groups, animation, or keybind in `config.lua`.

## Dependencies

- [es_extended](https://github.com/esx-framework/esx_core) **or** [qb-core](https://github.com/qbcore-framework/qb-core) (auto-detected; set `Config.Framework` to force one)
- [ox_lib](https://github.com/overextended/ox_lib)

## Notes

- **OneSync is required.** Unlike `rc_me` (which broadcasts and lets clients filter
  by distance), this script gathers nearby players **on the server** so that hidden
  admins and unauthorized viewers never receive the data at all. Server-side
  `GetPlayerPed` / `GetEntityCoords` only work with OneSync enabled (the default on
  modern FiveM/txAdmin servers).

- If the number prompts in `/idcheckadmin` show only grey placeholder values
  instead of editable defaults, your `ox_lib` build is outdated (older builds
  ignore `default` on number fields) — the script still works, but updating
  ox_lib is recommended.
- Settings changed in-game are stored via FiveM resource KVP and override
  `Config.Defaults` after a restart. To reset to config defaults, stop the
  resource and clear the KVP (or change values back via `/idcheckadmin`).
- The cooldown and all permission checks are enforced server-side.
