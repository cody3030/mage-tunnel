# MageTunnel (WoW Forever)

A self-contained, peer-to-peer World of Warcraft addon for **WoW Forever** that coordinates teleports using the **Scroll of Liminal Passage** (Item ID `213548`).

## Features

- **All Classes Can Host & Browse:** Any class (including parked low-level alts) can install the addon, appear in the online directory, enable **Offer Myself as Host**, toggle **Auto-Invite**, and answer open teleport requests.
- **Mage-Only Teleport Controls:** Only Mages can request teleports from hosts, post broadcast teleport requests, or use the one-click **Scroll of Liminal Passage (`item:213548`)** secure button. Non-Mage characters see clear locked states and tooltips on teleport-only actions.
- **Auto-Invite with Client-Protection Fallback:** Hosts can toggle **Auto-Invite** while hosting. If WoW Forever's client blocks `InviteUnit` outside a hardware click event (`ADDON_ACTION_BLOCKED`), MageTunnel automatically falls back to a 1-click **Accept & Invite** popup.
- **Resting & Combat Awareness:** Automatically tracks `IsResting()` and `InCombatLockdown()`, warns if hosting outside a rested area, pauses hosting in combat, and never mutates secure buttons during combat lockdown.
- **Active Teleport Session Banner:** When a host invites a Mage, an active session banner displays both players' resting/party status alongside a one-click `SecureActionButtonTemplate` **Use Scroll** button (automatically targeting the host's party unit) and a **Leave Party** button.
- **Zero External Dependencies:** Pure modular Lua with built-in modern WoW API compatibility wrappers and outgoing message throttling.

## Directory Layout

```text
MageTunnel/
├── MageTunnel.toc   # Addon manifest & load order
├── Core.lua         # Constants, compatibility shims, SavedVariables, slash commands, event router
├── State.lua        # Peer directory, requests, incoming queue, active session, stale pruning
├── Comms.lua        # Channel management, versioned pipe protocol, throttling, auto-invite fallback
├── UI.lua           # Main tabbed window, host/auto-invite controls, popups, secure scroll buttons
├── Minimap.lua      # Draggable minimap toggle button & status dot
├── .github/workflows/ci.yml  # GitHub Actions CI (TOC check, Lua 5.1 syntax, luacheck, tests)
├── .luacheckrc      # WoW Forever (Lua 5.1) luacheck lint rules
├── .pkgmeta         # Release packaging exclusions (CurseForge / BigWigs Packager)
├── stylua.toml      # Optional Lua 5.1 formatter configuration
├── tests/           # Automated local test harness & unit tests (not loaded by WoW)
│   ├── wow_mock.lua
│   └── run_tests.lua
└── README.md
```

## Installation (WoW Forever)

1. Copy (or symlink) this directory into your WoW Forever AddOns folder as **`MageTunnel`** (the folder name must match `MageTunnel.toc`):
   ```text
   World of Warcraft/_forever_/Interface/AddOns/MageTunnel/
   ```
   On macOS/Linux, you can symlink this repository directly:
   ```bash
   ln -s /Users/cody/dev/mage-tunnel "/Applications/World of Warcraft/_forever_/Interface/AddOns/MageTunnel"
   ```
2. **Verify the TOC Interface Version:**
   Log into WoW Forever and run:
   ```lua
   /run print((select(4, GetBuildInfo())))
   ```
   If the printed build number differs from `16001`, update `## Interface:` at the top of `MageTunnel.toc` and run `/reload`.
3. Ensure **MageTunnel** is enabled on the Character Select AddOns menu (or check "Load out of date AddOns" if testing across patches).

## Slash Commands

| Command | Action |
| --- | --- |
| `/magetunnel` or `/mtunnel` | Toggle the MageTunnel window |
| `/mtunnel host` | Toggle **Offer Myself as Host** |
| `/mtunnel autoinvite` | Toggle **Auto-Invite** while hosting |
| `/mtunnel ping` | Broadcast a `WHO` ping to refresh online users and requests |
| `/mtunnel status` | Print channel, role, resting, and network counts to chat |
| `/mtunnel reset` | Reset main window size and position |

