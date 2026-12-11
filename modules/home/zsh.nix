{...}:
  
{
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    initContent = "fastfetch";

    # shared aliases come from home.shellAliases (modules/home/shell-aliases.nix);
    # keep only zsh-specific ones here
    shellAliases = {
      
    };

    oh-my-zsh = {
      enable = true;
      plugins = [ 
        "git" 
      ];
      theme = "robbyrussell";
    };
  };
    
  programs.fastfetch = {
    enable = true;
    settings = {
      "$schema" = "https://github.com/fastfetch-cli/fastfetch/raw/master/doc/json_schema.json";
      logo = {
        type = "small";
      };
      modules = [
        "title"
        "separator"
        "os"
        "host"
        "kernel"
        "uptime"
        "de"
        "wm"
        "font"
        "cpu"
        "gpu"
        "memory"
        "disk"
        "localip"
        "break"
        "colors"
      ];
    };
  };
    # initExtra = ''
    #   export PATH="$HOME/.local/share/pi-node/current/bin:$PATH"
    # '';
      # this only works in Distrobox container, to run Pi harness
}