#!/usr/bin/env -S zsh -f

# Merges the tracked settings into every harness and profile in the registry that declares a settings file.
# agents/<harness>/settings.json applies to every profile, and agents/<harness>/<profile>.json to the profile of that name.
# Only the keys in a source are managed, and objects are merged key by key, so what an agent writes itself stays local.
# agents/<harness>/extensions is linked into each profile's extensions directory.
#   --dry-run  print what would change

() {
  local SCRIPT_DIR=$(cd $(dirname "${(%):-%x}") && pwd -P)
  local dry_run=0

  local arg
  for arg; do
    case $arg in
    --dry-run) dry_run=1 ;;
    *)
      print -u2 "Unknown option: $arg"; exit 2
      ;;
    esac
  done

  command -v jq >/dev/null || {
    print -u2 "jq is required"; exit 1
  }

  local registry=$($SCRIPT_DIR/resolve.zsh) || exit 1

  # Links only point into the source, and a file or link that something else wrote is left alone
  link() {
    local source=$1 dest=$2
    if [[ -L $dest ]]; then
      [[ ${dest:A} == ${source:A} ]] && return
      print -u2 "skipped: $dest is a link to somewhere else"
      return
    elif [[ -e $dest ]]; then
      print -u2 "skipped: $dest is not a link"
      return
    fi
    print -r -- "link $dest"
    (( dry_run )) && return
    mkdir -p ${dest:h} && ln -s $source $dest
  }

  merge_settings() {
    local file=$1; shift
    local -a sources=($@)
    local current='{}'
    if [[ -s $file ]]; then
      current=$(jq -c . $file 2>/dev/null) || {
        print -u2 "skipped: $file is not valid JSON"; return
      }
    fi
    local next=$(jq -c -s 'reduce .[] as $source ({}; . * $source)' <(print -r -- $current) $sources) || return
    if [[ $(jq -S . <<<$current) == $(jq -S . <<<$next) ]]; then
      print -r -- "unchanged $file"
      return
    fi
    print -r -- "merge $file: $(jq -r -n --argjson a $current --argjson b $next '[$b | keys[] | select($a[.] != $b[.])] | join(", ")')"
    (( dry_run )) && return
    mkdir -p ${file:h}
    print -r -- $next | jq . >$file.tmp && mv $file.tmp $file
  }

  local entry harness profile dir settings extensions link_path
  local -a sources wanted
  for entry in $(jq -r '.harnesses | to_entries[] | select(.value.settings or .value.extensions) | .key as $h | .value.profiles | keys[] | "\($h):\(.)"' <<<$registry); do
    harness=${entry%%:*} profile=${entry#*:}
    dir=$(jq -r --arg h $harness --arg p $profile '.harnesses[$h].profiles[$p].dir' <<<$registry)
    settings=$(jq -r --arg h $harness '.harnesses[$h].settings // empty' <<<$registry)
    extensions=$(jq -r --arg h $harness '.harnesses[$h].extensions // empty' <<<$registry)

    print -r -- "==> $entry ($dir)"
    if [[ -n $settings ]]; then
      sources=($SCRIPT_DIR/$harness/settings.json(N) $SCRIPT_DIR/$harness/$profile.json(N))
      (( $#sources )) && merge_settings $dir/$settings $sources
    fi

    if [[ -n $extensions && -d $SCRIPT_DIR/$harness/extensions ]]; then
      wanted=()
      for source in $SCRIPT_DIR/$harness/extensions/*(N); do
        wanted+=(${source:t})
        link $source $dir/$extensions/${source:t}
      done
      # Only links into the source are removed
      for link_path in $dir/$extensions/*(N@); do
        [[ $(readlink $link_path) == */agents/$harness/extensions/* ]] || continue
        (( ${wanted[(Ie)${link_path:t}]} )) && continue
        print -r -- "unlink $link_path"
        (( dry_run )) || rm -- $link_path
      done
    fi
  done
} "$@"
