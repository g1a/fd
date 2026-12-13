#!/bin/bash

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

# Update our PATH if fd isn't already in the PATH (idempotent add)
[ "$PATH" == "${PATH/fd/}" ] && export PATH="$PATH:$SCRIPT_DIR"

# Use 'title' function to change the name of your Terminal window.
# Make them easier to find in the window list.
function title {
  title="$1"
  if [ -z "$title" ]
  then
    title="$(basename "$(pwd)")"
  fi
  _title "$title"

  termwindow="$HOME/.termwindow/$(tty)"
  mkdir -p "$termwindow"
  echo $title > "$termwindow/title"
  cwd="$(pwd)"
  echo $cwd > "$termwindow/cwd"
  last="n/a"
  if [ -f "$termwindow/stack" ]
  then
    last="$(tail -n 1 $termwindow/stack)"
  fi
  if [ "$cwd" != "$last" ]
  then
    echo $cwd >> $termwindow/stack
  fi
}

function _title {
  printf "\033];$1\007"
}

# Go back to the directory where the 'title' was last run
function restoredir {
  termwindow="$HOME/.termwindow/$(tty)"
  if [ -f "$termwindow/cwd" ]
  then
    cwd="$(cat $termwindow/cwd)"
    title="$(cat $termwindow/title)"
    _title "$title"
    cd "$cwd"
  fi
}

# When this function first loads, restore the
# title and cwd previously saved with this tty.
if [[ -z "$FDRESTORED" ]] ; then
  restoredir
  export FDRESTORED=1
fi

# Pop off the current 'title' directory and then go
# back to the last 'title' directory we were at before.
# If the cwd has moved away from the current directory,
# then this function will just return us to there.
function pd {
  termwindow="$HOME/.termwindow/$(tty)"
  if [ -f "$termwindow/stack" ]
  then
    cur="$(tail -n 1 $termwindow/stack)"
    last="$(tail -n 2 $termwindow/stack | head -n 1)"
  fi
  if [ "$(pwd)" != "$cur" ]
  then
    cd "$cur"
    _title "$(basename $cur)"
  else
    if [ -n "$last" ]
    then
      cd "$last"
      _title "$(basename $last)"
      echo "$cur" > $termwindow/newstack
      cat $termwindow/stack | sed '$d' >> $termwindow/newstack
      mv -f $termwindow/newstack $termwindow/stack
    fi
  fi
}

# Like pd, but goes in the reverse direction
function rd {
  termwindow="$HOME/.termwindow/$(tty)"
  if [ -f "$termwindow/stack" ]
  then
    dir="$(head -n 1 $termwindow/stack)"
  fi
  if [ -n "$dir" ]
  then
    cd "$dir"
    sed $INPLACE -e '1d' $termwindow/stack
    title
  fi
}

