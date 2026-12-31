## FD

`fd`, for "find directory", is a variant on the "cd" command that will seach for directory names in a "directory path". This works very similar to the `$PATH` environment variable that is searched whenever a program is executed from the shell.

## Usage - Navigation Commands

- `fd dirname`
Changes the current working directory to the specified directory found somewhere in the list of directory paths stored in the `$FDPATH` environment variable.

- `fd dirn<TAB>`
Autocompletion is supported for all directories in the `$FDPATH`.

- `pd`
Return to the previous directory (wherever you were prior to running `fd`).

- `rd`
Redo directory -- reverses a `pd`.

- `bd`
Change current working directory to a named parent directory.

- `..`
Go up to the parent directory. If the [cdd](https://github.com/scriptworld/cdd) project is installed and sourced before `fd`, then `..` becomes an alias for `cdd`.

- `@`
Run a command from another directory, and immediately restore the current working directory as soon as the command is finished. For example, `@ mysite drush status` will run `drush status` on the Drupal site located in the directory `mysite`. Equivalent to `fd dir; <command>; cd -`. **PRELIMINARY**; autocomplete works for the `dir` argument, but not for the command or command arguments.

- `pfd`

Prints the path to the named project.

- `fd-add`
Run from a git project (a location with a .git directory); adds that project to the search locations in the `$FD_PATH`.

- `fd-cache-rebuild` (or `fdcr`)
Directories added inside of directories in the `$FDPATH` are invisible to autocomplete until the fd cache is rebuilt (although `fd` will still find them if their full name is provided). Rebuild the cache to allow autocomplete to find them.

- `title mylabel`
Sets the title of the current directory and adds it to the `pd`/`rd` stack.

## Usage - Bulk Management Commands

- `fd-all`
Print the list of all projects found in the `$FD_PATH`

- `uncommitted`
Prints a list of all projects in the `$FDPATH` that have uncommitted changes, or that need to be pushed to the remote `origin`.

- `pull-all [--restore] [filter]`
Runs `git pull` on the default branch of every project in the `$FDPATH`. Projects on other branches are switched to the default branch for the pull and then switched back. Projects with uncommitted changes are skipped, and listed at the end. Projects that have no remote are noted, and also listed at the end. Projects emptied by `rm-working-copy` are silently skipped, unless `--restore` is given, in which case they are restored with `restore-working-copy`.

- `reclone-script [--private | --not-sensitive] [filter]`
Outputs a script that clones all repositories that currently have local working copies in the `$FDPATH` of the current system. Useful for running on another computer, to ensure that you have all of the same projects available locally. Projects marked `private` with `fd-sensitivity` (see below) are left out by default; `--private` includes them, and `--not-sensitive` also leaves out projects marked `sensitive`. The mark of a project emptied by `rm-working-copy` cannot be read, so such projects are assumed to be private.

- `rm-working-copy [--no-gc]`
Removes all files, branches, tags and stashes from the working copy, keeping `.git` and its remotes. Fails without changing anything if there are uncommitted changes, untracked files that are not ignored, linked worktrees, or commits that do not exist on any remote. Ignored files are deleted. With `--no-gc`, git objects are kept so that restoring is a quick fetch; not recommended, as this does not really remove the project from the disk.

- `restore-working-copy [branch]`
Restores a working copy emptied by `rm-working-copy`, by fetching from the remote and checking out `branch` (default: the remote's default branch). Refuses to run unless the working copy has really been removed.

- `fd-sensitivity [off|sensitive|private]`
Marks the project in the current directory with a sensitivity level (default: `sensitive`); `off` removes the mark. The mark is the `fd-sensitivity` git attribute, set in `.gitattributes`, so it travels with the repository on push and pull. Commits the change to the default branch, but does not push it. Fails if the working tree is dirty or the default branch is not checked out.

- `rm-all [private|sensitive]`
Runs `rm-working-copy` on every project in the `$FDPATH` marked with `fd-sensitivity` at the given level (default: `private`). With `sensitive`, projects marked `private` are removed too. Projects with other marks, or none, are ignored. Matching projects that have uncommitted changes, or that `rm-working-copy` refuses to remove, are listed at the end. The mark is read from the checked-out working tree.

- `amended`
Prints a list of all projects where the HEAD commit of the current branch is amended from the HEAD commit on the remote branch. The primary use case is to audit for incongruous commit histories in local and remote repositories, as may arise when malware is force-pushed over existing pull requests.

- `fd-suggest`
Prints out a recommended `$FDPATH` variable, with a pre-populated list of search locations. The suggested `$FDPATH` is built by finding local working copies of Git repositores cloned in your home directory. It is not a requirement that search locations only include projects backed by Git repositories; this is merely a common use case, and therefore serves as a good starting point. You may hand-edit the `$FDPATH` to suit your needs. Note that `fd-suggest` only outputs the suggestion to the terminal; you must manually alter the `$FDPATH` in your `fdrc` file to persist it.

## Passive Behavior

When `fd.sh` is sourced during shell startup, it will change the current working directory back to the location it was previously at the last time the window was open (as identified by the tty). This is useful in conjunction with the [history-recall](https://github.com/g1a/history-recall) project, especially after a system restart on MacOS, when multiple terminal windows are restored.

## Installation

```
$ cd $HOME/persistent/install/location
$ git clone https://github.com/g1a/fd.git
$ cd fd
$ source fd-install.sh --with-cdd
```

The `fd-install.sh` script will create a `$HOME/.config/fd/fdrc` file that sources `fd.sh` in the location it was installed to. The initial rc file will include an export of `$FDPATH` with locations provided by the `fd-suggest` function. Edit `$FDPATH` to suit your preferences.

The `--with-cdd` option will cause the installer to also install the [cdd](https://github.com/scriptworld/cdd) project, which provides a more robust implementation of the `..` function.

## About

The `fd` command was added to the [Utiliscripts project in 2015](https://github.com/greg-1-anderson/utiliscripts/commit/e2c02f5). The goal was to allow for projects to be organized hierarchically in the filesystem without requiring that the installation paths be memorized. It now exists in its own project to make it easier to install without taking on everything provided by Utiliscripts.

## Alternate Solutions

- [zsh-z](https://github.com/agkozak/zsh-z)
