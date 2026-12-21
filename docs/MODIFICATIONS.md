# Modifications beyond removing height limits

**Owns:** product surface **status** (what exists vs open) by layer A-H.  
**Not:** how to implement each gap or which 7D API ([GAP_HARMONY_MODLETS](GAP_HARMONY_MODLETS.md)); stock engine limit map ([ENGINE_LIMITATIONS](ENGINE_LIMITATIONS.md)). Hub: [INDEX](INDEX.md).

Raising YDim is necessary and not sufficient. Status tags: [INDEX](INDEX.md) (Done / Partial / Needed / Later / Ops).

**Pin (2026-12-21):** game V3.5.0 (b16) on the dedicated server; Steam client
still V3.4.0 (b10) ([GAME_VERSION](GAME_VERSION.md)). The
live evidence cited in the tables below was recorded on V3.2.0 (b9) and stays
as history; the V3.5.0 live re-soak is open (dedicated targets re-checked by
metadata, not yet bound live; client not re-extracted).

---

## 0. Orientation

```text
                    ┌─────────────────────────────────────┐
                    │ A. Binary / install modifications   │
                    │    (Assembly-CSharp, both installs) │
                    └─────────────────┬───────────────────┘
                                      │ enables tall columns
                    ┌─────────────────▼───────────────────┐
                    │ B. Harmony / runtime inject         │
                    │    (heights, gen, session, stream)  │
                    └─────────────────┬───────────────────┘
                                      │ feeds from
                    ┌─────────────────▼───────────────────┐
                    │ C. Coordinate + streaming systems   │
                    │ D. Data pipeline + packs            │
                    │ E. Population / settlements         │
                    │ F. Multiplayer / persistence        │
                    │ G. Content / UX / sim budgets       │
                    │ H. Ops / version matrix             │
                    └─────────────────────────────────────┘
```

Y-expand is only **A (vertical)**. Everything below is the rest of the product surface.

---

## A. Binary / install modifications (not only YDim)

| Modification | Purpose | Status |
|---|---|---|
| **YDim + layer count + Y-bound IL** | Tall columns (YDim=32768, layers 8192), consistent alloc/free | **Done** (live dedicated soak on V3.2.0 b9 at YDim=32768, runtime transpiler) |
| **Do not rewrite XZ map size 256** | Avoid corrupting 16×16 height/biome maps | **Done** (transpiler targets Y-bound sites only) |
| **Expand client + dedicated** | Same ceiling both ends | **Done** this machine (3.2.0 b9, both installs via runtime hot-patch); re-apply `make install` after every update |
| **Expansion survives Steam Verify** | Runtime hot-patch edits no DLL | **Done** (transpiler binds at boot); re-apply `make install` after updates |
| **Optional: sparse column storage** | RAM at planet scale with tall Y | **Later** ([`DYNAMIC_CHUNK_HEIGHT.md`](DYNAMIC_CHUNK_HEIGHT.md)) |
| **Optional: save-format awareness** | `.7rg` / region packing with tall Y | **Needed** (validate; may need more IL or sidecar) |

Height limits are **one slice of A**. Save/region and sparse Y are still binary-adjacent hard problems.

---

## B. Harmony / managed runtime modifications

Stock terrain and world gen do not know about Earth DEM. Expand alone still yields empty or RWG land unless inject wins.