# 'bd' from https://github.com/vigneshwaranr/bd - thanks!
# (simplified to just do -s behavior if full match not found)
function bd() {
  if [ $# -eq 0 ]
  then
    echo "Usage: bd <name of some parent folder>" >&2
  else
    OLDPWD=`pwd`

    NEWPWD=`echo $OLDPWD | sed 's|\(.*/'$1'/\).*|\1|'`
    index=`echo $NEWPWD | awk '{ print index($1,"/'$1'/"); }'`
    if [ $index -eq 0 ]
    then
      NEWPWD=`echo $OLDPWD | sed 's|\(.*/'$1'[^/]*/\).*|\1|'`
      index=`echo $NEWPWD | awk '{ print index($1,"/'$1'"); }'`
    fi

    if [ $index -eq 0 ]
    then
      echo "No such occurrence."
    fi

    echo $NEWPWD
    cd "$NEWPWD"
  fi
}

# Utility function: find a directory in the FDPATH
function _find_dir {
	s="$1"
	for d in $(echo $FDPATH | tr ':' ' ')
	do
		if [ "${d:0:1}" != "/" ]
		then
			d="$HOME/$d"
		fi
		if [ -d "$d/$s" ]
		then
			echo "$d/$s"
			break
		fi
	done
}

# Find a directory with a specified name in one of
# our search locations
function fd {
  d="$(_find_dir $1)"
  if [[ -z "$d" ]] ; then
    echo "$1: not found" >&2
    return 1
  fi
  cd "$d"
  title
}

# Print all of the projects in the $FD_PATH
function fd-all {
  local short=0
  if [ "$1" = "-s" ]; then
    short=1
    shift
  fi
  for d in $(echo $FDPATH | tr ':' ' '); do
    if [ "${d:0:1}" != "/" ]; then
      d="$HOME/$d"
    fi
    for repo in "$d"/*/.git; do
      [ -d "$repo" ] || continue
      parent="$(dirname "$repo")"
      if [ $short -eq 1 ]; then
        echo "$(basename "$parent")"
      else
        echo "${parent/#$HOME/~}"
      fi
    done
  done
}

# Rebuild the fd cache, used only in autocomplete
function fd-cache-rebuild {
  source "$HOME/.config/fd/fd-path"
  mkdir -p "$HOME/.config/fd/cache"
  # Use fd-all to list project names (short names) and write to cache file
  fd-all -s > "$HOME/.config/fd/cache/projects"
}

alias fdcr=fd-cache-rebuild

# Add the current git project's parent directory to the fd search path
function fd-add {
  local toplevel
  toplevel="$(git rev-parse --show-toplevel 2>/dev/null)"
  if [ -z "$toplevel" ]; then
    echo "Not in a git repository." >&2
    return 1
  fi

  local parent="${toplevel%/*}"
  local relative="${parent#$HOME/}"
  local entry="\"${relative}:\"\\"

  if grep -qF "\"${relative}:\"" "$HOME/.config/fd/fd-path"; then
    echo "$(basename "$toplevel") is already in the fd search path"
    return 0
  fi

  # Insert before the last line (which should always be ".")
  local fdpath="$HOME/.config/fd/fd-path"
  local lastline
  lastline="$(tail -n 1 "$fdpath")"
  sed -i '' -e '$ d' "$fdpath"
  echo "${entry}" >> "$fdpath"
  echo "${lastline}" >> "$fdpath"

  echo "Added ${relative} to the fd search path"
  fd-cache-rebuild
}

# Rebuild the cache every time we're reloaded
fd-cache-rebuild

# Find repositories in the fd path that have uncommitted changes
function uncommitted {
  local filter="$1"
  fd-all | while IFS= read -r repo; do
    if [ -n "$filter" ] && [[ "$repo" != *"/$filter/"* ]]; then
      continue
    fi
    (
      cd "${repo/#\~/$HOME}"
      diverged=$(git status | grep -E '(Your branch and.*have diverged|Your branch is ahead of)')
      noremote=""
      [ -z "$(git remote)" ] && noremote=1
      if [ -n "$(git status --porcelain)" ] || [ -n "$diverged" ] || [ -n "$noremote" ]; then
        echo
        echo "$(tput bold)$(tput setaf 1)=== $(pwd | sed -e "s#$HOME#~#") ===$(tput sgr0)"
        [ -n "$noremote" ] && echo "No remote defined."
        git status
      fi
    )
  done
}

alias uc=uncommitted

# Recursive helper for untracked; uses the _untracked_projects array set by the caller
function _untracked_walk {
  local dir="$1" sub p tracked
  for sub in "$dir"/*; do
    # Directories only (files are ignored); don't follow symlinks
    [ -d "$sub" ] && [ ! -L "$sub" ] || continue
    # Directories listed in ~/.untrackedignore are skipped, along with their children
    for p in "${_untracked_ignore[@]}"; do
      [ "$sub" = "$p" ] && continue 2
    done
    # Git working copies are skipped, along with their children
    [ -e "$sub/.git" ] && continue
    # A directory is tracked if some fd-all project lives beneath it
    tracked=0
    for p in "${_untracked_projects[@]}"; do
      if [[ "$p" == "$sub/"* ]]; then
        tracked=1
        break
      fi
    done
    if [ $tracked -eq 1 ]; then
      _untracked_walk "$sub"
    else
      # Leading ~ stays literal; the rest of the path is shell-escaped
      printf '~%q\n' "${sub#$HOME}"
    fi
  done
}

# Find directories under $HOME that are not git projects and do not lead to
# any project listed by fd-all. Directories listed in ~/.untrackedignore (one
# per line; ~/ or relative-to-$HOME paths; blank lines and # comments allowed)
# are skipped.
function untracked {
  local _untracked_projects=() _untracked_ignore=() loc
  while IFS= read -r loc; do
    _untracked_projects+=("${loc/#\~/$HOME}")
  done < <(fd-all)
  if [ -f "$HOME/.untrackedignore" ]; then
    while IFS= read -r loc || [ -n "$loc" ]; do
      loc="${loc%$'\r'}"
      # Trim surrounding whitespace
      loc="${loc#"${loc%%[![:space:]]*}"}"
      loc="${loc%"${loc##*[![:space:]]}"}"
      case "$loc" in
        ''|'#'*) continue ;;
        '~') loc="$HOME" ;;
        '~/'*) loc="$HOME/${loc#\~/}" ;;
        /*) ;;
        *) loc="$HOME/$loc" ;;
      esac
      # Ignore any trailing slashes
      while [ "${#loc}" -gt 1 ] && [ "${loc%/}" != "$loc" ]; do loc="${loc%/}"; done
      _untracked_ignore+=("$loc")
    done < "$HOME/.untrackedignore"
  fi
  _untracked_walk "$HOME"
}

# Succeeds if the project in the directory $1 has been emptied by
# rm-working-copy: it has no commits checked out, no local branches, and no
# tracked or untracked files.
function _fd_is_removed {
  ! git -C "$1" rev-parse -q --verify HEAD >/dev/null \
    && [ -z "$(git -C "$1" for-each-ref refs/heads)" ] \
    && [ -z "$(git -C "$1" status --porcelain)" ]
}

# Run 'git pull' on the default branch of every clean repository in the fd path.
# Repositories on other branches are switched to the default branch for the
# pull, and then switched back.  Repositories with uncommitted changes are
# skipped, and listed at the end.  Repositories with no remote are noted, and
# also listed at the end.
#
# Usage: pull-all [--restore] [filter]
#
# Projects emptied by rm-working-copy are silently skipped, unless --restore is
# given, in which case they are restored with restore-working-copy (and not
# pulled, as the restore leaves them up to date).
function pull-all {
  local restore=0
  if [ "$1" = "--restore" ]; then
    restore=1
    shift
  fi
  local filter="$1"
  local skipped=()
  local repo dir name current default
  while IFS= read -r repo; do
    if [ -n "$filter" ] && [[ "$repo" != *"/$filter/"* ]]; then
      continue
    fi
    dir="${repo/#\~/$HOME}"
    name="$(basename "$dir")"
    if [ -z "$(git -C "$dir" remote)" ]; then
      echo "$name: has no remote" >&2
      skipped+=("$name")
      continue
    fi
    if _fd_is_removed "$dir"; then
      if [ "$restore" = 1 ]; then
        echo "$(tput bold)=== $name (restoring) ===$(tput sgr0)"
        (cd "$dir" && restore-working-copy) || skipped+=("$name")
      fi
      continue
    fi
    current="$(git -C "$dir" symbolic-ref --short -q HEAD)"
    if [ -z "$current" ] || ! git -C "$dir" diff-index --quiet HEAD --; then
      skipped+=("$name")
      continue
    fi

    # Find the default branch: origin/HEAD if set, otherwise main or master
    default="$(git -C "$dir" symbolic-ref --short -q refs/remotes/origin/HEAD 2>/dev/null)"
    default="${default#origin/}"
    if [ -z "$default" ]; then
      for default in main master; do
        git -C "$dir" show-ref --verify --quiet "refs/heads/$default" && break
        default=""
      done
    fi
    if [ -z "$default" ]; then
      echo "$name: could not determine the default branch" >&2
      skipped+=("$name")
      continue
    fi

    echo "$(tput bold)=== $name ===$(tput sgr0)"
    if [ "$current" = "$default" ]; then
      git -C "$dir" pull
    elif git -C "$dir" checkout --quiet "$default"; then
      git -C "$dir" pull
      git -C "$dir" checkout --quiet "$current"
    else
      skipped+=("$name")
    fi
  done < <(fd-all)

  if [ ${#skipped[@]} -gt 0 ]; then
    echo
    echo "$(tput bold)$(tput setaf 1)The following projects could not be updated:$(tput sgr0)"
    printf '  %s\n' "${skipped[@]}"
  fi
}

# Print the sensitivity mark (sensitive or private) on the project in the
# directory $1, as set by fd-sensitivity. Prints nothing if there is no mark.
function _fd_sensitivity {
  local value
  value="$(git -C "$1" check-attr fd-sensitivity -- .gitattributes 2>/dev/null)" || return 0
  value="${value##*: }"
  case "$value" in
    sensitive|private) echo "$value" ;;
  esac
}

# Run rm-working-copy on every project in the fd path that is marked with
# fd-sensitivity at the given level (default: private). With 'sensitive',
# projects marked private are removed as well. Projects at other levels are
# ignored. Projects that match but have uncommitted changes, or that
# rm-working-copy declines to remove, are listed at the end.
#
# Usage: rm-all [private|sensitive]
function rm-all {
  local level="${1:-private}"
  case "$level" in
    private|sensitive) ;;
    *)
      echo "Usage: rm-all [private|sensitive]" >&2
      return 1
      ;;
  esac
  local skipped=()
  local repo dir name mark
  while IFS= read -r repo; do
    dir="${repo/#\~/$HOME}"
    name="$(basename "$dir")"
    mark="$(_fd_sensitivity "$dir")"
    if [ -z "$mark" ] || { [ "$level" = private ] && [ "$mark" != private ]; }; then
      continue
    fi
    if [ -n "$(git -C "$dir" status --porcelain)" ]; then
      skipped+=("$name")
      continue
    fi
    echo "$(tput bold)=== $name ($mark) ===$(tput sgr0)"
    (cd "$dir" && rm-working-copy) || skipped+=("$name")
  done < <(fd-all)

  if [ ${#skipped[@]} -gt 0 ]; then
    echo
    echo "$(tput bold)$(tput setaf 1)The following projects could not be removed:$(tput sgr0)"
    printf '  %s\n' "${skipped[@]}"
  fi
}

# Output a script that clones every project in the fd path.
#
# Usage: reclone-script [--private | --not-sensitive] [filter]
#
# By default, projects marked private by fd-sensitivity are left out. With
# --private they are included, and with --not-sensitive both private and
# sensitive projects are left out. A project emptied by rm-working-copy has no
# readable mark, and so is assumed to be private.
function reclone-script {
  local include=sensitive
  case "$1" in
    --private) include=private; shift ;;
    --not-sensitive) include=none; shift ;;
  esac
  local filter="$1"
  echo '# clone-project <name> <parent-dir> <url>'
  echo '# Clones <url> to <parent-dir>/<name>, unless <name> is already found by pfd or exists there.'
  echo 'clone-project() {'
  echo '  local name="$1" parent="$2" url="$3"'
  echo '  if pfd "$name" >/dev/null 2>&1 || [ -d "$parent/$name" ]; then'
  echo '    return 0'
  echo '  fi'
  echo '  mkdir -p "$parent" && git clone "$url" "$parent/$name"'
  echo '}'
  fd-all | while IFS= read -r loc; do
    repo="${loc/#\~/$HOME}"
    if [ -n "$filter" ] && [[ "$repo" != *"/$filter/"* ]]; then
      continue
    fi
    # A project emptied by rm-working-copy has no readable mark; assume private.
    if _fd_is_removed "$repo"; then
      mark=private
    else
      mark="$(_fd_sensitivity "$repo")"
    fi
    if [ "$include" != private ] && [ "$mark" = private ]; then
      continue
    fi
    if [ "$include" = none ] && [ -n "$mark" ]; then
      continue
    fi
    (
      remote_url=$(git -C "$repo" config --get remote.origin.url)
      baseloc=$(basename "$loc")
      baseurl=$(basename "$remote_url" .git)
      if [ -n "$baseurl" ]; then
        echo "clone-project $baseloc $(dirname "$loc") $remote_url"
      fi
    )
  done
}

# Old name of reclone-script for backwards compatibility
function show-local-working-copies {
  reclone-script "$*"
}

# Check if current branch appears amended compared to remote
is-amended() {
  local default_remote="${1:-origin}"
  # Determine which remote to use: prefer the requested one if it exists, otherwise pick the first remote.
  local remote
  if git remote | grep -qx "$default_remote"; then
    remote=$default_remote
  else
    remote=$(git remote | head -n1)
  fi
  # If there is no remote configured, skip this repository.
  if [ -z "$remote" ]; then
    return 0
  fi

  # Determine current branch
  local branch
  branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null) || { echo "Not a git repository." >&2; return 1; }

  # Helper to print a header once per repository
  local printed_header=0
  print_header() {
    if [ $printed_header -eq 0 ]; then
      echo
      echo "=== $(pwd | sed -e \"s#$HOME#~#\") ==="
      printed_header=1
    fi
  }

  # Verify the branch exists on the remote
  if ! git ls-remote --heads "$remote" "$branch" | grep -q "$branch"; then
    print_header
    echo "Warning: branch '$branch' does not exist on remote '$remote'."
    return 0
  fi

  local local_sha remote_sha
  local_sha=$(git rev-parse HEAD)
  remote_sha=$(git rev-parse "$remote/$branch")

  # If the local HEAD exists anywhere in the remote, stay silent
  if git branch -r --contains "$local_sha" >/dev/null 2>&1; then
    return 0
  fi

  # If the remote HEAD exists anywhere in the local history, stay silent
  if git merge-base --is-ancestor "$remote_sha" HEAD; then
    return 0
  fi

  # If both SHAs are identical, nothing to report
  if [ "$local_sha" = "$remote_sha" ]; then
    return 0
  fi

  # Compare author and subject of the two HEAD commits
  local local_info remote_info
  local_info=$(git log -1 --pretty=format:%an:%s "$local_sha")
  remote_info=$(git log -1 --pretty=format:%an:%s "$remote_sha")

  if [ "$local_info" = "$remote_info" ]; then
    print_header
    echo "Warning: branch '$branch' appears amended (author and message match remote)."
    return 0
  fi

  # Show commit difference counts
  local ahead behind
  ahead=$(git rev-list --count "$remote/$branch"..HEAD)
  behind=$(git rev-list --count HEAD.."$remote/$branch")
  print_header
  echo "Branch '$branch' is $ahead commits ahead and $behind commits behind '$remote/$branch'."
}


# Function to run is-amended for every project in FDPATH
amended() {
  local remote="${1:-origin}"
  fd-all | while IFS= read -r repo; do
    # Expand ~ to $HOME for cd
    local dir="${repo/#\~/$HOME}"
    if [ -d "$dir" ]; then
      (cd "$dir" && is-amended "$remote")
    else
      echo "Warning: directory $dir does not exist" >&2
    fi
  done
}

# typeahed / complete function for the 'fd' command
_fd_complete ()   #  By convention, the function name
{                 #+ starts with an underscore.
  local cur
  # Pointer to current completion word.
  # By convention, it's named "cur" but this isn't strictly necessary.

  COMPREPLY=()
  cur=${COMP_WORDS[COMP_CWORD]}

  # Load projects list from cache if available
  local projects_file="$HOME/.config/fd/cache/projects"
  local project_list=""
  if [ -f "$projects_file" ]; then
    project_list=$(tr '\n' ' ' < "$projects_file")
  fi

  COMPREPLY=( $(compgen -W "$project_list" -- "$cur") )

  return 0
}

complete -F _fd_complete fd
complete -F _fd_complete pfd

function @ {
	d="$(_find_dir $1)"
	if [[ -z "$d" ]] ; then
		echo "$1: not found" >&2
		return 1
	fi
	shift
	(
		TEXT_RESET='\033[0m'
		TEXT_GREEN='\033[0;32m'

		relative="$(echo $d | sed -e "s#$HOME#~#")"

		# Favor commands local to the directory over commands with the same name in the $PATH
		PATH="bin:vendor/bin:$PATH"

		printf "${TEXT_GREEN}> cd ${relative}; $@${TEXT_RESET}\n"
		cd "$d"; "$@"
	)
}

# TODO: This works for the first parameter, but we need to figure out how to call through to the default autocomplete.
complete -F _fd_complete @


if type cdd >/dev/null 2>&1 ; then
  alias ..=cdd
  complete -o dirnames -o nospace -F _cdd ..
else
  alias ..='cd ..'
fi

