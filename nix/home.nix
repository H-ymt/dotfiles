# Phase 1: 純粋な単体 CLI を home.packages で管理する。
# Phase 3: dotfiles を xdg.configFile で管理する。
# Phase 4: 宣言的に生成できる設定を programs.* へ移す（starship / git / zsh）。
#
# home.packages に追加したものは同じコミットで mise.toml の [bootstrap.packages] から、
# xdg.configFile / programs.* に追加したものは同じコミットで mise.toml の
# [dotfiles] から削除する（同じものを Homebrew/mise と Nix の両方が管理すると衝突する）。
#
# 移行計画は https://github.com/H-ymt/dotfiles/issues/1 を参照。
{ config, pkgs, pkgsUnstable, username, ... }:

let
  # dotfiles リポジトリの絶対パス。out-of-store symlink の参照先に使う。
  dotfiles = "/Users/${username}/ghq/github.com/H-ymt/dotfiles";
in
{
  imports = [ ./skills.nix ./tsuzuri.nix ];

  home.username = username;
  home.homeDirectory = "/Users/${username}";

  # home-manager が後方互換性の判断に使う値。一度決めたら上げない。
  home.stateVersion = "26.05";

  home.packages = with pkgs; [
    # --- シェル / プロンプト ---
    bash
    sheldon
    # starship は programs.starship.enable が導入する（Phase 4）
    atuin
    # zsh の ghost text 補完。読み込みは sheldon（.config/sheldon/plugins.toml）。
    # 安定版は v0.2.6 と古いため unstable から取る
    pkgsUnstable.deja
    zoxide
    fzf

    # --- ファイル操作・検索 ---
    bat
    eza
    fd
    tree
    treemd
    yazi
    _7zz # Homebrew: sevenzip

    # --- Git ---
    gh
    ghq
    glab
    # delta は programs.git.delta.enable が導入する（Phase 4）
    git-filter-repo
    gitleaks
    lazygit
    # Git フックは PATH の lefthook を node_modules のものより先に使う。
    # npm で版を固定したプロジェクトではその版を、それ以外ではこの版を使う
    (writeShellScriptBin "lefthook" ''
      root="$(git rev-parse --show-toplevel 2>/dev/null)"
      if [ -n "$root" ] && [ -x "$root/node_modules/.bin/lefthook" ]; then
        exec "$root/node_modules/.bin/lefthook" "$@"
      fi
      exec ${lefthook}/bin/lefthook "$@"
    '')

    # --- エディタ ---
    neovim

    # --- データ変換・メディア ---
    jq
    pandoc
    wget
    # Homebrew の poppler は pdftotext 等のコマンド群を含むが、nixpkgs の
    # poppler はライブラリのみ。コマンドは poppler_utils 側にある
    poppler-utils
    ffmpeg

    # --- クラウド / SaaS CLI ---
    wrangler # Homebrew: cloudflare-wrangler
    supabase-cli # Homebrew: supabase
    shopify-cli
    # nixpkgs の `turso` は別物（ローカル SQL シェル tursodb）。
    # Homebrew の tursodatabase/tap/turso に相当するのは turso-cli
    turso-cli
    infisical
    gdrive
    wp-cli
    # bunny.net の CLI（コマンド名は bunny）。安定版に未収録のため unstable から取る。
    # スキル（nix/skills.nix の bunny-cli）と版を揃える
    pkgsUnstable.bunny
    # コマンド名は stripe。安定版は 1.37 と古いため unstable から取る
    pkgsUnstable.stripe-cli

    # --- その他 ---
    btop
    killport
    uv
    mo
    nb # 登録手順は AGENTS.md の「nb と Obsidian vault」参照
    # AI エージェントが読むコマンド出力を縮める CLI プロキシ。安定版は 0.41 と古いため unstable から取る。
    # Claude Code / Cursor へのフック登録は home.activation の registerRtkHooks で行う
    pkgsUnstable.rtk
  ];

  # Phase 3: dotfiles を xdg.configFile で管理する。
  #
  # 方式の使い分け:
  # - 実行時に書き換えられないファイル → source（Nix store 経由・宣言的）。
  #   編集は git add + darwin-rebuild switch で反映される。
  # - プログラム/GUI が自分で書き換えるファイル → mkOutOfStoreSymlink。
  #   リポジトリ内の実ファイルへ symlink するので書き込みが通り、編集も即反映。
  xdg.configFile = {
    # --- store 経由（書き込みなし）---
    "ghostty" = {
      source = ../.config/ghostty;
      recursive = true;
    };
    "bat" = {
      source = ../.config/bat;
      recursive = true;
    };
    "yazi" = {
      source = ../.config/yazi;
      recursive = true;
    };
    # starship.toml は Phase 4 で programs.starship.settings へ移した。

    # --- out-of-store（書き込みあり）---
    # LazyVim が lazy-lock.json / lazyvim.json を実行時に書き換えるため store には置けない。
    "nvim".source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/.config/nvim";
    # Karabiner-Elements の GUI が karabiner.json を書き換える（automatic_backups / assets も生成）。
    # ファイル単位で symlink すると GUI の保存で実ファイルに置き換わり、変更検知も効かない。
    # 公式の指定どおりディレクトリごと symlink する:
    # https://karabiner-elements.pqrs.org/docs/manual/misc/configuration-file-path/
    "karabiner".source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/.config/karabiner";
    # Rex は他ツールの設定を取り込む移行機能で init.lua を書き出すため、store には置けない。
    # symlink なら Rex の設定再読み込み（ctrl+shift+r）だけで編集が反映される。
    "rex".source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/.config/rex";
  };

  # Phase 4: 宣言的に生成できる設定を programs.* へ移す。
  #
  # verbatim 配置（xdg.configFile / mise [dotfiles]）との違い:
  # programs.* は Nix の型付きオプションから設定ファイルを *生成* する。
  # TOML/ini を手書きする代わりに Nix の attrset で書けるので、他の値（username 等）
  # と組み合わせた宣言ができる。生成物は store 経由なので実体は read-only。

  # Sin-cy/dotfiles の starship.toml を移植したもの。
  # https://github.com/Sin-cy/dotfiles/blob/main/starship/.config/starship/starship.toml
  # 左に ディレクトリ・リモート種別・ブランチ・worktree・git 状態を 1 行で出し、
  # 言語バージョン等の残りモジュールは right_format の $all で右端に寄せる。
  # 配色は catppuccin mocha（原典の palettes.custom1）。未使用の他パレットは持ち込まない。
  # enableZshIntegration は false のまま（init は programs.zsh の initContent が
  # 持つ eval 行に任せ、既存 .zshrc の実行順序を変えない）。
  # custom.* の command は starship が現在のシェル（zsh）で実行する。原典の
  # 複数行スクリプトは、TOML 生成器の改行エスケープ問題を避けるため 1 行の case 文に畳んだ。
  programs.starship = {
    enable = true;
    enableZshIntegration = false;
    settings = {
      scan_timeout = 100;
      command_timeout = 500;
      follow_symlinks = false;
      add_newline = false;
      palette = "custom1";

      format =
        "$directory"
        + "\${custom.giturl}"
        + "$git_branch"
        + "\${custom.git_worktree}"
        + "$git_status"
        + "$line_break"
        + "$character";
      right_format = "$all";

      directory = {
        style = "teal";
        format = "[ $path ]($style)";
        truncation_length = 4;
        substitutions = {
          "Documents" = "󰈙 ";
          "Downloads" = " ";
          "Music" = " ";
          "Pictures" = " ";
          "Developer" = "󰲋 ";
          "Others" = " ";
        };
      };

      line_break.disabled = true;

      character = {
        success_symbol = "[ ](bold fg:green)";
        error_symbol = "[✘ ](bold fg:red)";
        vimcmd_symbol = "[: ](bold fg:yellow)";
      };

      custom.giturl = {
        description = "Display symbol for remote Git server";
        command = "case \"$(command git ls-remote --get-url 2>/dev/null)\" in *github*) echo ' ' ;; *gitlab*) echo ' ' ;; *bitbucket*) echo ' ' ;; *git*) echo ' ' ;; *) echo ' ' ;; esac";
        when = "git rev-parse --is-inside-work-tree 2> /dev/null";
        format = "$output";
        require_repo = true;
        ignore_timeout = true;
      };

      git_branch = {
        symbol = "[](base) ";
        style = "fg:lavender bg:base";
        format = "  [$symbol$branch]($style)[](base)";
      };

      git_status = {
        format = "[$untracked$staged$modified$renamed$conflicted$ahead_behind ]($style)";
        staged = "[+](green)";
        modified = "[!](yellow)";
        renamed = "[»](blue)";
        deleted = "[-](red)";
        untracked = "[?](red)";
        stashed = "[≡](lavender)";
        conflicted = "[✖](red bold)";
        ahead = "[⇡\${count}](teal)";
        behind = "[⇣\${count}](peach)";
        diverged = "[⇕⇡\${ahead_count}⇣\${behind_count}](mauve)";
      };

      custom.git_worktree = {
        description = "Show indicator when inside a git worktree";
        command = "[ \"$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)\" != \"$(git rev-parse --path-format=absolute --git-dir 2>/dev/null)\" ] && echo '⛓ '";
        when = "git rev-parse --is-inside-work-tree >/dev/null 2>&1";
        format = " ([$output ]($style))";
        style = "bold green";
        require_repo = true;
        ignore_timeout = true;
      };

      nodejs = {
        symbol = "";
        format = "[ $symbol( $version) ]($style)";
      };

      bun.detect_files = [ "bun.lock" "bun.lockb" ];

      rust = {
        symbol = "";
        format = "[ $symbol( $version) ]($style)";
      };

      golang = {
        symbol = "";
        format = "[ $symbol( $version) ]($style)";
        detect_files = [ "go.mod" ];
      };

      php = {
        symbol = "";
        format = "[ $symbol( $version) ]($style)";
      };

      python = {
        symbol = "";
        format = "[ $symbol( $version) ]($style)";
      };

      docker_context = {
        symbol = "";
        format = "[ $symbol( $context) ]($style)";
      };

      palettes.custom1 = {
        crust = "#11111b";
        mantle = "#181825";
        base = "#1e1e2e";
        overlay2 = "#9399b2";
        overlay1 = "#7f849c";
        overlay0 = "#6c7086";
        surface2 = "#585b70";
        surface1 = "#45475a";
        surface0 = "#313244";
        text = "#cdd6f4";
        subtext1 = "#bac2de";
        subtext0 = "#a6adc8";
        rosewater = "#f5e0dc";
        flamingo = "#f2cdcd";
        pink = "#f5c2e7";
        mauve = "#cba6f7";
        red = "#f38ba8";
        maroon = "#eba0ac";
        peach = "#fab387";
        yellow = "#f9e2af";
        green = "#a6e3a1";
        teal = "#94e2d5";
        sky = "#89dceb";
        sapphire = "#74c7ec";
        blue = "#89b4fa";
        lavender = "#b4befe";
      };
    };
  };

  # .gitconfig を移植。移行ついでに既存の不整合を修正した:
  # - core.excludesfile = /Users/hymt/.gitignore_global を削除（パスが実在せず、
  #   hymt は現ユーザー yamato_handai とも異なる死んだ設定だった）
  # - 壊れた alias を除去: g = git（git g = git git になる）、
  #   checkout = co（co は未定義で循環）。co = checkout の 1 件のみ残す
  # email/name は現行 .gitconfig の値をそのまま維持する。
  programs.git = {
    enable = true;
    lfs.enable = true;

    # この home-manager では設定は programs.git.settings 配下に集約された
    # （旧 userName / aliases / extraConfig は deprecated）。
    settings = {
      user = {
        name = "H-ymt";
        email = "y.handai1272@gmail.com";
      };
      alias = {
        st = "status";
        co = "checkout";
      };
      push.default = "current";
      init.defaultBranch = "main";
      merge.conflictstyle = "zdiff3";
      diff.colorMoved = "default";
      # gh auth setup-git と同じ設定。gitconfig が store 上で read-only のため宣言側で持つ。
      # programs.gh.gitCredentialHelper は ~/.config/gh/config.yml も生成して実ファイルと衝突するので使わない。
      credential = {
        "https://github.com".helper = [ "" "!${pkgs.gh}/bin/gh auth git-credential" ];
        "https://gist.github.com".helper = [ "" "!${pkgs.gh}/bin/gh auth git-credential" ];
      };
      # GitHub への git 通信は SSH にそろえる。認証するアカウントが鍵で決まり、
      # gh のアクティブアカウント（gh auth switch）に左右されなくなる。
      # ghq get owner/repo の既定 HTTPS もここで SSH になる。
      url."git@github.com:".insteadOf = "https://github.com/";
    };
    # 仕事用アカウントの URL 書き換え・メールアドレスなど、public リポジトリに
    # 置けない設定はマシンローカルのこのファイルに書く（無ければ git は無視する）。
    includes = [ { path = "~/.config/git/local.gitconfig"; } ];
  };

  # Phase 5: mise の [bootstrap.hooks.*] を home-manager の activation script へ移す。
  #
  # PATH に注意: activation は home-manager の最小環境で走るため、参照するコマンドは
  # フルパスか明示的な PATH 追加が要る。
  home.activation = {
    # 旧 [bootstrap.hooks.post-packages]: gh extension を導入する。
    # gh extension は Nix / Homebrew / mise のいずれでも宣言できないため、
    # ここで列挙して冪等にインストールする。追加はこのリストへ 1 行足すだけ。
    installGhExtensions = config.lib.dag.entryAfter [ "installPackages" ] ''
      if ${pkgs.gh}/bin/gh auth status >/dev/null 2>&1; then
        installed=$(${pkgs.gh}/bin/gh extension list 2>/dev/null || true)
        for ext in \
          seachicken/gh-poi \
          github/gh-stack \
          dlvhdr/gh-dash \
          H-ymt/gh-refresh \
        ; do
          echo "$installed" | grep -q "$ext" \
            || ${pkgs.gh}/bin/gh extension install "$ext" 2>/dev/null || true
        done
      fi
    '';

    # 旧 [bootstrap.hooks.post-dotfiles] の bat cache: bat のテーマ/シンタックスキャッシュを再構築する。
    buildBatCache = config.lib.dag.entryAfter [ "installPackages" ] ''
      ${pkgs.bat}/bin/bat cache --build || true
    '';

    # rtk のフックを Claude Code（~/.claude/settings.json）と Cursor（~/.cursor/hooks.json）に登録する。
    # どちらも dotfiles 管理外のファイルなので、rtk init に追記させる。2 回目以降は何も変えない（冪等）。
    # --hook-only: RTK.md を作らず、~/.claude/CLAUDE.md（mise の template 管理）に @RTK.md を足させない。
    # 統計の送信（telemetry）は既定でオフのまま触らない。
    registerRtkHooks = config.lib.dag.entryAfter [ "installPackages" ] ''
      rtk_bin="${pkgsUnstable.rtk}/bin/rtk"
      if [ -d "$HOME/.claude" ]; then
        "$rtk_bin" init -g --hook-only --auto-patch --no-trust-filters </dev/null >/dev/null 2>&1 \
          || echo "warning: rtk hook registration for Claude Code failed" >&2
        rm -f "$HOME/.claude/settings.json.bak"
      fi
      if [ -d "$HOME/.cursor" ]; then
        "$rtk_bin" init -g --agent cursor --hook-only --auto-patch --no-trust-filters </dev/null >/dev/null 2>&1 \
          || echo "warning: rtk hook registration for Cursor failed" >&2
      fi
    '';
  };

  # Figma への読み込み（Plugins > Development > Import plugin from manifest）は手動で 1 回だけ。
  home.file."Applications/figma-plugins/figma-mcp-bridge".source =
    let
      version = "v0.0.23";
    in
    pkgs.fetchzip {
      url = "https://github.com/gethopp/figma-mcp-bridge/releases/download/${version}/figma-mcp-bridge-${version}.zip";
      stripRoot = false;
      hash = "sha256-LyFpNKTbo7tJBMXHm6uVnV2gjL5l3qL+0DQLlEdX00w=";
    };

  # delta は独立した programs.delta モジュールへ移った。
  # enableGitIntegration を明示すると git の pager/interactive.diffFilter に自動で結線される。
  programs.delta = {
    enable = true;
    enableGitIntegration = true;
    options = {
      navigate = true;
      line-numbers = true;
      side-by-side = true;
    };
  };

  # .zshrc を移植。sheldon（zsh-defer による遅延ロード）は nixpkgs の
  # programs.zsh.plugins に defer 相当がないため継続し、eval "$(sheldon source)" を
  # initContent に残す。starship/zoxide/fzf/atuin の各 init もすべて手書きの eval を
  # 維持することで、既存 .zshrc の実行順序（compinit → sheldon → … → starship → atuin）
  # を 1 バイトも変えない。
  #
  # enableCompletion = false: home-manager が独自の compinit を注入すると二重実行に
  # なるため無効化し、既存の「sheldon より前に手動 compinit」を initContent で維持する。
  programs.zsh = {
    enable = true;
    enableCompletion = false;

    # programs.zsh.enable は .zshenv / .zprofile も生成するため、既存の実ファイル
    # （Volta / Vite+ / Cargo が .zshenv に、OrbStack / Obsidian が .zprofile に自動追記したもの）
    # をここに取り込んで内容を保持する。取り込まないと activation がファイル衝突で止まる。
    envExtra = ''
      export VOLTA_HOME="$HOME/.volta"
      export PATH="$VOLTA_HOME/bin:$PATH"

      # Vite+ bin (https://viteplus.dev)
      . "$HOME/.vite-plus/env"
      . "$HOME/.cargo/env"
    '';

    profileExtra = ''
      # Added by OrbStack: command-line tools and integration
      # This won't be added again if you remove it.
      source ~/.orbstack/shell/init.zsh 2>/dev/null || :

      # Added by Obsidian
      export PATH="$PATH:/Applications/Obsidian.app/Contents/MacOS"
    '';

    initContent = ''
      # Amazon Q pre block. Keep at the top of this file.
      [[ -f "''${HOME}/Library/Application Support/amazon-q/shell/zshrc.pre.zsh" ]] && builtin source "''${HOME}/Library/Application Support/amazon-q/shell/zshrc.pre.zsh"

      # Homebrew
      export PATH="/opt/homebrew/bin:$PATH"
      export PATH="$HOME/.volta/bin:$HOME/.codeium/windsurf/bin:$HOME/.antigravity/antigravity/bin:$HOME/.turso:$PATH"

      # Claude Code
      export ANTHROPIC_MODEL=opus

      # Initialize completions (must be before sheldon for compdef)
      autoload -Uz compinit && compinit

      # zsh-abbr: enable cursor placement in expansions
      export ABBR_SET_EXPANSION_CURSOR=1

      # sheldon - zsh plugin manager
      eval "$(sheldon source 2>/dev/null)"

      setopt NO_BANG_HIST

      # Rust / Cargo
      . "$HOME/.cargo/env"

      # pnpm
      export PNPM_HOME="$HOME/.local/share/pnpm"
      case ":$PATH:" in
        *":$PNPM_HOME:"*) ;;
        *) export PATH="$PNPM_HOME:$PATH" ;;
      esac

      # mise
      # Claude Code はシェルの環境を一度取り込んで使い回すため、プロンプトごとに
      # PATH を切り替える通常の activate では、起動時のディレクトリの版に固定される。
      # shims はコマンドを実行するたびに、そのディレクトリの mise.toml で版を選ぶ
      if [[ -n "$CLAUDECODE" ]]; then
        eval "$(mise activate zsh --shims)"
      else
        eval "$(mise activate zsh)"
      fi
      corepack disable pnpm 2>/dev/null

      # zoxide
      eval "$(zoxide init zsh)"

      # git helper functions
      function git_main_branch() {
        local branch
        for branch in main trunk mainline default master; do
          git show-ref -q --verify "refs/heads/$branch" 2>/dev/null && echo "$branch" && return 0
        done
        echo main
      }

      function git_current_branch() {
        git symbolic-ref --short HEAD 2>/dev/null
      }

      function git_develop_branch() {
        local branch
        for branch in dev devel develop development; do
          git show-ref -q --verify "refs/heads/$branch" 2>/dev/null && echo "$branch" && return 0
        done
        echo develop
      }

      # fzf
      source <(fzf --zsh)

      # ghq + fzf でリポジトリにジャンプ (Ctrl+G)
      function ghq-fzf-repo() {
        local selected
        selected=$(ghq list | fzf --preview "eza -T --level=2 --color=always $(ghq root)/{}")
        if [ -n "$selected" ]; then
          BUFFER="cd $(ghq root)/$selected"
          zle accept-line
        fi
        zle reset-prompt
      }
      zle -N ghq-fzf-repo
      bindkey '^G' ghq-fzf-repo

      # Yazi
      function y() {
        local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
        yazi "$@" --cwd-file="$tmp"
        if cwd="$(command cat -- "$tmp")" && [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then
          builtin cd -- "$cwd"
        fi
        rm -f -- "$tmp"
      }

      # Starship
      eval "$(starship init zsh)"

      # atuin (shell history)
      eval "$(atuin init zsh)"

      # SSH: ghostty の terminfo がないサーバーでの表示崩れを防ぐ
      ssh() {
        TERM=xterm-256color command ssh "$@"
      }

      # Shopify Hydrogen
      h2() {
        local prefix
        prefix="$(npm prefix -s)"
        "$prefix/node_modules/.bin/shopify" hydrogen "$@"
      }

      # Kiro
      [[ "$TERM_PROGRAM" == "kiro" ]] && . "$(kiro --locate-shell-integration-path zsh)"

      # Amazon Q post block. Keep at the bottom of this file.
      [[ -f "''${HOME}/Library/Application Support/amazon-q/shell/zshrc.post.zsh" ]] && builtin source "''${HOME}/Library/Application Support/amazon-q/shell/zshrc.post.zsh"
      export PATH="$HOME/.local/bin:$PATH"
    '';
  };
}
