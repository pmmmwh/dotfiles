#!/usr/bin/env -S zsh -f

# Installs the skills in skills.toml and links them into every harness and profile in the registry.
# [base] is installed into the shared ~/.agents/skills store, which most coding agents read for every profile.
# Claude does not read the store, so each Claude profile gets links to it.
# A profile's own section is installed into that profile's Claude directory,
# and linked into the other harnesses' directories for the same profile,
# so it never shows up in another profile.
# A skill inside a mise tool is linked into the store from the tool's install, so it follows the tool.
# skills.local.toml, which is not tracked, takes the same layout,
# plus [linked.<profile>] tables for skills that already exist on this machine.
#   --dry-run  print what would run
#   --prune    also unlink skills a profile no longer lists

() {
  local SCRIPT_DIR=$(cd $(dirname "${(%):-%x}") && pwd -P)
  local store=$HOME/.agents/skills
  local dry_run=0 prune=0

  local arg
  for arg; do
    case $arg in
    --dry-run) dry_run=1 ;;
    --prune) prune=1 ;;
    *)
      print -u2 "Unknown option: $arg"; exit 2
      ;;
    esac
  done

  local tool
  for tool in yq jq npx; do
    command -v $tool >/dev/null || {
      print -u2 "$tool is required"; exit 1
    }
  done

  local registry=$($SCRIPT_DIR/resolve.zsh) || exit 1
  local manifest=$(yq -p toml -o json '.' $SCRIPT_DIR/skills.toml)
  if [[ -f $SCRIPT_DIR/skills.local.toml ]]; then
    manifest=$(jq -s '.[0] * .[1]' <(print -r -- $manifest) <(yq -p toml -o json '.' $SCRIPT_DIR/skills.local.toml)) || exit 1
  fi

  local source line name command pattern harness profile dir claude_dir claude_skills subdir entry dest root under
  local -a skills base_names local_names tool_names binary_names own hits wanted roots
  local install
  local -A linked

  run() {
    if (( dry_run )); then
      print -r -- "$*"
    else
      "$@" </dev/null || {
        print -u2 "failed: $*"; exit 1
      }
    fi
  }

  # A real directory is only replaced when asked to, because the skills CLI may have copied it there
  link() {
    local target=$1 dest=$2 replace=${3-}
    [[ -L $dest && $(readlink $dest) == $target ]] && return
    if [[ -L $dest ]]; then
      run rm -- $dest
    elif [[ -e $dest ]]; then
      [[ -n $replace ]] || {
        print -u2 "skipped: $dest is not a link"; return
      }
      run rm -rf -- $dest
    fi
    run mkdir -p ${dest:h}
    run ln -s $target $dest
  }

  # Only links that point under one of $roots are touched
  prune_links() {
    for entry in $1/*(N@); do
      dest=$(readlink $entry)
      under=0
      for root in $roots; do [[ $dest == $root/* ]] && under=1; done
      (( under )) || continue
      (( ${wanted[(Ie)${entry:t}]} )) && continue
      if (( prune )); then
        run rm -- $entry
        (( dry_run )) || print -r -- "unlinked ${entry:t}"
      else
        print -r -- "not listed: ${entry:t} (--prune to unlink)"
      fi
    done
  }

  print -r -- "==> shared store ($store)"
  while IFS=$'\t' read -r source line; do
    skills=(${=line})
    base_names+=($skills)
    run npx -y skills add $source -g -a universal -y -s $skills
  done < <(jq -r '.base // {} | to_entries[] | [.key, (.value | join(" "))] | @tsv' <<<$manifest)

  for source in $SCRIPT_DIR/skills/*(N/); do
    local_names+=(${source:t})
    link $source $store/${source:t}
  done
  # mise keeps a latest link next to the versions, which survives an upgrade
  for tool in ${(f)"$(jq -r '.tool // {} | keys[]' <<<$manifest)"}; do
    install=$(mise where $tool 2>/dev/null)
    if [[ -z $install ]]; then
      print -u2 "$tool is not installed, so its skills are not linked"
      continue
    fi
    while IFS=$'\t' read -r name pattern; do
      tool_names+=($name)
      link ${install:h}/latest/$pattern $store/$name
    done < <(jq -r --arg t $tool '.tool[$t] | to_entries[] | [.key, .value] | @tsv' <<<$manifest)
  done
  binary_names=(${(f)"$(jq -r '.binary // {} | keys[]' <<<$manifest)"})

  claude_skills=$(jq -r '.harnesses.claude.skills' <<<$registry)
  for profile in ${(f)"$(jq -r '.profiles[]' <<<$registry)"}; do
    claude_dir=$(jq -r --arg p $profile '.harnesses.claude.profiles[$p].dir' <<<$registry)
    print -r -- "==> $profile ($claude_dir)"
    own=()
    linked=()

    while IFS=$'\t' read -r source line; do
      skills=(${=line})
      own+=($skills)
      run env CLAUDE_CONFIG_DIR=$claude_dir npx -y skills add $source -g -a claude-code -y -s $skills
    done < <(jq -r --arg p $profile '.[$p] // {} | to_entries[] | [.key, (.value | join(" "))] | @tsv' <<<$manifest)

    while IFS=$'\t' read -r name command; do
      run env CLAUDE_CONFIG_DIR=$claude_dir ${(z)command}
    done < <(jq -r '.binary // {} | to_entries[] | [.key, .value] | @tsv' <<<$manifest)

    while IFS=$'\t' read -r name pattern; do
      pattern=${pattern/#\~/$HOME}
      hits=(${~pattern}(N/))
      if (( $#hits )); then
        linked[$name]=$hits[1]
      else
        print -u2 "no directory matches $pattern, so $name is not linked"
      fi
    done < <(jq -r --arg p $profile '.linked[$p] // {} | to_entries[] | [.key, .value] | @tsv' <<<$manifest)

    for name in $base_names $local_names $tool_names; do
      (( dry_run )) || [[ -e $store/$name ]] || {
        print -u2 "not in the store: $name"; continue
      }
      link $store/$name $claude_dir/$claude_skills/$name replace
    done
    # The binaries' own installers may already have put a copy here
    for name in $binary_names; do
      [[ -e $claude_dir/$claude_skills/$name || -L $claude_dir/$claude_skills/$name ]] && continue
      (( dry_run )) || [[ -e $store/$name ]] || continue
      link $store/$name $claude_dir/$claude_skills/$name
    done
    wanted=($base_names $local_names $tool_names $binary_names $own)
    roots=($store)
    prune_links $claude_dir/$claude_skills

    for harness in ${(f)"$(jq -r '.harnesses | to_entries[] | select(.value.shared_skills) | .key' <<<$registry)"}; do
      dir=$(jq -r --arg h $harness --arg p $profile '.harnesses[$h].profiles[$p].dir' <<<$registry)
      subdir=$(jq -r --arg h $harness '.harnesses[$h].skills' <<<$registry)
      print -r -- "    $harness ($dir/$subdir)"
      for name in $own; do
        link $claude_dir/$claude_skills/$name $dir/$subdir/$name
      done
      for name in ${(k)linked}; do
        link $linked[$name] $dir/$subdir/$name
      done
      wanted=($own ${(k)linked})
      roots=($HOME/.claude)
      prune_links $dir/$subdir
    done
  done
} "$@"
