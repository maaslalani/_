{
  colors,
  config,
  lib,
  pkgs,
  ...
}: let
  workspacePicker = pkgs.writeShellApplication {
    name = "herdr-workspace-picker";
    runtimeInputs = [pkgs.coreutils pkgs.fzf pkgs.herdr pkgs.jq];
    text = ''
      shopt -s nullglob
      cd "$HOME/Developer" || exit

      WORKTREES=("Dotfiles" "Notes")
      declare -A DIRECTORIES=([Dotfiles]="$HOME/_" [Notes]=${lib.escapeShellArg config.home.sessionVariables.NOTES})

      for REPOSITORY in *; do
        [[ -d "$REPOSITORY" ]] || continue
        PATHS=("$REPOSITORY"/*/.git "$REPOSITORY"/*/*/.git)
        WORKTREES+=("''${PATHS[@]%/.git}")
        ((''${#PATHS[@]})) || WORKTREES+=("$REPOSITORY")
      done

      NAME="''${1:-}"
      if [[ -z "$NAME" ]]; then
        NAME=$(
          printf '%s\n' "''${WORKTREES[@]}" |
            fzf --reverse --info=inline-right --no-scrollbar --gutter=" " \
              --color="separator:${colors.separator}" --padding=0,1 --pointer=">" --prompt=""
        ) || exit 0
      fi

      WORKSPACE_ID=$(
        herdr workspace list |
          jq -r --arg name "$NAME" '.result.workspaces[] | select(.label == $name) | .workspace_id' |
          head -n 1
      )

      if [[ -n "$WORKSPACE_ID" ]]; then
        herdr workspace focus "$WORKSPACE_ID" >/dev/null
      else
        herdr workspace create --cwd "''${DIRECTORIES[$NAME]:-$PWD/$NAME}" --label "$NAME" --focus >/dev/null
      fi
    '';
  };
in {
  home.packages = [workspacePicker];

  xdg.configFile."herdr/config.toml".text = ''
    onboarding = false

    [theme]
    name = "terminal"
    auto_switch = true
    dark_name = "terminal"
    light_name = "one-light"

    [theme.custom.dark]
    accent = "${colors.separator}"
    panel_bg = "${colors.primary.background}"
    sidebar_bg = "reset"
    active_row_bg = "${colors.normal.black}"
    selection_bg = "${colors.bright.black}"
    surface0 = "${colors.normal.black}"
    surface1 = "${colors.bright.black}"
    surface_dim = "${colors.normal.black}"
    overlay0 = "${colors.separator}"
    overlay1 = "${colors.primary.foreground}"
    subtext0 = "${colors.primary.foreground}"
    text = "${colors.bright.white}"
    mauve = "${colors.normal.magenta}"
    green = "${colors.normal.green}"
    yellow = "${colors.normal.yellow}"
    red = "${colors.normal.red}"
    blue = "${colors.normal.blue}"
    teal = "${colors.normal.cyan}"
    peach = "${colors.bright.yellow}"

    [terminal]
    kitty_graphics = true

    [keys]
    prefix = "ctrl+a"
    workspace_picker = "prefix+s"
    next_workspace = "prefix+n"
    previous_workspace = "prefix+p"
    split_vertical = "prefix+quote"

    [[keys.command]]
    key = "prefix+_"
    type = "shell"
    command = "${workspacePicker}/bin/herdr-workspace-picker Dotfiles"
    description = "dotfiles"

    [ui]
    confirm_close = false
    hide_tab_bar_when_single_tab = true
    pane_borders = "auto"
    pane_gaps = false
    pane_outer_borders = false
    prompt_new_tab_name = false
  '';
}
