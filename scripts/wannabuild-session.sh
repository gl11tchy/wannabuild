#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage:
  scripts/wannabuild-session.sh <command> <project_root> [args]

Commands:
  init <project_root>
  set-stage <project_root> <stage> <status>
  set-control-mode <project_root> <guided|autonomous>
  show <project_root>
  assert-stage <project_root> <stage>
  assert-workflow-active <project_root>
  assert-discovery-ready <project_root>
  assert-plan-ready <project_root>
  assert-acquisition-attempted <project_root>
  resolve-config <project_root> [agent ...]

Stages:
  discover
  research
  plan
  implement
  review
  qa
  summary
USAGE
}

if [[ $# -lt 2 ]]; then
  usage >&2
  exit 1
fi

command="$1"
project_root="$(cd "$2" && pwd)"
state_file="$project_root/.wannabuild/state.json"
repo_root="$(cd "$(dirname "$0")/.." && pwd)"

runtime_command() {
  local runtime_subcommand="$1"
  local runtime_bin
  if [[ -n "${WB_RUNTIME_BIN:-}" ]]; then
    if [[ ! -x "$WB_RUNTIME_BIN" ]]; then
      echo "Runtime unavailable: WB_RUNTIME_BIN is not executable: $WB_RUNTIME_BIN" >&2
      return 127
    fi
    run_runtime_command "$WB_RUNTIME_BIN" "$runtime_subcommand"
    return $?
  fi

  if [[ -x "$repo_root/target/debug/wb-runtime" ]]; then
    run_runtime_command "$repo_root/target/debug/wb-runtime" "$runtime_subcommand"
    return $?
  fi

  if [[ -x "$repo_root/target/debug/wb-runtime.exe" ]]; then
    run_runtime_command "$repo_root/target/debug/wb-runtime.exe" "$runtime_subcommand"
    return $?
  fi

  if command -v cargo >/dev/null 2>&1 && [[ -f "$repo_root/Cargo.toml" ]]; then
    run_runtime_command cargo run --quiet --manifest-path "$repo_root/Cargo.toml" --bin wb-runtime -- "$runtime_subcommand"
    return $?
  fi

  if runtime_bin="$(command -v wb-runtime 2>/dev/null)"; then
    run_runtime_command "$runtime_bin" "$runtime_subcommand"
    return $?
  fi

  if runtime_bin="$(codex_runtime_bin)"; then
    run_runtime_command "$runtime_bin" "$runtime_subcommand"
    return $?
  fi

  echo "Runtime unavailable: wb-runtime is required to run $runtime_subcommand." >&2
  echo "Install wb-runtime, build $repo_root/target/debug/wb-runtime, or run with cargo available." >&2
  return 127
}

codex_runtime_bin() {
  local codex_bin=""
  if [[ -n "${CODEX_HOME:-}" ]]; then
    codex_bin="$CODEX_HOME/bin"
  elif [[ -n "${HOME:-}" ]]; then
    codex_bin="$HOME/.codex/bin"
  fi

  if [[ -n "$codex_bin" && -x "$codex_bin/wb-runtime" ]]; then
    printf '%s\n' "$codex_bin/wb-runtime"
  elif [[ -n "$codex_bin" && -x "$codex_bin/wb-runtime.exe" ]]; then
    printf '%s\n' "$codex_bin/wb-runtime.exe"
  else
    return 1
  fi
}

run_runtime_command() {
  local output status
  set +e
  output="$("$@" --project "$project_root" 2>&1)"
  status=$?
  set -e
  if [[ $status -eq 0 ]]; then
    printf '%s\n' "$output"
  else
    printf '%s\n' "$output" >&2
  fi
  return "$status"
}

if [[ "$command" == "init" || "$command" == "assert-plan-ready" || "$command" == "assert-workflow-active" || "$command" == "assert-discovery-ready" || "$command" == "assert-acquisition-attempted" ]]; then
  runtime_status=0
  runtime_command "$command" || runtime_status=$?
  if [[ $runtime_status -eq 0 ]]; then
    exit 0
  fi
  exit "$runtime_status"
fi

python3 - "$command" "$project_root" "$state_file" "${@:3}" <<'PY'
import json
import os
import re
import shutil
from pathlib import Path
import sys
from datetime import datetime, timezone

command, project_root, state_file, *command_args = sys.argv[1:]
arg1 = command_args[0] if len(command_args) > 0 else ""
arg2 = command_args[1] if len(command_args) > 1 else ""
stages = {
    "discover",
    "research",
    "plan",
    "implement",
    "review",
    "qa",
    "summary",
}

def now():
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")

state_path = Path(state_file)
project_name = Path(project_root).name

def load_state():
    if not state_path.exists():
        return None
    return json.loads(state_path.read_text(encoding="utf-8"))

def write_state(state):
    state_path.parent.mkdir(parents=True, exist_ok=True)
    state_path.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")

def load_optional_config(path, label):
    config_path = Path(path)
    if not config_path.is_file():
        return {}
    try:
        data = json.loads(config_path.read_text(encoding="utf-8"))
    except Exception as exc:
        print(f"WARNING: ignoring {label} config {config_path}: {exc}", file=sys.stderr)
        return {}
    if not isinstance(data, dict):
        print(f"WARNING: ignoring {label} config {config_path}: expected JSON object", file=sys.stderr)
        return {}
    return data

def override_items(config, key):
    value = config.get(key)
    if isinstance(value, dict):
        return value
    return {}

TIER_NAMES = {"lightweight", "standard", "strong"}
AGENT_NAME_RE = re.compile(r"^wb-[a-z][a-z-]*$")

def valid_override_name(key, name):
    if key == "tier_overrides":
        return name in TIER_NAMES
    return AGENT_NAME_RE.match(name) is not None

def merged_overrides(global_config, project_config, key):
    merged = {}
    sources = {}
    for label, config in (("global", global_config), ("project", project_config)):
        for name, binding in override_items(config, key).items():
            if not valid_override_name(key, name):
                print(
                    f"WARNING: ignoring unknown {key} key {name!r} in {label} config",
                    file=sys.stderr,
                )
                continue
            merged[name] = binding
            sources[name] = label
    return merged, sources

def valid_binding(binding):
    if isinstance(binding, str) and binding:
        return True
    return isinstance(binding, dict) and set(binding.keys()) == {"executor"} and binding.get("executor") == "codex"

def resolve_binding(scope, name, binding, executors, fallbacks):
    if not valid_binding(binding):
        print(
            f"WARNING: invalid binding for {name}; falls back to adapter default",
            file=sys.stderr,
        )
        fallbacks.append({
            "scope": scope,
            "name": name,
            "executor": None,
            "reason": "invalid binding shape",
        })
        return {"fallback": "default"}
    if isinstance(binding, dict) and binding.get("executor") == "codex":
        reachable = shutil.which("codex") is not None
        executors["codex"] = {"reachable": reachable}
        if not reachable:
            print(
                f"WARNING: executor 'codex' not found on PATH; {name} falls back to adapter default",
                file=sys.stderr,
            )
            fallbacks.append({
                "scope": scope,
                "name": name,
                "executor": "codex",
                "reason": "executor not found on PATH",
            })
            return {"fallback": "default"}
    return binding

IMPLEMENTATION_DRIVERS = {"native", "codex-work-loop"}

def resolve_scalar_setting(global_config, project_config, key, default):
    """Resolve a scalar config key: project overrides global; absent means default."""
    if key in project_config:
        return project_config[key], "project"
    if key in global_config:
        return global_config[key], "global"
    return default, "default"

def resolve_implementation_driver(global_config, project_config, fallbacks):
    raw, source = resolve_scalar_setting(
        global_config, project_config, "implementation_driver", "native"
    )
    # Always emit an explicit effective value. Absent config → native / source default.
    # Type-check first: non-strings (arrays/objects from malformed JSON) are unhashable
    # and would raise TypeError on set membership.
    if not isinstance(raw, str) or raw not in IMPLEMENTATION_DRIVERS:
        print(
            f"WARNING: invalid implementation_driver {raw!r}; falls back to native",
            file=sys.stderr,
        )
        fallbacks.append({
            "scope": "implementation_driver",
            "name": "implementation_driver",
            "executor": None,
            "reason": f"invalid value: {raw!r}",
        })
        return {
            "value": "native",
            "source": source if source != "default" else "default",
            "requested": raw,
        }
    # Prevent recursive external-driver invocation (set while a driver session is active).
    active = os.environ.get("WB_IMPLEMENTATION_DRIVER_ACTIVE", "").strip()
    if raw == "codex-work-loop" and active == "codex-work-loop":
        print(
            "WARNING: recursive codex-work-loop invocation blocked; falls back to native",
            file=sys.stderr,
        )
        fallbacks.append({
            "scope": "implementation_driver",
            "name": "implementation_driver",
            "executor": None,
            "reason": "recursive codex-work-loop invocation",
        })
        return {
            "value": "native",
            "source": source,
            "requested": raw,
        }
    result = {"value": raw, "source": source}
    return result

def resolve_config():
    global_path = os.environ.get("WB_GLOBAL_CONFIG")
    if not global_path:
        global_path = str(Path.home() / ".wannabuild" / "config.json")
    project_path = str(Path(project_root) / ".wannabuild" / "config.json")
    global_config = load_optional_config(global_path, "global")
    project_config = load_optional_config(project_path, "project")
    tier_overrides, tier_sources = merged_overrides(global_config, project_config, "tier_overrides")
    agent_overrides, agent_sources = merged_overrides(global_config, project_config, "agent_overrides")
    agent_filter = set(command_args)
    tiers = {}
    agents = {}
    executors = {}
    fallbacks = []
    for name in sorted(tier_overrides):
        tiers[name] = {
            "binding": resolve_binding("tier", name, tier_overrides[name], executors, fallbacks),
            "source": tier_sources[name],
        }
    for name in sorted(agent_overrides):
        if agent_filter and name not in agent_filter:
            continue
        agents[name] = {
            "binding": resolve_binding("agent", name, agent_overrides[name], executors, fallbacks),
            "source": agent_sources[name],
        }
    implementation_driver = resolve_implementation_driver(
        global_config, project_config, fallbacks
    )
    print(json.dumps({
        "tiers": tiers,
        "agents": agents,
        "executors": executors,
        "fallbacks": fallbacks,
        "implementation_driver": implementation_driver,
    }, indent=2))

if command == "init":
    ts = now()
    state = {
        "project": project_name,
        "mode": "standard",
        "current_phase": "requirements",
        "phase_status": "pending",
        "public_stage": "discover",
        "control_mode": "guided",
        "workflow_status": "in_progress",
        "started_at": ts,
        "updated_at": ts,
        "artifacts": {},
        "phase_history": [],
        "public_stage_history": [
            {"stage": "discover", "status": "in_progress", "timestamp": ts}
        ],
    }
    write_state(state)
    print(f"Initialized WannaBuild session at {state_path}")
elif command == "set-stage":
    stage = arg1
    status = arg2 or "in_progress"
    if stage not in stages:
        raise SystemExit(f"Unknown stage: {stage}")
    state = load_state()
    if state is None:
        raise SystemExit("state.json not found; run init first")
    ts = now()
    state["public_stage"] = stage
    state["workflow_status"] = status
    state["updated_at"] = ts
    history = state.setdefault("public_stage_history", [])
    history.append({"stage": stage, "status": status, "timestamp": ts})
    write_state(state)
    print(f"Set public stage to {stage} ({status})")
elif command == "set-control-mode":
    mode = arg1
    if mode not in {"guided", "autonomous"}:
        raise SystemExit(f"Unknown control mode: {mode}")
    state = load_state()
    if state is None:
        raise SystemExit("state.json not found; run init first")
    ts = now()
    state["control_mode"] = mode
    state["updated_at"] = ts
    write_state(state)
    print(f"Set control mode to {mode}")
elif command == "show":
    state = load_state()
    if state is None:
        raise SystemExit("state.json not found")
    print(json.dumps(state, indent=2))
elif command == "assert-stage":
    expected = arg1
    state = load_state()
    if state is None:
        raise SystemExit("state.json not found")
    actual = state.get("public_stage")
    if actual != expected:
        raise SystemExit(f"Expected stage {expected!r}, got {actual!r}")
    print(f"Stage OK: {actual}")
elif command == "resolve-config":
    resolve_config()
else:
    raise SystemExit(f"Unknown command: {command}")
PY
