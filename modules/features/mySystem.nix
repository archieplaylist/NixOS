# Per-host flags + GNOME extensions source of truth (base slot)
_: {
  config.nixos.modules.base = { config, lib, ... }: {
    options.mySystem = {
      hostname = lib.mkOption {
        type = lib.types.str;
        default = "nixos";
        description = "Network hostname for the host.";
      };
      username = lib.mkOption {
        type = lib.types.strMatching "^[a-z_][a-z0-9_-]*$";
        default = "mario";
        description = "Primary user for this host.";
      };
      gitName = lib.mkOption {
        type = lib.types.str;
        default = "archieplaylist";
        description = "Git user.name for the primary user.";
      };
      gitEmail = lib.mkOption {
        type = lib.types.str;
        default = "archieplaylist@users.noreply.github.com";
        description = "Git user.email for the primary user.";
      };
      sshAuthorizedKeys = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "SSH public keys for the primary user.";
      };
      enableDesktop = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable the desktop environment.";
      };
      desktop = lib.mkOption {
        type = lib.types.enum [ "gnome" "xfce" "plasma" ];
        default = "gnome";
        description = "Desktop environment for this host: gnome, xfce or plasma.";
      };
      enableLaptop = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable laptop power management.";
      };
      enableSSH = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable the OpenSSH server.";
      };
      sshPasswordAuth = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Allow SSH password login. Prefer keys; enable only for bootstrap or legacy clients.";
      };
      enableDocker = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable the Docker daemon.";
      };
      enableVirtualBox = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable the VirtualBox host (with kernel modules).";
      };
      enableVirtManager = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable KVM/libvirt + virt-manager (SPICE clipboard, macvtap bridge per VM).";
      };
      enableVmCurator = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable vm-curator + QEMU/KVM (direct QEMU without libvirt, swtpm, passt, SPICE).";
      };
      enableWireshark = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Wireshark with dumpcap setuid wrapper + wireshark group.";
      };
      isVm = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "VM guest tweaks: no USB storage, small zram, no ananicy/EasyEffects.";
      };
      appGroups = lib.mkOption {
        type = lib.types.submodule {
          options =
            let
              groups = {
                browsers = "Web browsers (firefox, vivaldi).";
                media = "Media players and tooling (vlc, mpv, yt-dlp, ffmpeg).";
                office = "Office and productivity (onlyoffice, libreoffice, zoom).";
                comms = "Communication apps (discord).";
                editor = "Code editors (vscode).";
                gaming = "Gaming applications (Steam, MangoHud, gamescope, Heroic).";
                dev = "Development tooling (editors, languages, CLIs).";
                work = "Work applications (dbeaver-bin, filezilla, remmina).";
                ai = "AI coding agents (pi-coding-agent, opencode + ponytail/caveman skills, llama-cpp).";
              };
            in
            lib.mapAttrs
              (_name: description: {
                enable = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  inherit description;
                };
              })
              groups;
        };
        default = { };
        description = "Per-host application group toggles (mirrored to home-manager).";
      };
      flatpakApps = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Flatpak app IDs to install declaratively via nix-flatpak.";
      };
      enableTailscale = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable the Tailscale daemon.";
      };
      enableSmartd = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable the smartd disk health monitoring service.";
      };
      enableSunshine = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable the Sunshine game-stream host (Moonlight server).";
      };
      enableMoonlight = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Install the Moonlight game-stream client.";
      };
      enableLuks = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable LUKS2 encryption for the root partition (fresh install only; requires repartition).";
      };
      enableTpm2 = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable TPM2 auto-unlock for LUKS (requires enableLuks and TPM2 hardware; passphrase remains as fallback).";
      };
      enableSecureBoot = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Secure Boot via lanzaboote (requires enableLuks, implies TPM2 PCR 7 protection).";
      };
      gnomeExtensions = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule {
          options = {
            uuid = lib.mkOption {
              type = lib.types.str;
              description = "Extension UUID as registered on extensions.gnome.org.";
            };
            package = lib.mkOption {
              type = lib.types.str;
              description = "Attribute name under pkgs.gnomeExtensions.";
            };
          };
        });
        default = [ ];
        description = "GNOME Shell extensions to enable and install.";
      };
    };

    config = {
      mySystem.flatpakApps =
        [
          "org.localsend.localsend_app"
          "it.mijorus.gearlever"
          "com.github.tchx84.Flatseal"
        ]
        ++ lib.optional (config.mySystem.appGroups.gaming.enable or false)
          # flatpak build instead of nixpkgs wrapper (see home/apps.nix)
          "com.usebottles.bottles"
        ++ lib.optional (config.mySystem.appGroups.comms.enable or false)
          "com.discordapp.Discord";

      mySystem.gnomeExtensions = lib.mkIf (config.mySystem.desktop == "gnome") [
        { uuid = "appindicatorsupport@rgcjonas.gmail.com"; package = "appindicator"; }
        { uuid = "blur-my-shell@aunetx"; package = "blur-my-shell"; }
        { uuid = "caffeine@patapon.info"; package = "caffeine"; }
        { uuid = "clipboard-indicator@tudmotu.com"; package = "clipboard-indicator"; }
        { uuid = "CoverflowAltTab@palatis.blogspot.com"; package = "coverflow-alt-tab"; }
        { uuid = "drive-menu@gnome-shell-extensions.gcampax.github.com"; package = "removable-drive-menu"; }
        { uuid = "impatience@gfxmonk.net"; package = "impatience"; }
        { uuid = "just-perfection-desktop@just-perfection"; package = "just-perfection"; }
        { uuid = "simple-taskbar@sultech"; package = "simple-taskbar"; }
        { uuid = "tailscale-gnome-qs@tailscale-qs.github.io"; package = "tailscale-qs"; }
        { uuid = "user-theme@gnome-shell-extensions.gcampax.github.com"; package = "user-themes"; }
      ];

      assertions = [
        {
          assertion = !config.mySystem.enableTpm2 || config.mySystem.enableLuks;
          message = "mySystem.enableTpm2 requires mySystem.enableLuks = true";
        }
        {
          assertion = !config.mySystem.enableSecureBoot || config.mySystem.enableLuks;
          message = "mySystem.enableSecureBoot requires mySystem.enableLuks = true";
        }
      ];

      warnings = lib.optional (config.mySystem.enableTpm2 && !config.mySystem.enableSecureBoot)
        "TPM2 auto-unlock without Secure Boot is vulnerable to Evil Maid — consider enabling mySystem.enableSecureBoot";
    };
  };
}