| Modification | Targets / surface | Status |
|---|---|---|
| **Height query override** | All concrete height APIs (see research `terrain-height.md`); never interface-only; **byte returns stay lossy** | **Done** (live 3.2.0 b9: heightQ=7 failed=0) |
| **Terrain generate rewrite** | `GenerateTerrain` / provider fill → solid+density from RealEarth | **Done** (live 3.2.0 b9: gen=4 bound; 28 per-chunk `Height inject` lines to `maxH=8778 sessionPeak=8778` `blocks=True` with 6 loadgen bots joined) |
| **Fail-closed missing tiles** | No fake DEM peaks when `.rte` missing | **Partial** (`TileSamplePolicy` on sampler + EngineHeight product path; live `failClosed=True` on 3.2.0, no missing-tile event yet) |
| **Expand product guard** | Refuse real-height claims on stock YDim | **Partial** (detection is live: `heightMode=ydim-expanded expanded=True`; on stock YDim it warns and caps to `AllocatableColumnMaxY`, it does not refuse to load or skip inject. Hard refusal is open: [GAP_HARMONY_MODLETS](GAP_HARMONY_MODLETS.md) §5) |
| **Session origin policy** | SoloSlide / SharedFixed / fold | **Partial** (`SessionOriginPolicy` wired into WorldSession; SharedFixed active live, multi-player proof open) |
| **Surface-Y stamps** | Prefab Y on real DEM surface | **Done** (live 3.2.0: `RuntimePoiInject` places prefabs via `PrefabCache`/`PrefabInstance.CopyIntoWorld` at real surface Y, e.g. farm_11 at y=4698) |
| **Session snapshot** | Absolute origin save/reload JSON | **Done** (live 3.2.0: snapshot written; restart restored `absolute=(255,280)` via `SessionStateStore loaded`; same scope re-saved) |
| **Density budgets** | Cap stamps / sleeper weights | **Partial** (hard caps live: 4/chunk, 80/area; distance LOD near/mid/far + `SleeperWeight` in `DensityBudget`; TickPlayer far-band drop; live soak open) |
| **CDN tile URL + fail-closed** | Optional CDN; miss → sample policy | **Partial** (`CdnTilePolicy`) |
| **Sparse Y scaffold** | Section index math for tall columns | **Removed** (dead scaffold; AbsoluteHeightStore keeps the sparse surface cache) |
| **Chunk load / index hooks** | Stream tiles when chunks enter range | **Partial** (`ChunkIndexPostfix`, streamer) |
| **World ready / player tick** | Center origin, refresh stream bubble, session | **Partial** (`WorldReadyPostfix`, `PlayerTickPostfix`) |
| **RWG generator types** | `TerrainGeneratorWithBiomeResource` etc. still sample stock | **Needed** (retarget if missed on live DLL) |
| **Decoration / biome paint from landcover** | After height, paint biomes / density underlay | **Partial** (live: inject writes `Chunk.SetBiomeId` from landcover; decoration/sleeper layers open) |
| **Prefab / sleeper Y after surface known** | Avoid float/bury on real DEM | **Partial** (prefab stamps on real surface Y live; `TryRepinSleeperVolumesNear` after stamp and after chunk inject; decoration layer open; live soak open) |
| **Water fill from DEM / masks** | Coasts, lakes (not deep trench product) | **Later** |
| **Altitude climate (temp + hypoxia)** | Peaks feel thin/cold | **Partial** (`AltitudeClimate` ISA+lat + `LandcoverTempOffsetC` + `HeatBand`; `AltitudeClimateTick` + `Config/buffs.xml` hypoxia/cold/heat; stock weather still open; live soak open) |
| **Trader geography (city POI)** | Traders in real cities | **Partial** (`PreferTraderStamp` + `TraderPools` guarantee trader_* for metro/large_city/town; quest XML open; live soak open) |
| **Production FOW explore** | Explore without debug full-map | **Partial** (`MapExploreRevealRadiusChunks` default 8; `DebugRevealFullMap` stays off; live soak open) |
| **Radiation / barren bands** | Barren feels radiated | **Partial** (`LandcoverToBiomeId`/`Name`: BARREN→wasteland id 8; stock hazards/spawn; live soak open) |
| **Vehicle surface snap (extreme Y)** | Vehicles playable on peaks | **Partial** (`FallSpawnRetune.TrySnapVehiclesToSurface` + `SnapVehicleToSurface`; deeper physics open; live soak open) |
| **Fall damage / spawn Y** | Peaks playable | **Partial** (`FallSpawnRetune`: `SnapSpawnToSurface` + `FallDamageModifierScale` + `KillPlaneRescue`/`KillPlaneDepthBlocks`; `FindSpawnPointAtXZ` YDim-expanded; live soak open) |
| **Stability / light / mesh fallout** | After tall inject, fix breakage | **Needed** (validate under expand) |
| **Console diagnostics** | `reheight` for sea+elev proof; `relonlat` / `rll` for lon/lat; `_re_lon`/`_re_lat` cvars (`ShowLonLatHud`) + `Config/XUi_InGame` `{cvar(...)}` HUD | **Partial** (map grid still open; live soak open) |
| **Fail soft per hook** | Missing target → log, do not kill mod | **Done** pattern; keep it |

**Rule:** Y-expand without complete height+gen inject = tall empty columns or stock noise. Inject without expand = clamp/clip (product rejects compress).

---

## C. Coordinate and streaming systems (new code, not TFP features)

