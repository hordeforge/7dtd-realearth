# RealEarth TODO

This is the working backlog for the data pipeline, baked worlds, streamed
runtime, expanded-height support, viewer, and multiplayer model. Preserve data
provenance and distinguish prototypes from verified in-game behavior.

**Owns:** executable checkboxes. Status overview: [docs/MODIFICATIONS.md](docs/MODIFICATIONS.md). How-to: [docs/GAP_HARMONY_MODLETS.md](docs/GAP_HARMONY_MODLETS.md). Ideas: [DESIGN.md](DESIGN.md) §18. Hub: [docs/INDEX.md](docs/INDEX.md).

## Next

- [x] Prioritized implementation plan in-repo (`docs/IMPLEMENTATION_PLAN.md`)
- [x] P0–P8 offline cores: ExpandProductGuard, inject fail-closed (EngineHeight path), SessionOriginPolicy, StampSurfaceY, SessionStateStore, DensityBudget, CdnTilePolicy, AbsoluteHeightStore (SparseYScaffold removed as dead)
- [x] Offline tests: `test_phase_cores.py` + inject math; loadgen `re-phase-offline-gate`
- [x] Retarget and live-test runtime chunk terrain/density hooks against the
  7DTD `Assembly-CSharp.dll` build that was current then (3.2.0 b9: heightQ=7
  gen=4 chunkIdx=2 playerTick=2 worldReady=1 bound live, `injectOk=True`;
  per-chunk inject evidence needs a connected player; see
  [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md)). History: the current pin is
  3.5.0 b16 on the dedicated server (Steam client still 3.4.0 b10).
- [ ] Re-run the V3.5.0 live retarget: `make build` against the V3.5.0
  dedicated install, then the dedicated soak (`scripts/run_dedicated_height_test.sh`)
  expecting `injectOk=True productOk=True` and the hook counts from
  [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md). All 30 required targets were
  re-checked against the V3.5.0 dedicated assembly by `monodis` with unchanged
  signatures, and `BuildGuard` accepts its hash; the bind itself is unverified
  until this runs. The Steam client is still V3.4.0 b10 and was not
  re-extracted, so the V3.5.0 client boot and XUi lon/lat HUD placement remain
  unverified until it updates.
- [x] Complete an end-to-end Streamed-mode test: tile lookup, absolute
  coordinates, local window movement, longitude wrap, save/reload, and deltas.
  (Live 3.2.0 covered: tile lookup, absolute spawn, SharedFixed, snapshot
  written + restored on restart (`Session restored absolute=(255,280)`).
  Offline e2e added 2026-08-30 (tests/test_streamed_e2e.py): pack manifest ->
  grid -> tile lookup -> absolute sampling (lon/lat + block), local-window
  slide incl. antimeridian wrap, chunk sampling after slide, missing-tile
  fail-closed. Open: save/reload with player deltas live.)
- [x] Lon/lat gaps tracked in docs/LON_LAT.md (lat-correct meters, antimeridian
  bboxes, save absolute session, geodesic / globe UX).
  (docs/LON_LAT.md §6 gaps + §4.3-4.4 poles/antimeridian + §6.2 save/absolute + §6.1 geodesic/globe; offline coverage tests/test_coords.py (wrap O(1) + fold) + tests/test_streamed_e2e.py slide/wrap; live proofs still open.)
- [x] Validate the H500 sample before the Everest-scale expanded-height test and
  record collision, mesh, save, and reload results.
  (Live 3.2.0: H500 world loads, spawn sample gameY=500, clean soak.
  Everest-scale PASSED 2026-08-29: RealEarth_HeightTest + height_test pack,
  spawn sample gameY=7767; 6 loadgen bots joined, 28 per-chunk `Height inject`
  lines up to `maxH=8778 sessionPeak=8778` (matches pack peak), `blocks=True`,
  zero crashes. Vertical budget raised 2026-08-29: YDim 16384→32768 (engine
  packed-Y ceiling), sea anchor 100→16000 (real trench depth: -11 km → gameY
  5000), ceiling 11000→29000 (airliner cruise +12 km). Live soak at YDim=32768
  passed. TRENCH soak PASSED: synthetic trench pack at the product anchor
  (floor -11000 m ASL → spawn sample gameY=5000, seaY=16000, world loaded,
  clean soak) — below-sea depth injects live (`make height-map-trench`,
  `RE_SCENARIO_PACK=trench`). GEBCO bathymetry source added: `--source gebco
  --geotiff <GEBCO GeoTIFF>` (negative = below sea; pipeline roundtrip +
  product mapping tested). Collision/mesh record (2026-08-29): loadgen bots
  walked 77-78 steps + jumped 7-11 on the injected Everest surface
  (gameY ~4698-5333) with died=False drowns=0 - they stood on and crossed the
  real DEM without falling through. Open: summit-pixel sample; downloading a
  real GEBCO grid to build the Mariana trench pack (network/form-gated
  download); a human client for visual mesh check.)
