{
  description = "NixOS from Scratch";
  inputs = {
    # nixpkgs.url = "nixpkgs/nixos-26.05";
    nixpkgs.url = "nixpkgs/nixos-unstable";
    nixpkgs-unstable.url = "nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };
    flatpaks.url = "github:gmodena/nix-flatpak/?ref=latest";
    # i got these flakes from https://github.com/floatdrop/nnn-starter/blob/main/flake.nix
    # also dont pin noctalia to nixpkgs, cuz otherwise it would miss cache
    # MUST follow our nixpkgs: niri is built against it, and a mismatched
    # nixpkgs means niri's process links an older glibc/glvnd, which makes the
    # system's mesa/nvidia EGL ICDs fail to load → niri gets no GPU renderer
    # ("EGL_EXT_device_query not supported", no outputs, black screen).
    # https://github.com/NixOS/nixpkgs/issues/575803
    niri = {
      # bugeats' fork of sodiboo's flake: it picks libdisplay-info to match
      # each niri source's Cargo.lock, which sodiboo's original no longer does
      # after nixpkgs removed libdisplay-info_0_2.
      url = "github:bugeats/niri-flake/update-libdisplay-info";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Pond desktop shell sources (raw quickshell/CMake tree, no flake — used by
    # modules/setups/desktops/pond.nix to build everything from source).
    pond = {
      url = "github:bflycomputer/pond-interface";
      flake = false;
    };
    noctalia.url = "github:noctalia-dev/noctalia-shell/cachix";
    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    bootvine = {
      url = "git+https://codeberg.org/wvhulle/bootvine";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    helium = {
      url = "github:schembriaiden/helium-browser-nix-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Herdr desktop app + herdr-core runtime (https://herdr.dev), packaged
    # from upstream's prebuilt release binaries. Community packaging with an
    # auto-update bot committing new versions.json on every Herdr release.
    # MUST follow our nixpkgs: the app links GL/wayland/vulkan libs, and the
    # wrapper's dlopen'ed EGL/vulkan must match the system's NVIDIA driver
    # stack (same reasoning as the niri comment above).
    # herdr-app-nix = {
    #   url = "github:rodeyseijkens/herdr-app-nix";
    #   inputs.nixpkgs.follows = "nixpkgs";
    # };
    spicetify-nix.url = "github:Gerg-L/spicetify-nix";
    # herdr = {
    #   url = "github:herdrdev/herdr";
    #   inputs.nixpkgs.follows = "nixpkgs";
    # };
    # openchamber = {
    #   url = "github:openchamber/openchamber";
    # };
  };

  outputs = { 
    self, 
    nixpkgs, 
    nixpkgs-unstable, 
    home-manager, 
    flatpaks, 
    niri, 
    noctalia, 
    stylix, 
    sops-nix,
    ... 
  }@inputs: let
    

    mkHost = { homeModule, mainConfiguration, primaryUser, hostname, ... }:
    let
      system = "x86_64-linux";
      unstable = import nixpkgs-unstable {
        inherit system;
        config.allowUnfree = true;
      };
    in
    nixpkgs.lib.nixosSystem {
      inherit system;
      specialArgs = { inherit inputs primaryUser hostname unstable; };
      modules = [
        mainConfiguration
        home-manager.nixosModules.home-manager
        sops-nix.nixosModules.sops
        {
          home-manager = {
            useGlobalPkgs = true;
            useUserPackages = true;
            backupFileExtension = "backup";
            extraSpecialArgs = { inherit inputs primaryUser; };
            # sharedModules = [ inputs.stylix.homeModules.stylix ];
            users.jokub = { imports = [ homeModule ]; };
          };
        }
      ];
    };
  in
  {
    nixosConfigurations = {
      jok-nixos = mkHost {
        hostname = "jok-nixos";
        primaryUser = "jokub";
        homeModule = ./hosts/jok-nixos/home.nix;
        mainConfiguration = ./hosts/jok-nixos/default.nix;
      };
      jokub-vm = mkHost {
        hostname = "jokub-vm";
        primaryUser = "jokub";
        homeModule = ./hosts/vm/home.nix;
        mainConfiguration = ./hosts/vm/configuration.nix;
      };
    };
  };
}