{
  colors,
  config,
  lib,
  pkgs,
  ...
}: let
  purePrompt = pkgs.pure-prompt.overrideAttrs (old: {
    postPatch =
      (old.postPatch or "")
      + ''
        substituteInPlace pure.zsh \
          --replace-fail 'if [[ $1 == precmd ]]; then' \
          'if [[ $1 == precmd && -n $prompt_pure_last_prompt ]]; then' \
          --replace-fail ' && (( $+commands[who] ))' ' && false'
      '';
  });
  herdrWorkspace = label: cwd: ''() { setopt localoptions pipefail; local W; W=$(herdr workspace list | jq -r --arg l "${label}" 'first(.result.workspaces[] | select(.label==$l).workspace_id) // empty') || return; if [[ -n "$W" ]]; then herdr workspace focus "$W" >/dev/null; else herdr workspace create --cwd "${cwd}" --label "${label}" --focus >/dev/null; fi }'';
  zoxideInit = pkgs.runCommand "zoxide-init.zsh" {} "${config.programs.zoxide.package}/bin/zoxide init zsh > $out";
in {
  home.file.".hushlogin".text = "";
  home.packages = [pkgs.kache pkgs.terminal-notifier];
  home.sessionPath = ["${config.xdg.configHome}/go/bin" "$HOME/.local/bin" "$HOME/.cargo/bin"];

  programs.zsh = {
    autocd = true;
    completionInit = "autoload -U compinit && compinit -C";
    enable = true;
    dotDir = "${config.xdg.configHome}/zsh";
    envExtra = ''
      unsetopt GLOBAL_RCS
    '';
    history = {
      ignoreDups = true;
      ignoreSpace = true;
      share = true;
    };
    defaultKeymap = "viins";
    sessionVariables = {
      COLORTERM = "truecolor";
      DO_NOT_TRACK = "1";
      EDITOR = "hx";
      GNUPGHOME = "${config.xdg.dataHome}/gnupg";
      GOBIN = "${config.xdg.configHome}/go/bin";
      GOPATH = "${config.xdg.configHome}/go";
      GROK_HOME = "${config.xdg.dataHome}/grok";
      KEYTIMEOUT = "1";
      NODE_NO_WARNINGS = "1";
      OLLAMA_MODELS = "${config.xdg.dataHome}/ollama/models";
      RUSTC_WRAPPER = "${pkgs.kache}/bin/kache";
      SHELL = "${config.programs.zsh.package}/bin/zsh";
      SHELL_SESSIONS_DISABLE = "1";
      TYPST_FONT_PATHS = "$HOME/.nix-profile/share/fonts";
    };
    syntaxHighlighting.enable = true;
    initContent = lib.mkMerge [
      (lib.mkOrder 900 ''
        dirname() { print -r -- $1:h }
        mkdir() { [[ -d $argv[-1] ]] || command mkdir "$@" }
      '')
      ''
        unfunction dirname mkdir
        fpath+=("${purePrompt}/share/zsh/site-functions")
        source ${zoxideInit}

        zstyle ':completion:*' menu select
        zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'

        setopt combining_chars prompt_subst
        disable log

        bindkey '^P' up-history
        bindkey '^N' down-history
        bindkey '^?' backward-delete-char
        bindkey '^[[Z' reverse-menu-complete
        bindkey "$terminfo[kdch1]" delete-char
        bindkey "$terminfo[khome]" beginning-of-line
        bindkey "$terminfo[kend]" end-of-line
        bindkey "$terminfo[kcuu1]" up-line-or-search
        bindkey "$terminfo[kcud1]" down-line-or-search

        if [[ -z $__ETC_PROFILE_NIX_SOURCED && -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]]; then
          . '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
        fi

        [[ -n $TTY ]] && export GPG_TTY=$TTY

        PURE_PROMPT_SYMBOL='>'
        PURE_PROMPT_VICMD_SYMBOL='<'
        PURE_GIT_UP_ARROW='↑'
        PURE_GIT_DOWN_ARROW='↓'
        zstyle ':prompt:pure:git:arrow' color yellow
        zstyle ':prompt:pure:git:branch' color magenta
        zstyle ':prompt:pure:git:branch:cached' color magenta
        zstyle ':prompt:pure:git:dirty' color red
        autoload -Uz promptinit
        promptinit
        prompt pure
      ''
    ];
    shellAliases = rec {
      # navigation
      "..." = "cd ../..";
      "...." = "cd ../../..";
      "....." = "cd ../../../..";
      src = "cd $HOME/src";
      groot = "cd \$(git rev-parse --show-toplevel)";
      recipes = "cd $HOME/Library/Mobile\\ Documents/iCloud~org~cooklang~cooklangapp/Documents";

      # editor
      v = "$EDITOR";
      vi = "$EDITOR";
      vim = "$EDITOR";

      # git
      g = "git";
      clone = ''() { local REPO="$HOME/Developer/$(basename "$1" .git)" && gh clone "$1" "$REPO/.git" -- --bare && git -C "$REPO/.git" worktree add "../$(git -C "$REPO/.git" symbolic-ref --short HEAD)" }'';
      ga = "git add";
      gap = "${ga} --patch";
      gb = "git branch";
      gbc = "${gb} --show-current";
      gc = "git commit";
      gcm = "${gc} -m";
      gca = "${gc} --amend";
      gcam = "${gc} -am";
      gcane = "${gc} --amend --no-edit";
      gclean = "${gb} | cut -c 3- | gum choose --no-limit | xargs ${gb} -D";
      gcp = "git cherry-pick";
      gcpa = "${gcp} --abort";
      gd = "git diff";
      gd- = "${gd} HEAD~";
      gdh = "${gd} HEAD";
      hd = "hunk diff";
      gmb = "git merge-base origin/main HEAD";
      gds = "${gd} --stat $(${gmb})..HEAD";
      gdm = "${gd} $(${gmb})..HEAD";
      ghb = "gh browse";
      ghco = ''() { local N=$(${ghpl} | cut -f1,2 | gum filter --header 'Open PR' | cut -f1) && [[ -n "$N" ]] && wt "$(gh repo view --json url --jq .url)/pull/$N" }'';
      ghil = "gh issue list";
      ghist = "git log --pretty=format:\"%C(yellow)%h%Creset %ad | %Cgreen%s%Creset %Cred%d%Creset %Cblue[%an]\" --date=short";
      ghiv = "gh issue view";
      ghpl = "gh pr list --assignee @me";
      ghpv = "gh pr view";
      pr = "${ghpv} --web";
      gl = "git pull";
      glm = ''git -C "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")/main" pull'';
      glr = "${gl} --rebase";
      glo = "git log -n 20";
      glob = "${gl} origin `${gbc}`";
      glog = "git log --oneline -n 20";
      gm = "git merge";
      gma = "${gm} --abort";
      gp = "git push";
      gpf = "${gp} --force-with-lease";
      gpos = "${gpf} origin HEAD:staging";
      gpsup = "${gp} --set-upstream origin `${gbc}`";
      gr = "git reset";
      grb = "git rebase";
      grba = "${grb} --abort";
      grbc = "${grb} --continue";
      grbi = "${grb} --interactive";
      grbm = "${grb} main";
      grev = "git rev-parse HEAD";
      grh = "${gr} --hard";
      grpo = "git remote prune origin";
      grs = "git restore";
      rmu = "git clean -fd";
      gs = "${gss} --short";
      gss = "git status";
      gst = "git stash";
      gstp = "${gst} pop";
      gco = ''() { git fetch origin "$1":"$1" && git switch "$1" && cd apps/chisel && ./setup.sh }'';
      gsw = "git switch";
      gswc = "git switch --create";
      gswm = "${gsw} main";
      gundo = "git reset HEAD~1 --mixed";
      gw = "git worktree";
      gwd = "${gw} remove . && cd ..";
      gwl = "${gw} list";
      gwp = "${gw} prune";

      # files
      cat = "bat";
      ls = "eza";
      lsa = "eza -laF";
      sl = ls;
      tree = "${ls} -T";
      md = "mkdir";
      dstroy = "fd --hidden --no-ignore --type f --glob .DS_Store --exec rm -- {}";

      # go
      grg = "go run ./...";
      goi = "go install";

      # rust
      cr = ''() { [[ "$PWD" == */apps/chisel ]] || cd apps/chisel || return; cargo run -- "$@" }'';
      cb = "cargo build";
      ct = "cargo test";
      cl = "cargo clippy";
      cf = "cargo fmt";
      ca = "cargo add";

      # unzip
      uz = "tar -xzf";

      # zig
      zb = "zig build";
      zbr = "zig build run";
      zt = "zig build test";

      # nix
      hms = builtins.concatStringsSep " && " (
        [
          ''nh home switch -c maas -o "$HOME/_/result" "$HOME/_"''
          "(herdr server reload-config 2>/dev/null || true)"
        ]
        ++ lib.optional config.programs.aerospace.enable "aerospace reload-config"
        ++ [
          ''rm -f "$ZDOTDIR/.zcompdump"''
          sz
        ]
      );
      hsm = hms;
      ncg = "nix-collect-garbage";
      nfu = "nix flake update";
      ndev = "nix develop";
      nixd = "sudo launchctl load /Library/LaunchDaemons/org.nixos.nix-daemon.plist && sudo launchctl kickstart -k system/org.nixos.nix-daemon";
      ns = "open https://search.nixos.org/packages\\?channel=unstable";

      # misc
      _ = herdrWorkspace "Dotfiles" "$HOME/_";
      _dev = herdrWorkspace "Devin CLI" "$HOME/Developer/devin/main/apps/chisel";
      sz = builtins.concatStringsSep " && " [
        "unset __HM_ZSH_SESS_VARS_SOURCED"
        "unset __HM_SESS_VARS_SOURCED"
        "exec zsh"
      ];
      tn = "herdr-workspace-picker";
      notes = herdrWorkspace "Notes" "$NOTES";
      todo = "$EDITOR $NOTES/todo.md";
      insomniac = "sudo pmset -a disablesleep $((1 - $(pmset -g | awk '/SleepDisabled/ {print $2}'))) && pmset -g | grep SleepDisabled";
      af = "aerospace fullscreen";

      dev = "devin-insiders";
      devc = "devin-insiders --cloud";
      devin-dev = "target/debug/devin";
      devin-onboard = ''XDG_DATA_HOME="$(mktemp -d)" devin'';
      dev-onboard = ''XDG_DATA_HOME="$(mktemp -d)" cargo run --'';
      dev-max = "XDG_DATA_HOME=$HOME/.devin-max devin-insiders";
      dev-free = "XDG_DATA_HOME=$HOME/.devin-free devin-insiders";

      cop = "copilot --yolo";
      _cop = "pnpm run cli";

      npm = "pnpm";

      color = "pastel pick";
      scratch = "FILE=`mktemp /tmp/scratch.XXXXXX`; $EDITOR $FILE +startinsert && pbcopy < $FILE; rm $FILE";
      weather = "curl http://v2.wttr.in";
      x = "exit";
      q = "exit";
      ":q" = "exit";
    };
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = false;
  };

  programs.nh.enable = true;

  programs.fzf = {
    colors = {
      bg = colors.primary.background;
      "bg+" = colors.primary.background;
      fg = colors.primary.foreground;
      "fg+" = colors.bright.white;
      hl = colors.normal.magenta;
      "hl+" = colors.bright.magenta;
      ghost = colors.bright.black;
      gutter = colors.primary.background;
      info = colors.bright.black;
      pointer = colors.bright.blue;
      prompt = colors.bright.blue;
      query = colors.primary.foreground;
      inherit (colors) separator;
    };
    enable = true;
  };
}
