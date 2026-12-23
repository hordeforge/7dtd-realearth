# AGENTS.md - 7dtd-realearth (RealEarth)

**1:1-scale real-world Earth** project for **7 Days to Die V3.5.0** (b16) on the dedicated server (Steam client still V3.4.0 b10):
elevation, landcover heuristics, density/cities, tile streaming, longitude wrap,
globe-style map, and optional **YDim expand**.

Not a general optimizer. Not an APM suite. Not the load generator (that moved to
sibling `7dtd-loadgen`).

Workspace root guide: [`hordeforge/.github` MODDING_BEST_PRACTICES.md](https://github.com/hordeforge/.github/blob/main/MODDING_BEST_PRACTICES.md)

## Scope

| Owns | Does not own |
|---|---|
| RealEarth C# mod (net48), streaming, height inject | EfficientServer-style AI/mesh optim |
| Offline Python tile pipeline (`tools/`) | Host APM collectors |
| YDim / engine expand tools (part of this product) | LiteNetLib bot clients (use `7dtd-loadgen`) |
| Bake-world / heightmap export / web viewer | Google bulk Earth data (disallowed; see docs) |
| Docs for realism, streaming, cities, Proton install | Silent patches into optimizer/APM repos |

## Critical rules

1. **Expand via Harmony, never disk-patching `Assembly-CSharp`.** YDim expand is the runtime transpiler (`EngineHeightRuntimePatch=true`, `RuntimeYDimTranspiler`); no game DLL is edited, so there is no backup/restore/dry-run step.
2. **Keep expand logic in RealEarth**, never in EfficientServer or APM.
3. **Data sources:** Copernicus / Terrarium / OSM-class sources only. Google Earth bulk data is not allowed (`docs/REALISM_AND_GOOGLE_EARTH.md`).
4. **Product height is real meters (1 m = 1 block).** YDim expand is required. Do not treat global compress (`EngineHeightStockSafe`) as the product path. See `docs/HEIGHT_LIMITS.md`.
5. **Retarget Managed refs after game updates** (client + dedicated). Publicizer rules follow the pinned release in `docs/GAME_VERSION.md`: overrides of vanilla methods may need to be public. `BuildGuard` pins reviewed `Assembly-CSharp.dll` sha256 values, so a new game build fails closed (height inject refused) until the allowlist is re-reviewed, not because the mod is broken.
6. **Python tooling: `uv` only** under `tools/`. Never pip / break-system-packages. Large scratch goes under project dirs or disk-backed cache, not tmpfs `/tmp`. Every make target runs `uv --locked`: `uv.lock` is never hand-edited and never re-resolved by a target, so a dependency change needs an explicit `uv lock` in its own commit.
7. **Install can write into Steam game directories.** Stop the game/server, keep backups, and confirm `GAME_DIR` / `SEVENDTD_GAME_DIR` before `make install*` or expand.
8. **No AI attribution** in commits/docs/comments. **No em dashes** in shipped text.
9. **Load-test bots live in `../7dtd-loadgen`.** Do not reintroduce them under `tools/`.
   Client scenarios: `cd ../7dtd-loadgen && make scenarios` (see that project `docs/REALEARTH.md`).

## Build / install / test

```bash
make help
make setup                 # uv sync tools + check game path
make test                  # Python tests
make lint                  # Ruff + black --check (tools/, scripts/) + ty (tools/realearth, scripts/)
make lint-shell            # ShellCheck over scripts/*.sh
make lint-yaml             # yamllint over the .github/ workflows
make test-mp               # multiplayer origin/bubble unit tests
make build                 # RealEarth.dll
make install               # build + install mod (hot-patches YDim expand at boot)
make package               # dist/RealEarth + deterministic RealEarth-v*.zip (+ WebMod webui)
make demo                  # synthetic demo region pack
make viewer && make viewer-build && make serve  # web map viewer (TS sources)
make viewer-lint webmod-lint html-lint  # CI gates: strict bun check + bun lint, W3C vnu (also viewer-smoke)
make check
make clean
```

Overrides: `make install MAP_MODE=Baked GAME_DIR=... DOTNET_ROOT=...`.

Default client root:

```text
~/.local/share/Steam/steamapps/common/7 Days To Die
```

Dedicated is a separate Steam app; expand/install scripts may target both. Proton notes: `docs/PROTON_INSTALL.md`.

### Offline pipeline (uv)

```bash
cd tools && uv sync --locked --extra dev
uv run --locked python -m realearth.cli demo --out ../data/samples/demo_region
uv run --locked python -m realearth.cli bake-world --pack ../data/samples/demo_region \
  --size 8192 --out ../worlds/RealEarth_8k
```

## Docs ownership

| Tree | Owns |
|---|---|
| `docs/` (this project) | Product design, status, Streamed lessons (`realearth-runtime`, `realearth-surfaces`, `realearth-review`, MODIFICATIONS, LON_LAT, …) |
| `../7dtd-engine-research/docs/` | **Generic** dedicated engine RE only (loop, AI, net, save, terrain APIs). Not product status. |

Hub: [`docs/INDEX.md`](docs/INDEX.md) (ownership: install vs status vs gaps vs lon/lat). Do not re-list
every doc path in answers; point agents at INDEX + the owning file. Engine RE hub:
[`../7dtd-engine-research/docs/INDEX.md`](../7dtd-engine-research/docs/INDEX.md).

## Layout

```text
Source/RealEarth/   C# mod (net48 Harmony + streamer)
Config/             XML / modlet config
tools/              Python realearth pipeline (uv project)
scripts/            install, build, lint, dedicated helpers (no expand script: expand is the runtime transpiler)
docs/               product docs (RealEarth-owned narratives)
viewer/             web map (flat + globe)
webmod/             stock dashboard webui source (ts); built bundle under webmod/build/
data/               samples and generated packs (runtime artifacts)
worlds/             baked worlds (runtime artifacts)
DESIGN.md           architecture and phased delivery
```

## Sibling projects

| Project | Role |
|---|---|
| `../7dtd-loadgen` | Join bots / dedicated soak against RealEarth or stock worlds |
| `../7dtd-server-apm` | Measure streamer/height cost under load |
| `../7dtd-server-optimizer` | Unrelated dedicated optim product |

## Stock-game research -> 7dtd-engine-research

Anything that studies the **stock** dedicated server belongs in
[`../7dtd-engine-research/`](../7dtd-engine-research/), not here: reverse-engineering
narratives (`docs/`), the Mono.Cecil dump tooling (`tools/`), wire/protocol
analysis, and engine cost/loop RE. This repo owns the RealEarth terrain/streaming product;
it does not host stock-game RE docs or dumpers. When RE is needed, add it
under `../7dtd-engine-research/` and link back. How to RE:
[`../7dtd-engine-research/docs/meta/re-methodology.md`](../7dtd-engine-research/docs/meta/re-methodology.md).

## Python type checking

Use `ty` for local Python type checking. Run `uvx ty check` on the relevant paths from the project root, or `uv run ty check` if the project already pins `ty`.