## CI, Linting & Automated Local Testing

GitHub Actions (`.github/workflows/ci.yml`) runs automatically on every push to `main` and every pull request, checking TOC manifest integrity, Lua 5.1 syntax/bytecode, `luacheck` lint rules, and the full automated unit test suite under both `luajit` and `lua5.1`.

*(Replace `<OWNER>/<REPO>` below to display a live build badge once pushed to GitHub:)*
```markdown
![CI](https://github.com/<OWNER>/<REPO>/actions/workflows/ci.yml/badge.svg)
```

The `tests/` directory is not listed in `MageTunnel.toc` (and is ignored in `.pkgmeta`), so WoW ignores it in-game. Run all checks locally before committing:

```bash
# Lint all Lua files using WoW Forever (Lua 5.1) rules
luacheck .

# Syntax & bytecode check all addon and test Lua files
for f in Core.lua State.lua Comms.lua UI.lua Minimap.lua tests/*.lua; do
  luac -p "$f" && luajit -bl "$f" > /dev/null
done

# Run automated unit & integration tests
luajit tests/run_tests.lua
lua tests/run_tests.lua
```

## Two-Character Testing Checklist

Test with **Character A (Mage, with Scroll of Liminal Passage ID `213548` in bags)** and **Character B (Non-Mage, e.g., Warrior/Priest/alt)** both logged in with MageTunnel installed:

1. **Class Lock Verification (Character B — Non-Mage):**
   - Open `/mtunnel`. Confirm title bar shows `[Host Mode]`.
   - Confirm header scroll button is locked (`Scroll: Mage Only`) with explanatory tooltip on hover.
   - Confirm Tab 1 **Request Port** buttons are locked (`Mage Only`) with tooltip, while **Whisper** works.
   - Confirm Tab 2 request composer inputs and **Post Request** button are locked (`Mage Only`), while **Offer Port & Invite** on Mage requests is enabled.
2. **Discovery & Resting Status:**
   - Move Character B into an inn or city (`[Resting]`), enable **Offer Myself as Host**, and enter a host note (e.g., `"Free port"`).
   - On Character A (Mage), open `/mtunnel` (or click **Ping Network**) and verify Character B appears in Tab 1 with status `Ready / Resting` and the host note.
   - Step Character B outside the inn; verify status flips to `Host (Not Resting)` and warning text appears. Return inside the inn.
3. **Manual Request & Invite Flow:**
   - With Character B's **Auto-Invite** OFF, click **Request Port** on Character B from Character A (Mage).
   - Verify Character B receives the floating **Incoming Port Request** popup with sound alert.
   - Click **Accept & Invite** on Character B -> verify party invite arrives on Character A and the **Active Port Offer** banner appears.
   - Accept party invite on Character A while resting in an inn/city -> verify banner shows `In Party • You: Resting • Host: Resting` and click **Use Scroll** to cast Scroll of Liminal Passage (`item:213548`).
4. **Auto-Invite Flow:**
   - Enable **Auto-Invite** on Character B while Hosting and Resting.
   - Send a port request from Character A.
   - Verify Character B either automatically sends the party invite or—if client protection blocks non-click `InviteUnit`—immediately displays the fallback **Accept & Invite** popup noting the block.
5. **Open Teleport Requests (Tab 2):**
   - On Character A (Mage), open Tab 2, click a quick-fill destination (or type one), and click **Post Request**.
   - On Character B (Non-Mage), open Tab 2 and verify Character A's request appears; click **Offer Port & Invite** and confirm invite + session banner trigger cleanly.
6. **Combat Safety:**
   - Enter combat on Character A and verify zero Lua taint/blocked errors occur and the secure scroll button updates cleanly upon leaving combat.
