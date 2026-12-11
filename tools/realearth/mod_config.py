#!/usr/bin/env python3
"""Write the installed RealEarth mod config (DEST/Config/realearth.json).

Single source for what the shell install scripts used to embed as inline
python heredocs (start_dedicated_minimal.sh, run_dedicated_height_test.sh,
install_height_pack.sh): load the repo template (multiplayer template first,
then the default), apply KEY=VALUE overrides, optionally sync world dimensions
from the pack manifest, then write. Stdlib only so it runs where uv does not.

Usage:
  PYTHONPATH=tools python3 -m realearth.mod_config write DEST ROOT [--fresh] [KEY=VALUE ...]

KEY=VALUE sets unconditionally; KEY?=VALUE only fills a key the templates did
not provide. Values parse as JSON scalars (true/false/null/int/float), falling
back to raw strings.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

from realearth import (
    DEFAULT_LOCAL_WINDOW_SIZE,
    PLANET_CANVAS_MIN_WIDTH,
    JsonDict,
    __version__,
)

# The docstring carries the KEY=VALUE / KEY?=VALUE contract and the invocation
# example; argparse would otherwise show only line 1 of it.
_EPILOG = """\
examples:
  PYTHONPATH=tools python3 -m realearth.mod_config write DEST ROOT
  PYTHONPATH=tools python3 -m realearth.mod_config write DEST ROOT \\
      --sync-manifest --sync-bbox MapMode=Streamed TileSize=512
  PYTHONPATH=tools python3 -m realearth.mod_config write DEST ROOT \\
      --fresh EngineMaxGameY?=29000
