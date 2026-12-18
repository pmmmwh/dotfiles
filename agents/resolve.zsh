#!/usr/bin/env -S zsh -f

# Prints agents/profiles.toml as JSON with every harness's profiles resolved to absolute paths.
#   resolve.zsh [PRIMARY]   PRIMARY defaults to $AGENT_PRIMARY, then the agent_profile var
# Everything that needs to know where a profile lives (the launcher, the shell functions and the deploy scripts) reads this,
# so the profile layout is decided in one place.

() {
  local SCRIPT_DIR=$(cd $(dirname "${(%):-%x}") && pwd)
  local primary=${1:-$AGENT_PRIMARY}
  [[ -n $primary ]] || primary=$(mise vars agent_profile 2>/dev/null | awk '{print $1}')
  [[ -n $primary ]] || {
    print -u2 "resolve.zsh: no primary profile (pass one, set AGENT_PRIMARY or set the agent_profile var)"; exit 2
  }

  local -a yq=(yq)
  command -v yq >/dev/null || yq=(mise x yq -- yq)
  command -v jq >/dev/null || {
    print -u2 "jq is required"; exit 1
  }

  $yq -p toml -o json '.' $SCRIPT_DIR/profiles.toml | jq --arg primary $primary --arg home $HOME '
    def expand: sub("^~"; $home);
    . as $all
    | .profiles as $names
    | if ($names | index($primary)) then . else error("primary profile \($primary) is not in profiles: \($names | join(", "))") end
    | {
        primary: $primary,
        profiles: $names,
        harnesses: (
          del(.profiles) | map_values(
            . as $h
            | del(.dir, .profile_dir, .mcp, .primary_mcp, .profile_flags, .extra_env)
            + {profiles: ($names | map(
                . as $name
                | ($name == $primary) as $is_primary
                | (if $is_primary then $h.dir else ($h.profile_dir | sub("\\{name\\}"; $name)) end | expand) as $dir
                | (if $is_primary then ($h.primary_mcp // $h.mcp) else $h.mcp end) as $mcp
                | {key: $name, value: ({
                    dir: $dir,
                    primary: $is_primary,
                    mcp: (if $mcp == null then null elif ($mcp | startswith("~") or startswith("/")) then ($mcp | expand) else "\($dir)/\($mcp)" end),
                    flags: (if $is_primary then null else $h.profile_flags end),
                    env: (if $is_primary or ($h.extra_env | not) then null
                          else ($h.extra_env | map_values($all[.].profile_dir | sub("\\{name\\}"; $name) | expand)) end)
                  } | with_entries(select(.value != null)))}
              ) | from_entries)}
          )
        )
      }'
} "$@"