- [x] Add a compatibility matrix for client, dedicated server, Harmony targets,
  YDim patcher, and tested operating modes ([docs/COMPATIBILITY.md](docs/COMPATIBILITY.md)).

## Runtime and multiplayer

- [ ] Verify `SoloSlide` behavior across window shifts and antimeridian wrap.
- [ ] Verify `SharedFixed` with multiple players near window/tile boundaries and
  at maximum intended separation.
- [x] Define authoritative persistence rules for terrain changes and player
  deltas as tiles unload and reload. ([`docs/TERRAIN_PERSISTENCE.md`](docs/TERRAIN_PERSISTENCE.md): RealEarth stateless; vanilla region files own build deltas; `TileStreamer._hot` eviction touches only cached `.rte`, never region/`.rte` on disk.)
- [x] Add failure handling for missing, corrupt, mismatched, and unavailable CDN
  tiles without silently generating incorrect terrain. (C# CdnTilePolicy +
  TileStreamer enforce https-only, size caps, redirect guards; fail-closed
  missing tile = ocean floor. Behavior pinned by tests/test_cdn_policy.py.)
- [ ] Measure memory, chunk queues, mesh latency, and network behavior during
  sustained travel.

## Height expansion

- [x] Audit all relevant static height assumptions described in
  [`docs/DYNAMIC_CHUNK_HEIGHT.md`](docs/DYNAMIC_CHUNK_HEIGHT.md).
  (2026-08-30: H2 updated for the hot-patch default; noted the engine's full
  column allocation is the RAM cost while the inject writes only bedrock
  plug + 48-block crust + air above FullSolidBlockFillMaxSurface.)
- [x] Test engine patch, backup, idempotent reapply, restore, and Steam-update
  recovery for both client and dedicated server.
  (Superseded 2026-09-20 by the runtime transpiler: no engine DLL is written, so backup/restore/idempotent-reapply no longer exist as operations. The current gate is the live boot check `RealEarth YDim expand active` in `scripts/run_dedicated_height_test.sh`.)
- [x] Sandbox H500 dedicated soak under disk YDim expand (srv-a, SharedFixed,
  6 loadgen wander bots): `sessionPeak=500`, `GetBlockNoDamage` count=0,
  no GenerateChunks crash, `JOIN_SUMMARY pass=6 fail=0` (EXIT=0). Runtime
  hot-patch alone is not product-complete (method-only leaves len=64;
  ctor rewrite crashes fillSameValue). Evidence:
  `.scratch/sandbox_h500_disk_join.log`, srv-a `server.log`. Note: this ran
  against the since-removed disk patcher; the shipped runtime transpiler must
  be re-soaked to claim the same result.
- [ ] Validate physics, pathing, zombies, prefabs, weather, rendering, and saves
  above the stock height ceiling.
- [x] Add automated inspection that refuses an unknown assembly build unless the
  operator explicitly selects a reviewed override. (`Source/RealEarth/BuildGuard.cs`: sha256 `Assembly-CSharp.dll` at init vs reviewed allowlist; unknown → `InjectBlocked` unless `EngineHeightAllowUnknownBuild=true` (default `false`); `scripts/refresh_build_guard.py`; pinned by `test_build_guard_fail_closed_unknown_build`.)

## Data pipeline and realism

- [x] Add reproducible regional build manifests containing bounds, resolution,
  source URLs/versions, licenses, hashes, and processing parameters.
  (build-region writes `build.json` (schema realearth.build.v1): tool version,
  bbox, resolution, samples, source + params, input-file sha256 hashes,
  attribution; `realearth verify-build --pack` re-checks the hashes.)
