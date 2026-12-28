# Base slot: fundamentals for every host — locale/firewall/printing (basics),
# SSH/Docker/Tailscale/VirtualBox (services), store maintenance (optimisation),
# nix-ld, primary user. Sections merged, behavior unchanged.
_:
{
  config.nixos.modules.base = { config, lib, pkgs, homeModules, ... }: {
    config = lib.mkMerge [
      {
        networking.hostName = config.mySystem.hostname;
        system.stateVersion = "26.11";

        i18n.defaultLocale = "en_US.UTF-8";
        i18n.supportedLocales = [ "en_US.UTF-8/UTF-8" ];
        time.timeZone = "Asia/Jakarta";

        boot.kernelPackages = lib.mkDefault pkgs.linuxPackages;
        nixpkgs.config.allowUnfree = true;
        nixpkgs.config.android_sdk.accept_license = true;

        # LocalSend (flatpak) needs TCP+UDP 53317 — desktop hosts only
        networking.firewall.enable = true;
        networking.firewall.allowPing = true;
        networking.firewall.allowedTCPPorts = lib.mkIf config.mySystem.enableDesktop [ 53317 ];
        networking.firewall.allowedUDPPorts = lib.mkIf config.mySystem.enableDesktop [ 53317 ];

        services.avahi = {
          enable = true;
          nssmdns4 = true;
          nssmdns6 = true;
          settings.publish = {
            "disable-publishing" = !config.mySystem.enableDesktop;
            "publish-addresses" = config.mySystem.enableDesktop;
            "publish-workstation" = config.mySystem.enableDesktop;
          };
        };

        # no explicit drivers — add gutenprint when a printer needs it
        services.printing.enable = lib.mkDefault true;
        services.system-config-printer.enable = lib.mkDefault true;

        programs.appimage = {
          enable = true;
          binfmt = true;
          # extraPkgs nghttp2: bundled Ubuntu WebKitGTK AppImages (libsoup3)
          # link it transitively, but appimage-run's FHS env's curl lacks the dep.
          package = pkgs.appimage-run.override {
            extraPkgs = pkgs: [ pkgs.nghttp2 ];
          };
        };

        hardware.enableRedistributableFirmware = lib.mkDefault true;

        fonts.packages = with pkgs; [
          nerd-fonts.fira-code
          nerd-fonts.jetbrains-mono
          noto-fonts
          noto-fonts-color-emoji
          liberation_ttf
        ];
      }

      {
        # key-only by default; set mySystem.sshPasswordAuth = true for legacy/bootstrap clients
        services.openssh = lib.mkIf config.mySystem.enableSSH {
          enable = true;
          settings = {
            PasswordAuthentication = config.mySystem.sshPasswordAuth;
            PermitRootLogin = "no";
            KbdInteractiveAuthentication = false;
          };
        };

        services.tailscale = lib.mkIf config.mySystem.enableTailscale {
          enable = true;
        };

        # tailscale-qs extension manages tailscale as the primary user — needs operator rights, no-op after first login
        systemd.services.tailscale-operator = lib.mkIf config.mySystem.enableTailscale {
          description = "Allow the primary user to manage Tailscale without sudo";
          wantedBy = [ "multi-user.target" ];
          after = [ "tailscaled.service" ];
          serviceConfig.Type = "oneshot";
          script = "${config.services.tailscale.package}/bin/tailscale set --operator=${config.mySystem.username} || true";
        };

        services.smartd = lib.mkIf config.mySystem.enableSmartd {
          enable = true;
          autodetect = true;
        };

        # Sunshine is reachable only through the Tailscale interface; capSysAdmin enables KMS capture on Wayland.
        services.sunshine = lib.mkIf config.mySystem.enableSunshine {
          enable = true;
          autoStart = true;
          capSysAdmin = true;
          openFirewall = false;
        };

        networking.firewall.interfaces.tailscale0 = lib.mkIf config.mySystem.enableSunshine {
          allowedTCPPorts = map (offset: config.services.sunshine.settings.port + offset) [ (-5) 0 1 21 ];
          allowedUDPPorts = map (offset: config.services.sunshine.settings.port + offset) [ 9 10 11 13 21 ];
        };

        # logind ACLs grant the active session instant uinput access —
        # group membership alone needs a full relog to take effect
        services.udev.extraRules = lib.mkIf config.mySystem.enableSunshine
          ''KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess"'';

        # sunshine runs only over tailscale and both stay off by default —
        # the `stream` script wakes/starts or stops them on demand
        systemd.services.tailscaled.wantedBy =
          lib.mkIf config.mySystem.enableSunshine (lib.mkForce [ ]);
        systemd.user.services.sunshine.wantedBy =
          lib.mkIf config.mySystem.enableSunshine (lib.mkForce [ ]);

        # rootless only — rootful daemon disabled; DOCKER_HOST points at the
        # per-user socket via /etc/profile (setSocketVariable)
        virtualisation.docker = lib.mkIf config.mySystem.enableDocker {
          enable = false;
          rootless = {
            enable = true;
            setSocketVariable = true;
            extraPackages = with pkgs; [ rootlesskit fuse-overlayfs ];
          };
        };
        # rootless docker's user unit defaults to ConditionUser=!root, which lets
        # GDM/SDDM greeters try (and fail) to start it; scope it to the primary user
        systemd.user.services.docker.unitConfig.ConditionUser =
          lib.mkIf config.mySystem.enableDocker (lib.mkForce config.mySystem.username);

        virtualisation.virtualbox = lib.mkIf config.mySystem.enableVirtualBox {
          host.enable = true;
        };

        virtualisation.libvirtd = lib.mkIf config.mySystem.enableVirtManager {
          enable = true;
          qemu = {
            package = pkgs.qemu_kvm;
            runAsRoot = true;
            swtpm.enable = true;
          };
        };

        virtualisation.spiceUSBRedirection.enable =
          config.mySystem.enableVirtManager || config.mySystem.enableVmCurator;
        programs.virt-manager.enable = config.mySystem.enableVirtManager;
        programs.dconf.enable = lib.mkIf config.mySystem.enableVirtManager true;

        # Wireshark via the NixOS module (not home.packages): setuid dumpcap
        # wrapper + wireshark group so the primary user can capture without sudo.
        # Group membership needs a relog to take effect.
        programs.wireshark = lib.mkIf config.mySystem.enableWireshark {
          enable = true;
          dumpcap.enable = true;
          package = pkgs.wireshark; # full Qt GUI (default would be wireshark-cli)
        };

        environment.systemPackages = with pkgs; [
          curl
          wget
          ripgrep
          unzip
          jq # tailscale-qs GNOME extension shells out to jq
        ] ++ lib.optionals (config.mySystem.enableVirtManager || config.mySystem.enableVmCurator) [ spice-gtk ]
        ++ lib.optionals config.mySystem.enableVmCurator [
          vm-curator
          qemu_kvm
          swtpm
          passt
        ];
      }

      {
        nix.settings = {
          experimental-features = [ "nix-command" "flakes" ];
          auto-optimise-store = true;
          min-free = 5368709120;
          max-free = 10737418240;
        };

        # nh helper — weekly `nh clean all` replaces nix.gc.automatic
        programs.nh = {
          enable = true;
          flake = "/home/${config.mySystem.username}/nixos";
          clean = {
            enable = true;
            dates = "weekly";
            extraArgs = "--keep 5 --keep-since 7d --no-direnv";
          };
        };

        services.fstrim = {
          enable = true;
          interval = "weekly";
        };

        services.earlyoom.enable = true; # kill hungriest process before full freeze

        services.ananicy = lib.mkIf (!config.mySystem.isVm) {
          enable = true;
          package = pkgs.ananicy-cpp;
          rulesProvider = pkgs.ananicy-rules-cachyos; # cachyos rules = best perf without custom tuning
        };

        services.journald.settings.Journal = {
          SystemMaxUse = "500M";
          SystemKeepFree = "1G";
          MaxRetentionSec = "14day";
        };

        zramSwap = {
          enable = true;
          algorithm = "zstd";
          # vm guest is tiny — 25% zram, no scheduler tuning
          memoryPercent = if config.mySystem.isVm then 25 else 100;
        };

        # zram-only swap tuning + keep dentry cache for thunar responsiveness
        boot.kernel.sysctl = {
          "vm.page-cluster" = 0;
          "vm.swappiness" = 180;
          "vm.watermark_boost_factor" = 0;
          "vm.watermark_scale_factor" = 125;
          "vm.vfs_cache_pressure" = 50; # 50 keeps inode cache, faster 2nd open
          # rootless dockerd can't bind <1024 (nginx-proxy publishes :80)
          "net.ipv4.ip_unprivileged_port_start" =
            lib.mkIf config.mySystem.enableDocker 80;
        };

        systemd.tmpfiles.rules = [
          "e /home/*/.cache/mozilla/firefox/*/cache2 - - - 7d"
          "e /home/*/.cache/chromium/*/Cache - - - 7d"
          "e /home/*/.cache/thumbnails - - - 30d"
          "e /tmp/nix-build-* - - - 3d"
          "e /var/tmp/nix-build-* - - - 3d"
        ];
      }

      # nix-ld: dynamic linker for unpatched binaries (AppImages, vendor tarballs).
      # To temporarily disable: unset NIX_LD. To find a missing lib:
      # nix run github:nix-community/nix-index-database -- lib/<name>.so
      # minimal core only — add libs when ldd/nix-index says so, not just in case.
      {
        programs.nix-ld = {
          enable = true;
          libraries = with pkgs; [
            stdenv.cc.cc.lib
            zlib
            zstd
            curl
            openssl
            glib
            gtk3
            fontconfig
            freetype
            alsa-lib
            libGL
            libX11
            nss
            nspr
            cups
            expat
          ];
        };
      }

      # Primary user — hash from /etc/hashed-password (written by setup.sh, not stored in flake)
      {
        users.users.${config.mySystem.username} = {
          isNormalUser = true;
          description = config.mySystem.username;
          extraGroups =
            [ "wheel" "video" "audio" ]
            ++ lib.optionals config.mySystem.enableDesktop [ "networkmanager" ]
            ++ lib.optionals config.mySystem.enableVirtualBox [ "vboxusers" ]
            ++ lib.optionals config.mySystem.enableVirtManager [ "libvirtd" ]
            ++ lib.optionals (config.mySystem.enableVirtManager || config.mySystem.enableVmCurator) [ "kvm" ]
            ++ lib.optionals config.mySystem.appGroups.gaming.enable [ "gamemode" "input" ]
            ++ lib.optionals config.mySystem.enableWireshark [ "wireshark" ]
            ++ lib.optionals config.mySystem.enableSunshine [ "uinput" ];
          openssh.authorizedKeys.keys = config.mySystem.sshAuthorizedKeys;
          hashedPasswordFile = "/etc/hashed-password";
          # required for rootless docker (subordinate uid/gid range)
          autoSubUidGidRange = config.mySystem.enableDocker;
        };
      }

      # home-manager for the primary user — name resolves here (NixOS level),
      # content arrives via _module.args.homeModules (flake level, outputs.nix)
      {
        home-manager.users.${config.mySystem.username} = {
          imports = [ homeModules ];
        };
      }
    ];
  };
}
