# RealEarth first-time operator guide

**Owns:** the end-to-end walkthrough for a new operator: install, expand,
verification, troubleshooting, rollback, and save compatibility.
**Not:** config key reference ([MODLET.md](MODLET.md)), artifact backup
posture ([BACKUP_RESTORE.md](BACKUP_RESTORE.md)), Proton paths
([PROTON_INSTALL.md](PROTON_INSTALL.md)), per-layer status
([MODIFICATIONS.md](MODIFICATIONS.md)). Hub: [INDEX.md](INDEX.md).

Read this top to bottom once, then keep it as the troubleshooting checklist.
Assumes a stock 7 Days to Die V3.3.0 (b18) install and the sibling
`7dtd-loadgen` project only if you want bot soak evidence.

---

## 1. What you are installing

| Piece | Role |
|---|---|
| `RealEarth.dll` + `ModInfo.xml` | Config, tiles, streamer, session |
| `Config/realearth.json` | Product defaults: Streamed, 1:1 height, SoloSlide/SharedFixed |
| `Data/tiles/` | `.rte` elevation packs (demo pack shipped) |

If `Config/realearth.json` is missing at startup, the mod writes the built-in
defaults there and logs `config: no realearth.json at ...` at WARN. The session
then runs full-planet Streamed with real-height 1:1, so treat that warning as a
missing install step, not a notice.

Product height model: `gameY = SeaLevelGameY(16000) + elev_m` (1 m ≈ 1 block).
Expand raises the engine column to YDim=32768 so real relief fits both ways:
~12 km up (airliner band, ceiling 29000) and real depth below sea (trench
-11 km → gameY 5000). See [HEIGHT_LIMITS.md](HEIGHT_LIMITS.md).

## 2. Before you start

1. **Close 7DTD and any dedicated server** (Steam Verify or a running server
   will be overwritten).
2. Confirm the game path (`make setup` checks it):
   `SEVENDTD_GAME_DIR="$HOME/.local/share/Steam/steamapps/common/7 Days To Die"`
3. Confirm `Mods/0_TFP_Harmony` exists (required; do not delete).
4. Disk: the expanded DLL is ~11 MB; the demo pack ~10 MB; nothing huge.

## 3. Install (product path)

```bash
make install   # product: mod hot-patches the YDim expand at boot (default)
```

The mod rewrites the YDim literals at runtime via Harmony transpilers
(`EngineHeightRuntimePatch=true` default, validated live). No DLL is edited;
Steam Verify does not undo it, and there is nothing to restore.

For the height-test packs instead of the demo pack:

```bash
make install-height-500        # staged 500-block peak (fast test)
make install-height            # Everest DEM pack
make height-map-trench         # staged below-sea trench pack (real depth test)
```

## 4. Verify

### 4.1 Engine expand

```bash
realearth engine-audit   # prints live constants
```

`realearth engine-audit` (via `cd tools && uv run --locked python -m realearth.cli engine-audit`)
prints the live constants: `ChunkBlockYDim` should read **32768**.

### 4.2 In-game

1. Launch 7DTD (Steam/Proton).
2. New Game → `RealEarth` (or `RealEarth_H500` / `RealEarth_HeightTest`).
3. The log (`output_log_*.txt` under the game or Proton logs) must contain:

```
[RealEarth] RealEarth init OK. mode=Streamed heightMode=ydim-expanded ...
[RealEarth] EngineHeightMod: RealEarth YDim expand active YDim=32768 ...
```

`heightMode=ydim-expanded` is the product state. If it says `engineHeight=...`
with a 250-clamp, the expand did not take effect (see §6).

### 4.3 Headless dedicated (soak)

```bash
RE_SCENARIO_PACK=h500 RE_WORLD_NAME=RealEarth_H500 RE_SERVER_WAIT=480 \
  RE_SERVER_SOAK=60 bash scripts/run_dedicated_height_test.sh
# expect: PASS: dedicated server loaded + soaked cleanly (SharedFixed MP path).
# trench variant: RE_SCENARIO_PACK=trench RE_WORLD_NAME=RealEarth_T11000 ...
```

The log should show per-chunk `Height inject chunk=(...) maxH=... sessionPeak=...`
lines and `Session snapshot` write on save. Bot soak evidence lives in the
sibling `7dtd-loadgen` (`make scenarios`, `re-h500-join-wander` etc.).

## 5. Backup