| Modification | Purpose | Status |
|---|---|---|
| **Absolute Earth grid** | lon/lat ↔ block X/Z (equirectangular) | **Done** (`EarthCoords`; limits in `LON_LAT.md`) |
| **Regional bbox mapping** | Demo packs in finite width | **Done** (manifest override; linear stretch) |
| **WorldSession origin** | Local host ↔ absolute Earth | **Done** scaffold |
| **LocalWindowSize host canvas** | Keep engine coords bounded (~1024) | **Done** config; **Needed** live SoloSlide proof |
| **Longitude wrap** | Circle planet on X | **Partial** (`Validate()` auto-enables for Streamed full-planet width + no regional bbox; live soak open) |
| **Lat-correct horizontal meters / geodesic** | True km at high lat | **Later** (idea, [`DESIGN.md`](../DESIGN.md) §18.5) |
| **Antimeridian-safe bboxes** | Pacific / dateline packs | **Done** (offline `split_bbox_at_antimeridian` + `planet-tiles`; C# `HasRegionalBbox` accepts west>east; `LonLatToEarth` / city filter use wrap-aware span) |
| **TileStreamer bubble** | Load/unload `.rte` by radius | **Partial** |
| **CDN / missing tile policy** | Fetch or fail closed | **Partial** (`CdnTilePolicy` + streamer fetch; farm/CDN ops open) |
| **Baked vs Streamed modes** | Finite GeneratedWorld vs inject | **Partial** (Baked path stronger today) |
| **SingleWorldSession policy** | One continuous save, no map hop | **Done** intent / config |

These are **first-class product systems**. They are not free with YDim.

---

## D. Offline data pipeline modifications

Engine never sees Copernicus/GHSL unless you build packs.

| Modification | Purpose | Status |
|---|---|---|
| **`.rte` tile format + manifest** | Streamable DEM/landcover/pop | **Done** |
| **DEM ingest** (Terrarium, GeoTIFF, …) | Real elevation meters | **Done** / source-dependent |
| **Landcover → biome** | Recognizable biomes | **Partial** |
| **Bake-world export** | Finite playable GeneratedWorld | **Done** path |
| **Height-test / H500 / Everest packs** | Validate expand + 1:1 | **Done** tools |
| **Reproducible pack manifests** (URLs, hashes, license) | Auditable 1:1 claim | **Needed** |
| **Planet tile farm + indices** | Full Earth coverage | **Partial** (`planet-tiles`); farm ops **Needed** |
| **Seam / no-data / mixed resolution** | Tile edges, DEM holes | **Needed** |
| **Legal pipeline** (no Google bulk) | Attribution, allowed sources | **Done** policy |

---

## E. Population density and settlements

Geography without people is empty wilderness. Separate from height.

| Modification | Purpose | Status |
|---|---|---|
| **Population channel in tiles** | Log-scaled density field | **Partial** |
| **GHSL / WorldPop / built-up ingest** | Real human geography | **Partial** (optional geotiff hooks) |
| **Density → stamp bands** (metro…hamlet) | City intensity without OSM meshes | **Partial** |
| **Named places / settlements.json** | Discovery labels, seed peaks | **Partial** (data + seeds) |
| **City map labels (discover-on-approach)** | Edge unlock from map data, pin at center | **Done** (session; `edge_radius_m`; see `CITY_MAP_LABELS.md`) |
| **Prefab placement on real surface Y** | After inject | **Done** (same path as Surface-Y stamps / `RuntimePoiInject`) |
| **Road snap (OSM)** | Highways as corridors | **Later** |
| **Sim pressure weights** (zombies/sleepers by density) | Metro harder than plains | **Partial** (`Config/spawning.xml` raises commercial/downtown maxcount for pine/burnt/desert/wasteland; animals untouched; live soak open) |
| **Density caps / LODs** | Engine cannot sim true Tokyo entity count | **Partial** (hard caps 4/chunk, 80/area; near/mid/far LOD + far-band drop in `DensityBudget` / TickPlayer; live soak open) |

---

## F. Multiplayer and persistence

| Modification | Purpose | Status |
|---|---|---|
| **Shared origin policy** (`SharedFixed` / no per-client window) | Combat/claims work | **Partial** config; **Needed** live MP proof |
| **Per-player tile bubbles, one world** | Data stream ≠ private coords | **Partial** design |
| **Identical expand on all peers** | Tall Y desync | **Ops** (not code: every peer installs and expands) |
| **Player build deltas per tile** | Survive unload + pack update | **Needed** |
| **Server authoritative stream** | Dedicated hosts or proxies tiles | **Needed** for true online |
| **Save/reload absolute session** | Spawn, origin, stream state | **Partial** (`SessionStateStore` + save hooks; live proof open) |

---

## G. Content, UX, and simulation budgets

| Modification | Purpose | Status |
|---|---|---|
| **XML modlet** (biomes, spawns, rwg helpers) | Support role | **Partial** |
| **Globe / world map UI** | Planet context | **Partial** (viewer + webmod Map2D continuous lon wrap; in-game infinite lon scroll via `ClampToValidWorldPosForMap` when wrap on; 3D globe stays viewer QA) |
| **Map FOW / discovery** | Explore real places | **Partial** (FOW debug + city edge discovery; `discoveredCities` persist on discover via `SessionStateStore.TrySave`; wrap-on-slide re-paint; wire MP package sync still open; live soak open) |
| **Climate / weather refinement** | Beyond landcover | **Later** |
| **Rivers / hydrology overlays** | Recognizable waterways | **Later** |
| **View distance / stream radius tuning** | FPS under dense DEM+city | **Needed** (measure) |
| **Entity/POI budgets in dense cells** | Protect main thread | **Needed** at city scale |
| **Accept prefab kits ≠ real buildings** | Product honesty | **Done** (policy) |

---

## H. Ops, packaging, version matrix

| Modification | Purpose | Status |
|---|---|---|
| **net48 mod build against live Managed** | API match | **Done** scripts; **Needed** after each update |
| **Proton GeneratedWorlds path** | Client New Game list | **Done** install path |
| **Ship the expand inside the mod DLL** | Expand travels with the product | **Done** (`RealEarth.dll` carries `RuntimeYDimTranspiler`; `make package` ships it) |
| **Compatibility matrix** (DLL hash, YDim, Harmony) | Refuse silent wrong build | **Done** ([COMPATIBILITY](COMPATIBILITY.md)) |
| **EAC off documentation** | Modded servers | **Done** notes |
| **Retarget checklist** after TFP patch | Hooks + expand sites | **Needed** (formalize) |

---

## Priority (P0-P8)

Order, outcomes, and per-tranche gates are owned by [IMPLEMENTATION_PLAN](IMPLEMENTATION_PLAN.md); do not restate them here. Per-surface status stays in the tables above.

Implementation how-to and API choice: [GAP_HARMONY_MODLETS](GAP_HARMONY_MODLETS.md). Tickets: [TODO](../TODO.md).

## Anti-scope

AI/mesh optim → `7dtd-server-optimizer`. Load bots → `7dtd-loadgen`. Google 3D cities → forbidden ([REALISM](REALISM_AND_GOOGLE_EARTH.md)). Cadastral rebuild → non-goal ([DESIGN](../DESIGN.md)).

---

## Related docs (do not re-author status there)

| Doc | Role |
|---|---|
| [GAP_HARMONY_MODLETS](GAP_HARMONY_MODLETS.md) | How to close gaps + which 7D API |
| [ENGINE_LIMITATIONS](ENGINE_LIMITATIONS.md) | Stock blockers this status responds to |
| [HEIGHT_LIMITS](HEIGHT_LIMITS.md) | Vertical product policy |
| [LON_LAT](LON_LAT.md) | Coord math (section C detail) |
| [ABSOLUTE_STREAMING](ABSOLUTE_STREAMING.md) | Absolute → inject path |
| [realearth-runtime](realearth-runtime.md) | Streamed architecture lessons |
| [realearth-surfaces](realearth-surfaces.md) | Engine surfaces used by product |
| [realearth-review](realearth-review.md) | Adversarial failure catalog |
| [IMPLEMENTATION_PLAN](IMPLEMENTATION_PLAN.md) | P0-P8 order |
| [TODO](../TODO.md) | Executable tickets |
| Generic engine RE | [`../../7dtd-engine-research/docs/INDEX.md`](../../7dtd-engine-research/docs/INDEX.md) |

## Changelog

- **2026-09-28:** Expand product guard row downgraded to Partial: stock YDim warns and caps, it does not refuse; the open hard refusal stays in GAP §5. Geodesic row moved to the standard status vocabulary (Later, idea backlog); P0-P8 order now points at IMPLEMENTATION_PLAN instead of a second copy.
- **2026-08-25:** Sparse Y scaffold row moved to Removed (dead code); globe/world map UI marked viewer-only after in-game scaffold removal.
- **2026-07-18:** Related docs hub links; status remains sole home for Done/Partial/Needed.