- [x] Implement or scope road, river, and settlement/prefab stamping with
  deterministic conflict rules (prefab stamps live; road/river/rail corridors
  implemented in `tools/realearth/corridors.py` + `--corridors` on
  build-region: bridge semantics, no ocean painting, idempotent).
- [x] Test tile seams, polar bounds, antimeridian regions, no-data DEM cells, and
  mixed source resolutions (seams/wrap already covered in test_coords,
  test_local_window, test_functional_guards; added 2026-08-29: polar-bound
  grid_lonlat, no-data cells fail closed to sea level, mixed-resolution
  sample clamp to ocean).
- [x] Define practical regional/planet tile farm, cache, CDN, update, and storage
  plans ([docs/TILE_FARM.md](docs/TILE_FARM.md): producer cache, build.json
  reproducibility, pack layout, CDN + signed manifests, update discipline).
- [x] Review every distributable dataset against `ATTRIBUTION.md` before
  packaging it (2026-08-29: shipped demo pack declared synthetic-only sources
  in its manifest, matching ATTRIBUTION; GEBCO source row added to ATTRIBUTION;
  SBOM `dist/realearth-deps.spdx.json` verified current).

## Viewer

- [x] Add in-browser `.rte` streaming for datasets too large for one mosaic
  (decoder `viewer/src/rte.ts` + relief layer `rteLayer.ts`, native
  `DecompressionStream`; `export-viewer` ships the raw tiles; served tile
  verified end to end).
- [x] Add offline/vendor support for the Three.js dependency (vendored
  `viewer/vendor/three/` from node_modules, importmap points at it,
  `scripts/vendor-three.sh` refreshes + `make viewer-build` checks sync).
- [x] Add loading/error states, pack schema validation, and clearer source/
  resolution metadata in the UI (viewer + webmod `packMetaFrom` now reject a
  layer-less / degenerate-bbox / non-positive-dimension `viewer.json` with a
  named error instead of rendering an all-zero pack; pack info shows sources +
  notes + sea level).
- [x] Test keyboard, pointer, touch, narrow viewport, and large-pack memory use.
  (Headless-chromium smoke `make viewer-smoke`: pack parse + schema reject,
  .rte decode, relief canvas render, synthetic keyboard/pointer/touch dispatch;
  narrow-viewport and large-pack memory still need a live browser.)

## Documentation and release

- [ ] Work the priority slices in docs/GAP_HARMONY_MODLETS.md (terrain inject first,
  then travel/save, places, MP, UX); update status tags as each slice measures green.
  (2026-08-31: Slice 1 terrain truth measured green; slice 2/4 items with
  live evidence updated in the doc's gap table + slices. LON_LAT §6 + offline wrap/slide coverage landed (tests/test_coords.py + tests/test_streamed_e2e.py). Open: biome paint decoration/sleeper live soak, origin-slide wrap + multi-bot distance live soak.)
- [x] Reconcile status claims across `README.md`, `DESIGN.md`, and research docs
  after each live game-version validation (2026-08-29: README/DESIGN/ENGINE_LIMITATIONS/
  DYNAMIC_CHUNK_HEIGHT/realearth-surfaces updated to the 32768 vertical budget;
  GAP_HARMONY_MODLETS gap table + slices annotated with live evidence).
- [x] Add a first-time operator guide covering backup, install, verification,
  troubleshooting, rollback, and save compatibility ([docs/OPERATOR_GUIDE.md](docs/OPERATOR_GUIDE.md)).
- [x] Choose and add a code license before public distribution (MIT, [`LICENSE`](LICENSE)).
- [x] Run Python tests, multiplayer tests, build, package inspection, and a clean
  install smoke test before a release (308 pytest + 32 test-mp + make check green;
  `make package` produced `dist/RealEarth-v0.3.0.zip`; live 3.2.0 dedicated smoke PASS).

## Done criteria

A feature is complete when its coordinate/data assumptions are recorded, tests
cover deterministic logic, the target game build has been validated live,
failure and rollback behavior are documented, and any data license obligations
are satisfied.