```bash
make artifacts-backup   # checksum-verified archive of worlds, packs, tile cache, viewer data
make artifacts-restore ARCHIVE=path/to/realearth-artifacts-*.tar.gz
```

See [BACKUP_RESTORE.md](BACKUP_RESTORE.md) for the full RPO/RTO posture.
The runtime YDim patch edits no DLLs, so there is no expand backup to manage;
`make artifacts-backup` covers the worlds, packs, tile cache and viewer data.

## 6. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `RealEarth init OK` but `heightMode=stock` / peaks clamp ~250 | Expand missing (hot patch disabled or failed) | Confirm `EngineHeightRuntimePatch=true` and `make install`, then restart |
| `HEIGHT CAPPED to allocY=...` in log | Config ceiling above engine YDim | Lower `EngineMaxGameY` or confirm the runtime patch is active |
| World shows ocean everywhere | `.rte` tiles missing / pack not copied | Re-run `make install`; check `Mods/RealEarth/Data/tiles/earth.manifest.json` exists |
| `MISSING TARGET: <patch>` in log | A Harmony target renamed by a game update | Rebuild against the new DLL (`make build`), confirm game version in [GAME_VERSION.md](GAME_VERSION.md) |
| Game crashes at boot right after a Steam update | Mid-update file mismatch | Let the update finish, then `make install` |
| Globe view fails | (Viewer) missing `viewer/vendor/three/` | `bash scripts/vendor-three.sh` |
| Pack won't load in viewer | Broken `viewer.json` (no layers, degenerate bbox) | Re-export the pack; error names the bad field |
| Dedicated server segfaults at entrypoint | Pre-existing on some Linux builds / mid-update state | Confirm stock also crashes (not mod-related); see [COMPATIBILITY.md](COMPATIBILITY.md) |

## 7. Rollback

Remove `Mods/RealEarth` from both installs to uninstall the mod. Worlds
generated by the mod are regular 7DTD saves and remain loadable on a stock
engine only in the Baked band (~250); Streamed/1:1 saves reference absolute
heights that stock cannot represent (see §8).

## 8. Save compatibility

- **Game save format is stock:** `CurrentSaveVersion` 23 and the `.7rg`
  container are unchanged by RealEarth and unchanged in V3.3.0 b18 (verified
  against the b18 IL diff). The per-record versions did move: entity
  `EntityCreationData` 38, tile-entity storage 20, `Bag` 2, `Equipment` 6,
  `.ttp` 62. b18 reads a b10 world; a b18 world is unreadable by b10, so a
  downgrade must be refused rather than attempted (RealEarth's bake refuses a
  `main.ttw` version downgrade; the game itself has no downgrade path).
  V3.5.0 did not move any of these versions, so a b10 or b18 world loads on
  b16. See
  [`save-region.md`](../../7dtd-engine-research/docs/world/save-region.md).
- **Session snapshot:** `Mods/RealEarth/Config/realearth.session.json` records
  the absolute Earth origin (`absoluteX/absoluteZ`, scope). It is written on
  save and restored on load; deleting it resets the origin to the spawn bbox.
- **Height caveat:** a save made on an expanded engine has tall columns (up to
  29000). Opening it on a stock engine clamps vertical data to ~250 (that is
  data loss for 1:1 content), so keep the engine expanded for the same world.
- **Per-mod config:** `Config/realearth.json` is regenerated by `make install`;
  edits are preserved only if you re-apply them (or use `mod_config`).

## 9. Related docs

| Doc | Role |
|---|---|
| [MODLET.md](MODLET.md) | Config keys, env vars, step-by-step install |
| [HEIGHT_LIMITS.md](HEIGHT_LIMITS.md) | Vertical budget, sea anchor, depth |
| [BACKUP_RESTORE.md](BACKUP_RESTORE.md) | Artifact backup/restore, RPO/RTO |
| [PROTON_INSTALL.md](PROTON_INSTALL.md) | Proton paths on this machine |
| [COMPATIBILITY.md](COMPATIBILITY.md) | Build/hook/mode matrix |
| [GAME_VERSION.md](GAME_VERSION.md) | Pinned game build + retarget notes |
| [MODIFICATIONS.md](MODIFICATIONS.md) | Per-layer Done/Partial status |

## Changelog

- **2026-08-29:** Initial guide (install, expand verification, trench soak
  variant, rollback, save-compat caveats). Later install-full and
  marker-verification steps were removed with the disk patcher; section 3
  documents the boot-time hot patch.
