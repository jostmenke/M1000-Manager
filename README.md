# M1000 Manager — REAPER JSFX port

**Version 0.9** — initial release, 2026-12-13

An independent JSFX reimplementation of the Oberheim Matrix-1000 editor
`m1000_manager.pl`, with an optional Lua helper for native `.syx` open/save
dialogs. The Matrix-1000 patch parameters, the 10-slot modulation matrix,
real-time parameter SysEx, edit-buffer dump/read, user-memory store, patch
names, test notes and user-memory file dumps are supported.

The original Perl/Tk application is **not** included or modified by this port.
See [Attribution and license](#attribution-and-license) at the end.

<a href="M1000_Manager_screenshot.png">
  <img src="M1000_Manager_screenshot.png" width="830" alt="M1000 Manager in REAPER, PATCH tab with the File Bridge window">
</a>

## Files

| File | Purpose |
| --- | --- |
| `M1000_Manager.jsfx` | The editor. Self-contained; drag-and-drop `.syx` loading works without any helper. |
| `M1000_Manager_FileIO.lua` | Optional REAPER ReaScript bridge for the **LOAD .SYX...** and **SAVE .SYX...** buttons. |
| `README.md` | This document. |
| `M1000_Manager_screenshot.png` | Screenshot of the editor in REAPER (click to open full size). |

## Installation

1. Open **Options → Show REAPER resource path...**.
2. Copy `M1000_Manager.jsfx` into the `Effects` folder (or `Effects/midi` if
   you prefer the `MIDI` FX menu). REAPER will show it as
   **JS: M1000 Manager - Oberheim Matrix-1000 Editor**.
3. Optional: copy `M1000_Manager_FileIO.lua` into `Scripts`.
4. Optional file-bridge setup:
   - Open **Actions → Show action list...**
   - Choose **New action → Load ReaScript...**, select
     `M1000_Manager_FileIO.lua`, then **Run**.
   - Keep the small **M1000 File Bridge** window open while using the
     **LOAD .SYX...** / **SAVE .SYX...** buttons.
   - To start the bridge automatically with REAPER, run it once and use
     **Actions → Set global startup action**, or call `dofile(...)` from your
     own `__startup.lua`. The bridge never writes REAPER configuration files
     itself.
5. Add the JSFX to a track.

## Reaper routing (important)

JSFX `@block` runs only while the track is processing audio. For editor
messages to be sent while the transport is stopped:

- Arm the track (record-arm).
- Enable input monitoring on the track.
- Route the track’s MIDI output to the Matrix-1000 (for example via
  **Route → MIDI Hardware Output**, or through another track/VST).
- If you play an external keyboard through the plug-in, set the track’s MIDI
  input to that keyboard.

The JSFX has no audio input/output pins; it only generates MIDI. Without
record-arm + monitoring, dumps, parameter changes and notes will appear to do
nothing.

## Using the editor

The window is a fixed design of 1260×900 and scales uniformly with the window
size. Tabs:

- **PATCH** — DCO 1/2, LFO 1/2, ramps, envelopes, VCF, VCA, FM, tracking
  generator, portamento and keyboard mode.
- **MATRIX** — ten modulation-matrix slots: source, amount (−63…+63) and
  destination.
- **SETUP** — MIDI channel, unison detune, patch-file actions, performance
  controls and help.

Matrix source codes 21–31 are undefined in the Matrix-1000 specification. When
a loaded patch contains one of these codes, the editor preserves the raw value
and displays `21: Invalid` … `31: Invalid`; the status line reports how many
undefined sources were kept. Such values are never silently rewritten to
`00: Unused`.

This is not a Tauntek-firmware extension. The installed Tauntek firmware is a
performance and bug-fix update (faster parameter response, NRPN support, CC94
detune and parameter-value display); its documented V1.20/V1.21 changes do not
extend the patch format or add modulation sources. The synth stores and returns
the five-bit source fields verbatim, so codes 21–31 can only come from the patch
data itself. Both stock and Tauntek firmware leave them undefined.

Editing a parameter sends the Matrix-1000 real-time parameter SysEx
(`F0 10 06 06 ...` for normal parameters, `F0 10 06 0B ...` for matrix slots).
Changes are coalesced per parameter and spaced at least 20 ms apart.

### Patch name

Click the name box in the title bar, type up to eight printable characters and
press **Enter** (or click outside the box). The name is stored in the editor
patch data and in project state/`.syx` files. The Matrix-1000 firmware has no
real-time name parameter and ignores the eight name bytes in SysEx dumps and
stores, so the name held by the synth itself does not change. This is a
hardware limitation, not a transfer failure.

The name is still included in every dump, store and file so that patches
round-trip through the editor with their names intact.

### MIDI channel, notes and detune

- **MIDI Channel** affects notes and CC only. Matrix-1000 SysEx is
  device-addressed and is not channel-specific.
- **Unison Detune (CC94)** is sent on the selected MIDI channel.
- **PLAY E4** sends a held note (velocity 127). **ALL NOTES OFF** sends
  CC 123.
- QWERTY notes: `z w y s x d c v g b h n j m ,` (QWERTZ/QWERTY-friendly
  layout), with `F1`–`F8` selecting the octave (`F5` = C4). The FX window must
  have keyboard focus, and REAPER’s **Send all keyboard input to plug-in**
  option must be enabled for the plug-in window. Notes are released
  automatically when the UI closes.

## Patch transfer and storage

| Action | What it sends |
| --- | --- |
| **DUMP TO** | Edit-buffer dump (`F0 10 06 0D 00 ...`), always using the current name and values. |
| **READ FROM** | Edit-buffer dump request (`F0 10 06 04 04 00 F7`), then waits up to 2 s for a dump. |
| **STORE AT** | Confirmation dialog; sends the edit-buffer dump first, then the store command for the selected user slot (A00–B99). |
| **NEW BASIC PATCH** | Confirmation dialog; restores the default basic patch and sends a dump. |

The current patch state is stored in the JSFX preset/project state, so saving
and reloading a project (or an FX preset) restores the patch. On state load the
editor automatically sends the full edit buffer to the synth; this can be
disabled with **Auto-send patch on state load** in the Setup tab.

## File I/O (`.syx`)

### Drag and drop (no helper required)

Drop a `.syx` file onto the editor window. The loader scans the file for a
Matrix-1000 single-patch dump (`F0 10 06 01 pp ...`) or edit-buffer dump
(`F0 10 06 0D 00 ...`), validates the 268 nibble bytes, checks the checksum
when it is readable, loads the patch into the editor, and sends it to the
synth. Only the first valid patch in a multi-patch file is loaded.

This works even when the Lua bridge is not running.

### Native open/save dialogs (Lua bridge)

With `M1000_Manager_FileIO.lua` running:

- **LOAD .SYX...** opens a file dialog, validates the patch and loads it. The
  loaded patch is sent to the synth automatically.
- **SAVE .SYX...** writes a 275-byte single-patch file. The default filename is
  `M1000-<patch name>.syx`; the patch name is sanitized for filesystem use.
- The green/red indicator in the Setup tab shows whether the bridge is active.
- If the bridge is not running, the editor displays
  “File bridge is not running - see HELP”.

The bridge and JSFX communicate through the shared gmem namespace
`M1000_Manager_Bridge`. Use one editor instance at a time with the bridge.

### Single-patch SysEx format

```
F0 10 06 01 pp  <268 nibble bytes>  chk F7
```

- `pp` = patch number 00–99 (stored in the file header; not the same as the
  user-memory slot).
- Each of the 134 patch values is encoded low nibble first, high nibble second.
- Negative values are encoded in 8-bit two’s complement before splitting into
  nibbles.
- `chk` = sum of the 134 decoded bytes modulo 128.
- Total length: 275 bytes.

The edit-buffer dump uses the same payload with `0D 00` after `F0 10 06`.

## SysEx reference

| Message | Bytes |
| --- | --- |
| Parameter change | `F0 10 06 06 <param> <value> F7` |
| Matrix parameter change | `F0 10 06 0B <slot> <src> <amount> <dst> F7` |
| Edit-buffer dump | `F0 10 06 0D 00 <268 nibbles> <chk> F7` |
| Edit-buffer request | `F0 10 06 04 04 00 F7` |
| Store user patch | `F0 10 06 0E <patch> <bank> 7F F7` |
| File single patch | `F0 10 06 01 <patch> <268 nibbles> <chk> F7` |

The user-memory store command uses `bank = 0` for A00–A99 and `bank = 1` for
B00–B99, with `<patch>` = 00–99 inside the bank. Only these 200 RAM locations
can be written: banks 2–9 (patch numbers 200–999) are factory ROM and are
permanent. The editor’s store slots therefore cover A00–B99 only.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| No MIDI is sent at all | Track must be record-armed and input-monitored. Verify the track’s MIDI hardware output is routed to the Matrix-1000. |
| Editor works, synth does not respond | JSFX must be processing: arm + monitor the track even while stopped. Check the MIDI channel for notes/CC. |
| Dump/read buttons appear to do nothing | Verify the track is armed/monitored and that a MIDI monitor after the JSFX shows the SysEx. |
| “File bridge is not running” | Run `M1000_Manager_FileIO.lua` from the Actions window and keep its window open. |
| Drag-and-drop shows “Could not load patch file” | The file has no valid Matrix-1000 patch dump (single-patch `01` or edit-buffer `0D`) or contains invalid nibble data/checksum. |
| QWERTY keys do not play | Click the FX window first and enable REAPER’s **Send all keyboard input to plug-in** option. |
| Patch name changed in the editor but not on the synth | Expected hardware limitation: the Matrix-1000 ignores SysEx name bytes. The editor keeps the name in project and `.syx` data only. |
| No auto-send on project load | **Auto-send patch on state load** must be on in the Setup tab; the track must be processing at load time. |

## Release history

- **0.9** (2026-12-13) — Initial release: PATCH/MATRIX/SETUP editor, 10-slot
  modulation matrix, real-time parameter SysEx, edit-buffer dump/read, user
  store A00–B99, `.syx` drag-and-drop and the optional Lua file bridge.

## Attribution and license

- Original **M1000 Manager** by LinuxTECH.NET, Copyright (C) 2014–2025,
  **all rights reserved**. Its source code is not part of this port.
- This JSFX is an independent reimplementation of the editor’s behaviour,
  written from the Matrix-1000 SysEx protocol and the original application’s
  user interface. It is not a copy of the Perl source and is not GPL-compatible
  with it.
- Oberheim is a registered trademark of Marion Systems, LLC. This project is
  not affiliated with or endorsed by Oberheim or LinuxTECH.NET.
- The JSFX and Lua helper are provided as-is, without warranty. Use them at
  your own risk.
