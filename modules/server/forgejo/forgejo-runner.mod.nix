{
  config,
  lib,
  pkgs,

  inputs,
  private,
  ...
}:
let
  cfg = config.paul.forgejo;
  vars = config.clan.core.vars.generators;
  hostConfig = config;

  vmName = "forgejo-runner";
  vmUnit = "microvm@${vmName}.service";
  # the runner's state, shared with the VM
  dataDir = "/var/lib/forgejo-runner";
  # the VM's disk images
  imageDir = "/var/lib/forgejo-runner-vm";
in
{
  imports = [
    inputs.microvm.nixosModules.host
  ];

  options.paul.forgejo = {
    enableRunner = lib.mkEnableOption "forgejo actions runners";
  };

  config = lib.mkMerge [

    (lib.mkIf cfg.enable {
      # and actions runners can't be managed declaratively :(
      # happens after the initial db creation, but before the server starts
      systemd.services.forgejo = {
        serviceConfig.LoadCredential = [
          "forgejo-runner-token:${vars.forgejo-runner-turing_docker.files.token.path}"
        ];
        preStart = lib.mkAfter ''
          ${lib.getExe config.services.forgejo.package} forgejo-cli actions register \
            --name docker-turing \
            --scope "" \
            --secret-file "$CREDENTIALS_DIRECTORY/forgejo-runner-token" \
            > /dev/null || echo "Failed to register the actions runner docker-turing"
        '';
      };
    })

    (lib.mkIf (cfg.enable || cfg.enableRunner) {
      clan.core.vars.generators.forgejo-runner-turing_docker = {
        share = true;

        files.token.secret = true;
        # forgejo uses the first 16 characters of the token as the runner's uuid, only the rest of it is secret
        files.uuid.secret = false;

        runtimeInputs = [ pkgs.openssl ];

        script = ''
          token=$(openssl rand -hex 20)
          printf '%s' "$token" > $out/token
          hex=$(printf '%s' "''${token:0:16}" | od -An -tx1 | tr -d ' \n')
          printf '%s' "''${hex:0:8}-''${hex:8:4}-''${hex:12:4}-''${hex:16:4}-''${hex:20:12}" > $out/uuid
        '';
      };
    })

    (lib.mkIf cfg.enableRunner {
      microvm.host.enable = true;

      microvm.vms.${vmName}.config =
        { config, ... }:
        let
          mac = "02:00:00:00:00:01";
        in
        {
          system.stateVersion = hostConfig.system.stateVersion;

          microvm = {
            hypervisor = "qemu";
            vcpu = 16;
            mem = 32 * 1024; # max 32 GiB
            balloon = true;
            # shell from turing: `ssh vsock/3` or `microvm -s forgejo-runner`
            vsock = {
              cid = 3;
              ssh.enable = true;
            };

            interfaces = [
              {
                type = "user";
                id = "uplink";
                inherit mac;
              }
            ];

            shares = [
              {
                tag = "ro-store";
                source = "/nix/store";
                mountPoint = "/nix/.ro-store";
                proto = "virtiofs";
                readOnly = true;
              }
              {
                tag = "runner";
                source = dataDir;
                mountPoint = "/var/lib/private/forgejo-runner";
                proto = "virtiofs";
              }
            ];

            # docker's overlayfs storage doesn't work well on virtiofs
            volumes = [
              {
                image = "${imageDir}/docker.img";
                label = "docker";
                mountPoint = "/var/lib/docker";
                size = 100 * 1024; # max 100 GiB
              }
            ];

            credentialFiles = {
              forgejo-runner-token = "/run/credentials/${vmUnit}/forgejo-runner-token";
              "ssh.authorized_keys.root" = pkgs.writeText "authorized_keys" (
                lib.concatLines config.users.users.root.openssh.authorizedKeys.keys
              );
            };
          };

          networking = {
            useDHCP = false;
            enableIPv6 = false;
            firewall.enable = false;
            nameservers = [
              "1.1.1.1"
              "1.0.0.1"
            ];
          };
          # QEMU's user-mode network always looks like this
          systemd.network.networks."10-uplink" = {
            matchConfig.MACAddress = mac;
            address = [ "10.0.2.15/24" ];
            gateway = [ "10.0.2.2" ];
            networkConfig = {
              LinkLocalAddressing = "no";
              IPv6AcceptRA = false;
            };
          };

          systemd.tmpfiles.rules = [
            "d /var/lib/private 0700 root root -"
            "d /var/lib/private/forgejo-runner 0700 root root -"
          ];

          nix.enable = false;

          virtualisation.docker = {
            enable = true;
            autoPrune = {
              enable = true;
              # prune images too to get updates
              flags = [ "--all" ];
            };
          };

          services.forgejo-runner.instances.turing_docker = {
            enable = true;
            settings = {
              runner = {
                capacity = 4;
                labels = [
                  "docker:docker://data.forgejo.org/oci/node:22-bookworm"
                  "ubuntu-latest:docker://ghcr.io/catthehacker/ubuntu:act-24.04"
                  "nix:docker://ghcr.io/nixos/nix:latest"
                  # TODO add nix label for cached nix builds (needs writable store in the VM)
                ];
              };
              server.connections.forgejo = {
                url = "https://${private.domains.forgejo}/";
                uuid = vars.forgejo-runner-turing_docker.files.uuid.value;
              };
            };
            secrets.server.connections.forgejo.token_url = "/run/credentials/@system/forgejo-runner-token";
          };

          systemd.services = {
            # microvm.nix forwards the console to the host journal through the vm's serial port
            forgejo-runner-turing_docker.serviceConfig.StandardOutput = "journal+console";

            # drop file cache every 15 minutes, but only when no jobs are running
            # this frees up the memory on the host again
            drop-caches = {
              startAt = "*:0/15";
              path = [ config.virtualisation.docker.package ];
              serviceConfig.Type = "oneshot";
              script = ''
                if [ -z "$(docker ps --quiet)" ]; then
                  sync
                  echo 3 > /proc/sys/vm/drop_caches
                  echo 1 > /proc/sys/vm/compact_memory
                fi
              '';
            };
          };
        };

      systemd.services."microvm@${vmName}".serviceConfig = {
        LoadCredential = "forgejo-runner-token:${vars.forgejo-runner-turing_docker.files.token.path}";
        IPAddressDeny = [
          "0.0.0.0/8"
          "10.0.0.0/8"
          "100.64.0.0/10"
          "127.0.0.0/8"
          "169.254.0.0/16"
          "172.16.0.0/12"
          "192.0.0.0/24"
          "192.168.0.0/16"
          "198.18.0.0/15"
          "224.0.0.0/3"
          # can't trust that newfangled stuff
          "::/0"
        ];
        # just to create the directory
        StateDirectory = lib.removePrefix "/var/lib/" imageDir;
      };

      # microvm.nix sets "allow all" here, but I don't need that
      environment.etc."qemu/bridge.conf".text = "";

      disko.devices.zpool.blitz.datasets = {
        "apps/forgejo-runner" = {
          type = "zfs_fs";
          mountpoint = dataDir;
          options = {
            mountpoint = dataDir;
            "com.sun:auto-snapshot" = "false";
            quota = "50G";
            # root in the VM can put anything here
            exec = "off";
            setuid = "off";
            devices = "off";
          };
        };
        "apps/forgejo-runner-vm" = {
          type = "zfs_fs";
          mountpoint = imageDir;
          options = {
            mountpoint = imageDir;
            "com.sun:auto-snapshot" = "false";
            recordsize = "16K";
          };
        };
      };
    })
  ];
}