"""


def parse_scalar(text: str) -> object:
    lowered = text.strip().lower()
    if lowered == "true":
        return True
    if lowered == "false":
        return False
    if lowered in {"null", "none", ""}:
        return None
    try:
        return int(text)
    except ValueError:
        pass
    try:
        return float(text)
    except ValueError:
        pass
    return text


def apply_override(cfg: JsonDict, pair: str) -> None:
    if "?=" in pair:
        key, _, raw = pair.partition("?=")
        if not key:
            raise SystemExit(f"ERROR: override must be KEY=VALUE or KEY?=VALUE, got: {pair!r}")
        cfg.setdefault(key, parse_scalar(raw))
        return
    key, sep, raw = pair.partition("=")
    if not sep or not key:
        raise SystemExit(f"ERROR: override must be KEY=VALUE, got: {pair!r}")
    cfg[key] = parse_scalar(raw)


# The mod loader (RealEarthConfig, DataContractJsonSerializer) ignores JSON
# members with no [DataMember], so a typo in a template or a KEY=VALUE override
# would ship silently and leave the default in force. Keys are read from the
# C# contract instead of a second list here, so the writer cannot drift.
CONFIG_KEY_RE = re.compile(r"\[DataMember\]\s+public\s+\S+\s+(\w+)\s*\{")
# JSON keys that are documentation, not config members.
_NON_MEMBER_KEYS = frozenset({"_comment"})


def known_config_keys(root: Path) -> frozenset[str] | None:
    """Config member names from Source/RealEarth/RealEarthConfig.cs, or None."""
    source = root / "Source" / "RealEarth" / "RealEarthConfig.cs"
    if not source.is_file():
        return None
    return frozenset(CONFIG_KEY_RE.findall(source.read_text(encoding="utf-8")))


def reject_unknown_keys(cfg: JsonDict, known: frozenset[str] | None) -> None:
    """Abort the write when a config key is not a mod config member."""
    if known is None:
        return
    unknown = sorted(key for key in cfg if key not in known and key not in _NON_MEMBER_KEYS)
    if unknown:
        raise SystemExit(
            f"ERROR: unknown RealEarth config key(s): {', '.join(unknown)}. "
            "The mod ignores keys it does not know, so these would ship as "
            "no-ops. Check the spelling against RealEarthConfig.cs."
        )


def _as_finite_float(raw: object, key: str) -> float:
    """Coerce a manifest number; ValueError on non-numeric or non-finite.

    The manifest arrives with a pack, so its members are untrusted. `1e999`
    parses to inf and `null` in a bbox raises TypeError on float(); both abort
    an install run with a traceback instead of naming the bad member.
    """
    try:
        value = float(raw)  # ty: ignore[invalid-argument-type]
    except (TypeError, ValueError, OverflowError) as exc:
        raise ValueError(f"manifest {key} must be a number, got {raw!r}") from exc
    if value != value or value in (float("inf"), float("-inf")):
        raise ValueError(f"manifest {key} must be finite, got {raw!r}")
    return value


def _read_json_object(path: Path, label: str) -> JsonDict:
    """Load a JSON object, naming the file and the parser's complaint on failure.

    These inputs arrive from a pack or a staged fixture, so a truncated write
    is ordinary input, not a crash: a bare json.loads raises a traceback full
    of interpreter paths and never says which file it choked on.
    """
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise ValueError(f"cannot read {label} ({path}): {exc.strerror}") from exc
    try:
        data = json.loads(text)
    except json.JSONDecodeError as exc:
        raise ValueError(
            f"{label} is not valid JSON ({path}): {exc.msg} at line {exc.lineno} "
            f"column {exc.colno}"
        ) from exc
    if not isinstance(data, dict):
        raise ValueError(f"{label} must hold a JSON object, got {type(data).__name__}")
    return data


def sync_manifest_dimensions(
    dest: Path,
    cfg: JsonDict,
    include_bbox: bool = False,
    max_window: int | None = None,
    spawn_from_bbox: bool = False,
) -> bool:
    """Patch world dimensions (optionally bbox) from DEST/Data/tiles/earth.manifest.json."""
    manifest_path = dest / "Data" / "tiles" / "earth.manifest.json"
    if not manifest_path.is_file():
        return False
    manifest = _read_json_object(manifest_path, "manifest")
    cfg["WorldWidth"] = int(_as_finite_float(manifest.get("world_width") or 512, "world_width"))
    cfg["WorldHeight"] = int(_as_finite_float(manifest.get("world_height") or 512, "world_height"))
    cfg["TileSize"] = int(_as_finite_float(manifest.get("tile_size") or 512, "tile_size"))
    window = min(cfg["WorldWidth"], cfg["WorldHeight"])
    cfg["LocalWindowSize"] = min(window, max_window) if max_window else window
    # Wrap follows the synced canvas, matching PackManifest.TryApplyPackManifest: a
    # regional pack must never wrap at the antimeridian.
    cfg["EnableLongitudeWrap"] = cfg["WorldWidth"] >= PLANET_CANVAS_MIN_WIDTH
    if include_bbox:
        bbox = manifest.get("bbox") or {}
        for key in ("west", "south", "east", "north"):
            if key in bbox:
                cfg[f"Bbox{key.capitalize()}"] = _as_finite_float(bbox[key], f"bbox.{key}")
        # Every member must be present: a bbox of four unrelated keys would
        # otherwise key the centre on a Bbox* member that was never written.
        if spawn_from_bbox and all(k in bbox for k in ("west", "south", "east", "north")):
            cfg["DefaultSpawnLon"] = (cfg["BboxWest"] + cfg["BboxEast"]) * 0.5
            cfg["DefaultSpawnLat"] = (cfg["BboxSouth"] + cfg["BboxNorth"]) * 0.5
    return True


def apply_height_test_meta(dest: Path, cfg: JsonDict) -> None:
    """Spawn point and engine ceiling from DEST/Data/tiles/height_test.json."""
    meta_path = dest / "Data" / "tiles" / "height_test.json"
    if not meta_path.is_file():
        return
    # Same untrusted-input contract as the manifest above: the fixture is
    # written by a test run, so a truncated or non-object file must name
    # itself instead of raising a bare traceback, and the numeric members go
    # through the finite-float guard (1e999 parses to inf and would otherwise
    # reach the mod as an infinite spawn longitude).
    meta = _read_json_object(meta_path, "height_test.json")
    if meta.get("summit_lon") is not None:
        cfg["SpawnLongitude"] = _as_finite_float(meta["summit_lon"], "summit_lon")
        cfg["SpawnLatitude"] = _as_finite_float(meta["summit_lat"], "summit_lat")
        cfg["DefaultSpawnLon"] = cfg["SpawnLongitude"]
        cfg["DefaultSpawnLat"] = cfg["SpawnLatitude"]
    # Staged maps may set engine_max_game_y; Everest-scale fixtures historically
    # wrote 11000. The product ceiling is 29000 now, so a fixture value must only
    # RAISE the configured ceiling (monotonic), never downgrade it: the config
    # knob from the caller (e.g. scripts write EngineMaxGameY=29000) wins over
    # a stale fixture hint.
    engine_max = int(_as_finite_float(meta.get("engine_max_game_y") or 0, "engine_max_game_y"))
    if engine_max > 500 and engine_max > int(cfg.get("EngineMaxGameY") or 0):
        cfg["EngineMaxGameY"] = engine_max


def build_config(root: Path, fresh: bool, template: Path | None = None) -> JsonDict:
    if fresh:
        return {}
    if template is not None:
        if not template.is_file():
            raise SystemExit(f"ERROR: no config template at {template}")
        return _read_json_object(template, "config template")
    for name in ("realearth.mp.json", "realearth.json"):
        candidate = root / "Config" / name
        if candidate.is_file():
            return _read_json_object(candidate, f"config template {name}")
    return {}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="realearth.mod_config",
        description=__doc__.strip(),
        epilog=_EPILOG,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--version", action="version", version=f"%(prog)s {__version__}")
    p_write = parser.add_subparsers(dest="command", required=True).add_parser(
        "write",
        help="write DEST/Config/realearth.json",
        description=(
            "Load the repo config template, apply KEY=VALUE overrides, then write "
            "DEST/Config/realearth.json. KEY=VALUE sets unconditionally; KEY?=VALUE "
            "only fills a key the templates did not provide."
        ),
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    p_write.add_argument("dest", type=Path, help="installed mod directory", metavar="DEST")
    p_write.add_argument(
        "root", type=Path, help="repository root holding Config/ templates", metavar="ROOT"
    )
    p_write.add_argument("overrides", nargs="*", metavar="KEY[?]=VALUE")
    p_write.add_argument(
        "--fresh",
        action="store_true",
        help="ignore repo templates and start from an empty config",
    )
    p_write.add_argument(
        "--sync-manifest",
        action="store_true",
        help="override world dimensions from DEST/Data/tiles/earth.manifest.json",
    )
    p_write.add_argument(
        "--sync-bbox",
        action="store_true",
        help="with --sync-manifest, also copy the manifest bbox into Bbox* keys",
    )
    p_write.add_argument(
        "--spawn-from-bbox",
        action="store_true",
        help="with --sync-bbox, default the spawn point to the bbox centre",
    )
    p_write.add_argument(
        "--max-window",
        type=int,
        default=None,
        help=f"cap LocalWindowSize when syncing (install default {DEFAULT_LOCAL_WINDOW_SIZE})",
    )
    p_write.add_argument(
        "--template",
        type=Path,
        default=None,
        help="read this config file instead of scanning ROOT/Config for a template",
    )
    p_write.add_argument(
        "--height-test-meta",
        action="store_true",
        help="apply spawn point and engine ceiling from DEST/Data/tiles/height_test.json",
    )
    # KEY=VALUE tokens are positional and the scripts pass them after the flags
    # (write DEST ROOT --template T KEY=VALUE ...). CPython 3.12.3 and older only
    # match a nargs="*" positional against the tokens that precede the first
    # option, so those pairs came back as unrecognized arguments and the writer
    # exited 2 before touching the config. Collect the leftovers instead: the
    # documented contract is order-independent. A leftover that starts with "-"
    # is still a usage error, so a misspelled flag keeps the exit-2 contract.
    args, extra = parser.parse_known_args(argv)
    unknown_flags = [token for token in extra if token.startswith("-")]
    if unknown_flags:
        parser.error(f"unrecognized arguments: {' '.join(unknown_flags)}")
    args.overrides.extend(extra)

    # The install scripts call this as a subprocess and only see the exit code
    # plus stderr, so a ValueError from a bad manifest or fixture must arrive as
    # one ERROR line naming the file, not a traceback full of interpreter paths.
    try:
        cfg = build_config(args.root, args.fresh, args.template)
        for pair in args.overrides:
            apply_override(cfg, pair)
        if args.sync_manifest:
            synced = sync_manifest_dimensions(
                args.dest,
                cfg,
                include_bbox=args.sync_bbox,
                max_window=args.max_window,
                spawn_from_bbox=args.spawn_from_bbox,
            )
            if not synced:
                # stderr, so a script reading the `config ->` line off stdout is not
                # handed a status line ahead of it.
                print(
                    f"note: no manifest at {args.dest / 'Data' / 'tiles' / 'earth.manifest.json'}",
                    file=sys.stderr,
                )
        if args.height_test_meta:
            apply_height_test_meta(args.dest, cfg)
    except ValueError as exc:
        raise SystemExit(f"ERROR: {exc}") from exc
    reject_unknown_keys(cfg, known_config_keys(args.root))

    out_path = args.dest / "Config" / "realearth.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
    summary = " ".join(
        f"{key}={cfg[key]}"
        for key in ("WorldWidth", "WorldHeight", "TileSize", "LocalWindowSize")
        if key in cfg
    )
    print(f"config -> {out_path}  {summary}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
